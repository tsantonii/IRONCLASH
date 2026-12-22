--!strict
-- RobotMath
-- Owner: Person 2 (Combat). Pure; safe on client and server.
-- From summed component stats to fight stats and one power number, with the formulas in CombatConfig.Formulas.
-- The server (RobotAssembler) checks its input and then uses exactly this, so what a menu works out is what a robot
-- really gets. Never send a result to the server: it works out its own.
--
--   RobotMath.FromRaw(raw) -> CombatStats        raw = { [StatId] = number }; missing stats count as 0
--   RobotMath.PowerRating(stats) -> number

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

local RobotMath = {}

local F = CombatConfig.Formulas

function RobotMath.FromRaw(given: { [string]: number }): CombatStats
	local raw = table.clone(given)
	for _, stats in CombatConfig.CategoryStats do
		for _, stat in stats do
			raw[stat] = raw[stat] or 0
		end
	end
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
		Raw = raw,
	}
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
function RobotMath.PowerRating(stats: CombatStats): number
	return math.floor(RobotMath.Strength(stats) * 10 + 0.5)
end

-- The same, not rounded.
function RobotMath.Strength(stats: CombatStats): number
	local effectiveHealth = stats.MaxHealth / (1 - stats.ArmorReduction) / (1 - stats.Evasion * 0.5)
	local critFactor = 1 + stats.CritChance * (stats.CritMultiplier - 1)
	local dps = stats.Damage * averageHit(stats) * critFactor / stats.AttackInterval
	return math.sqrt(effectiveHealth * dps)
end

return RobotMath