--!strict
--[[
	StyleRolls
	Owner: Person 2 (Combat), price with Person 4 (Economy).

	Rolling for fighting styles (CombatConfig.Styles with a Rarity). A roll picks a rarity by Weights, then a
	style of that rarity, all equally likely. The exact odds are shown before every roll, and luck doesn't
	change them. A style you already have pays Refund back; GuaranteedNew repeats in a row can't happen.
]]

return table.freeze({
	Currency = "Credits",
	Cost = 75,
	Refund = 30, -- back for a style you already have
	GuaranteedNew = 4, -- after this many repeats in a row the next roll is always a new style
	Weights = table.freeze({ Uncommon = 52, Rare = 28, Epic = 14, Legendary = 4.5, Mythic = 1.5 }),
})
