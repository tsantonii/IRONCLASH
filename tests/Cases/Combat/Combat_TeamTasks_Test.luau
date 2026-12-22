-- Person 1's team tasks for combat: re-keying robots when a preset is deleted, the tutorial fight,
-- the battle feed for TVs and billboards, and rings.
return function(t)
	local expect = t.expect
	local CombatConfig = require(game:GetService("ReplicatedStorage").Config.CombatConfig)
	local BattleFeed = require(game:GetService("ReplicatedStorage").Shared.Combat.BattleFeed)

	local function kit()
		local p = script.Parent
		while p do
			local k = p:FindFirstChild("CombatTestKit")
			if k then return require(k) end
			p = p.Parent
		end
		error("CombatTestKit not found")
	end
	local K = kit()

	local function threePresets(k, p)
		local parts = K.parts()
		k.loadouts[p.UserId].List = { parts, K.parts(), K.parts() }
		for i, name in { "One", "Two", "Three" } do
			k.clock += 120 -- renames are limited to one a minute
			assert(k.robots:Rename(p, i, name))
		end
		assert(k.robots:SetStyle(p, 3, "Heavyweight"))
	end

	---------------------------------------------------------------- Deleted presets

	t.test("deleting a middle preset moves the robots above it down", function()
		local k = K.new(); local p = k:player()
		threePresets(k, p)
		assert(k.robots:OnLoadoutDeleted(p, 2))
		local robots = k.data[p.UserId].Robots.Robots
		expect.equal(robots["1"].Name, "One")
		expect.equal(robots["2"].Name, "Three"); expect.equal(robots["2"].Style, "Heavyweight")
		expect.equal(robots["3"], nil)
	end)
	t.test("deleting the last or first preset keeps the rest right", function()
		local k = K.new(); local p = k:player()
		threePresets(k, p)
		assert(k.robots:OnLoadoutDeleted(p, 3))
		local robots = k.data[p.UserId].Robots.Robots
		expect.equal(robots["1"].Name, "One"); expect.equal(robots["2"].Name, "Two"); expect.equal(robots["3"], nil)
		assert(k.robots:OnLoadoutDeleted(p, 1))
		robots = k.data[p.UserId].Robots.Robots
		expect.equal(robots["1"].Name, "Two"); expect.equal(robots["2"], nil)
	end)
	t.test("a bad deleted index changes nothing", function()
		local k = K.new(); local p = k:player()
		threePresets(k, p)
		for _, bad in { 0, -1, 1.5, "2", nil } do
			local ok, err = k.robots:OnLoadoutDeleted(p, bad :: any)
			expect.equal(ok, nil); expect.equal(err, "InvalidIndex")
		end
		expect.equal(k.data[p.UserId].Robots.Robots["2"].Name, "Two")
	end)

	---------------------------------------------------------------- Tutorial fight

	t.test("the tutorial fight is won, about 20 seconds, private, and records nothing", function()
		local k = K.new(); local p = k:player()
		local battle = assert(k.battles:StartTutorial(p))
		expect.equal(battle.Mode, "Tutorial"); expect.equal(battle.Winner, "A"); expect.equal(battle.Private, true)
		local T = CombatConfig.Tutorial
		local d = battle.Games[1].Duration
		expect.truthy(d >= T.MinSeconds - 6 and d <= T.MaxSeconds + 6)
		expect.equal(#k.broadcasts, 0) -- private: never on the TVs
		local before = table.clone(k.data[p.UserId].Robots.Pve or {})
		k:finishAll()
		local summary = k:sentTo(p, "Combat_BattleFinished")[1]
		expect.equal(summary.Tutorial, true); expect.equal(summary.Winner, "A")
		expect.equal((k.data[p.UserId].Robots.Pve or {}).Cleared, before.Cleared)
		expect.equal(k.finished[1].outcome.Mode, "Tutorial")
	end)
	t.test("the tutorial fight works with an unfinished robot", function()
		local k = K.new(); local p = k:player()
		local list = k.loadouts[p.UserId].List[1]
		list.Wiring = nil; list.Shell = nil
		expect.equal(k.robots:GetFighter(p), nil)
		local battle = assert(k.battles:StartTutorial(p))
		expect.equal(battle.Winner, "A")
	end)
	t.test("the tutorial fight is won even by the weakest robot", function()
		for _ = 1, 5 do
			local k = K.new(); local p = k:player({ rarity = "Common", quality = 0 })
			local battle = assert(k.battles:StartTutorial(p))
			expect.equal(battle.Winner, "A"); expect.equal(battle.Games[1].Winner, "A")
		end
	end)
	t.test("no tutorial fight while busy", function()
		local k = K.new(); local p = k:player()
		assert(k.battles:StartTutorial(p))
		local b, err = k.battles:StartTutorial(p)
		expect.equal(b, nil); expect.equal(err, "Busy")
	end)

	---------------------------------------------------------------- Battle feed

	t.test("every public battle is broadcast once when it starts and once when it ends", function()
		local k = K.new(); local p = k:player()
		local battle = assert(k.battles:StartPve(p, 1))
		expect.equal(#k.broadcasts, 1)
		local started = k.broadcasts[1]
		expect.equal(started.name, "Combat_FeedStarted"); expect.equal(started.payload.BattleId, battle.Id)
		expect.equal(started.payload.YourSide, nil)
		expect.equal(#k.battles:GetFeed(), 1)
		k:finishAll()
		expect.equal(#k.broadcasts, 2)
		expect.equal(k.broadcasts[2].name, "Combat_FeedFinished"); expect.equal(k.broadcasts[2].payload.BattleId, battle.Id)
		expect.equal(#k.battles:GetFeed(), 0)
	end)
	t.test("the feed replays a fight's health and shows the winner", function()
		local k = K.new(); local p = k:player()
		local battle = assert(k.battles:StartPve(p, 1))
		BattleFeed._clear()
		expect.truthy(BattleFeed._add(k.broadcasts[1].payload, 0))
		local live = BattleFeed.GetLive(0)
		expect.equal(#live, 1)
		local b = live[1]
		expect.equal(b.A.Name, battle.Fighters.A.Name); expect.equal(b.B.Name, battle.Fighters.B.Name)
		expect.equal(b.A.Health, b.A.MaxHealth); expect.equal(b.Winner, nil)
		local later = BattleFeed.GetLive(battle.EndsAt - battle.StartedAt)[1]
		local final = battle.Games[#battle.Games].FinalHealth
		expect.equal(later.A.Health, math.max(0, final.A)); expect.equal(later.B.Health, math.max(0, final.B))
		k:finishAll()
		BattleFeed._finish(k.broadcasts[2].payload, 100)
		expect.equal(BattleFeed.GetLive(101)[1].Winner, battle.Winner)
		expect.equal(#BattleFeed.GetLive(100 + BattleFeed.KeepFinishedSeconds + 1), 0)
		expect.equal(BattleFeed._add({ BattleId = "x" }), false)
		BattleFeed._clear()
	end)
	t.test("a cancelled fight leaves the feed at once; a forfeit stops with the winner who stayed", function()
		local k = K.new(); local p = k:player()
		k.battles:StartPve(p, 1)
		BattleFeed._clear()
		BattleFeed._add(k.broadcasts[1].payload, 0)
		k.battles:RemovePlayer(p)
		BattleFeed._finish(k.broadcasts[2].payload, 1)
		expect.equal(#BattleFeed.GetLive(1), 0)

		k = K.new(); local a, b = k:player(), k:player()
		local id = k.battles:Challenge(a, b, 1, false); k.battles:RespondChallenge(b, id, true)
		BattleFeed._add(k.broadcasts[1].payload, 0)
		k.battles:RemovePlayer(a)
		BattleFeed._finish(k.broadcasts[2].payload, 6)
		local shown = BattleFeed.GetLive(6)[1]
		expect.equal(shown.Winner, "B"); expect.equal(shown.Forfeit, true)
		local health = shown.A.Health
		expect.equal(BattleFeed.GetLive(12)[1].A.Health, health)
		BattleFeed._clear()
	end)
	t.test("PvP fights show both owners on the feed", function()
		local k = K.new(); local a = k:player(); local b = k:player()
		assert(k.battles:JoinQueue(a, "Casual")); assert(k.battles:JoinQueue(b, "Casual"))
		k.battles:Update()
		local packet = k.broadcasts[1].payload
		expect.equal(packet.Fighters.A.OwnerName, a.Name); expect.equal(packet.Fighters.B.OwnerName, b.Name)
	end)

	---------------------------------------------------------------- Tournaments (Person 4)

	t.test("a tournament match: normalised stats, no rating change, out of the queue, on the feed", function()
		local k = K.new(); local a = k:player({ rarity = "Legendary" }); local b = k:player()
		assert(k.battles:JoinQueue(a, "Ranked"))
		local battle = assert(k.battles:StartTournamentMatch(a, b, { BestOf = 3 }))
		expect.equal(battle.Mode, "Tournament"); expect.equal(battle.BestOf, 3); expect.equal(battle.Private, false)
		local raw = assert(k.robots:GetFighter(a))
		expect.truthy(battle.Fighters.A.Stats.MaxHealth ~= raw.Stats.MaxHealth) -- normalised like ranked
		expect.equal(k.broadcasts[1].name, "Combat_FeedStarted")
		k.clock += 1000; k.battles:Update() -- the old queue entry must not start a second fight
		expect.equal(#k:sentTo(a, "Combat_BattleStarted"), 1)
		local rating = k.data[a.UserId].Robots.Pvp and k.data[a.UserId].Robots.Pvp.Rating
		k:finishAll()
		local summary = k:sentTo(a, "Combat_BattleFinished")[1]
		expect.equal(summary.Mode, "Tournament"); expect.equal(summary.RatingChange.A, nil)
		expect.equal(k.data[a.UserId].Robots.Pvp.Rating, rating or CombatConfig.Pvp.StartRating)
		expect.equal(k.finished[1].outcome.Mode, "Tournament"); expect.equal(k.finished[1].outcome.Ranked, false)
	end)
	t.test("tournament matches refuse bad requests", function()
		local k = K.new(); local a = k:player(); local b = k:player()
		local _, e1 = k.battles:StartTournamentMatch(a, b, { BestOf = 2 }); expect.equal(e1, "InvalidBestOf")
		local _, e2 = k.battles:StartTournamentMatch(a, a, nil); expect.equal(e2, "InvalidTarget")
		assert(k.battles:StartPve(a, 1))
		local _, e3 = k.battles:StartTournamentMatch(a, b, nil); expect.equal(e3, "Busy")
	end)

	---------------------------------------------------------------- Rings

	t.test("each battle gets a free ring, and the ring frees up when it ends", function()
		local k = K.new()
		k.rings = { 3, 1, 2 }
		local players = { k:player(), k:player(), k:player(), k:player() }
		local got = {}
		for i, p in players do
			got[i] = assert(k.battles:StartPve(p, 1)).RingId
		end
		expect.equal(got[1], 1); expect.equal(got[2], 2); expect.equal(got[3], 3); expect.equal(got[4], nil)
		expect.equal(k.broadcasts[1].payload.RingId, 1)
		k:finishAll()
		local p = k:player()
		expect.equal(assert(k.battles:StartPve(p, 1)).RingId, 1)
	end)
	t.test("with no rings, battles have no ring", function()
		local k = K.new(); local p = k:player()
		expect.equal(assert(k.battles:StartPve(p, 1)).RingId, nil)
	end)
end
