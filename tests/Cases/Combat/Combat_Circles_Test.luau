-- Timing circles and challenge rules: the engine's boosts, what the server accepts, and that players who watched
-- from the start and got only the changes end up with the same fight as the server.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = require(game:GetService("ServerScriptService").Combat.BattleEngine)
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
	local MatchPlayback = require(ReplicatedStorage.Shared.Combat.MatchPlayback)
	local BattlePatch = require(ReplicatedStorage.Shared.Combat.BattlePatch)
	local CircleGame = require(ReplicatedStorage.Shared.Combat.CircleGame)
	local C, INTRO = CombatConfig.Circles, CombatConfig.Battle.IntroSeconds
	local K
	local p = script.Parent
	while p and not K do
		local k = p:FindFirstChild("CombatTestKit")
		K = k and require(k)
		p = p.Parent
	end

	local function fighters(k)
		return assert(k.robots:GetFighter(k:player({ quality = 0.6 }))), assert(k.robots:GetFighter(k:player({ quality = 0.55 })))
	end
	local function challenge(k, bestOf, rule, opts)
		local a, b = k:player(opts), k:player(opts)
		local id = assert(k.battles:Challenge(a, b, bestOf or 1, false, rule))
		assert(k.battles:RespondChallenge(b, id, true))
		return assert(k.battles:GetBattleOf(a)), a, b
	end
	local function swings(result, side, from, to)
		local n = 0
		for _, e in result.Events do
			if e.Actor == side and e.T >= from and e.T < to and (e.Type == "Attack" or e.Type == "Hit" or e.Type == "Miss" or e.Type == "Dodge" or e.Type == "Block") then
				n += 1
			end
		end
		return n
	end

	------------------------------------------------------------ Engine

	t.test("a boost changes nothing before it, and the same boosts give the same fight", function()
		local a, b = fighters(K.new())
		local plain = Engine.Simulate(a, b, { Seed = 7, MaxDuration = 45, World = {} })
		local opts = { Seed = 7, MaxDuration = 45, World = {}, Boosts = { { T = 4, Side = "A", Kind = "Speed" }, { T = 5, Side = "B", Kind = "Stamina" } } }
		local one, two = Engine.Simulate(a, b, opts), Engine.Simulate(a, b, opts)
		expect.deepEqual(one.Events, two.Events)
		local seen = 0
		for i, e in one.Events do
			if e.Type == "Boost" then
				seen += 1
			end
			if e.T < 4 then
				expect.deepEqual(e, plain.Events[i])
			end
		end
		expect.equal(seen, 2)
	end)
	t.test("speed circles make a robot hit more often", function()
		local a, b = fighters(K.new())
		local boosts = {}
		for i = 0, 7 do
			table.insert(boosts, { T = 2 + i, Side = "A", Kind = "Speed" })
		end
		local more, before = 0, 0
		for seed = 1, 12 do
			before += swings(Engine.Simulate(a, b, { Seed = seed, MaxDuration = 45, World = {} }), "A", 2, 8)
			more += swings(Engine.Simulate(a, b, { Seed = seed, MaxDuration = 45, World = {}, Boosts = boosts }), "A", 2, 8)
		end
		expect.truthy(more > before * 1.2, string.format("%d swings, %d without", more, before))
	end)

	------------------------------------------------------------ What the server accepts

	t.test("circles: on time once, in your own fight, and only real ones", function()
		local k = K.new()
		local battle, a = challenge(k)
		local stranger = k:player()
		local start = k.clock
		expect.equal(select(2, k.battles:HitCircle(stranger, "Speed", 1)), "InvalidBattle")
		expect.equal(select(2, k.battles:HitCircle(a, "Speed", 1)), "NotNow") -- still walking in
		k.clock = start + INTRO + CircleGame.Due("Speed", 1)
		for _, bad in { "Luck", 5, false } do
			expect.equal(select(2, k.battles:HitCircle(a, bad, 1)), "InvalidCircle")
		end
		for _, bad in { 0, -1, 1.5, 0 / 0, "1", math.huge } do
			expect.truthy(select(2, k.battles:HitCircle(a, "Speed", bad)) ~= nil, tostring(bad))
		end
		expect.equal(select(2, k.battles:HitCircle(a, "Speed", 6)), "BadTiming") -- not due for seconds
		expect.truthy(k.battles:HitCircle(a, "Speed", 1).Applied)
		expect.equal(select(2, k.battles:HitCircle(a, "Speed", 1)), "AlreadyHit")
		expect.equal(#battle.Sim.Boosts[1], 1)
	end)
	t.test("a late click is refused", function()
		local k = K.new()
		local battle, a = challenge(k)
		local late = CircleGame.Due("Speed", 1) + C.Late + 0.1
		if battle.Games[1].Duration > late then
			k.clock += INTRO + late
			expect.equal(select(2, k.battles:HitCircle(a, "Speed", 1)), "BadTiming")
		end
	end)
	t.test("the tutorial fight stays won, whatever circles are hit", function()
		for _ = 1, 3 do
			local k = K.new()
			local player = k:player({ quality = 0 })
			if k.battles.StartTutorial == nil then
				return
			end
			local battle = k.battles:StartTutorial(player)
			if not battle then
				return
			end
			for beat = 1, 6 do
				k.clock = battle.StartedAt + INTRO + CircleGame.Due("Speed", beat)
				k.battles:HitCircle(player, "Speed", beat)
				expect.equal(battle.Winner, "A")
			end
		end
	end)

	------------------------------------------------------------ Everybody sees the same fight

	t.test("clicking all through a best of five: patched packets match the server, and the fight ends on time", function()
		local k = K.new()
		local battle, a, b = challenge(k, 5)
		local watcher = k:player()
		local start = k.clock
		k.clock += 1
		assert(k.battles:Spectate(watcher, battle.Id))
		local views = { [a] = k:sentTo(a, "Combat_BattleStarted")[1], [watcher] = k:sentTo(watcher, "Combat_BattleStarted")[1] }
		local feed = k.broadcasts[1].payload
		local heard, told = { [a] = 0, [watcher] = 0 }, 1
		local playback = MatchPlayback.new(views[a])
		local shown, hits = 0, 0
		local g = 1
		while g <= #battle.Games do
			local from = BattlePatch.StartOf(views[a], g)
			for beat = 1, 40 do
				local due = CircleGame.Due("Speed", beat)
				if due >= battle.Games[g].Duration then
					break
				end
				k.clock = start + from + due
				k.battles:Update()
				playback:Advance(k.clock - start - shown); shown = k.clock - start
				local reply = k.battles:HitCircle(if beat % 3 == 0 then b else a, "Speed", beat)
				hits += if reply and reply.Applied then 1 else 0
				if beat % 2 == 0 then
					k.battles:HitCircle(a, "Stamina", beat // 2)
				end
				for player, packet in views do
					local updates = k:sentTo(player, "Combat_BattleUpdate")
					for i = heard[player] + 1, #updates do
						local new = assert(BattlePatch.Apply(packet, updates[i]), "the update fits")
						if player == a then
							expect.truthy(playback:Patch(new, BattlePatch.From(new, updates[i])))
						end
						packet = new
					end
					heard[player], views[player] = #updates, packet
				end
			end
			g += 1
		end
		expect.truthy(hits >= 4, "hits " .. hits)
		k.clock = battle.EndsAt - 0.05; k.battles:Update()
		expect.equal(#k.finished, 0)
		for i = told + 1, #k.broadcasts do
			if k.broadcasts[i].name == "Combat_FeedUpdate" then
				feed = assert(BattlePatch.Apply(feed, k.broadcasts[i].payload))
			end
		end
		for name, packet in { fighter = views[a], watcher = views[watcher], screens = feed } do
			expect.equal(packet.Winner, battle.Winner); expect.equal(#packet.Games, #battle.Games)
			for i, game in battle.Games do
				expect.deepEqual(packet.Games[i].Events, game.Events)
				expect.near(packet.Games[i].Duration, game.Duration)
			end
			expect.near(MatchPlayback.new(packet):TotalTime(), battle.PlayTime, 1e-3)
			expect.equal(MatchPlayback.Validate(packet), nil, name)
		end
		local outro
		for _, step in playback:Advance(1000) do
			outro = if step.Kind == "Outro" then step else outro
		end
		expect.equal(outro.Winner, battle.Winner)
		k.clock = battle.EndsAt; k.battles:Update()
		expect.equal(#k.finished, 2)
	end)
	t.test("screens hear of changes at most every few seconds", function()
		local k = K.new()
		local battle, a, b = challenge(k)
		local start = k.clock
		for beat = 1, 5 do
			for _, player in { a, b } do
				if CircleGame.Due("Speed", beat) < battle.Games[1].Duration then
					k.clock = start + INTRO + CircleGame.Due("Speed", beat)
					k.battles:HitCircle(player, "Speed", beat)
				end
			end
		end
		local n = 0
		for _, m in k.broadcasts do
			n += if m.name == "Combat_FeedUpdate" then 1 else 0
		end
		expect.truthy(n <= math.ceil((k.clock - start) / C.FeedSeconds) + 1, "updates: " .. n)
	end)

	------------------------------------------------------------ The circles on screen

	t.test("circles are due every 2 and every 4 seconds, and only a click in time counts", function()
		for beat = 1, 5 do
			expect.near(CircleGame.Due("Speed", beat + 1) - CircleGame.Due("Speed", beat), 2)
			expect.near(CircleGame.Due("Stamina", beat + 1) - CircleGame.Due("Stamina", beat), 4)
		end
		expect.equal(CircleGame.Judge("Speed", 1, 2, 1), "Hit"); expect.equal(CircleGame.Judge("Speed", 1, 2 + C.Window * 0.9, 1), "Hit")
		expect.equal(CircleGame.Judge("Speed", 1, 2 - C.Window * 1.2, 1), "Early"); expect.equal(CircleGame.Judge("Speed", 1, 2 + C.Window * 1.2, 1), "Late")
		expect.equal(CircleGame.Judge("Speed", 1, 2 + C.Window * 1.2, 2), "Hit") -- a fight at 2x: the same real time
	end)
	t.test("circles appear, are missed, and stop before the end of a fight", function()
		local gui = Instance.new("ScreenGui")
		local circles = CircleGame.new(gui, { Calm = true, Sound = function() end, OnHit = function() end })
		local most, kinds = 0, {}
		for i = 0, 200 do
			local time = i * 0.05
			circles:Step(1, time, 10, 1)
			most = math.max(most, #circles._live)
			for _, c in circles._live do
				kinds[c.Kind .. c.Beat] = true
				expect.truthy(c.Due + C.Lead < 10)
			end
		end
		expect.truthy(most >= 1 and most <= 3, "at once: " .. most)
		expect.truthy(kinds.Speed1 and kinds.Speed4 and kinds.Stamina1 and kinds.Stamina2)
		expect.equal(kinds.Speed5, nil) -- due at 10
		circles:Step(2, 0, 10, 1)
		expect.equal(#circles._live, 0)
		circles:Destroy(); gui:Destroy()
	end)

	------------------------------------------------------------ Challenge rules

	t.test("every game mode starts, is named on the packet, and does what it says", function()
		for _, id in CombatConfig.ChallengeRuleOrder do
			local rule = CombatConfig.ChallengeRules[id]
			expect.truthy(rule.DisplayName ~= "" and rule.Description ~= "" and rule.Icon ~= "", id)
			local k = K.new()
			local battle, a, b = challenge(k, 1, id, { rarity = "Rare" })
			expect.equal(k:sentTo(a, "Combat_BattleStarted")[1].Rule, id)
			expect.equal(k:sentTo(b, "Combat_ChallengeReceived")[1].Rule, id)
			local raw = assert(k.robots:GetFighter(a)).Stats.MaxHealth
			local health = battle.Fighters.A.Stats.MaxHealth
			if rule.HealthMult then
				expect.near(health, raw * rule.HealthMult, 1.01)
			elseif id == "Classic" then
				expect.equal(health, raw)
			end
			if rule.NoAbilities then
				for _, e in battle.Games[1].Events do
					expect.truthy(e.Type ~= "Ability", "no abilities in " .. id)
				end
			end
			k:finishAll()
			expect.equal(#k.finished, 2)
		end
	end)
	t.test("robot swap: each player gets the other's robot", function()
		local k = K.new()
		local a, b = k:player({ rarity = "Legendary", quality = 0.9 }), k:player({ quality = 0.2 })
		local id = assert(k.battles:Challenge(a, b, 1, false, "RobotSwap")); k.battles:RespondChallenge(b, id, true)
		local battle = k.battles:GetBattleOf(a)
		expect.truthy(battle.Fighters.A.Stats.MaxHealth < battle.Fighters.B.Stats.MaxHealth)
		expect.equal(k:sentTo(a, "Combat_BattleStarted")[1].Fighters.A.OwnerName, a.Name)
	end)
	t.test("unknown modes and lengths are refused; best of five needs three wins", function()
		local k = K.new()
		local a, b = k:player(), k:player()
		expect.equal(select(2, k.battles:Challenge(a, b, 1, false, "Ranked")), "InvalidRule")
		expect.equal(select(2, k.battles:Challenge(a, b, 7, false)), "InvalidBestOf")
		local battle = challenge(k, 5)
		local wins = { A = 0, B = 0, Draw = 0 }
		for _, game in battle.Games do
			wins[game.Winner] += 1
		end
		expect.truthy(math.max(wins.A, wins.B) == 3 or #battle.Games == 5)
	end)
end
