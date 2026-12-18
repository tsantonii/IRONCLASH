--!strict
-- CoreConfigFixture
-- Owner: Person 2 (Combat). TEMPORARY.
-- A copy of the parts of Person 1's Config.Components and Config.Rarities that combat needs to build
-- PvE opponents (component base stat ranges and rarity stat multipliers), taken from core-systems
-- (contracts v0.3). Combat uses the real ReplicatedStorage.Config modules when they exist and only
-- falls back to this copy on branches where Core isn't merged yet. Delete it once core-systems is in main.

local CoreConfigFixture = {}

CoreConfigFixture.Definitions = {
	Skeleton_Mk1 = { Category = "Skeleton", BaseStats = { Durability = { 80, 120 }, Weight = { 40, 60 }, Stability = { 5, 10 } } },
	Skeleton_Apex = { Category = "Skeleton", BaseStats = { Durability = { 110, 150 }, Weight = { 55, 75 }, Stability = { 8, 14 } } },
	Systems_Mk1 = { Category = "Systems", BaseStats = { Power = { 8, 12 }, Energy = { 40, 60 } } },
	Systems_Apex = { Category = "Systems", BaseStats = { Power = { 11, 16 }, Energy = { 55, 80 } } },
	Neuroptics_Mk1 = { Category = "Neuroptics", BaseStats = { Accuracy = { 50, 70 }, Reaction = { 5, 10 }, CritChance = { 1, 3 } } },
	Neuroptics_Apex = { Category = "Neuroptics", BaseStats = { Accuracy = { 65, 85 }, Reaction = { 8, 14 }, CritChance = { 2, 5 } } },
	Wiring_Mk1 = { Category = "Wiring", BaseStats = { AttackSpeed = { 4, 6 }, Efficiency = { 10, 20 }, AbilityRate = { 2, 4 } } },
	Wiring_Apex = { Category = "Wiring", BaseStats = { AttackSpeed = { 5, 8 }, Efficiency = { 18, 30 }, AbilityRate = { 3, 6 } } },
	Shell_Mk1 = { Category = "Shell", BaseStats = { Armor = { 10, 20 }, Resistance = { 5, 10 } } },
	Shell_Apex = { Category = "Shell", BaseStats = { Armor = { 18, 30 }, Resistance = { 9, 15 } } },
}

CoreConfigFixture.StatMultiplier = {
	Common = 1.0, Uncommon = 1.15, Rare = 1.35, Epic = 1.6, Legendary = 2.0,
	Mythic = 2.5, Divine = 3.1, Celestial = 3.8, Secret = 4.6, Exclusive = 4.0,
}

-- Returns (definitions, statMultiplierByRarity) from the real Core config if present, else this copy.
function CoreConfigFixture.Resolve(): ({ [string]: any }, { [string]: number }, boolean)
	local Config = game:GetService("ReplicatedStorage"):FindFirstChild("Config")
	local componentsModule = Config and Config:FindFirstChild("Components")
	local raritiesModule = Config and Config:FindFirstChild("Rarities")
	if componentsModule and raritiesModule then
		local Components = require(componentsModule) :: any
		local Rarities = require(raritiesModule) :: any
		local multipliers = {}
		for id, tier in Rarities.Tiers do
			multipliers[id] = tier.StatMultiplier
		end
		return Components.Definitions, multipliers, true
	end
	return CoreConfigFixture.Definitions, CoreConfigFixture.StatMultiplier, false
end

return CoreConfigFixture
