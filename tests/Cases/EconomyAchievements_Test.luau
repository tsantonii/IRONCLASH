-- The Achievement Book and the show-only cosmetics (Config.Achievements, Config.Cosmetics).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ProgressionTestKit = require(script.Parent.Parent.ProgressionTestKit)
	local Achievements = require(ReplicatedStorage.Config.Achievements) :: any
	local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
	local Titles = require(ReplicatedStorage.Config.Titles) :: any
	local Validator = require(ServerScriptService.Progression.EconomyValidator) :: any
	local Root = require(ServerScriptService.Progression.ProgressionRoot) :: any
	local expect = t.expect

	local function find(state, id)
		for _, a in state.Achievements do
			if a.Id == id then
				return a
			end
		end
		return nil
	end
	local function win(extra, report)
		local o = { BattleId = "b" .. math.random(1, 1e9), Mode = "Pve", Won = true, Level = 1, Report = { KO = true, HealthLeft = 0.5, Seconds = 40, Crits = 3, Dodges = 2, Whiffs = 1 } }
		for k, v in extra or {} do
			o[k] = v
		end
		for k, v in report or {} do
			o.Report[k] = v
		end
		return o
	end

	t.test("the book's config is valid, and a broken one is refused", function()
		expect.equal(#Validator.check(Root.configs()), 0)
		local configs = Root.configs()
		configs.Achievements = { Chapters = Achievements.Chapters, Difficulties = Achievements.Difficulties, List = {
			{ Id = "A", Chapter = "Ring", Difficulty = "Easy", Metric = "Nonsense", Goal = 1, Rewards = { { Kind = "Currency", Currency = "Scrap", Amount = 1 } } },
			{ Id = "A", Chapter = "Nowhere", Difficulty = "Easy", Metric = "KoWins", Goal = 1, Rewards = { { Kind = "Cosmetic", Id = "Emote_Worm" } } },
		} }
		expect.truthy(#Validator.check(configs) >= 4)
	end)

	t.test("harder achievements pay better, and every title in the book exists once", function()
		local worth = { Easy = 0, Medium = 0, Hard = 0, Extreme = 0, Legendary = 0 }
		local titles = {}
		for _, a in Achievements.List do
			for _, r in a.Rewards do
				if r.Kind == "Currency" and r.Currency == "Cores" then
					worth[a.Difficulty] = math.max(worth[a.Difficulty], r.Amount)
				elseif r.Kind == "Unlock" then
					expect.falsy(titles[r.Id], "two achievements give " .. r.Id)
					titles[r.Id] = true
					expect.truthy(Titles[r.Id])
				end
			end
		end
		expect.truthy(worth.Hard > worth.Medium and worth.Extreme > worth.Hard and worth.Legendary > worth.Extreme)
		expect.truthy(titles.FistOfFury)
	end)

	t.test("knockouts count, the achievement is claimed once and pays everything", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local ok, err = kit.eco.Achievements:Claim(p, "KO50")
		expect.falsy(ok)
		expect.equal(err, "not_done")
		kit:set(p, "Progression", function(x)
			x.Counters = { KoWins = 49 }
		end)
		kit:tick()
		kit.eco:BattleFinished(p, win())
		kit:tick()
		expect.truthy(find(kit.eco.Achievements:GetState(p), "KO50").Have == 50)
		local credits = kit:balance(p, "Credits")
		local got = kit.eco.Achievements:Claim(p, "KO50")
		expect.truthy(got and #got.Granted == 3)
		expect.equal(kit:balance(p, "Credits") - credits, 150)
		expect.truthy(kit.eco.Milestones:EquipTitle(p, "FistOfFury"))
		expect.equal(kit.titles[p], "Mr. Fist of Fury")
		local _, again = kit.eco.Achievements:Claim(p, "KO50")
		expect.equal(again, "claimed")
		local told = false
		for _, n in kit:notices(p, "Achievement") do
			told = told or n.Id == "KO50"
		end
		expect.truthy(told)
	end)

	t.test("a fight's details count: perfect, close, fast, lost, drawn; friendly fights don't", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local function counters()
			return kit.data:GetArea(p, "Progression").Counters or {}
		end
		kit.eco:BattleFinished(p, win(nil, { HealthLeft = 0.95, Seconds = 9 }))
		kit.eco:BattleFinished(p, win(nil, { HealthLeft = 0.04 }))
		kit.eco:BattleFinished(p, win({ Won = false }, { KO = false, HealthLeft = 0 }))
		kit.eco:BattleFinished(p, win({ Won = false, Draw = true }, { KO = false }))
		local c = counters()
		expect.equal(c.PerfectWins, 1)
		expect.equal(c.CloseWins, 1)
		expect.equal(c.FastWins, 1)
		expect.equal(c.Losses, 1)
		expect.equal(c.Draws, 1)
		expect.equal(c.Crits, 12)
		kit.eco:BattleFinished(p, win({ Mode = "Challenge" }))
		expect.equal(counters().KoWins, c.KoWins)
	end)

	t.test("a found part counts once: repairing it doesn't make a new pristine find", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local component = { Uid = "x1", Condition = 99, Source = "Machine", AcquiredAt = kit.base.time }
		kit.eco.Achievements:Part(p, component)
		kit.eco.Achievements:Part(p, component)
		kit.eco.Achievements:Part(p, { Uid = "x2", Condition = 99, Source = "Machine", AcquiredAt = kit.base.time - 500 })
		kit.eco.Achievements:Part(p, { Uid = "x3", Condition = 99, Source = "Trade", AcquiredAt = kit.base.time })
		kit.eco.Achievements:Part(p, { Uid = "x4", Condition = 5, Source = "Machine", AcquiredAt = kit.base.time })
		local c = kit.data:GetArea(p, "Progression").Counters
		expect.equal(c.PristineFinds, 1)
		expect.equal(c.RustyFinds, 1)
	end)

	t.test("visiting shops, walking and playing count, and every shop is needed", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		for _, shop in Achievements.Shops do
			kit.eco.Achievements:Activity(p, { Shop = shop, Studs = 100.7, Minutes = 1, Friends = 2 })
			kit.eco.Achievements:Activity(p, { Shop = shop })
		end
		local state = kit.eco.Achievements:GetState(p)
		expect.equal(find(state, "Shops9").Have, 9)
		expect.equal(find(state, "Walk5km").Have, 900)
		expect.equal(find(state, "Play25h").Have, 9)
		expect.equal(find(state, "Friends3").Have, 2)
	end)

	t.test("a secret stays secret until it is done", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local function text()
			return find(kit.eco.Achievements:GetState(p), "Draw1")
		end
		expect.truthy(text().Hidden)
		kit.eco:BattleFinished(p, win({ Won = false, Draw = true }))
		expect.falsy(text().Hidden)
		expect.truthy(string.find(text().Description, "draw"))
	end)

	---------------------------------------------------------------- Cosmetics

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
		expect.equal(kit.data:GetArea(p, "Progression").Counters.CosmeticCrates, opened)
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

	t.test("emotes count now and then, not per button press, and only owned ones play", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local c = kit.eco.Cosmetics
		expect.equal(select(2, c:Emote(p, "Emote_Dab")), "not_owned")
		expect.truthy(c:Emote(p, "Emote_Wave"))
		expect.equal(select(2, c:Emote(p, "Emote_Wave")), "cooldown")
		kit:tick(3)
		expect.truthy(c:Emote(p, "Emote_Cheer"))
		expect.equal(kit.data:GetArea(p, "Progression").Counters.EmotesUsed, 1)
		kit:tick(20)
		expect.truthy(c:Emote(p, "Emote_Cheer"))
		expect.equal(kit.data:GetArea(p, "Progression").Counters.EmotesUsed, 2)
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