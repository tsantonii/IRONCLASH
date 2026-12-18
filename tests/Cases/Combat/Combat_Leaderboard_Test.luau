-- Ranked leaderboard: ratings written in batches, top list cached, world boards.
return function(t)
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
	local Leaderboard = require(game:GetService("ServerScriptService").Combat.Leaderboard)

	-- A fake OrderedDataStore.
	local function fakeStore()
		local store = { data = {}, writes = 0, failWrites = false }
		function store.Set(userId, rating)
			if store.failWrites then
				error("throttled")
			end
			store.writes += 1
			store.data[userId] = rating
		end
		function store.Top(count)
			local list = {}
			for userId, rating in store.data do
				table.insert(list, { UserId = userId, Rating = rating })
			end
			table.sort(list, function(a, b)
				return a.Rating > b.Rating
			end)
			while #list > count do
				table.remove(list)
			end
			return list
		end
		return store
	end
	local function names(ids)
		local map = {}
		for _, id in ids do
			map[id] = "User" .. id
		end
		return map
	end

	t.test("ratings are written on refresh and read back best first, with names and divisions", function()
		local store = fakeStore()
		local lb = Leaderboard.new({ Store = store, GetNames = names })
		lb:Submit(1, 1000); lb:Submit(2, 1350, "Champ"); lb:Submit(3, 1120)
		expect.equal(store.writes, 0) -- nothing written until the refresh
		expect.equal(#lb:Get().Entries, 0)
		lb:Refresh()
		local entries = lb:Get().Entries
		expect.equal(#entries, 3)
		expect.equal(entries[1].UserId, 2); expect.equal(entries[1].Rank, 1)
		expect.equal(entries[1].Name, "Champ") -- the name given with the rating
		expect.equal(entries[1].Division, "Gold")
		expect.equal(entries[2].Name, "User3") -- looked up
		expect.equal(entries[3].Division, "Bronze")
		expect.truthy(lb:Get().UpdatedAt ~= nil)
	end)

	t.test("only the latest rating is written, and Studio test players never are", function()
		local store = fakeStore()
		local lb = Leaderboard.new({ Store = store, GetNames = names })
		lb:Submit(5, 1000); lb:Submit(5, 1032); lb:Submit(-1, 1500); lb:Submit(0, 1500)
		lb:Refresh()
		expect.equal(store.writes, 1)
		expect.equal(store.data[5], 1032)
		expect.equal(store.data[-1], nil)
	end)

	t.test("a failed write is kept and retried on the next refresh", function()
		local store = fakeStore()
		local lb = Leaderboard.new({ Store = store, GetNames = names })
		store.failWrites = true
		lb:Submit(7, 1200)
		lb:Refresh()
		expect.equal(store.data[7], nil)
		store.failWrites = false
		lb:Refresh()
		expect.equal(store.data[7], 1200)
		expect.equal(lb:Get().Entries[1].UserId, 7)
	end)

	t.test("with no store, nothing breaks and the list stays empty", function()
		local lb = Leaderboard.new({ Store = false, GetNames = names })
		lb:Submit(1, 1100)
		lb:Refresh()
		expect.equal(#lb:Get().Entries, 0)
	end)

	t.test("a ranked result reports both new ratings; casual reports none", function()
		local changes = {}
		local k = K.new({ onRating = function(player, rating)
			table.insert(changes, { player = player, rating = rating })
		end })
		local a, b = k:player({ quality = 0.6 }), k:player({ quality = 0.6 })
		k.battles:JoinQueue(a, "Casual"); k.battles:JoinQueue(b, "Casual"); k.battles:Update(); k:finishAll()
		expect.equal(#changes, 0)
		k.battles:JoinQueue(a, "Ranked"); k.battles:JoinQueue(b, "Ranked"); k.battles:Update(); k:finishAll()
		expect.equal(#changes, 2)
		for _, c in changes do
			expect.equal(c.rating, k.robots:GetArea(c.player).Pvp.Rating)
		end
	end)

	t.test("a failing rating hook never breaks a battle", function()
		local k = K.new({ onRating = function()
			error("leaderboard bug")
		end })
		local a, b = k:player({ quality = 0.6 }), k:player({ quality = 0.6 })
		k.battles:JoinQueue(a, "Ranked"); k.battles:JoinQueue(b, "Ranked"); k.battles:Update(); k:finishAll()
		expect.equal(k.robots:GetArea(a).Pvp.Games, 1)
		expect.equal(#k:sentTo(a, "Combat_BattleFinished"), 1)
	end)

	t.test("a world board shows the top rows, and says so when empty", function()
		local part = Instance.new("Part")
		Leaderboard.RenderBoard(part, {})
		local gui = part:FindFirstChild("RankedLeaderboardGui")
		expect.truthy(gui ~= nil)
		local function texts()
			local list = {}
			for _, d in gui:GetDescendants() do
				if d:IsA("TextLabel") then table.insert(list, d.Text) end
			end
			return list
		end
		expect.truthy(table.find(texts(), "No ranked games yet") ~= nil)
		local entries = {}
		for i = 1, 15 do
			table.insert(entries, { Rank = i, UserId = i, Name = "P" .. i, Rating = 2000 - i, Division = "Champion" })
		end
		Leaderboard.RenderBoard(part, entries)
		local shown = texts()
		expect.equal(#shown, 11) -- title + 10 rows
		expect.equal(shown[2] == "1. P1  ·  1999  ·  Champion" or table.find(shown, "1. P1  ·  1999  ·  Champion") ~= nil, true)
		expect.equal(#part:GetChildren(), 1) -- rebuilt in place, not duplicated
		part:Destroy()
	end)
end
