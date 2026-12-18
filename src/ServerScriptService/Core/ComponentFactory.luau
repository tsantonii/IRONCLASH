--!strict
--[[
	ComponentFactory
	Owner: Person 1 (Core). Server-only. Not called directly by other areas:
	use InventoryService.GrantSpecific / MachineService.OpenMachine.

	Builds a new ComponentInstance (see SHARED_CONTRACTS.md section 2.2):
	rolls quality and stats, mutation and variant, assigns a unique Uid.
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
	      Serial: number?,                    -- from SerialService
	  }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local Rarities = require(Config.Rarities)
local Mutations = require(Config.Mutations)
local LuckConfig = require(Config.Luck)
local Probability = require(ReplicatedStorage.Shared.Probability)
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)

local Factory = {}
Factory.__index = Factory

export type Deps = {
	rng: Random,
	uid: () -> string,
	now: () -> number,
}

local SCALE = 10 ^ Components.STAT_DECIMALS

local function round(x: number): number
	return math.floor(x * SCALE + 0.5) / SCALE
end

function Factory.new(deps: Deps)
	return setmetatable({ _deps = deps }, Factory)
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

function Factory.Create(self: any, definitionId: string, rarity: string, opts: any): { [string]: any }
	local definition = Components.Definitions[definitionId]
	assert(definition ~= nil, `ComponentFactory: unknown definition {tostring(definitionId)}`)
	assert(Rarities.isValid(rarity), `ComponentFactory: unknown rarity {tostring(rarity)}`)
	assert(type(opts) == "table" and type(opts.Source) == "string", "ComponentFactory: opts.Source required")
	local rng = self._deps.rng

	local mutation = self:_rollMutation(opts)
	local rarityMult = Rarities.Tiers[rarity].StatMultiplier

	local stats = {}
	local qualitySum, statCount = 0, 0
	for _, stat in Components.CategoryStats[definition.Category] do
		local range = definition.BaseStats[stat]
		local q = rng:NextNumber()
		qualitySum += q
		statCount += 1
		local raw = (range[1] + (range[2] - range[1]) * q) * rarityMult * Mutations.multiplierFor(mutation, stat)
		stats[stat] = round(raw)
	end

	local variantWeights, variantIds = {}, {}
	for _, variant in definition.Variants do
		variantWeights[variant.Id] = variant.Weight
		table.insert(variantIds, variant.Id)
	end
	local variant = Probability.pick(variantWeights, variantIds, rng)

	local component = {
		Uid = self._deps.uid(),
		DefinitionId = definitionId,
		Category = definition.Category,
		Rarity = rarity,
		Stats = stats,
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
	}
	local ok, reason = ComponentValidator.validate(component)
	assert(ok, `ComponentFactory produced an invalid component ({definitionId}/{rarity}): {reason}`)
	return component
end

return Factory
