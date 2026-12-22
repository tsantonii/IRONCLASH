--!strict
--[[
	Mutations
	Owner: Person 1 (Core). Visual effects for each mutation: Person 3.

	A generated component has at most one mutation. "None" means no mutation.
	Ids are stable save-data identifiers: never rename one.

	Chance of any mutation =
	  min(MaxChance, BaseChance * (1 + LuckFactor * (luck - 1)) * mutationChanceMultiplier)
	where mutationChanceMultiplier comes from boosts and events (ModifierService).
	Which mutation: weighted pick from Types by Weight.

	StatMultipliers: { [StatId] = multiplier }. Stats not listed are x1.
	Use the key "*" to apply to every stat.
]]

local Mutations = {}

Mutations.NONE = "None"
Mutations.BaseChance = 0.05
Mutations.LuckFactor = 0.25
Mutations.MaxChance = 0.5

Mutations.Types = {
	Overclocked = { Weight = 40, StatMultipliers = { Power = 1.15, AttackSpeed = 1.1, Reaction = 1.1 } },
	Galvanized = { Weight = 30, StatMultipliers = { Armor = 1.2, Durability = 1.15, Resistance = 1.1 } },
	Corrupted = { Weight = 15, StatMultipliers = { Power = 1.25, CritChance = 1.2, Stability = 0.9, Efficiency = 0.9 } },
	Prismatic = { Weight = 12, StatMultipliers = { ["*"] = 1.05 } },
	Glitched = { Weight = 3, StatMultipliers = { ["*"] = 1.12 } },
	Molten = { Weight = 18, StatMultipliers = { Power = 1.2, Armor = 1.12, Durability = 1.08 } },
	Cryogenic = { Weight = 18, StatMultipliers = { Resistance = 1.2, Stability = 1.15, Efficiency = 1.12, Reaction = 1.08 } },
	Voltaic = { Weight = 14, StatMultipliers = { AttackSpeed = 1.15, AbilityRate = 1.15, Energy = 1.15 } },
	Irradiated = { Weight = 8, StatMultipliers = { Power = 1.22, Energy = 1.2, CritChance = 1.2, Armor = 1.15, Durability = 0.95 } },
	Voidtouched = { Weight = 2, StatMultipliers = { ["*"] = 1.16 } },
	Radiant = { Weight = 1, StatMultipliers = { ["*"] = 1.2 } },
}

-- Deterministic order for weighted picks.
Mutations.Order = {
	"Overclocked", "Galvanized", "Corrupted", "Prismatic", "Glitched",
	"Molten", "Cryogenic", "Voltaic", "Irradiated", "Voidtouched", "Radiant",
}

-- Multiplier a mutation applies to one stat (1 if none).
function Mutations.multiplierFor(mutationId: string, statId: string): number
	if mutationId == Mutations.NONE then
		return 1
	end
	local mutation = Mutations.Types[mutationId]
	if mutation == nil then
		return 1
	end
	local m = mutation.StatMultipliers
	return m[statId] or m["*"] or 1
end

function Mutations.isValid(id: any): boolean
	return id == Mutations.NONE or (type(id) == "string" and Mutations.Types[id] ~= nil)
end

return Mutations
