-- Tests for ReplicatedStorage.Shared.ComponentValidator: forged or impossible components are rejected.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ComponentFactory = require(ServerScriptService.Core.ComponentFactory)
	local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
	local expect = t.expect

	local function valid(definitionId, rarity)
		return ComponentFactory.new({
			rng = Random.new(11),
			uid = function()
				return "UID-1"
			end,
			now = function()
				return 1
			end,
		}):Create(definitionId or "Shell_Mk1", rarity or "Rare", { Source = "Test", Mutation = "None" })
	end

	-- A freshly generated component is valid.
	t.test("accepts a generated component", function()
		expect.truthy(ComponentValidator.validate(valid()))
	end)

	-- Stats above what the generator can roll are forged.
	t.test("rejects inflated stat", function()
		local c = valid()
		c.Stats.Armor = 9999
		expect.falsy((ComponentValidator.validate(c)))
	end)

	-- Negative, NaN and infinite stats are rejected.
	t.test("rejects negative, NaN and infinite stats", function()
		for _, bad in { -1, 0 / 0, math.huge } do
			local c = valid()
			c.Stats.Armor = bad
			expect.falsy((ComponentValidator.validate(c)))
		end
	end)

	-- Missing or extra stats are rejected.
	t.test("rejects missing or foreign stats", function()
		local c = valid()
		c.Stats.Resistance = nil
		expect.falsy((ComponentValidator.validate(c)))
		local d = valid()
		d.Stats.Power = 10
		expect.falsy((ComponentValidator.validate(d)))
	end)

	-- Category must match the definition.
	t.test("rejects wrong category", function()
		local c = valid()
		c.Category = "Systems"
		expect.falsy((ComponentValidator.validate(c)))
	end)

	-- A rarity outside the definition's range is impossible.
	t.test("rejects impossible rarity", function()
		local c = valid("Shell_Mk1", "Mythic")
		c.Rarity = "Secret"
		expect.falsy((ComponentValidator.validate(c)))
	end)

	-- Unknown fields are rejected so forged data can't smuggle extra values.
	t.test("rejects unknown fields", function()
		local c = valid()
		c.Damage = 1000
		expect.falsy((ComponentValidator.validate(c)))
	end)

	-- Unknown mutation and variant are rejected.
	t.test("rejects unknown mutation and variant", function()
		local c = valid()
		c.Mutation = "Godlike"
		expect.falsy((ComponentValidator.validate(c)))
		local d = valid()
		d.Variant = "Gold"
		expect.falsy((ComponentValidator.validate(d)))
	end)

	-- Serial numbers above the edition cap are impossible.
	t.test("rejects serial above edition cap", function()
		local c = valid("Shell_Founders", "Exclusive")
		c.Serial = 1001
		expect.falsy((ComponentValidator.validate(c)))
		c.Serial = 1000
		expect.truthy((ComponentValidator.validate(c)))
	end)

	-- Non-table values are rejected without erroring.
	t.test("rejects non-tables", function()
		expect.falsy((ComponentValidator.validate(nil)))
		expect.falsy((ComponentValidator.validate("x")))
	end)
end
