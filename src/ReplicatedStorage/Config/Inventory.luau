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
-- Absolute maximum saved loadouts, whatever upgrades say.
Inventory.MaxLoadouts = 8

-- Timed boosts
Inventory.MaxBoostSeconds = 24 * 60 * 60 -- a stacked boost can't run longer than this

-- Valid timed boost kinds (BoostService) and event modifier kinds (EventModifierService).
--   Luck            additive luck
--   ClickScrap      additive click reward multiplier (+0.5 = x1.5)
--   MutationChance  additive mutation chance multiplier
--   AutoScavenge    additive auto-scavenge multiplier
Inventory.ModifierKinds = { "Luck", "ClickScrap", "MutationChance", "AutoScavenge" }

-- Largest value a single boost or event modifier may have (per kind).
Inventory.ModifierLimits = {
	Luck = { Add = 5, Multiply = 3 },
	ClickScrap = { Add = 10, Multiply = 5 },
	MutationChance = { Add = 5, Multiply = 5 },
	AutoScavenge = { Add = 10, Multiply = 5 },
}

return Inventory
