-- Tests for ServerScriptService.Combat.MatchService, with a fake RobotService and a controllable clock.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local MatchService = require(ServerScriptService.Combat.MatchService) :: any
	local MatchSimulator = require(ServerScriptService.Combat.MatchSimulator) :: any
	local PveOpponents = require(ServerScriptService.Combat.PveOpponents) :: any
	local expect = t.expect

	local STRONG = { Health = 5000, Power = 500, Defense = 500, Speed = 40 }
	local WEAK = { Health = 50, Power = 1, Defense = 0, Speed = 1 }

	-- robotsByUser[userId] = { active = "r1", stats = {...} or nil, name = "..." }; nil = no data
	local function setup(robotsByUser)
		local clock = 0
		local seed = 0
		local finished = {}
		local fakeRobots = {
			GetRobots = function(_, player)
				local r = robotsByUser[player.UserId]
				if r == nil then return nil end
				local list = {}
				if r.active then list[r.active] = { Name = r.name or "Bot" } end
				return { List = list, ActiveRobotId = r.active, MaxRobots = 3 }
			end,
			GetStats = function(_, player, _robotId)
				local r = robotsByUser[player.UserId]
				if r.stats then return table.clone(r.stats) end
				return nil, "MissingSlot:Legs"
			end,
		}
		local env: any = { p1 = { UserId = 1 }, p2 = { UserId = 2 }, finished = finished }
		env.advance = function(s) clock += s end
		env.service = MatchService.new({
			Robots = fakeRobots,
			Now = function() return clock end,
			NewSeed = function() seed += 1; return seed end,
			OnMatchFinished = function(player, outcome) table.insert(finished, { player = player, outcome = outcome }) end,
		})
		return env
	end

	t.test("a PvE match fights the level's opponent with the active robot", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		local info = env.service:StartPveMatch(env.p1, 3)
		local opponent = PveOpponents.Get(3)
		expect.equal(info.Mode, "Pve"); expect.equal(info.YourSide, "A")
		expect.equal(info.Opponent.Level, 3); expect.equal(info.Opponent.DisplayName, opponent.DisplayName)
		expect.deepEqual(info.Result.StartHealth, { A = STRONG.Health, B = opponent.Stats.Health })
		expect.equal(info.Result.Winner, "A")
	end)
	t.test("the result matches the simulator for the seed the server picked", function()
		local env = setup({ [1] = { active = "r1", stats = WEAK } })
		local info = env.service:StartPveMatch(env.p1, 5)
		expect.deepEqual(info.Result, MatchSimulator.Simulate(WEAK, PveOpponents.Get(5).Stats, 1))
	end)
	t.test("reports the outcome once for rewards", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		local info = env.service:StartPveMatch(env.p1, 7)
		expect.equal(#env.finished, 1)
		local o = env.finished[1].outcome
		expect.equal(env.finished[1].player, env.p1); expect.equal(o.MatchId, info.MatchId)
		expect.equal(o.Mode, "Pve"); expect.truthy(o.Won); expect.falsy(o.Draw); expect.equal(o.PveLevel, 7)
	end)
	t.test("a player is busy until the fight has played back", function()
		local env = setup({ [1] = { active = "r1", stats = WEAK } })
		local info = env.service:StartPveMatch(env.p1, 1)
		local busy = info.Result.Duration + 3
		expect.near(env.service:GetBusyTime(env.p1), busy)
		local again, reason = env.service:StartPveMatch(env.p1, 1)
		expect.equal(again, nil); expect.equal(reason, "Busy")
		env.advance(busy - 0.01); expect.truthy(env.service:IsBusy(env.p1))
		env.advance(0.02); expect.truthy(env.service:StartPveMatch(env.p1, 1))
	end)
	t.test("rejects invalid PvE levels", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		for _, bad in { 0, 51, 2.5, "3", nil } do
			local info, reason = env.service:StartPveMatch(env.p1, bad)
			expect.equal(info, nil); expect.equal(reason, "InvalidLevel")
		end
		expect.equal(#env.finished, 0)
	end)
	t.test("needs loaded data, an active robot and all four parts", function()
		local env = setup({ [1] = { active = nil }, [2] = { active = "r1", stats = nil } })
		local _, noActive = env.service:StartPveMatch(env.p1, 1)
		expect.equal(noActive, "NoActiveRobot")
		local _, incomplete = env.service:StartPveMatch(env.p2, 1)
		expect.equal(incomplete, "RobotIncomplete:MissingSlot:Legs")
		local _, noData = env.service:StartPveMatch({ UserId = 9 }, 1)
		expect.equal(noData, "NoData")
		expect.falsy(env.service:IsBusy(env.p1))
	end)
	t.test("a PvP match gives each player their side and the other's robot", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG, name = "Titan" }, [2] = { active = "r2", stats = WEAK, name = "Pebble" } })
		local a, b = env.service:StartPvpMatch(env.p1, env.p2)
		expect.equal(a.YourSide, "A"); expect.equal(b.YourSide, "B"); expect.equal(a.MatchId, b.MatchId)
		expect.equal(a.Opponent.DisplayName, "Pebble"); expect.equal(b.Opponent.DisplayName, "Titan")
		expect.equal(a.Opponent.UserId, 2); expect.equal(b.Opponent.UserId, 1)
		expect.deepEqual(a.Result, b.Result); expect.equal(a.Result.Winner, "A")
	end)
	t.test("a PvP match reports a win and a loss", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG }, [2] = { active = "r2", stats = WEAK } })
		env.service:StartPvpMatch(env.p1, env.p2)
		expect.equal(#env.finished, 2)
		local byUser = {}
		for _, f in env.finished do byUser[f.player.UserId] = f.outcome end
		expect.truthy(byUser[1].Won); expect.falsy(byUser[2].Won)
		expect.equal(byUser[1].OpponentUserId, 2); expect.equal(byUser[2].OpponentUserId, 1)
		expect.truthy(env.service:IsBusy(env.p1)); expect.truthy(env.service:IsBusy(env.p2))
	end)
	t.test("PvP refuses the same player twice and says which player can't fight", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG }, [2] = { active = nil } })
		local _, same = env.service:StartPvpMatch(env.p1, env.p1)
		expect.equal(same, "InvalidPlayers")
		local _, reason = env.service:StartPvpMatch(env.p1, env.p2)
		expect.equal(reason, "B:NoActiveRobot")
		expect.falsy(env.service:IsBusy(env.p1)); expect.equal(#env.finished, 0)
	end)
	t.test("PvP refuses a busy player", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG }, [2] = { active = "r2", stats = WEAK } })
		env.service:StartPveMatch(env.p2, 1)
		local _, reason = env.service:StartPvpMatch(env.p1, env.p2)
		expect.equal(reason, "B:Busy")
	end)
	t.test("a failing reward callback doesn't break the match", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		env.service._onFinished = function() error("reward bug") end
		expect.truthy(env.service:StartPveMatch(env.p1, 1))
	end)
	t.test("RemovePlayer clears the busy time", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		env.service:StartPveMatch(env.p1, 1)
		env.service:RemovePlayer(env.p1)
		expect.falsy(env.service:IsBusy(env.p1))
	end)
	t.test("match ids are unique", function()
		local env = setup({ [1] = { active = "r1", stats = STRONG } })
		local first = env.service:StartPveMatch(env.p1, 1)
		env.advance(1000)
		local second = env.service:StartPveMatch(env.p1, 1)
		expect.truthy(first.MatchId ~= second.MatchId)
	end)
end
