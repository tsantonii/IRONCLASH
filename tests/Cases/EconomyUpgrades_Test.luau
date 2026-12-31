-- Person 4: upgrades, machine unlocks, the production line, the starter kit, titles and battle rewards, on the real wiring.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local Progression = ServerScriptService.Progression
	local EconomyValidator = require(Progression.EconomyValidator)
	local ProgressionRoot = require(Progression.ProgressionRoot)
	local EconomyLog = require(Progression.EconomyLog)
	local Upgrades = require(ReplicatedStorage.Config.Upgrades)
	local BattleRewards = require(ReplicatedStorage.Config.BattleRewards)
	local expect = t.expect

	local function rich(kit)
		local p = kit:join()
		for _, currency in { "Scrap", "Credits", "Cores" } do
			kit:give(p, currency, 1e9)
		end
		return p
	end

	-- Config

	t.test("every shipped economy config is valid", function()
		expect.equal(table.concat(EconomyValidator.check(ProgressionRoot.configs()), "\n"), "")
	end)

	t.test("the validator catches a bracket that pays out more than its pool", function()
		local configs = ProgressionRoot.configs()
		configs.Tournaments = ProgressionTestKit.with(configs.Tournaments, { Shares = { 0.6, 0.25, 0.2 } })
		expect.equal(#EconomyValidator.check(configs), 1)
	end)

	t.test("the validator catches a machine without an unlock rule", function()
		local configs = ProgressionRoot.configs()
		configs.MachineProgression = ProgressionTestKit.with(configs.MachineProgression, {})
		configs.MachineProgression.Machines.Foundry = nil
		expect.equal(#EconomyValidator.check(configs), 1)
	end)

	t.test("upgrade prices never fall and are never below 1", function()
		for id in Upgrades.List do
			local last = 1
			for level = 0, Upgrades.maxLevel(id) - 1 do
				local cost = Upgrades.cost(id, level)
				expect.truthy(cost >= last and cost % 1 == 0)
				last = cost
			end
			expect.equal(Upgrades.cost(id, Upgrades.maxLevel(id)), nil)
		end
	end)

	-- Buying

	t.test("buying an upgrade charges its price and raises it one level", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "Scrap", 100)
		local bought = kit.eco.Upgrades:Buy(p, "ClickPower", 0)
		expect.equal(bought.Level, 1)
		expect.equal(kit:balance(p, "Scrap"), 60)
		expect.equal(kit.eco.Upgrades:Level(p, "ClickPower"), 1)
	end)

	t.test("an upgrade the player can't afford changes nothing", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "Scrap", 39)
		local _, err = kit.eco.Upgrades:Buy(p, "ClickPower", 0)
		expect.equal(err, "insufficient")
		expect.equal(kit:balance(p, "Scrap"), 39)
		expect.equal(kit.eco.Upgrades:Level(p, "ClickPower"), 0)
	end)

	t.test("a repeated buy for the same level is refused as stale", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		kit.eco.Upgrades:Buy(p, "ClickPower", 0)
		local before = kit:balance(p, "Scrap")
		local _, err = kit.eco.Upgrades:Buy(p, "ClickPower", 0)
		expect.equal(err, "stale")
		expect.equal(kit:balance(p, "Scrap"), before)
	end)

	t.test("a forged level is refused", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		for _, level in { -1, 5, 0.5, 0 / 0, math.huge } do
			local _, err = kit.eco.Upgrades:Buy(p, "ClickPower", level)
			expect.equal(err, "stale")
		end
	end)

	t.test("unknown upgrades are refused", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		for _, id in { "Nope", "__index", "cost" } do
			local _, err = kit.eco.Upgrades:Buy(p, id, 0)
			expect.equal(err, "bad_upgrade")
		end
	end)

	t.test("an upgrade stops at its maximum level", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		local max = Upgrades.maxLevel("ComboPower")
		for level = 0, max - 1 do
			expect.truthy(kit.eco.Upgrades:Buy(p, "ComboPower", level))
		end
		local _, err = kit.eco.Upgrades:Buy(p, "ComboPower", max)
		expect.equal(err, "max_level")
	end)

	t.test("a locked upgrade opens when its requirement is met", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		local _, err = kit.eco.Upgrades:Buy(p, "Luck", 0)
		expect.equal(err, "locked")
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 5
		end)
		expect.truthy(kit.eco.Upgrades:Buy(p, "Luck", 0))
	end)

	t.test("buying luck raises the luck Core rolls with", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 5
		end)
		local before = kit.core.luck(p)
		kit.eco.Upgrades:Buy(p, "Luck", 0)
		expect.truthy(kit.core.luck(p) > before)
	end)

	t.test("nothing can be bought before data has loaded", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:leave(p)
		local _, err = kit.eco.Upgrades:Buy(p, "ClickPower", 0)
		expect.equal(err, "not_loaded")
		expect.equal(kit.eco.Upgrades:GetShop(p), nil)
	end)

	t.test("Collection Bonus adds click Scrap per entry found", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:set(p, "Upgrades", function(u)
			u.CollectionBonus = 10
		end)
		kit:set(p, "Collection", function(c)
			c.Discovered = { Shell_Mk1 = { Rarities = { Common = true, Rare = true } } }
		end)
		expect.near(kit.eco.Upgrades:ClickBonus(p), 0.01)
	end)

	-- Machines

	t.test("a locked machine can't be opened, and opens when unlocked", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		local _, err = kit.s.machines:OpenMachine(p, "Foundry")
		expect.equal(err, "machine_locked")
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 5
		end)
		expect.truthy(kit.s.machines:OpenMachine(p, "Foundry"))
	end)

	t.test("a machine nobody gave an unlock rule stays locked", function()
		local kit = ProgressionTestKit.new()
		expect.falsy(kit.eco.Machines:IsUnlocked(kit:join(), "OmegaMachine"))
	end)

	t.test("the production line opens the chosen machine on time and charges for it", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		kit:set(p, "Upgrades", function(u)
			u.MachineEfficiency = 1
		end)
		local charged = 0
		kit.s.currency.Changed:Connect(function(_, currency, delta)
			if currency == "Scrap" and delta < 0 then
				charged -= delta
			end
		end)
		expect.truthy(kit.eco.Machines:SetProduction(p, "ScrapHeap"))
		kit:tick(19)
		expect.equal(#kit:notices(p, "Produced"), 0)
		kit:tick(1)
		expect.equal(#kit:notices(p, "Produced"), 1)
		expect.equal(charged, 250)
	end)

	t.test("switching the production line back and forth never makes it faster", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		kit:set(p, "Upgrades", function(u)
			u.MachineEfficiency = 1
		end)
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 5
		end)
		kit.eco.Machines:SetProduction(p, "ScrapHeap")
		for i = 1, 18 do
			kit:tick(1)
			kit.eco.Machines:SetProduction(p, if i % 2 == 0 then "ScrapHeap" else "Foundry")
		end
		expect.equal(#kit:notices(p, "Produced"), 0)
	end)

	t.test("the production line needs Machine Efficiency or the pass", function()
		local kit = ProgressionTestKit.new()
		local p = rich(kit)
		local _, err = kit.eco.Machines:SetProduction(p, "ScrapHeap")
		expect.equal(err, "production_locked")
	end)

	t.test("the production line stops when the player can't pay", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:set(p, "Upgrades", function(u)
			u.MachineEfficiency = 1
		end)
		kit.eco.Machines:SetProduction(p, "ScrapHeap")
		kit:tick(45)
		expect.equal(#kit:notices(p, "ProductionStopped"), 1)
		expect.equal(kit.eco.Machines:GetState(p).Production.PoolId, nil)
	end)

	-- The starter kit, the collection and titles

	t.test("the first machine completes a robot: one part in every category", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.base:grant(p, "Shell_Mk1", "Common")
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 1
		end)
		kit:tick(1)
		local categories = {}
		for _, c in kit.s.inventory:GetComponents(p) do
			categories[c.Category] = (categories[c.Category] or 0) + 1
		end
		for _, category in require(ReplicatedStorage.Config.Components).Categories do
			expect.equal(categories[category], 1)
		end
	end)

	t.test("the starter kit comes once, also for players who got it as a milestone", function()
		local kit = ProgressionTestKit.new()
		local fresh, old = kit:join(), kit:join()
		kit:set(old, "Progression", function(x)
			x.Milestones = { FirstBuild = true }
		end)
		for _, p in { fresh, old } do
			kit:set(p, "Stats", function(s)
				s.MachinesOpened = 1
			end)
		end
		kit:tick(3)
		expect.equal(kit.core.count(fresh), 5)
		expect.equal(kit.core.count(old), 0)
		for _, c in kit.s.inventory:GetComponents(fresh) do
			kit.s.inventory:SellComponents(fresh, { c.Uid })
		end
		kit:tick(3)
		expect.equal(kit.core.count(fresh), 0)
	end)

	t.test("the starter kit waits for inventory space instead of losing its parts", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local room = kit.core.capacity
		kit.core.capacity = function()
			return 2
		end
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 1
		end)
		kit:tick(1)
		expect.equal(kit.core.count(p), 0)
		kit.core.capacity = room
		kit:set(p, "Stats", function(s)
			s.MachinesOpened = 2
		end)
		kit:tick(1)
		expect.equal(kit.core.count(p), 5)
	end)

	t.test("only mutated parts count as mutation finds", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local function find(mutation)
			assert(kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Common", "Machine", { Mutation = mutation }))
		end
		find("None")
		expect.equal(kit.eco.Titles:GetState(p).Collection.MutationFinds, 0)
		find("Glitched")
		find("Glitched")
		expect.equal(kit.eco.Titles:GetState(p).Collection.MutationFinds, 1)
	end)

	t.test("only owned titles are listed and can be worn, also retired ones", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		expect.equal(#kit.eco.Titles:GetTitles(p).Titles, 0)
		local ok, err = kit.eco.Titles:EquipTitle(p, "RookieBuilder")
		expect.falsy(ok)
		expect.equal(err, "not_owned")
		kit:set(p, "Progression", function(x)
			x.Unlocks = { RookieBuilder = true, FistOfFury = true, SeasonBanner = true } -- the banner isn't a title
		end)
		expect.truthy(kit.eco.Titles:EquipTitle(p, "FistOfFury"))
		expect.equal(kit.titles[p], "Mr. Fist of Fury")
		local mine = kit.eco.Titles:GetTitles(p)
		expect.equal(mine.Worn, "FistOfFury")
		expect.equal(#mine.Titles, 2)
		expect.equal(mine.Titles[1].Id, "FistOfFury") -- by name
		expect.truthy(kit.eco.Titles:EquipTitle(p, nil))
		expect.equal(kit.titles[p], nil)
		expect.equal(kit.eco.Titles:GetTitles(p).Worn, nil)
	end)

	t.test("a new player sees the next machine and the next upgrade", function()
		local kit = ProgressionTestKit.new()
		local overview = kit.eco:GetOverview(kit:join())
		expect.truthy(overview.Next.Machine)
		expect.truthy(overview.Next.Upgrade)
	end)

	-- Battles

	local EXTRA, WIN = BattleRewards.Pve.WinCredits, BattleRewards.Pvp.Casual.Win
	local function pve(id, level, firstClear)
		return { BattleId = id, Mode = "Pve", Won = true, Level = level, FirstClear = firstClear, DeclaredRewards = { Scrap = 100, Credits = 10 } }
	end
	local function pvp(id, opponent, won, extra)
		local o = { BattleId = id, Mode = "Casual", Won = won, OpponentUserId = opponent }
		for k, v in extra or {} do
			o[k] = v
		end
		return o
	end

	t.test("a first clear pays four times, plus Cores on boss levels; a repeat pays once; every win a little extra", function()
		local kit = ProgressionTestKit.new()
		kit.eco.Battles._deps.bossDrops = setmetatable({ chance = function() return 0 end }, { __index = require(ReplicatedStorage.Config.BossDrops) :: any }) -- a new part pays Credits too
		local p = kit:join()
		kit.eco:BattleFinished(p, pve("a", 5, true))
		expect.equal(kit:balance(p, "Credits"), 40 + EXTRA)
		expect.equal(kit:balance(p, "Cores"), 1)
		kit.eco:BattleFinished(p, pve("b", 5, false))
		expect.equal(kit:balance(p, "Credits"), 50 + 2 * EXTRA)
		expect.equal(kit:balance(p, "Cores"), 1)
	end)

	t.test("the same battle reported twice is paid once", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco:BattleFinished(p, pve("a", 1, false))
		kit.eco:BattleFinished(p, pve("a", 1, false))
		expect.equal(kit:balance(p, "Credits"), 10 + EXTRA)
	end)

	t.test("battles against the same opponent stop paying after the daily limit", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		for i = 1, 8 do
			kit.eco:BattleFinished(p, pvp("x" .. i, 77, true))
		end
		expect.equal(kit:balance(p, "Credits"), 5 * WIN)
		kit.base.time += 86400
		kit.eco:BattleFinished(p, pvp("next", 77, true))
		expect.equal(kit:balance(p, "Credits"), 6 * WIN)
	end)

	t.test("walking out pays nothing and ends the win streak", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco:BattleFinished(p, pvp("a", 1, true))
		kit.eco:BattleFinished(p, pvp("b", 2, false, { Forfeit = true }))
		expect.equal(kit:balance(p, "Credits"), WIN)
		expect.equal(kit.core.area(p, "Progression").Counters.Streak, 0)
		expect.equal(kit.core.area(p, "Progression").Counters.BestStreak, 1)
	end)

	t.test("private and unknown battle modes pay nothing", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		for i, mode in { "Private", "Challenge", "SomethingNew" } do
			kit.eco:BattleFinished(p, { BattleId = "m" .. i, Mode = mode, Won = true, OpponentUserId = i })
		end
		expect.equal(kit:balance(p, "Credits"), 0)
	end)

	t.test("Credit Bonus raises battle Credits", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:set(p, "Upgrades", function(u)
			u.CreditBonus = 20
		end)
		kit.eco:BattleFinished(p, pve("a", 1, false))
		expect.equal(kit:balance(p, "Credits"), math.floor((10 + EXTRA) * 1.2))
	end)

	-- Old saves

	t.test("a save from before the daily gift, missions, milestones and the Achievement Book went away still works", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:set(p, "Progression", function(x)
			x.DailyRewards = { LastDay = 20000, Streak = 6, Total = 40, Month = { Key = 5, Days = 12, Claimed = { [1] = true } } }
			x.Missions = { Daily = { Period = 20000, Start = { BossWins = 1 }, Claimed = {} } }
			x.Achievements = { KO50 = true }
			x.Milestones = { FirstSparks = true, FirstBuild = true, Finds10 = true }
			x.Seen = { Emotes = { Emote_Wave = true }, Shops = { FightClub = true } }
			x.Counters = { KoWins = 60, StudsWalked = 5000, PveWins = 9, PvpWins = 2 }
			x.Unlocks = { RookieBuilder = true }
			x.Title = "RookieBuilder"
			x.Weekly = { Week = 1, Points = 80, Due = { { Week = 0, Points = 50 } } } -- an unclaimed prize lapses
		end)
		local before = kit.core.area(p, "Progression")
		kit.eco:PlayerLoaded(p)
		kit:tick(3)
		expect.equal(kit.titles[p], "Rookie Builder")
		expect.equal(kit.eco.Boards:PlayerWeek(p).Points, 0)
		expect.truthy(kit.eco:GetOverview(p))
		kit.eco:BattleFinished(p, pve("a", 1, false))
		for _, currency in { "Scrap", "Cores" } do
			expect.equal(kit:balance(p, currency), if currency == "Scrap" then 100 else 0)
		end
		local after = kit.core.area(p, "Progression")
		expect.deepEqual(after.Achievements, before.Achievements)
		expect.deepEqual(after.DailyRewards, before.DailyRewards)
		expect.equal(after.Counters.PveWins, 10)
	end)

	-- Analytics

	t.test("the economy log adds up changes by reason and sends each once", function()
		local sent = {}
		local log = EconomyLog.new(function(_, isSource, currency, amount, balance, kind, sku)
			table.insert(sent, { isSource, currency, amount, balance, kind, sku })
		end, function() end)
		log:Record("p", "Scrap", 5, 5, "Click")
		log:Record("p", "Scrap", 7, 12, "Click")
		log:Flush()
		log:Flush()
		expect.equal(#sent, 1)
		expect.deepEqual(sent[1], { true, "Scrap", 12, 12, "Gameplay", "Click" })
	end)
end
