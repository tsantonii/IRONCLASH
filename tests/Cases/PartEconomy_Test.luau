-- Tests for part condition, upgrades, salvage/sell, discovery rewards and deleting loadout presets.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local ComponentFactory = require(ServerScriptService.Core.ComponentFactory)
	local ConfigValidator = require(ServerScriptService.Core.ConfigValidator)
	local CoreRemotes = require(ServerScriptService.Core.CoreRemotes)
	local Schema = require(ServerScriptService.Core.PlayerDataService.Schema)
	local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
	local PartMath = require(ReplicatedStorage.Shared.PartMath)
	local Validate = require(ReplicatedStorage.Shared.Validate)
	local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
	local PartShop = require(ReplicatedStorage.Config.PartShop)
	local Components = require(ReplicatedStorage.Config.Components)
	local expect = t.expect

	local function factory(seed)
		local n = 0
		return ComponentFactory.new({
			rng = Random.new(seed or 3),
			uid = function()
				n += 1
				return "UID-" .. n
			end,
			now = function()
				return 1
			end,
		})
	end

	local function copy(c)
		return TestKit.deepCopy(c)
	end

	---------------------------------------------------------------- condition

	-- New parts get a whole-number condition 1..100, level 0, and Stats equal to the roll.
	t.test("rolled parts have a condition, level 0 and matching stats", function()
		local f = factory(5)
		for _, def in { "Skeleton_Mk1", "Systems_Apex", "Neuroptics_Mk1", "Wiring_Apex", "Shell_Mk1" } do
			local c = f:Create(def, "Epic", { Source = "Machine" })
			expect.truthy(c.Condition >= 1 and c.Condition <= 100 and c.Condition == math.floor(c.Condition))
			expect.equal(c.Level, 0)
			expect.deepEqual(c.Stats, c.RolledStats)
			expect.truthy(ComponentValidator.validate(c))
		end
	end)

	-- Condition spreads over 1..100, middle values are common, the extremes are rare.
	t.test("condition rolls cover the range and favour the middle", function()
		local rng = Random.new(9)
		local lo, hi, sum, middle, ends = 100, 1, 0, 0, 0
		local n = 20000
		for _ = 1, n do
			local c = ComponentFactory.rollCondition(rng)
			lo = math.min(lo, c)
			hi = math.max(hi, c)
			sum += c
			if c >= 40 and c <= 60 then
				middle += 1
			elseif c <= 10 or c >= 91 then
				ends += 1
			end
		end
		expect.truthy(lo >= 1 and hi <= 100)
		expect.truthy(lo <= 5 and hi >= 95)
		expect.near(sum / n, 50.5, 1.5)
		expect.truthy(middle > ends * 3)
	end)

	-- Condition changes stats slightly but noticeably: 100% beats 1% by the configured multipliers.
	t.test("condition scales stats", function()
		local low = factory(4):Create("Shell_Mk1", "Rare", { Source = "Test", Mutation = "None", Condition = 1 })
		local high = factory(4):Create("Shell_Mk1", "Rare", { Source = "Test", Mutation = "None", Condition = 100 })
		local ratio = PartMath.conditionMultiplier(100) / PartMath.conditionMultiplier(1)
		expect.near(high.Stats.Armor / low.Stats.Armor, ratio, 0.01)
		expect.truthy(ratio > 1.15 and ratio < 1.35)
		expect.near(PartMath.conditionMultiplier(PartEconomy.Condition.Neutral), 1, 1e-12)
		expect.equal(PartMath.conditionLabel(100), "Pristine")
		expect.equal(PartMath.conditionLabel(1), "Battered")
	end)

	-- Forged conditions, levels and stats are rejected.
	t.test("validator rejects forged condition, level and stats", function()
		local good = factory(7):Create("Systems_Mk1", "Rare", { Source = "Test", Mutation = "None", Condition = 80 })
		expect.truthy(ComponentValidator.validate(good))
		for _, bad in { 0, 101, 50.5, "80" } do
			local c = copy(good)
			c.Condition = bad
			expect.falsy((ComponentValidator.validate(c)))
		end
		for _, bad in { -1, PartEconomy.Upgrade.MaxLevel + 1, 1.5 } do
			local c = copy(good)
			c.Level = bad
			expect.falsy((ComponentValidator.validate(c)))
		end
		-- Level raised without stats following.
		local c = copy(good)
		c.Level = 3
		expect.falsy((ComponentValidator.validate(c)))
		-- Stats inflated beyond roll x level.
		c = copy(good)
		c.Stats.Power += 1
		expect.falsy((ComponentValidator.validate(c)))
		-- A 100%-condition roll on a part that claims 1% condition is impossible.
		c = copy(good)
		local _, hi100 = ComponentValidator.statBounds(c.DefinitionId, c.Rarity, c.Mutation, "Power", 100)
		local best = PartMath.round(hi100 - 0.01)
		c.Condition = 1
		c.RolledStats.Power = best
		c.Stats.Power = best
		expect.falsy((ComponentValidator.validate(c)))
		-- Missing RolledStats.
		c = copy(good)
		c.RolledStats = nil
		expect.falsy((ComponentValidator.validate(c)))
	end)

	-- v2 saves (no condition, level or rolled stats) load with exactly the same stats.
	t.test("v2 parts migrate to v3 unchanged", function()
		local kit = TestKit.new()
		local player = TestKit.makePlayer()
		local part = factory(8):Create("Wiring_Mk1", "Legendary", { Source = "Machine", Mutation = "None", Condition = Schema.LEGACY_CONDITION })
		local v2 = copy(part)
		v2.Condition, v2.Level, v2.RolledStats = nil, nil, nil
		local store = {
			data = {
				["User_" .. player.UserId] = {
					Data = { Version = 2, Currencies = { Scrap = 5 }, Inventory = { Components = { [v2.Uid] = v2 }, Quarantine = {} } },
				},
			},
		}
		function store:UpdateAsync(key, fn)
			local value = fn(Schema.deepCopy(self.data[key]), nil)
			if value ~= nil then
				self.data[key] = Schema.deepCopy(value)
			end
			return value
		end
		kit.data._deps.store = store
		kit.data:_load(player)
		local loaded = kit.s.inventory:GetComponent(player, v2.Uid)
		expect.truthy(loaded)
		expect.equal(kit.data:GetArea(player, "Inventory").Quarantine[v2.Uid], nil)
		expect.equal(loaded.Condition, Schema.LEGACY_CONDITION)
		expect.equal(loaded.Level, 0)
		expect.deepEqual(loaded.Stats, part.Stats)
		expect.deepEqual(loaded.RolledStats, part.Stats)
		expect.equal(kit.data:WaitForData(player).Version, Schema.CURRENT_VERSION)
	end)

	---------------------------------------------------------------- upgrades

	-- Upgrading charges the shown cost, raises the level and boosts every stat.
	t.test("upgrade charges credits and boosts stats", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p, "Systems_Mk1", "Rare")
		local cost = PartMath.upgradeCost("Rare", 0)
		kit:give(p, "Credits", cost + 3)
		local ok, up = kit.s.inventory:UpgradeComponent(p, c.Uid)
		expect.truthy(ok)
		expect.equal(up.Level, 1)
		expect.equal(kit.s.currency:Get(p, "Credits"), 3)
		for stat, rolled in c.RolledStats do
			expect.equal(up.Stats[stat], PartMath.round(rolled * (1 + PartEconomy.Upgrade.StatBonusPerLevel)))
			expect.equal(up.RolledStats[stat], rolled)
		end
		expect.truthy(ComponentValidator.validate(kit.s.inventory:GetComponent(p, c.Uid)))
	end)

	-- Rarer parts cost more to upgrade, and each level costs more than the last.
	t.test("upgrade costs scale with rarity and level", function()
		expect.truthy(PartMath.upgradeCost("Legendary", 0) > PartMath.upgradeCost("Common", 0))
		expect.truthy(PartMath.upgradeCost("Secret", 0) > PartMath.upgradeCost("Legendary", 0))
		expect.truthy(PartMath.upgradeCost("Common", 5) > PartMath.upgradeCost("Common", 4))
		expect.equal(PartMath.upgradeCost("Common", PartEconomy.Upgrade.MaxLevel), nil)
	end)

	-- Not enough credits, max level and other players' parts are refused without changes.
	t.test("upgrade refusals change nothing", function()
		local kit = TestKit.new()
		local p, q = kit:join(), kit:join()
		local c = kit:grant(p, "Shell_Mk1", "Common")
		local ok, err = kit.s.inventory:UpgradeComponent(p, c.Uid)
		expect.falsy(ok)
		expect.equal(err, "insufficient")
		expect.equal(kit.s.inventory:GetComponent(p, c.Uid).Level, 0)
		expect.equal(select(2, kit.s.inventory:UpgradeComponent(q, c.Uid)), "not_owned")
		kit:give(p, "Credits", 1e6)
		for _ = 1, PartEconomy.Upgrade.MaxLevel do
			expect.truthy(kit.s.inventory:UpgradeComponent(p, c.Uid))
		end
		local before = kit.s.currency:Get(p, "Credits")
		expect.equal(select(2, kit.s.inventory:UpgradeComponent(p, c.Uid)), "max_level")
		expect.equal(kit.s.currency:Get(p, "Credits"), before)
		local maxed = kit.s.inventory:GetComponent(p, c.Uid)
		expect.equal(maxed.Level, PartEconomy.Upgrade.MaxLevel)
		expect.truthy(ComponentValidator.validate(maxed))
		expect.equal(1e6 - before, PartMath.upgradeSpent("Common", PartEconomy.Upgrade.MaxLevel))
	end)

	---------------------------------------------------------------- salvage and sell

	-- Salvage pays the shown scrap value and removes the parts.
	t.test("salvage pays scrap and removes parts", function()
		local kit = TestKit.new()
		local p = kit:join()
		local a, b = kit:grant(p, "Shell_Mk1", "Common"), kit:grant(p, "Skeleton_Mk1", "Epic")
		local expected = PartMath.salvageValue(a) + PartMath.salvageValue(b)
		local ok, result = kit.s.inventory:SalvageComponents(p, { a.Uid, b.Uid, a.Uid })
		expect.truthy(ok)
		expect.equal(result.Count, 2)
		expect.equal(result.Scrap, expected)
		expect.equal(kit.s.currency:Get(p, "Scrap"), expected)
		expect.equal(kit.s.inventory:Count(p), 0)
	end)

	-- Selling pays credits, more for rarer and better-condition parts, plus half the upgrade spend.
	t.test("sell pays credits scaled by rarity, condition and upgrades", function()
		local kit = TestKit.new()
		local p = kit:join()
		local worn = kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Rare", "Test", { Mutation = "None", Condition = 5 })
		local mint = kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Rare", "Test", { Mutation = "None", Condition = 98 })
		local epic = kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Mythic", "Test", { Mutation = "None", Condition = 5 })
		expect.truthy(PartMath.sellValue(mint) > PartMath.sellValue(worn))
		expect.truthy(PartMath.sellValue(epic) > PartMath.sellValue(mint))
		kit:give(p, "Credits", 10000)
		kit.s.inventory:UpgradeComponent(p, mint.Uid)
		kit.s.inventory:UpgradeComponent(p, mint.Uid)
		local upgraded = kit.s.inventory:GetComponent(p, mint.Uid)
		local spent = PartMath.upgradeSpent("Rare", 2)
		expect.equal(PartMath.sellValue(upgraded), PartMath.sellValue(mint) + math.floor(spent * PartEconomy.Value.UpgradeRefund))
		local before = kit.s.currency:Get(p, "Credits")
		local ok, result = kit.s.inventory:SellComponents(p, { upgraded.Uid })
		expect.truthy(ok)
		expect.equal(result.Credits, PartMath.sellValue(upgraded))
		expect.equal(kit.s.currency:Get(p, "Credits"), before + result.Credits)
		expect.falsy(kit.s.inventory:Owns(p, upgraded.Uid))
	end)

	-- One locked, equipped or foreign part in the batch means nothing is destroyed or paid.
	t.test("salvage and sell are all or nothing", function()
		local kit = TestKit.new()
		local p, q = kit:join(), kit:join()
		local a, b = kit:grant(p), kit:grant(p, "Systems_Mk1", "Common")
		local other = kit:grant(q)
		kit.s.inventory:SetLocked(p, b.Uid, true)
		expect.equal(select(2, kit.s.inventory:SalvageComponents(p, { a.Uid, b.Uid })), "locked")
		kit.s.inventory:SetLocked(p, b.Uid, false)
		kit.s.loadouts:Equip(p, 1, b.Uid)
		expect.equal(select(2, kit.s.inventory:SellComponents(p, { a.Uid, b.Uid })), "equipped")
		expect.equal(select(2, kit.s.inventory:SellComponents(p, { a.Uid, other.Uid })), "not_owned")
		expect.equal(select(2, kit.s.inventory:SellComponents(p, {})), "bad_request")
		local tooMany = table.create(PartEconomy.Value.MaxBatch + 1, a.Uid)
		expect.equal(select(2, kit.s.inventory:SellComponents(p, tooMany)), "bad_request")
		expect.equal(kit.s.inventory:Count(p), 2)
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		expect.equal(kit.s.currency:Get(p, "Credits"), 0)
	end)

	-- The shipped values can't be farmed: recycling machine parts always loses currency.
	t.test("no money loops in the shipped config", function()
		local c = ConfigValidator.defaults()
		for poolId, pool in c.LootPools do
			local scrap, credits = ConfigValidator.rollValue(c, pool)
			if pool.Cost.Currency == "Scrap" then
				expect.truthy(scrap < pool.Cost.Amount * PartEconomy.Value.MaxReturnSameCurrency)
			elseif pool.Cost.Currency == "Credits" then
				expect.truthy(credits < pool.Cost.Amount * PartEconomy.Value.MaxReturnSameCurrency)
			end
			expect.truthy(poolId)
		end
	end)

	-- Scrap is nearly free at a high station, so repairing parts before selling them must not pay for the machine either.
	t.test("parts bought with Credits and repaired as far as possible still sell for less than they cost", function()
		local c = ConfigValidator.defaults()
		local V, C = PartEconomy.Value, PartEconomy.Condition
		local average = V.ConditionBase + V.ConditionPerPercent * (C.Min + C.Max) / 2
		local repaired = V.ConditionBase + V.ConditionPerPercent * PartEconomy.Repair.MaxCondition
		for poolId, pool in c.LootPools do
			if pool.Cost.Currency == "Credits" then
				local _, credits = ConfigValidator.rollValue(c, pool)
				assert(credits * repaired / average < pool.Cost.Amount, poolId)
			end
		end
		for rarity in PartShop.Price do
			local part = { Rarity = rarity, Condition = C.Min, Quality = 1, Level = 0, Mutation = "Overclocked", Variant = "Weathered" }
			local price = PartShop.price(part)
			part.Condition = PartEconomy.Repair.MaxCondition
			assert(PartMath.sellValue(part) < price, rarity)
		end
	end)

	---------------------------------------------------------------- Scrap Heap parts are salvage only

	local function scrapHeapPart(kit, p)
		kit:give(p, "Scrap", 250)
		return assert(kit.s.machines:OpenMachine(p, "ScrapHeap")).Component
	end

	t.test("Scrap Heap parts can be salvaged but not sold; the rest of a batch still sells", function()
		local kit = TestKit.new()
		local p = kit:join()
		local scrap, good = scrapHeapPart(kit, p), kit:grant(p, "Shell_Mk1", "Rare")
		expect.truthy(PartMath.salvageOnly(scrap))
		expect.falsy(PartMath.salvageOnly(good))
		expect.equal(PartMath.sellValue(scrap), 0)
		local before = kit.s.currency:Get(p, "Credits")
		expect.equal(select(2, kit.s.inventory:SellComponents(p, { scrap.Uid })), "salvage_only")
		local ok, result = kit.s.inventory:SellComponents(p, { scrap.Uid, good.Uid })
		expect.truthy(ok)
		expect.equal(result.Count, 1)
		expect.equal(result.Credits, PartMath.sellValue(good))
		expect.equal(kit.s.currency:Get(p, "Credits"), before + result.Credits)
		expect.truthy(kit.s.inventory:Owns(p, scrap.Uid))
		local salvaged, paid = kit.s.inventory:SalvageComponents(p, { scrap.Uid })
		expect.truthy(salvaged)
		expect.equal(paid.Scrap, PartMath.salvageValue(scrap))
	end)

	t.test("Credits spent on upgrading a Scrap Heap part come back as for any part", function()
		local kit = TestKit.new()
		local p = kit:join()
		local uid = scrapHeapPart(kit, p).Uid
		kit:give(p, "Credits", 1000)
		expect.truthy(kit.s.inventory:UpgradeComponent(p, uid))
		local part = kit.s.inventory:GetComponent(p, uid)
		local refund = math.floor(PartMath.upgradeSpent(part.Rarity, 1) * PartEconomy.Value.UpgradeRefund)
		expect.equal(PartMath.sellValue(part), refund)
		expect.equal(select(2, kit.s.inventory:SellComponents(p, { uid })).Credits, refund)
	end)

	t.test("parts from every other machine keep their price", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit:give(p, "Credits", 50)
		local part = assert(kit.s.machines:OpenMachine(p, "Foundry")).Component
		expect.falsy(PartMath.salvageOnly(part))
		expect.truthy(PartMath.sellValue(part) >= math.floor(PartEconomy.Value.Sell[part.Rarity] * 0.5))
	end)

	t.test("trading or the market can't make a Scrap Heap part sellable", function()
		local kit = TestKit.new()
		local a, b = kit:join(), kit:join()
		local uid = scrapHeapPart(kit, a).Uid
		expect.truthy(kit.s.inventory:TransferComponent(a, b, uid, "Test"))
		local traded = kit.s.inventory:GetComponent(b, uid)
		expect.equal(traded.Source, "Trade")
		expect.equal(PartMath.sellValue(traded), 0)
		-- Over the market: taken out, bought, listed again unsold, and given back to its owner.
		local ok, copy = kit.s.inventory:TakeOut(b, uid, "Test")
		expect.truthy(ok)
		expect.truthy(kit.s.inventory:PutBack(a, copy, "Test", { FromUserId = b.UserId }))
		expect.equal(PartMath.sellValue(kit.s.inventory:GetComponent(a, uid)), 0)
		ok, copy = kit.s.inventory:TakeOut(a, uid, "Test")
		expect.truthy(ok and kit.s.inventory:PutBack(a, copy, "Test"))
		expect.equal(select(2, kit.s.inventory:SellComponents(a, { uid })), "salvage_only")
		-- Any other part says who it came from, as before.
		local good = kit:grant(a, "Shell_Mk1", "Rare")
		kit.s.inventory:TransferComponent(a, b, good.Uid, "Test")
		expect.equal(kit.s.inventory:GetComponent(b, good.Uid).SourceId, tostring(a.UserId))
		expect.equal(PartMath.sellValue(kit.s.inventory:GetComponent(b, good.Uid)), PartMath.sellValue(good))
	end)

	t.test("opening the Scrap Heap as fast as allowed and selling everything earns first finds and nothing else", function()
		local kit = TestKit.new()
		CoreRemotes.bind(kit.s)
		local p = kit:join()
		kit:give(p, "Scrap", 1e9)
		local opened, finds = 0, 0
		for _ = 1, 30 do -- a minute: one Max press every two seconds
			local reply = kit.remotes.Core_OpenMachines.OnServerInvoke(p, "ScrapHeap", 50)
			assert(reply.ok, reply.err)
			local uids = {}
			for _, one in reply.Results do
				opened += 1
				finds += one.DiscoveryReward
				table.insert(uids, one.Component.Uid)
			end
			expect.equal(kit.remotes.Core_SellComponents.OnServerInvoke(p, uids).err, "salvage_only")
			expect.truthy(kit.remotes.Core_SalvageComponents.OnServerInvoke(p, uids).ok)
			kit.clock += 2
		end
		expect.equal(opened, 1500)
		expect.equal(kit.s.currency:Get(p, "Credits"), finds)
		-- What there is to find is limited: every line at every rarity, once.
		local pool, all = ConfigValidator.defaults().LootPools.ScrapHeap, 0
		for rarity in pool.RarityWeights do
			all += #pool.Entries * PartEconomy.Discovery.Reward[rarity]
		end
		expect.truthy(finds <= all and all < 1500, "first finds: " .. all)
	end)

	t.test("config validator refuses a machine that turns Scrap into Credits", function()
		local c = TestKit.deepCopy(ConfigValidator.defaults())
		c.LootPools.ScrapHeap.SalvageOnly = nil
		local found = false
		for _, problem in ConfigValidator.check(c) do
			found = found or string.find(problem, "SalvageOnly must be true", 1, true) ~= nil
		end
		expect.truthy(found)
	end)

	-- ConfigValidator refuses a sell price that would pay back more than a machine costs.
	t.test("config validator catches money loops and a wrong neutral condition", function()
		local c = TestKit.deepCopy(ConfigValidator.defaults())
		c.PartEconomy.Value.Sell.Common = 500
		local problems = ConfigValidator.check(c)
		local found = false
		for _, problem in problems do
			if string.find(problem, "Foundry", 1, true) then
				found = true
			end
		end
		expect.truthy(found)
		c = TestKit.deepCopy(ConfigValidator.defaults())
		c.PartEconomy.Condition.Neutral = 60
		local neutralFound = false
		for _, problem in ConfigValidator.check(c) do
			if string.find(problem, "LEGACY_CONDITION", 1, true) then
				neutralFound = true
			end
		end
		expect.truthy(neutralFound)
	end)

	---------------------------------------------------------------- discovery rewards

	-- First find of a definition at a rarity pays credits once; a new rarity pays again.
	t.test("discovery pays credits once per definition and rarity", function()
		local kit = TestKit.new()
		local p = kit:join()
		local _, isNew, reward = kit.s.inventory:GrantSpecific(p, "Wiring_Mk1", "Rare", "Reward")
		expect.equal(isNew, true)
		expect.equal(reward, PartEconomy.Discovery.Reward.Rare)
		expect.equal(kit.s.currency:Get(p, "Credits"), PartEconomy.Discovery.Reward.Rare)
		local _, _, again = kit.s.inventory:GrantSpecific(p, "Wiring_Mk1", "Rare", "Reward")
		expect.equal(again, 0)
		local _, isNew2, epicReward = kit.s.inventory:GrantSpecific(p, "Wiring_Mk1", "Epic", "Reward")
		expect.equal(isNew2, false)
		expect.equal(epicReward, PartEconomy.Discovery.Reward.Epic)
		expect.truthy(PartEconomy.Discovery.Reward.Epic > PartEconomy.Discovery.Reward.Rare)
		expect.equal(kit.s.currency:Get(p, "Credits"), PartEconomy.Discovery.Reward.Rare + PartEconomy.Discovery.Reward.Epic)
	end)

	-- Support grants don't pay discovery rewards; machine opens report the reward.
	t.test("admin grants pay nothing; machines report the reward", function()
		local kit = TestKit.new()
		CoreRemotes.bind(kit.s)
		local p = kit:join()
		-- Shell_Apex isn't in the Scrap Heap, so the machine's part below is always a new find.
		local _, _, adminReward = kit.s.inventory:GrantSpecific(p, "Shell_Apex", "Epic", "Admin")
		expect.equal(adminReward, 0)
		expect.equal(kit.s.currency:Get(p, "Credits"), 0)
		kit:give(p, "Scrap", 250)
		local reply = kit.remotes.Core_OpenMachine.OnServerInvoke(p, "ScrapHeap")
		expect.truthy(reply.ok)
		expect.equal(reply.DiscoveryReward, PartEconomy.Discovery.Reward[reply.Component.Rarity])
		expect.equal(kit.s.currency:Get(p, "Credits"), reply.DiscoveryReward)
	end)

	---------------------------------------------------------------- deleting presets

	-- Deleting a preset shifts later ones down, keeps the active one, and tells listeners.
	t.test("delete loadout shifts presets and keeps the active one", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.loadouts:CreateLoadout(p)
		kit.s.loadouts:CreateLoadout(p)
		local c = kit:grant(p)
		kit.s.loadouts:Equip(p, 3, c.Uid)
		kit.s.loadouts:SetActive(p, 3)
		local heard = {}
		kit.s.loadouts.Deleted:Connect(function(player, index)
			table.insert(heard, { player, index })
		end)
		expect.truthy(kit.s.loadouts:DeleteLoadout(p, 2))
		local l = kit.s.loadouts:GetLoadouts(p)
		expect.equal(#l.List, 2)
		expect.equal(l.Active, 2)
		expect.equal(l.List[2].Slots[c.Category], c.Uid)
		expect.equal(#heard, 1)
		expect.equal(heard[1][1], p)
		expect.equal(heard[1][2], 2)
	end)

	-- Deleting the active preset picks a neighbour; the last preset can't be deleted.
	t.test("delete loadout edge cases", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.loadouts:DeleteLoadout(p, 1)), "last_loadout")
		kit.s.loadouts:CreateLoadout(p)
		kit.s.loadouts:SetActive(p, 2)
		expect.equal(select(2, kit.s.loadouts:DeleteLoadout(p, 5)), "bad_index")
		expect.truthy(kit.s.loadouts:DeleteLoadout(p, 2))
		local l = kit.s.loadouts:GetLoadouts(p)
		expect.equal(#l.List, 1)
		expect.equal(l.Active, 1)
		-- A part that was only in the deleted preset is no longer equipped, so it can be sold.
		local c = kit:grant(p)
		kit.s.loadouts:CreateLoadout(p)
		kit.s.loadouts:Equip(p, 2, c.Uid)
		expect.truthy(kit.s.loadouts:IsEquipped(p, c.Uid))
		kit.s.loadouts:DeleteLoadout(p, 2)
		expect.falsy(kit.s.loadouts:IsEquipped(p, c.Uid))
		expect.truthy(kit.s.inventory:SellComponents(p, { c.Uid }))
	end)

	---------------------------------------------------------------- remotes

	-- List arguments must be plain arrays of valid items within the size limit.
	t.test("list arguments are validated", function()
		local spec = { Type = "list", Of = { Type = "string", MaxLength = 8 }, MaxItems = 3 }
		expect.truthy(Validate.value(spec, { "a", "b" }))
		expect.falsy((Validate.value(spec, {})))
		expect.falsy((Validate.value(spec, { "a", "b", "c", "d" })))
		expect.falsy((Validate.value(spec, { a = "x" })))
		expect.falsy((Validate.value(spec, { "a", 5 })))
		expect.falsy((Validate.value(spec, { [1] = "a", [3] = "c" })))
		expect.falsy((Validate.value(spec, "a")))
		expect.falsy((Validate.value(spec, { string.rep("x", 9) })))
	end)

	-- The new remotes work end to end and reject bad payloads.
	t.test("upgrade, salvage, sell and delete remotes", function()
		local kit = TestKit.new()
		CoreRemotes.bind(kit.s)
		local p = kit:join()
		local a, b = kit:grant(p), kit:grant(p, "Systems_Mk1", "Rare")
		kit:give(p, "Credits", 1000)
		local up = kit.remotes.Core_UpgradeComponent.OnServerInvoke(p, b.Uid)
		expect.truthy(up.ok)
		expect.equal(up.Component.Level, 1)
		local sold = kit.remotes.Core_SellComponents.OnServerInvoke(p, { b.Uid })
		expect.truthy(sold.ok)
		expect.equal(sold.Count, 1)
		local salvaged = kit.remotes.Core_SalvageComponents.OnServerInvoke(p, { a.Uid })
		expect.truthy(salvaged.ok)
		expect.equal(salvaged.Scrap, PartMath.salvageValue(a))
		local forged = kit.remotes.Core_SalvageComponents.OnServerInvoke(p, { Uid = "x" })
		expect.falsy(forged and forged.ok)
		local deleted = kit.remotes.Core_DeleteLoadout.OnServerInvoke(p, 1)
		expect.equal(deleted.err, "last_loadout")
		expect.equal(#Components.Categories, 5)
	end)
end
