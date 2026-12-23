-- Person 4: game passes and developer product receipts, with Roblox faked.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Store = require(ReplicatedStorage.Config.Store)
	local expect = t.expect

	-- The shipped store with ids, as if every item existed on Roblox: passes 101.., products 201..
	local function storeConfig()
		local config = TestKit.deepCopy(Store)
		for _, pass in config.Passes do
			pass.Id = 100 + pass.Order
		end
		for _, product in config.Products do
			product.Id = 200 + product.Order
		end
		return config
	end
	local function setup(opts)
		opts = opts or {}
		opts.configs = { Store = storeConfig() }
		return ProgressionTestKit.new(opts)
	end
	local function receipt(p, productId, purchaseId)
		return { PlayerId = p.UserId, ProductId = productId, PurchaseId = purchaseId or "buy1" }
	end
	local function own(kit, p, passId)
		kit.passes[p.UserId] = kit.passes[p.UserId] or {}
		kit.passes[p.UserId][passId] = true
		kit.eco.Store:RefreshPasses(p)
	end
	local saves = { saveNow = function()
		return true
	end }

	-- Receipts

	t.test("a receipt grants the product once and is confirmed when the save succeeds", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), true)
		expect.equal(kit:balance(p, "Cores"), 20)
		expect.equal(#kit:notices(p, "Purchase"), 1)
	end)

	t.test("the same receipt again never pays twice", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		for _ = 1, 5 do
			expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), true)
		end
		expect.equal(kit:balance(p, "Cores"), 20)
		kit.eco.Store:OnReceipt(receipt(p, 201, "buy2"))
		expect.equal(kit:balance(p, "Cores"), 40)
	end)

	t.test("a failed save is not confirmed, and the retry confirms without paying again", function()
		local working = false
		local kit = setup({ saveNow = function()
			assert(working, "DataStore down")
			return true
		end })
		local p = kit:join()
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), false)
		working = true
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), true)
		expect.equal(kit:balance(p, "Cores"), 20)
	end)

	t.test("without a save call, a receipt is confirmed once it is in loaded data", function()
		local kit = setup()
		local p = kit:join()
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), false)
		expect.equal(kit:balance(p, "Cores"), 20)
		kit.eco:PlayerLoaded(p) -- a second "loaded" in the same visit proves nothing
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), false)
		kit.eco:Forget(p)
		kit.eco:PlayerLoaded(p) -- the next visit, with the receipt in the saved data
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), true)
		expect.equal(kit:balance(p, "Cores"), 20)
	end)

	t.test("receipts for absent players and unknown products wait", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		expect.equal(kit.eco.Store:OnReceipt({ PlayerId = 1, ProductId = 201, PurchaseId = "x" }), false)
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 999)), false)
		kit:leave(p)
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 201)), false)
	end)

	t.test("a boost that wouldn't fit waits instead of being cut short", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		kit.s.boosts:AddTimed(p, "ShopLuck", "Luck", 1, 86400, "Test")
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 204)), false)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Product", "LuckBoost")), "boost_full")
		kit.base.time += 1800
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 204)), true)
	end)

	t.test("bought inventory space adds up, never pays twice and is back on the next visit", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		local before = kit.core.capacity(p)
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 206)), true)
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 206)), true) -- the same receipt again
		expect.equal(kit.core.capacity(p), before + 50)
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 206, "buy2")), true)
		expect.equal(kit.core.capacity(p), before + 100)
		expect.equal(kit.data:GetArea(p, "Entitlements").InventorySpace, 100)
		-- They leave (Core forgets live bonuses) and come back.
		kit.s.bonuses:Forget(p)
		kit.eco:Forget(p)
		expect.equal(kit.core.capacity(p), before)
		kit.eco:PlayerLoaded(p)
		expect.equal(kit.core.capacity(p), before + 100)
	end)

	t.test("inventory space isn't sold past the limit", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		local limit = require(ReplicatedStorage.Config.Inventory).MaxBonus.Capacity
		kit:set(p, "Entitlements", function(e)
			e.InventorySpace = limit - 50
		end)
		expect.truthy(kit.eco.Store:Buy(p, "Product", "InventorySpace"))
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 206)), true)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Product", "InventorySpace")), "space_full")
		expect.equal(kit.eco.Store:OnReceipt(receipt(p, 206, "buy2")), false)
	end)

	-- Passes

	t.test("products aren't sold while Core can't save on demand", function()
		local kit = setup()
		local p = kit:join()
		expect.equal(#kit.eco.Store:GetStore(p).Products, 0)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Product", "CoresSmall")), "not_for_sale")
	end)

	t.test("asking to buy only opens Roblox's window; it grants nothing", function()
		local kit = setup(table.clone(saves))
		local p = kit:join()
		expect.truthy(kit.eco.Store:Buy(p, "Pass", "DoubleScrap"))
		expect.truthy(kit.eco.Store:Buy(p, "Product", "CoresSmall"))
		expect.equal(#kit.prompts, 2)
		expect.falsy(kit.eco.Store:HasPass(p, "DoubleScrap"))
		expect.equal(kit:balance(p, "Cores"), 0)
	end)

	t.test("2x Luck and 2x Scrap double exactly what they say", function()
		local kit = setup()
		local p = kit:join()
		local luck, scrap = kit.core.luck(p), kit.s.modifiers:GetClick(p).Multiplier
		own(kit, p, 101)
		own(kit, p, 102)
		expect.near(kit.core.luck(p), luck * 2)
		expect.near(kit.s.modifiers:GetClick(p).Multiplier, scrap * 2)
	end)

	t.test("a pass that ends takes its benefits with it", function()
		local kit = setup()
		local p = kit:join()
		own(kit, p, 105)
		expect.truthy(kit.eco.Machines:SetProduction(p, "ScrapHeap"))
		kit.passes[p.UserId] = {}
		kit.eco.Store:RefreshPasses(p)
		expect.falsy(kit.eco.Store:UnlocksProduction(p))
		kit:tick(21)
		expect.equal(kit:notices(p, "ProductionStopped")[1].Reason, "production_locked")
	end)

	t.test("when Roblox doesn't answer, the last known answer stays and unknown means no", function()
		local kit = setup()
		local p, q = kit:join(), kit:join()
		own(kit, p, 102)
		kit.marketDown = true
		kit.eco.Store:RefreshPasses(p)
		kit.eco.Store:RefreshPasses(q)
		expect.truthy(kit.eco.Store:HasPass(p, "DoubleScrap"))
		expect.falsy(kit.eco.Store:HasPass(q, "DoubleScrap"))
	end)

	t.test("no pass speeds production past the limit", function()
		local kit = setup()
		local p = kit:join()
		own(kit, p, 106)
		kit:set(p, "Upgrades", function(u)
			u.MachineEfficiency = 20
		end)
		expect.truthy(kit.eco.Machines:ProductionSeconds(p) >= 3)
	end)

	t.test("the VIP title needs the pass", function()
		local kit = setup()
		local p = kit:join()
		expect.falsy(kit.eco.Milestones:EquipTitle(p, "Vip"))
		own(kit, p, 103)
		expect.truthy(kit.eco.Milestones:EquipTitle(p, "Vip"))
		kit.passes[p.UserId] = {}
		kit.eco.Store:RefreshPasses(p)
		expect.equal(kit.titles[p], nil)
	end)

	t.test("an owned pass can't be bought again", function()
		local kit = setup()
		local p = kit:join()
		own(kit, p, 101)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Pass", "DoubleLuck")), "owned")
	end)

	-- Shop

	t.test("items without a Roblox id are hidden and can't be bought", function()
		local config = storeConfig()
		config.Passes.DoubleLuck.Id = 0
		config.Products.LuckBoost.Id = 0
		local kit = ProgressionTestKit.new({ configs = { Store = config }, saveNow = function()
			return true
		end })
		local p = kit:join()
		local shop = kit.eco.Store:GetStore(p)
		for _, item in shop.Passes do
			expect.truthy(item.Key ~= "DoubleLuck")
		end
		for _, item in shop.Products do
			expect.truthy(item.Key ~= "LuckBoost")
		end
		local passes, products = 0, 0
		for _ in Store.Passes do
			passes += 1
		end
		for _ in Store.Products do
			products += 1
		end
		expect.equal(#shop.Passes, passes - 1)
		expect.equal(#shop.Products, products - 1)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Pass", "DoubleLuck")), "not_for_sale")
		expect.equal(select(2, kit.eco.Store:Buy(p, "Product", "LuckBoost")), "not_for_sale")
	end)

	t.test("the shipped store: 2x Luck stays off sale, every other item has a Roblox id", function()
		expect.equal(Store.Passes.DoubleLuck.Id, 0)
		for kind, items in { Passes = Store.Passes, Products = Store.Products } do
			for key, item in items do
				-- The show-only packs are hidden until their pass is created and its id pasted.
				-- Inventory space waits for its product too: the Robots screen says "coming soon" until then.
				if key ~= "DoubleLuck" and key ~= "InventorySpace" and item.Cosmetics == nil then
					if not (type(item.Id) == "number" and item.Id > 0) then
						error(`{kind}.{key} has no Roblox id`)
					end
				end
			end
		end
	end)

	t.test("luck items are never offered where paid random items are restricted", function()
		local kit = setup({ saveNow = saves.saveNow, getPolicy = function()
			return { ArePaidRandomItemsRestricted = true, IsPaidItemTradingAllowed = false }
		end })
		local p = kit:join()
		local shop = kit.eco.Store:GetStore(p)
		for _, item in shop.Passes do
			expect.truthy(item.Key ~= "DoubleLuck")
		end
		for _, item in shop.Products do
			expect.truthy(item.Key ~= "LuckBoost")
		end
		expect.truthy(#shop.Products > 0)
		expect.equal(select(2, kit.eco.Store:Buy(p, "Pass", "DoubleLuck")), "restricted")
	end)

	t.test("unknown items and kinds are refused", function()
		local kit = setup()
		local p = kit:join()
		expect.equal(select(2, kit.eco.Store:Buy(p, "Pass", "Nope")), "bad_item")
		expect.equal(select(2, kit.eco.Store:Buy(p, "Nope", "DoubleLuck")), "bad_item")
	end)
end
