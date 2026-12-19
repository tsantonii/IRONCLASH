--!strict
--[[
	TournamentService
	Owner: Person 4 (Economy and Progression). Rules, fees and prizes: Config.Tournaments.

	A registration opens every CycleSeconds, at the same clock times on every server. When it closes, entrants
	are checked again, pay the fee, and are drawn into a single-elimination bracket. Person 2's combat fights
	each match; its result decides who advances. Brackets live only on the server.

	  service:GetView() -> View                     registration, running brackets, recent champions (public)
	  service:GetPlayer(player) -> { EntryId?, Wins, Played, History }?
	  service:Join(player) -> (ok, err?)
	      err = "not_loaded" | "closed" | "already_entered" | "full" | "insufficient" | "no_robot" |
	            "rule_style" | "rule_power" | "rule_mutations" | "rule_rarity"
	  service:Leave(player) -> (ok, err?)           before the draw only; nothing was charged yet. err = "not_entered"
	  service:Update()                              call about once a second
	  service:OnOutcome(player, outcome) -> boolean  true = it was a tournament battle (handled here)
	  service:SetNextType(typeId)                   server code: the next registration is this type (special events)
	  service:RemovePlayer(player)                  before their final save
	  service:RefundUnfinished(player)              server shutdown: fees back to players still in a bracket

	Matches: Waiting (both must be ready: here, not in another battle, robot within the rules) -> Fighting -> Done.
	Someone not ready when ReadySeconds runs out loses the match. A battle that never reports back is decided by
	a coin flip after MatchTimeoutSeconds, and so is a match drawn more than MaxDraws times.

	Prizes are paid once, when a player's place is final. Saved in the Tournaments area:
	  { Wins, Played, LastPaid, Day, Sponsored, History = { { At, Type, Place?, Entrants, Credits } } }
	Notice: { Type = "TournamentPrize", Place, Rewards }. Broadcasts go through `announce`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Mutations = require(ReplicatedStorage.Config.Mutations) :: any
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any

local DAY = 86400

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Tournaments
	combat: any, -- TournamentCombat
	season: (number) -> any?, -- SeasonClock
	addPoints: (player: any, points: number) -> (),
	notify: (player: any, payload: any) -> (),
	announce: (view: any, event: any?) -> (), -- to every player in this server
	newId: () -> string,
}

function Class.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_registration = nil :: any,
		_lastSlot = nil :: number?,
		_running = {} :: { any },
		_history = {} :: { any },
		_nextType = nil :: string?,
	}, Class)
end

---------------------------------------------------------------- Rules

local function ruleProblem(rules: any, fighter: any): string?
	if rules.Style and fighter.Style ~= rules.Style then
		return "rule_style"
	end
	if rules.MaxPower and fighter.PowerRating > rules.MaxPower then
		return "rule_power"
	end
	local mutated, rare = 0, 0
	for _, part in fighter.Visual do
		if part.Mutation and part.Mutation ~= Mutations.NONE then
			mutated += 1
		end
		if rules.MinRarity and Rarities.Tiers[part.Rarity].Order >= Rarities.Tiers[rules.MinRarity].Order then
			rare += 1
		end
	end
	if rules.MinMutated and mutated < rules.MinMutated then
		return "rule_mutations"
	end
	if rules.MinRarity and rare < rules.MinRarityCount then
		return "rule_rarity"
	end
	return nil
end

-- Why this player can't be in a tournament of this type right now, or nil.
function Class._entryProblem(self: any, player: any, typeDef: any): string?
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return "not_loaded"
	end
	local fighter = deps.combat:Fighter(player)
	if fighter == nil then
		return "no_robot"
	end
	return ruleProblem(typeDef.Rules, fighter)
end

---------------------------------------------------------------- Registration

