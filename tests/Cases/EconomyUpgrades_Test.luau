-- Person 4: upgrades, machine unlocks, the production line, milestones and battle rewards, on the real wiring.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local Progression = ServerScriptService.Progression
	local EconomyValidator = require(Progression.EconomyValidator)
	local ProgressionRoot = require(Progression.ProgressionRoot)
	local EconomyLog = require(Progression.EconomyLog)
	local Upgrades = require(ReplicatedStorage.Config.Upgrades)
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
		expect.near(kit.eco.Upgrades:ClickBonus(p), 0.02)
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

	-- Milestones

	t.test("a milestone pays once, whatever happens afterwards", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local before = kit:balance(p, "Scrap")
		kit:set(p, "Stats", function(s)
			s.TotalClicks = 10
		end)
		kit:tick(1)
		expect.equal(kit:balance(p, "Scrap"), before + 250)
		kit:set(p, "Stats", function(s)
			s.TotalClicks = 11
		end)
		kit:tick(3)
		expect.equal(kit:balance(p, "Scrap"), before + 250)
	end)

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

	t.test("a milestone waits for inventory space instead of losing its parts", function()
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
		expect.equal(kit.eco.Milestones:GetState(p).Collection.MutationFinds, 0)
		find("Glitched")
		find("Glitched")
		expect.equal(kit.eco.Milestones:GetState(p).Collection.MutationFinds, 1)
	end)

	t.test("a title can only be worn when it was earned", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local ok, err = kit.eco.Milestones:EquipTitle(p, "RookieBuilder")
		expect.falsy(ok)
		expect.equal(err, "not_owned")
		kit:set(p, "Progression", function(x)
			x.Unlocks = { RookieBuilder = true }
		end)
		expect.truthy(kit.eco.Milestones:EquipTitle(p, "RookieBuilder"))
		expect.truthy(kit.titles[p])
	end)

	t.test("there is always a next goal for a new player", function()
		local kit = ProgressionTestKit.new()
		local overview = kit.eco:GetOverview(kit:join())
		expect.truthy(#overview.Next.Milestones >= 1)
		expect.truthy(overview.Next.Machine)
		expect.truthy(overview.Next.Upgrade)
	end)

	-- Battles

	local function pve(id, level, firstClear)
		return { BattleId = id, Mode = "Pve", Won = true, Level = level, FirstClear = firstClear, DeclaredRewards = { Scrap = 100, Credits = 10 } }
	end
	local function pvp(id, opponent, won, extra)
		local o = { BattleId = id, Mode = "Ranked", Won = won, OpponentUserId = opponent }
		for k, v in extra or {} do
			o[k] = v
		end
		return o
	end

	t.test("a first clear pays four times, plus Cores on boss levels; a repeat pays once", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco:BattleFinished(p, pve("a", 5, true))
		expect.equal(kit:balance(p, "Credits"), 40)
		expect.equal(kit:balance(p, "Cores"), 1)
		kit.eco:BattleFinished(p, pve("b", 5, false))
		expect.equal(kit:balance(p, "Credits"), 50)
		expect.equal(kit:balance(p, "Cores"), 1)
	end)

	t.test("the same battle reported twice is paid once", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco:BattleFinished(p, pve("a", 1, false))
		kit.eco:BattleFinished(p, pve("a", 1, false))
		expect.equal(kit:balance(p, "Credits"), 10)
	end)

	t.test("battles against the same opponent stop paying after the daily limit", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		for i = 1, 8 do
			kit.eco:BattleFinished(p, pvp("x" .. i, 77, true))
		end
		expect.equal(kit:balance(p, "Credits"), 5 * 15)
		kit.base.time += 86400
		kit.eco:BattleFinished(p, pvp("next", 77, true))
		expect.equal(kit:balance(p, "Credits"), 6 * 15)
	end)

	t.test("walking out pays nothing and ends the win streak", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco:BattleFinished(p, pvp("a", 1, true))
		kit.eco:BattleFinished(p, pvp("b", 2, false, { Forfeit = true }))
		expect.equal(kit:balance(p, "Credits"), 15)
		expect.equal(kit.core.area(p, "Progression").Counters.Streak, 0)
		expect.equal(kit.core.area(p, "Progression").Counters.BestStreak, 1)
	end)

	t.test("private and unknown battle modes pay nothing", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		for i, mode in { "Private", "Challenge", "Tutorial", "SomethingNew" } do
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
		expect.equal(kit:balance(p, "Credits"), 12)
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
