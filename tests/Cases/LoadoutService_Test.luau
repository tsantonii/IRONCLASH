-- Tests for ServerScriptService.Core.LoadoutService: five-slot loadouts and server-side equip validation.
return function(t)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local InventoryConfig = require(game:GetService("ReplicatedStorage").Config.Inventory)
	local expect = t.expect

	local FULL_SET = { "Skeleton_Mk1", "Systems_Mk1", "Neuroptics_Mk1", "Wiring_Mk1", "Shell_Mk1" }

	-- Equipping puts the component in the slot of its own category.
	t.test("equip fills the matching slot", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p, "Systems_Mk1")
		expect.truthy(kit.s.loadouts:Equip(p, 1, c.Uid))
		expect.equal(kit.s.loadouts:GetLoadouts(p).List[1].Slots.Systems, c.Uid)
		expect.truthy(kit.s.loadouts:IsEquipped(p, c.Uid))
	end)

	-- Components owned by someone else can't be equipped.
	t.test("can't equip another player's component", function()
		local kit = TestKit.new()
		local p, q = kit:join(), kit:join()
		local c = kit:grant(q)
		local ok, err = kit.s.loadouts:Equip(p, 1, c.Uid)
		expect.falsy(ok)
		expect.equal(err, "not_owned")
	end)

	-- Components that fail validation can't be equipped even if they are in the inventory.
	t.test("can't equip a forged component", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p)
		kit.data:Update(p, "Inventory", function(inv)
			inv.Components[c.Uid].Stats.Armor = 1e9
			return inv
		end)
		expect.equal(select(2, kit.s.loadouts:Equip(p, 1, c.Uid)), "invalid_component")
	end)

	-- Bad loadout indices and categories are refused.
	t.test("bad index and category are refused", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p)
		expect.equal(select(2, kit.s.loadouts:Equip(p, 2, c.Uid)), "bad_index")
		expect.equal(select(2, kit.s.loadouts:Equip(p, 0, c.Uid)), "bad_index")
		expect.equal(select(2, kit.s.loadouts:Equip(p, 1.5, c.Uid)), "bad_index")
		expect.equal(select(2, kit.s.loadouts:Unequip(p, 1, "Legs")), "bad_category")
		expect.equal(select(2, kit.s.loadouts:SetActive(p, 9)), "bad_index")
	end)

	-- A loadout is complete only with all five categories filled.
	t.test("complete loadout needs all five slots", function()
		local kit = TestKit.new()
		local p = kit:join()
		for i, id in FULL_SET do
			local c = kit:grant(p, id)
			kit.s.loadouts:Equip(p, 1, c.Uid)
			expect.equal(kit.s.loadouts:IsComplete(p), i == 5)
		end
		local active = kit.s.loadouts:GetActiveLoadout(p)
		for _, category in { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" } do
			expect.equal(active[category].Category, category)
		end
	end)

	-- Equipping a second component of a category replaces the first; nothing is duplicated.
	t.test("equipping replaces, never duplicates", function()
		local kit = TestKit.new()
		local p = kit:join()
		local a, b = kit:grant(p), kit:grant(p)
		kit.s.loadouts:Equip(p, 1, a.Uid)
		kit.s.loadouts:Equip(p, 1, b.Uid)
		expect.falsy(kit.s.loadouts:IsEquipped(p, a.Uid))
		expect.truthy(kit.s.loadouts:IsEquipped(p, b.Uid))
		expect.equal(kit.s.inventory:Count(p), 2)
	end)

	-- New loadouts can be created up to the maximum.
	t.test("loadout count is capped", function()
		local kit = TestKit.new()
		local p = kit:join()
		for i = 2, InventoryConfig.BaseLoadouts do
			expect.equal(kit.s.loadouts:CreateLoadout(p), i)
		end
		local index, err = kit.s.loadouts:CreateLoadout(p)
		expect.equal(index, nil)
		expect.equal(err, "max_loadouts")
	end)

	-- Corrupted loadout data is repaired on load without touching the inventory.
	t.test("Repair fixes corrupted loadouts", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Loadouts", function()
			return { Active = 7, List = { { Slots = { Legs = "x", Shell = 5 } } } }
		end)
		kit.s.loadouts:Repair(p)
		local l = kit.s.loadouts:GetLoadouts(p)
		expect.equal(l.Active, 1)
		expect.equal(l.List[1].Slots.Legs, nil)
		expect.equal(l.List[1].Slots.Shell, nil)
	end)
end
