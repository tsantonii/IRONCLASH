-- MatchPlayback: timeline from real battle packets, late spectators, speed and skip.
return function(t)
	local MatchPlayback = require(game:GetService("ReplicatedStorage").Shared.Combat.MatchPlayback)
	local expect = t.expect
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

	local function packet(bestOf)
		local k = K.new()
		local a, b = k:player(), k:player()
		local id = k.battles:Challenge(a, b, bestOf or 1, false)
		k.battles:RespondChallenge(b, id, true)
		return k:sentTo(a, "Combat_BattleStarted")[1], k.battles:GetBattleOf(a)
	end
	local function playAll(p, dt)
		local steps = {}
		for _ = 1, 100000 do
			for _, s in p:Advance(dt) do table.insert(steps, s) end
			if p:IsDone() then break end
		end
		return steps
	end

	t.test("plays intro, every event in order, outro and done", function()
		local pk = packet()
		local steps = playAll(MatchPlayback.new(pk), 1 / 30)
		expect.equal(steps[1].Kind, "Intro"); expect.equal(steps[2].Kind, "GameStart")
		local events = 0
		for _, s in steps do if s.Kind == "Event" then events += 1 end end
		expect.equal(events, #pk.Games[1].Events)
		expect.equal(steps[#steps].Kind, "Done"); expect.equal(steps[#steps - 1].Kind, "Outro")
		expect.equal(steps[#steps - 1].Winner, pk.Winner)
	end)
	t.test("total time matches the server's battle length", function()
		local pk, battle = packet(3)
		local p = MatchPlayback.new(pk)
		expect.near(p:TotalTime(), battle.EndsAt - battle.StartedAt, 1e-6)
	end)
	t.test("best of three: one GameStart and GameEnd per game", function()
		local pk = packet(3)
		local starts = 0
		for _, s in playAll(MatchPlayback.new(pk), 0.1) do if s.Kind == "GameStart" then starts += 1 end end
		expect.equal(starts, #pk.Games)
	end)
	t.test("same steps whatever the frame rate", function()
		local pk = packet()
		local function kinds(steps) local list = {}; for _, s in steps do table.insert(list, s.Kind .. (s.Event and s.Event.T or "")) end; return list end
		expect.deepEqual(kinds(playAll(MatchPlayback.new(pk), 1 / 60)), kinds(playAll(MatchPlayback.new(pk), 0.7)))
	end)
	t.test("a late spectator starts mid-fight with the right health", function()
		local pk = packet()
		local mid = pk.Intro + pk.Games[1].Events[5].T
		local late = table.clone(pk); late.Elapsed = mid
		local p = MatchPlayback.new(late)
		expect.near(p:GetTime(), mid); expect.deepEqual(p:GetState().Health, pk.Games[1].Events[5].Health)
		expect.equal(p:GetState().Phase, "Fighting")
	end)
	t.test("speed changes timing, not outcome; skip goes to the end", function()
		local pk = packet()
		local p = MatchPlayback.new(pk)
		p:SetSpeed(2); p:Advance(1); expect.near(p:GetTime(), 2)
		local tail = p:Skip()
		expect.truthy(p:IsDone()); expect.equal(tail[#tail].Kind, "Done")
		expect.deepEqual(p:GetState().Health, pk.Games[#pk.Games].FinalHealth)
		expect.equal(#p:Advance(1), 0)
	end)
	t.test("a forfeit stops the fight where it is, with the one who stayed as the winner", function()
		local pk = packet(3)
		local p = MatchPlayback.new(pk)
		p:Advance(pk.Intro + pk.Games[1].Events[5].T)
		local at, health = p:GetTime(), p:GetState().Health
		local stayed = if pk.Winner == "A" then "B" else "A"
		p:Stop(stayed)
		local steps = p:Advance(0.1)
		expect.equal(#steps, 2); expect.equal(steps[1].Kind, "Outro"); expect.equal(steps[1].Winner, stayed); expect.equal(steps[2].Kind, "Done")
		expect.truthy(p:IsDone()); expect.near(p:GetTime(), at); expect.deepEqual(p:GetState().Health, health)
		p:Stop(stayed) -- also after the end
		expect.equal(p:Advance(0.1)[1].Winner, stayed)
	end)
	t.test("rejects malformed packets from the network", function()
		local pk = packet()
		expect.equal(MatchPlayback.Validate(nil), "InvalidPacket")
		local bad = table.clone(pk); bad.Games = {}
		expect.equal(MatchPlayback.Validate(bad), "InvalidPacket")
		bad = table.clone(pk); bad.Intro = 1e9
		expect.equal(MatchPlayback.Validate(bad), "InvalidPacket")
		local game = table.clone(pk.Games[1]); game.Events = table.clone(game.Events)
		local e = table.clone(game.Events[2]); e.T = -1; game.Events[2] = e
		bad = table.clone(pk); bad.Games = { game }
		expect.equal(MatchPlayback.Validate(bad), "InvalidEvent:1:2")
		expect.throws(function() MatchPlayback.new(bad) end)
	end)
end
