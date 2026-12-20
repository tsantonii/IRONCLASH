-- Tests for live extra inventory space and loadout slots (LimitBonuses), e.g. from game passes.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
	local CoreUpgrades = require(ReplicatedStorage.Config.CoreUpgrades)
	local ConfigValidator = require(game:GetService("ServerScriptService").Core.ConfigValidator)
	local CoreRemotes = require(game:GetService("ServerScriptService").Core.CoreRemotes)
	local expect = t.expect

	t.test("a capacity bonus adds space while set and ends cleanly", function()
		local kit = TestKit.new()
		local p = kit:join()
		local base = kit.s.inventory:Capacity(p)
		expect.truthy(kit.s.inventory:SetBonusCapacity(p, "Pass:Storage", 500))
		expect.equal(kit.s.inventory:Capacity(p), base + 500)
		expect.truthy(kit.s.inventory:SetBonusCapacity(p, "Event:Gift", 100)) -- sources add up
		expect.equal(kit.s.inventory:Capacity(p), base + 600)
		expect.truthy(kit.s.inventory:SetBonusCapacity(p, "Pass:Storage", 0)) -- pass ended
		expect.equal(kit.s.inventory:Capacity(p), base + 100)
		kit.s.bonuses:Forget(p) -- player left
		expect.equal(kit.s.inventory:Capacity(p), base)
	end)

	t.test("bonuses stack with upgrades and are capped in total", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.InventorySpace = 2
			return u
		end)
		local cap = InventoryConfig.MaxBonus.Capacity
		local withUpgrades = InventoryConfig.BaseCapacity + 2 * CoreUpgrades.InventorySpace.PerLevel
		expect.truthy(kit.s.inventory:SetBonusCapacity(p, "A", cap))
		expect.truthy(kit.s.inventory:SetBonusCapacity(p, "B", cap))
		expect.equal(kit.s.inventory:Capacity(p), withUpgrades + cap)
	end)

	t.test("bad bonuses are refused", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.inventory:SetBonusCapacity(p, "Pass", -1)), "bad_amount")
		expect.equal(select(2, kit.s.inventory:SetBonusCapacity(p, "Pass", 1.5)), "bad_amount")
		expect.equal(select(2, kit.s.inventory:SetBonusCapacity(p, "Pass", 0 / 0)), "bad_amount")
		expect.equal(select(2, kit.s.inventory:SetBonusCapacity(p, "Pass", InventoryConfig.MaxBonus.Capacity + 1)), "bad_amount")
		expect.equal(select(2, kit.s.inventory:SetBonusCapacity(p, "", 10)), "bad_source")
		expect.equal(select(2, kit.s.bonuses:Set(p, "Luck", "Pass", 1)), "bad_kind")
	end)

	t.test("extra loadout slots allow more presets and losing them deletes none", function()
		local kit = TestKit.new()
		local p = kit:join()
		local base = kit.s.loadouts:MaxLoadouts(p)
		expect.truthy(kit.s.loadouts:SetBonusLoadouts(p, "Pass:ExtraLoadouts", 2))
		expect.equal(kit.s.loadouts:MaxLoadouts(p), base + 2)
		for i = 2, base + 2 do
			expect.equal(kit.s.loadouts:CreateLoadout(p), i)
		end
		expect.equal(select(2, kit.s.loadouts:CreateLoadout(p)), "max_loadouts")

		kit.s.loadouts:SetBonusLoadouts(p, "Pass:ExtraLoadouts", 0)
		expect.equal(kit.s.loadouts:MaxLoadouts(p), base)
		expect.equal(#kit.s.loadouts:GetLoadouts(p).List, base + 2) -- kept
		expect.truthy(kit.s.loadouts:SetActive(p, base + 2)) -- still usable
		expect.equal(select(2, kit.s.loadouts:CreateLoadout(p)), "max_loadouts")
	end)

	t.test("all upgrades plus the largest bonus fit under the hard cap", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.LoadoutSlots = CoreUpgrades.LoadoutSlots.MaxLevel
			return u
		end)
		kit.s.loadouts:SetBonusLoadouts(p, "Pass", InventoryConfig.MaxBonus.Loadouts)
		local expected = InventoryConfig.BaseLoadouts + CoreUpgrades.LoadoutSlots.MaxLevel * CoreUpgrades.LoadoutSlots.PerLevel + InventoryConfig.MaxBonus.Loadouts
		expect.equal(kit.s.loadouts:MaxLoadouts(p), expected)
		expect.truthy(expected <= InventoryConfig.MaxLoadouts)
		expect.equal(#ConfigValidator.check(), 0)

		local configs = ConfigValidator.defaults()
		configs.Inventory = table.clone(configs.Inventory)
		configs.Inventory.MaxBonus = { Capacity = 0, Loadouts = InventoryConfig.MaxLoadouts }
		expect.truthy(#ConfigValidator.check(configs) > 0)
	end)

	t.test("Changed fires only when the total changes, and the client view follows", function()
		local kit = TestKit.new()
		local p = kit:join()
		local fired = {}
		kit.s.bonuses.Changed:Connect(function(player, kind)
			table.insert(fired, kind)
		end)
		kit.s.loadouts:SetBonusLoadouts(p, "Pass", 1)
		kit.s.loadouts:SetBonusLoadouts(p, "Pass", 1) -- same again: no event
		kit.s.inventory:SetBonusCapacity(p, "Pass", 0) -- nothing to remove: no event
		expect.equal(#fired, 1)
		expect.equal(fired[1], "Loadouts")
		local view = CoreRemotes.limitsView(kit.s, p)
		expect.equal(view.MaxLoadouts, kit.s.loadouts:MaxLoadouts(p))
		expect.equal(view.Capacity, kit.s.inventory:Capacity(p))
	end)
end
