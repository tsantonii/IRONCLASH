-- The parts shop: what it sells, how often it has something great, prices and buying (2026-12-21).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local PartShop = require(ReplicatedStorage.Config.PartShop)
	local Rarities = require(ReplicatedStorage.Config.Rarities)
	local Components = require(ReplicatedStorage.Config.Components)
	local PartMath = require(ReplicatedStorage.Shared.PartMath)
	local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
	local expect = t.expect

	-- Many restocks in a row from one server.
	local function restocks(kit, n)
		local list = {}
		for i = 1, n do
			kit.time += PartShop.RestockSeconds
			list[i] = kit.s.shop:GetStock()
			if i % 200 == 0 then
				task.wait()
			end
		end
		return list
	end

	t.test("restocks every five minutes, the same for everyone, and says so once", function()
		expect.equal(PartShop.RestockSeconds, 300)
		local kit = TestKit.new()
		local first = kit.s.shop:Tick()
		expect.truthy(first)
		expect.equal(kit.s.shop:Tick(), nil)
		expect.equal(#first.Offers, #PartShop.Slots)
		expect.truthy(first.EndsAt > kit.time and first.EndsAt <= kit.time + 300)
		kit.time = first.EndsAt - 1
		expect.equal(kit.s.shop:GetStock(), first)
		kit.time += 1
		local second = kit.s.shop:Tick()
		expect.truthy(second and second.Window == first.Window + 1)
	end)

	t.test("great parts are rare but worth checking for; conditions, mutations and special parts all turn up", function()
		local kit = TestKit.new({ seed = 77 })
		local N = 3000
		local withAtLeast = { Mythic = 0, Divine = 0, Celestial = 0 }
		local mutated, special, offers, low, high = 0, 0, 0, 0, 0
		for _, stock in restocks(kit, N) do
			local best = 0
			for _, o in stock.Offers do
				local c = o.Component
				local def = Components.Definitions[c.DefinitionId]
				offers += 1
				best = math.max(best, Rarities.Tiers[c.Rarity].Order)
				mutated += if c.Mutation ~= "None" then 1 else 0
				special += if o.Special then 1 else 0
				low += if c.Condition < 40 then 1 else 0
				high += if c.Condition > 70 then 1 else 0
				assert(ComponentValidator.validate(c))
				expect.truthy(Rarities.canHave(def, c.Rarity) and not Rarities.Tiers[c.Rarity].Serialized)
				expect.equal(o.Special, (def.Contender or def.Limited or def.Season) ~= nil)
				-- Never a way to make money: selling it and the first-find reward stay below the price.
				expect.truthy(o.Price > PartMath.sellValue(c) + PartMath.discoveryReward(c.Rarity), c.Rarity .. " for " .. o.Price)
			end
			for name in withAtLeast do
				withAtLeast[name] += if best >= Rarities.Tiers[name].Order then 1 else 0
			end
		end
		local function share(n) return n / N end
		expect.truthy(share(withAtLeast.Mythic) > 0.11 and share(withAtLeast.Mythic) < 0.26, "Mythic+ " .. share(withAtLeast.Mythic))
		expect.truthy(share(withAtLeast.Divine) > 0.025 and share(withAtLeast.Divine) < 0.09, "Divine+ " .. share(withAtLeast.Divine))
		expect.truthy(share(withAtLeast.Celestial) > 0.004 and share(withAtLeast.Celestial) < 0.03, "Celestial+ " .. share(withAtLeast.Celestial))
		expect.truthy(share(special) > 0.3 and share(special) < 0.4, "special " .. share(special))
		expect.truthy(mutated / offers > 0.02 and mutated / offers < 0.5, "mutated " .. mutated / offers)
		expect.truthy(low / offers > 0.1 and high / offers > 0.1, "conditions")
	end)

	t.test("rarer, better kept and mutated parts cost more", function()
		local base = { Condition = 50, Mutation = "None", Variant = "Standard" }
		local function price(change, special)
			local c = table.clone(base)
			for k, v in change do c[k] = v end
			return PartShop.price(c, special)
		end
		local last = 0
		for _, rarity in Rarities.Order do
			if PartShop.Price[rarity] then
				expect.truthy(price({ Rarity = rarity }) > last * 1.5, rarity)
				last = price({ Rarity = rarity })
			end
		end
		local plain = price({ Rarity = "Epic" })
		expect.truthy(price({ Rarity = "Epic", Condition = 100 }) > plain and price({ Rarity = "Epic", Condition = 1 }) < plain)
		expect.truthy(price({ Rarity = "Epic", Mutation = "Molten" }) > plain)
		expect.truthy(price({ Rarity = "Epic", Mutation = "Radiant" }) > price({ Rarity = "Epic", Mutation = "Molten" }))
		expect.truthy(price({ Rarity = "Epic" }, true) > plain)
		for _, slot in PartShop.Slots do
			for rarity in slot.Weights do expect.truthy(PartShop.Price[rarity], rarity .. " has a price") end
		end
		for rarity in PartShop.Special do expect.truthy(PartShop.Price[rarity], rarity .. " has a price") end
	end)

	t.test("buying gives exactly the part on show, once per player, for its price", function()
		local kit = TestKit.new()
		local p, q = kit:join(), kit:join()
		local stock = kit.s.shop:GetStock()
		local offer = stock.Offers[1]
		local ok, err = kit.s.shop:Buy(p, stock.Window, 1)
		expect.equal(err, "insufficient")
		kit:give(p, "Credits", 1e6)
		kit:give(q, "Credits", 1e6)
		local before = kit.s.currency:Get(p, "Credits")
		local bought
		ok, bought = kit.s.shop:Buy(p, stock.Window, 1)
		expect.truthy(ok, tostring(bought))
		local reward = PartMath.discoveryReward(offer.Component.Rarity)
		expect.equal(kit.s.currency:Get(p, "Credits"), before - offer.Price + reward)
		local mine = kit.s.inventory:GetComponent(p, bought.Uid)
		expect.truthy(mine and mine.Uid ~= offer.Component.Uid)
		for _, key in { "DefinitionId", "Rarity", "Condition", "Mutation", "Variant", "Quality" } do
			expect.equal(mine[key], offer.Component[key])
		end
		for stat, value in offer.Component.Stats do expect.equal(mine.Stats[stat], value) end
		ok, err = kit.s.shop:Buy(p, stock.Window, 1)
		expect.equal(err, "bought")
		expect.truthy(kit.s.shop:GetBought(p)["1"])
		local other
		ok, other = kit.s.shop:Buy(q, stock.Window, 1) -- someone else can still have one
		expect.truthy(ok and other.Uid ~= bought.Uid)
		ok, err = kit.s.shop:Buy(p, stock.Window, 99)
		expect.equal(err, "bad_offer")
		kit.time = stock.EndsAt
		ok, err = kit.s.shop:Buy(p, stock.Window, 2)
		expect.equal(err, "restocked")
		expect.equal(next(kit.s.shop:GetBought(p)), nil)
	end)

	t.test("a full inventory costs nothing", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit:give(p, "Credits", 1e6)
		for _ = 1, kit.s.inventory:Capacity(p) do kit:grant(p) end
		local before = kit.s.currency:Get(p, "Credits")
		local stock = kit.s.shop:GetStock()
		local ok, err = kit.s.shop:Buy(p, stock.Window, 1)
		expect.falsy(ok)
		expect.equal(err, "full")
		expect.equal(kit.s.currency:Get(p, "Credits"), before)
	end)

	t.test("Dealer's Day makes rare stock more likely", function()
		local function great(boost)
			local kit = TestKit.new({ seed = 5 })
			if boost then
				kit.s.events:Set("test", { Kind = "ShopLuck", Mode = "Multiply", Value = 3, ExpiresAt = kit.time + 1e9, Label = "Dealer's Day" })
			end
			local n = 0
			for _, stock in restocks(kit, 600) do
				for _, o in stock.Offers do n += if Rarities.Tiers[o.Component.Rarity].Order >= Rarities.Tiers.Exotic.Order then 1 else 0 end
			end
			return n
		end
		expect.truthy(great(true) > great(false) * 1.6)
	end)
end
