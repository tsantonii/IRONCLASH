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

	  PlayerDataService.SaveNow(player): boolean
	      Saves now and yields until done. True only once the data is known to be stored (false in
	      memory-only mode). For Robux purchases: say "granted" to Roblox only after true.

	  PlayerDataService.SaveTogether(a, b, apply): (ok, err?)
	      For trades. Runs apply() (must not yield; returns true, or false and a reason having changed
	      nothing), then stores both players with the change, or puts both back as they were. Survives a
	      server crash at any point: the next load finishes or undoes it the same way for both
	      (transaction store "PlayerDataTx"). See Service.SaveTogether for how.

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
	txStore: any?, -- where SaveTogether records each joint save's outcome; nil = SaveTogether unavailable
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
local KICK_SAVE_UNSURE = "IRONCLASH couldn't confirm your last save. Please rejoin; your items are safe."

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
		-- (player, area, before, after): an area was put back by a failed SaveTogether. CoreRoot uses it
		-- to send the inventory difference to the client.
		Restored = Signal.new(),
		_txCounter = 0,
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
		-- Outcomes of unfinished joint saves (SaveTogether) found in this player's record: [txId] = decision.
		local resolved: { [string]: string } = {}
		for attempt = 1, deps.loadAttempts do
			local outcome = "error"
			local reason: string? = nil
			local result: PlayerData? = nil
			local pendingId: string? = nil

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

					-- A joint save that didn't finish (server crashed): keep the new data if it was committed,
					-- otherwise go back to the data from before it. Never both, never neither.
					local source = old and old.Data
					if old ~= nil and type(old.Pending) == "table" and type(old.Pending.Id) == "string" then
						local decision = resolved[old.Pending.Id]
						if decision == nil then
							outcome, pendingId = "pending", old.Pending.Id
							return nil
						end
						if decision ~= "committed" then
							source = old.Pending.Prev
						end
					end

					local data: PlayerData
					if old == nil or source == nil then
						data = Schema.default(now)
					else
						local migrated, migrateErr = Schema.migrate(Schema.deepCopy(source))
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

			if outcome == "pending" and pendingId then
				-- Settle the unfinished joint save once (aborting it unless it was committed), then retry now.
				local decision = self:_decide(pendingId, "aborted", { player.UserId })
				if decision then
					resolved[pendingId] = decision
					deps.log(`[PlayerDataService] {key}: settled unfinished joint save {pendingId}: {decision}`)
					continue
				end
				outcome, reason = "error", "couldn't read joint save " .. pendingId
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

--------------------------------------------------------------------------------
-- SaveNow / SaveTogether
--------------------------------------------------------------------------------

