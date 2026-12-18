-- Tests for ReplicatedStorage.Shared.Combat.MatchPlayback, using results from the real MatchSimulator.
return function(t)
	local MatchPlayback = require(game:GetService("ReplicatedStorage").Shared.Combat.MatchPlayback) :: any
	local MatchSimulator = require(game:GetService("ServerScriptService").Combat.MatchSimulator) :: any
	local expect = t.expect
	local function base() return { Health = 100, Power = 10, Defense = 0, Speed = 5 } end
	local function strong() return { Health = 300, Power = 50, Defense = 50, Speed = 20 } end
	local function playAll(playback, dt)
		local steps = {}
		for _ = 1, 100000 do
			for _, s in playback:Advance(dt) do table.insert(steps, s) end
			if playback:IsFinished() then break end
		end
		return steps
	end

	t.test("starts at full health and time 0", function()
		local p = MatchPlayback.new(MatchSimulator.Simulate(base(), strong(), 1))
		expect.equal(p:GetTime(), 0); expect.deepEqual(p:GetHealth(), { A = 100, B = 300 })
		expect.deepEqual(p:GetHealthFraction(), { A = 1, B = 1 }); expect.falsy(p:IsFinished())
	end)
	t.test("plays every event once, in order, then ends", function()
		local r = MatchSimulator.Simulate(base(), base(), 99)
		local steps = playAll(MatchPlayback.new(r), 1 / 60)
		expect.equal(#steps, #r.Events + 1)
		for i, e in r.Events do expect.equal(steps[i].Time, e.Time); expect.equal(steps[i].Attacker, e.Attacker) end
		local last = steps[#steps]
		expect.equal(last.Kind, "End"); expect.equal(last.Winner, r.Winner); expect.equal(last.EndReason, r.EndReason)
		expect.deepEqual(last.Health, r.FinalHealth)
	end)
	t.test("the result is the same for small and large time steps", function()
		local r = MatchSimulator.Simulate(base(), strong(), 4)
		local small, large = playAll(MatchPlayback.new(r), 1 / 60), playAll(MatchPlayback.new(r), 7)
		expect.deepEqual(small, large)
	end)
	t.test("nothing happens before the first punch", function()
		local r = MatchSimulator.Simulate(base(), base(), 3)
		local p = MatchPlayback.new(r)
		expect.equal(#p:Advance(r.Events[1].Time / 2), 0)
	end)
	t.test("labels hits, misses and the knockout", function()
		local r = MatchSimulator.Simulate(strong(), base(), 5)
		local steps = playAll(MatchPlayback.new(r), 0.5)
		for i, e in r.Events do
			local s = steps[i]
			if e.Missed then expect.equal(s.Kind, "Miss"); expect.equal(s.Damage, 0)
			elseif e.TargetHealth == 0 then expect.equal(s.Kind, "KO")
			else expect.equal(s.Kind, "Hit") end
			expect.equal(s.Target, if e.Attacker == "A" then "B" else "A")
		end
		expect.equal(steps[#steps - 1].Kind, "KO")
	end)
	t.test("health follows the punches", function()
		local r = MatchSimulator.Simulate(base(), base(), 8)
		local p = MatchPlayback.new(r)
		while not p:IsFinished() do
			local steps = p:Advance(0.25)
			if #steps > 0 then expect.deepEqual(p:GetHealth(), steps[#steps].Health) end
		end
		expect.deepEqual(p:GetHealth(), r.FinalHealth)
	end)
	t.test("speed 2 reaches the end in half the real time", function()
		local r = MatchSimulator.Simulate(base(), base(), 2)
		local p = MatchPlayback.new(r, 2)
		p:Advance(r.Duration / 2 - 0.01); expect.falsy(p:IsFinished())
		p:Advance(0.02); expect.truthy(p:IsFinished())
	end)
	t.test("SetSpeed changes the rate mid-match", function()
		local r = MatchSimulator.Simulate(base(), base(), 2)
		local p = MatchPlayback.new(r)
		p:Advance(1); p:SetSpeed(4); p:Advance(1)
		expect.near(p:GetTime(), 5)
	end)
	t.test("Skip jumps to the end once", function()
		local r = MatchSimulator.Simulate(base(), strong(), 1)
		local p = MatchPlayback.new(r)
		local s = p:Skip()
		expect.equal(s.Kind, "End"); expect.truthy(p:IsFinished()); expect.deepEqual(p:GetHealth(), r.FinalHealth)
		expect.equal(p:Skip(), nil); expect.equal(#p:Advance(1), 0)
	end)
	t.test("time never passes the match duration", function()
		local r = MatchSimulator.Simulate(strong(), base(), 1)
		local p = MatchPlayback.new(r)
		p:Advance(1000); expect.near(p:GetTime(), r.Duration)
	end)
	t.test("a match with no punches still ends", function()
		local r = { Winner = "Draw", EndReason = "Draw", Duration = 60, Events = {}, StartHealth = { A = 1, B = 1 }, FinalHealth = { A = 1, B = 1 } }
		local steps = playAll(MatchPlayback.new(r), 10)
		expect.equal(#steps, 1); expect.equal(steps[1].Kind, "End")
	end)
	t.test("Validate rejects malformed results", function()
		local good = MatchSimulator.Simulate(base(), base(), 1)
		expect.equal(MatchPlayback.Validate(good), nil)
		expect.equal(MatchPlayback.Validate(nil), "InvalidResult")
		expect.equal(MatchPlayback.Validate({ Events = {}, StartHealth = { A = 0 / 0, B = 1 }, FinalHealth = { A = 1, B = 1 }, Winner = "A", Duration = 1 }), "InvalidStartHealth")
		expect.equal(MatchPlayback.Validate({ Events = {}, StartHealth = { A = 1, B = 1 }, FinalHealth = { A = 1, B = 1 }, Winner = "C", Duration = 1 }), "InvalidResult")
		local outOfOrder = { Events = {
			{ Time = 2, Attacker = "A", Missed = false, Damage = 1, TargetHealth = 9 },
			{ Time = 1, Attacker = "B", Missed = false, Damage = 1, TargetHealth = 9 },
		}, StartHealth = { A = 10, B = 10 }, FinalHealth = { A = 9, B = 9 }, Winner = "Draw", Duration = 60 }
		expect.equal(MatchPlayback.Validate(outOfOrder), "InvalidEvent:2")
		expect.throws(function() MatchPlayback.new(outOfOrder) end)
	end)
	t.test("rejects bad speeds and time steps", function()
		local r = MatchSimulator.Simulate(base(), base(), 1)
		expect.throws(function() MatchPlayback.new(r, 0) end)
		local p = MatchPlayback.new(r)
		expect.throws(function() p:Advance(-1) end); expect.throws(function() p:Advance(0 / 0) end)
		expect.throws(function() p:SetSpeed(-2) end)
	end)
	t.test("the simulator reports each robot's starting health", function()
		local r = MatchSimulator.Simulate(base(), strong(), 1)
		expect.deepEqual(r.StartHealth, { A = 100, B = 300 })
	end)
end
