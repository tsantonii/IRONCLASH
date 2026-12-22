-- TestKit: builds an isolated Core (all services) with fakes, for unit tests.
-- Nothing touches DataStores, real players, real remotes or the real clock.
--
--   local kit = TestKit.new({ seed = 1, pools = ..., clickConfig = ..., getPolicy = ... })
--   local p = kit:join()                 -- fake player with loaded data
--   kit.clock += 0.12                    -- os.clock used by clicks/rate limits
--   kit.time += 60                       -- os.time used by boosts/timestamps
--   kit.s.currency:Add(p, "Scrap", 10, "Test")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = ServerScriptService.Core
local PlayerDataService = require(Core.PlayerDataService)
local CoreRoot = require(Core.CoreRoot)
local Definitions = require(ReplicatedStorage.Remotes.Definitions)

local TestKit = {}
TestKit.__index = TestKit

local nextUserId = 5000

function TestKit.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = TestKit.deepCopy(v)
	end
	return setmetatable(copy, getmetatable(value))
end

local function makeRemote(name)
	local remote = { Name = name, fired = {}, firedAll = {}, eventHandler = nil, OnServerInvoke = nil }
	remote.OnServerEvent = {
		Connect = function(_, fn)
			remote.eventHandler = fn
		end,
	}
	function remote:FireClient(player, ...)
		table.insert(self.fired, { player = player, args = table.pack(...) })
	end
	function remote:FireAllClients(...)
		table.insert(self.firedAll, table.pack(...))
	end
	return remote
end

function TestKit.new(opts)
	opts = opts or {}
	local self = setmetatable({ clock = 1000, time = 1700000000, logs = {}, remotes = {}, uidCounter = 0 }, TestKit)

	self.data = PlayerDataService.new({
		store = nil, -- memory only
		sessionId = "test",
		now = function()
			return self.time
		end,
		wait = function() end,
		log = function(m)
			table.insert(self.logs, m)
		end,
		loadAttempts = 1,
		loadRetryDelay = 0,
		saveAttempts = 1,
		saveRetryDelay = 0,
	})

	self.s = CoreRoot.build({
		data = self.data,
		now = function()
			return self.time
		end,
		clock = function()
			return self.clock
		end,
		rng = Random.new(opts.seed or 1),
		uid = function()
			self.uidCounter += 1
			return string.format("UID-%06d", self.uidCounter)
		end,
		log = function(m)
			table.insert(self.logs, m)
		end,
		wait = function() end,
		getPolicy = opts.getPolicy or function()
			return { ArePaidRandomItemsRestricted = false, IsPaidItemTradingAllowed = true }
		end,
		serialStore = nil,
		isConnected = function(player)
			return player.Presence ~= "Loading"
		end,
		isPlayer = function(v)
			return type(v) == "table" and v.__fakePlayer == true
		end,
		getRemote = function(name)
			local r = self.remotes[name]
			if r == nil then
				r = makeRemote(name)
				self.remotes[name] = r
			end
			return r
		end,
		definitions = opts.definitions or Definitions,
		pools = opts.pools,
		clickConfig = opts.clickConfig,
		requireStation = opts.requireStation,
		testerGrants = opts.testerGrants,
	})
	return self
end

function TestKit.makePlayer()
	nextUserId += 1
	local player = { __fakePlayer = true, UserId = nextUserId, Name = "Bot" .. nextUserId, Presence = "Connected" }
	function player:Kick(message)
		self.kicked = message
	end
	return player
end

-- Creates a fake player and loads their (default) data.
function TestKit:join(player)
	player = player or TestKit.makePlayer()
	self.data:_load(player)
	return player
end

function TestKit:give(player, currency, amount)
	local ok, err = self.s.currency:Add(player, currency, amount, "Test")
	assert(ok, err)
end

-- Grants a valid component for tests and returns it.
function TestKit:grant(player, definitionId, rarity)
	local c, err = self.s.inventory:GrantSpecific(player, definitionId or "Shell_Mk1", rarity or "Common", "Test")
	assert(c, err)
	return c
end

return TestKit
