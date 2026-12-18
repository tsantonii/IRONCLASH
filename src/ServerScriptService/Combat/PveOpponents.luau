--!strict
-- PveOpponents
-- Owner: Person 2 (Combat)
-- Builds the computer-controlled opponents for PvE fights, one per level (1 to CombatConfig.Pve.MaxLevel).
-- Opponents are generated from CombatConfig.Pve, so balancing is done in config, not here.
-- Pure: no player data or randomness. The same level always gives the same opponent.
--
-- Rewards for beating a level belong to Person 4 (economy) and are not part of this module.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatTypes = require(script.Parent.CombatTypes)
local StatCalculator = require(script.Parent.StatCalculator)

type RobotStats = CombatTypes.RobotStats

export type Opponent = {
	Id: string, -- "pve_<level>", stable across versions as long as MaxLevel doesn't shrink
	Level: number,
	DisplayName: string,
	FightingStyle: string,
	Stats: RobotStats, -- final stats, style already applied
	PowerRating: number,
}

local PveOpponents = {}

local function round1(value: number): number
	return math.floor(value * 10 + 0.5) / 10
end

local function isValidLevel(level: any): boolean
	return type(level) == "number" and level == math.floor(level) and level >= 1 and level <= CombatConfig.Pve.MaxLevel
end

--[[
	Returns the opponent for a level, or nil and "InvalidLevel" if the level isn't a whole number
	from 1 to MaxLevel. Levels usually come from player progress, so bad input is handled, not thrown.
]]
function PveOpponents.Get(level: number): (Opponent?, string?)
	if not isValidLevel(level) then
		return nil, "InvalidLevel"
	end

	local pve = CombatConfig.Pve
	local steps = level - 1
	local baseStats: RobotStats = {
		Health = round1(pve.StartStats.Health * pve.HealthGrowth ^ steps),
		Power = round1(pve.StartStats.Power * pve.PowerGrowth ^ steps),
		Defense = round1(pve.StartStats.Defense + pve.DefensePerLevel * steps),
		Speed = round1(pve.StartStats.Speed + pve.SpeedPerLevel * steps),
	}

	local style = pve.StyleCycle[(steps % #pve.StyleCycle) + 1]
	local stats = StatCalculator.ApplyStyle(baseStats, style)
	assert(stats, "PveOpponents: StyleCycle contains a style missing from FightingStyles: " .. style)

	local nameIndex = (steps % #pve.Names) + 1
	local mark = math.floor(steps / #pve.Names) + 1
	local name = pve.Names[nameIndex]
	if mark > 1 then
		name = name .. " Mk " .. mark
	end

	return {
		Id = "pve_" .. level,
		Level = level,
		DisplayName = name,
		FightingStyle = style,
		Stats = stats,
		PowerRating = StatCalculator.PowerRating(stats),
	}
end

--[[
	The highest level whose opponent's power rating is at or below the given rating, for suggesting a fair fight.
	Returns 1 when even the level 1 opponent is stronger.
]]
function PveOpponents.SuggestLevel(powerRating: number): number
	local best = 1
	for level = 1, CombatConfig.Pve.MaxLevel do
		local opponent = PveOpponents.Get(level)
		if opponent and opponent.PowerRating <= powerRating then
			best = level
		else
			break
		end
	end
	return best
end

return PveOpponents
