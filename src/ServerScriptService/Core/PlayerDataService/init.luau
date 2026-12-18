--!strict
--[[
	PlayerDataService
	Owner: Person 1 (Core)
	Contract: SHARED_CONTRACTS.md section 2 and 3

	The only code that reads or writes player data in DataStores.

	Public API (server only):
	  PlayerDataService.Start()
	      Call once, from CoreBootstrap. Loads players as they join, autosaves, saves on leave and shutdown.

	  PlayerDataService.WaitForData(player): PlayerData?
	      Yields until the player's data is loaded. Returns a read-only snapshot (frozen copy),
	      or nil if the player left or their data failed to load.

	  PlayerDataService.Update(player, area, fn)
	      Replaces one top-level area ("Currencies", "Inventory", "Robots", "Progression", "Stats").
	      fn receives a copy of the current area table and must return the new table.
	      fn must not yield. Errors if data isn't loaded, the area is unknown, or the result can't be saved.
	      Only the area's owner calls this for that area (see SHARED_CONTRACTS.md).
	      Area list and owners: Schema.AREAS.

	  PlayerDataService.GetArea(player, area): table?
	      Non-yielding read-only snapshot of one area; nil if not loaded.

	  PlayerDataService.IsLoaded(player): boolean

	  PlayerDataService.OnLoaded(fn(player)) / OnChanged(fn(player, area)): Connection
	      Fired after a player's data loads / after every successful Update.

	  PlayerDataService.OnReleasing(fn(player)): Connection
	      Runs when a loaded player is leaving (or the server is shutting down), BEFORE their final save,
	      while Update still works. Use it to record anything that must not be lost on leave
	      (e.g. combat records a forfeit). Handlers run one after another; each gets up to
	      RELEASE_HOOK_TIMEOUT seconds, and an error or timeout is logged and never blocks the save.
	      Runs at most once per session. Keep handlers quick and don't start new work for the player.

	Safety:
	  * Keys are "User_<UserId>" and every write passes {UserId}, for right-to-be-forgotten deletion.
	  * A session lock stops two servers from owning the same player's data at once.
	  * If data can't be loaded safely, the player is kicked instead of being given blank data
	    (blank data would overwrite their real save).
	  * In Studio without API access, data lives in memory only and is never saved.
]]

local Schema = require(script.Schema)
local SessionLock = require(script.SessionLock)
local Signal = require(game:GetService("ReplicatedStorage").Shared.Signal)

export type PlayerData = { [string]: any }

-- Anything with UserId, Kick and Name (a real Player, or a stub in tests).
type PlayerLike = any

export type Deps = {
	store: any?, -- a DataStore (or test stub) with UpdateAsync; nil = memory-only mode
	sessionId: string,
	now: () -> number,
	wait: (seconds: number) -> (),
	log: (message: string) -> (),
	loadAttempts: number,
	loadRetryDelay: number,
	saveAttempts: number,
	saveRetryDelay: number,
}

type Status = "loading" | "loaded" | "failed"

type Profile = {
	player: PlayerLike,
	key: string,
	data: PlayerData,
	saving: boolean,
	releasing: boolean,
	lockLost: boolean,
}

local KICK_LOAD_FAILED = "IRONCLASH couldn't load your data safely. Please rejoin in a minute."
local KICK_LOCK_LOST = "Your IRONCLASH data was opened on another server. Please rejoin."

local Service = {}
Service.__index = Service

local function keyFor(player: PlayerLike): string
	return "User_" .. tostring(player.UserId)
end

local function new(deps: Deps)
	local self = setmetatable({
		_deps = deps,
		_status = {} :: { [PlayerLike]: Status },
		_profiles = {} :: { [PlayerLike]: Profile },
		_waiters = {} :: { [PlayerLike]: { thread } },
		_left = {} :: { [PlayerLike]: boolean },
		_started = false,
		_releasingHooks = {} :: { { fn: (PlayerLike) -> () } },
		Loaded = Signal.new(), -- (player)
		Changed = Signal.new(), -- (player, area)
	}, Service)
	return self
end

-- Seconds each OnReleasing handler may take before the final save goes ahead without it.
Service.RELEASE_HOOK_TIMEOUT = 5

