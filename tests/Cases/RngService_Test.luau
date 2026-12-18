-- Tests for ServerScriptService.Core.RngService: displayed odds are valid and match real rolls.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local LootPools = require(ReplicatedStorage.Config.LootPools)
	local Components = require(ReplicatedStorage.Config.Components)
	local Rarities = require(ReplicatedStorage.Config.Rarities)
	local expect = t.expect

	local function total(map)
		local s = 0
		for _, v in map do
			s += v
		end
		return s
	end

	-- Every pool's rarity odds and item odds each sum to 100%.
	t.test("odds sum to 100 for every pool", function()
		local kit = TestKit.new()
		for poolId in LootPools do
			local odds = kit.s.rng:GetOdds(nil, poolId)
			expect.near(total(odds.Rarities), 100, 1e-6)
			local items = 0
			for _, item in odds.Items do
				items += item.Percent
			end
			expect.near(items, 100, 1e-6)
		end
	end)

	-- Unknown pools return nil odds instead of erroring.
	t.test("unknown pool has no odds", function()
		local kit = TestKit.new()
		expect.equal(kit.s.rng:GetOdds(nil, "Nope"), nil)
	end)

	-- A lucky player sees (and gets) better odds than base.
	t.test("luck improves displayed odds", function()
		local kit = TestKit.new()
		local p = kit:join()
		local base = kit.s.rng:GetOdds(nil, "Foundry")
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 2, 600, "Test")
		local lucky = kit.s.rng:GetOdds(p, "Foundry")
		expect.near(lucky.Luck, 3, 1e-9)
		expect.truthy(lucky.Rarities.Celestial > base.Rarities.Celestial)
		expect.truthy(lucky.Rarities.Common < base.Rarities.Common)
	end)

	-- Real rolls match the displayed odds (the paid random items requirement).
	t.test("rolled frequencies match displayed odds", function()
		local kit = TestKit.new({ seed = 99 })
		local odds = kit.s.rng:GetOdds(nil, "ScrapHeap")
		local counts = {}
		local n = 40000
		for _ = 1, n do
			local r = kit.s.rng:RollRarity(nil, "ScrapHeap", nil)
			counts[r] = (counts[r] or 0) + 1
		end
		for rarity, pct in odds.Rarities do
			expect.near((counts[rarity] or 0) / n * 100, pct, 1.0)
		end
	end)

	-- A rolled definition can always drop at the rolled rarity.
	t.test("RollDefinition respects rarity ranges", function()
		local kit = TestKit.new({ seed = 3 })
		for _ = 1, 500 do
			local rarity = kit.s.rng:RollRarity(nil, "CoreVault", nil)
			local id = kit.s.rng:RollDefinition("CoreVault", rarity)
			local def = Components.Definitions[id]
			local order = Rarities.Tiers[rarity].Order
			expect.truthy(order >= Rarities.Tiers[def.MinRarity].Order and order <= Rarities.Tiers[def.MaxRarity].Order)
		end
	end)

	-- Pity counters count misses and reset on a hit.
	t.test("NextPity counts and resets", function()
		local kit = TestKit.new()
		local c = kit.s.rng:NextPity("CoreVault", nil, "Rare")
		expect.equal(c.Legendary, 1)
		c = kit.s.rng:NextPity("CoreVault", c, "Epic")
		expect.equal(c.Legendary, 2)
		c = kit.s.rng:NextPity("CoreVault", c, "Mythic")
		expect.equal(c.Legendary, 0)
	end)

	-- Pools that disallow luck ignore it.
	t.test("LuckAllowed=false ignores luck", function()
		local pools = TestKit.deepCopy(LootPools)
		pools.ScrapHeap.LuckAllowed = false
		local kit = TestKit.new({ pools = pools })
		local p = kit:join()
		kit.s.boosts:AddTimed(p, "Potion", "Luck", 2, 600, "Test")
		local odds = kit.s.rng:GetOdds(p, "ScrapHeap")
		expect.equal(odds.Luck, 1)
		expect.near(odds.Rarities.Legendary, kit.s.rng:GetOdds(nil, "ScrapHeap").Rarities.Legendary, 1e-12)
	end)
end
