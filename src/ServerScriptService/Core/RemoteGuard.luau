--!strict
--[[
	RemoteGuard
	Owner: Person 1 (Core). Every area binds its client -> server remotes through this.

	Before your handler runs, RemoteGuard has already:
	  1. checked the caller is a real Player,
	  2. applied the remote's per-player rate limit (Definitions[name].Rate),
	  3. validated argument count, types, sizes and ranges (Definitions[name].Args),
	  4. dropped overlapping requests for Exclusive remotes,
	and it runs your handler in pcall so one bad request can't break the remote.
	Rejections are recorded in the SuspicionLog (never punished automatically).

	Your handler still must check OWNERSHIP (does this player own that Uid?) and
	never accept amounts/prices/results from the client.

	Usage (server):
	  local RemoteGuard = require(ServerScriptService.Core.RemoteGuard)
	  RemoteGuard.Bind("Combat_RequestMatch", function(player, robotId) ... end)
	  RemoteGuard.Fire(player, "Combat_MatchStarted", payload)
	  RemoteGuard.FireAll("Core_ModifiersChanged", payload)

	For RemoteFunctions the handler's return value is sent back. A rejected request
	returns { ok = false, err = "rate_limited" | "bad_request" | "busy" | "server_error" }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Validate = require(ReplicatedStorage.Shared.Validate)
local RateLimiter = require(script.Parent.RateLimiter)

local Guard = {}
Guard.__index = Guard

export type Deps = {
	definitions: { [string]: any },
	getRemote: (name: string) -> any, -- Net.server in the game; fakes in tests
	clock: () -> number,
	log: (string) -> (),
	suspicion: any, -- SuspicionLog instance
	isPlayer: (any) -> boolean,
}

local function reject(code: string)
	return { ok = false, err = code }
end

function Guard.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_bound = {} :: { [string]: { handler: (...any) -> ...any, limiter: any, def: any } },
		_inFlight = {} :: { [string]: { [any]: boolean } },
	}, Guard)
end

function Guard.Bind(self: any, name: string, handler: (player: Player, ...any) -> ...any)
	local def = self._deps.definitions[name]
	assert(def ~= nil, `RemoteGuard: "{name}" is not declared in Remotes.Definitions`)
	assert(def.From == "Client", `RemoteGuard: "{name}" is not a client -> server remote`)
	assert(def.Rate ~= nil, `RemoteGuard: "{name}" has no Rate`)
	assert(self._bound[name] == nil, `RemoteGuard: "{name}" is already bound`)
	assert(type(handler) == "function", "RemoteGuard: handler must be a function")

	self._bound[name] = {
		handler = handler,
		limiter = RateLimiter.new(def.Rate.Capacity, def.Rate.PerSecond, self._deps.clock),
		def = def,
	}
	self._inFlight[name] = {}

	local remote = self._deps.getRemote(name)
	if def.Kind == "Function" then
		remote.OnServerInvoke = function(player, ...)
			return self:_dispatch(name, player, ...)
		end
	else
		remote.OnServerEvent:Connect(function(player, ...)
			self:_dispatch(name, player, ...)
		end)
	end
end

-- Runs all checks then the handler. Public for tests; the game only reaches it through a remote.
function Guard._dispatch(self: any, name: string, player: any, ...: any): any
	local entry = self._bound[name]
	if entry == nil or not self._deps.isPlayer(player) then
		return reject("bad_request")
	end
	local suspicion = self._deps.suspicion

	if not entry.limiter:Take(player) then
		suspicion:Record(player, "RateLimited:" .. name)
		return reject("rate_limited")
	end

	local argCount = select("#", ...)
	local args = { ... }
	local valid = Validate.args(entry.def.Args or {}, args, argCount)
	if not valid then
		suspicion:Record(player, "BadPayload:" .. name)
		return reject("bad_request")
	end

	local inFlight = self._inFlight[name]
	if entry.def.Exclusive then
		if inFlight[player] then
			suspicion:Record(player, "Concurrent:" .. name)
			return reject("busy")
		end
		inFlight[player] = true
	end

	local ok, result = pcall(entry.handler, player, table.unpack(args, 1, argCount))

	if entry.def.Exclusive then
		inFlight[player] = nil
	end
	if not ok then
		self._deps.log(`[RemoteGuard] {name} handler error: {tostring(result)}`)
		return reject("server_error")
	end
	return result
end

function Guard.Fire(self: any, player: Player, name: string, ...: any)
	local def = self._deps.definitions[name]
	assert(def ~= nil and def.From == "Server" and def.Kind == "Event", `RemoteGuard.Fire: "{name}" is not a server event`)
	self._deps.getRemote(name):FireClient(player, ...)
end

function Guard.FireAll(self: any, name: string, ...: any)
	local def = self._deps.definitions[name]
	assert(def ~= nil and def.From == "Server" and def.Kind == "Event", `RemoteGuard.FireAll: "{name}" is not a server event`)
	self._deps.getRemote(name):FireAllClients(...)
end

-- Creates every declared remote up front, so clients can find server -> client
-- remotes before the server first fires them. Called once by CoreRoot.start.
function Guard.CreateAll(self: any)
	for name in self._deps.definitions do
		self._deps.getRemote(name)
	end
end

-- Drops per-player state. Call on PlayerRemoving.
function Guard.Forget(self: any, player: any)
	for _, entry in self._bound do
		entry.limiter:Forget(player)
	end
	for _, set in self._inFlight do
		set[player] = nil
	end
end

--------------------------------------------------------------------------------
-- Module API (shared instance from CoreRoot)
--------------------------------------------------------------------------------

local RemoteGuard = { new = Guard.new, Class = Guard }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().remoteGuard
end

function RemoteGuard.Bind(name: string, handler: (Player, ...any) -> ...any)
	shared():Bind(name, handler)
end

function RemoteGuard.Fire(player: Player, name: string, ...: any)
	shared():Fire(player, name, ...)
end

function RemoteGuard.FireAll(name: string, ...: any)
	shared():FireAll(name, ...)
end

return RemoteGuard