-- Registers fn(player), run before a leaving player's final save. Returns a connection with Disconnect.
function Service.OnReleasing(self: any, fn: (PlayerLike) -> ())
	assert(type(fn) == "function", "OnReleasing expects a function")
	local hook = { fn = fn }
	table.insert(self._releasingHooks, hook)
	local connection = { Connected = true } :: any
	function connection.Disconnect(conn: any)
		if not conn.Connected then
			return
		end
		conn.Connected = false
		local index = table.find(self._releasingHooks, hook)
		if index then
			table.remove(self._releasingHooks, index)
		end
	end
	return connection
end

-- Runs every OnReleasing handler for this player, one at a time, each with a time limit.
function Service._runReleasingHooks(self: any, player: PlayerLike)
	local deps: Deps = self._deps
	for _, hook in table.clone(self._releasingHooks) do
		local done = false
		task.spawn(function()
			local ok, err = pcall(hook.fn, player)
			if not ok then
				deps.log(`[PlayerDataService] {keyFor(player)}: OnReleasing handler failed: {tostring(err)}`)
			end
			done = true
		end)
		local waited = 0
		while not done and waited < Service.RELEASE_HOOK_TIMEOUT do
			deps.wait(0.05)
			waited += 0.05
		end
		if not done then
			deps.log(`[PlayerDataService] {keyFor(player)}: OnReleasing handler timed out; saving without it`)
		end
	end
end

function Service._wake(self: any, player: PlayerLike)
	local waiters = self._waiters[player]
	self._waiters[player] = nil
	if waiters then
		for _, thread in waiters do
			task.spawn(thread)
		end
	end
end

-- Loads a player's data. Normally called from PlayerAdded.
function Service._load(self: any, player: PlayerLike)
	local deps: Deps = self._deps
	self._left[player] = nil
	self._status[player] = "loading"

	local key = keyFor(player)
	local loaded: PlayerData? = nil

	if deps.store == nil then
		loaded = Schema.default(deps.now())
	else
		for attempt = 1, deps.loadAttempts do
			local outcome = "error"
			local reason: string? = nil
			local result: PlayerData? = nil

			local ok, callErr = pcall(function()
				deps.store:UpdateAsync(key, function(old: any)
					local now = deps.now()
					if old ~= nil and type(old) ~= "table" then
						outcome, reason = "invalid", "saved value is not a table"
						return nil
					end
					if old ~= nil and not SessionLock.canAcquire(old.Session, deps.sessionId, now) then
						outcome = "locked"
						return nil
					end

					local data: PlayerData
					if old == nil or old.Data == nil then
						data = Schema.default(now)
					else
						local migrated, migrateErr = Schema.migrate(Schema.deepCopy(old.Data))
						if not migrated then
							outcome, reason = "invalid", migrateErr
							return nil
						end
						data = migrated
					end
					Schema.reconcile(data, Schema.default(now))
					data.Stats.LastJoin = now

					outcome, result = "ok", data
					return { Data = data, Session = SessionLock.new(deps.sessionId, now) }, { player.UserId }
				end)
			end)
			if not ok then
				outcome, reason = "error", tostring(callErr)
			end

			if outcome == "ok" then
				loaded = result
				break
			elseif outcome == "invalid" then
				deps.log(`[PlayerDataService] {key}: refusing to load: {reason}`)
				break
			else
				deps.log(`[PlayerDataService] {key}: load attempt {attempt} {outcome}{reason and (": " .. reason) or ""}`)
				if attempt < deps.loadAttempts and not self._left[player] then
					deps.wait(deps.loadRetryDelay)
				end
			end
			if self._left[player] then
				break
			end
		end
	end

	if loaded == nil then
		self._status[player] = "failed"
		self:_wake(player)
		if not self._left[player] then
			player:Kick(KICK_LOAD_FAILED)
		end
		return
	end

	local profile: Profile = {
		player = player,
		key = key,
		data = loaded,
		saving = false,
		releasing = false,
		lockLost = false,
	}
	self._profiles[player] = profile
	self._status[player] = "loaded"
	self:_wake(player)

	if self._left[player] then
		-- They left while we were loading: give the lock back straight away.
		self:_release(player)
	else
		self.Loaded:Fire(player)
	end
end