function Class._typeFor(self: any, slot: number): string
	local config = self._deps.config
	local id = self._nextType or config.Rotation[slot % #config.Rotation + 1]
	self._nextType = nil
	if config.Types[id].Season then
		local season = self._deps.season(self._deps.core.now())
		if season == nil or season.Def.TournamentId == nil then
			return "Standard"
		end
	end
	return id
end

function Class.SetNextType(self: any, typeId: string)
	assert(self._deps.config.Types[typeId], "unknown tournament type " .. tostring(typeId))
	self._nextType = typeId
end

function Class._openIfDue(self: any, now: number)
	local config = self._deps.config
	local slot = math.floor(now / config.CycleSeconds)
	local closesAt = slot * config.CycleSeconds + config.RegistrationSeconds
	-- A server that starts late in a window waits for the next one instead of opening a moment before it closes.
	if self._registration or self._lastSlot == slot or closesAt - now < config.RegistrationSeconds / 4 then
		return
	end
	if not self._deps.combat:Available() then
		return
	end
	self._lastSlot = slot
	local typeId = self:_typeFor(slot)
	self._registration = { Id = self._deps.newId(), TypeId = typeId, ClosesAt = closesAt, Entrants = {} }
	self:_changed({ Type = "Registration", TournamentType = typeId, ClosesAt = closesAt })
end

-- The player's living entry in a running bracket.
function Class._entryOf(self: any, player: any): (any?, any?)
	for _, t in self._running do
		for _, entrant in t.Entrants do
			if entrant.Player == player and entrant.Alive then
				return t, entrant
			end
		end
	end
	return nil, nil
end

function Class.Join(self: any, player: any): (boolean, string?)
	local deps: Deps = self._deps
	local reg = self._registration
	if not deps.core.isLoaded(player) then
		return false, "not_loaded"
	end
	if reg == nil or deps.core.now() >= reg.ClosesAt or not deps.combat:Available() then
		return false, "closed"
	end
	if table.find(reg.Entrants, player) or self:_entryOf(player) then
		return false, "already_entered"
	end
	if #reg.Entrants >= deps.config.MaxEntrants then
		return false, "full"
	end
	local typeDef = deps.config.Types[reg.TypeId]
	local problem = self:_entryProblem(player, typeDef)
	if problem then
		return false, problem
	end
	if typeDef.Fee > 0 and not deps.core.canAfford(player, "Credits", typeDef.Fee) then
		return false, "insufficient"
	end
	-- _entryProblem asked another system; make sure nothing moved on meanwhile.
	if self._registration ~= reg or table.find(reg.Entrants, player) or #reg.Entrants >= deps.config.MaxEntrants then
		return false, "closed"
	end
	table.insert(reg.Entrants, player)
	self:_changed(nil)
	return true, nil
end

function Class.Leave(self: any, player: any): (boolean, string?)
	local reg = self._registration
	local index = reg and table.find(reg.Entrants, player)
	if not index then
		return false, "not_entered"
	end
	table.remove(reg.Entrants, index)
	self:_changed(nil)
	return true, nil
end

---------------------------------------------------------------- Bracket

-- Closes registration: checks everyone again, charges the fee and draws the bracket.
function Class._draw(self: any)
	local deps: Deps = self._deps
	local core, config = deps.core, deps.config
	local reg = self._registration
	self._registration = nil
	local typeDef = config.Types[reg.TypeId]

	local ready = {}
	for _, player in reg.Entrants do
		local problem = self:_entryProblem(player, typeDef)
		if problem == nil and typeDef.Fee > 0 and not core.canAfford(player, "Credits", typeDef.Fee) then
			problem = "insufficient"
		end
		if problem == nil then
			table.insert(ready, player)
		elseif core.isLoaded(player) then
			deps.notify(player, { Type = "TournamentDropped", Reason = problem })
		end
	end
	if #ready < config.MinEntrants then
		self:_changed({ Type = "Cancelled", TournamentType = reg.TypeId })
		return
	end

	-- Nothing yields from here until every fee is taken.
	local entrants = {}
	for _, player in ready do
		if typeDef.Fee == 0 or core.spend(player, "Credits", typeDef.Fee, "TournamentFee:" .. reg.TypeId) then
			table.insert(entrants, { Player = player, UserId = player.UserId, Name = player.DisplayName or player.Name, Alive = true, Fought = false })
		end
	end
	if #entrants < config.MinEntrants then
		-- Someone's money moved while robots were being checked: nobody pays for a cup that isn't played.
		for _, entrant in entrants do
			if typeDef.Fee > 0 then
				core.add(entrant.Player, "Credits", typeDef.Fee, "Refund:TournamentFee")
			end
		end
		self:_changed({ Type = "Cancelled", TournamentType = reg.TypeId })
		return
	end
	core.rng:Shuffle(entrants)

	local t = {
		Id = reg.Id,
		TypeId = reg.TypeId,
		Entrants = entrants,
		FeePool = math.floor(typeDef.Fee * #entrants * config.FeeShare),
		SponsorPool = config.SponsorPerEntrant * #entrants,
		Round = 0,
		Matches = {},
		NextRoundAt = nil :: number?,
		Finished = false,
	}
	table.insert(self._running, t)

	-- Byes fill the bracket up to a power of two, all in the first round.
	local size = 1
	while size < #entrants do
		size *= 2
	end
	local byes = size - #entrants
	local slots, taken = {}, 0
	for i = 1, size / 2 do
		taken += 1
		local a = entrants[taken]
		local b = nil
		if i > byes then
			taken += 1
			b = entrants[taken]
		end
		table.insert(slots, { A = a, B = b })
	end
	self:_startRound(t, slots)
	self:_changed({ Type = "Started", TournamentType = t.TypeId, Entrants = #entrants })
end

-- pairs_: { { A = entrant?, B = entrant? } }. A missing side is a walkover.
function Class._startRound(self: any, t: any, pairs_: { any })
	t.Round += 1
	t.NextRoundAt = nil
	t.Matches = {}
	local readyBy = self._deps.core.now() + self._deps.config.ReadySeconds
	for _, p in pairs_ do
		table.insert(t.Matches, { A = p.A, B = p.B, State = "Waiting", ReadyBy = readyBy, Draws = 0, Winner = nil, BattleId = nil, EndsBy = nil })
	end
	for _, match in t.Matches do
		if match.A == nil or match.B == nil then
			self:_decide(t, match, match.A or match.B, "Bye")
		end
	end
end

-- winner may be nil: neither side turned up.
function Class._decide(self: any, t: any, match: any, winner: any?, reason: string)
	if match.State == "Done" then
		return
	end
	match.State = "Done"
	match.Winner = winner
	match.Reason = reason
	match.BattleId = nil
	local place = if winner == nil then nil elseif #t.Matches == 1 then 2 elseif #t.Matches == 2 then 3 else nil
	for _, entrant in { match.A or false, match.B or false } :: { any } do
		if entrant and entrant ~= winner then
			entrant.Alive = false
			self:_settle(t, entrant, place)
		end
	end
	for _, m in t.Matches do
		if m.State ~= "Done" then
			return
		end
	end
	if #t.Matches == 1 then
		self:_finish(t, winner)
	else
		t.NextRoundAt = self._deps.core.now() + self._deps.config.RoundGapSeconds
	end
end

function Class._finish(self: any, t: any, champion: any?)
	if t.Finished then
		return
	end
	t.Finished = true
	if champion then
		champion.Alive = false
		self:_settle(t, champion, 1)
	end
	local record = { At = self._deps.core.now(), TournamentType = t.TypeId, Entrants = #t.Entrants, Champion = champion and champion.Name, ChampionUserId = champion and champion.UserId }
	table.insert(self._history, 1, record)
	while #self._history > self._deps.config.HistorySize do
		table.remove(self._history)
	end
	local index = table.find(self._running, t)
	if index then
		table.remove(self._running, index)
	end
	self:_changed({ Type = "Finished", TournamentType = t.TypeId, Champion = record.Champion, Entrants = record.Entrants })
end

-- Records the result and pays the prize, once, when a player's place is final.
function Class._settle(self: any, t: any, entrant: any, place: number?)
	local deps: Deps = self._deps
	local core, config = deps.core, deps.config
	local player = entrant.Player
	if entrant.Settled or not core.isLoaded(player) then
		return
	end
	entrant.Settled = true
	local share = if place then config.Shares[place] or 0 else 0
	local official = #t.Entrants >= config.RecordEntrants
	local typeDef = config.Types[t.TypeId]
	local today = math.floor(core.now() / DAY)
	local rewards: { [string]: number } = {}
	local paid = false
	core.update(player, "Tournaments", function(area)
		if area.LastPaid == t.Id then
			return area
		end
		area.LastPaid = t.Id
		paid = true
		if area.Day ~= today then
			area.Day, area.Sponsored = today, 0
		end
		-- Fees come back as prizes without limit; money the game adds is limited per day.
		rewards.Credits = math.floor(t.FeePool * share)
		if share > 0 and area.Sponsored < config.MaxSponsoredPerDay then
			area.Sponsored += 1
			rewards.Credits += math.floor(t.SponsorPool * share)
			if official then
				rewards.Cores = if place == 1 then config.ChampionCores else 0
				rewards.EventTokens = typeDef.EventTokens and typeDef.EventTokens[place] or 0
			end
		end
		if entrant.Fought then
			area.Played = (area.Played or 0) + 1
		end
		if place == 1 and official then
			area.Wins = (area.Wins or 0) + 1
		end
		area.History = area.History or {}
		table.insert(area.History, 1, { At = core.now(), Type = t.TypeId, Place = place, Entrants = #t.Entrants, Credits = rewards.Credits })
		while #area.History > config.HistorySize do
			table.remove(area.History)
		end
		return area
	end)
	if not paid then
		return
	end
	for currency, amount in rewards do
		if amount > 0 then
			core.add(player, currency, amount, "TournamentPrize:" .. t.TypeId)
		end
	end
	if official and place and config.Points[place] then
		deps.addPoints(player, config.Points[place])
	end
	deps.notify(player, { Type = "TournamentPrize", Place = place, Rewards = rewards })
end

---------------------------------------------------------------- Running

function Class._sideReady(self: any, t: any, entrant: any): boolean
	return not entrant.Gone
		and not self._deps.combat:IsBusy(entrant.Player)
		and self:_entryProblem(entrant.Player, self._deps.config.Types[t.TypeId]) == nil
end

function Class._updateMatch(self: any, t: any, match: any, now: number)
	local deps: Deps = self._deps
	if match.State == "Fighting" then
		if now >= match.EndsBy then
			deps.core.log(`[Tournaments] {t.Id}: a battle never reported back; decided by coin flip`)
			self:_decide(t, match, if deps.core.rng:NextInteger(1, 2) == 1 then match.A else match.B, "Timeout")
		end
		return
	elseif match.State ~= "Waiting" then
		return
	end
	local a, b = match.A, match.B
	if a.Gone or b.Gone then
		self:_decide(t, match, if not a.Gone then a elseif not b.Gone then b else nil, "Walkover")
		return
	end
	local aReady, bReady = self:_sideReady(t, a), self:_sideReady(t, b)
	if aReady and bReady then
		local battleId, reason = deps.combat:Start(a.Player, b.Player, deps.config.BestOf)
		if battleId then
			match.State = "Fighting"
			match.BattleId = battleId
			match.EndsBy = now + deps.config.MatchTimeoutSeconds
			a.Fought, b.Fought = true, true
			self:_changed(nil)
			return
		end
		if not match.Logged then
			match.Logged = true -- it is tried again every second until ReadyBy
			deps.core.log(`[Tournaments] {t.Id}: battle didn't start: {tostring(reason)}`)
		end
	end
	if now >= match.ReadyBy then
		if aReady and bReady then
			-- Combat refused although both were ready: nobody's fault.
			self:_decide(t, match, if deps.core.rng:NextInteger(1, 2) == 1 then a else b, "Timeout")
		else
			self:_decide(t, match, if aReady then a elseif bReady then b else nil, "NotReady")
		end
	end
end

function Class.Update(self: any)
	local deps: Deps = self._deps
	if not deps.config.Enabled then
		return
	end
	local now = deps.core.now()
	if self._registration and now >= self._registration.ClosesAt then
		self:_draw()
	end
	self:_openIfDue(now)
	for _, t in table.clone(self._running) do
		if t.NextRoundAt then
			if now >= t.NextRoundAt then
				local pairs_ = {}
				for i = 1, #t.Matches, 2 do
					table.insert(pairs_, { A = t.Matches[i].Winner, B = t.Matches[i + 1].Winner })
				end
				self:_startRound(t, pairs_)
				self:_changed(nil)
			end
		else
			for _, match in table.clone(t.Matches) do
				self:_updateMatch(t, match, now)
			end
		end
	end
end

function Class.OnOutcome(self: any, player: any, outcome: any): boolean
	if type(outcome) ~= "table" or outcome.Mode ~= "Tournament" then
		return false
	end
	for _, t in self._running do
		for _, match in t.Matches do
			if match.State == "Fighting" and match.BattleId == outcome.BattleId then
				local side = if match.A.Player == player then match.A elseif match.B.Player == player then match.B else nil
				if side == nil then
					return true
				end
				local other = if side == match.A then match.B else match.A
				if outcome.Draw then
					match.Draws += 1
					match.BattleId = nil -- the other player's report of the same draw is ignored
					if match.Draws > self._deps.config.MaxDraws then
						self:_decide(t, match, if self._deps.core.rng:NextInteger(1, 2) == 1 then side else other, "CoinFlip")
					else
						match.State = "Waiting"
						match.ReadyBy = self._deps.core.now() + self._deps.config.ReadySeconds
					end
				else
					self:_decide(t, match, if outcome.Won then side else other, if outcome.Forfeit then "Forfeit" else "Battle")
				end
				self:_changed(nil)
				return true
			end
		end
	end
	return true -- already decided (the second player's report, or a battle that timed out)
end

function Class.RemovePlayer(self: any, player: any)
	self:Leave(player)
	local _, entrant = self:_entryOf(player)
	if entrant then
		-- A fight in progress is a forfeit, reported by combat. Anything later is a walkover.
		entrant.Gone = true
	end
end

function Class.RefundUnfinished(self: any, player: any)
	local t, entrant = self:_entryOf(player)
	if t and entrant and not entrant.Settled then
		entrant.Settled = true
		local fee = self._deps.config.Types[t.TypeId].Fee
		if fee > 0 and self._deps.core.isLoaded(player) then
			self._deps.core.add(player, "Credits", fee, "Refund:TournamentFee")
		end
	end
end

---------------------------------------------------------------- Views

local function side(entrant: any): any
	return if entrant then { UserId = entrant.UserId, Name = entrant.Name } else nil
end

function Class.GetView(self: any): any
	local config = self._deps.config
	local now = self._deps.core.now()
	local reg = self._registration
	local registration = nil
	if reg then
		local typeDef = config.Types[reg.TypeId]
		local entrants = {}
		for _, player in reg.Entrants do
			table.insert(entrants, { UserId = player.UserId, Name = player.DisplayName or player.Name })
		end
		registration = {
			Id = reg.Id, TournamentType = reg.TypeId, DisplayName = typeDef.DisplayName, Description = typeDef.Description,
			Fee = typeDef.Fee, Rules = typeDef.Rules, ClosesAt = reg.ClosesAt, Entrants = entrants,
			MinEntrants = config.MinEntrants, MaxEntrants = config.MaxEntrants,
		}
	end
	local running = {}
	for _, t in self._running do
		local matches = {}
		for _, m in t.Matches do
			table.insert(matches, {
				A = side(m.A), B = side(m.B), State = m.State, BattleId = m.BattleId, -- BattleId: for spectating
				WinnerUserId = m.Winner and m.Winner.UserId, Reason = m.Reason, ReadyBy = m.ReadyBy,
			})
		end
		table.insert(running, {
			Id = t.Id, TournamentType = t.TypeId, DisplayName = config.Types[t.TypeId].DisplayName, Round = t.Round,
			Entrants = #t.Entrants, Matches = matches,
		})
	end
	return {
		Enabled = config.Enabled and self._deps.combat:Available(),
		Registration = registration,
		NextOpensAt = (math.floor(now / config.CycleSeconds) + 1) * config.CycleSeconds,
		Running = running,
		History = table.clone(self._history),
	}
end

function Class.GetPlayer(self: any, player: any): any?
	local area = self._deps.core.area(player, "Tournaments")
	if area == nil then
		return nil
	end
	local t = self:_entryOf(player)
	local reg = self._registration
	return {
		EntryId = if t then t.Id elseif reg and table.find(reg.Entrants, player) then reg.Id else nil,
		Wins = area.Wins or 0,
		Played = area.Played or 0,
		History = area.History or {},
	}
end

function Class._changed(self: any, event: any?)
	self._deps.announce(self:GetView(), event)
end

return { new = Class.new, Class = Class, ruleProblem = ruleProblem }
