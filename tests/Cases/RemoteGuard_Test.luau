-- Tests for ServerScriptService.Core.RemoteGuard: rate limits, payload validation, concurrency, isolation.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local RemoteGuard = require(ServerScriptService.Core.RemoteGuard)
	local SuspicionLog = require(ServerScriptService.Core.SuspicionLog)
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local expect = t.expect

	local DEFS = {
		Test_Event = { Kind = "Event", From = "Client", Args = { { Type = "integer", Min = 1, Max = 10 } }, Rate = { Capacity = 3, PerSecond = 1 } },
		Test_Func = {
			Kind = "Function",
			From = "Client",
			Args = { { Type = "string", MaxLength = 8 }, { Type = "boolean", Optional = true } },
			Rate = { Capacity = 100, PerSecond = 100 },
		},
		Test_Slow = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 100, PerSecond = 100 }, Exclusive = true },
		Test_Out = { Kind = "Event", From = "Server" },
	}

	local function setup()
		local env = { clock = 0, logs = {}, remotes = {} }
		local suspicion = SuspicionLog.new({
			clock = function()
				return env.clock
			end,
			log = function(m)
				table.insert(env.logs, m)
			end,
			thresholds = { ["*"] = 1000 },
		})
		env.suspicion = suspicion
		env.guard = RemoteGuard.new({
			definitions = DEFS,
			getRemote = function(name)
				env.remotes[name] = env.remotes[name]
					or {
						OnServerEvent = { Connect = function() end },
						FireClient = function(self, p, ...)
							self.last = { p, ... }
						end,
					}
				return env.remotes[name]
			end,
			clock = function()
				return env.clock
			end,
			log = function(m)
				table.insert(env.logs, m)
			end,
			suspicion = suspicion,
			isPlayer = function(v)
				return type(v) == "table" and v.__fakePlayer == true
			end,
		})
		return env, env.guard
	end

	-- A valid request reaches the handler with its arguments.
	t.test("valid request reaches handler", function()
		local _, guard = setup()
		local got
		guard:Bind("Test_Event", function(_, n)
			got = n
		end)
		guard:_dispatch("Test_Event", TestKit.makePlayer(), 4)
		expect.equal(got, 4)
	end)

	-- Requests from things that aren't players are dropped.
	t.test("non-player caller is rejected", function()
		local _, guard = setup()
		local called = false
		guard:Bind("Test_Event", function()
			called = true
		end)
		guard:_dispatch("Test_Event", { UserId = 1 }, 4)
		expect.falsy(called)
	end)

	-- Malformed payloads never reach the handler and are logged.
	t.test("malformed payloads are rejected", function()
		local env, guard = setup()
		local calls = 0
		guard:Bind("Test_Func", function()
			calls += 1
			return { ok = true }
		end)
		local p = TestKit.makePlayer()
		local bad = {
			{},
			{ 5 },
			{ "123456789" },
			{ "ok", "notbool" },
			{ "ok", true, "extra" },
			{ string.char(255, 254) },
			{ {} },
		}
		for _, args in bad do
			local reply = guard:_dispatch("Test_Func", p, table.unpack(args))
			expect.equal(reply.err, "bad_request")
		end
		expect.equal(calls, 0)
		expect.equal(env.suspicion:GetCounts(p)["BadPayload:Test_Func"], #bad)
		expect.truthy(guard:_dispatch("Test_Func", p, "ok").ok)
	end)

	-- NaN, infinity and out-of-range numbers are rejected.
	t.test("bad numbers are rejected", function()
		local _, guard = setup()
		local calls = 0
		guard:Bind("Test_Event", function()
			calls += 1
		end)
		local p = TestKit.makePlayer()
		for _, n in { 0 / 0, math.huge, 0, 11, 2.5 } do
			guard:_dispatch("Test_Event", p, n)
		end
		expect.equal(calls, 0)
	end)

	-- Requests above the rate limit are dropped; tokens refill over time.
	t.test("rate limit drops spam and refills", function()
		local env, guard = setup()
		local calls = 0
		guard:Bind("Test_Event", function()
			calls += 1
		end)
		local p = TestKit.makePlayer()
		for _ = 1, 10 do
			guard:_dispatch("Test_Event", p, 1)
		end
		expect.equal(calls, 3)
		env.clock += 1
		guard:_dispatch("Test_Event", p, 1)
		expect.equal(calls, 4)
	end)

	-- An Exclusive remote drops a second request while the first is still running.
	t.test("exclusive remote drops overlapping requests", function()
		local _, guard = setup()
		local running = 0
		guard:Bind("Test_Slow", function()
			running += 1
			task.wait(0.1)
			return { ok = true }
		end)
		local p = TestKit.makePlayer()
		local first
		task.spawn(function()
			first = guard:_dispatch("Test_Slow", p)
		end)
		local second = guard:_dispatch("Test_Slow", p)
		expect.equal(second.err, "busy")
		task.wait(0.2)
		expect.truthy(first.ok)
		expect.equal(running, 1)
		expect.truthy(guard:_dispatch("Test_Slow", p).ok) -- free again afterwards
	end)

	-- A handler error is contained and the remote keeps working.
	t.test("handler errors are contained", function()
		local _, guard = setup()
		local fail = true
		guard:Bind("Test_Func", function()
			if fail then
				error("kaboom")
			end
			return { ok = true }
		end)
		local p = TestKit.makePlayer()
		expect.equal(guard:_dispatch("Test_Func", p, "x").err, "server_error")
		fail = false
		expect.truthy(guard:_dispatch("Test_Func", p, "x").ok)
	end)

	-- Remotes must be declared, client-to-server, and bound once.
	t.test("Bind checks declarations", function()
		local _, guard = setup()
		expect.throws(function()
			guard:Bind("Nope", function() end)
		end)
		expect.throws(function()
			guard:Bind("Test_Out", function() end)
		end)
		guard:Bind("Test_Event", function() end)
		expect.throws(function()
			guard:Bind("Test_Event", function() end)
		end)
	end)

	-- Each player has their own rate limit bucket.
	t.test("rate limits are per player", function()
		local _, guard = setup()
		local calls = 0
		guard:Bind("Test_Event", function()
			calls += 1
		end)
		local a, b = TestKit.makePlayer(), TestKit.makePlayer()
		for _ = 1, 5 do
			guard:_dispatch("Test_Event", a, 1)
			guard:_dispatch("Test_Event", b, 1)
		end
		expect.equal(calls, 6)
	end)

	-- CreateAll makes every declared remote exist before anything is fired (clients wait on them).
	t.test("CreateAll creates server-to-client remotes up front", function()
		local env, guard = setup()
		guard:CreateAll()
		expect.truthy(env.remotes.Test_Out)
		expect.truthy(env.remotes.Test_Event)
	end)

	-- All real Core remote declarations bind cleanly against a full Core.
	t.test("all Core remotes bind", function()
		local kit = TestKit.new()
		require(ServerScriptService.Core.CoreRemotes).bind(kit.s)
		expect.truthy(kit.remotes.Core_Click.eventHandler)
		expect.truthy(kit.remotes.Core_OpenMachine.OnServerInvoke)
	end)
end
