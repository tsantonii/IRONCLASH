--!strict
--[[
	Rarities
	Owner: Person 1 (Core). Colours/effects: Person 3. Prices per rarity: Person 4.

	Fifteen tiers, lowest to highest. Ids are stable save-data identifiers: never rename one.

	Per tier:
	  Order          1..15, used for comparisons ("at least Epic")
	  LuckScaling    exponent s in  adjustedWeight = weight * luck ^ s  (see Shared.Probability)
	  LuckAffected   false = luck never changes this tier's weight
	  StatMultiplier rolled stats are multiplied by this
	  Serialized     true = every copy gets a global serial number (SerialService)
	  Origin         "Boss" or "Season": only parts from there can have it (Rarities.canHave)
	  Color          placeholder for UI (Person 3 owns final values)
]]

local Rarities = {}

Rarities.Order = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Exotic",
	"Mythic",
	"Divine",
	"Celestial",
	"Relic",
	"Seasonal",
	"Ascendant",
	"Secret",
	"Primordial",
	"Exclusive",
}

Rarities.Tiers = {
	Common = { Order = 1, LuckScaling = 0, StatMultiplier = 1.0, Serialized = false, Color = Color3.fromRGB(190, 190, 190) },
	Uncommon = { Order = 2, LuckScaling = 0.25, StatMultiplier = 1.15, Serialized = false, Color = Color3.fromRGB(90, 200, 90) },
	Rare = { Order = 3, LuckScaling = 0.5, StatMultiplier = 1.35, Serialized = false, Color = Color3.fromRGB(70, 140, 255) },
	Epic = { Order = 4, LuckScaling = 0.75, StatMultiplier = 1.6, Serialized = false, Color = Color3.fromRGB(170, 80, 255) },
	Legendary = { Order = 5, LuckScaling = 1.0, StatMultiplier = 2.0, Serialized = false, Color = Color3.fromRGB(255, 170, 40) },
	-- Exotic: the step between Legendary and Mythic that most lines can reach.
	Exotic = { Order = 6, LuckScaling = 1.05, StatMultiplier = 2.25, Serialized = false, Color = Color3.fromRGB(190, 255, 60) },
	Mythic = { Order = 7, LuckScaling = 1.1, StatMultiplier = 2.5, Serialized = false, Color = Color3.fromRGB(255, 60, 90) },
	Divine = { Order = 8, LuckScaling = 1.2, StatMultiplier = 3.1, Serialized = false, Color = Color3.fromRGB(255, 240, 150) },
	Celestial = { Order = 9, LuckScaling = 1.3, StatMultiplier = 3.8, Serialized = false, Color = Color3.fromRGB(120, 230, 255) },
	-- Relic: the best version of a boss part; only bosses drop them.
	Relic = { Order = 10, LuckScaling = 1.2, StatMultiplier = 4.0, Serialized = false, Origin = "Boss", Color = Color3.fromRGB(214, 92, 40) },
	-- Seasonal: the best version of an event part; only made while its season runs.
	Seasonal = { Order = 11, LuckScaling = 1.2, StatMultiplier = 4.0, Serialized = false, Origin = "Season", Color = Color3.fromRGB(90, 255, 225) },
	-- Ascendant: the best a limited part can be; Apex parts can go further.
	Ascendant = { Order = 12, LuckScaling = 1.2, StatMultiplier = 4.3, Serialized = false, Color = Color3.fromRGB(255, 190, 240) },
	-- Secret: luck helps, but less than Celestial so luck stacking can't make Secrets common.
	Secret = { Order = 13, LuckScaling = 1.0, StatMultiplier = 4.6, Serialized = true, Color = Color3.fromRGB(20, 20, 20) },
	-- Primordial: the rarest thing a machine can make. Numbered like a Secret.
	Primordial = { Order = 14, LuckScaling = 1.0, StatMultiplier = 5.4, Serialized = true, Color = Color3.fromRGB(60, 255, 140) },
	-- Exclusive: event/limited only. Never affected by luck.
	Exclusive = { Order = 15, LuckScaling = 0, LuckAffected = false, StatMultiplier = 4.0, Serialized = true, Color = Color3.fromRGB(255, 255, 255) },
}

-- Default rarity weights for a pool that doesn't define its own (parts per million).
Rarities.DefaultWeights = {
	Common = 593900,
	Uncommon = 250000,
	Rare = 100000,
	Epic = 35000,
	Legendary = 10000,
	Exotic = 6000,
	Mythic = 4000,
	Divine = 800,
	Celestial = 180,
	Relic = 0,
	Seasonal = 0,
	Ascendant = 95,
	Secret = 20,
	Primordial = 5,
	Exclusive = 0,
}

-- Can a part of this definition ever be this rarity? (Its range, minus tiers that belong to other sources.)
function Rarities.canHave(definition: any, rarity: string): boolean
	local tier = Rarities.Tiers[rarity]
	local low, high = Rarities.Tiers[definition.MinRarity], Rarities.Tiers[definition.MaxRarity]
	if tier == nil or tier.Order < low.Order or tier.Order > high.Order then
		return false
	end
	return tier.Origin == nil or (tier.Origin == "Boss" and (definition.Boss ~= nil or definition.Contender ~= nil)) or (tier.Origin == "Season" and definition.Season ~= nil)
end

function Rarities.isValid(id: any): boolean
	return type(id) == "string" and Rarities.Tiers[id] ~= nil
end

return Rarities
