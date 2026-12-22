--!strict
-- BattleService
-- Owner: Person 2 (Combat). Server-only. Runs every fight in the server.
--
-- Battle flow (one state machine for every mode):
--   Intro (entrances) -> Fighting (the event log plays) -> Finished (results applied) -> removed
-- The server simulates the whole fight when the battle starts (BattleEngine, server-chosen seed), sends
-- the log to the players once, and applies results (PvE progress, ranked rating, rewards) only when the
-- playback time has passed, so results line up with what players watch. Nothing runs per frame:
-- Update(now) is called by one loop about once a second for every battle in the server.
--
-- Modes: "Pve", "Casual", "Ranked" (normalised stats, rating), "Challenge" (direct, optionally best of
-- three), "Private" (a challenge nobody can spectate). Spectators get one start packet and one result.
--
-- Disconnects: in PvP the player who leaves before the battle finishes forfeits (loses, and in ranked
-- loses rating); the other player wins. A PvE battle someone leaves is cancelled with no result.
--
-- Dependencies (BattleService.new(deps)):
--   Robots           RobotService
--   Send             (player, remoteName, payload)   default: no-op (wired to RemoteGuard.Fire by bootstrap)
--   Broadcast        (remoteName, payload) to every player   default: no-op (RemoteGuard.FireAll); the battle feed
--   GetRings         optional () -> { RingId }: Person 3's rings (CombatConfig.Rings); each battle gets a free one
--   OnBattleFinished optional (player, outcome) for Person 4's rewards; errors are contained
--   GetWorld         optional () -> world modifiers (Person 3's WorldEventService.GetActiveModifiers)
--   SavedRobots      optional SavedRobots: queued players with nobody to fight get a saved robot
--   GetLook          optional (player) -> { KO, Victory }: Config.Cosmetics ids, only for show (Person 4)
--   OnWatched        optional (spectator) when a fight they watched reached its end
--   OnRatingChanged  optional (player, rating) after a ranked result (the leaderboard); errors are contained
--   Now, NewSeed     optional, for tests
--
-- Saved robots: a Casual or Ranked battle against a copy of another player's robot has Players.A only
-- and battle.Saved = { UserId, OwnerName, Rating }. Only the live player gets a result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local BattleEngine = require(script.Parent.BattleEngine)
local Opponents = require(script.Parent.Opponents)
local Rating = require(script.Parent.Rating)
local RobotAssembler = require(script.Parent.RobotAssembler)

local B = CombatConfig.Battle
local P = CombatConfig.Pvp

local BattleService = {}
BattleService.__index = BattleService

local MODES = { Casual = true, Ranked = true }

function BattleService.new(deps: any)
	assert(type(deps) == "table" and deps.Robots, "BattleService.new needs deps.Robots")
	local self = setmetatable({}, BattleService)
	self._robots = deps.Robots
	self._send = deps.Send or function() end
	self._broadcast = deps.Broadcast or function() end -- (remoteName, payload) to every player
	self._getRings = deps.GetRings or function()
		return {}
	end
	self._onFinished = deps.OnBattleFinished
	self._getWorld = deps.GetWorld or function()
		return {}
	end
	self._now = deps.Now or os.clock
	self._saved = deps.SavedRobots
	self._onRating = deps.OnRatingChanged
	self._getLook = deps.GetLook
	self._onWatched = deps.OnWatched
	local rng = Random.new()
	self._newSeed = deps.NewSeed or function()
		return rng:NextInteger(1, 2 ^ 31 - 1)
	end
	self._battles = {} :: { [string]: any }
	self._byPlayer = {} :: { [number]: string } -- UserId -> battle id (fighters only)
	self._queue = {} :: { any }
	self._challenges = {} :: { [string]: any }
	self._counter = 0
	return self
end

-- Person 4: fn(player, outcome) is called once per player when a battle finishes (rewards, quests).
-- outcome: { BattleId, Mode, Won, Draw, ... } with Level/Tier/Boss/FirstClear/DeclaredRewards for PvE,
-- Ranked/OpponentUserId/Forfeit/Division for PvP. Must not yield for long; errors are contained.
function BattleService:SetOnFinished(fn: (any, any) -> ())
	self._onFinished = fn
end

-- Person 4: how a player's knock-outs and victories look (Config.Cosmetics), and who watched a fight.
function BattleService:SetGetLook(fn: (any) -> any)
	self._getLook = fn
end
function BattleService:SetOnWatched(fn: (any) -> ())
	self._onWatched = fn
end

local function uid(player: any): number
	return player.UserId
end

function BattleService:_id(prefix: string): string
	self._counter += 1
	return prefix .. self._counter .. "_" .. self._newSeed() % 100000
end

function BattleService:_send_(player: any, name: string, payload: any)
	local ok, err = pcall(self._send, player, name, payload)
	if not ok then
		warn("[BattleService] send failed: " .. tostring(err))
	end
end

function BattleService:IsBusy(player: any): boolean
	return self._byPlayer[uid(player)] ~= nil
end

function BattleService:GetBattleOf(player: any): any?
	local id = self._byPlayer[uid(player)]
	return id and self._battles[id]
end

function BattleService:_queued(player: any): (any?, number?)
	for i, entry in self._queue do
		if entry.Player == player then
			return entry, i
		end
	end
	return nil, nil
end

-- The player's display name, shown in PvP so two robots with the same name can be told apart.
local function ownerName(player: any): string?
	if player == nil then
		return nil
	end
	local ok, name = pcall(function()
		return player.DisplayName or player.Name
	end)
	return if ok and type(name) == "string" then name else nil
end

-- What a fighter looks like to clients (no hidden or exploitable data; stats are derived and public).
local function publicFighter(fighter: any, extra: any?): any
	local view = {
		Name = fighter.Name,
		Style = fighter.Style,
		Abilities = fighter.Abilities,
		Passive = fighter.Passive,
		Mechanics = fighter.Mechanics or {},
		PowerRating = fighter.PowerRating,
		Visual = fighter.Visual,
		-- For the HUD's ability cooldown timers (cooldowns are derived from public part stats anyway).
		CooldownMultiplier = fighter.Stats and fighter.Stats.CooldownMultiplier or 1,
	}
	if extra then
		for k, v in extra do
			view[k] = v
		end
	end
	return view
end

-- Simulates one game or a best-of-three series.
function BattleService:_simulate(a: any, b: any, bestOf: number, maxDuration: number): ({ any }, string)
	local games = {}
	local wins = { A = 0, B = 0 }
	local needed = math.floor(bestOf / 2) + 1
	local world = self._getWorld() or {}
	for _ = 1, bestOf do
		local result = BattleEngine.Simulate(a, b, { Seed = self._newSeed(), MaxDuration = maxDuration, World = world })
		table.insert(games, result)
		if result.Winner ~= "Draw" then
			wins[result.Winner] += 1
		end
		if wins.A >= needed or wins.B >= needed then
			break
		end
	end
	local winner = if wins.A > wins.B then "A" elseif wins.B > wins.A then "B" else "Draw"
	return games, winner
end

function BattleService:_start(mode: string, players: any, fighters: any, options: any): any
	local bestOf = options.BestOf or 1
	local games, seriesWinner
	if options.Games then -- already simulated (the tutorial fight picks its own)
		games, seriesWinner = options.Games, options.Winner
	else
		games, seriesWinner = self:_simulate(fighters.A, fighters.B, bestOf, options.MaxDuration or B.MaxDuration.Standard)
	end
	local playTime = B.IntroSeconds + B.OutroSeconds + B.SeriesGapSeconds * (#games - 1)
	for _, g in games do
		playTime += g.Duration
	end
	local now = self._now()
	local battle = {
		Id = self:_id("b"),
		Mode = mode,
		Private = options.Private == true,
		BestOf = bestOf,
		Players = players,
		Fighters = fighters,
		Games = games,
		Winner = seriesWinner,
		StartedAt = now,
		PlayTime = playTime, -- battle seconds from the entrances to the end of the last pose
		Speed = 1, -- how fast it plays; Position battle seconds had played at SpeedAt
		SpeedAt = now,
		Position = 0,
		SpeedVotes = {}, -- side -> wants it fast
		EndsAt = now + playTime,
		Spectators = {},
		Pve = options.Pve,
		Saved = options.Saved,
		Tutorial = options.Tutorial == true,
		Finished = false,
	}
	-- Read once, so everybody watching sees the same finish whatever the player changes meanwhile.
	battle.Looks = {}
	if self._getLook then
		for side, player in players do
			local ok, look = pcall(self._getLook, player)
			battle.Looks[side] = if ok and type(look) == "table" then { KO = look.KO, Victory = look.Victory } else nil
		end
	end
	battle.RingId = self:_freeRing()
	self._battles[battle.Id] = battle
	for side, player in players do
		self._byPlayer[uid(player)] = battle.Id
		self:_send_(player, "Combat_BattleStarted", self:_packet(battle, side, 0))
	end
	-- The battle feed for Person 3's TVs and billboards: every public battle, once, to everyone.
	if not battle.Private then
		self:_broadcast_("Combat_FeedStarted", self:_packet(battle, nil, 0))
	end
	return battle
end

-- How many battle seconds have played.
local function played(battle: any, now: number): number
	return math.clamp(battle.Position + (now - battle.SpeedAt) * battle.Speed, 0, battle.PlayTime)
end

-- A fighter asks for the fight to play at FastSpeed (or normally again). With two players in the fight both
-- must want it. The result was decided when the fight started; only how long it takes to watch changes.
function BattleService:SetSpeed(player: any, fast: any): (any?, string?)
	local battle = self:GetBattleOf(player)
	if battle == nil or battle.Finished then
		return nil, "InvalidBattle"
	end
	local side = if battle.Players.A == player then "A" else "B"
	battle.SpeedVotes[side] = if fast == true then true else nil
	local everyone, votes = true, 0
	for s in battle.Players do
		if battle.SpeedVotes[s] then
			votes += 1
		else
			everyone = false
		end
	end
	local speed = if everyone then B.FastSpeed else 1
	local now = self._now()
	if speed ~= battle.Speed then
		battle.Position = played(battle, now)
		battle.SpeedAt = now
		battle.Speed = speed
		battle.EndsAt = now + (battle.PlayTime - battle.Position) / speed
	end
	local info = { BattleId = battle.Id, Speed = speed, Position = played(battle, now), Votes = votes }
	if battle.Private then
		for _, fighter in battle.Players do
			self:_send_(fighter, "Combat_BattleSpeed", info)
		end
	else
		self:_broadcast_("Combat_BattleSpeed", info) -- the fighters, spectators and every screen
	end
	return info
end

-- The lowest-numbered ring no live battle is using, or nil (no rings, or all busy).
function BattleService:_freeRing(): number?
	local ok, rings = pcall(self._getRings)
	if not ok or type(rings) ~= "table" then
		return nil
	end
	local used = {}
	for _, battle in self._battles do
		if battle.RingId and not battle.Finished then
			used[battle.RingId] = true
		end
	end
	local ids = table.clone(rings)
	table.sort(ids)
	for _, id in ids do
		if type(id) == "number" and not used[id] then
			return id
		end
	end
	return nil
end

function BattleService:_broadcast_(name: string, payload: any)
	local ok, err = pcall(self._broadcast, name, payload)
	if not ok then
		warn("[BattleService] broadcast failed: " .. tostring(err))
	end
end

-- Every public battle in progress as a spectator packet (with how far it has played), for screens
-- that start after a battle did (a player who just joined).
function BattleService:GetFeed(): { any }
	local list = {}
	local now = self._now()
	for _, battle in self._battles do
		if not battle.Private and not battle.Finished then
			table.insert(list, self:_packet(battle, nil, played(battle, now)))
		end
	end
	return list
end

function BattleService:_packet(battle: any, side: string?, elapsed: number): any
	local extraA: any = if battle.Pve then {} else { UserId = battle.Players.A and uid(battle.Players.A), OwnerName = ownerName(battle.Players.A) }
	local extraB: any = if battle.Pve
		then { Level = battle.Pve.Level, Tier = battle.Pve.Tier, Boss = battle.Pve.Boss, Color = battle.Pve.Visual.Color }
		elseif battle.Saved then { UserId = battle.Saved.UserId, OwnerName = battle.Saved.OwnerName, Saved = true }
		elseif battle.Tutorial then { Tutorial = true }
		else { UserId = battle.Players.B and uid(battle.Players.B), OwnerName = ownerName(battle.Players.B) }
	extraA.Look, extraB.Look = battle.Looks.A, battle.Looks.B
	return {
		BattleId = battle.Id,
		Mode = battle.Mode,
		BestOf = battle.BestOf,
		YourSide = side, -- nil for spectators
		RingId = battle.RingId, -- the ring it plays in (nil: the nearest arena)
		Elapsed = elapsed, -- seconds already played (spectators joining late)
		Speed = battle.Speed, -- 1, or CombatConfig.Battle.FastSpeed
		SpeedVoters = if battle.Players.A and battle.Players.B then 2 else 1, -- how many players must ask for it
		Intro = B.IntroSeconds,
		Outro = B.OutroSeconds,
		Gap = B.SeriesGapSeconds,
		Fighters = { A = publicFighter(battle.Fighters.A, extraA), B = publicFighter(battle.Fighters.B, extraB) },
		Games = battle.Games,
		Winner = battle.Winner,
	}
end

---------------------------------------------------------------- PvE

-- Starts a PvE battle against a level the player has unlocked (cleared levels + the next one).
function BattleService:StartPve(player: any, level: any): (any?, string?)
	if self:IsBusy(player) then
		return nil, "Busy"
	end
	local opponentFighter, opponent = Opponents.Get(level)
	if opponentFighter == nil then
		return nil, "InvalidLevel"
	end
	local area = self._robots:GetArea(player)
	if area == nil then
		return nil, "NotLoaded"
	end
	if level > area.Pve.Cleared + 1 then
		return nil, "LevelLocked"
	end
	local fighter, reason = self._robots:GetFighter(player)
	if fighter == nil then
		return nil, reason
	end
	self:LeaveQueue(player)
	return self:_start("Pve", { A = player }, { A = fighter, B = opponentFighter }, { Pve = opponent, MaxDuration = Opponents.MaxDuration(opponent) })
end

---------------------------------------------------------------- Tutorial

-- The dummy: PvE level 1's robot, renamed, hitting softly, with no abilities.
local function tutorialDummy(): any
	local base = Opponents.Get(1)
	local T = CombatConfig.Tutorial
	local stats = table.clone(base.Stats)
	stats.Damage *= T.DummyDamageMult
	return {
		Name = T.DummyName, Stats = stats, Style = base.Style, Abilities = {}, Mechanics = {},
		PowerRating = RobotAssembler.PowerRating(stats), Visual = base.Visual,
	}
end

-- Simulates the tutorial fight until the player wins in about TargetSeconds: the dummy's health is
-- scaled toward that length, and a loss or a fight outside MinSeconds..MaxSeconds is simulated again.
function BattleService:_tutorialGames(fighter: any): ({ any }?, any)
	local T = CombatConfig.Tutorial
	local dummy = tutorialDummy()
	local world = {} -- no world modifiers: the tutorial is the same for everyone
	local best, bestGap = nil, math.huge
	for _ = 1, 12 do
		local result = BattleEngine.Simulate(fighter, dummy, { Seed = self._newSeed(), MaxDuration = B.MaxDuration.Standard, World = world })
		if result.Winner == "A" then
			local gap = math.abs(result.Duration - T.TargetSeconds)
			if gap < bestGap then
				best, bestGap = result, gap
			end
			if result.Duration >= T.MinSeconds and result.Duration <= T.MaxSeconds then
				break
			end
		end
		-- Move the dummy's health toward the target length (a loss: make it weaker).
		local factor = if result.Winner == "A" and result.Duration > 0 then T.TargetSeconds / result.Duration else 0.6
		dummy.Stats.MaxHealth = math.max(20, dummy.Stats.MaxHealth * math.clamp(factor, 0.3, 3))
		if result.Winner ~= "A" then
			dummy.Stats.Damage *= 0.5
		end
	end
	return if best then { best } else nil, dummy
end

-- Starts the tutorial fight: short, easy and always won (Person 3's tutorial calls it). Works with an
-- unfinished robot. Private (not listed or spectated); no progress, rating or rewards.
function BattleService:StartTutorial(player: any): (any?, string?)
	if self:IsBusy(player) then
		return nil, "Busy"
	end
	local _, level1 = Opponents.Get(1)
	local fillers = {}
	for category, spec in level1.Parts do
		fillers[category] = Opponents.BuildPart(spec)
	end
	local fighter = self._robots:GetTutorialFighter(player, fillers)
	if fighter == nil then
		return nil, "NotLoaded"
	end
	local games, dummy = self:_tutorialGames(fighter)
	if games == nil then
		return nil, "TutorialFailed"
	end
	self:LeaveQueue(player)
	return self:_start("Tutorial", { A = player }, { A = fighter, B = dummy }, { Games = games, Winner = "A", Private = true, Tutorial = true })
end

---------------------------------------------------------------- Matchmaking

-- Joins the Casual or Ranked queue. The pairing happens in Update.
function BattleService:JoinQueue(player: any, mode: any): (boolean?, string?)
	if not MODES[mode] then
		return nil, "InvalidMode"
	end
	if self:IsBusy(player) then
		return nil, "Busy"
	end
	if self:_queued(player) then
		return nil, "AlreadyQueued"
	end
	local fighter, reason = self._robots:GetFighter(player)
	if fighter == nil then
		return nil, reason
	end
	local area = self._robots:GetArea(player)
	local entry = {
		Player = player,
		Mode = mode,
		Rating = area.Pvp.Rating,
		Power = fighter.PowerRating,
		PveCleared = area.Pve.Cleared,
		Games = area.Pvp.Wins + area.Pvp.Losses + area.Pvp.Draws, -- every PvP game, ranked or not
		JoinedAt = self._now(),
	}
	table.insert(self._queue, entry)
	if self._saved then
		self._saved:Save(player, fighter, entry, ownerName(player))
	end
	return true
end

function BattleService:LeaveQueue(player: any): boolean
	local _, index = self:_queued(player)
	if index then
		table.remove(self._queue, index)
		return true
	end
	return false
end

function BattleService:_matchmake(now: number)
	local taken = {}
	for i, a in self._queue do
		if not taken[i] then
			a.WaitedSeconds = now - a.JoinedAt
			local best, bestScore = nil, math.huge
			for j = i + 1, #self._queue do
				local b = self._queue[j]
				if not taken[j] and b.Mode == a.Mode then
					b.WaitedSeconds = now - b.JoinedAt
					local ranked = a.Mode == "Ranked"
					if Rating.Compatible(a, b, ranked) then
						local score = Rating.MatchScore(a, b, ranked)
						if score < bestScore then
							best, bestScore = j, score
						end
					end
				end
			end
			if best then
				taken[i], taken[best] = true, true
			end
			if best then
				local b = self._queue[best]
				self:_startPvp(a.Mode, a.Player, b.Player, { Ranked = a.Mode == "Ranked" })
			end
		end
	end
	local remaining = {}
	for i, entry in self._queue do
		if not taken[i] then
			table.insert(remaining, entry)
		end
	end
	self._queue = remaining
	self:_offerSavedRobots(now)
end

-- Players who have waited SavedRobotWaitSeconds with nobody to fight get a saved robot, if one fits.
function BattleService:_offerSavedRobots(now: number)
	local saved = self._saved
	if saved == nil then
		return
	end
	for _, entry in table.clone(self._queue) do
		entry.WaitedSeconds = now - entry.JoinedAt
		if entry.WaitedSeconds >= P.SavedRobotWaitSeconds and not entry.SavedPending and (entry.SavedRetryAt or 0) <= now then
			entry.SavedPending = true
			local ranked = entry.Mode == "Ranked"
			saved:Find(entry, ranked, function(a, b)
				return Rating.Compatible(a, b, ranked)
			end, function(a, b)
				return Rating.MatchScore(a, b, ranked)
			end, function(copy)
				entry.SavedPending = false
				-- Still waiting? (They may have left the queue, been matched, or left the game meanwhile.)
				if select(1, self:_queued(entry.Player)) ~= entry then
					return
				end
				if copy == nil then
					entry.SavedRetryAt = self._now() + P.SavedRobotRetrySeconds
					return
				end
				local ok, reason = self:_startSaved(entry, copy)
				if not ok then
					entry.SavedRetryAt = self._now() + P.SavedRobotRetrySeconds
					warn("[BattleService] saved robot battle didn't start: " .. tostring(reason))
				end
			end)
		end
	end
end

-- Starts a queued player's battle against a saved copy of another player's robot.
function BattleService:_startSaved(entry: any, copy: any): (any?, string?)
	local ranked = entry.Mode == "Ranked"
	local a, reason = self._robots:GetFighter(entry.Player, { Normalize = ranked })
	if a == nil then
		return nil, reason
	end
	local b = table.clone(copy.Fighter)
	b.Mechanics = b.Mechanics or {}
	if ranked then
		b.Stats = RobotAssembler.Normalize(b.Stats, P.NormalizeTarget, P.NormalizeStrength)
	end
	self:LeaveQueue(entry.Player)
	local battle = self:_start(entry.Mode, { A = entry.Player }, { A = a, B = b }, {
		Ranked = ranked,
		Saved = { UserId = copy.UserId, OwnerName = copy.OwnerName, Rating = copy.Rating },
	})
	return battle
end

-- Builds both fighters and starts. Returns nil and a reason (with the side) if either can't fight.
function BattleService:_startPvp(mode: string, playerA: any, playerB: any, options: any): (any?, string?)
	local normalize = options.Ranked == true
	local a, ra = self._robots:GetFighter(playerA, { Normalize = normalize })
	if a == nil then
		return nil, "A:" .. tostring(ra)
	end
	local b, rb = self._robots:GetFighter(playerB, { Normalize = normalize })
	if b == nil then
		return nil, "B:" .. tostring(rb)
	end
	return self:_start(mode, { A = playerA, B = playerB }, { A = a, B = b }, options)
end

-- A tournament fight between two chosen players (Person 4's tournaments, SHARED_CONTRACTS 15.4).
-- Mode "Tournament": ranked stat normalisation, no rating change, both leave the queue, spectatable.
function BattleService:StartTournamentMatch(a: any, b: any, options: any?): (any?, string?)
	local bestOf = if type(options) == "table" then options.BestOf else 1
	if bestOf ~= 1 and bestOf ~= 3 then
		return nil, "InvalidBestOf"
	end
	if a == nil or b == nil or a == b or uid(a) == uid(b) then
		return nil, "InvalidTarget"
	end
	if self:IsBusy(a) or self:IsBusy(b) then
		return nil, "Busy"
	end
	self:LeaveQueue(a)
	self:LeaveQueue(b)
	return self:_startPvp("Tournament", a, b, { BestOf = bestOf, Ranked = true })
end

---------------------------------------------------------------- Challenges and private matches

-- Challenges another player in this server. bestOf 1 or 3; private = nobody can spectate.
function BattleService:Challenge(from: any, target: any, bestOf: any, private: any): (string?, string?)
	if target == nil or target == from or uid(target) == uid(from) then
		return nil, "InvalidTarget"
	end
	if bestOf ~= 1 and bestOf ~= 3 then
		return nil, "InvalidBestOf"
	end
	if self:IsBusy(from) then
		return nil, "Busy"
	end
	if self:IsBusy(target) then
		return nil, "TargetBusy"
	end
	for _, c in self._challenges do
		if c.From == from then
			return nil, "AlreadyChallenging"
		end
	end
	local fighter, reason = self._robots:GetFighter(from)
	if fighter == nil then
		return nil, reason
	end
	local id = self:_id("c")
	local challenge = { Id = id, From = from, To = target, BestOf = bestOf, Private = private == true, ExpiresAt = self._now() + P.ChallengeSeconds }
	self._challenges[id] = challenge
	self:_send_(target, "Combat_ChallengeReceived", {
		ChallengeId = id, FromUserId = uid(from), FromName = from.Name, RobotName = fighter.Name,
		PowerRating = fighter.PowerRating, BestOf = bestOf, Private = challenge.Private, ExpiresIn = P.ChallengeSeconds,
	})
	return id
end

function BattleService:RespondChallenge(player: any, challengeId: any, accept: any): (any?, string?)
	local c = type(challengeId) == "string" and self._challenges[challengeId] or nil
	if c == nil or c.To ~= player then
		return nil, "InvalidChallenge"
	end
	self._challenges[challengeId] = nil
	if accept ~= true then
		self:_send_(c.From, "Combat_ChallengeAnswered", { ChallengeId = challengeId, Accepted = false })
		return true
	end
	if self:IsBusy(c.From) or self:IsBusy(player) then
		return nil, "Busy"
	end
	self:LeaveQueue(c.From)
	self:LeaveQueue(player)
	local mode = if c.Private then "Private" else "Challenge"
	local battle, reason = self:_startPvp(mode, c.From, player, { BestOf = c.BestOf, Private = c.Private })
	if battle == nil then
		self:_send_(c.From, "Combat_ChallengeAnswered", { ChallengeId = challengeId, Accepted = false, Reason = reason })
		return nil, reason
	end
	return battle.Id
end

---------------------------------------------------------------- Spectating

-- Public battles in progress, for a spectate list.
function BattleService:ListLive(): { any }
	local list = {}
	local now = self._now()
	for _, battle in self._battles do
		if not battle.Private and not battle.Finished then
			table.insert(list, {
				BattleId = battle.Id, Mode = battle.Mode, BestOf = battle.BestOf,
				A = battle.Fighters.A.Name, B = battle.Fighters.B.Name,
				Spectators = #battle.Spectators, Elapsed = played(battle, now),
			})
		end
	end
	return list
end

-- Sends the spectator the battle once, with how far it has already played. No per-tick traffic.
function BattleService:Spectate(player: any, battleId: any): (boolean?, string?)
	local battle = type(battleId) == "string" and self._battles[battleId] or nil
	if battle == nil or battle.Finished then
		return nil, "InvalidBattle"
	end
	if battle.Private then
		return nil, "Private"
	end
	if self:IsBusy(player) then
		return nil, "Busy"
	end
	if #battle.Spectators >= P.MaxSpectators then
		return nil, "Full"
	end
	self:StopSpectating(player)
	table.insert(battle.Spectators, player)
	self:_send_(player, "Combat_BattleStarted", self:_packet(battle, nil, played(battle, self._now())))
	return true
end

function BattleService:StopSpectating(player: any)
	for _, battle in self._battles do
		local i = table.find(battle.Spectators, player)
		if i then
			table.remove(battle.Spectators, i)
		end
	end
end

---------------------------------------------------------------- Results

-- Facts about how a side fought, for Person 4's achievements: the last game's ending, the whole series' counts.
local function report(battle: any, side: string): any
	local last = battle.Games[#battle.Games]
	local r = {
		KO = last.EndReason == "KO" and last.Winner == side,
		HealthLeft = math.clamp(last.FinalHealth[side] / math.max(last.StartHealth[side], 1), 0, 1),
		Seconds = last.Duration,
		Crits = 0, Dodges = 0, Whiffs = 0,
	}
	local other = if side == "A" then "B" else "A"
	for _, g in battle.Games do
		if g.Totals then
			r.Crits += g.Totals[side].Crits
			r.Dodges += g.Totals[side].Dodges
			r.Whiffs += g.Totals[side].Misses + g.Totals[other].Dodges
		end
	end
	return r
end

local function score(winner: string, side: string): number
	return if winner == "Draw" then 0.5 elseif winner == side then 1 else 0
end

function BattleService:_notify(player: any, outcome: any)
	if self._onFinished then
		local ok, err = pcall(self._onFinished, player, outcome)
		if not ok then
			warn("[BattleService] OnBattleFinished failed: " .. tostring(err))
		end
	end
end

-- Applies results, tells everyone watching, and frees the players. reason: nil normally, "Forfeit".
function BattleService:_finish(battle: any, reason: string?, forfeitSide: string?)
	if battle.Finished then
		return
	end
	battle.Finished = true
	local winner = battle.Winner
	if forfeitSide then
		winner = if forfeitSide == "A" then "B" else "A"
	end
	local summary: any = { BattleId = battle.Id, Mode = battle.Mode, Winner = winner, Reason = reason or "Normal" }

	if battle.Mode == "Tutorial" then
		-- Nothing to record: no progress, rating or rewards. Person 3's tutorial (and CombatClient) mark it done.
		summary.Tutorial = true
		self:_notify(battle.Players.A, { BattleId = battle.Id, Mode = "Tutorial", Won = winner == "A", Draw = winner == "Draw" })
	elseif battle.Mode == "Pve" then
		local player = battle.Players.A
		local won = winner == "A"
		local firstClear = won and self._robots:RecordPveWin(player, battle.Pve.Level) or false
		summary.Level = battle.Pve.Level
		summary.FirstClear = firstClear
		self:_notify(player, {
			BattleId = battle.Id, Mode = "Pve", Won = won, Draw = winner == "Draw",
			Level = battle.Pve.Level, Tier = battle.Pve.Tier, Boss = battle.Pve.Boss,
			FirstClear = firstClear, DeclaredRewards = if won then battle.Pve.Rewards else nil,
			Report = report(battle, "A"),
		})
	else
		local ranked = battle.Mode == "Ranked"
		local before = {}
		local areas = {}
		for side, player in battle.Players do
			areas[side] = self._robots:GetArea(player)
			before[side] = if areas[side] then areas[side].Pvp.Rating else P.StartRating
		end
		if battle.Saved then
			before.B = battle.Saved.Rating -- the copy's rating when it was saved; it never changes
			summary.Saved = true
		end
		summary.RatingChange = {}
		summary.Division = {}
		for side, player in battle.Players do
			local other = if side == "A" then "B" else "A"
			local s = score(winner, side)
			local after = nil
			if ranked and areas[side] then
				after = Rating.Update(before[side], before[other], s, areas[side].Pvp.Games)
				summary.RatingChange[side] = after - before[side]
				summary.Division[side] = Rating.Division(after)
			end
			-- Recorded for the player who left too, so leaving never dodges a loss.
			self._robots:RecordPvp(player, s, after)
			if after and self._onRating then
				local ok, err = pcall(self._onRating, player, after)
				if not ok then
					warn("[BattleService] OnRatingChanged failed: " .. tostring(err))
				end
			end
			self:_notify(player, {
				BattleId = battle.Id, Mode = battle.Mode, Won = s == 1, Draw = s == 0.5,
				Ranked = ranked, OpponentUserId = if battle.Players[other] then uid(battle.Players[other]) elseif battle.Saved then battle.Saved.UserId else nil,
				Saved = battle.Saved ~= nil, Forfeit = reason == "Forfeit",
				Division = if after then Rating.Division(after) else nil,
				Report = report(battle, side),
			})
		end
	end

	for side, player in battle.Players do
		self._byPlayer[uid(player)] = nil
		if side ~= forfeitSide then
			self:_send_(player, "Combat_BattleFinished", summary)
		end
	end
	for _, spectator in battle.Spectators do
		self:_send_(spectator, "Combat_BattleFinished", summary)
		if self._onWatched and reason == nil then
			local ok, err = pcall(self._onWatched, spectator)
			if not ok then
				warn("[BattleService] OnWatched failed: " .. tostring(err))
			end
		end
	end
	if not battle.Private then
		self:_broadcast_("Combat_FeedFinished", summary)
	end
	self._battles[battle.Id] = nil
end

-- Call about once a second: pairs queued players, finishes battles whose playback is over, expires
-- challenges. Cost grows with players and battles in this server, never with frame rate.
function BattleService:Update(now: number?)
	now = now or self._now()
	for id, c in self._challenges do
		if now >= c.ExpiresAt then
			self._challenges[id] = nil
			self:_send_(c.From, "Combat_ChallengeAnswered", { ChallengeId = id, Accepted = false, Reason = "Expired" })
		end
	end
	self:_matchmake(now :: number)
	for _, battle in self._battles do
		if now >= battle.EndsAt then
			self:_finish(battle)
		end
	end
end

-- Call on PlayerRemoving.
function BattleService:RemovePlayer(player: any)
	if self._saved then
		self._saved:RemovePlayer(player)
	end
	self:LeaveQueue(player)
	self:StopSpectating(player)
	for id, c in self._challenges do
		if c.From == player or c.To == player then
			self._challenges[id] = nil
		end
	end
	local battle = self:GetBattleOf(player)
	if battle == nil then
		return
	end
	if battle.Mode == "Pve" or battle.Mode == "Tutorial" then
		-- Cancelled: no progress, no rewards.
		battle.Finished = true
		self._byPlayer[uid(player)] = nil
		self._battles[battle.Id] = nil
		-- Nobody won, but everyone watching must hear that it is over: spectators and the screens.
		local summary = { BattleId = battle.Id, Mode = battle.Mode, Reason = "Cancelled" }
		for _, spectator in battle.Spectators do
			self:_send_(spectator, "Combat_BattleFinished", summary)
		end
		if not battle.Private then
			self:_broadcast_("Combat_FeedFinished", summary)
		end
		return
	end
	local side = if battle.Players.A == player then "A" else "B"
	self:_finish(battle, "Forfeit", side)
end

return BattleService
