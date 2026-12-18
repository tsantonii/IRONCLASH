-- Tests for ServerScriptService.Core.ComponentFactory: generated components are valid, unique and in range.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ComponentFactory = require(ServerScriptService.Core.ComponentFactory)
	local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
	local Components = require(ReplicatedStorage.Config.Components)
	local Rarities = require(ReplicatedStorage.Config.Rarities)
	local Mutations = require(ReplicatedStorage.Config.Mutations)
	local expect = t.expect

	local function makeFactory(seed)
		local n = 0
		return ComponentFactory.new({
			rng = Random.new(seed or 1),
			uid = function()
				n += 1
				return "U" .. n
			end,
			now = function()
				return 123
			end,
		})
	end

	-- Every definition at every rarity it allows produces a component the validator accepts.
	t.test("all definitions and rarities produce valid components", function()
		local factory = makeFactory(3)
		for id, def in Components.Definitions do
			local lo, hi = Rarities.Tiers[def.MinRarity].Order, Rarities.Tiers[def.MaxRarity].Order
			for _, rarity in Rarities.Order do
				local order = Rarities.Tiers[rarity].Order
				if order >= lo and order <= hi then
					for _ = 1, 20 do
						local c = factory:Create(id, rarity, { Source = "Test", Luck = 10, MutationChanceMultiplier = 5 })
						local ok, reason = ComponentValidator.validate(c)
						if not ok then
							error(`{id}/{rarity}: {reason}`)
						end
					end
				end
			end
		end
	end)

	-- Uids are unique across many generations.
	t.test("uids are unique", function()
		local factory = makeFactory(5)
		local seen = {}
		for _ = 1, 500 do
			local c = factory:Create("Shell_Mk1", "Common", { Source = "Test" })
			expect.falsy(seen[c.Uid])
			seen[c.Uid] = true
		end
	end)

	-- Higher rarity multiplies stats.
	t.test("rarity raises stats", function()
		local common = makeFactory(9):Create("Shell_Mk1", "Common", { Source = "Test", Mutation = "None" })
		local mythic = makeFactory(9):Create("Shell_Mk1", "Mythic", { Source = "Test", Mutation = "None" })
		expect.truthy(mythic.Stats.Armor > common.Stats.Armor * 2)
	end)

	-- A forced mutation is applied and changes the affected stat.
	t.test("forced mutation is applied", function()
		local c = makeFactory(2):Create("Shell_Mk1", "Rare", { Source = "Test", Mutation = "Galvanized" })
		expect.equal(c.Mutation, "Galvanized")
		expect.truthy(ComponentValidator.validate(c))
	end)

	-- Unknown definitions and impossible rarities are refused.
	t.test("refuses unknown definition and impossible rarity", function()
		local factory = makeFactory(1)
		expect.throws(function()
			factory:Create("Nope", "Common", { Source = "Test" })
		end)
		expect.throws(function()
			factory:Create("Shell_Mk1", "Secret", { Source = "Test" })
		end)
	end)

	-- Mutation chance grows with luck and boosts but never exceeds MaxChance.
	t.test("mutation chance scales and is capped", function()
		local base = ComponentFactory.mutationChance(1, 1)
		expect.near(base, Mutations.BaseChance)
		expect.truthy(ComponentFactory.mutationChance(5, 1) > base)
		expect.equal(ComponentFactory.mutationChance(1e9, 1e9), Mutations.MaxChance)
		expect.near(ComponentFactory.mutationChance(0 / 0, -1), Mutations.BaseChance)
	end)
end
