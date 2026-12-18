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
	}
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

	return problems
end

return ConfigValidator
