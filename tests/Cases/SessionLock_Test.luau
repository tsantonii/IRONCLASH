-- Tests for ServerScriptService.Core.PlayerDataService.SessionLock.
-- Covers when a server may take a player's data and when it still owns it.
return function(t)
	local SessionLock = require(game:GetService("ServerScriptService").Core.PlayerDataService.SessionLock)
	local expect = t.expect
	local EXPIRY = SessionLock.EXPIRY_SECONDS

	-- Data nobody has locked can be taken.
	t.test("no lock can be acquired", function()
		expect.truthy(SessionLock.canAcquire(nil, "me", 1000))
	end)

	-- A server can re-take its own lock.
	t.test("own lock can be acquired", function()
		expect.truthy(SessionLock.canAcquire({ Id = "me", Time = 1000 }, "me", 1001))
	end)

	-- Another server's fresh lock blocks us.
	t.test("another server's fresh lock blocks", function()
		expect.falsy(SessionLock.canAcquire({ Id = "other", Time = 1000 }, "me", 1010))
	end)

	-- A lock exactly at the expiry age still blocks.
	t.test("lock at exactly the expiry age still blocks", function()
		expect.falsy(SessionLock.canAcquire({ Id = "other", Time = 1000 }, "me", 1000 + EXPIRY))
	end)

	-- A lock older than the expiry age is treated as abandoned.
	t.test("stale lock can be taken over", function()
		expect.truthy(SessionLock.canAcquire({ Id = "other", Time = 1000 }, "me", 1000 + EXPIRY + 1))
	end)

	-- A malformed lock is ignored.
	t.test("malformed lock can be acquired", function()
		expect.truthy(SessionLock.canAcquire({ Id = 5 } :: any, "me", 1000))
	end)

	-- stillOwns is true only for our own lock.
	t.test("stillOwns only for our own lock", function()
		expect.truthy(SessionLock.stillOwns({ Id = "me", Time = 1 }, "me"))
		expect.falsy(SessionLock.stillOwns({ Id = "other", Time = 1 }, "me"))
		expect.falsy(SessionLock.stillOwns(nil, "me"))
	end)
end
