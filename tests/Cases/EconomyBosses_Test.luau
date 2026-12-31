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

	t.test("a boss sometimes drops one of its own parts", function()
		local kit = Kit.new(); local p = kit:join()
		local drops = 0
		for i = 1, 60 do
			kit.eco:BattleFinished(p, { BattleId = "b" .. i, Mode = "Pve", Won = true, Level = 10, Boss = true, FirstClear = false, DeclaredRewards = { Scrap = 10, Credits = 100 } })
			local list = kit:notices(p, "BattleReward")
			local drop = list[#list].Drop
			if drop then
				drops += 1
				expect.truthy(table.find(BossDrops.parts(10), drop.DefinitionId))
			end
		end
		expect.truthy(drops >= 1 and drops <= 28)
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
	t.test("every boss has two parts of its own, nobody else drops them, and luck raises the chance up to a limit", function()
		for level = 1, 60 do
			local own = BossDrops.parts(level)
			expect.equal(#own, if BossDrops.isBoss(level) then 2 else 0)
			expect.truthy(BossDrops.chance(level, 3) > BossDrops.chance(level, 1)); expect.equal(BossDrops.chance(level, 1000), BossDrops.MaxChance)
			for rarity in BossDrops.weights(level) do
				local pool = BossDrops.pool(level, rarity)
				expect.truthy(#pool > 0)
				for _, entry in pool do
					expect.equal(Components.Definitions[entry.DefinitionId].Boss, if BossDrops.isBoss(level) then level else nil)
				end
			end
		end
	end)
end