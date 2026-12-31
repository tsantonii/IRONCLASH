-- Person 4: what bosses drop, the Cores for beating them again, and the first fight's reward.
return function(t)
	local expect = t.expect
	local function find(name)
		local p = script.Parent
		while p do
			local k = p:FindFirstChild(name)
			if k then return require(k) end
			p = p.Parent
		end
		error(name .. " not found")
	end
	local Kit = find("ProgressionTestKit")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local BossDrops = require(ReplicatedStorage.Config.BossDrops)
	local Components = require(ReplicatedStorage.Config.Components)
	local BattleRewards = require(ReplicatedStorage.Config.BattleRewards)

	t.test("the first win against a boss always drops its part, later ones sometimes", function()
		local kit = Kit.new(); local p = kit:join()
		local drops = 0
		for i = 1, 60 do
			kit.eco:BattleFinished(p, { BattleId = "b" .. i, Mode = "Pve", Won = true, Level = 10, Boss = true, FirstClear = false, DeclaredRewards = { Scrap = 10, Credits = 100 } })
			local list = kit:notices(p, "BattleReward")
			local drop = list[#list].Drop
			if i == 1 then expect.truthy(drop) end
			if drop then
				drops += 1
				expect.equal(drop.DefinitionId, BossDrops.part(10))
			end
		end
		expect.truthy(drops >= 3 and drops <= 28)
	end)
	t.test("beating a boss again pays Cores, up to a daily limit; other levels pay none", function()
		local kit = Kit.new(); local p = kit:join()
		local fights = 0
		local function win(level, boss)
			fights += 1
			kit.eco:BattleFinished(p, { BattleId = "c" .. fights, Mode = "Pve", Won = true, Level = level, Boss = boss, FirstClear = false, DeclaredRewards = {} })
		end
		win(4, false)
		expect.equal(kit:balance(p, "Cores"), 0)
		win(5, true)
		expect.equal(kit:balance(p, "Cores"), BattleRewards.Pve.RepeatBossCores)
		for _ = 1, 20 do win(10, true) end
		expect.equal(kit:balance(p, "Cores"), BattleRewards.Pve.RepeatBossCoresPerDay)
		kit.base.time += 86400
		win(5, true)
		expect.equal(kit:balance(p, "Cores"), BattleRewards.Pve.RepeatBossCoresPerDay + BattleRewards.Pve.RepeatBossCores)
	end)
	t.test("the tutorial fight pays once, enough for the station's first upgrade", function()
		local Weld = require(ReplicatedStorage.Config.Weld)
		local kit = Kit.new(); local p = kit:join()
		local before = kit:balance(p, "Scrap")
		for i = 1, 3 do
			kit.eco:BattleFinished(p, { BattleId = "t" .. i, Mode = "Tutorial", Won = true })
		end
		expect.equal(kit:balance(p, "Scrap") - before, BattleRewards.Tutorial.Scrap)
		expect.truthy(BattleRewards.Tutorial.Scrap >= Weld.Levels[2].Cost)
		expect.equal(#kit:notices(p, "BattleReward"), 1)
	end)
	t.test("only bosses drop parts, and luck raises the chance up to a limit", function()
		expect.equal(BossDrops.part(3), nil)
		expect.truthy(BossDrops.chance(3) > BossDrops.chance(1)); expect.equal(BossDrops.chance(1000), BossDrops.MaxChance)
		for _, level in { 5, 10, 15, 20, 21, 22, 23, 24, 25, 30 } do
			expect.equal(Components.Definitions[BossDrops.part(level)].Boss, level)
		end
	end)
end
