--!strict
-- SavedRobots
-- Owner: Person 2 (Combat). Server-only.
--
-- Copies of players' robots, so someone queueing for PvP can fight a real player's robot when nobody
-- suitable is online. A copy is saved when a player joins the PvP queue (at most once a minute) and
-- lasts SavedRobotDays. Copies live in a MemoryStore sorted map (sorted by rating), shared by every
-- server; this server's own copies are also kept in memory, so it works even if MemoryStore is down
-- or Studio has no API access.
--
-- A copy holds only what a fight needs: the robot (filtered name, stats, style, abilities, look), the
-- owner's UserId and display name, and the matchmaking numbers (rating, power, progress).
--
-- Dependencies (SavedRobots.new(deps)), all optional:
--   Store   { Set(key, value, sortKey), Range(minSort, maxSort, count) -> { value } }. May yield and
--           may error. Default: MemoryStoreService sorted map "CombatSavedRobots_v1". false = none.
--   Now     clock for the save throttle (tests)

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)

local P = CombatConfig.Pvp

local SavedRobots = {}
SavedRobots.__index = SavedRobots

-- The MemoryStore sorted map, wrapped as a Store.
function SavedRobots.MemoryStore(name: string?): any
	local map = MemoryStoreService:GetSortedMap(name or "CombatSavedRobots_v1")
	return {
		Set = function(key: string, value: any, sortKey: number)
			map:SetAsync(key, value, P.SavedRobotDays * 86400, sortKey)
		end,
		Range = function(minSort: number, maxSort: number, count: number): { any }
			local items = map:GetRangeAsync(Enum.SortDirection.Ascending, count, { sortKey = minSort }, { sortKey = maxSort })
			local values = {}
			for _, item in items do
				table.insert(values, item.value)
			end
			return values
		end,
	}
end

function SavedRobots.new(deps: any?)
	deps = deps or {}
	local self = setmetatable({}, SavedRobots)
	if deps.Store == nil then
		local ok, store = pcall(SavedRobots.MemoryStore)
		self._store = if ok then store else nil
	else
		self._store = deps.Store or nil
	end
	self._now = deps.Now or os.clock
	self._local = {} :: { [number]: any } -- UserId -> copy saved by this server
	self._savedAt = {} :: { [number]: number }
	self._lastOpponent = {} :: { [number]: number } -- UserId -> UserId of the last copy they fought
	return self
end

-- Saves a copy of the player's robot. fighter: RobotService:GetFighter (unnormalised).
-- entry: the queue entry (Rating, Power, PveCleared, Games). Never yields.
function SavedRobots:Save(player: any, fighter: any, entry: any, ownerName: string?)
	local userId = player.UserId
	local now = self._now()
	if self._savedAt[userId] and now - self._savedAt[userId] < P.SavedRobotSaveEverySeconds then
		return
	end
	self._savedAt[userId] = now
	local copy = {
		UserId = userId,
		OwnerName = ownerName,
		Rating = entry.Rating,
		Power = entry.Power,
		PveCleared = entry.PveCleared,
		Games = entry.Games,
		Fighter = {
			Name = fighter.Name,
			Stats = fighter.Stats,
			Style = fighter.Style,
			Abilities = fighter.Abilities,
			Passive = fighter.Passive,
			Mechanics = fighter.Mechanics or {},
			PowerRating = fighter.PowerRating,
			Visual = fighter.Visual,
		},
	}
	self._local[userId] = copy
	local store = self:_usableStore()
	if store then
		task.spawn(function()
			local ok, err = pcall(store.Set, tostring(userId), copy, entry.Rating)
			if not ok then
				self:_storeFailed("save", err)
			end
		end)
	end
end

-- After a failure (MemoryStore down, or Studio without API access) the shared store rests for a while;
-- this server's own copies still work meanwhile.
function SavedRobots:_usableStore(): any?
	if self._storeDownUntil and self._now() < self._storeDownUntil then
		return nil
	end
	return self._store
end

function SavedRobots:_storeFailed(what: string, err: any)
	self._storeDownUntil = self._now() + 300
	warn(string.format("[SavedRobots] %s failed, using this server's robots only for 5 minutes: %s", what, tostring(err)))
end

local function valid(copy: any): boolean
	return type(copy) == "table" and type(copy.UserId) == "number" and type(copy.Rating) == "number"
		and type(copy.Power) == "number" and type(copy.Fighter) == "table" and type(copy.Fighter.Stats) == "table"
end

-- Finds a copy for a queued player and calls done(copy or nil), possibly later (the lookup may yield).
-- entry: the queue entry, with WaitedSeconds. Uses the same fairness rules as live matchmaking.
function SavedRobots:Find(entry: any, ranked: boolean, compatible: (any, any) -> boolean, score: (any, any) -> number, done: (any?) -> ())
	local userId = entry.Player.UserId
	local window = if ranked then P.MaxRatingWindow else P.SavedRobotCasualRatingWindow
	local function choose(candidates: { any })
		local best, bestScore = nil, math.huge
		local seen = {}
		for _, copy in candidates do
			if valid(copy) and copy.UserId ~= userId and not seen[copy.UserId] then
				seen[copy.UserId] = true
				local other = { Rating = copy.Rating, Power = copy.Power, PveCleared = copy.PveCleared or 0, Games = copy.Games or 0, WaitedSeconds = entry.WaitedSeconds }
				if compatible(entry, other) then
					-- Prefer someone new over the robot they fought last time.
					local s = score(entry, other) + (if self._lastOpponent[userId] == copy.UserId then 10 else 0)
					if s < bestScore then
						best, bestScore = copy, s
					end
				end
			end
		end
		if best then
			self._lastOpponent[userId] = best.UserId
		end
		done(best)
	end
	local nearby = {}
	for _, copy in self._local do
		if math.abs(copy.Rating - entry.Rating) <= window then
			table.insert(nearby, copy)
		end
	end
	local store = self:_usableStore()
	if store == nil then
		choose(nearby)
		return
	end
	task.spawn(function()
		local ok, result = pcall(store.Range, entry.Rating - window, entry.Rating + window, 100)
		if ok and type(result) == "table" then
			for _, copy in result do
				table.insert(nearby, copy)
			end
		elseif not ok then
			self:_storeFailed("lookup", result)
		end
		choose(nearby)
	end)
end

function SavedRobots:RemovePlayer(player: any)
	self._savedAt[player.UserId] = nil
	self._lastOpponent[player.UserId] = nil
	-- The copy itself stays: fighting robots of players who have left is the point.
end

return SavedRobots
