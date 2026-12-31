--!strict
--[[
	EconomyValidator
	Owner: Person 4 (Economy and Progression)

	Checks every economy config at startup (ProgressionBootstrap refuses to start on a problem) and in the tests,
	so a typo or an exploitable number is caught before players see it.

	  EconomyValidator.check(configs) -> { string }     problems; empty = fine
	  configs = { Upgrades, MachineProgression, BattleRewards, BossDrops, Leaderboards, Tournaments, Trading, Market?,
	              Store, SeasonalEconomy, LootPools, Cosmetics, Seasons? }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local CoreUpgrades = require(Config.CoreUpgrades) :: any
local Currencies = require(Config.Currencies) :: any
local InventoryConfig = require(Config.Inventory) :: any
local Rarities = require(Config.Rarities) :: any
local CombatConfig = require(Config.CombatConfig) :: any
local Components = require(Config.Components) :: any
local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local EconomyValidator = {}

local function whole(n: any, min: number, max: number): boolean
	return type(n) == "number" and n == n and n % 1 == 0 and n >= min and n <= max
end

local function between(n: any, min: number, max: number): boolean
	return type(n) == "number" and n == n and n >= min and n <= max
end

function EconomyValidator.check(c: any): { string }
	local problems: { string } = {}
	local function fail(message: string)
		table.insert(problems, message)
	end
	local function rewards(list: any, where: string, kinds: { string }?)
		for _, problem in Rewards.validate(list, where, kinds) do
			fail(problem)
		end
	end
	local function requires(list: any, where: string)
		for _, r in list or {} do
			if not Metrics.isValid(r.Metric) or not whole(r.Count, 1, 1e9) then
				fail(`{where}: bad requirement {tostring(r.Metric)}`)
			end
		end
	end

	---------------------------------------------------------------- Upgrades
	for id, def in c.Upgrades.List do
		local where = "Upgrades." .. id
		if not Currencies.isValid(def.Currency) then
			fail(where .. ": unknown currency")
		end
		if not between(def.BaseCost, 1, 1e9) or not between(def.Growth, 1, 10) then
			fail(where .. ": BaseCost must be at least 1 and Growth at least 1")
		elseif def.Source == "Core" and type(CoreUpgrades[id]) ~= "table" then
			fail(where .. ": Core has no such upgrade")
		elseif def.Source ~= "Core" and (def.Source ~= "Progression" or not whole(def.MaxLevel, 1, 1000) or not between(def.PerLevel, 1e-6, 1000)) then
			fail(where .. ": needs Source, MaxLevel and PerLevel")
		else
			local last = c.Upgrades.cost(id, c.Upgrades.maxLevel(id) - 1)
			if last == nil or last > Currencies.MaxTransaction then
				fail(where .. ": the last level costs more than one transaction allows")
			end
		end
		requires(def.Requires, where)
	end

	---------------------------------------------------------------- Machines
	for id in c.LootPools do
		if c.MachineProgression.Machines[id] == nil then
			fail(`MachineProgression: {id} has no unlock rule, so nobody could open it`)
		end
	end
	for id, machine in c.MachineProgression.Machines do
		if c.LootPools[id] == nil then
			fail(`MachineProgression: no loot pool {id}`)
		end
		requires(machine.Requires, "MachineProgression." .. id)
	end
	local production = c.MachineProgression.Production
	if not between(production.MinSeconds, 1, 3600) or not between(production.BaseSeconds, production.MinSeconds, 3600) then
		fail("MachineProgression.Production: needs 1 <= MinSeconds <= BaseSeconds")
	end

	---------------------------------------------------------------- Battles
	local battle = c.BattleRewards
	if not between(battle.Pve.FirstClearMultiplier, 1, 100) then
		fail("BattleRewards.Pve.FirstClearMultiplier must be 1 to 100")
	end
	for level, amount in battle.Pve.FirstClearCores do
		if tonumber(level) == nil or not whole(amount, 1, 1000) then
			fail("BattleRewards.Pve.FirstClearCores: bad entry " .. tostring(level))
		end
	end
	if not whole(battle.Pve.WinCredits, 0, 1000) then
		fail("BattleRewards.Pve.WinCredits must be a whole number")
	end
	-- Cores are also sold for Robux, so fights may only pay a few a day.
	if not whole(battle.Pve.RepeatBossCores, 0, 10) or not whole(battle.Pve.RepeatBossCoresPerDay, 0, 20) then
		fail("BattleRewards.Pve: RepeatBossCores 0-10 and RepeatBossCoresPerDay 0-20")
	end
	for currency, amount in battle.Tutorial do
		if currency == "Cores" or not whole(amount, 0, 100000) then
			fail("BattleRewards.Tutorial: whole amounts, no Cores")
		end
	end
	for _, mode in { "Casual" } do
		for _, key in { "Win", "Draw", "Loss", "WinPoints", "DrawPoints", "LossPoints" } do
			if not whole(battle.Pvp[mode] and battle.Pvp[mode][key], 0, 10000) then
				fail(`BattleRewards.Pvp.{mode}.{key} must be a whole number`)
			end
		end
	end
	if not whole(battle.Pvp.MaxPerDay, 0, 10000) or not whole(battle.Pvp.MaxPerOpponentPerDay, 0, 10000) then
		fail("BattleRewards.Pvp: needs daily limits")
	end

	---------------------------------------------------------------- Campaign drops
	for level = 1, 60 do
		if c.BossDrops.isBoss(level) and #c.BossDrops.parts(level) == 0 then
			fail(`BossDrops: the boss of level {level} has no part of its own`)
		end
		for rarity, weight in c.BossDrops.weights(level) do
			if #c.BossDrops.pool(level, rarity) == 0 or not between(weight, 1e-6, 1000) then
				fail(`BossDrops: level {level} can't drop at {rarity}`)
			end
		end
		if not between(c.BossDrops.chance(level, 1), 0, c.BossDrops.MaxChance) then
			fail(`BossDrops: bad chance at level {level}`)
		end
	end
	if not between(c.BossDrops.MaxChance, 0, 1) then
		fail("BossDrops: MaxChance must be 0 to 1")
	end

	---------------------------------------------------------------- Cosmetics
	local C = c.Cosmetics
	for id, entry in C.List do
		local where = "Cosmetics." .. tostring(id)
		if not table.find(C.Kinds, entry.Kind) or Rarities.Tiers[entry.Rarity] == nil or type(entry.DisplayName) ~= "string" then
			fail(where .. ": needs a Kind, a Rarity and a DisplayName")
		end
		if entry.Source == "Crate" and C.Weights[entry.Rarity] == nil then
			fail(where .. ": its rarity has no crate weight")
		elseif entry.Source == "Pass" then
			local pass = c.Store.Passes[entry.Pass]
			if pass == nil or not table.find(pass.Cosmetics or {}, id) then
				fail(where .. ": its pass doesn't name it")
			end
		elseif entry.Source ~= "Crate" and entry.Source ~= "Default" then
			fail(where .. ": bad Source")
		end
	end
	for kind, id in C.Default do
		if C.List[id] == nil or C.List[id].Kind ~= kind or C.List[id].Source ~= "Default" then
			fail("Cosmetics.Default: everybody must have the default " .. kind)
		end
	end
	if not Currencies.isValid(C.Currency) then
		fail("Cosmetics: unknown currency")
	end
	-- Robux buys Cores, so a crate for Cores would be a paid random item.
	for _, product in c.Store.Products do
		for _, r in product.Rewards or {} do
			if r.Currency == C.Currency then
				fail("Cosmetics: crates can't cost something that is sold for Robux")
			end
		end
	end
	for id, crate in C.Crates do
		if not whole(crate.Cost, 1, 100000) or not whole(crate.Refund, 0, crate.Cost - 1) or not whole(crate.GuaranteedNew, 1, 100) then
			fail(`Cosmetics.Crates.{id}: needs Cost, a smaller Refund and GuaranteedNew`)
		end
		if #C.odds(id, {}, false) == 0 or not table.find(C.CrateOrder, id) then
			fail(`Cosmetics.Crates.{id}: empty or not in CrateOrder`)
		end
	end
	---------------------------------------------------------------- Leaderboards
	local stores = {}
	for id, board in c.Leaderboards.Boards do
		local where = "Leaderboards." .. id
		if type(board.Store) ~= "string" or #board.Store > 25 or stores[board.Store] then
			fail(where .. ": Store must be a unique name of at most 25 characters")
		else
			stores[board.Store] = true
		end
		if board.Period == "AllTime" then
			if not Metrics.isValid(board.Metric) then
				fail(where .. ": unknown metric")
			end
		elseif board.Period ~= "Week" and board.Period ~= "Season" then
			fail(where .. ": bad Period")
		end
	end
	---------------------------------------------------------------- Tournaments
	local T = c.Tournaments
	if not between(T.RegistrationSeconds, 10, T.CycleSeconds - 1) then
		fail("Tournaments: registration must fit inside the cycle")
	end
	if not whole(T.MinEntrants, 2, 64) or not whole(T.MaxEntrants, T.MinEntrants, 64) then
		fail("Tournaments: entrants must be 2 to 64")
	end
	if T.BestOf ~= 1 and T.BestOf ~= 3 then
		fail("Tournaments: BestOf must be 1 or 3")
	end
	if not between(T.FeeShare, 0, 1) then
		fail("Tournaments: FeeShare must be 0 to 1, or fees would print money")
	end
	-- Place 3 is paid twice (both losing semi-finalists).
	if (T.Shares[1] or 0) + (T.Shares[2] or 0) + 2 * (T.Shares[3] or 0) > 1 + 1e-9 then
		fail("Tournaments: Shares pay out more than the pool")
	end
	if T.Types.Standard == nil or T.Types.Standard.Season then
		fail("Tournaments: Standard is the fallback type and must exist all year")
	end
	for _, id in T.Rotation do
		if T.Types[id] == nil then
			fail("Tournaments.Rotation: unknown type " .. tostring(id))
		end
	end
	for id, typeDef in T.Types do
		local rules = typeDef.Rules
		if not whole(typeDef.Fee, 0, 100000) then
			fail(`Tournaments.{id}: Fee must be a whole number`)
		end
		if rules.Style and CombatConfig.Styles[rules.Style] == nil then
			fail(`Tournaments.{id}: unknown fighting style {rules.Style}`)
		end
		if rules.MinRarity and (Rarities.Tiers[rules.MinRarity] == nil or not whole(rules.MinRarityCount, 1, 5)) then
			fail(`Tournaments.{id}: bad rarity rule`)
		end
	end

	---------------------------------------------------------------- Trading
	local trade = c.Trading
	if not whole(trade.MaxItems, 1, 20) or not between(trade.ReviewSeconds, 3, 60) or not whole(trade.MaxPerDay, 1, 1000) then
		fail("Trading: MaxItems 1-20, ReviewSeconds 3-60 and MaxPerDay 1-1000")
	end
	requires(trade.Requires, "Trading")

	---------------------------------------------------------------- Market
	local m = c.Market
	if m then
		if Currencies.Info[m.Currency] == nil then
			fail("Market: Currency must be a currency in Config.Currencies")
		end
		if not between(m.FeePercent, 0, 50) or not whole(m.MinPrice, 1, m.MaxPrice) or not whole(m.MaxPrice, 1, 1000000) then
			fail("Market: FeePercent 0-50 and 1 <= MinPrice <= MaxPrice <= 1000000")
		end
		if not whole(m.MaxListings, 1, 50) or not whole(m.MaxPending, 1, 10) or not between(m.ListingSeconds, 3600, 30 * 24 * 3600) then
			fail("Market: MaxListings 1-50, MaxPending 1-10 and ListingSeconds 1 hour to 30 days")
		end
		if not between(m.SettleAfterSeconds, 30, 3600) or not between(m.SweepSeconds, 5, 600) or not whole(m.BrowseCount, 1, 200) then
			fail("Market: SettleAfterSeconds 30-3600, SweepSeconds 5-600 and BrowseCount 1-200")
		end
		requires(m.Requires, "Market")
	end

	---------------------------------------------------------------- Store
	local ids = {}
	for kind, items in { Passes = c.Store.Passes, Products = c.Store.Products } do
		for key, item in items do
			local where = `Store.{kind}.{key}`
			if not whole(item.Id, 0, 2 ^ 53) then
				fail(where .. ": Id must be 0 or a Roblox id")
			elseif item.Id > 0 then
				if ids[kind .. item.Id] then
					fail(where .. ": Id is used twice")
				end
				ids[kind .. item.Id] = true
			end
			if type(item.DisplayName) ~= "string" or type(item.Description) ~= "string" then
				fail(where .. ": needs a DisplayName and a Description of what the player gets")
			end
			if kind == "Products" then
				rewards(item.Rewards, where, { "Currency", "Boost", "InventorySpace" })
			else
				for _, m in item.Modifiers do
					local limit = InventoryConfig.ModifierLimits[m.Kind]
					if limit == nil or limit[m.Mode] == nil or not between(m.Value, 1e-6, limit[m.Mode]) then
						fail(where .. ": bad modifier")
					end
				end
				if #item.Modifiers == 0 and not (item.CreditBonus or item.Production or item.UnlocksProduction or #(item.Cosmetics or {}) > 0) then
					fail(where .. ": gives nothing")
				end
				for _, id in item.Cosmetics or {} do
					local entry = c.Cosmetics.List[id]
					if entry == nil or entry.Source ~= "Pass" or entry.Pass ~= key then
						fail(`{where}: {tostring(id)} isn't a cosmetic of this pass`)
					end
				end
			end
		end
	end

	---------------------------------------------------------------- Seasons
	local tokens = c.SeasonalEconomy.Battle
	if not whole(tokens.PveWin, 1, 1000) or not whole(tokens.PvpWin, 1, 1000) or not whole(tokens.MaxPerDay, 1, 10000) then
		fail("SeasonalEconomy.Battle: PveWin, PvpWin and MaxPerDay must be whole numbers of at least 1")
	end
	for shopId, shop in c.SeasonalEconomy.Shops do
		local items = {}
		for _, item in shop do
			local where = `SeasonalEconomy.{shopId}.{tostring(item.Id)}`
			if type(item.Id) ~= "string" or items[item.Id] then
				fail(where .. ": ids must be unique strings")
			else
				items[item.Id] = true
			end
			if not whole(item.Cost, 1, 1e6) or not whole(item.Limit, 1, 10000) then
				fail(where .. ": needs a whole Cost and Limit")
			end
			rewards(item.Rewards, where)
			for _, r in item.Rewards do
				if r.Currency == "EventTokens" then
					fail(where .. ": a token shop can't sell tokens")
				end
			end
		end
	end
	for _, season in c.Seasons and c.Seasons.List or {} do
		if season.ShopId and c.SeasonalEconomy.Shops[season.ShopId] == nil then
			fail(`SeasonalEconomy: season {season.Id} wants shop {season.ShopId}`)
		end
	end
	return problems
end

return EconomyValidator
