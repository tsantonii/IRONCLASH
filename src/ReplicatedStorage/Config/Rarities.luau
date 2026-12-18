--!strict
--[[
	Rarities
	Owner: Person 1 (Core). Colours/effects: Person 3. Prices per rarity: Person 4.

	Ten tiers, lowest to highest. Ids are stable save-data identifiers: never rename one.

	Per tier:
	  Order          1..10, used for comparisons ("at least Epic")
	  LuckScaling    exponent s in  adjustedWeight = weight * luck ^ s  (see Shared.Probability)
	  LuckAffected   false = luck never changes this tier's weight
	  StatMultiplier rolled stats are multiplied by this
	  Serialized     true = every copy gets a global serial number (SerialService)
	  Color          placeholder for UI (Person 3 owns final values)
]]

local Rarities = {}

Rarities.Order = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Divine",
	"Celestial",
	"Secret",
	"Exclusive",
}

Rarities.Tiers = {
	Common = { Order = 1, LuckScaling = 0, StatMultiplier = 1.0, Serialized = false, Color = Color3.fromRGB(190, 190, 190) },
	Uncommon = { Order = 2, LuckScaling = 0.25, StatMultiplier = 1.15, Serialized = false, Color = Color3.fromRGB(90, 200, 90) },
	Rare = { Order = 3, LuckScaling = 0.5, StatMultiplier = 1.35, Serialized = false, Color = Color3.fromRGB(70, 140, 255) },
	Epic = { Order = 4, LuckScaling = 0.75, StatMultiplier = 1.6, Serialized = false, Color = Color3.fromRGB(170, 80, 255) },
	Legendary = { Order = 5, LuckScaling = 1.0, StatMultiplier = 2.0, Serialized = false, Color = Color3.fromRGB(255, 170, 40) },
	Mythic = { Order = 6, LuckScaling = 1.1, StatMultiplier = 2.5, Serialized = false, Color = Color3.fromRGB(255, 60, 90) },
	Divine = { Order = 7, LuckScaling = 1.2, StatMultiplier = 3.1, Serialized = false, Color = Color3.fromRGB(255, 240, 150) },
	Celestial = { Order = 8, LuckScaling = 1.3, StatMultiplier = 3.8, Serialized = false, Color = Color3.fromRGB(120, 230, 255) },
	-- Secret: luck helps, but less than Celestial so luck stacking can't make Secrets common.
	Secret = { Order = 9, LuckScaling = 1.0, StatMultiplier = 4.6, Serialized = true, Color = Color3.fromRGB(20, 20, 20) },
	-- Exclusive: event/limited only. Never affected by luck.
	Exclusive = { Order = 10, LuckScaling = 0, LuckAffected = false, StatMultiplier = 4.0, Serialized = true, Color = Color3.fromRGB(255, 255, 255) },
}

-- Default rarity weights for a pool that doesn't define its own (parts per million).
Rarities.DefaultWeights = {
	Common = 600000,
	Uncommon = 250000,
	Rare = 100000,
	Epic = 35000,
	Legendary = 10000,
	Mythic = 4000,
	Divine = 800,
	Celestial = 180,
	Secret = 20,
	Exclusive = 0,
}

function Rarities.isValid(id: any): boolean
	return type(id) == "string" and Rarities.Tiers[id] ~= nil
end

return Rarities
