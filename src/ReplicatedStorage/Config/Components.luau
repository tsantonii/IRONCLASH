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
	{ Id = "Standard", Weight = 74 },
	{ Id = "Weathered", Weight = 14 },
	{ Id = "Carbon", Weight = 6 },
	{ Id = "Chrome", Weight = 4 },
	{ Id = "Neon", Weight = 1.5 },
	{ Id = "Gilded", Weight = 0.5 },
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
		MaxRarity = "Primordial",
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
		MaxRarity = "Primordial",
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
		MaxRarity = "Primordial",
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
		MaxRarity = "Primordial",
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
		MaxRarity = "Primordial",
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
} :: { [string]: any }

-- Special variants that only exist while their season runs. Any part made during the season can get one
-- (machines, boss drops): Chance x the VariantChance boosts of seasonal weather and events, at most
-- MaxEventVariantChance. The part keeps it forever, with the season's tag ("Winter 2026").
Components.EventVariants = {
	Frozen = { Season = "Winter", Chance = 0.03 },
	Phantom = { Season = "Halloween", Chance = 0.03 },
	Infernal = { Season = "Summer", Chance = 0.03 },
	Pixelated = { Season = "AprilEvent", Chance = 0.06 },
	Overgrown = { Season = "Spring", Chance = 0.03 },
	Lovestruck = { Season = "Valentines", Chance = 0.03 },
} :: { [string]: { Season: string, Chance: number } }
Components.MaxEventVariantChance = 0.35
-- Everyday looks: luck-like boosts to special variants (VariantChance) don't raise these.
Components.PlainVariants = { Standard = true, Weathered = true }

--[[
	The other lines, one row per part: { id, DisplayName, stats in CategoryStats order }.
	  Line        what they have in common
	  Boss        exclusive: only dropped by the boss of that campaign level (Config.BossDrops), which also wears it
	  Contender   worn by the robot of that level, but any robot from level 21 that isn't a boss can drop it
	  Season      only from that season's machine, missions and shop; tagged with the season's name
	  Limited     only from the Limited Press while it is featured (Config.LimitedParts)
	Every id has its own model in Shared.PartModels.
]]
local BOSS_VARIANTS = {
	{ Id = "Standard", Weight = 70 },
	{ Id = "Weathered", Weight = 10 },
	{ Id = "Warlord", Weight = 12 },
	{ Id = "Carbon", Weight = 4 },
	{ Id = "Chrome", Weight = 3 },
	{ Id = "Gilded", Weight = 1 },
}

local function line(info: any, rows: { any })
	for _, row in rows do
		local id: string = row[1]
		local category = string.match(id, "^(%a+)_") :: string
		local stats = {}
		for i, stat in Components.CategoryStats[category] do
			stats[stat] = row[3][i]
		end
		Components.Definitions[id] = {
			DisplayName = row[2],
			Category = category,
			MinRarity = info.Min,
			MaxRarity = info.Max,
			BaseStats = stats,
			Variants = info.Variants or DEFAULT_VARIANTS,
			Line = info.Line,
			Boss = row.Boss,
			Contender = row.Contender,
			Season = info.Season,
			Limited = info.Limited,
		}
	end
end