-- Saves one profile. If release is true, also drops the session lock.
-- Returns true if the data is safely stored (or there is nothing to store).
function Service._save(self: any, profile: Profile, release: boolean): boolean
	local deps: Deps = self._deps
	if deps.store == nil then
		return true
	end
	if profile.lockLost then
		return false
	end
	while profile.saving do
		deps.wait(0.1)
	end
	profile.saving = true

	-- Record when this player was last known to be here (offline earnings use it).
	if type(profile.data.Stats) == "table" then
		profile.data.Stats.LastSeen = deps.now()
	end
	local snapshot = Schema.deepCopy(profile.data)
	local userIds = { profile.player.UserId }
	local saved = false

	for attempt = 1, deps.saveAttempts do
		local lost = false
		local ok, err = pcall(function()
			deps.store:UpdateAsync(profile.key, function(old: any)
				if type(old) ~= "table" or not SessionLock.stillOwns(old.Session, deps.sessionId) then
					lost = true
					return nil
				end
				lost = false
				local session = if release then nil else SessionLock.new(deps.sessionId, deps.now())
				return { Data = snapshot, Session = session }, userIds
			end)
		end)
		if ok and lost then
			profile.lockLost = true
			deps.log(`[PlayerDataService] {profile.key}: session lock lost, not saving`)
			break
		elseif ok then
			saved = true
			break
		else
			deps.log(`[PlayerDataService] {profile.key}: save attempt {attempt} failed: {tostring(err)}`)
			if attempt < deps.saveAttempts then
				deps.wait(deps.saveRetryDelay)
			end
		end
	end

	profile.saving = false
	if profile.lockLost and self._profiles[profile.player] == profile and not self._left[profile.player] then
		profile.player:Kick(KICK_LOCK_LOST)
	end
	return saved
end

-- Final save and lock release. Normally called from PlayerRemoving.
function Service._release(self: any, player: PlayerLike)
	local profile = self._profiles[player]
	if profile == nil then
		self._left[player] = true
		-- Still loading: _load sees _left and releases when it finishes.
		if self._status[player] ~= "loading" then
			self._status[player] = nil
			self:_wake(player)
		end
		return
	end
	if profile.releasing then
		-- Another caller (PlayerRemoving vs BindToClose) is already releasing; wait for it.
		while self._profiles[player] == profile do
			self._deps.wait(0.1)
		end
		return
	end
	profile.releasing = true
	-- Let other systems write last-moment results (e.g. a combat forfeit) while Update still works.
	-- Skipped if the player left during loading: they never got to do anything.
	if not self._left[player] then
		self:_runReleasingHooks(player)
	end
	self._left[player] = true
	self:_save(profile, true)
	if self._profiles[player] == profile then
		self._profiles[player] = nil
		self._status[player] = nil
	end
	self:_wake(player)
end

-- Saves every loaded player (autosave). Keeps their locks.
function Service._saveAll(self: any)
	for _, profile in self._profiles do
		task.spawn(function()
			self:_save(profile, false)
		end)
	end
end

function Service.WaitForData(self: any, player: PlayerLike): PlayerData?
	while self._status[player] == "loading" do
		local waiters = self._waiters[player]
		if waiters == nil then
			waiters = {}
			self._waiters[player] = waiters
		end
		table.insert(waiters, coroutine.running())
		coroutine.yield()
	end
	local profile = self._profiles[player]
	if profile == nil or self._status[player] ~= "loaded" or self._left[player] then
		return nil
	end
	return Schema.frozenCopy(profile.data)
end

function Service.Update(self: any, player: PlayerLike, area: string, fn: (any) -> any)
	if Schema.AREAS[area] == nil then
		error(`PlayerDataService.Update: unknown area "{tostring(area)}"`, 2)
	end
	if type(fn) ~= "function" then
		error("PlayerDataService.Update: fn must be a function", 2)
	end
	local profile = self._profiles[player]
	if profile == nil or self._status[player] ~= "loaded" or self._left[player] then
		error(`PlayerDataService.Update: data for {tostring(player and player.Name)} is not loaded`, 2)
	end
	if profile.lockLost then
		error("PlayerDataService.Update: this server no longer owns this player's data", 2)
	end

	local thread = coroutine.create(fn)
	local ok, result = coroutine.resume(thread, Schema.deepCopy(profile.data[area]))
	if coroutine.status(thread) ~= "dead" then
		error(`PlayerDataService.Update: fn for "{area}" must not yield`, 2)
	end
	if not ok then
		error(`PlayerDataService.Update: fn for "{area}" errored: {tostring(result)}`, 2)
	end
	if type(result) ~= "table" then
		error(`PlayerDataService.Update: fn for "{area}" must return a table`, 2)
	end
	local storable, why = Schema.isStorable(result)
	if not storable then
		error(`PlayerDataService.Update: "{area}" can't be saved: {why}`, 2)
	end
	profile.data[area] = Schema.deepCopy(result)
	self.Changed:Fire(player, area)
end

