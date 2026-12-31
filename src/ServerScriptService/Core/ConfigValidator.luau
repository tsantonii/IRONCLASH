--!strict
--[[
	ConfigValidator
	Owner: Person 1 (Core)

	Checks the Core-related Config modules for mistakes that would break odds,
	generation or saved data. CoreBootstrap runs it at startup and refuses to
	start Core if anything is wrong, so a bad config edit fails loudly in Studio
	instead of silently giving players wrong odds.

	ConfigValidator.check(configs?) -> { string }   -- list of problems; empty = OK
	configs defaults to the real Config modules; tests pass modified copies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config

local ConfigValidator = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function ConfigValidator.defaults()
	return {
		Rarities = require(Config.Rarities),
		Components = require(Config.Components),
		Mutations = require(Config.Mutations),
		LootPools = require(Config.LootPools),
		Currencies = require(Config.Currencies),
		Click = require(Config.Click),
		PartEconomy = require(Config.PartEconomy),
		Luck = require(Config.Luck),
		Inventory = require(Config.Inventory),
		CoreUpgrades = require(Config.CoreUpgrades),
		Weld = require(Config.Weld),
	}
end

-- Average value of one roll from `pool`, in Scrap (salvage) and Credits (sell), at the
-- highest luck the pool allows and the highest mutation chance. Used to refuse configs
-- where recycling parts pays back more than they cost.
function ConfigValidator.rollValue(c: any, pool: any): (number, number)
	local R, P, M = c.Rarities, c.PartEconomy, c.Mutations
	local luck = if pool.LuckAllowed == false then 1 else c.Luck.MaxLuck
	local weights = pool.RarityWeights or R.DefaultWeights
	local total = 0
	local adjusted = {}
	for rarity, w in weights do
		local tier = R.Tiers[rarity]
		local scaling = if tier.LuckAffected == false then 0 else (tier.LuckScaling or 0)
		adjusted[rarity] = if w > 0 then w * luck ^ scaling else 0
		total += adjusted[rarity]
	end
	local V = P.Value
	local cond = P.Condition
	local factor = (V.ConditionBase + V.ConditionPerPercent * (cond.Min + cond.Max) / 2)
		* (V.QualityBase + V.QualitySpan * 0.5)
		* (1 + M.MaxChance * (V.MutationBonus - 1))
	local scrap, credits = 0, 0
	for rarity, w in adjusted do
		local p = w / total
		scrap += p * (V.Salvage[rarity] or 0) * factor
		credits += if pool.SalvageOnly then 0 else p * (V.Sell[rarity] or 0) * factor
	end
	return scrap, credits
end

function ConfigValidator.check(configs: any?): { string }
	local c = configs or ConfigValidator.defaults()
	local problems = {}
	local function fail(message: string)
		table.insert(problems, message)
	end

	-- Rarities
	local R = c.Rarities
	local seenOrder = {}
	for i, id in R.Order do
		local tier = R.Tiers[id]
		if tier == nil then
			fail(`Rarities.Order[{i}] "{id}" has no tier`)
		else
			if tier.Order ~= i then
				fail(`Rarity {id}: Order {tier.Order} should be {i}`)
			end
			if not isFinite(tier.LuckScaling) or tier.LuckScaling < 0 then
				fail(`Rarity {id}: bad LuckScaling`)
			end
			if not isFinite(tier.StatMultiplier) or tier.StatMultiplier <= 0 then
				fail(`Rarity {id}: bad StatMultiplier`)
			end
			seenOrder[id] = true
		end
	end
	for id in R.Tiers do
		if not seenOrder[id] then
			fail(`Rarity {id} missing from Rarities.Order`)
		end
	end

	-- Components
	local C = c.Components
	if #C.Categories ~= 5 then
		fail("Components.Categories must have exactly 5 entries")
	end
	for _, category in C.Categories do
		if C.CategoryStats[category] == nil then
			fail(`Category {category} has no CategoryStats`)
		end
	end
	for id, def in C.Definitions do
		local where = `Definition {id}`
		if def.Id ~= id then
			fail(`{where}: Id mismatch`)
		end
		local stats = C.CategoryStats[def.Category]
		if stats == nil then
			fail(`{where}: unknown Category {tostring(def.Category)}`)
			continue
		end
		local minTier, maxTier = R.Tiers[def.MinRarity], R.Tiers[def.MaxRarity]
		if minTier == nil or maxTier == nil or minTier.Order > maxTier.Order then
			fail(`{where}: bad MinRarity/MaxRarity`)
		end
		local count = 0
		for stat, range in def.BaseStats do
			count += 1
			if table.find(stats, stat) == nil then
				fail(`{where}: stat {stat} not in category {def.Category}`)
			end
			if type(range) ~= "table" or not isFinite(range[1]) or not isFinite(range[2]) or range[1] > range[2] or range[1] < 0 then
				fail(`{where}: bad range for {stat}`)
			end
		end
		if count ~= #stats then
			fail(`{where}: BaseStats must list exactly {table.concat(stats, ", ")}`)
		end
		if type(def.Variants) ~= "table" or #def.Variants == 0 then
			fail(`{where}: needs at least one Variant`)
		else
			for _, v in def.Variants do
				if type(v.Id) ~= "string" or not isFinite(v.Weight) or v.Weight <= 0 then
					fail(`{where}: bad Variant`)
				end
			end
		end
		if def.EditionCap ~= nil and (not isFinite(def.EditionCap) or def.EditionCap < 1 or def.EditionCap ~= math.floor(def.EditionCap)) then
			fail(`{where}: bad EditionCap`)
		end
	end

	-- Mutations
	local M = c.Mutations
	for _, id in M.Order do
		local m = M.Types[id]
		if m == nil or not isFinite(m.Weight) or m.Weight <= 0 then
			fail(`Mutation {id}: bad Weight`)
		end
	end
	if not isFinite(M.BaseChance) or M.BaseChance < 0 or M.BaseChance > M.MaxChance or M.MaxChance > 1 then
		fail("Mutations: bad BaseChance/MaxChance")
	end

	-- Loot pools
	for poolId, pool in c.LootPools do
		local where = `Pool {poolId}`
		if type(pool.Cost) ~= "table" or c.Currencies.Info[pool.Cost.Currency] == nil then
			fail(`{where}: bad Cost currency`)
		elseif not isFinite(pool.Cost.Amount) or pool.Cost.Amount < 1 or pool.Cost.Amount ~= math.floor(pool.Cost.Amount) then
			fail(`{where}: Cost.Amount must be a whole number >= 1`)
		elseif c.Currencies.Info[pool.Cost.Currency].RobuxPurchasable and pool.PaidRandom ~= true then
			fail(`{where}: costs a Robux-purchasable currency, so PaidRandom must be true`)
		elseif pool.Cost.Currency == "Scrap" and pool.SalvageOnly ~= true then
			fail(`{where}: costs Scrap, which has no limit, so SalvageOnly must be true (its parts can't be sold for Credits)`)
		end
		local weights = pool.RarityWeights or R.DefaultWeights
		local total = 0
		for rarity, w in weights do
			if R.Tiers[rarity] == nil then
				fail(`{where}: unknown rarity {rarity}`)
			elseif not isFinite(w) or w < 0 then
				fail(`{where}: bad weight for {rarity}`)
			else
				total += w
				if w > 0 then
					local order = R.Tiers[rarity].Order
					local eligible = false
					for _, entry in pool.Entries do
						local def = C.Definitions[entry.DefinitionId]
						if def and entry.Weight > 0 and order >= R.Tiers[def.MinRarity].Order and order <= R.Tiers[def.MaxRarity].Order then
							eligible = true
							break
						end
					end
					if not eligible then
						fail(`{where}: rarity {rarity} has weight but no definition can drop at it`)
					end
				end
			end
		end
		if total <= 0 then
			fail(`{where}: rarity weights sum to zero`)
		end
		for _, entry in pool.Entries do
			if C.Definitions[entry.DefinitionId] == nil then
				fail(`{where}: unknown definition {tostring(entry.DefinitionId)}`)
			end
			if not isFinite(entry.Weight) or entry.Weight < 0 then
				fail(`{where}: bad entry weight`)
			end
		end
		if pool.Pity then
			for _, rule in pool.Pity do
				if R.Tiers[rule.Rarity] == nil or not isFinite(rule.Threshold) or rule.Threshold < 2 then
					fail(`{where}: bad Pity rule`)
				end
			end
		end
	end

	-- Part economy: condition, upgrades, salvage/sell values, discovery rewards
	local P = c.PartEconomy
	if P ~= nil then
		local cond = P.Condition
		if cond.Min ~= 1 or cond.Max ~= 100 then
			fail("PartEconomy.Condition: Min must be 1 and Max 100")
		end
		if not isFinite(cond.PerPoint) or cond.PerPoint <= 0 or 1 + (cond.Min - cond.Neutral) * cond.PerPoint <= 0 then
			fail("PartEconomy.Condition: PerPoint must be > 0 and keep every multiplier above 0")
		end
		-- Repairs: one repair must cost at least 5 times the salvage value it adds, at every rarity.
		local fix = P.Repair
		if fix ~= nil then
			if not isFinite(fix.Points) or fix.Points < 1 or fix.Points ~= math.floor(fix.Points) or fix.MaxCondition > cond.Max or fix.MaxCondition < cond.Min then
				fail("PartEconomy.Repair: Points must be a whole number >= 1 and MaxCondition a possible condition")
			end
			local addedValue = P.Value.ConditionPerPercent * fix.Points * (P.Value.QualityBase + P.Value.QualitySpan) * P.Value.MutationBonus
			if not isFinite(fix.CostFactor) or fix.CostFactor * 0.5 < addedValue * 5 then
				fail("PartEconomy.Repair: CostFactor is too low, repairing and salvaging could pay for itself")
			end
		end
		local Schema = require(script.Parent.PlayerDataService.Schema)
		if cond.Neutral ~= Schema.LEGACY_CONDITION then
			fail(`PartEconomy.Condition.Neutral ({cond.Neutral}) must equal Schema.LEGACY_CONDITION ({Schema.LEGACY_CONDITION}), or migrated parts change stats`)
		end
		if not isFinite(cond.RollSamples) or cond.RollSamples < 1 then
			fail("PartEconomy.Condition: RollSamples must be >= 1")
		end
		local lastMin = math.huge
		for _, label in cond.Labels do
			if type(label.Name) ~= "string" or not isFinite(label.Min) or label.Min >= lastMin then
				fail("PartEconomy.Condition.Labels: need names, highest Min first")
			end
			lastMin = label.Min
		end
		if lastMin > cond.Min then
			fail("PartEconomy.Condition.Labels: the last label must cover the lowest condition")
		end
		local U = P.Upgrade
		if not isFinite(U.MaxLevel) or U.MaxLevel < 0 or U.MaxLevel ~= math.floor(U.MaxLevel) then
			fail("PartEconomy.Upgrade: MaxLevel must be a whole number >= 0")
		end
		if not isFinite(U.StatBonusPerLevel) or U.StatBonusPerLevel < 0 then
			fail("PartEconomy.Upgrade: StatBonusPerLevel must be >= 0")
		end
		if not isFinite(U.BaseCost) or U.BaseCost <= 0 or not isFinite(U.CostGrowth) or U.CostGrowth < 1 then
			fail("PartEconomy.Upgrade: BaseCost must be > 0 and CostGrowth >= 1")
		end
		if c.Currencies.Info[U.Currency] == nil or c.Currencies.Info[P.Discovery.Currency] == nil then
			fail("PartEconomy: unknown upgrade or discovery currency")
		end
		local V = P.Value
		for _, rarity in R.Order do
			for name, list in { ["Upgrade.RarityCost"] = U.RarityCost, ["Value.Salvage"] = V.Salvage, ["Value.Sell"] = V.Sell, ["Discovery.Reward"] = P.Discovery.Reward } do
				local v = list[rarity]
				if not isFinite(v) or v < 0 then
					fail(`PartEconomy.{name}: missing or bad value for {rarity}`)
				end
			end
		end
		if not isFinite(V.UpgradeRefund) or V.UpgradeRefund < 0 or V.UpgradeRefund >= 1 then
			fail("PartEconomy.Value: UpgradeRefund must be in [0, 1)")
		end
		if not isFinite(V.MaxBatch) or V.MaxBatch < 1 or V.MaxBatch > 200 then
			fail("PartEconomy.Value: MaxBatch must be 1..200")
		end
		-- No money loops: buying parts and recycling them must always lose.
		local rates = {}
		for poolId, pool in c.LootPools do
			local currency = type(pool.Cost) == "table" and pool.Cost.Currency
			if (currency == "Scrap" or currency == "Credits") and isFinite(pool.Cost.Amount) and pool.Cost.Amount > 0 then
				local ok, scrap, credits = pcall(ConfigValidator.rollValue, c, pool)
				if ok then
					local rate = { Scrap = scrap / pool.Cost.Amount, Credits = credits / pool.Cost.Amount, Currency = currency }
					rates[poolId] = rate
					if rate[currency] >= V.MaxReturnSameCurrency then
						fail(
							`PartEconomy: recycling {poolId} parts returns {math.floor(rate[currency] * 100)}% of their {currency} cost (limit {math.floor(V.MaxReturnSameCurrency * 100)}%)`
						)
					end
				end
			end
		end
		for a, ra in rates do
			for b, rb in rates do
				if ra.Currency == "Scrap" and rb.Currency == "Credits" then
					local trip = ra.Credits * rb.Scrap
					if trip >= V.MaxReturnRoundTrip then
						fail(`PartEconomy: {a} -> sell -> {b} -> salvage returns {math.floor(trip * 100)}% (limit {math.floor(V.MaxReturnRoundTrip * 100)}%)`)
					end
				end
			end
		end
	end

	-- Click security
	local K = c.Click
	if not isFinite(K.SecurityFloor) or K.SecurityFloor < 0.05 or K.SecurityFloor > K.SecurityCeiling then
		fail("Click: SecurityFloor must be >= 0.05 and <= SecurityCeiling")
	end
	if not isFinite(K.MinInterval) or K.MinInterval < K.SecurityFloor or K.MinInterval > K.SecurityCeiling then
		fail("Click: MinInterval outside [SecurityFloor, SecurityCeiling] (it will be clamped)")
	end
	if not isFinite(K.JitterTolerance) or K.JitterTolerance < 0 or K.JitterTolerance >= K.SecurityFloor then
		fail("Click: JitterTolerance must be >= 0 and below SecurityFloor")
	end
	local AC = K.AutoClick
	if AC ~= nil then
		if type(AC.Enabled) ~= "boolean" then
			fail("Click.AutoClick: Enabled must be true or false")
		end
		if not isFinite(AC.IntervalSeconds) or AC.IntervalSeconds < K.SecurityCeiling then
			fail("Click.AutoClick: IntervalSeconds must be >= SecurityCeiling (auto-click must be slower than manual)")
		end
		if not isFinite(AC.RewardMultiplier) or AC.RewardMultiplier < 0 or AC.RewardMultiplier > 1 then
			fail("Click.AutoClick: RewardMultiplier must be between 0 and 1")
		end
		if not isFinite(AC.MaxSessionSeconds) or AC.MaxSessionSeconds < 60 then
			fail("Click.AutoClick: MaxSessionSeconds must be >= 60")
		end
	end
	local A = K.AutoScavenge
	if type(A) ~= "table" or not isFinite(A.TickSeconds) or A.TickSeconds < 1 then
		fail("Click.AutoScavenge: TickSeconds must be >= 1")
	elseif A.Offline ~= nil then
		local O = A.Offline
		if type(O.Enabled) ~= "boolean" then
			fail("Click.AutoScavenge.Offline: Enabled must be true or false")
		end
		if not isFinite(O.RateMultiplier) or O.RateMultiplier < 0 or O.RateMultiplier > 1 then
			fail("Click.AutoScavenge.Offline: RateMultiplier must be between 0 and 1")
		end
		if not isFinite(O.MinSeconds) or O.MinSeconds < 0 or not isFinite(O.MaxSeconds) or O.MaxSeconds < O.MinSeconds then
			fail("Click.AutoScavenge.Offline: need 0 <= MinSeconds <= MaxSeconds")
		end
	end

	-- Limits: live bonuses (game passes) must fit under the hard cap with every upgrade bought,
	-- or a pass would promise slots the player can never get.
	local Inv, U = c.Inventory, c.CoreUpgrades
	if Inv and U then
		local bonus = Inv.MaxBonus or {}
		for _, kind in { "Capacity", "Loadouts" } do
			local b = bonus[kind]
			if b == nil or not isFinite(b) or b < 0 or b ~= math.floor(b) then
				fail(`Inventory.MaxBonus.{kind} must be a whole number >= 0`)
			end
		end
		local slots = U.LoadoutSlots
		if isFinite(bonus.Loadouts) and slots and Inv.BaseLoadouts + slots.MaxLevel * slots.PerLevel + bonus.Loadouts > Inv.MaxLoadouts then
			fail("Inventory: BaseLoadouts + all LoadoutSlots upgrades + MaxBonus.Loadouts is over MaxLoadouts")
		end
	end

	-- Welding stations: every level must be a jump the player notices, and dearer than the last.
	local W = c.Weld
	if W then
		for i, level in W.Levels do
			local before = W.Levels[i - 1]
			if not isFinite(level.Bonus) or level.Bonus < 0 then
				fail(`Weld: level {i} needs a Bonus of at least 0`)
			elseif before and (not isFinite(level.Cost) or level.Cost % 1 ~= 0 or level.Cost <= (before.Cost or 0) or level.Cost > c.Currencies.MaxTransaction) then
				fail(`Weld: level {i} needs a whole Cost above the level before`)
			elseif before and 1 + level.Bonus < 1.5 * (1 + before.Bonus) then
				fail(`Weld: level {i} must make at least 1.5 times the Scrap of the level before`)
			end
		end
	end

	return problems
end

return ConfigValidator
