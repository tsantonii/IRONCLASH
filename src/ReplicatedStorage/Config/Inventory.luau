--!strict
--[[
	Inventory
	Owner: Person 1 (Core)
]]

local Inventory = {}

-- Components a player can hold before upgrades (CoreUpgrades.InventorySpace adds more).
Inventory.BaseCapacity = 500

-- Saved loadouts before upgrades (CoreUpgrades.LoadoutSlots adds more).
Inventory.BaseLoadouts = 3
-- Absolute maximum saved loadouts, whatever upgrades and bonuses say.
Inventory.MaxLoadouts = 10

-- Largest live bonus (all sources together, e.g. game passes) on top of upgrades. Not saved.
-- Loadouts: 3 base + 4 upgrade levels + 2 = 9, still under MaxLoadouts.
Inventory.MaxBonus = {
	Capacity = 2000,
	Loadouts = 2,
}

-- Timed boosts
Inventory.MaxBoostSeconds = 24 * 60 * 60 -- a stacked boost can't run longer than this

-- Valid timed boost kinds (BoostService) and event modifier kinds (EventModifierService).
--   Luck            additive luck
--   ClickScrap      additive click reward multiplier (+0.5 = x1.5)
--   MutationChance  additive mutation chance multiplier
--   AutoScavenge    additive auto-scavenge multiplier
--   VariantChance   additive special-variant chance multiplier (season looks, Chrome, Neon...)
--   ShopLuck        how much likelier rare parts are in the parts shop's next restock (events only)
Inventory.ModifierKinds = { "Luck", "ClickScrap", "MutationChance", "AutoScavenge", "VariantChance", "ShopLuck" }

-- Kinds that a boost or event modifier may limit to one machine (its Pool, a Config.LootPools id).
-- The others (click Scrap, auto-scavenge) have nothing to do with machines.
Inventory.PoolModifierKinds = { "Luck", "MutationChance", "VariantChance" }

-- Largest value a single boost or event modifier may have (per kind).
Inventory.ModifierLimits = {
	Luck = { Add = 5, Multiply = 3 },
	ClickScrap = { Add = 10, Multiply = 5 },
	MutationChance = { Add = 5, Multiply = 5 },
	AutoScavenge = { Add = 10, Multiply = 5 },
	VariantChance = { Add = 10, Multiply = 5 },
	ShopLuck = { Add = 5, Multiply = 5 },
}

return Inventory
