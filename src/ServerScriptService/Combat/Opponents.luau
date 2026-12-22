--!strict
-- Opponents
-- Owner: Person 2 (Combat). Builds PvE opponents from Config.CombatOpponents using the same five-part
-- model and the same stat formula as Core's component generator:
--   stat = lerp(Min, Max, quality) x rarity StatMultiplier   (no mutation on opponents)
-- so an opponent is directly comparable to a player robot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatOpponents = require(ReplicatedStorage.Config.CombatOpponents)
local RobotAssembler = require(script.Parent.RobotAssembler)

local Opponents = {}

-- Core's real component definitions and rarity multipliers (Person 1's config).
local Components = require(ReplicatedStorage.Config.Components) :: any
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
local definitions = Components.Definitions
local multipliers = {}
for id, tier in Rarities.Tiers do
	multipliers[id] = tier.StatMultiplier
end

local function round2(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

-- One opponent part as a ComponentInstance-like table (Stats, plus fields presentation uses).
function Opponents.BuildPart(spec: any): any
	local definition = definitions[spec.DefinitionId]
	assert(definition, "unknown opponent part " .. tostring(spec.DefinitionId))
	local multiplier = multipliers[spec.Rarity]
	assert(multiplier, "unknown rarity " .. tostring(spec.Rarity))
	local stats = {}
	for stat, range in definition.BaseStats do
		stats[stat] = round2((range[1] + (range[2] - range[1]) * spec.Quality) * multiplier)
	end
	return { DefinitionId = spec.DefinitionId, Category = definition.Category, Rarity = spec.Rarity, Stats = stats, Mutation = "None", Variant = "Standard" }
end

-- The boss-only part each boss wears (and drops): Components definitions with Boss = level.
local bossPart: { [number]: string } = {}
for id, definition in definitions do
	if definition.Boss then
		bossPart[definition.Boss] = id
	end
end

local STYLE_LINE = { Heavyweight = "Bastion", Defensive = "Bastion", Technical = "Vector", Aggressor = "Vector", Berserker = "Mk1" }
local FINISHES = { "Carbon", "Chrome", "Neon", "Gilded" }

-- What the opponent looks like. Only looks: its stats come from its Parts. Early robots are worn Mk1s, later
-- ones wear the line that suits their style, and every boss wears its own part.
local function looks(opponent: any): any
	local level = opponent.Level
	local styleLine = STYLE_LINE[opponent.Style] or "Mk1"
	local visual = {}
	for i, category in CombatConfig.Categories do
		local spec = opponent.Parts[category]
		local line = styleLine
		if opponent.Tier == "Training" then
			line = "Mk1"
		elseif opponent.Tier == "Street" then
			line = if (level + i) % 2 == 0 then styleLine else "Mk1"
		elseif opponent.Tier == "Elite" then
			line = if (level + i) % 3 == 0 then "Apex" else styleLine
		elseif opponent.Tier == "Boss" then
			line = if i % 2 == 0 then "Apex" else styleLine
		elseif opponent.Tier == "Champion" then
			line = ({ "Apex", "Obsidian", "Solar" })[(level + i) % 3 + 1]
		end
		local fancy = opponent.Boss or opponent.Tier == "Champion"
		visual[category] = {
			DefinitionId = category .. "_" .. line,
			Rarity = spec.Rarity,
			Variant = if fancy then FINISHES[level % #FINISHES + 1] elseif opponent.Tier == "Street" then "Weathered" else "Standard",
			Mutation = "None",
			Seed = level * 97 + i,
			Condition = math.floor(if opponent.Tier == "Training" then 25 + 60 * spec.Quality else 50 + 45 * spec.Quality),
		}
	end
	local own = bossPart[level]
	if own then
		local category = definitions[own].Category
		visual[category].DefinitionId = own
		visual[category].Variant = "Standard"
	end
	return visual
end

-- Every level past the first few is a real step up from the one before (CombatConfig.Campaign).
local function climb(stats: any, level: number)
	local C = CombatConfig.Campaign
	local steps = math.max(0, level - C.EasyLevels)
	stats.MaxHealth *= 1 + C.HealthPerLevel * steps
	stats.Damage *= 1 + C.DamagePerLevel * steps
end

local cache: { [number]: any } = {}

-- The fighter for a PvE level, ready for BattleEngine.Simulate, plus its config entry.
function Opponents.Get(level: any): (any, any)
	local opponent = CombatOpponents.Get(level)
	if not opponent then
		return nil, nil
	end
	if not cache[level] then
		local parts = {}
		for category, spec in opponent.Parts do
			parts[category] = Opponents.BuildPart(spec)
		end
		local stats = assert(RobotAssembler.Build(parts))
		for _, tier in CombatOpponents.Tiers do
			if tier.Id == opponent.Tier and tier.HealthMult then
				stats.MaxHealth *= tier.HealthMult
			end
		end
		climb(stats, level)
		if opponent.Boss then
			stats.MaxHealth *= CombatConfig.Battle.BossHealthMult
			stats.Damage *= CombatConfig.Battle.BossDamageMult
		end
		cache[level] = {
			Name = opponent.DisplayName,
			Stats = stats,
			Style = opponent.Style,
			Abilities = opponent.Abilities,
			Mechanics = opponent.Mechanics,
			Parts = parts,
			Visual = looks(opponent),
			PowerRating = RobotAssembler.PowerRating(stats),
		}
	end
	return cache[level], opponent
end

-- Highest level whose opponent rating is at or below the given rating (at least 1).
function Opponents.SuggestLevel(rating: number): number
	local best = 1
	for level = 1, CombatOpponents.MaxLevel do
		local fighter = Opponents.Get(level)
		if fighter.PowerRating <= rating then
			best = level
		end
	end
	return best
end

function Opponents.MaxDuration(opponent: any): number
	return if opponent.Boss then CombatConfig.Battle.MaxDuration.Boss else CombatConfig.Battle.MaxDuration.Standard
end

return Opponents
