--!strict
-- RobotAssembler
-- Owner: Person 2 (Combat). Pure logic.
-- Turns a robot's five components into the fight stats the BattleEngine uses, with the formulas in
-- Shared.Combat.RobotMath. Never trusts its input: missing categories, unknown stats, negative,
-- NaN, infinite or absurd values are rejected.
--
--   RobotAssembler.Build(parts, buff?) -> (CombatStats?, reason?)
--     buff: the player's controller (Config.Controllers), 0.15 = every stat but Weight 15% higher
--     parts: { [Category]: { Stats = { [StatId]: number }, ... } }
--     (Core's LoadoutService.GetActiveLoadout returns exactly this shape: ComponentInstances)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local RobotMath = require(ReplicatedStorage.Shared.Combat.RobotMath)

export type CombatStats = RobotMath.CombatStats

local RobotAssembler = {}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Sums the component stats per stat id, validating everything. Returns (raw, nil) or (nil, reason).
function RobotAssembler.SumStats(parts: any): ({ [string]: number }?, string?)
	if type(parts) ~= "table" then
		return nil, "InvalidInput"
	end
	for key in parts do
		if CombatConfig.CategoryStats[key] == nil then
			return nil, "UnknownCategory:" .. tostring(key)
		end
	end
	local raw: { [string]: number } = {}
	for _, category in CombatConfig.Categories do
		local component = parts[category]
		if type(component) ~= "table" or type(component.Stats) ~= "table" then
			return nil, "MissingCategory:" .. category
		end
		local allowed = {}
		for _, stat in CombatConfig.CategoryStats[category] do
			allowed[stat] = true
		end
		for stat, value in component.Stats do
			if not allowed[stat] then
				return nil, "UnknownStat:" .. tostring(stat)
			end
			if not finite(value) or value < 0 or value > CombatConfig.MaxStatValue then
				return nil, "InvalidStatValue:" .. tostring(stat)
			end
		end
		for _, stat in CombatConfig.CategoryStats[category] do
			raw[stat] = (component.Stats[stat] or 0)
		end
	end
	return raw
end

-- The formulas are in Shared.Combat.RobotMath, so menus show the same numbers.
RobotAssembler.FromRaw = RobotMath.FromRaw
RobotAssembler.PowerRating = RobotMath.PowerRating

function RobotAssembler.Build(parts: any, buff: number?): (CombatStats?, string?)
	local raw, reason = RobotAssembler.SumStats(parts)
	if not raw then
		return nil, reason
	end
	if buff and buff > 0 then
		for stat, value in raw do
			if stat ~= "Weight" then
				raw[stat] = value * (1 + buff)
			end
		end
	end
	return RobotAssembler.FromRaw(raw)
end

--[[
	Competitive ruleset: scales health and damage so a robot's rating moves toward the target by
	`strength` (0 = unchanged, 1 = exactly the target). Everything else (speed, crits, dodges, style,
	abilities) is untouched, so the build still matters but paid or grinded power matters less.
]]
function RobotAssembler.Normalize(stats: CombatStats, target: number, strength: number): CombatStats
	local rating = RobotAssembler.PowerRating(stats)
	if rating <= 0 then
		return stats
	end
	local scale = (target / rating) ^ strength
	local result = table.clone(stats)
	result.MaxHealth *= scale
	result.Damage *= scale
	return result
end

return RobotAssembler
