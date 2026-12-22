-- Matchmaking: who may meet whom in the queue (including beginner protection).
return function(t)
	local Matchmaking = require(game:GetService("ServerScriptService").Combat.Matchmaking)
	local expect = t.expect

	local function entry(power, pve, games, waited)
		return { Power = power, PveCleared = pve or 20, Games = games or 50, WaitedSeconds = waited or 0 }
	end

	t.test("robots of similar power match, very different ones don't (at first)", function()
		expect.truthy(Matchmaking.Compatible(entry(500), entry(600)))
		expect.falsy(Matchmaking.Compatible(entry(500), entry(900)))
	end)
	t.test("limits widen the longer players wait, up to a maximum", function()
		expect.truthy(Matchmaking.Compatible(entry(500, 20, 50, 30), entry(900, 20, 50, 30)))
		expect.falsy(Matchmaking.Compatible(entry(500, 20, 50, 1000), entry(1100, 20, 50, 1000)))
	end)
	t.test("beginners are never matched against much stronger robots, however long they wait", function()
		local beginner = entry(400, 1, 0, 10000)
		expect.falsy(Matchmaking.Compatible(beginner, entry(600, 25, 100, 10000)))
		expect.truthy(Matchmaking.Compatible(beginner, entry(450, 25, 100, 0)))
	end)
	t.test("the closest robot is the best match", function()
		expect.truthy(Matchmaking.Score(entry(500), entry(520)) < Matchmaking.Score(entry(500), entry(640)))
	end)
end