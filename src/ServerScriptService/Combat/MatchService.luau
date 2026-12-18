--!strict
-- MatchService
-- Owner: Person 2 (Combat)
-- Server-only. Starts fights: a player's active robot against a PvE opponent, or two players' active
-- robots against each other. The server picks the seed and simulates the whole fight at once; clients
-- only receive the result and play it back with ReplicatedStorage.Shared.Combat.MatchPlayback.
--
-- Dependencies are passed to MatchService.new(deps), like RobotService:
--   Robots           a RobotService (GetRobots, GetStats)
--   OnMatchFinished  optional; called once per player with the outcome, for rewards and progression
--                    (Person 4). Called right away, because the result is already decided.
--   Now, NewSeed     optional, for tests (default os.clock and a random integer)
--
-- A player is "busy" while their last fight is still playing back, and can't start another. That stops
-- players skipping the fight to farm rewards faster. Busy time = duration / PlaybackSpeed + a short gap.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatTypes = require(script.Parent.CombatTypes)
local MatchSimulator = require(script.Parent.MatchSimulator)
local PveOpponents = require(script.Parent.PveOpponents)
local StatCalculator = require(script.Parent.StatCalculator)

type MatchResult = CombatTypes.MatchResult
type Side = CombatTypes.Side

-- What one player is told about a fight. Mode "Pve" or "Pvp"; YourSide says which robot is theirs.
export type MatchInfo = {
	MatchId: string,
	Mode: "Pve" | "Pvp",
	YourSide: Side,
	Opponent: { DisplayName: string, PowerRating: number, Level: number?, UserId: number? },
	Result: MatchResult,
}

-- What OnMatchFinished receives for each player in the fight.
export type MatchOutcome = {
	MatchId: string,
	Mode: "Pve" | "Pvp",
	Won: boolean,
	Draw: boolean,
	EndReason: string,
	PveLevel: number?, -- the PvE level fought, for PvE
	OpponentUserId: number?, -- for PvP
}

export type Dependencies = {
	Robots: any,
	OnMatchFinished: ((player: any, outcome: MatchOutcome) -> ())?,
	Now: (() -> number)?,
	NewSeed: (() -> number)?,
}

local MatchService = {}
MatchService.__index = MatchService

function MatchService.new(deps: Dependencies)
	assert(type(deps) == "table" and deps.Robots, "MatchService.new needs a RobotService as deps.Robots")
	local self = setmetatable({}, MatchService)
	self._robots = deps.Robots
	self._onFinished = deps.OnMatchFinished
	self._now = deps.Now or os.clock
	local rng = Random.new()
	self._newSeed = deps.NewSeed or function()
		return rng:NextInteger(1, 2 ^ 31 - 1)
	end
	self._busyUntil = {} :: { [any]: number }
	self._matchCount = 0
	return self
end

local function playerKey(player: any): any
	return if type(player) == "table" or typeof(player) == "Instance" then player.UserId else player
end

-- Seconds until the player can start another fight (0 if they can now).
function MatchService:GetBusyTime(player: any): number
	local untilTime = self._busyUntil[playerKey(player)]
	if untilTime == nil then
		return 0
	end
	return math.max(0, untilTime - self._now())
end

function MatchService:IsBusy(player: any): boolean
	return self:GetBusyTime(player) > 0
end

-- Stats of the player's active robot, or nil and a reason.
function MatchService:_activeStats(player: any): (any, string?, string?)
	local robots = self._robots:GetRobots(player)
	if robots == nil then
		return nil, "NoData"
	end
	local robotId = robots.ActiveRobotId
	if robotId == nil then
		return nil, "NoActiveRobot"
	end
	local stats, reason = self._robots:GetStats(player, robotId)
	if stats == nil then
		return nil, "RobotIncomplete:" .. tostring(reason)
	end
	return stats, nil, robots.List[robotId].Name
end

