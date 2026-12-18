--!strict
-- Tests for ServerScriptService.Combat.MatchSimulator.
-- Expected values come from the match rules documented at the top of MatchSimulator and CombatConfig.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local MatchSimulator = require(ServerScriptService.Combat.MatchSimulator) :: any
	local expect = t.expect

	local function base()
		return { Health = 100, Power = 10, Defense = 0, Speed = 5 }
	end

	-- Same robots and seed must replay exactly.
	t.test("is deterministic for the same seed", function()
		local first = MatchSimulator.Simulate(base(), base(), 12345)
		local second = MatchSimulator.Simulate(base(), base(), 12345)
		expect.deepEqual(first, second)
	end)

	-- A much stronger robot knocks out a base robot.
	t.test("a much stronger robot wins by KO", function()
		local strong = { Health = 300, Power = 50, Defense = 50, Speed = 20 }
		local result = MatchSimulator.Simulate(strong, base(), 1)
		expect.equal(result.Winner, "A")
		expect.equal(result.EndReason, "KO")
		expect.equal(result.FinalHealth.B, 0)
	end)

	-- Side order must not decide the winner.
	t.test("the stronger robot wins from either side", function()
		local strong = { Health = 300, Power = 50, Defense = 50, Speed = 20 }
		local result = MatchSimulator.Simulate(base(), strong, 1)
		expect.equal(result.Winner, "B")
	end)

	-- Power 0 still deals MinDamage (1). Speed 5 = one punch every 2 s, so 30 punches each by 60 s:
	-- both end on 70 of 100, which is a draw.
	t.test("equal robots that can't knock out end in a draw", function()
		local a = { Health = 100, Power = 0, Defense = 0, Speed = 5 }
		local b = { Health = 100, Power = 0, Defense = 0, Speed = 5 }
		local result = MatchSimulator.Simulate(a, b, 7)
		expect.equal(result.Winner, "Draw")
		expect.equal(result.EndReason, "Draw")
		expect.equal(#result.Events, 60)
		expect.near(result.FinalHealth.A, 70)
		expect.near(result.FinalHealth.B, 70)
		expect.near(result.Duration, 60)
	end)

	-- Decision uses the fraction of health left: A keeps 970/1000, B keeps 70/100.
	t.test("without a KO the higher health fraction wins by decision", function()
		local a = { Health = 1000, Power = 0, Defense = 0, Speed = 5 }
		local b = { Health = 100, Power = 0, Defense = 0, Speed = 5 }
		local result = MatchSimulator.Simulate(a, b, 3)
		expect.equal(result.Winner, "A")
		expect.equal(result.EndReason, "Decision")
	end)

	-- Events are in time order, inside the match, and health never goes below 0.
	t.test("event log is time-ordered, in range and never negative", function()
		local result = MatchSimulator.Simulate(base(), { Health = 90, Power = 12, Defense = 5, Speed = 7 }, 99)
		local lastTime = 0
		for _, event in result.Events do
			expect.truthy(event.Time >= lastTime)
			expect.truthy(event.Time <= 60)
			expect.truthy(event.TargetHealth >= 0)
			expect.truthy(event.Damage >= 1)
			lastTime = event.Time
		end
		expect.truthy(result.Duration <= 60)
	end)

	-- On a KO the match ends at the knockout punch.
	t.test("a KO ends the match on the knockout punch", function()
		local strong = { Health = 300, Power = 50, Defense = 50, Speed = 20 }
		local result = MatchSimulator.Simulate(strong, base(), 5)
		local last = result.Events[#result.Events]
		expect.equal(last.TargetHealth, 0)
		expect.equal(last.Attacker, "A")
		expect.near(result.Duration, last.Time)
	end)

	-- Damage stays within +/- 10% of Power when Defense is 0 (and above MinDamage).
	t.test("damage stays within the variance range", function()
		local result = MatchSimulator.Simulate({ Health = 10000, Power = 20, Defense = 0, Speed = 40 }, { Health = 10000, Power = 20, Defense = 0, Speed = 40 }, 42)
		for _, event in result.Events do
			expect.truthy(event.Damage >= 18 - 0.01 and event.Damage <= 22 + 0.01)
		end
	end)

	-- The simulator must not change the stat tables it was given.
	t.test("does not modify its inputs", function()
		local a, b = base(), base()
		MatchSimulator.Simulate(a, b, 1)
		expect.deepEqual(a, base())
		expect.deepEqual(b, base())
	end)

	-- Bad input is a server bug and must fail loudly.
	t.test("errors on invalid stats or seed", function()
		expect.throws(function()
			MatchSimulator.Simulate({ Health = 0, Power = 10, Defense = 0, Speed = 5 }, base(), 1)
		end)
		expect.throws(function()
			MatchSimulator.Simulate({ Health = 100, Power = 0 / 0, Defense = 0, Speed = 5 }, base(), 1)
		end)
		expect.throws(function()
			MatchSimulator.Simulate(nil, base(), 1)
		end)
		expect.throws(function()
			MatchSimulator.Simulate(base(), base(), 1.5)
		end)
	end)
end
