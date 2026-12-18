-- Tests for ServerScriptService.Core.CurrencyService: validated adds, spends and atomic purchases.
return function(t)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Currencies = require(game:GetService("ReplicatedStorage").Config.Currencies)
	local expect = t.expect

	local function setup()
		local kit = TestKit.new()
		return kit, kit:join(), kit.s.currency
	end

	-- Adding a valid amount raises the balance.
	t.test("Add increases balance", function()
		local _, p, currency = setup()
		local ok, balance = currency:Add(p, "Scrap", 25, "Test")
		expect.truthy(ok)
		expect.equal(balance, 25)
		expect.equal(currency:Get(p, "Scrap"), 25)
	end)

	-- Bad amounts are refused and change nothing.
	t.test("Add rejects bad amounts", function()
		local _, p, currency = setup()
		for _, bad in { 0, -5, 1.5, 0 / 0, math.huge, -math.huge, Currencies.MaxTransaction + 1, "10", nil } do
			local ok, err = currency:Add(p, "Scrap", bad, "Test")
			expect.falsy(ok)
			expect.equal(err, "bad_amount")
		end
		expect.equal(currency:Get(p, "Scrap"), 0)
	end)

	-- Unknown currencies are refused.
	t.test("rejects unknown currency", function()
		local _, p, currency = setup()
		local ok, err = currency:Add(p, "Robux", 5, "Test")
		expect.falsy(ok)
		expect.equal(err, "bad_currency")
	end)

	-- Spending more than the balance fails and leaves the balance unchanged.
	t.test("Spend can't go negative", function()
		local kit, p, currency = setup()
		kit:give(p, "Credits", 10)
		local ok, err = currency:Spend(p, "Credits", 11, "Test")
		expect.falsy(ok)
		expect.equal(err, "insufficient")
		expect.equal(currency:Get(p, "Credits"), 10)
		expect.truthy((currency:Spend(p, "Credits", 10, "Test")))
		expect.equal(currency:Get(p, "Credits"), 0)
	end)

	-- Balances are capped at MaxBalance.
	t.test("balance is capped", function()
		local kit, p, currency = setup()
		kit.data:Update(p, "Currencies", function(c)
			c.Scrap = Currencies.MaxBalance - 5
			return c
		end)
		currency:Add(p, "Scrap", 100, "Test")
		expect.equal(currency:Get(p, "Scrap"), Currencies.MaxBalance)
	end)

	-- Purchase applies the change and charges the cost.
	t.test("Purchase applies and charges", function()
		local kit, p, currency = setup()
		kit:give(p, "Scrap", 100)
		local ok = currency:Purchase(p, "Scrap", 60, "Upgrade:Luck", "Upgrades", function(u)
			u.Luck = (u.Luck or 0) + 1
			return u
		end)
		expect.truthy(ok)
		expect.equal(currency:Get(p, "Scrap"), 40)
		expect.equal(kit.data:GetArea(p, "Upgrades").Luck, 1)
	end)

	-- A failing apply function never charges.
	t.test("Purchase with failing apply charges nothing", function()
		local kit, p, currency = setup()
		kit:give(p, "Scrap", 100)
		local ok, err = currency:Purchase(p, "Scrap", 60, "Upgrade:Bad", "Upgrades", function()
			error("boom")
		end)
		expect.falsy(ok)
		expect.equal(err, "apply_failed")
		expect.equal(currency:Get(p, "Scrap"), 100)
	end)

	-- Without enough money the apply function never runs.
	t.test("Purchase without funds does not apply", function()
		local kit, p, currency = setup()
		local ran = false
		local ok, err = currency:Purchase(p, "Scrap", 60, "Upgrade:Luck", "Upgrades", function(u)
			ran = true
			return u
		end)
		expect.falsy(ok)
		expect.equal(err, "insufficient")
		expect.falsy(ran)
		expect.equal(kit.data:GetArea(p, "Upgrades").Luck, nil)
	end)

	-- Purchase can't be used to edit currencies directly.
	t.test("Purchase refuses the Currencies area", function()
		local kit, p, currency = setup()
		kit:give(p, "Scrap", 10)
		local ok, err = currency:Purchase(p, "Scrap", 1, "x", "Currencies", function(c)
			c.Cores = 999
			return c
		end)
		expect.falsy(ok)
		expect.equal(err, "bad_area")
	end)

	-- Players whose data isn't loaded can't be changed.
	t.test("refuses players without loaded data", function()
		local kit = TestKit.new()
		local ok, err = kit.s.currency:Add(TestKit.makePlayer(), "Scrap", 5, "Test")
		expect.falsy(ok)
		expect.equal(err, "not_loaded")
	end)
end