-- Light and quick: more speed, accuracy and energy, less bulk.
line({ Line = "Vector", Min = "Uncommon", Max = "Divine" }, {
	{ "Skeleton_Vector", "Strider Frame", { { 75, 110 }, { 32, 48 }, { 7, 13 } } },
	{ "Systems_Vector", "Turbine Heart", { { 8, 12 }, { 50, 72 } } },
	{ "Neuroptics_Vector", "Hawkeye Visor", { { 58, 78 }, { 6, 12 }, { 1, 3 } } },
	{ "Wiring_Vector", "Fiberline Loom", { { 5, 7 }, { 10, 20 }, { 2, 4 } } },
	{ "Shell_Vector", "Razor Cowl", { { 10, 18 }, { 7, 12 } } },
})
-- Heavy and tough.
line({ Line = "Bastion", Min = "Uncommon", Max = "Celestial" }, {
	{ "Skeleton_Bastion", "Bulwark Chassis", { { 95, 135 }, { 52, 72 }, { 6, 11 } } },
	{ "Systems_Bastion", "Hydraulic Ram Core", { { 10, 14 }, { 38, 56 } } },
	{ "Neuroptics_Bastion", "Bunker Periscope", { { 52, 74 }, { 5, 10 }, { 2, 4 } } },
	{ "Wiring_Bastion", "Tesla Harness", { { 4, 6 }, { 14, 25 }, { 3, 5 } } },
	{ "Shell_Bastion", "Riot Plating", { { 14, 24 }, { 6, 11 } } },
})
-- Limited lines.
line({ Line = "Obsidian", Min = "Epic", Max = "Ascendant", Limited = true }, {
	{ "Skeleton_Obsidian", "Obsidian Frame", { { 105, 150 }, { 50, 68 }, { 10, 16 } } },
	{ "Systems_Obsidian", "Obsidian Reactor", { { 12, 17 }, { 52, 76 } } },
	{ "Neuroptics_Obsidian", "Obsidian Mask", { { 66, 86 }, { 9, 15 }, { 2, 5 } } },
	{ "Wiring_Obsidian", "Obsidian Veins", { { 6, 9 }, { 16, 28 }, { 3, 6 } } },
	{ "Shell_Obsidian", "Obsidian Carapace", { { 19, 31 }, { 9, 14 } } },
})
line({ Line = "Solar", Min = "Epic", Max = "Ascendant", Limited = true }, {
	{ "Skeleton_Solar", "Sunforged Frame", { { 112, 152 }, { 55, 74 }, { 8, 13 } } },
	{ "Systems_Solar", "Solar Crucible", { { 11, 16 }, { 60, 88 } } },
	{ "Neuroptics_Solar", "Corona Crown", { { 64, 84 }, { 8, 13 }, { 3, 6 } } },
	{ "Wiring_Solar", "Flare Conduits", { { 5, 8 }, { 20, 33 }, { 3, 6 } } },
	{ "Shell_Solar", "Sunplate Armor", { { 18, 29 }, { 10, 17 } } },
})
-- Boss parts: two for each of the twelve bosses, made to look like it. Later bosses' are a little better.
line({ Line = "Boss", Min = "Rare", Max = "Relic", Variants = BOSS_VARIANTS }, {
	{ "Shell_DrillSergeant", "Drill Sergeant's Plate", { { 15, 25 }, { 8, 13 } }, Boss = 5 },
	{ "Skeleton_BlockBoss", "Block Boss Girders", { { 105, 145 }, { 55, 75 }, { 8, 13 } }, Boss = 10 },
	{ "Shell_Warden", "Warden's Portcullis", { { 18, 29 }, { 9, 14 } }, Boss = 15 },
	{ "Neuroptics_Regent", "Regent's Crown", { { 66, 85 }, { 9, 14 }, { 2, 5 } }, Boss = 20 },
	{ "Systems_Omega", "Omega Breaker Fists", { { 14, 19 }, { 55, 80 } }, Boss = 25 },
	{ "Neuroptics_Champion", "Champion's Helm", { { 70, 90 }, { 10, 16 }, { 3, 7 } }, Boss = 30 },
	{ "Skeleton_DrillSergeant", "Drill Sergeant's Boots", { { 90, 130 }, { 46, 64 }, { 7, 12 } }, Boss = 5 },
	{ "Shell_BlockBoss", "Block Boss Work Vest", { { 16, 27 }, { 8, 13 } }, Boss = 10 },
	{ "Skeleton_Warden", "Warden's Gatehouse", { { 110, 150 }, { 57, 77 }, { 8, 14 } }, Boss = 15 },
	{ "Shell_Regent", "Regent's Mantle", { { 19, 30 }, { 11, 16 } }, Boss = 20 },
	{ "Shell_Omega", "Omega Spineplate", { { 21, 32 }, { 10, 15 } }, Boss = 25 },
	{ "Shell_Champion", "Champion's Cape and Belt", { { 21, 33 }, { 10, 16 } }, Boss = 30 },
	{ "Shell_Lodestone", "Lodestone's Great Magnet", { { 22, 33 }, { 11, 17 } }, Boss = 35 },
	{ "Skeleton_Lodestone", "Lodestone's Poles", { { 122, 162 }, { 62, 82 }, { 10, 15 } }, Boss = 35 },
	{ "Shell_Ringmaster", "Ringmaster's Tailcoat", { { 21, 32 }, { 13, 19 } }, Boss = 40 },
	{ "Skeleton_Ringmaster", "Ringmaster's Riding Boots", { { 120, 160 }, { 50, 68 }, { 12, 18 } }, Boss = 40 },
	{ "Shell_JadeEmperor", "Jade Dragon Robe", { { 22, 34 }, { 13, 19 } }, Boss = 45 },
	{ "Skeleton_JadeEmperor", "Jade Palace Pillars", { { 126, 166 }, { 60, 80 }, { 11, 17 } }, Boss = 45 },
	{ "Shell_TyrantRex", "Tyrant's Hide", { { 25, 37 }, { 10, 16 } }, Boss = 50 },
	{ "Skeleton_TyrantRex", "Tyrant's Tail and Talons", { { 132, 172 }, { 68, 90 }, { 10, 16 } }, Boss = 50 },
	{ "Shell_BlackSun", "Eclipse Plate", { { 23, 35 }, { 15, 21 } }, Boss = 55 },
	{ "Skeleton_BlackSun", "Black Sun Orbits", { { 130, 170 }, { 58, 76 }, { 12, 18 } }, Boss = 55 },
	{ "Shell_IroncladZero", "Wings of Zero", { { 25, 37 }, { 14, 20 } }, Boss = 60 },
	{ "Skeleton_IroncladZero", "Steps of the First", { { 136, 176 }, { 62, 82 }, { 13, 19 } }, Boss = 60 },
})
-- The four Boss Robots before Omega Breaker. Not exclusive: see Contender above.
line({ Line = "Boss", Min = "Rare", Max = "Relic", Variants = BOSS_VARIANTS }, {
	{ "Wiring_VoltageQueen", "Queen's Voltage Web", { { 6, 9 }, { 20, 32 }, { 4, 7 } }, Contender = 21 },
	{ "Skeleton_Colossus", "Colossus Pillars", { { 120, 160 }, { 62, 82 }, { 9, 15 } }, Contender = 22 },
	{ "Systems_Inferno", "Inferno Engine Block", { { 12, 17 }, { 62, 90 } }, Contender = 23 },
	{ "Shell_TheWall", "The Wall", { { 22, 34 }, { 9, 15 } }, Contender = 24 },
})
-- Seasonal parts.
line({ Line = "Winter", Season = "Winter", Min = "Rare", Max = "Seasonal" }, {
	{ "Skeleton_Winter", "Glacier Frame", { { 105, 145 }, { 52, 72 }, { 9, 14 } } },
	{ "Systems_Winter", "Cryo Reactor", { { 11, 15 }, { 58, 84 } } },
	{ "Neuroptics_Winter", "Frostbite Optics", { { 64, 84 }, { 8, 13 }, { 2, 5 } } },
	{ "Wiring_Winter", "Icicle Loom", { { 5, 8 }, { 19, 31 }, { 3, 6 } } },
	{ "Shell_Winter", "Snowplow Shell", { { 18, 29 }, { 10, 16 } } },
})
line({ Line = "Hallow", Season = "Halloween", Min = "Rare", Max = "Seasonal" }, {
	{ "Neuroptics_Hallow", "Jack-o'-Lens", { { 64, 84 }, { 8, 13 }, { 3, 6 } } },
	{ "Shell_Hallow", "Crypt Casing", { { 18, 28 }, { 10, 17 } } },
})
line({ Line = "Tide", Season = "Summer", Min = "Rare", Max = "Seasonal" }, {
	{ "Systems_Tide", "Wavebreaker Motor", { { 11, 16 }, { 58, 82 } } },
	{ "Shell_Tide", "Boardwalk Shell", { { 18, 28 }, { 10, 16 } } },
})
line({ Line = "Malfunction", Season = "AprilEvent", Min = "Rare", Max = "Seasonal" }, {
	{ "Neuroptics_Toaster", "Spare Toaster", { { 50, 90 }, { 6, 15 }, { 1, 7 } } },
	{ "Systems_WindUp", "Wind-Up Core", { { 9, 18 }, { 40, 95 } } },
})
line({ Line = "Overgrowth", Season = "Spring", Min = "Rare", Max = "Seasonal" }, {
	{ "Wiring_Ivy", "Ivy Loom", { { 5, 8 }, { 20, 32 }, { 3, 6 } } },
	{ "Skeleton_Ivy", "Trellis Frame", { { 102, 142 }, { 48, 66 }, { 10, 15 } } },
})
line({ Line = "Spark", Season = "Valentines", Min = "Rare", Max = "Seasonal" }, {
	{ "Systems_Spark", "Heartbeat Core", { { 11, 15 }, { 60, 86 } } },
	{ "Shell_Spark", "Cupid Guard", { { 18, 28 }, { 10, 16 } } },
})

-- Fill in Id from the key so code can pass definitions around.
for id, definition in Components.Definitions do
	(definition :: any).Id = id
end

-- True if a part of this definition can have this variant: its own, or any season's special one.
function Components.allowsVariant(definition: any, variantId: any): boolean
	if type(variantId) ~= "string" then
		return false
	end
	for _, variant in definition.Variants do
		if variant.Id == variantId then
			return true
		end
	end
	return Components.EventVariants[variantId] ~= nil
end

function Components.isCategory(id: any): boolean
	return type(id) == "string" and Components.CategoryStats[id] ~= nil
end

return Components
