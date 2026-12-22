--!strict
-- RobotAssembler
-- Owner: Person 2 (Combat). Pure logic.
-- Turns a robot's five components into the fight stats the BattleEngine uses, with every formula
-- from CombatConfig.Formulas. Never trusts its input: missing categories, unknown stats, negative,
-- NaN, infinite or absurd values are rejected.
--
--   RobotAssembler.Build(parts, buff?) -> (CombatStats?, reason?)
--     buff: the player's controller (Config.Controllers), 0.15 = every stat but Weight 15% higher
--     parts: { [Category]: { Stats = { [StatId]: number }, ... } }
--     (Core's LoadoutService.GetActiveLoadout returns exactly this shape: ComponentInstances)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

export type CombatStats = {
	MaxHealth: number,
	Damage: number,
	AttackInterval: number,
	ArmorReduction: number, -- 0..MaxArmorReduction, applied to punches
	Resistance: number, -- 0..MaxResistance, applied to ability damage and disruption
	HitBonus: number, -- added to BaseHitChance
	Evasion: number, -- subtracted from the attacker's hit chance
	CritChance: number,
	CritMultiplier: number,
	MaxEnergy: number,
	EnergyRegen: number, -- per second
	CostMultiplier: number,
	CooldownMultiplier: number,
	StaggerResist: number, -- 0..1
	Weight: number, -- for presentation (knockback) and Heavy styles
	Raw: { [string]: number }, -- summed component stats, for UI
}

local RobotAssembler = {}

local F = CombatConfig.Formulas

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

-- Fight stats from summed component stats.
function RobotAssembler.FromRaw(raw: { [string]: number }): CombatStats
	local weight = raw.Weight
	local intervalBase = F.BaseAttackInterval / (1 + raw.AttackSpeed * F.AttackSpeedFactor)
	local slowdown = 1 + math.max(0, weight - F.WeightSlowdownStart) * F.WeightSlowdownPerPoint
	return {
		MaxHealth = F.BaseHealth + raw.Durability * F.HealthPerDurability + weight * F.HealthPerWeight,
		Damage = F.BaseDamage + raw.Power * F.DamagePerPower + weight * F.DamagePerWeight,
		AttackInterval = math.clamp(intervalBase * slowdown, F.MinAttackInterval, F.MaxAttackInterval),
		ArmorReduction = math.min(F.MaxArmorReduction, raw.Armor / (raw.Armor + F.ArmorHalfPoint)),
		Resistance = math.min(F.MaxResistance, raw.Resistance / (raw.Resistance + F.ResistanceHalfPoint)),
		HitBonus = (raw.Accuracy - F.AccuracyPivot) * F.HitPerAccuracy,
		Evasion = math.min(F.MaxEvasion, raw.Reaction * F.EvasionPerReaction),
		CritChance = math.min(F.MaxCritChance, F.BaseCritChance + raw.CritChance * F.CritPerStat),
		CritMultiplier = F.CritMultiplier,
		MaxEnergy = math.max(1, raw.Energy),
		EnergyRegen = F.BaseEnergyRegen + raw.Efficiency * F.RegenPerEfficiency,
		CostMultiplier = math.max(F.MinCostMultiplier, 1 - raw.Efficiency * F.CostReductionPerEfficiency),
		CooldownMultiplier = math.max(F.MinCooldownMultiplier, 1 / (1 + raw.AbilityRate * F.CooldownReductionPerAbilityRate)),
		StaggerResist = raw.Stability / (raw.Stability + F.StaggerHalfPoint),
		Weight = weight,
		Raw = table.clone(raw),
	}
end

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

-- Expected hit chance against an average opponent, for ratings.
local function averageHit(stats: CombatStats): number
	return math.clamp(F.BaseHitChance + stats.HitBonus - 0.05, F.MinHitChance, F.MaxHitChance)
end

--[[
	One number for a robot's strength: sqrt(effective health x damage per second), x10.
	Used for matchmaking, PvE suggestions and the UI. It's a guide, not a promise: styles, abilities
	and matchups mean a lower-rated robot can still win.
]]
function RobotAssembler.PowerRating(stats: CombatStats): number
	local effectiveHealth = stats.MaxHealth / (1 - stats.ArmorReduction) / (1 - stats.Evasion * 0.5)
	local critFactor = 1 + stats.CritChance * (stats.CritMultiplier - 1)
	local dps = stats.Damage * averageHit(stats) * critFactor / stats.AttackInterval
	return math.floor(math.sqrt(effectiveHealth * dps) * 10 + 0.5)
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
