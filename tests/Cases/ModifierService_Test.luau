-- Tests for ModifierService, BoostService and EventModifierService: how luck and multipliers combine.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local LuckConfig = require(ReplicatedStorage.Config.Luck)
	local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
	local CoreUpgrades = require(ReplicatedStorage.Config.CoreUpgrades)
	local expect = t.expect

	-- A fresh player has luck 1.
	t.test("base luck is 1", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(kit.s.modifiers:GetLuck(p), 1)
	end)

	-- Upgrades, boosts and events add up as documented.
	t.test("luck sources combine additively then multiply", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.Luck = 5
			return u
		end)
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 0.5, 60, "Test")
		kit.s.events:Set("Weather", { Kind = "Luck", Mode = "Add", Value = 0.3 })
		kit.s.events:Set("Weekend", { Kind = "Luck", Mode = "Multiply", Value = 2 })
		local expected = (1 + 5 * CoreUpgrades.Luck.PerLevel + 0.5 + 0.3) * 2
		expect.near(kit.s.modifiers:GetLuck(p), expected, 1e-9)
	end)

	-- Luck never exceeds MaxLuck however much is stacked.
	t.test("luck is capped at MaxLuck", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.events:Set("A", { Kind = "Luck", Mode = "Multiply", Value = 3 })
		kit.s.events:Set("B", { Kind = "Luck", Mode = "Add", Value = 5 })
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 5, 60, "Test")
		expect.equal(kit.s.modifiers:GetLuck(p), LuckConfig.MaxLuck)
	end)

	-- Corrupted upgrade levels are clamped to legal values.
	t.test("bad upgrade levels are clamped", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.Luck = -50
			u.ClickPower = 1e12
			return u
		end)
		expect.equal(kit.s.modifiers:GetLuck(p), 1)
		local click = kit.s.modifiers:GetClick(p)
		expect.equal(click.BaseScrap, 1 + CoreUpgrades.ClickPower.MaxLevel * CoreUpgrades.ClickPower.ScrapPerLevel)
	end)

	-- Boosts expire with real time.
	t.test("boosts expire", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 1, 60, "Test")
		expect.equal(kit.s.modifiers:GetLuck(p), 2)
		kit.time += 61
		expect.equal(kit.s.modifiers:GetLuck(p), 1)
	end)

	-- Re-adding a boost extends it, capped at MaxBoostSeconds.
	t.test("boost stacking extends and caps duration", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 1, 600, "Test")
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 0.5, 600, "Test")
		local boost = kit.s.boosts:GetActive(p).Potion
		expect.equal(boost.ExpiresAt, kit.time + 1200)
		expect.equal(boost.Value, 1)
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 1, InventoryConfig.MaxBoostSeconds, "Test")
		expect.equal(kit.s.boosts:GetActive(p).Potion.ExpiresAt, kit.time + InventoryConfig.MaxBoostSeconds)
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "Potion", "ClickScrap", 1, 60, "Test")), "kind_mismatch")
	end)

	-- Invalid boosts and event modifiers are refused.
	t.test("invalid modifiers are refused", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "x", "Luck", 0 / 0, 60, "T")), "bad_value")
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "x", "Luck", 1e6, 60, "T")), "bad_value")
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "x", "Speed", 1, 60, "T")), "bad_kind")
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "x", "Luck", 1, -1, "T")), "bad_duration")
		expect.equal(select(2, kit.s.events:Set("e", { Kind = "Luck", Mode = "Pow", Value = 2 })), "bad_mode")
		expect.equal(select(2, kit.s.events:Set("e", { Kind = "Luck", Mode = "Add", Value = -1 })), "bad_value")
		expect.equal(select(2, kit.s.events:Set("e", { Kind = "Luck", Mode = "Add", Value = 1, ExpiresAt = kit.time - 1 })), "bad_expiry")
	end)

	-- Event modifiers expire and can be cleared.
	t.test("event modifiers expire and clear", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.events:Set("Storm", { Kind = "Luck", Mode = "Add", Value = 1, ExpiresAt = kit.time + 10 })
		kit.s.events:Set("Fair", { Kind = "Luck", Mode = "Add", Value = 1 })
		expect.equal(kit.s.modifiers:GetLuck(p), 3)
		kit.time += 11
		expect.equal(kit.s.modifiers:GetLuck(p), 2)
		kit.s.events:Clear("Fair")
		expect.equal(kit.s.modifiers:GetLuck(p), 1)
	end)

	-- Collection progress adds a capped luck bonus.
	t.test("collection bonus is capped", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Collection", function(c)
			for i = 1, 1000 do
				c.Discovered["D" .. i] = { FirstAt = 1, Count = 1, Rarities = {} }
			end
			return c
		end)
		expect.near(kit.s.modifiers:GetLuck(p), 1 + LuckConfig.Collection.MaxBonus, 1e-9)
	end)

	-- A registered source that errors is ignored; a good one is clamped to limits.
	t.test("registered sources are isolated and clamped", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.modifiers:RegisterSource("Broken", function()
			error("oops")
		end)
		kit.s.modifiers:RegisterSource("GamePass", function(_, kind)
			if kind == "Luck" then
				return 1e9, nil
			end
			return nil, nil
		end)
		local limit = InventoryConfig.ModifierLimits.Luck.Add
		expect.near(kit.s.modifiers:GetLuck(p), math.min(1 + limit, LuckConfig.MaxLuck), 1e-9)
	end)
end
