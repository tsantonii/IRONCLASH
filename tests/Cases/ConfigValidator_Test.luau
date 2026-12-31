-- Tests for ServerScriptService.Core.ConfigValidator: the shipped config is valid and mistakes are caught.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ConfigValidator = require(ServerScriptService.Core.ConfigValidator)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local expect = t.expect

	local function copy()
		return TestKit.deepCopy(ConfigValidator.defaults())
	end

	local function hasProblem(problems, text)
		for _, p in problems do
			if string.find(p, text, 1, true) then
				return true
			end
		end
		return false
	end

	-- The config in the repository has no problems.
	t.test("shipped config is valid", function()
		local problems = ConfigValidator.check()
		if #problems > 0 then
			error(table.concat(problems, "; "))
		end
	end)

	-- A pool rarity that no definition can drop at is caught (it would break displayed odds).
	t.test("detects rarity with no eligible definition", function()
		local c = copy()
		c.LootPools.ScrapHeap.RarityWeights.Secret = 5 -- Mk1 parts max out at Mythic
		expect.truthy(hasProblem(ConfigValidator.check(c), "no definition can drop"))
	end)

	-- A pool paid with a Robux-purchasable currency must be marked PaidRandom.
	t.test("detects Robux currency pool without PaidRandom", function()
		local c = copy()
		c.LootPools.CoreVault.PaidRandom = false
		expect.truthy(hasProblem(ConfigValidator.check(c), "PaidRandom must be true"))
	end)

	-- Definitions must list exactly their category's stats.
	t.test("detects wrong BaseStats", function()
		local c = copy()
		c.Components.Definitions.Shell_Mk1.BaseStats.Power = { 1, 2 }
		expect.truthy(#ConfigValidator.check(c) > 0)
	end)

	-- The click security floor can't be set dangerously low.
	t.test("detects click floor below 0.05", function()
		local c = copy()
		c.Click.SecurityFloor = 0.01
		expect.truthy(hasProblem(ConfigValidator.check(c), "SecurityFloor"))
	end)

	-- Offline earnings settings are checked so a typo can't pay out huge amounts.
	t.test("detects bad offline earnings config", function()
		local c = copy()
		c.Click.AutoScavenge.Offline.RateMultiplier = 5
		expect.truthy(hasProblem(ConfigValidator.check(c), "RateMultiplier"))
		local d = copy()
		d.Click.AutoScavenge.Offline.MaxSeconds = 10
		expect.truthy(hasProblem(ConfigValidator.check(d), "MinSeconds"))
	end)

	-- A station level nobody would notice, or one cheaper than the last, is refused.
	t.test("detects weak or cheap welding station levels", function()
		local c = copy()
		c.Weld.Levels[2].Bonus = 0.25
		expect.truthy(hasProblem(ConfigValidator.check(c), "at least 1.5 times"))
		local d = copy()
		d.Weld.Levels[5].Cost = 10
		expect.truthy(hasProblem(ConfigValidator.check(d), "whole Cost above"))
	end)

	-- Exactly five categories are required.
	t.test("detects wrong category count", function()
		local c = copy()
		table.insert(c.Components.Categories, "Legs")
		expect.truthy(hasProblem(ConfigValidator.check(c), "exactly 5"))
	end)
end
