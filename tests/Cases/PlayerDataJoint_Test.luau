-- Tests for PlayerDataService.SaveNow and SaveTogether (joint saves for trades), including server crashes
-- at every step. Fake DataStores, fake players and a fake clock: nothing real is saved.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local PlayerDataService = require(ServerScriptService.Core.PlayerDataService)
	local Schema = require(ServerScriptService.Core.PlayerDataService.Schema)
	local SessionLock = require(ServerScriptService.Core.PlayerDataService.SessionLock)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local expect = t.expect

	-- Two fake DataStores (player data and transactions) sharing one "world": `world.dieAfter = n` makes
	-- every call fail after n more successful writes, like the server dying at that moment.
	local function makeWorld()
		local world = { writes = 0, dieAfter = nil :: number?, dead = false }
		local function makeStore()
			local store = { data = {}, failKeys = {} }
			function store:UpdateAsync(key, fn)
				if self.during then
					self.during(key) -- something else happens while the request is out
				end
				if world.dead or self.failKeys[key] then
					error("fake DataStore error")
				end
				local newValue = fn(Schema.deepCopy(self.data[key]), nil)
				if newValue ~= nil then
					self.data[key] = Schema.deepCopy(newValue)
					world.writes += 1
					if world.dieAfter ~= nil then
						world.dieAfter -= 1
						if world.dieAfter <= 0 then
							world.dead = true
						end
					end
				end
				return newValue
			end
			return store
		end
		world.store = makeStore()
		world.tx = makeStore()
		return world
	end

	local nextUserId = 900
	local function makePlayer()
		nextUserId += 1
		local player = { UserId = nextUserId, Name = "Trader" .. nextUserId }
		function player:Kick(message)
			self.kicked = message
		end
		return player
	end

	local function makeService(world, sessionId, clock)
		clock = clock or { t = 10000 }
		local logs = {}
		local service = PlayerDataService.new({
			store = world and world.store,
			txStore = world and world.tx,
			sessionId = sessionId or "server-A",
			now = function() return clock.t end,
			wait = function(seconds) clock.t += seconds end,
			log = function(message) table.insert(logs, message) end,
			loadAttempts = 4,
			loadRetryDelay = 5,
			saveAttempts = 2,
			saveRetryDelay = 1,
		})
		return service, clock, logs
	end

	-- Loads two players with 100 Scrap each.
	local function twoPlayers(service)
		local a, b = makePlayer(), makePlayer()
		for _, p in { a, b } do
			service:_load(p)
			service:Update(p, "Currencies", function(c)
				c.Scrap = 100
				return c
			end)
		end
		return a, b
	end

	-- The trade used everywhere: A gives B 30 Scrap.
	local function give30(service, a, b)
		return function()
			service:Update(a, "Currencies", function(c)
				c.Scrap -= 30
				return c
			end)
			service:Update(b, "Currencies", function(c)
				c.Scrap += 30
				return c
			end)
			return true
		end
	end

	-- A second server, after the first one's locks have expired, loads both players.
	local function reload(world, clock, a, b)
		clock.t += SessionLock.EXPIRY_SECONDS + 1
		local other = makeService(world, "server-B", clock)
		world.dead, world.dieAfter = false, nil
		other:_load(a)
		other:_load(b)
		return other:WaitForData(a), other:WaitForData(b), other
	end

	local function saved(world, p)
		return world.store.data["User_" .. p.UserId]
	end

	t.test("SaveNow stores now; false in memory mode or on failure", function()
		local world = makeWorld()
		local service = makeService(world)
		local p = makePlayer()
		service:_load(p)
		service:Update(p, "Currencies", function(c)
			c.Scrap = 42
			return c
		end)
		expect.equal(service:SaveNow(p), true)
		expect.equal(saved(world, p).Data.Currencies.Scrap, 42)
		world.store.failKeys["User_" .. p.UserId] = true
		expect.equal(service:SaveNow(p), false)
		expect.equal(service:SaveNow(makePlayer()), false) -- not loaded

		local memory = makeService(nil)
		local q = makePlayer()
		memory:_load(q)
		expect.equal(memory:SaveNow(q), false)
	end)

	t.test("SaveTogether stores both players with the change", function()
		local world = makeWorld()
		local service = makeService(world)
		local a, b = twoPlayers(service)
		local ok, err = service:SaveTogether(a, b, give30(service, a, b))
		expect.equal(ok, true)
		expect.equal(err, nil)
		expect.equal(service:GetArea(a, "Currencies").Scrap, 70)
		expect.equal(saved(world, a).Data.Currencies.Scrap, 70)
		expect.equal(saved(world, b).Data.Currencies.Scrap, 130)
		expect.equal(saved(world, a).Pending, nil) -- cleared after the commit
		expect.equal(saved(world, b).Pending, nil)
		local committed = 0
		for _, v in world.tx.data do
			if v == "committed" then committed += 1 end
		end
		expect.equal(committed, 1)
	end)

	t.test("a refused, yielding or failing apply changes nothing", function()
		local world = makeWorld()
		local service = makeService(world)
		local a, b = twoPlayers(service)
		local writes = world.writes

		local ok, err = service:SaveTogether(a, b, function()
			return false, "full"
		end)
		expect.falsy(ok)
		expect.equal(err, "full")

		ok, err = service:SaveTogether(a, b, function()
			give30(service, a, b)()
			task.wait()
			return true
		end)
		expect.falsy(ok)
		expect.equal(err, "apply_yielded")
		expect.equal(service:GetArea(a, "Currencies").Scrap, 100)
		expect.equal(service:GetArea(b, "Currencies").Scrap, 100)

		ok, err = service:SaveTogether(a, b, function()
			give30(service, a, b)()
			error("boom")
		end)
		expect.equal(err, "failed")
		expect.equal(service:GetArea(a, "Currencies").Scrap, 100)
		expect.equal(service:GetArea(b, "Currencies").Scrap, 100)
		expect.equal(world.writes, writes) -- nothing stored

		expect.equal(select(2, service:SaveTogether(a, a, give30(service, a, a))), "same_player")
		expect.equal(select(2, service:SaveTogether(a, makePlayer(), function() return true end)), "not_loaded")
	end)

	-- Crash points: after A is written, after both are written (before the commit), after the commit.
	for _, case in {
		{ name = "after the first player's write", writes = 1, expectA = 100, expectB = 100, decision = "aborted" },
		{ name = "before the commit", writes = 2, expectA = 100, expectB = 100, decision = "aborted" },
		{ name = "after the commit", writes = 3, expectA = 70, expectB = 130, decision = "committed" },
	} do
		t.test("a server crash " .. case.name .. " leaves both players on the same side", function()
			local world = makeWorld()
			local service, clock = makeService(world)
			local a, b = twoPlayers(service)
			service:SaveNow(a)
			service:SaveNow(b)
			world.dieAfter = case.writes
			service:SaveTogether(a, b, give30(service, a, b))
			-- The first server is gone: its memory is lost. Another server loads both players.
			local dataA, dataB = reload(world, clock, a, b)
			expect.truthy(dataA and dataB)
			expect.equal(dataA.Currencies.Scrap, case.expectA)
			expect.equal(dataB.Currencies.Scrap, case.expectB)
			expect.equal(dataA.Currencies.Scrap + dataB.Currencies.Scrap, 200) -- nothing copied or lost
			expect.equal(saved(world, a).Pending, nil)
			expect.equal(saved(world, b).Pending, nil)
			for _, v in world.tx.data do
				expect.equal(v, case.decision)
			end
		end)
	end

	t.test("a failed write puts both players back and stores them as before", function()
		local world = makeWorld()
		local service, clock = makeService(world)
		local a, b = twoPlayers(service)
		service:SaveNow(a)
		service:SaveNow(b)
		local restored = {}
		service.Restored:Connect(function(player, area)
			table.insert(restored, area)
		end)
		world.store.failKeys["User_" .. b.UserId] = true
		local ok, err = service:SaveTogether(a, b, give30(service, a, b))
		expect.falsy(ok)
		expect.equal(err, "save_failed")
		expect.equal(service:GetArea(a, "Currencies").Scrap, 100)
		expect.equal(service:GetArea(b, "Currencies").Scrap, 100)
		expect.equal(#restored, 2)
		expect.equal(saved(world, a).Data.Currencies.Scrap, 100)
		expect.equal(saved(world, a).Pending, nil)
		world.store.failKeys["User_" .. b.UserId] = nil
		local dataA, dataB = reload(world, clock, a, b)
		expect.equal(dataA.Currencies.Scrap + dataB.Currencies.Scrap, 200)
	end)

	t.test("undoing keeps changes made while the stores were being written", function()
		local world = makeWorld()
		local service = makeService(world)
		local a, b = twoPlayers(service)
		world.store.failKeys["User_" .. b.UserId] = true
		local once = false
		world.store.during = function()
			if once then return end
			once = true
			-- e.g. a purchase pays A 5 Scrap and a Credit while the trade's write is out
			service:Update(a, "Currencies", function(c)
				c.Scrap += 5
				c.Credits = (c.Credits or 0) + 1
				return c
			end)
		end
		local creditsBefore = service:GetArea(a, "Currencies").Credits or 0
		local ok = service:SaveTogether(a, b, give30(service, a, b))
		expect.falsy(ok)
		expect.equal(service:GetArea(a, "Currencies").Scrap, 105) -- trade undone, purchase kept
		expect.equal(service:GetArea(a, "Currencies").Credits, creditsBefore + 1)
		expect.equal(service:GetArea(b, "Currencies").Scrap, 100)
	end)

	t.test("if the outcome can't be recorded, both stop without saving and settle on load", function()
		local world = makeWorld()
		local service, clock = makeService(world)
		local a, b = twoPlayers(service)
		service:SaveNow(a)
		service:SaveNow(b)
		local working = world.tx.UpdateAsync
		world.tx.UpdateAsync = function()
			error("fake transaction store down")
		end
		local ok = service:SaveTogether(a, b, give30(service, a, b))
		expect.falsy(ok)
		expect.truthy(a.kicked and b.kicked)
		expect.equal(service:SaveNow(a), false) -- this server no longer saves them
		expect.truthy(saved(world, a).Pending and saved(world, b).Pending)
		world.tx.UpdateAsync = working -- the store is back for the next server
		local dataA, dataB = reload(world, clock, a, b)
		expect.equal(dataA.Currencies.Scrap, 100)
		expect.equal(dataB.Currencies.Scrap, 100)
	end)

	t.test("traded parts pay no discovery Credits and add no collection entry", function()
		local kit = TestKit.new()
		local giver, taker = kit:join(), kit:join()
		local part = kit:grant(giver) -- Shell_Mk1 Common: a first find would pay 25 Credits
		local creditsBefore = kit.s.currency:Get(taker, "Credits")
		expect.truthy(kit.s.inventory:TransferComponent(giver, taker, part.Uid, "Trade"))
		expect.equal(kit.s.currency:Get(taker, "Credits"), creditsBefore)
		expect.equal(kit.data:GetArea(taker, "Collection").Discovered[part.DefinitionId], nil)
		expect.equal(kit.s.inventory:Count(taker), 1)
		expect.truthy(kit.s.inventory:Owns(taker, part.Uid))
	end)
end
