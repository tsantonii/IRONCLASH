--!strict
--[[
	PartShop
	Owner: Person 4 (Economy and Progression) for the numbers, Person 1 (Core) for the rules that use them.

	The parts shop: six real parts for sale, new ones every RestockSeconds. Everyone in a server sees the same
	parts and each player can buy each of them once. You see exactly what you get, so nothing here is a gamble.
	Core.PartShopService rolls the stock with the same factory as the machines (condition, mutation, variant).

	How often a restock has something great (tests check): Mythic or better about twice an hour, Divine or
	better about every hour and a half, Celestial or better a few times a day.

	  PartShop.window(now) -> number        which restock this is
	  PartShop.endsAt(now) -> number        when the next one comes
	  PartShop.price(component, special) -> number
]]

local PartEconomy = require(script.Parent.PartEconomy)
local Mutations = require(script.Parent.Mutations)

local PartShop = {}

PartShop.RestockSeconds = 5 * 60
PartShop.Currency = "Credits"
PartShop.Source = "Shop"

-- What each place on the counter can hold (relative chances). ShopLuck boosts multiply the tiers in LuckTiers.
local REGULAR = { Uncommon = 38, Rare = 34, Epic = 17, Legendary = 7, Exotic = 2.5, Mythic = 1.1, Divine = 0.3, Celestial = 0.08, Ascendant = 0.02 }
local PREMIUM = { Epic = 50, Legendary = 30, Exotic = 12, Mythic = 5.5, Divine = 1.8, Celestial = 0.5, Ascendant = 0.15 }
PartShop.Special = { Epic = 45, Legendary = 32, Exotic = 14, Mythic = 6, Divine = 2, Celestial = 0.7, Ascendant = 0.2 } :: { [string]: number }
PartShop.Slots = {
	{ Weights = REGULAR },
	{ Weights = REGULAR },
	{ Weights = REGULAR },
	{ Weights = REGULAR },
	{ Weights = PREMIUM, Premium = true },
	-- Sometimes a part machines don't sell: limited, boss or this season's. Otherwise a regular one.
	{ Weights = REGULAR, SpecialChance = 0.35 },
} :: { { Weights: { [string]: number }, Premium: boolean?, SpecialChance: number? } }
PartShop.LuckTiers = { Legendary = true, Exotic = true, Mythic = true, Divine = true, Celestial = true, Ascendant = true }
PartShop.MaxLuck = 5

-- Shop parts are three times as likely to be mutated, and special looks twice as likely, as machine parts.
PartShop.MutationMultiplier = 3
PartShop.VariantMultiplier = 2

-- Credits for a part in neutral condition with nothing special about it.
PartShop.Price = {
	Common = 60,
	Uncommon = 100,
	Rare = 190,
	Epic = 500,
	Legendary = 1800,
	Exotic = 4500,
	Mythic = 10000,
	Divine = 40000,
	Celestial = 130000,
	Ascendant = 350000,
} :: { [string]: number }
PartShop.SpecialPrice = 1.6
PartShop.ConditionPrice = { AtWorst = 0.8, AtBest = 1.3 }
PartShop.MutationPrice = { Common = 1.15, Rarest = 1.8 } -- between them by how rare the mutation is
PartShop.VariantPrice = { Weathered = 0.95, Carbon = 1.05, Chrome = 1.1, Neon = 1.2, Warlord = 1.2, Gilded = 1.4 } :: { [string]: number }
PartShop.SeasonVariantPrice = 1.5

function PartShop.window(now: number): number
	return math.floor(now / PartShop.RestockSeconds)
end

function PartShop.endsAt(now: number): number
	return (PartShop.window(now) + 1) * PartShop.RestockSeconds
end

local heaviest = 0
for _, m in Mutations.Types do
	heaviest = math.max(heaviest, m.Weight)
end

local function mutationFactor(id: string?): number
	local m = id and Mutations.Types[id]
	if not m or id == Mutations.NONE then
		return 1
	end
	-- Weights go from 1 (Radiant) to the most common one: compare them on a log scale.
	local rare = 1 - math.log(math.max(m.Weight, 1)) / math.log(math.max(heaviest, 2))
	return PartShop.MutationPrice.Common + (PartShop.MutationPrice.Rarest - PartShop.MutationPrice.Common) * rare
end

-- Three meaningful digits: 1,847 -> 1,850.
local function tidy(x: number): number
	local step = 10 ^ math.max(0, math.floor(math.log10(x)) - 2)
	return math.floor(x / step + 0.5) * step
end

function PartShop.price(component: any, special: boolean?): number
	local base = PartShop.Price[component.Rarity]
	assert(base, "PartShop has no price for " .. tostring(component.Rarity))
	local C = PartEconomy.Condition
	local condition = (component.Condition - C.Min) / (C.Max - C.Min)
	local factor = PartShop.ConditionPrice.AtWorst + (PartShop.ConditionPrice.AtBest - PartShop.ConditionPrice.AtWorst) * condition
	factor *= mutationFactor(component.Mutation)
	if component.Variant ~= "Standard" then
		factor *= PartShop.VariantPrice[component.Variant] or PartShop.SeasonVariantPrice
	end
	return tidy(base * factor * (if special then PartShop.SpecialPrice else 1))
end

return PartShop
