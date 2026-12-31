--!strict
--[[
	PartEconomy
	Owner: Person 1 (Core) for the structure and the safety rules.
	Balance numbers (values, costs, rewards) may be tuned by Person 4 through a PR.
	ConfigValidator refuses to start Core if a change would let players make money
	in a loop (buy parts -> sell or salvage them for more than they cost).

	Everything here is per part (ComponentInstance) and is used by Shared.PartMath,
	which both the server and the UI call, so the numbers players see are the
	numbers the server uses.
]]

local PartEconomy = {}

-- Condition: every rolled part gets a whole-number condition from 1 to 100 (100 = best).
-- It multiplies the part's stats: 1 + (Condition - Neutral) * PerPoint
--   1% = x0.881, 55% = x1.00, 100% = x1.099
PartEconomy.Condition = {
	Min = 1,
	Max = 100,
	Neutral = 55, -- condition with no stat change; parts made before conditions existed get this
	PerPoint = 0.0022,
	-- How many uniform rolls are averaged. 1 = every condition equally likely;
	-- 2 = most parts land near the middle and 1% / 100% are rare finds.
	RollSamples = 2,
	-- Names for the UI, highest first: a part gets the first label whose Min it reaches.
	Labels = {
		{ Min = 90, Name = "Pristine" },
		{ Min = 70, Name = "Good" },
		{ Min = 40, Name = "Used" },
		{ Min = 15, Name = "Worn" },
		{ Min = 1, Name = "Battered" },
	},
}

-- Upgrades: pay Credits to raise a part's level. Each level adds StatBonusPerLevel to every stat.
-- Cost of going from level L to L + 1 = round(BaseCost * RarityCost[rarity] * CostGrowth ^ L)
PartEconomy.Upgrade = {
	Currency = "Credits",
	MaxLevel = 10,
	StatBonusPerLevel = 0.03, -- +3% per level, +30% at level 10
	BaseCost = 25,
	CostGrowth = 1.45,
	RarityCost = {
		Common = 1,
		Uncommon = 1.4,
		Rare = 2,
		Epic = 3,
		Legendary = 4.5,
		Exotic = 5.6,
		Mythic = 7,
		Divine = 11,
		Celestial = 17,
		Relic = 20,
		Seasonal = 20,
		Ascendant = 22,
		Secret = 26,
		Primordial = 34,
		Exclusive = 22,
	},
}

-- Repairs: pay Scrap to raise a part's condition, so good finds in bad shape are worth keeping.
-- Stops below the best rolls, so a naturally Pristine part stays special. At most +7.7% stats from Neutral.
-- Cost = round(Value.Salvage[rarity] * CostFactor * (0.5 + condition / 100)): always many times what the
-- better condition adds to the part's salvage or sell value (ConfigValidator checks).
PartEconomy.Repair = {
	Currency = "Scrap",
	Points = 5, -- condition per repair
	MaxCondition = 90,
	CostFactor = 2,
}

-- What a part is worth when it is destroyed.
--   Salvage -> Scrap, Sell -> Credits.
--   value = round(Base[rarity] * conditionFactor * qualityFactor * mutationFactor)
--   conditionFactor = ConditionBase + ConditionPerPercent * Condition   (1% = x0.61, 100% = x1.40)
--   qualityFactor   = QualityBase + QualitySpan * Quality              (x0.9 .. x1.1)
--   mutationFactor  = MutationBonus if the part has a mutation (finish), else 1
-- Selling also refunds UpgradeRefund of the Credits spent upgrading the part.
-- Parts from a SalvageOnly machine (Config.LootPools: the Scrap Heap) sell for that refund only.
PartEconomy.Value = {
	Salvage = {
		Common = 20,
		Uncommon = 40,
		Rare = 90,
		Epic = 220,
		Legendary = 550,
		Exotic = 900,
		Mythic = 1400,
		Divine = 3500,
		Celestial = 9000,
		Relic = 12000,
		Seasonal = 12000,
		Ascendant = 16000,
		Secret = 25000,
		Primordial = 60000,
		Exclusive = 15000,
	},
	Sell = {
		Common = 4,
		Uncommon = 8,
		Rare = 18,
		Epic = 25,
		Legendary = 50,
		Exotic = 70,
		Mythic = 120,
		Divine = 300,
		Celestial = 750,
		Relic = 950,
		Seasonal = 950,
		Ascendant = 1300,
		Secret = 2000,
		Primordial = 3500,
		Exclusive = 1200,
	},
	ConditionBase = 0.6,
	ConditionPerPercent = 0.008,
	QualityBase = 0.9,
	QualitySpan = 0.2,
	MutationBonus = 1.25,
	UpgradeRefund = 0.5,
	-- Most parts a single salvage or sell request may contain.
	MaxBatch = 50,
	-- Safety limits checked by ConfigValidator at the highest luck: the average value of a
	-- machine roll, in the machine's own currency, must stay below this share of its cost...
	MaxReturnSameCurrency = 0.6,
	-- ...and a Scrap -> Credits -> Scrap (or the reverse) round trip must lose at least half.
	MaxReturnRoundTrip = 0.5,
}

-- Collection reward: the first time a player gets a part line (definition) at a rarity
-- they have never had for it, they earn Credits. Paid once per definition and rarity.
-- A small extra on top of the part itself: a common find pays less than a won fight, a legendary one less than a Foundry.
PartEconomy.Discovery = {
	Currency = "Credits",
	Reward = {
		Common = 3,
		Uncommon = 5,
		Rare = 10,
		Epic = 20,
		Legendary = 40,
		Exotic = 60,
		Mythic = 80,
		Divine = 150,
		Celestial = 250,
		Relic = 350,
		Seasonal = 350,
		Ascendant = 400,
		Secret = 600,
		Primordial = 1500,
		Exclusive = 400,
	},
	-- Sources that never pay a discovery reward (support grants and tests). Trade is listed for clarity:
	-- InventoryService skips the collection entirely for traded parts, so they never pay anyway.
	NoRewardSources = { Admin = true, Test = true, Trade = true },
}

return PartEconomy
