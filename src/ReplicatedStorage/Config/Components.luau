--!strict
--[[
	Components
	Owner: Person 1 (Core) for the structure. Stat meaning/balance: Person 2. Models: Person 3.

	Exactly five categories. A robot loadout has one slot per category.
	Category ids and stat ids are stable save-data identifiers: never rename one.

	A component DEFINITION is a model line (e.g. "Skeleton_Mk1"). Each owned copy
	(a ComponentInstance, see SHARED_CONTRACTS.md) rolls its own rarity, stats,
	mutation and variant when it is generated on the server.

	Definition fields:
	  Id           same as the table key
	  DisplayName  shown in UI
	  Category     one of Components.Categories
	  MinRarity, MaxRarity   range of rarities this definition can roll at
	  BaseStats    { [StatId] = { Min, Max } }: must list exactly the category's stats.
	               Rolled value = lerp(Min, Max, quality) * rarity StatMultiplier * mutation multiplier
	  Variants     { { Id, Weight } }: visual variants, Person 3 maps them to looks
	  EditionCap   optional: max copies that can ever exist (needs a Serialized rarity)
	  ModelRef     optional: Person 3's model name
	  InPools      informational only; pools are defined in Config.LootPools
]]

local Components = {}

Components.Categories = { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" }

-- Stats each category rolls. Combat (Person 2) decides what they do in a fight.
Components.CategoryStats = {
	Skeleton = { "Durability", "Weight", "Stability" }, -- frame, weight, structural durability
	Systems = { "Power", "Energy" }, -- motors, power, damage, signature systems
	Neuroptics = { "Accuracy", "Reaction", "CritChance" }, -- targeting, reactions, crits
	Wiring = { "AttackSpeed", "Efficiency", "AbilityRate" }, -- attack speed, energy use, ability frequency
	Shell = { "Armor", "Resistance" }, -- armor, defense, resistance
}

-- Rolled stats are rounded to this many decimal places.
Components.STAT_DECIMALS = 2

local DEFAULT_VARIANTS = {
	{ Id = "Standard", Weight = 80 },
	{ Id = "Weathered", Weight = 15 },
	{ Id = "Chrome", Weight = 5 },
}

Components.Definitions = {
	-- Skeleton
	Skeleton_Mk1 = {
		DisplayName = "Scrapframe Mk1",
		Category = "Skeleton",
		MinRarity = "Common",
		MaxRarity = "Mythic",
		BaseStats = { Durability = { 80, 120 }, Weight = { 40, 60 }, Stability = { 5, 10 } },
		Variants = DEFAULT_VARIANTS,
	},
	Skeleton_Apex = {
		DisplayName = "Titan Apex Frame",
		Category = "Skeleton",
		MinRarity = "Epic",
		MaxRarity = "Secret",
		BaseStats = { Durability = { 110, 150 }, Weight = { 55, 75 }, Stability = { 8, 14 } },
		Variants = DEFAULT_VARIANTS,
	},
	-- Systems
	Systems_Mk1 = {
		DisplayName = "Piston Core Mk1",
		Category = "Systems",
		MinRarity = "Common",
		MaxRarity = "Mythic",
		BaseStats = { Power = { 8, 12 }, Energy = { 40, 60 } },
		Variants = DEFAULT_VARIANTS,
	},
	Systems_Apex = {
		DisplayName = "Fusion Apex Drive",
		Category = "Systems",
		MinRarity = "Epic",
		MaxRarity = "Secret",
		BaseStats = { Power = { 11, 16 }, Energy = { 55, 80 } },
		Variants = DEFAULT_VARIANTS,
	},
	-- Neuroptics
	Neuroptics_Mk1 = {
		DisplayName = "Lens Array Mk1",
		Category = "Neuroptics",
		MinRarity = "Common",
		MaxRarity = "Mythic",
		BaseStats = { Accuracy = { 50, 70 }, Reaction = { 5, 10 }, CritChance = { 1, 3 } },
		Variants = DEFAULT_VARIANTS,
	},
	Neuroptics_Apex = {
		DisplayName = "Oracle Apex Optics",
		Category = "Neuroptics",
		MinRarity = "Epic",
		MaxRarity = "Secret",
		BaseStats = { Accuracy = { 65, 85 }, Reaction = { 8, 14 }, CritChance = { 2, 5 } },
		Variants = DEFAULT_VARIANTS,
	},
	-- Wiring
	Wiring_Mk1 = {
		DisplayName = "Copper Loom Mk1",
		Category = "Wiring",
		MinRarity = "Common",
		MaxRarity = "Mythic",
		BaseStats = { AttackSpeed = { 4, 6 }, Efficiency = { 10, 20 }, AbilityRate = { 2, 4 } },
		Variants = DEFAULT_VARIANTS,
	},
	Wiring_Apex = {
		DisplayName = "Superconductor Apex Loom",
		Category = "Wiring",
		MinRarity = "Epic",
		MaxRarity = "Secret",
		BaseStats = { AttackSpeed = { 5, 8 }, Efficiency = { 18, 30 }, AbilityRate = { 3, 6 } },
		Variants = DEFAULT_VARIANTS,
	},
	-- Shell
	Shell_Mk1 = {
		DisplayName = "Plate Shell Mk1",
		Category = "Shell",
		MinRarity = "Common",
		MaxRarity = "Mythic",
		BaseStats = { Armor = { 10, 20 }, Resistance = { 5, 10 } },
		Variants = DEFAULT_VARIANTS,
	},
	Shell_Apex = {
		DisplayName = "Aegis Apex Shell",
		Category = "Shell",
		MinRarity = "Epic",
		MaxRarity = "Secret",
		BaseStats = { Armor = { 18, 30 }, Resistance = { 9, 15 } },
		Variants = DEFAULT_VARIANTS,
	},
	-- Exclusive, limited edition (event only)
	Shell_Founders = {
		DisplayName = "Founders' Shell",
		Category = "Shell",
		MinRarity = "Exclusive",
		MaxRarity = "Exclusive",
		BaseStats = { Armor = { 20, 26 }, Resistance = { 10, 13 } },
		Variants = { { Id = "Founders", Weight = 1 } },
		EditionCap = 1000,
	},
}

-- Fill in Id from the key so code can pass definitions around.
for id, definition in Components.Definitions do
	(definition :: any).Id = id
end

function Components.isCategory(id: any): boolean
	return type(id) == "string" and Components.CategoryStats[id] ~= nil
end

return Components
