-- Tests for luck that applies to one machine only (boosts, event modifiers and sources with a Pool).
return function(t)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local expect = t.expect

	t.test("a one-machine boost counts only at that machine", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.truthy(kit.s.boosts:AddTimed(p, "FoundryLuck", "Luck", 1, 600, "Test", { Pool = "Foundry" }))
		expect.equal(kit.s.modifiers:GetLuck(p), 1) -- everywhere: left out
		expect.equal(kit.s.modifiers:GetLuck(p, "ScrapHeap"), 1)
		expect.equal(kit.s.modifiers:GetLuck(p, "Foundry"), 2)
		expect.equal(kit.s.boosts:GetActive(p).FoundryLuck.Pool, "Foundry")
	end)

	t.test("one-machine and everywhere boosts add up at that machine", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 0.5, 600, "Test")
		kit.s.boosts:AddTimed(p, "FoundryLuck", "Luck", 1, 600, "Test", { Pool = "Foundry" })
		expect.near(kit.s.modifiers:GetLuck(p), 1.5, 1e-9)
		expect.near(kit.s.modifiers:GetLuck(p, "Foundry"), 2.5, 1e-9)
	end)

	t.test("bad pools are refused", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "X", "Luck", 1, 60, "Test", { Pool = "Nope" })), "bad_pool")
		-- Click Scrap has nothing to do with machines.
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "X", "ClickScrap", 1, 60, "Test", { Pool = "Foundry" })), "bad_pool")
		expect.equal(select(2, kit.s.events:Set("E", { Kind = "Luck", Mode = "Add", Value = 1, Pool = 5 })), "bad_pool")
		-- Extending a boost can't move it to another machine.
		kit.s.boosts:AddTimed(p, "Y", "Luck", 1, 60, "Test", { Pool = "Foundry" })
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "Y", "Luck", 1, 60, "Test", { Pool = "ScrapHeap" })), "pool_mismatch")
		expect.equal(select(2, kit.s.boosts:AddTimed(p, "Y", "Luck", 1, 60, "Test")), "pool_mismatch")
		expect.truthy(kit.s.boosts:AddTimed(p, "Y", "Luck", 1, 60, "Test", { Pool = "Foundry" }))
	end)

	t.test("a one-machine event modifier counts only at that machine", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.truthy(kit.s.events:Set("FoundryFrenzy", { Kind = "Luck", Mode = "Multiply", Value = 2, Pool = "Foundry" }))
		expect.equal(kit.s.modifiers:GetLuck(p), 1)
		expect.equal(kit.s.modifiers:GetLuck(p, "Foundry"), 2)
		expect.equal(kit.s.events:GetActive().FoundryFrenzy.Pool, "Foundry")
		kit.s.events:Set("FoundryMutations", { Kind = "MutationChance", Mode = "Add", Value = 1, Pool = "Foundry" })
		expect.equal(kit.s.modifiers:GetMutationChanceMultiplier(p), 1)
		expect.equal(kit.s.modifiers:GetMutationChanceMultiplier(p, "Foundry"), 2)
	end)

	t.test("sources are told the machine and odds use that machine's luck", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.modifiers:RegisterSource("TestPass", function(_, kind, poolId)
			if kind == "Luck" and poolId == "Foundry" then
				return 1, nil
			end
			return nil, nil
		end)
		expect.equal(kit.s.modifiers:GetLuck(p, "Foundry"), 2)
		expect.equal(kit.s.modifiers:GetLuck(p, "ScrapHeap"), 1)
		expect.equal(kit.s.rng:GetOdds(p, "Foundry").Luck, 2)
		expect.equal(kit.s.rng:GetOdds(p, "ScrapHeap").Luck, 1)
		expect.equal(kit.s.rng:GetOdds(nil, "Foundry").Luck, 1) -- base odds
	end)

	t.test("opening a machine uses that machine's luck", function()
		local kit = TestKit.new()
		local p = kit:join()
		local seen = {}
		kit.s.modifiers:RegisterSource("Spy", function(_, kind, poolId)
			if kind == "Luck" then
				table.insert(seen, poolId or "none")
			end
			return nil, nil
		end)
		kit:give(p, "Scrap", 1e6)
		local result, err = kit.s.machines:OpenMachine(p, "ScrapHeap")
		expect.truthy(result, err)
		expect.truthy(#seen > 0)
		for _, poolId in seen do
			expect.equal(poolId, "ScrapHeap")
		end
	end)
end
