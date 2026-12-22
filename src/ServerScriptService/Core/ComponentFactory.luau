--!strict
--[[
	ComponentFactory
	Owner: Person 1 (Core). Server-only. Not called directly by other areas:
	use InventoryService.GrantSpecific / MachineService.OpenMachine.

	Builds a new ComponentInstance (see SHARED_CONTRACTS.md section 2.3):
	rolls quality and stats, condition (1..100), mutation and variant, assigns a unique Uid.
	New parts start at upgrade Level 0, so Stats == RolledStats.
	Every result is checked with Shared.ComponentValidator before it is returned,
	so a Config mistake fails loudly instead of creating impossible items.

	factory:Create(definitionId, rarity, opts) -> ComponentInstance
	  opts = {
	      Source: string,                     -- "Machine", "Event", "Reward", "Admin", ...
	      SourceId: string?,                  -- e.g. pool id
	      PaidRandom: boolean?,
	      Luck: number?,                      -- affects mutation chance only
	      MutationChanceMultiplier: number?,  -- from ModifierService
	      Mutation: string?,                  -- force a mutation (rewards); validated
	      Condition: number?,                 -- force a condition 1..100 (rewards); validated
	      Variant: string?,                   -- force a variant (rewards); must be possible for the definition
	      VariantMultiplier: number?,         -- makes special variants likelier (ModifierService)
	      EventVariant: { Id, Chance, Tag }?, -- the running season's variant (SeasonState)
	      Tag: string?,                       -- where it is from, shown to players: "Winter 2026", "Limited"
	      Serial: number?,                    -- from SerialService
	  }

	Factory.rollCondition(rng) -> number   whole number 1..100, middle values most likely
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local Rarities = require(Config.Rarities)
local Mutations = require(Config.Mutations)
local LuckConfig = require(Config.Luck)
local PartEconomy = require(Config.PartEconomy)
local Probability = require(ReplicatedStorage.Shared.Probability)
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
local PartMath = require(ReplicatedStorage.Shared.PartMath)

local Factory = {}
Factory.__index = Factory

export type Deps = {
	rng: Random,
	uid: () -> string,
	now: () -> number,
}

local round = PartMath.round

function Factory.new(deps: Deps)
	return setmetatable({ _deps = deps }, Factory)
end

-- Average of RollSamples uniform rolls, mapped to Min..Max: the ends are rare finds.
function Factory.rollCondition(rng: Random): number
	local C = PartEconomy.Condition
	local samples = math.max(1, math.floor(C.RollSamples))
	local sum = 0
	for _ = 1, samples do
		sum += rng:NextNumber()
	end
	local u = sum / samples
	return math.clamp(C.Min + math.floor(u * (C.Max - C.Min + 1)), C.Min, C.Max)
end

-- Chance that a new component is mutated.
function Factory.mutationChance(luck: number, multiplier: number): number
	local L = Probability.clampLuck(luck, LuckConfig.MaxLuck)
	local m = if type(multiplier) == "number" and multiplier == multiplier and multiplier > 0 then multiplier else 1
	return math.min(Mutations.MaxChance, Mutations.BaseChance * (1 + Mutations.LuckFactor * (L - 1)) * m)
end

function Factory._rollMutation(self: any, opts: any): string
	if opts.Mutation ~= nil then
		assert(Mutations.isValid(opts.Mutation), `ComponentFactory: unknown mutation {tostring(opts.Mutation)}`)
		return opts.Mutation
	end
	local chance = Factory.mutationChance(opts.Luck or 1, opts.MutationChanceMultiplier or 1)
	if self._deps.rng:NextNumber() >= chance then
		return Mutations.NONE
	end
	local weights = {}
	for _, id in Mutations.Order do
		weights[id] = Mutations.Types[id].Weight
	end
	return Probability.pick(weights, Mutations.Order, self._deps.rng)
end

-- Chance of the season's special variant.
function Factory.eventVariantChance(base: number, multiplier: number?): number
	local m = if type(multiplier) == "number" and multiplier == multiplier and multiplier > 0 then multiplier else 1
	return math.clamp(base * m, 0, Components.MaxEventVariantChance)
end

-- Picks the variant: a forced one, else maybe the season's, else one of the definition's own.
-- Returns the variant and the season's tag if the variant came from the season.
function Factory._rollVariant(self: any, definition: any, opts: any): (string, string?)
	local rng = self._deps.rng
	local event = opts.EventVariant
	if opts.Variant ~= nil then
		assert(Components.allowsVariant(definition, opts.Variant), `ComponentFactory: {definition.Id} can't have variant {tostring(opts.Variant)}`)
		return opts.Variant, if event and event.Id == opts.Variant then event.Tag else nil
	end
	-- Serialized one-look editions (Founders) keep their look.
	if event and definition.EditionCap == nil and rng:NextNumber() < Factory.eventVariantChance(event.Chance, opts.VariantMultiplier) then
		return event.Id, event.Tag
	end
	local boost = if type(opts.VariantMultiplier) == "number" and opts.VariantMultiplier > 0 then opts.VariantMultiplier else 1
	local weights, ids = {}, {}
	for _, variant in definition.Variants do
		weights[variant.Id] = variant.Weight * (if Components.PlainVariants[variant.Id] then 1 else boost)
		table.insert(ids, variant.Id)
	end
	return Probability.pick(weights, ids, rng), nil
end

function Factory.Create(self: any, definitionId: string, rarity: string, opts: any): { [string]: any }
	local definition = Components.Definitions[definitionId]
	assert(definition ~= nil, `ComponentFactory: unknown definition {tostring(definitionId)}`)
	assert(Rarities.isValid(rarity), `ComponentFactory: unknown rarity {tostring(rarity)}`)
	assert(type(opts) == "table" and type(opts.Source) == "string", "ComponentFactory: opts.Source required")
	local rng = self._deps.rng

	local mutation = self:_rollMutation(opts)
	local rarityMult = Rarities.Tiers[rarity].StatMultiplier
	local condition: number
	if opts.Condition ~= nil then
		local C = PartEconomy.Condition
		assert(
			type(opts.Condition) == "number" and opts.Condition == math.floor(opts.Condition) and opts.Condition >= C.Min and opts.Condition <= C.Max,
			`ComponentFactory: bad condition {tostring(opts.Condition)}`
		)
		condition = opts.Condition
	else
		condition = Factory.rollCondition(rng)
	end
	local conditionMult = PartMath.conditionMultiplier(condition)

	local rolled = {}
	local qualitySum, statCount = 0, 0
	for _, stat in Components.CategoryStats[definition.Category] do
		local range = definition.BaseStats[stat]
		local q = rng:NextNumber()
		qualitySum += q
		statCount += 1
		local raw = (range[1] + (range[2] - range[1]) * q) * rarityMult * Mutations.multiplierFor(mutation, stat) * conditionMult
		rolled[stat] = round(raw)
	end

	local variant, variantTag = self:_rollVariant(definition, opts)

	local component = {
		Uid = self._deps.uid(),
		DefinitionId = definitionId,
		Category = definition.Category,
		Rarity = rarity,
		Stats = table.clone(rolled), -- level 0: no upgrade bonus yet
		RolledStats = rolled,
		Condition = condition,
		Level = 0,
		Quality = math.floor(qualitySum / statCount * 1000 + 0.5) / 1000,
		Mutation = mutation,
		Variant = variant,
		Visual = { Seed = rng:NextInteger(1, 2 ^ 31 - 1) },
		AcquiredAt = self._deps.now(),
		Source = opts.Source,
		SourceId = opts.SourceId,
		PaidRandom = opts.PaidRandom == true,
		Locked = false,
		Serial = opts.Serial,
		EditionCap = definition.EditionCap,
		Tag = variantTag or opts.Tag,
	}
	local ok, reason = ComponentValidator.validate(component)
	assert(ok, `ComponentFactory produced an invalid component ({definitionId}/{rarity}): {reason}`)
	return component
end

return Factory
