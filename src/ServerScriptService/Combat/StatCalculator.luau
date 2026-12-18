--!strict
-- StatCalculator
-- Owner: Person 2 (Combat)
-- Works out a robot's combat stats from the component definitions in its slots
-- (SHARED_CONTRACTS.md section 8.5). Pure functions: no player data, no services, no randomness.
--
--   stat = CombatConfig.BaseStats[stat] + sum over slots of (definition.Stats[stat] * rarity multiplier)
--
-- Used by RobotService (not built yet) and by MatchSimulator.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatTypes = require(script.Parent.CombatTypes)

type ComponentDefinition = CombatTypes.ComponentDefinition
type RobotStats = CombatTypes.RobotStats

local StatCalculator = {}

local isSlot: { [string]: boolean } = {}
for _, slot in CombatConfig.Slots do
	isSlot[slot] = true
end

local function isValidStatValue(value: any): boolean
	-- Finite and not negative. (value ~= value catches NaN.)
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

--[[
	Calculates a robot's stats.

	definitionsBySlot: the component definition in each slot, keyed by slot name,
	for example { Head = headDefinition, Torso = torsoDefinition, ... }.

	Returns the stats, or nil and a reason when the robot can't fight:
	  "InvalidInput", "MissingSlot:<slot>", "UnknownSlot:<key>", "WrongSlot:<slot>",
	  "UnknownRarity:<rarity>", "UnknownStat:<stat>", "InvalidStatValue:<stat>"
]]
function StatCalculator.Calculate(definitionsBySlot: { [string]: ComponentDefinition }): (RobotStats?, string?)
	if type(definitionsBySlot) ~= "table" then
		return nil, "InvalidInput"
	end

	for key in definitionsBySlot do
		if type(key) ~= "string" or not isSlot[key] then
			return nil, "UnknownSlot:" .. tostring(key)
		end
	end

	local totals: { [string]: number } = table.clone(CombatConfig.BaseStats) :: any

	for _, slot in CombatConfig.Slots do
		local definition = definitionsBySlot[slot]
		if definition == nil then
			return nil, "MissingSlot:" .. slot
		end
		if type(definition) ~= "table" then
			return nil, "InvalidInput"
		end
		if definition.Slot ~= slot then
			return nil, "WrongSlot:" .. slot
		end

		local multiplier = CombatConfig.RarityMultiplier[definition.Rarity]
		if multiplier == nil then
			return nil, "UnknownRarity:" .. tostring(definition.Rarity)
		end

		if type(definition.Stats) ~= "table" then
			return nil, "InvalidInput"
		end
		for statName, value in definition.Stats do
			if totals[statName] == nil then
				return nil, "UnknownStat:" .. tostring(statName)
			end
			if not isValidStatValue(value) then
				return nil, "InvalidStatValue:" .. tostring(statName)
			end
			totals[statName] += value * multiplier
		end
	end

	return {
		Health = totals.Health,
		Power = totals.Power,
		Defense = totals.Defense,
		Speed = totals.Speed,
	}
end

--[[
	Applies a fighting style to calculated stats and returns new stats (the input is not changed).
	styleId: a key of CombatConfig.FightingStyles, e.g. "Brawler". Nil means the default style.
	Returns nil and "UnknownStyle:<id>" for a style that doesn't exist.
]]
function StatCalculator.ApplyStyle(stats: RobotStats, styleId: string?): (RobotStats?, string?)
	local id = styleId or CombatConfig.DefaultFightingStyle
	local style = CombatConfig.FightingStyles[id]
	if style == nil then
		return nil, "UnknownStyle:" .. tostring(id)
	end
	local multipliers = style.Multipliers
	return {
		Health = stats.Health * (multipliers.Health or 1),
		Power = stats.Power * (multipliers.Power or 1),
		Defense = stats.Defense * (multipliers.Defense or 1),
		Speed = stats.Speed * (multipliers.Speed or 1),
	}
end

-- Fraction of incoming damage a Defense value blocks: 0 at Defense 0, 0.5 at DefenseHalfPoint, never 1.
function StatCalculator.DamageReduction(defense: number): number
	if defense <= 0 then
		return 0
	end
	return defense / (defense + CombatConfig.Match.DefenseHalfPoint)
end

-- Attacks per second for a Speed value, clamped to the limits in CombatConfig.Match.
function StatCalculator.AttacksPerSecond(speed: number): number
	local match = CombatConfig.Match
	local perSecond = speed / match.SpeedWindow
	return math.clamp(perSecond, match.MinAttacksPerSecond, match.MaxAttacksPerSecond)
end

-- Chance (0 to 1) that an attacker's punch misses a target, from both robots' Speed.
function StatCalculator.MissChance(attackerSpeed: number, targetSpeed: number): number
	local match = CombatConfig.Match
	local chance = match.MissChance + (targetSpeed - attackerSpeed) * match.MissChancePerSpeed
	return math.clamp(chance, match.MinMissChance, match.MaxMissChance)
end

--[[
	One number summing up how strong a robot is, for leaderboards and matchmaking.
	It is the geometric mean of how much damage the robot can take and how fast it deals damage,
	so a robot needs both to score well. Higher is stronger; it is not a win guarantee.
]]
function StatCalculator.PowerRating(stats: RobotStats): number
	local effectiveHealth = stats.Health / (1 - StatCalculator.DamageReduction(stats.Defense))
	local damagePerSecond = stats.Power * StatCalculator.AttacksPerSecond(stats.Speed)
	return math.floor(math.sqrt(effectiveHealth * damagePerSecond) * 10 + 0.5)
end

return StatCalculator
