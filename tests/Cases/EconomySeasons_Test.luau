-- Person 4: seasonal shop and battle tokens, and the weekly, seasonal and all-time leaderboards.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local Progression = ServerScriptService.Progression
	local LeaderboardService = require(Progression.LeaderboardService)
	local SeasonClock = require(Progression.SeasonClock)
	local Leaderboards = require(ReplicatedStorage.Config.Leaderboards)
	local SeasonalEconomy = require(ReplicatedStorage.Config.SeasonalEconomy)
	local LootPools = require(ReplicatedStorage.Config.LootPools)
	local expect = t.expect

	local WEEK = 7 * 86400
	local function at(year, month, day, hour)
		return DateTime.fromUniversalTime(year, month, day, hour or 12).UnixTimestamp
	end

	-- Seasons

	t.test("a season that crosses New Year keeps the key of the year it started", function()
		local clock = SeasonClock.new(require(ServerScriptService.Services.WorldEventService.Scheduler), require(ReplicatedStorage.Config.World.Seasons))
		local december, january = clock(at(2026, 12, 20)), clock(at(2027, 1, 2))
		expect.truthy(december)
		if january and january.Id == december.Id then
			expect.equal(january.Key, december.Key)
		end
		expect.equal(december.Key, december.Id .. "2026")
	end)

	t.test("outside a season there is no shop and nothing to buy", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "EventTokens", 1000)
		expect.equal(kit.eco.Seasons:GetState(p).Active, false)
		local _, err = kit.eco.Seasons:Buy(p, "CreditCase")
		expect.equal(err, "no_season")
		expect.equal(kit:balance(p, "EventTokens"), 1000)
	end)

	t.test("a seasonal purchase takes tokens, pays the item and respects its limit", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:give(p, "EventTokens", 10000)
		for _ = 1, 3 do
			expect.truthy(kit.eco.Seasons:Buy(p, "CorePouch"))
		end
		local _, err = kit.eco.Seasons:Buy(p, "CorePouch")
		expect.equal(err, "limit")
		expect.equal(kit:balance(p, "Cores"), 15)
		expect.equal(kit:balance(p, "EventTokens"), 10000 - 750)
	end)

	t.test("a purchase without enough tokens changes nothing", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:give(p, "EventTokens", 59)
		local _, err = kit.eco.Seasons:Buy(p, "CreditCase")
		expect.equal(err, "insufficient")
		expect.equal(kit:balance(p, "Credits"), 0)
	end)

	t.test("a part isn't sold when the inventory is full", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:give(p, "EventTokens", 1000)
		kit.core.capacity = function()
			return 0
		end
		local _, err = kit.eco.Seasons:Buy(p, "SystemsEpic")
		expect.equal(err, "full")
		expect.equal(kit:balance(p, "EventTokens"), 1000)
	end)

	t.test("a returning season starts with fresh limits but keeps leftover tokens", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:give(p, "EventTokens", 1000)
		kit.eco.Seasons:Buy(p, "SystemsEpic")
		kit.seasonRun = 2
		expect.equal(kit:balance(p, "EventTokens"), 700)
		expect.truthy(kit.eco.Seasons:Buy(p, "SystemsEpic"))
	end)

	t.test("battle tokens stop at the daily limit", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		for _ = 1, 100 do
			kit.eco.Seasons:BattleWon(p, false)
		end
		expect.equal(kit:balance(p, "EventTokens"), SeasonalEconomy.Battle.MaxPerDay)
	end)

	t.test("fights alone keep the Season Forge going: at least two openings from 20 PvE and 10 PvP wins", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		for i = 1, 20 do
			kit.eco:BattleFinished(p, { BattleId = "pve" .. i, Mode = "Pve", Won = true, Level = 1, DeclaredRewards = {} })
		end
		for i = 1, 10 do
			kit.eco:BattleFinished(p, { BattleId = "pvp" .. i, Mode = "Casual", Won = true, OpponentUserId = i })
		end
		expect.truthy(kit:balance(p, "EventTokens") >= 2 * LootPools.EventCrate.Cost.Amount)
	end)

	t.test("a season saved with the old quests goes on where it was", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:set(p, "Progression", function(x)
			x.Season = { Key = "WinterTest1", Bought = { CorePouch = 3 }, QuestStart = { Clicks = 5 }, QuestsDone = { Clicks = true }, Earned = 40, Day = 0, DayTokens = 0 }
		end)
		kit:give(p, "EventTokens", 1000)
		expect.equal(kit.eco.Seasons:GetState(p).Earned, 1040)
		expect.equal(select(2, kit.eco.Seasons:Buy(p, "CorePouch")), "limit")
	end)

	-- Weekly board

	t.test("weeks start on Monday 00:00 UTC", function()
		local monday = at(2026, 12, 14, 0)
		expect.equal(LeaderboardService.weekStart(LeaderboardService.weekOf(monday)), monday)
		expect.equal(LeaderboardService.weekOf(monday - 1), LeaderboardService.weekOf(monday) - 1)
	end)

	local function weekStore(kit, offset)
		return Leaderboards.Boards.Weekly.Store .. "_" .. (LeaderboardService.weekOf(kit.base.time) + (offset or 0))
	end

	t.test("weekly points reach the shared board and show the player's rank", function()
		local kit = ProgressionTestKit.new()
		local a, b = kit:join(), kit:join()
		kit.eco.Boards:AddPoints(a, 10)
		kit.eco.Boards:AddPoints(b, 25)
		kit.eco.Boards:AddPoints(a, 5)
		kit.eco.Boards:Flush()
		for _ in Leaderboards.Boards do
			kit.eco.Boards:RefreshNext()
		end
		local entries = kit.eco.Boards:Get("Weekly").Entries
		expect.equal(entries[1].UserId, b.UserId)
		expect.equal(entries[2].Value, 15)
	end)

	t.test("a new week resets points, pays nothing, and leaves lifetime stats alone", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:set(p, "Progression", function(x)
			x.Counters = { PvpWins = 50 }
		end)
		kit.eco.Boards:AddPoints(p, 100)
		kit.eco.Boards:Flush()
		kit.base.time += WEEK
		expect.equal(kit.eco.Boards:PlayerWeek(p).Points, 0)
		kit:tick(3)
		expect.equal(kit:balance(p, "Credits"), 0)
		expect.equal(kit:balance(p, "Cores"), 0)
		expect.equal(kit.core.area(p, "Progression").Counters.PvpWins, 50)
	end)

	t.test("last week's list is never shown as this week's", function()
		local kit = ProgressionTestKit.new()
		kit.eco.Boards:AddPoints(kit:join(), 10)
		kit.eco.Boards:Flush()
		for _ in Leaderboards.Boards do
			kit.eco.Boards:RefreshNext()
		end
		kit.base.time += WEEK
		expect.equal(#kit.eco.Boards:Get("Weekly").Entries, 0)
	end)

	t.test("a failed board write is kept and tried again", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit.eco.Boards:AddPoints(p, 10)
		kit.boardsDown = true
		kit.eco.Boards:Flush()
		kit.boardsDown = false
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[weekStore(kit)][p.UserId], 10)
	end)

	-- All-time and global

	t.test("all-time boards follow saved stats and only write improvements", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:set(p, "Progression", function(x)
			x.Counters = { PveWins = 3, PvpWins = 4 }
		end)
		kit:tick(1)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[Leaderboards.Boards.Wins.Store][p.UserId], 4) -- PvP wins only
		kit.boards[Leaderboards.Boards.Wins.Store][p.UserId] = nil
		kit.eco.Boards:SubmitAllTime(p)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[Leaderboards.Boards.Wins.Store][p.UserId], nil)
	end)

	t.test("the season board counts tokens earned, not tokens held", function()
		local kit = ProgressionTestKit.new({ season = "Winter" })
		local p = kit:join()
		kit:give(p, "EventTokens", 100)
		kit.eco.Seasons:Buy(p, "ScrapCrate")
		kit:give(p, "EventTokens", 10)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[Leaderboards.Boards.Season.Store .. "_WinterTest1"][p.UserId], 110)
	end)

	t.test("an unknown board is refused", function()
		expect.equal(ProgressionTestKit.new().eco.Boards:Get("Nope"), nil)
		expect.equal(ProgressionTestKit.new().eco.Boards:Get("Global"), nil) -- the ranked board is gone
	end)
end