function Service.IsLoaded(self: any, player: PlayerLike): boolean
	return self._profiles[player] ~= nil and self._status[player] == "loaded" and not self._left[player]
end

-- Read-only snapshot of one area, without yielding. nil if not loaded.
function Service.GetArea(self: any, player: PlayerLike, area: string): any
	if Schema.AREAS[area] == nil then
		error(`PlayerDataService.GetArea: unknown area "{tostring(area)}"`, 2)
	end
	if not self:IsLoaded(player) then
		return nil
	end
	return Schema.frozenCopy(self._profiles[player].data[area])
end

-- CORE-INTERNAL: the live area table, no copy. Callers must never modify it.
-- Used only on hot paths inside Core (e.g. every click) to avoid copying.
function Service._peek(self: any, player: PlayerLike, area: string): any
	if not self:IsLoaded(player) then
		return nil
	end
	return self._profiles[player].data[area]
end

-- Starts the service against real Roblox players. Call once.
function Service.Start(self: any, players: Players, autosaveInterval: number)
	if self._started then
		return
	end
	self._started = true

	players.PlayerAdded:Connect(function(player)
		self:_load(player)
	end)
	for _, player in players:GetPlayers() do
		task.spawn(function()
			self:_load(player)
		end)
	end
	players.PlayerRemoving:Connect(function(player)
		self:_release(player)
	end)

	task.spawn(function()
		while true do
			task.wait(autosaveInterval)
			self:_saveAll()
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in self._profiles do
			pending += 1
			task.spawn(function()
				self:_release(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

--------------------------------------------------------------------------------
-- Module API: a single shared service for the game, plus `new` for tests.
--------------------------------------------------------------------------------

local PlayerDataService = {}

PlayerDataService.new = new
PlayerDataService.AUTOSAVE_INTERVAL = 60

local STORE_NAME = "PlayerData"
local STUDIO_STORE_NAME = "PlayerData_Studio" -- Studio tests never touch live player data

-- Returns the DataStore, or nil if DataStores can't be used here (e.g. Studio without API access).
local function resolveStore(): any?
	local RunService = game:GetService("RunService")
	local DataStoreService = game:GetService("DataStoreService")
	local name = if RunService:IsStudio() then STUDIO_STORE_NAME else STORE_NAME

	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if not ok then
		warn(`[PlayerDataService] DataStores unavailable ({store}). Data will NOT be saved.`)
		return nil
	end
	if RunService:IsStudio() then
		local probeOk, probeErr = pcall(function()
			store:GetAsync("__probe")
		end)
		if not probeOk then
			warn(
				`[PlayerDataService] DataStores unavailable in Studio ({probeErr}). `
					.. "Data will NOT be saved. Enable Game Settings > Security > Enable Studio Access to API Services to test saving."
			)
			return nil
		end
	end
	return store
end

local sharedService: any = nil

local function getShared()
	if sharedService == nil then
		local HttpService = game:GetService("HttpService")
		sharedService = new({
			store = nil,
			sessionId = HttpService:GenerateGUID(false),
			now = os.time,
			wait = function(seconds)
				task.wait(seconds)
			end,
			log = function(message)
				warn(message)
			end,
			loadAttempts = 6,
			loadRetryDelay = 5,
			saveAttempts = 3,
			saveRetryDelay = 2,
		})
	end
	return sharedService
end

function PlayerDataService.Start()
	local service = getShared()
	if service._started then
		return
	end
	service._deps.store = resolveStore()
	service:Start(game:GetService("Players"), PlayerDataService.AUTOSAVE_INTERVAL)
end

function PlayerDataService.WaitForData(player: Player): PlayerData?
	return getShared():WaitForData(player)
end

function PlayerDataService.Update(player: Player, area: string, fn: (any) -> any)
	getShared():Update(player, area, fn)
end

function PlayerDataService.GetArea(player: Player, area: string): any
	return getShared():GetArea(player, area)
end

function PlayerDataService.IsLoaded(player: Player): boolean
	return getShared():IsLoaded(player)
end

function PlayerDataService.OnLoaded(fn: (Player) -> ())
	return getShared().Loaded:Connect(fn)
end

function PlayerDataService.OnChanged(fn: (Player, string) -> ())
	return getShared().Changed:Connect(fn)
end

function PlayerDataService.OnReleasing(fn: (Player) -> ())
	return getShared():OnReleasing(fn)
end

-- CORE-INTERNAL: the shared service instance, used by CoreRoot to wire other services.
function PlayerDataService._getShared()
	return getShared()
end

return PlayerDataService
