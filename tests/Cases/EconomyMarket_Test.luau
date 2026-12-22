-- Person 4: the player market across servers (MarketService), with the shared store faked in memory.
-- "Crash" puts a player's data back to their last SaveNow, as a new server would load it.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Market = require(ReplicatedStorage.Config.Market)
	local expect = t.expect

	local AREAS = { "Inventory", "Currencies", "Progression", "Collection", "Stats" }

	local function setup(opts)
		opts = opts or {}
		local saves = { ok = true, snap = {} }
		local kit
		kit = ProgressionTestKit.new({
			configs = { Market = ProgressionTestKit.with(Market, opts.market or { Requires = {} }) },
			getPolicy = opts.getPolicy,
			saveNow = function(p)
				if not saves.ok then
					return false
				end
				local snap = {}
				for _, area in AREAS do
					snap[area] = TestKit.deepCopy(kit.data:GetArea(p, area))
				end
				saves.snap[p] = snap
				return true
			end,
		})
		return kit, saves
	end

	local function crash(kit, saves, p)
		for area, value in saves.snap[p] do
			kit.data:Update(p, area, function()
				return TestKit.deepCopy(value)
			end)
		end
	end

	-- How many places hold this part: inventories and listed parts in sellers' own data.
	local function copies(kit, uid, players)
		local n = 0
		for _, p in players do
			if kit.core.component(p, uid) then
				n += 1
			end
			local progression = kit.data:GetArea(p, "Progression")
			for id, l in (progression.Market and progression.Market.Listings) or {} do
				-- A sold listing waiting for its payout can never come back: it isn't a copy.
				local record = kit.marketRecords[id]
				if l.Part.Uid == uid and not (record and record.State == "Sold") then
					n += 1
				end
			end
		end
		return n
	end

	local function seller(kit)
		local p = kit:join()
		local part = kit.base:grant(p)
		return p, part.Uid
	end

	local function buyer(kit, cores)
		local p = kit:join()
		kit:give(p, "Cores", cores or 1000)
		return p
	end

	local function listed(kit, p)
		local progression = kit.data:GetArea(p, "Progression")
		return (progression.Market and progression.Market.Listings) or {}
	end

	t.test("listing takes the part out, stores it and every buyer can see it", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing, err = kit.eco.Market:List(s, uid, 100)
		expect.truthy(listing, err)
		expect.equal(listing.Payout, 90)
		expect.equal(kit.core.component(s, uid), nil)
		expect.equal(listed(kit, s)[listing.Id].Part.Uid, uid)
		expect.equal(kit.marketRecords[listing.Id].State, "Open")
		local b = buyer(kit)
		local view = kit.eco.Market:Browse(b)
		expect.equal(#view.Listings, 1)
		expect.equal(view.Listings[1].Part.Uid, uid)
		expect.equal(view.Listings[1].Price, 100)
		expect.equal(#kit.eco.Market:Browse(s).Listings, 0) -- your own listings aren't offered to you
	end)

	t.test("a sale: the buyer pays and gets the part, the seller is paid minus the fee", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 250)
		local part, err = kit.eco.Market:Buy(b, listing.Id, 100)
		expect.truthy(part, err)
		expect.equal(kit:balance(b, "Cores"), 150)
		local got = kit.core.component(b, uid)
		expect.equal(got.Source, "Trade")
		expect.equal(got.SourceId, tostring(s.UserId))
		expect.equal(copies(kit, uid, { s, b }), 1)
		expect.equal(kit.marketRecords[listing.Id].State, "Sold")
		expect.equal(kit.marketIndex[listing.Id], nil)

		kit.eco.Market:Settle(s)
		expect.equal(kit:balance(s, "Cores"), 90)
		expect.equal(next(listed(kit, s)), nil)
		expect.equal(#kit:notices(s, "MarketSold"), 1)
		kit.eco.Market:Settle(s) -- paid once only
		expect.equal(kit:balance(s, "Cores"), 90)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("a bought part adds no collection entry and can't be listed again during the hold", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 10)
		local b = buyer(kit)
		local before = kit.data:GetArea(b, "Collection").Discovered.Shell_Mk1
		kit.eco.Market:Buy(b, listing.Id, 10)
		expect.equal(kit.data:GetArea(b, "Collection").Discovered.Shell_Mk1, before)
		expect.equal(select(2, kit.eco.Market:List(b, uid, 50)), "held")
		kit.base.time += Market.HoldSeconds + 1
		expect.truthy(kit.eco.Market:List(b, uid, 50))
	end)

	t.test("cancelling brings the part back, and a cancelled listing can't be bought", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		expect.equal(kit.eco.Market:Cancel(s, listing.Id), true)
		expect.truthy(kit.core.component(s, uid))
		expect.equal(next(listed(kit, s)), nil)
		local b = buyer(kit, 500)
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "sold_out")
		expect.equal(kit:balance(b, "Cores"), 500)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("buy and cancel at once: whoever changes the record first wins, nothing is copied", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit)
		kit.eco.Market:Buy(b, listing.Id, 100)
		local ok, err = kit.eco.Market:Cancel(s, listing.Id)
		expect.equal(ok, false)
		expect.equal(err, "sold")
		expect.equal(kit.core.component(s, uid), nil)
		expect.equal(kit:balance(s, "Cores"), 90) -- paid instead
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("two buyers: only the first gets it, the second keeps their Cores", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b1, b2 = buyer(kit, 300), buyer(kit, 300)
		expect.truthy(kit.eco.Market:Buy(b1, listing.Id, 100))
		expect.equal(select(2, kit.eco.Market:Buy(b2, listing.Id, 100)), "sold_out")
		expect.equal(kit:balance(b2, "Cores"), 300)
		expect.equal(copies(kit, uid, { s, b1, b2 }), 1)
	end)

	t.test("the answer to a purchase is lost: Cores are held, then the part is delivered once", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 300)
		kit.marketFail.afterWrite = true
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "pending")
		kit.marketFail.afterWrite = false
		expect.equal(kit:balance(b, "Cores"), 200)
		expect.equal(kit.core.component(b, uid), nil)
		kit.eco.Market:Settle(b)
		expect.truthy(kit.core.component(b, uid))
		kit.eco.Market:Settle(b)
		expect.equal(kit:balance(b, "Cores"), 200)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("the store is down when buying: the Cores come back once it's clear nothing was bought", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 300)
		kit.marketFail.update = true
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "pending")
		kit.marketFail.update = false
		kit.eco.Market:Settle(b)
		expect.equal(kit:balance(b, "Cores"), 200) -- too early to say
		kit.base.time += Market.SettleAfterSeconds
		kit.eco.Market:Settle(b)
		expect.equal(kit:balance(b, "Cores"), 300)
		expect.equal(kit.marketRecords[listing.Id].State, "Open") -- still for sale
	end)

	t.test("buyer's server dies after paying, before claiming: refunded on the next server", function()
		local kit, saves = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 300)
		saves.snap[b] = nil
		kit.marketFail.update = true -- claim never arrives
		kit.eco.Market:Buy(b, listing.Id, 100)
		kit.marketFail.update = false
		crash(kit, saves, b) -- last save: Cores taken, purchase pending
		expect.equal(kit:balance(b, "Cores"), 200)
		kit.base.time += Market.SettleAfterSeconds
		kit.eco.Market:Settle(b)
		expect.equal(kit:balance(b, "Cores"), 300)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("buyer's server dies after claiming, before the part is stored: delivered on the next server", function()
		local kit, saves = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 300)
		kit.marketFail.afterWrite = true -- claimed, the server never hears back
		kit.eco.Market:Buy(b, listing.Id, 100)
		kit.marketFail.afterWrite = false
		crash(kit, saves, b)
		expect.equal(kit.core.component(b, uid), nil)
		kit.eco.Market:Settle(b)
		expect.truthy(kit.core.component(b, uid))
		expect.equal(kit:balance(b, "Cores"), 200)
		kit.eco.Market:Settle(s)
		expect.equal(kit:balance(s, "Cores"), 90)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("buyer's server dies after the part is stored: no second delivery", function()
		local kit, saves = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit, 300)
		kit.eco.Market:Buy(b, listing.Id, 100)
		crash(kit, saves, b)
		kit.eco.Market:Settle(b)
		expect.equal(kit:balance(b, "Cores"), 200)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("seller's server dies after listing: the part stays listed, not back in the inventory", function()
		local kit, saves = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		crash(kit, saves, s)
		expect.equal(kit.core.component(s, uid), nil)
		expect.truthy(listed(kit, s)[listing.Id])
		local b = buyer(kit)
		expect.truthy(kit.eco.Market:Buy(b, listing.Id, 100))
		kit.eco.Market:Settle(s)
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("listing isn't saved: nothing is offered and the part comes back", function()
		local kit, saves = setup()
		local s, uid = seller(kit)
		saves.ok = false
		expect.equal(select(2, kit.eco.Market:List(s, uid, 100)), "save_failed")
		expect.truthy(kit.core.component(s, uid))
		expect.equal(next(kit.marketRecords), nil)
	end)

	t.test("the answer to a listing is lost: it is closed and the part comes back", function()
		local kit = setup()
		local s, uid = seller(kit)
		kit.marketFail.afterWrite = true
		expect.equal(select(2, kit.eco.Market:List(s, uid, 100)), "unavailable")
		kit.marketFail.afterWrite = false
		expect.truthy(kit.core.component(s, uid))
		local id = next(kit.marketRecords)
		expect.equal(kit.marketRecords[id].State, "Cancelled")
		local b = buyer(kit)
		expect.equal(select(2, kit.eco.Market:Buy(b, id, 100)), "sold_out")
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("the store is down when listing: the part waits listed, then comes back and can't be sold", function()
		local kit = setup()
		local s, uid = seller(kit)
		kit.marketFail.update = true
		expect.equal(select(2, kit.eco.Market:List(s, uid, 100)), "unavailable")
		kit.marketFail.update = false
		expect.equal(kit.core.component(s, uid), nil) -- nobody knows yet whether it was listed
		kit.base.time += Market.SettleAfterSeconds
		kit.eco.Market:Settle(s)
		expect.truthy(kit.core.component(s, uid))
		local id = next(kit.marketRecords)
		expect.equal(kit.marketRecords[id].State, "Cancelled") -- a late write can't list it now
	end)

	t.test("unsold listings go back to the seller when they expire", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		kit.base.time += Market.ListingSeconds
		local b = buyer(kit)
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "sold_out")
		kit.eco.Market:Settle(s)
		expect.truthy(kit.core.component(s, uid))
		expect.equal(kit.marketRecords[listing.Id].State, "Cancelled")
		expect.equal(#kit:notices(s, "MarketReturned"), 1)
	end)

	t.test("a full inventory: can't buy, and a returned part waits until there's room", function()
		local kit = setup()
		local s, uid = seller(kit)
		local listing = kit.eco.Market:List(s, uid, 100)
		local b = buyer(kit)
		while kit.core.count(b) < kit.core.capacity(b) do
			kit.base:grant(b)
		end
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "full")
		expect.equal(kit:balance(b, "Cores"), 1000)

		while kit.core.count(s) < kit.core.capacity(s) do
			kit.base:grant(s)
		end
		expect.equal(select(2, kit.eco.Market:Cancel(s, listing.Id)), "full")
		expect.equal(listed(kit, s)[listing.Id].State, "Returning")
		local spare = next(kit.core.components(s))
		kit.s.inventory:RemoveComponent(s, spare, "Test")
		kit.eco.Market:Settle(s)
		expect.truthy(kit.core.component(s, uid))
		expect.equal(copies(kit, uid, { s, b }), 1)
	end)

	t.test("a part on a robot can be listed and comes off every robot; a locked one stays put", function()
		local kit = setup()
		local s, uid = seller(kit)
		local loadouts = kit.base.s.loadouts
		expect.truthy(loadouts:Equip(s, 1, uid))
		kit.base.s.inventory:SetLocked(s, uid, true)
		expect.equal(select(2, kit.eco.Market:List(s, uid, 100)), "locked")
		expect.truthy(loadouts:IsEquipped(s, uid)) -- refused: nothing changed
		kit.base.s.inventory:SetLocked(s, uid, false)
		local listing, err = kit.eco.Market:List(s, uid, 100)
		expect.truthy(listing, err)
		expect.equal(loadouts:IsEquipped(s, uid), false)
		expect.equal(kit.core.component(s, uid), nil)
		expect.truthy(kit.eco.Market:Cancel(s, listing.Id))
		expect.truthy(kit.core.component(s, uid)); expect.equal(loadouts:IsEquipped(s, uid), false)
	end)

	t.test("rules: price, limits, locked parts, stale price, not enough Cores, own listing", function()
		local kit = setup({ market = { Requires = {}, MaxListings = 1 } })
		local s, uid = seller(kit)
		expect.equal(select(2, kit.eco.Market:List(s, uid, 0)), "bad_price")
		expect.equal(select(2, kit.eco.Market:List(s, uid, 2.5)), "bad_request")
		expect.equal(select(2, kit.eco.Market:List(s, "nope", 10)), "not_owned")
		kit.s.inventory:SetLocked(s, uid, true)
		expect.equal(select(2, kit.eco.Market:List(s, uid, 10)), "locked")
		kit.s.inventory:SetLocked(s, uid, false)
		local listing = kit.eco.Market:List(s, uid, 100)
		local other = kit.base:grant(s)
		expect.equal(select(2, kit.eco.Market:List(s, other.Uid, 10)), "too_many")
		expect.equal(select(2, kit.eco.Market:Buy(s, listing.Id, 100)), "own_listing")
		local b = buyer(kit, 50)
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 99)), "stale")
		expect.equal(select(2, kit.eco.Market:Buy(b, listing.Id, 100)), "insufficient")
		expect.equal(kit:balance(b, "Cores"), 50)
		expect.equal(next((kit.data:GetArea(b, "Progression").Market or { Pending = {} }).Pending), nil)
	end)

	t.test("closed where paid item trading isn't allowed, for new accounts and without a store", function()
		local kit = setup({ getPolicy = function()
			return { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = false }
		end })
		local s, uid = seller(kit)
		expect.equal(select(2, kit.eco.Market:List(s, uid, 10)), "restricted")
		expect.equal(select(2, kit.eco.Market:Browse(s)), "restricted")

		local kit2 = setup({ market = Market })
		local s2, uid2 = seller(kit2)
		expect.equal(select(2, kit2.eco.Market:List(s2, uid2, 10)), "locked_feature") -- needs 25 machines

		local kit3 = ProgressionTestKit.new({ noMarket = true, saveNow = function()
			return true
		end })
		local s3 = kit3:join()
		expect.equal(kit3.eco.Market:IsOpen(), false)
		expect.equal(select(2, kit3.eco.Market:Browse(s3)), "unavailable")
	end)

	t.test("browse filters by rarity and sorts cheapest first", function()
		local kit = setup()
		local s = kit:join()
		for i, price in { 30, 10, 20 } do
			local part = kit.base:grant(s, "Shell_Mk1", if i == 3 then "Uncommon" else "Common")
			kit.eco.Market:List(s, part.Uid, price)
		end
		local b = buyer(kit)
		local view = kit.eco.Market:Browse(b)
		expect.equal(view.Listings[1].Price, 10)
		expect.equal(view.Listings[3].Price, 30)
		local uncommon = kit.eco.Market:Browse(b, { Rarity = "Uncommon" })
		expect.equal(#uncommon.Listings, 1)
		expect.equal(uncommon.Listings[1].Price, 20)
		expect.equal(#kit.eco.Market:GetMine(s).Listings, 3)
	end)

	-- Core: InventoryService.TakeOut / PutBack (contracts 15.8)

	t.test("TakeOut/PutBack: same checks as a transfer, and an exact part comes back", function()
		local kit = setup()
		local p = kit:join()
		local part = kit.base:grant(p)
		local ok, copy = kit.s.inventory:TakeOut(p, part.Uid, "Test")
		expect.truthy(ok)
		expect.equal(kit.core.component(p, part.Uid), nil)
		expect.equal(copy.Uid, part.Uid)
		expect.equal(copy.Level, part.Level)
		expect.equal(select(2, kit.s.inventory:TakeOut(p, part.Uid, "Test")), "not_owned")
		expect.truthy(kit.s.inventory:PutBack(p, copy, "Test"))
		local back = kit.core.component(p, part.Uid)
		expect.equal(back.Source, part.Source)
		expect.deepEqual(back.Stats, part.Stats)
		expect.equal(select(2, kit.s.inventory:PutBack(p, copy, "Test")), "duplicate_uid")
		expect.equal(select(2, kit.s.inventory:PutBack(p, { Uid = "x" }, "Test")), "invalid")
	end)

	t.test("TakeOut refuses paid random parts unless allowed", function()
		local kit = setup()
		local p = kit:join()
		local part = kit.base:grant(p)
		kit:set(p, "Inventory", function(inv)
			inv.Components[part.Uid].PaidRandom = true
		end)
		expect.equal(select(2, kit.s.inventory:TakeOut(p, part.Uid, "Test")), "paid_item")
		expect.truthy(kit.s.inventory:TakeOut(p, part.Uid, "Test", { AllowPaidRandom = true }))
	end)
end
