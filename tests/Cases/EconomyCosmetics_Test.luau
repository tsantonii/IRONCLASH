-- Person 4: the show-only cosmetics (Config.Cosmetics), their Credits crates and the emote wheel.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(script.Parent.Parent.ProgressionTestKit)
	local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
	local expect = t.expect

	t.test("everybody has the defaults, nobody has anything else", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local state = kit.eco.Cosmetics:GetState(p)
		for id, entry in Cosmetics.List do
			expect.equal(state.Owned[id] == true, entry.Source == "Default")
		end
		expect.equal(kit.eco.Cosmetics:Look(p).KO, "KO_Classic")
		local ok, err = kit.eco.Cosmetics:Equip(p, "KO_Meteor")
		expect.falsy(ok)
		expect.equal(err, "not_owned")
		expect.equal(select(2, kit.eco.Cosmetics:Equip(p, "Emote_Wave")), "bad_item")
	end)

	t.test("the shown odds add up to 100 and match what comes out", function()
		for crateId in Cosmetics.Crates do
			local total = 0
			for _, o in Cosmetics.odds(crateId, {}, false) do
				total += o.Percent
				expect.equal(Cosmetics.List[o.Id].Source, "Crate")
			end
			expect.near(total, 100, 1e-6)
		end
		local kit = ProgressionTestKit.new({ seed = 5 })
		local p = kit:join()
		kit:give(p, "Credits", 1e6)
		local hits, rolls = 0, 600
		for _ = 1, rolls do
			kit:set(p, "Progression", function(x)
				x.Cosmetics = nil
			end)
			local got = assert(kit.eco.Cosmetics:OpenCrate(p, "KnockoutCrate"))
			if Cosmetics.List[got.Id].Rarity == "Uncommon" then
				hits += 1
			end
		end
		expect.near(hits / rolls, 0.5, 0.07)
	end)

	t.test("what the Achievement Book used to give now comes from the crates, and stays with players who have it", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local crateOf = { Emote_Shadowbox = "EmoteCrate", Emote_Bow = "EmoteCrate", KO_Confetti = "KnockoutCrate", Win_Encore = "SpotlightCrate" }
		for id, crateId in crateOf do
			local chance = 0
			for _, o in Cosmetics.odds(crateId, {}, false) do
				chance += if o.Id == id then o.Percent else 0
			end
			expect.truthy(chance > 0, id .. " can be won")
		end
		kit:set(p, "Progression", function(x)
			x.Cosmetics = { Owned = { KO_Confetti = true } }
		end)
		expect.truthy(kit.eco.Cosmetics:Equip(p, "KO_Confetti"))
	end)

	t.test("a crate costs its price, repeats give Credits back, and it can be finished", function()
		local kit = ProgressionTestKit.new({ seed = 3 })
		local p = kit:join()
		expect.equal(select(2, kit.eco.Cosmetics:OpenCrate(p, "SpotlightCrate")), "insufficient")
		kit:give(p, "Credits", 100000)
		local crate = Cosmetics.Crates.SpotlightCrate
		local all = #Cosmetics.odds("SpotlightCrate", {}, false)
		local new, repeats, inRow, opened = 0, 0, 0, 0
		while true do
			local before = kit:balance(p, "Credits")
			local got, err = kit.eco.Cosmetics:OpenCrate(p, "SpotlightCrate")
			if not got then
				expect.equal(err, "complete")
				expect.equal(kit:balance(p, "Credits"), before)
				break
			end
			opened += 1
			expect.equal(before - kit:balance(p, "Credits"), crate.Cost - got.Refund)
			expect.equal(got.Refund, if got.New then 0 else crate.Refund)
			inRow = if got.New then 0 else inRow + 1
			expect.truthy(inRow <= crate.GuaranteedNew, "too many repeats in a row")
			if got.New then
				new += 1
			else
				repeats += 1
			end
			expect.truthy(opened < 200)
		end
		expect.equal(new, all)
	end)

	t.test("what you win can be used, and shows up in the look sent to fights", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "Credits", 1000)
		local got = assert(kit.eco.Cosmetics:OpenCrate(p, "KnockoutCrate"))
		expect.truthy(kit.eco.Cosmetics:Equip(p, got.Id))
		expect.equal(kit.eco.Cosmetics:Look(p).KO, got.Id)
	end)

	t.test("pass cosmetics work while the pass is owned and are never saved or won", function()
		local kit = ProgressionTestKit.new({ configs = { Store = (function()
			local store = table.clone(require(ReplicatedStorage.Config.Store) :: any)
			store.Passes = table.clone(store.Passes)
			store.Passes.FinisherPack = table.clone(store.Passes.FinisherPack)
			store.Passes.FinisherPack.Id = 777
			return store
		end)() } })
		local p = kit:join()
		kit.passes[p.UserId] = { [777] = true }
		kit.eco.Store:RefreshPasses(p)
		expect.truthy(kit.eco.Cosmetics:Equip(p, "KO_Meteor"))
		expect.equal(kit.eco.Cosmetics:Look(p).KO, "KO_Meteor")
		kit:leave(p)
		local q = kit:join()
		kit:set(q, "Progression", function(x)
			x.Cosmetics = { Owned = { KO_Meteor = true }, Equipped = { KO = "KO_Meteor" } }
		end)
		expect.equal(kit.eco.Cosmetics:Look(q).KO, "KO_Classic")
	end)

	t.test("the emote wheel holds owned emotes, each once", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local c = kit.eco.Cosmetics
		expect.equal(select(2, c:SetWheel(p, 3, "Emote_Dab")), "not_owned")
		expect.equal(select(2, c:SetWheel(p, 3, "KO_Classic")), "bad_item")
		expect.equal(select(2, c:SetWheel(p, 99, "Emote_Wave")), "bad_item")
		expect.truthy(c:SetWheel(p, 5, "Emote_Wave"))
		local wheel = c:GetState(p).Wheel
		expect.equal(wheel[5], "Emote_Wave")
		expect.equal(wheel[1], "")
		expect.truthy(c:SetWheel(p, 5, nil))
		expect.equal(c:GetState(p).Wheel[5], "")
		kit:give(p, "Credits", 1000)
		local got = assert(c:OpenCrate(p, "EmoteCrate"))
		expect.equal(got.State.Wheel[1], got.Id) -- the first free place
	end)

	t.test("only owned emotes play, with a short pause in between", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local c = kit.eco.Cosmetics
		expect.equal(select(2, c:Emote(p, "Emote_Dab")), "not_owned")
		expect.truthy(c:Emote(p, "Emote_Wave"))
		expect.equal(select(2, c:Emote(p, "Emote_Wave")), "cooldown")
		kit:tick(3)
		expect.truthy(c:Emote(p, "Emote_Cheer"))
	end)

	t.test("cosmetics give no advantage: they carry no numbers a fight or the economy reads", function()
		local allowed = { Id = true, Kind = true, Source = true, Rarity = true, DisplayName = true, Icon = true, Description = true, Pass = true }
		for id, entry in Cosmetics.List do
			for key in entry do
				expect.truthy(allowed[key], id .. " has " .. key)
			end
		end
		local store = require(ReplicatedStorage.Config.Store) :: any
		for _, key in { "DanceFloorPack", "FinisherPack", "ShowstopperPack" } do
			expect.equal(#store.Passes[key].Modifiers, 0)
			expect.equal(store.Passes[key].CreditBonus, nil)
		end
	end)
end