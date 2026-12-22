--!strict
--[[
	ComponentValidator
	Owner: Person 1 (Core)

	Checks that a ComponentInstance is possible under the current Config:
	right shape, known definition/category/rarity/mutation/variant, and every
	stat inside the range the generator could actually have rolled.

	Used by the server on load (impossible components are quarantined, not deleted)
	and before equipping. Safe to use on the client for display checks.

	ComponentValidator.validate(component) -> (ok: boolean, reason: string?)
	ComponentValidator.statBounds(definitionId, rarity, mutation, stat, condition?) -> (min, max)
	    Bounds of a ROLLED stat (before upgrades). condition defaults to the neutral one.

	Stats: RolledStats[stat] is the roll (range x rarity x mutation x condition), and
	Stats[stat] must equal PartMath.upgradedStat(RolledStats[stat], Level).
]]

local Config = script.Parent.Parent.Config
local Components = require(Config.Components)
local Rarities = require(Config.Rarities)
local Mutations = require(Config.Mutations)
local PartEconomy = require(Config.PartEconomy)
local PartMath = require(script.Parent.PartMath)

local ComponentValidator = {}

-- Every field a ComponentInstance may have. Unknown fields are rejected.
ComponentValidator.FIELDS = {
	Uid = true,
	DefinitionId = true,
	Category = true,
	Rarity = true,
	Stats = true,
	RolledStats = true,
	Condition = true,
	Level = true,
	Quality = true,
	Mutation = true,
	Variant = true,
	Visual = true,
	AcquiredAt = true,
	Source = true,
	SourceId = true,
	PaidRandom = true,
	Locked = true,
	Serial = true,
	EditionCap = true,
	Tag = true,
}

local ROUNDING_SLACK = 0.5 * 10 ^ -Components.STAT_DECIMALS + 1e-9

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function isInteger(n: any): boolean
	return isFinite(n) and n == math.floor(n)
end

-- The exact range a stat can be rolled in, before rounding.
function ComponentValidator.statRange(
	definitionId: string,
	rarity: string,
	mutation: string,
	stat: string,
	condition: number?
): (number, number)
	local definition = Components.Definitions[definitionId]
	local range = definition.BaseStats[stat]
	local mult = Rarities.Tiers[rarity].StatMultiplier
		* Mutations.multiplierFor(mutation, stat)
		* PartMath.conditionMultiplier(condition or PartEconomy.Condition.Neutral)
	local a, b = range[1] * mult, range[2] * mult
	return math.min(a, b), math.max(a, b)
end

-- Inclusive bounds a stat can take after rounding.
function ComponentValidator.statBounds(
	definitionId: string,
	rarity: string,
	mutation: string,
	stat: string,
	condition: number?
): (number, number)
	local low, high = ComponentValidator.statRange(definitionId, rarity, mutation, stat, condition)
	return low - ROUNDING_SLACK, high + ROUNDING_SLACK
end

function ComponentValidator.validate(c: any): (boolean, string?)
	if type(c) ~= "table" then
		return false, "not a table"
	end
	for key in c do
		if type(key) ~= "string" or not ComponentValidator.FIELDS[key] then
			return false, `unknown field {tostring(key)}`
		end
	end
	if type(c.Uid) ~= "string" or #c.Uid == 0 or #c.Uid > 64 then
		return false, "bad Uid"
	end
	local definition = Components.Definitions[c.DefinitionId]
	if type(c.DefinitionId) ~= "string" or definition == nil then
		return false, "unknown DefinitionId"
	end
	if c.Category ~= definition.Category then
		return false, "Category does not match definition"
	end
	if not Rarities.isValid(c.Rarity) then
		return false, "unknown Rarity"
	end
	local order = Rarities.Tiers[c.Rarity].Order
	if order < Rarities.Tiers[definition.MinRarity].Order or order > Rarities.Tiers[definition.MaxRarity].Order then
		return false, "Rarity not possible for this definition"
	end
	if not Mutations.isValid(c.Mutation) then
		return false, "unknown Mutation"
	end
	if not Components.allowsVariant(definition, c.Variant) then
		return false, "unknown Variant"
	end
	if not isFinite(c.Quality) or c.Quality < 0 or c.Quality > 1 then
		return false, "bad Quality"
	end
	local cond = PartEconomy.Condition
	if not isInteger(c.Condition) or c.Condition < cond.Min or c.Condition > cond.Max then
		return false, "bad Condition"
	end
	if not isInteger(c.Level) or c.Level < 0 or c.Level > PartEconomy.Upgrade.MaxLevel then
		return false, "bad Level"
	end
	if type(c.Stats) ~= "table" or type(c.RolledStats) ~= "table" then
		return false, "Stats missing"
	end
	local expected = Components.CategoryStats[definition.Category]
	local count = 0
	for stat, rolled in c.RolledStats do
		count += 1
		if type(stat) ~= "string" or table.find(expected, stat) == nil then
			return false, `unexpected stat {tostring(stat)}`
		end
		if not isFinite(rolled) then
			return false, `stat {stat} is not a finite number`
		end
		local lo, hi = ComponentValidator.statBounds(c.DefinitionId, c.Rarity, c.Mutation, stat, c.Condition)
		if rolled < lo or rolled > hi then
			return false, `stat {stat}={rolled} outside [{lo}, {hi}]`
		end
		local value = c.Stats[stat]
		if not isFinite(value) then
			return false, `stat {stat} is not a finite number`
		end
		if math.abs(value - PartMath.upgradedStat(rolled, c.Level)) > ROUNDING_SLACK then
			return false, `stat {stat}={value} does not match its roll and level`
		end
	end
	if count ~= #expected then
		return false, "missing stats"
	end
	for stat in c.Stats do
		if c.RolledStats[stat] == nil then
			return false, `unexpected stat {tostring(stat)}`
		end
	end
	if type(c.Visual) ~= "table" or not isInteger(c.Visual.Seed) then
		return false, "bad Visual"
	end
	if not isFinite(c.AcquiredAt) or c.AcquiredAt < 0 then
		return false, "bad AcquiredAt"
	end
	if type(c.Source) ~= "string" or #c.Source == 0 or #c.Source > 32 then
		return false, "bad Source"
	end
	if c.SourceId ~= nil and (type(c.SourceId) ~= "string" or #c.SourceId > 64) then
		return false, "bad SourceId"
	end
	-- Optional: where it is from, e.g. "Winter 2026". Shown to players, so only plain text.
	if c.Tag ~= nil and (type(c.Tag) ~= "string" or #c.Tag == 0 or #c.Tag > 32 or string.match(c.Tag, "^[%w '%-%.&]+$") == nil) then
		return false, "bad Tag"
	end
	if type(c.PaidRandom) ~= "boolean" or type(c.Locked) ~= "boolean" then
		return false, "bad flags"
	end
	if c.Serial ~= nil then
		if not isInteger(c.Serial) or c.Serial < 1 then
			return false, "bad Serial"
		end
		if definition.EditionCap and c.Serial > definition.EditionCap then
			return false, "Serial above EditionCap"
		end
	end
	if c.EditionCap ~= nil and c.EditionCap ~= definition.EditionCap then
		return false, "EditionCap does not match definition"
	end
	return true
end

return ComponentValidator
