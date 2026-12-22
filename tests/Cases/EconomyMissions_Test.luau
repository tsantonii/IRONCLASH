-- MissionService, boss drops and what they pay.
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
	local Missions = require(ReplicatedStorage.Config.Missions)

	local function group(kit, p, id)
		for _, g in kit.eco.Missions:GetState(p).Groups do
			if g.Id == id then return g end
		end
		return nil
	end
	local function count(kit, p, metric, amount)
		kit:set(p, "Progression", function(a)
			a.Counters = a.Counters or {}
			a.Counters[metric] = (a.Counters[metric] or 0) + amount
		end)
	end
	-- One fixed daily mission, so nothing depends on today's picks.
	local function scrapKit()
		local one = { Id = "Boss", DisplayName = "Beat 2 bosses", Difficulty = "Easy", Metric = "BossWins", Goal = 2, Rewards = { { Kind = "Currency", Currency = "Scrap", Amount = 500 } } }
		return Kit.new({ configs = { Missions = Kit.with(Missions, { daily = function() return { one } end, weekly = function() return {} end }) } })
	end

	t.test("three daily and weekly missions, event ones only in a season", function()
		local kit = Kit.new(); local p = kit:join()
		expect.equal(#group(kit, p, "Daily").Missions, 3); expect.equal(#group(kit, p, "Weekly").Missions, 3)
		expect.equal(group(kit, p, "Event"), nil)
		kit.season = "Winter"
		expect.truthy(#group(kit, p, "Event").Missions >= 3)
	end)
	t.test("harder missions pay better materials", function()
		for day = 1, 12 do
			local list = Missions.daily(day)
			expect.equal(list[1].Rewards[1].Currency, "Scrap"); expect.equal(list[2].Rewards[1].Currency, "Credits"); expect.equal(list[3].Rewards[1].Currency, "Cores")
		end
	end)
	t.test("progress counts from the first look and pays once", function()
		local kit = scrapKit(); local p = kit:join()
		count(kit, p, "BossWins", 1)
		expect.equal(group(kit, p, "Daily").Missions[1].Have, 0) -- wins from before don't count
		local before = kit:balance(p, "Scrap")
		local _, early = kit.eco.Missions:Claim(p, "Daily", "Boss")
		expect.equal(early, "not_done")
		count(kit, p, "BossWins", 2)
		expect.truthy(kit.eco.Missions:Claim(p, "Daily", "Boss"))
		expect.equal(kit:balance(p, "Scrap"), before + 500)
		local _, again = kit.eco.Missions:Claim(p, "Daily", "Boss")
		expect.equal(again, "claimed"); expect.equal(kit:balance(p, "Scrap"), before + 500)
		local _, bad = kit.eco.Missions:Claim(p, "Daily", "Nope")
		expect.equal(bad, "bad_mission")
	end)
	t.test("a new day starts over", function()
		local kit = scrapKit(); local p = kit:join()
		group(kit, p, "Daily"); count(kit, p, "BossWins", 2)
		assert(kit.eco.Missions:Claim(p, "Daily", "Boss"))
		kit.base.time += 86400
		local m = group(kit, p, "Daily").Missions[1]
		expect.equal(m.Claimed, false); expect.equal(m.Have, 0)
	end)
	t.test("the event's hard missions give its own part in its own finish", function()
		local kit = Kit.new({ season = "Winter" }); local p = kit:join()
		group(kit, p, "Event"); count(kit, p, "BossWins", 25)
		local paid = assert(kit.eco.Missions:Claim(p, "Event", "Legend"))
		local part
		for _, g in paid.Granted do part = part or g.Component end
		expect.equal(Components.Definitions[part.DefinitionId].Season, "Winter")
		expect.equal(part.Variant, "Frozen"); expect.equal(part.Rarity, "Legendary")
	end)
	t.test("the player is told once when a reward is waiting", function()
		local kit = scrapKit(); local p = kit:join()
		kit.eco.Missions:Check(p); count(kit, p, "BossWins", 2)
		kit.eco.Missions:Check(p); kit.eco.Missions:Check(p)
		local ones = 0
		for _, n in kit:notices(p, "Missions") do if n.Ready == 1 then ones += 1 end end
		expect.equal(ones, 1)
	end)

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
	t.test("only bosses drop parts, and luck raises the chance up to a limit", function()
		expect.equal(BossDrops.part(3), nil)
		expect.truthy(BossDrops.chance(3) > BossDrops.chance(1)); expect.equal(BossDrops.chance(1000), BossDrops.MaxChance)
		for _, level in { 5, 10, 15, 20, 21, 22, 23, 24, 25, 30 } do
			expect.equal(Components.Definitions[BossDrops.part(level)].Boss, level)
		end
	end)
end
