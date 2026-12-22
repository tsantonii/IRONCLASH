-- The Market's filters and sorting (UI/Lib/PartFilter): pure logic.
return function(t)
	local UI = game:GetService("StarterPlayer").StarterPlayerScripts:WaitForChild("IRONCLASH").UI
	local PartFilter = require(UI.Lib.PartFilter)
	local expect = t.expect

	local function entry(uid, id, slot, rarity, extra)
		local item = { Uid = uid, DefinitionId = id, DisplayName = id, Slot = slot, Rarity = rarity, Stats = {}, Mutation = "None", Variant = "Standard", Locked = false, AcquiredAt = 0, Condition = 50, Level = 0 }
		local e = { Item = item }
		for k, v in extra or {} do
			if item[k] ~= nil or k == "Tag" or k == "Serial" then item[k] = v else e[k] = v end
		end
		return e
	end
	local LIST = {
		entry("a", "Shell_Mk1", "Shell", "Common", { Price = 50, ExpiresAt = 300, Level = 5, Condition = 90 }),
		entry("b", "Systems_Omega", "Systems", "Mythic", { Price = 900, ExpiresAt = 100, Mutation = "Golden", Condition = 30, SellerName = "Rusty" }),
		entry("c", "Wiring_Ivy", "Wiring", "Rare", { Price = 10, ExpiresAt = 200, Tag = "Spring 2026", Locked = true }),
		entry("d", "Systems_Mk1", "Systems", "Rare", { Price = 70, ExpiresAt = 400, Robots = { "Robot 1" } }),
	}
	local function ids(change, sort)
		local state = PartFilter.new(sort or "Cheapest")
		for k, v in change or {} do state[k] = v end
		local out = {}
		for _, e in PartFilter.apply(LIST, state) do table.insert(out, e.Item.Uid) end
		return table.concat(out)
	end

	t.test("sorts by price, time, rarity, level and condition", function()
		expect.equal(ids(nil, "Cheapest"), "cadb"); expect.equal(ids(nil, "Priciest"), "bdac")
		expect.equal(ids(nil, "Ending"), "bcad"); expect.equal(ids(nil, "Newest"), "dacb")
		expect.equal(string.sub(ids(nil, "Rarest"), 1, 1), "b"); expect.equal(string.sub(ids(nil, "Level"), 1, 1), "a")
		expect.equal(string.sub(ids(nil, "Condition"), 1, 1), "a")
	end)
	t.test("each filter narrows the list, and they combine", function()
		expect.equal(ids({ Slot = "Systems" }), "db")
		expect.equal(ids({ Rarities = { Rare = true, Mythic = true } }), "cdb")
		expect.equal(ids({ MinPrice = 50, MaxPrice = 100 }), "ad")
		expect.equal(ids({ MinLevel = 1 }), "a"); expect.equal(ids({ MinCondition = 60 }), "a")
		expect.equal(ids({ Finish = "Mutated" }), "b"); expect.equal(ids({ Finish = "Tagged" }), "c"); expect.equal(ids({ Finish = "Plain" }), "cad")
		expect.equal(ids({ Status = "Locked" }), "c"); expect.equal(ids({ Status = "Robot" }), "d"); expect.equal(ids({ Status = "Free" }), "ab")
		expect.equal(ids({ Slot = "Systems", Rarities = { Rare = true } }), "d")
	end)
	t.test("search finds names, abilities and sellers, in any word order", function()
		expect.equal(ids({ Search = "omega" }), "b"); expect.equal(ids({ Search = "titan punch" }), "d")
		expect.equal(ids({ Search = "RUSTY mythic" }), "b"); expect.equal(ids({ Search = "%" }), "")
	end)
	t.test("clearing turns everything off but keeps the sort", function()
		local state = PartFilter.new("Rarest")
		state.Slot, state.Search, state.MinPrice, state.Rarities.Rare = "Shell", "x", 5, true
		expect.equal(PartFilter.active(state), 4)
		PartFilter.clear(state)
		expect.equal(PartFilter.active(state), 0); expect.equal(state.Sort, "Rarest"); expect.equal(#PartFilter.apply(LIST, state), 4)
	end)
end
