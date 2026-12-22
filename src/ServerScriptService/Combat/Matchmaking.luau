--!strict
-- Matchmaking
-- Owner: Person 2 (Combat). Pure logic: who may meet whom in the Casual queue.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local P = CombatConfig.Pvp

local Matchmaking = {}

local function isBeginner(entry: any): boolean
	return entry.PveCleared < P.BeginnerPveLevel or entry.Games < P.BeginnerGames
end

local function ratioOf(a: any, b: any): number
	return math.max(a.Power, b.Power) / math.max(1, math.min(a.Power, b.Power))
end

--[[
	Whether two queued players may be matched. entry = { Power, PveCleared, Games, WaitedSeconds }.
	The limit widens the longer the less-patient player has waited. Beginners are never matched with a
	robot more than BeginnerMaxPowerRatio times stronger, however long they wait.
]]
function Matchmaking.Compatible(a: any, b: any): boolean
	local ratio = ratioOf(a, b)
	if (isBeginner(a) or isBeginner(b)) and ratio > P.BeginnerMaxPowerRatio then
		return false
	end
	local waited = math.min(a.WaitedSeconds, b.WaitedSeconds)
	return ratio <= math.min(P.MaxPowerRatio, P.PowerRatio + P.PowerRatioGrowth * waited)
end

-- Lower is a better match; used to pick the best partner among compatible ones.
function Matchmaking.Score(a: any, b: any): number
	return ratioOf(a, b) - 1
end

return Matchmaking