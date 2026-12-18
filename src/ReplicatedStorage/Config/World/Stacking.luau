--!strict
--[[
	Config.World.Stacking
	Owner: Person 3 (World, UI and Events). Caps reviewed by Person 1 and Person 4.

	How modifiers from weather, global events and seasons combine
	(SHARED_CONTRACTS.md 9.3).
	  Multiply: multiply every source together, then cap at Max.
	  Highest:  use the largest single source, then cap at Max.
	  Add:      add every source together, then cap at Max (for bonuses like crit chance).
]]

export type Rule = { Mode: "Multiply" | "Highest" | "Add", Max: number }

local Stacking = {
	Luck = { Mode = "Multiply", Max = 4 },
	ScrapMultiplier = { Mode = "Multiply", Max = 3 },
	RarityWeight = { Mode = "Highest", Max = 5 }, -- per rarity key
	VariantWeight = { Mode = "Highest", Max = 5 }, -- per variant key
	CombatThemeBoost = { Mode = "Highest", Max = 1.5 }, -- per theme key
	CritChanceBonus = { Mode = "Add", Max = 0.25 },
} :: { [string]: Rule }

return Stacking
