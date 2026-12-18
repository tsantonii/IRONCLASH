-- Tests for ServerScriptService.Core.PlayerDataService.
-- Uses a fake DataStore, fake players and a fake clock, so nothing real is saved.
return function(t)
	local PlayerDataService = require(game:GetService("ServerScriptService").Core.PlayerDataService)
	local Schema = require(game:GetService("ServerScriptService").Core.PlayerDataService.Schema)
	local SessionLock = require(game:GetService("ServerScriptService").Core.PlayerDataService.SessionLock)
	local expect = t.expect

	-- Fake DataStore with UpdateAsync semantics: callback gets a copy of the
	-- current value; returning nil cancels the write. Records every write.
	local function makeStore(initial)
		local store = {
			data = initial or {},
			writes = {},
			failNext = 0, -- number of upcoming calls that should error
			delay = 0, -- seconds to yield inside UpdateAsync (real time)
		}
		function store:UpdateAsync(key, fn)
			if self.delay > 0 then
				task.wait(self.delay)
			end
			if self.failNext > 0 then
				self.failNext -= 1
				error("fake DataStore error")
			end
			local newValue, userIds = fn(Schema.deepCopy(self.data[key]), nil)
			if newValue ~= nil then
				self.data[key] = Schema.deepCopy(newValue)
				table.insert(self.writes, { key = key, value = newValue, userIds = userIds })
			end
			return newValue
		end
		return store
	end

	local nextUserId = 100
	local function makePlayer()
		nextUserId += 1
		local player = { UserId = nextUserId, Name = "Tester" .. nextUserId, kicked = nil }
		function player:Kick(message)
			self.kicked = message
		end
		return player
	end

	-- Builds a service with a fake clock; wait() advances the clock without yielding.
	local function makeService(store, sessionId)
		local clock = { t = 10000 }
		local logs = {}
		local service = PlayerDataService.new({
			store = store,
			sessionId = sessionId or "server-A",
			now = function() return clock.t end,
			wait = function(seconds) clock.t += seconds end,
			log = function(message) table.insert(logs, message) end,
			loadAttempts = 3,
			loadRetryDelay = 5,
			saveAttempts = 2,
			saveRetryDelay = 1,
		})
		return service, clock, logs
	end

	-- A new player gets default data, saved under User_<UserId> with a lock and their UserId.
	t.test("new player gets default data and a locked save", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		local data = service:WaitForData(player)
		expect.truthy(data)
		expect.equal(data.Currencies.Scrap, 0)
		local saved = store.data["User_" .. player.UserId]
		expect.truthy(saved)
		expect.equal(saved.Session.Id, "server-A")
		expect.deepEqual(store.writes[1].userIds, { player.UserId })
		expect.equal(player.kicked, nil)
	end)

	-- Existing saves load with their values, missing fields filled and LastJoin updated.
	t.test("existing data loads, is reconciled and LastJoin updates", function()
		local player = makePlayer()
		local old = { Version = 1, Currencies = { Scrap = 42 }, Stats = { FirstJoin = 5, LastJoin = 5, TotalClicks = 3 } }
		local store = makeStore({ ["User_" .. player.UserId] = { Data = old } })
		local service, clock = makeService(store)
		service:_load(player)
		local data = service:WaitForData(player)
		expect.equal(data.Currencies.Scrap, 42)
		expect.equal(data.Currencies.Credits, 0)
		expect.equal(data.Stats.FirstJoin, 5)
		expect.equal(data.Stats.LastJoin, clock.t)
	end)

	-- Data locked by another live server is never taken; the player is kicked.
	t.test("fresh lock from another server blocks loading", function()
		local player = makePlayer()
		local key = "User_" .. player.UserId
		local store = makeStore({ [key] = { Data = Schema.default(1), Session = { Id = "server-B", Time = 10000 } } })
		local service = makeService(store)
		service:_load(player)
		expect.equal(service:WaitForData(player), nil)
		expect.truthy(player.kicked)
		expect.equal(#store.writes, 0)
		expect.equal(store.data[key].Session.Id, "server-B")
	end)

	-- A lock that goes stale during retries can then be taken.
	t.test("lock that expires during retries is taken over", function()
		local player = makePlayer()
		local key = "User_" .. player.UserId
		local lockTime = 10000 - SessionLock.EXPIRY_SECONDS + 4 -- expires after one 5s retry
		local store = makeStore({ [key] = { Data = Schema.default(1), Session = { Id = "server-B", Time = lockTime } } })
		local service = makeService(store)
		service:_load(player)
		expect.truthy(service:WaitForData(player))
		expect.equal(store.data[key].Session.Id, "server-A")
		expect.equal(player.kicked, nil)
	end)

	-- Data from a newer schema version is not loaded or overwritten.
	t.test("newer-version data is refused without overwriting", function()
		local player = makePlayer()
		local key = "User_" .. player.UserId
		local newer = Schema.default(1)
		newer.Version = Schema.CURRENT_VERSION + 1
		local store = makeStore({ [key] = { Data = newer } })
		local service = makeService(store)
		service:_load(player)
		expect.equal(service:WaitForData(player), nil)
		expect.truthy(player.kicked)
		expect.equal(#store.writes, 0)
	end)

	-- Temporary DataStore errors are retried.
	t.test("load retries after a DataStore error", function()
		local store = makeStore()
		store.failNext = 1
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		expect.truthy(service:WaitForData(player))
		expect.equal(player.kicked, nil)
	end)

	-- If every attempt errors, the player is kicked rather than given blank data.
	t.test("load gives up and kicks after repeated errors", function()
		local store = makeStore()
		store.failNext = 10
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		expect.equal(service:WaitForData(player), nil)
		expect.truthy(player.kicked)
	end)

	-- Update replaces one area and the change is visible in the next snapshot.
	t.test("Update changes an area", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		service:Update(player, "Currencies", function(c)
			c.Scrap += 10
			return c
		end)
		expect.equal(service:WaitForData(player).Currencies.Scrap, 10)
	end)

	-- Snapshots from WaitForData can't be used to change data.
	t.test("WaitForData snapshot is read-only", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		local snapshot = service:WaitForData(player)
		expect.throws(function() snapshot.Currencies.Scrap = 999 end)
		expect.equal(service:WaitForData(player).Currencies.Scrap, 0)
	end)

	-- Update rejects unknown areas.
	t.test("Update rejects an unknown area", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		expect.throws(function()
			service:Update(player, "Version", function(v) return v end)
		end)
	end)

	-- Update rejects a function that doesn't return a table.
	t.test("Update rejects a non-table result", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		expect.throws(function()
			service:Update(player, "Currencies", function() return 5 end)
		end)
	end)

	-- Update rejects values that can't be saved, and leaves data unchanged.
	t.test("Update rejects unsavable values", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		expect.throws(function()
			service:Update(player, "Robots", function(r) r.bad = function() end; return r end)
		end)
		expect.equal(service:WaitForData(player).Robots.bad, nil)
	end)

	-- A failing update function leaves data unchanged even if it edited its copy.
	t.test("Update that errors leaves data unchanged", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		expect.throws(function()
			service:Update(player, "Currencies", function(c)
				c.Scrap = 500
				error("oops")
			end)
		end)
		expect.equal(service:WaitForData(player).Currencies.Scrap, 0)
	end)

	-- Update functions must not yield (data could change underneath them).
	t.test("Update rejects a yielding function", function()
		local service = makeService(makeStore())
		local player = makePlayer()
		service:_load(player)
		expect.throws(function()
			service:Update(player, "Currencies", function(c)
				coroutine.yield()
				return c
			end)
		end)
	end)

	-- Update on a player whose data isn't loaded is an error.
	t.test("Update before load errors", function()
		local service = makeService(makeStore())
		expect.throws(function()
			service:Update(makePlayer(), "Currencies", function(c) return c end)
		end)
	end)

	-- Leaving saves the latest data and frees the lock for the next server.
	t.test("release saves data and clears the lock", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		service:Update(player, "Currencies", function(c) c.Credits = 25; return c end)
		service:_release(player)
		local saved = store.data["User_" .. player.UserId]
		expect.equal(saved.Data.Currencies.Credits, 25)
		expect.equal(saved.Session, nil)
		expect.deepEqual(store.writes[#store.writes].userIds, { player.UserId })
		expect.equal(service:WaitForData(player), nil)
	end)

	-- After one server releases, another server loads the saved values.
	t.test("data carries over to the next server", function()
		local store = makeStore()
		local serverA = makeService(store, "server-A")
		local player = makePlayer()
		serverA:_load(player)
		serverA:Update(player, "Currencies", function(c) c.Cores = 3; return c end)
		serverA:_release(player)
		local serverB = makeService(store, "server-B")
		serverB:_load(player)
		expect.equal(serverB:WaitForData(player).Currencies.Cores, 3)
	end)

	-- If another server took the lock, this server doesn't overwrite and kicks the player.
	t.test("save after losing the lock does not overwrite", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		local key = "User_" .. player.UserId
		store.data[key].Session = { Id = "server-B", Time = 99999 }
		store.data[key].Data.Currencies.Scrap = 77
		service:Update(player, "Currencies", function(c) c.Scrap = 1; return c end)
		local saved = service:_save(service._profiles[player], false)
		expect.falsy(saved)
		expect.equal(store.data[key].Data.Currencies.Scrap, 77)
		expect.truthy(player.kicked)
	end)

	-- A save that errors once is retried.
	t.test("save retries after a DataStore error", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		service:Update(player, "Currencies", function(c) c.Scrap = 9; return c end)
		store.failNext = 1
		expect.truthy(service:_save(service._profiles[player], false))
		expect.equal(store.data["User_" .. player.UserId].Data.Currencies.Scrap, 9)
	end)

	-- Without a DataStore (Studio without API access) data works in memory only.
	t.test("memory-only mode loads defaults and accepts updates", function()
		local service = makeService(nil)
		local player = makePlayer()
		service:_load(player)
		service:Update(player, "Currencies", function(c) c.Scrap = 4; return c end)
		expect.equal(service:WaitForData(player).Currencies.Scrap, 4)
		service:_release(player)
		expect.equal(player.kicked, nil)
	end)

	-- WaitForData called during loading waits for the result.
	t.test("WaitForData waits for a load in progress", function()
		local store = makeStore()
		store.delay = 0.1
		local service = makeService(store)
		local player = makePlayer()
		task.spawn(function() service:_load(player) end)
		local data = service:WaitForData(player)
		expect.truthy(data)
		expect.equal(data.Currencies.Scrap, 0)
	end)

	-- A player who leaves mid-load doesn't keep the lock.
	t.test("leaving during load releases the lock", function()
		local store = makeStore()
		store.delay = 0.1
		local service = makeService(store)
		local player = makePlayer()
		task.spawn(function() service:_load(player) end)
		service:_release(player)
		task.wait(0.3)
		local saved = store.data["User_" .. player.UserId]
		expect.truthy(saved)
		expect.equal(saved.Session, nil)
		expect.equal(player.kicked, nil)
	end)

	-- OnReleasing: a handler can still Update while the player leaves, and that change is saved.
	t.test("OnReleasing runs before the final save and its update is saved", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		local sawLoaded = nil
		service:OnReleasing(function(p)
			sawLoaded = service:IsLoaded(p)
			service:Update(p, "Stats", function(s) s.TotalClicks = 42; return s end)
		end)
		service:_release(player)
		expect.equal(sawLoaded, true)
		local saved = store.data["User_" .. player.UserId]
		expect.equal(saved.Data.Stats.TotalClicks, 42)
		expect.equal(saved.Session, nil)
	end)

	-- Leaving and server shutdown both call _release; handlers must run only once.
	t.test("OnReleasing runs once when release is called twice", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		local calls = 0
		service:OnReleasing(function() calls += 1 end)
		service:_release(player)
		service:_release(player)
		expect.equal(calls, 1)
	end)

	-- A broken handler is logged and the player's data is still saved.
	t.test("an erroring OnReleasing handler doesn't block the save", function()
		local store = makeStore()
		local service, _, logs = makeService(store)
		local player = makePlayer()
		service:_load(player)
		local secondRan = false
		service:OnReleasing(function() error("boom") end)
		service:OnReleasing(function() secondRan = true end)
		service:Update(player, "Currencies", function(c) c.Scrap = 5; return c end)
		service:_release(player)
		expect.truthy(secondRan)
		expect.equal(store.data["User_" .. player.UserId].Data.Currencies.Scrap, 5)
		expect.equal(store.data["User_" .. player.UserId].Session, nil)
		local found = false
		for _, line in logs do
			if string.find(line, "OnReleasing handler failed", 1, true) then found = true end
		end
		expect.truthy(found)
	end)

	-- A handler that never finishes is abandoned after the time limit; the save still happens.
	t.test("a stuck OnReleasing handler times out and the save goes ahead", function()
		local store = makeStore()
		local service, _, logs = makeService(store)
		local player = makePlayer()
		service:_load(player)
		service:OnReleasing(function() coroutine.yield() end) -- never resumed
		service:_release(player)
		expect.equal(store.data["User_" .. player.UserId].Session, nil)
		local found = false
		for _, line in logs do
			if string.find(line, "timed out", 1, true) then found = true end
		end
		expect.truthy(found)
	end)

	-- After release, Update is refused again (the hook window is closed).
	t.test("Update after release is refused", function()
		local store = makeStore()
		local service = makeService(store)
		local player = makePlayer()
		service:_load(player)
		service:_release(player)
		expect.throws(function()
			service:Update(player, "Currencies", function(c) return c end)
		end)
	end)

	-- Disconnected handlers don't run; a player who left mid-load never triggers handlers.
	t.test("disconnected and mid-load releases skip OnReleasing", function()
		local store = makeStore()
		local service = makeService(store)
		local calls = 0
		local connection = service:OnReleasing(function() calls += 1 end)
		connection:Disconnect()
		local player = makePlayer()
		service:_load(player)
		service:_release(player)
		expect.equal(calls, 0)

		service:OnReleasing(function() calls += 1 end)
		store.delay = 0.1
		local late = makePlayer()
		task.spawn(function() service:_load(late) end)
		service:_release(late)
		task.wait(0.3)
		expect.equal(calls, 0)
		expect.equal(store.data["User_" .. late.UserId].Session, nil)
	end)
end
