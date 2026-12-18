-- Tests for ServerScriptService.Core.InventoryService: ownership, grants, removal, transfer, quarantine.
return function(t)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local InventoryConfig = require(game:GetService("ReplicatedStorage").Config.Inventory)
	local expect = t.expect

	-- A specific grant creates a valid owned component and records the discovery.
	t.test("GrantSpecific grants and records discovery", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c, isNew = kit.s.inventory:GrantSpecific(p, "Wiring_Mk1", "Rare", "Reward")
		expect.truthy(c)
		expect.equal(isNew, true)
		expect.truthy(kit.s.inventory:Owns(p, c.Uid))
		expect.equal(c.Category, "Wiring")
		expect.equal(c.Source, "Reward")
		expect.equal(kit.data:GetArea(p, "Collection").Discovered.Wiring_Mk1.Count, 1)
		local _, again = kit.s.inventory:GrantSpecific(p, "Wiring_Mk1", "Rare", "Reward")
		expect.equal(again, false)
	end)

	-- Unknown definitions and impossible rarities are refused.
	t.test("GrantSpecific refuses bad requests", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.inventory:GrantSpecific(p, "Fake", "Rare", "x")), "bad_definition")
		expect.equal(select(2, kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Secret", "x")), "bad_rarity")
		expect.equal(select(2, kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Shiny", "x")), "bad_rarity")
		expect.equal(kit.s.inventory:Count(p), 0)
	end)

	-- Serialized grants get serial numbers 1, 2, ... and stop at the edition cap.
	t.test("serialized grants respect the edition cap", function()
		local kit = TestKit.new()
		local p = kit:join()
		local first = kit.s.inventory:GrantSpecific(p, "Shell_Founders", "Exclusive", "Event")
		expect.equal(first.Serial, 1)
		kit.s.serials._memory.Serial_Shell_Founders = 1000
		local none, err = kit.s.inventory:GrantSpecific(p, "Shell_Founders", "Exclusive", "Event")
		expect.equal(none, nil)
		expect.equal(err, "sold_out")
	end)

	-- Inventory capacity is enforced.
	t.test("full inventory refuses grants", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Inventory", function(inv)
			for i = 1, InventoryConfig.BaseCapacity do
				inv.Components["fake" .. i] = { Uid = "fake" .. i }
			end
			return inv
		end)
		expect.equal(select(2, kit.s.inventory:GrantSpecific(p, "Shell_Mk1", "Common", "x")), "full")
	end)

	-- Only owned, unlocked, unequipped components can be removed.
	t.test("RemoveComponent checks ownership, lock and equip", function()
		local kit = TestKit.new()
		local p, q = kit:join(), kit:join()
		local c = kit:grant(p)
		expect.equal(select(2, kit.s.inventory:RemoveComponent(q, c.Uid, "x")), "not_owned")
		kit.s.inventory:SetLocked(p, c.Uid, true)
		expect.equal(select(2, kit.s.inventory:RemoveComponent(p, c.Uid, "x")), "locked")
		kit.s.inventory:SetLocked(p, c.Uid, false)
		kit.s.loadouts:Equip(p, 1, c.Uid)
		expect.equal(select(2, kit.s.inventory:RemoveComponent(p, c.Uid, "x")), "equipped")
		kit.s.loadouts:Unequip(p, 1, c.Category)
		expect.truthy(kit.s.inventory:RemoveComponent(p, c.Uid, "Scrapped"))
		expect.falsy(kit.s.inventory:Owns(p, c.Uid))
	end)

	-- A transfer moves the component without duplicating it.
	t.test("TransferComponent moves exactly one copy", function()
		local kit = TestKit.new()
		local a, b = kit:join(), kit:join()
		local c = kit:grant(a)
		expect.truthy(kit.s.inventory:TransferComponent(a, b, c.Uid, "Trade"))
		expect.falsy(kit.s.inventory:Owns(a, c.Uid))
		expect.truthy(kit.s.inventory:Owns(b, c.Uid))
		expect.equal(kit.s.inventory:GetComponent(b, c.Uid).Source, "Trade")
		-- Second attempt (duplicate request) fails: a no longer owns it.
		expect.equal(select(2, kit.s.inventory:TransferComponent(a, b, c.Uid, "Trade")), "not_owned")
	end)

	-- Equipped, self and paid-random transfers are refused.
	t.test("TransferComponent refusals", function()
		local kit = TestKit.new()
		local a, b = kit:join(), kit:join()
		local c = kit:grant(a)
		expect.equal(select(2, kit.s.inventory:TransferComponent(a, a, c.Uid, "x")), "same_player")
		kit.s.loadouts:Equip(a, 1, c.Uid)
		expect.equal(select(2, kit.s.inventory:TransferComponent(a, b, c.Uid, "x")), "equipped")
		kit.s.loadouts:Unequip(a, 1, c.Category)
		kit.data:Update(a, "Inventory", function(inv)
			inv.Components[c.Uid].PaidRandom = true
			return inv
		end)
		expect.equal(select(2, kit.s.inventory:TransferComponent(a, b, c.Uid, "x")), "paid_item")
		expect.truthy(kit.s.inventory:TransferComponent(a, b, c.Uid, "x", { AllowPaidRandom = true }))
	end)

	-- Invalid saved components are moved to Quarantine on load, never deleted.
	t.test("ValidateAll quarantines forged components", function()
		local kit = TestKit.new()
		local p = kit:join()
		local good = kit:grant(p)
		kit.data:Update(p, "Inventory", function(inv)
			local forged = table.clone(inv.Components[good.Uid])
			forged.Uid = "FORGED"
			forged.Stats = { Armor = 99999, Resistance = 1 }
			inv.Components.FORGED = forged
			return inv
		end)
		expect.equal(kit.s.inventory:ValidateAll(p), 1)
		expect.falsy(kit.s.inventory:Owns(p, "FORGED"))
		expect.truthy(kit.s.inventory:Owns(p, good.Uid))
		local q = kit.data:GetArea(p, "Inventory").Quarantine.FORGED
		expect.truthy(q and q.Data and q.Reason)
	end)

	-- Reads return read-only copies.
	t.test("reads are read-only", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p)
		local copy = kit.s.inventory:GetComponent(p, c.Uid)
		expect.throws(function()
			copy.Stats.Armor = 1e6
		end)
	end)
end