function MatchService:_finish(player: any, result: MatchResult)
	local settings = CombatConfig.Matches
	self._busyUntil[playerKey(player)] = self._now() + result.Duration / settings.PlaybackSpeed + settings.SecondsBetweenMatches
end

function MatchService:_notify(player: any, outcome: MatchOutcome)
	if self._onFinished then
		-- A reward bug must not break the fight for anyone, so errors are reported, not raised.
		local ok, err = pcall(self._onFinished, player, outcome)
		if not ok then
			warn("[MatchService] OnMatchFinished failed: " .. tostring(err))
		end
	end
end

function MatchService:_nextId(): string
	self._matchCount += 1
	return string.format("m%d_%d", self._matchCount, self._newSeed())
end

-- Fights the player's active robot against the PvE opponent at the given level (1 to 50).
-- Returns a MatchInfo for the player, or nil and a reason.
-- Which levels a player has unlocked is a progression rule (Person 4), so it isn't checked here.
function MatchService:StartPveMatch(player: any, level: any): (MatchInfo?, string?)
	local opponent = PveOpponents.Get(level)
	if opponent == nil then
		return nil, "InvalidLevel"
	end
	if self:IsBusy(player) then
		return nil, "Busy"
	end
	local stats, reason = self:_activeStats(player)
	if stats == nil then
		return nil, reason
	end
	local result = MatchSimulator.Simulate(stats, opponent.Stats, self._newSeed())
	local matchId = self:_nextId()
	self:_finish(player, result)
	self:_notify(player, {
		MatchId = matchId,
		Mode = "Pve",
		Won = result.Winner == "A",
		Draw = result.Winner == "Draw",
		EndReason = result.EndReason,
		PveLevel = opponent.Level,
	})
	return {
		MatchId = matchId,
		Mode = "Pve",
		YourSide = "A",
		Opponent = { DisplayName = opponent.DisplayName, PowerRating = opponent.PowerRating, Level = opponent.Level },
		Result = result,
	}
end

--[[
	Fights two players' active robots. Returns the MatchInfo for each player (A first), or nil and a
	reason. The reason says which player it's about, for example "B:Busy".
	How players agree to fight (challenges, queues) is not decided yet; whatever does that calls this.
]]
function MatchService:StartPvpMatch(playerA: any, playerB: any): (MatchInfo?, MatchInfo? | string?)
	if playerA == nil or playerB == nil or playerKey(playerA) == playerKey(playerB) then
		return nil, "InvalidPlayers"
	end
	local stats: { [Side]: any } = {}
	local names: { [Side]: string } = {}
	for side, player in { A = playerA, B = playerB } do
		if self:IsBusy(player) then
			return nil, side .. ":Busy"
		end
		local s, reason, name = self:_activeStats(player)
		if s == nil then
			return nil, side .. ":" .. tostring(reason)
		end
		stats[side], names[side] = s, name :: string
	end
	local result = MatchSimulator.Simulate(stats.A, stats.B, self._newSeed())
	local matchId = self:_nextId()
	local infos = {}
	for side, player in { A = playerA, B = playerB } do
		local other: Side = if side == "A" then "B" else "A"
		local otherPlayer = if side == "A" then playerB else playerA
		self:_finish(player, result)
		self:_notify(player, {
			MatchId = matchId,
			Mode = "Pvp",
			Won = result.Winner == side,
			Draw = result.Winner == "Draw",
			EndReason = result.EndReason,
			OpponentUserId = otherPlayer.UserId,
		})
		infos[side] = {
			MatchId = matchId,
			Mode = "Pvp",
			YourSide = side,
			Opponent = { DisplayName = names[other], PowerRating = StatCalculator.PowerRating(stats[other]), UserId = otherPlayer.UserId },
			Result = result,
		}
	end
	return infos.A, infos.B
end

-- Forget a player who left.
function MatchService:RemovePlayer(player: any)
	self._busyUntil[playerKey(player)] = nil
end

return MatchService
