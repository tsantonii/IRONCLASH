-- Tests for ServerScriptService.Core.MachineService: costs, refusals, paid random policy, pity, serials.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local LootPools = require(ReplicatedStorage.Config.LootPools)
	local Rarities = require(ReplicatedStorage.Config.Rarities)
	local expect = t.expect

	local function pools()
		local p = TestKit.deepCopy(LootPools)
		p.PityTest = {
			DisplayName = "Pity",
			Enabled = true,
			Cost = { Currency = "Scrap", Amount = 1 },
			RarityWeights = { Common = 1000000, Legendary = 1 },
			Entries = { { DefinitionId = "Shell_Mk1", Weight = 1 } },
			LuckAllowed = false,
			PaidRandom = false,
			Pity = { { Rarity = "Legendary", Threshold = 3 } },
		}
		p.Founders = {
			DisplayName = "Founders",
			Enabled = true,
			Cost = { Currency = "Scrap", Amount = 1 },
			RarityWeights = { Exclusive = 1 },
			Entries = { { DefinitionId = "Shell_Founders", Weight = 1 } },
			LuckAllowed = false,
			PaidRandom = false,
		}
		return p
	end

	local function setup(opts)
		opts = opts or {}
		opts.pools = opts.pools or pools()
		local kit = TestKit.new(opts)
		return kit, kit:join()
	end

	-- Opening charges the pool's cost and grants a machine component.
	t.test("open charges cost and grants", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 1000)
		local result, err = kit.s.machines:OpenMachine(p, "ScrapHeap")
		expect.equal(err, nil)
		expect.equal(result.Component.Source, "Machine")
		expect.equal(result.Component.SourceId, "ScrapHeap")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 1000 - LootPools.ScrapHeap.Cost.Amount)
		expect.truthy(kit.s.inventory:Owns(p, result.Component.Uid))
		expect.equal(kit.data:GetArea(p, "Stats").MachinesOpened, 1)
	end)

	-- Without enough currency nothing is granted or charged.
	t.test("insufficient funds grants nothing", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 10)
		local result, err = kit.s.machines:OpenMachine(p, "ScrapHeap")
		expect.equal(result, nil)
		expect.equal(err, "insufficient")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 10)
		expect.equal(kit.s.inventory:Count(p), 0)
	end)

	-- Unknown and disabled pools are refused.
	t.test("bad and disabled pools are refused", function()
		local kit, p = setup()
		kit:give(p, "EventTokens", 1000)
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "Nope")), "bad_pool")
		expect.equal(select(2, kit.s.machines:OpenMachine(p, 42)), "bad_pool")
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "EventCrate")), "disabled")
	end)

	-- Paid random pools are refused for restricted players and charge nothing.
	t.test("paid random pool respects PolicyService", function()
		local kit, p = setup({
			getPolicy = function()
				return { ArePaidRandomItemsRestricted = true }
			end,
		})
		kit:give(p, "Cores", 100)
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "CoreVault")), "restricted")
		expect.equal(kit.s.currency:Get(p, "Cores"), 100)
	end)

	-- If the policy can't be read, paid random pools fail closed.
	t.test("policy lookup failure fails closed", function()
		local kit, p = setup({
			getPolicy = function()
				error("PolicyService down")
			end,
		})
		kit:give(p, "Cores", 100)
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "CoreVault")), "restricted")
		-- Non-paid pools still work.
		kit:give(p, "Scrap", 1000)
		expect.truthy(kit.s.machines:OpenMachine(p, "ScrapHeap"))
	end)

	-- Person 4's unlock rule is enforced.
	t.test("unlock check is enforced", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 1000)
		kit.s.machines:SetUnlockCheck(function(_, poolId)
			return poolId ~= "ScrapHeap"
		end)
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "ScrapHeap")), "machine_locked")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 1000)
	end)

	-- A full inventory is refused before charging.
	t.test("full inventory is refused before charging", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 1000)
		kit.data:Update(p, "Inventory", function(inv)
			for i = 1, 500 do
				inv.Components["f" .. i] = { Uid = "f" .. i }
			end
			return inv
		end)
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "ScrapHeap")), "full")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 1000)
	end)

	-- Pity guarantees the rarity on the Threshold-th open without it, then resets.
	t.test("pity guarantees after threshold", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 100)
		local rarities = {}
		for i = 1, 6 do
			local result = kit.s.machines:OpenMachine(p, "PityTest")
			rarities[i] = result.Component.Rarity
		end
		expect.equal(rarities[3], "Legendary")
		expect.equal(rarities[6], "Legendary")
		expect.equal(rarities[4], "Common")
	end)

	-- A sold-out limited edition charges nothing.
	t.test("sold-out edition charges nothing", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 10)
		local first = kit.s.machines:OpenMachine(p, "Founders")
		expect.equal(first.Component.Serial, 1)
		kit.s.serials._memory.Serial_Shell_Founders = 1000
		expect.equal(select(2, kit.s.machines:OpenMachine(p, "Founders")), "sold_out")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 9)
	end)

	-- Many players opening at once all get unique components and correct balances.
	t.test("multiple players get unique components", function()
		local kit = setup()
		local seen = {}
		for _ = 1, 5 do
			local pl = kit:join()
			kit:give(pl, "Credits", 500)
			local rewards = 0
			for _ = 1, 10 do
				local result = kit.s.machines:OpenMachine(pl, "Foundry")
				expect.falsy(seen[result.Component.Uid])
				seen[result.Component.Uid] = true
				expect.truthy(Rarities.isValid(result.Component.Rarity))
				rewards += result.DiscoveryReward -- first finds pay Credits (collection achievements)
			end
			expect.equal(kit.s.currency:Get(pl, "Credits"), rewards)
			expect.equal(kit.s.inventory:Count(pl), 10)
		end
	end)

	-- Machines never produce a rarity the pool doesn't contain, even at max luck.
	t.test("max luck never creates rarities outside the pool", function()
		local kit, p = setup()
		kit.s.events:Set("Test", { Kind = "Luck", Mode = "Multiply", Value = 3 })
		kit.s.events:Set("Test2", { Kind = "Luck", Mode = "Add", Value = 5 })
		kit:give(p, "Scrap", 250 * 40)
		for _ = 1, 40 do
			local result = kit.s.machines:OpenMachine(p, "ScrapHeap")
			expect.truthy((LootPools.ScrapHeap.RarityWeights[result.Component.Rarity] or 0) > 0)
		end
	end)
end