local function deepEqual(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- Saves this player's data now and waits for it. True only once it is known to be stored.
-- False in memory-only mode (nothing is ever stored there), if not loaded, or if the save failed.
function Service.SaveNow(self: any, player: PlayerLike): boolean
	local profile = self._profiles[player]
	if profile == nil or not self:IsLoaded(player) or self._deps.store == nil then
		return false
	end
	return self:_save(profile, false)
end

-- Records the outcome of joint save `txId` in the transaction store, unless one is already there.
-- Returns the outcome that stands ("committed" or "aborted"), or nil if the store couldn't be reached.
function Service._decide(self: any, txId: string, want: string, userIds: { number }): string?
	local deps: Deps = self._deps
	if deps.txStore == nil then
		return nil
	end
	for attempt = 1, deps.saveAttempts do
		local decision: string? = nil
		local ok, err = pcall(function()
			deps.txStore:UpdateAsync("Tx_" .. txId, function(old: any)
				if old == "committed" or old == "aborted" then
					decision = old
					return nil
				end
				decision = want
				return want, userIds
			end)
		end)
		if ok and decision then
			return decision
		end
		deps.log(`[PlayerDataService] joint save {txId}: recording "{want}" failed (attempt {attempt}): {tostring(err)}`)
		if attempt < deps.saveAttempts then
			deps.wait(deps.saveRetryDelay)
		end
	end
	return nil
end

-- Undoes what changed from `pre` to `post`, keeping anything else changed since (`current`).
-- Numbers changed both ways keep the other change: current - (post - pre).
local function revert(current: any, pre: any, post: any): any
	if deepEqual(pre, post) then
		return current
	end
	if type(pre) == "number" and type(post) == "number" and type(current) == "number" then
		return current - (post - pre)
	end
	if type(pre) == "table" and type(post) == "table" and type(current) == "table" then
		for k in post do
			current[k] = revert(current[k], pre[k], post[k])
		end
		for k in pre do
			if post[k] == nil then
				current[k] = revert(current[k], pre[k], nil)
			end
		end
		return current
	end
	return Schema.deepCopy(pre)
end

-- Undoes apply()'s changes (pre -> post) in each area, telling listeners (the client view follows).
function Service._restoreChanged(self: any, profile: Profile, pre: PlayerData, post: PlayerData)
	for area, value in pre do
		if not deepEqual(post[area], value) then
			local before = profile.data[area]
			profile.data[area] = revert(Schema.deepCopy(before), value, post[area])
			self.Changed:Fire(profile.player, area)
			self.Restored:Fire(profile.player, area, before, profile.data[area])
		end
	end
end

-- Writes one player's new data together with the data from before the joint save. "ok" | "lost" | "error".
function Service._prepare(self: any, profile: Profile, pre: PlayerData, txId: string, otherUserId: number): string
	local deps: Deps = self._deps
	local snapshot = Schema.deepCopy(profile.data)
	for attempt = 1, deps.saveAttempts do
		local lost = false
		local ok, err = pcall(function()
			deps.store:UpdateAsync(profile.key, function(old: any)
				if type(old) ~= "table" or not SessionLock.stillOwns(old.Session, deps.sessionId) then
					lost = true
					return nil
				end
				lost = false
				return {
					Data = snapshot,
					Session = SessionLock.new(deps.sessionId, deps.now()),
					Pending = { Id = txId, Prev = pre, With = otherUserId },
				},
					{ profile.player.UserId }
			end)
		end)
		if ok then
			return if lost then "lost" else "ok"
		end
		deps.log(`[PlayerDataService] {profile.key}: joint save {txId} write failed (attempt {attempt}): {tostring(err)}`)
		if attempt < deps.saveAttempts then
			deps.wait(deps.saveRetryDelay)
		end
	end
	return "error"
end

--[[
	Changes two players' data together and stores both, or neither. For trades.

	apply() makes the changes through the normal services (it must not yield) and returns true, or
	false and a reason having changed nothing. Returns (true) once both players are stored with the
	change, or (false, reason) with both players' data as before ("not_loaded", "same_player",
	"apply_yielded", "unavailable", "save_failed", or apply's reason).

	How it survives a crash: each player's record is first written with the new data AND the data
	from before (Pending). Then one key in the transaction store is set to "committed": that single
	write is the moment the change happens. A server that later loads a record with Pending looks the
	key up; if it isn't "committed", it marks it "aborted" and loads the data from before. Either way
	both players end up on the same side. Pending is cleared by the next normal save.
]]
function Service.SaveTogether(self: any, a: PlayerLike, b: PlayerLike, apply: () -> (boolean, string?)): (boolean, string?)
	local deps: Deps = self._deps
	if a == b then
		return false, "same_player"
	end
	local function usable(player: PlayerLike): Profile?
		local profile = self._profiles[player]
		if profile == nil or not self:IsLoaded(player) or profile.lockLost or profile.releasing then
			return nil
		end
		return profile
	end
	local pa, pb = usable(a), usable(b)
	if pa == nil or pb == nil then
		return false, "not_loaded"
	end
	-- Hold both saves (autosave, SaveNow) until this is settled. Taken together, without a yield in between.
	while pa.saving or pb.saving do
		deps.wait(0.05)
	end
	if usable(a) ~= pa or usable(b) ~= pb then
		return false, "not_loaded"
	end
	pa.saving, pb.saving = true, true
	local function unlock()
		pa.saving, pb.saving = false, false
	end

	local preA, preB = Schema.deepCopy(pa.data), Schema.deepCopy(pb.data)
	local postA, postB = preA, preB
	-- Undo only what apply() changed, so anything else that happens while the stores are written is kept.
	local function undo()
		self:_restoreChanged(pa, preA, postA)
		self:_restoreChanged(pb, preB, postB)
	end
	local function measure()
		postA, postB = Schema.deepCopy(pa.data), Schema.deepCopy(pb.data)
	end

	local thread = coroutine.create(apply)
	local ran, applied, why = coroutine.resume(thread)
	measure()
	if coroutine.status(thread) ~= "dead" then
		pcall(task.cancel, thread)
		undo()
		unlock()
		deps.log("[PlayerDataService] SaveTogether: apply yielded; nothing changed")
		return false, "apply_yielded"
	end
	if not ran or applied ~= true then
		undo()
		unlock()
		if not ran then
			deps.log(`[PlayerDataService] SaveTogether: apply errored: {tostring(applied)}`)
			return false, "failed"
		end
		return false, if type(why) == "string" then why else "failed"
	end

	if deps.store == nil then
		-- Memory-only mode: nothing is stored, so there is nothing to keep in step.
		unlock()
		return true, nil
	end
	if deps.txStore == nil then
		undo()
		unlock()
		return false, "unavailable"
	end

	self._txCounter += 1
	local txId = `{deps.sessionId}-{self._txCounter}`
	local userIds = { pa.player.UserId, pb.player.UserId }
	local stepA = self:_prepare(pa, preA, txId, pb.player.UserId)
	local stepB = if stepA == "ok" then self:_prepare(pb, preB, txId, pa.player.UserId) else "skipped"

	local decision: string? = nil
	if stepA == "ok" and stepB == "ok" then
		decision = self:_decide(txId, "committed", userIds)
	end
	if decision == nil then
		decision = self:_decide(txId, "aborted", userIds)
	end
	if decision == nil and stepA ~= "ok" then
		-- Nothing was prepared for A, and B was never written: aborting is safe without a record.
		decision = "aborted"
	end

	if decision == "committed" then
		unlock()
		-- Clear Pending. If this fails, the next save (or a load elsewhere) settles it as committed.
		self:_save(pa, false)
		self:_save(pb, false)
		return true, nil
	end

	if decision == "aborted" then
		undo()
		for _, pair in { { pa, stepA }, { pb, stepB } } do
			local profile = pair[1]
			if pair[2] == "lost" then
				profile.lockLost = true
				deps.log(`[PlayerDataService] {profile.key}: session lock lost during joint save {txId}`)
				if not self._left[profile.player] then
					profile.player:Kick(KICK_LOCK_LOST)
				end
			end
		end
		unlock()
		-- Store the data from before (clears Pending). Kicks anyone whose lock was lost.
		self:_save(pa, false)
		self:_save(pb, false)
		return false, "save_failed"
	end

	-- The outcome couldn't be recorded either way. Stop both sessions WITHOUT saving: the saved records
	-- still carry Pending, and the next load settles them the same way for both players.
	unlock()
	for _, profile in { pa, pb } do
		profile.lockLost = true
		if not self._left[profile.player] then
			profile.player:Kick(KICK_SAVE_UNSURE)
		end
	end
	deps.log(`[PlayerDataService] joint save {txId}: outcome unknown; both players stopped without saving`)
	return false, "save_failed"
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
local TX_STORE_NAME = "PlayerDataTx" -- outcomes of joint saves (SaveTogether)
local STUDIO_TX_STORE_NAME = "PlayerDataTx_Studio"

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
	if service._deps.store ~= nil then
		local ok, txStore = pcall(function()
			local RunService = game:GetService("RunService")
			return game:GetService("DataStoreService"):GetDataStore(if RunService:IsStudio() then STUDIO_TX_STORE_NAME else TX_STORE_NAME)
		end)
		service._deps.txStore = if ok then txStore else nil
	end
	service:Start(game:GetService("Players"), PlayerDataService.AUTOSAVE_INTERVAL)
end

-- Saves the player's data now (yields). True only once it is known to be stored. For Robux purchases:
-- tell Roblox "granted" only after this returns true. Always false in memory-only mode.
function PlayerDataService.SaveNow(player: Player): boolean
	return getShared():SaveNow(player)
end

-- Changes two players' data together and stores both or neither (yields). For trades: see Service.SaveTogether.
function PlayerDataService.SaveTogether(a: Player, b: Player, apply: () -> (boolean, string?)): (boolean, string?)
	return getShared():SaveTogether(a, b, apply)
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
