--!strict
--[[
	Luck
	Owner: Person 1 (Core)

	Effective luck for a player (ModifierService.GetLuck):
	  L = clamp( (1 + sum of additive bonuses) * product of multipliers, 1, MaxLuck )

	Additive bonuses: Luck upgrade levels, timed "Luck" boosts, collection bonus,
	                  event/weather modifiers with Mode "Add", registered sources.
	Multipliers:      event/weather modifiers with Mode "Multiply", registered sources.

	L is then used by Shared.Probability.applyLuck (weight * L ^ LuckScaling).
]]

local Luck = {}

Luck.MaxLuck = 10

-- Collection bonus: +PerDiscovery luck for each distinct definition discovered, capped.
Luck.Collection = {
	PerDiscovery = 0.005,
	MaxBonus = 0.18,
}

return Luck
