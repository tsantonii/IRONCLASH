--!strict
--[[
	LeaderboardService
	Owner: Person 4 (Economy and Progression). Boards and prizes: Config.Leaderboards.

	Weekly, seasonal and all-time boards shared by every server. Scores come only from server code. Every
	score here can only go up within its period, so a late write from an old server never lowers one.

	  service:Get(boardId) -> { Id, DisplayName, ValueName, Entries, UpdatedAt?, EndsAt? }?   cached, no yields
	      Entries = { { Rank, UserId, Name, Value } }    "Global" = Person 2's ranked board, with Division
	  service:AddPoints(player, points)          weekly points
	  service:SubmitSeason(player, key, total)   Event Tokens earned this season
	  service:SubmitAllTime(player, slow?)       call when data changed; writes only what improved.
	                                             slow = true: the boards marked Slow instead (once a minute)
	  service:PlayerWeek(player) -> { Points, EndsAt }?
	  service:Flush(all?) / :RefreshNext() / :Settle(player)   yield; run by ProgressionBootstrap's loops

	Weekly reset: Monday 00:00 UTC. Saved as Progression.Weekly = { Week, Points, Due = { { Week, Points } } }.
	When a week ends it moves to Due; once its board has settled, the prize is paid the next time the player
	is here, even weeks later. Lifetime stats live elsewhere and are never reset.
	Notice: { Type = "WeeklyPrize", Week, Rank?, Points, Granted }.

	Stores are keyed by UserId (right-to-be-forgotten requests: delete that key in every store listed in
	documentation/ECONOMY.md). Studio test players (UserId <= 0) are never written.
]]

local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local DAY = 86400
local WEEK = 7 * DAY
local MAX_DUE = 8

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Leaderboards
	season: (number) -> any?, -- SeasonClock
	-- { Raise(userId, value), Top(count) -> { { UserId, Value } } }, or nil if DataStores can't be used. May yield and error.
	store: (name: string) -> any?,
	getNames: (userIds: { number }) -> { [number]: string }, -- may yield
	global: () -> any?, -- Combat's Leaderboard:Get()
	notify: (player: any, payload: any) -> (),
}

-- Weeks since Monday 1969-12-29 (1970-01-01 was a Thursday).
local function weekOf(now: number): number
	return math.floor((math.floor(now / DAY) + 3) / 7)
end

local function weekStart(week: number): number
	return week * WEEK - 3 * DAY
end

local function weeklyStore(config: any, week: number): string
	return config.Boards.Weekly.Store .. "_" .. week
end

function Class.new(deps: Deps)
	local order = {}
	for id in deps.config.Boards do
		table.insert(order, id)
	end
	table.sort(order, function(a, b)
		return deps.config.Boards[a].Order < deps.config.Boards[b].Order
	end)
	return setmetatable({
		_deps = deps,
		_order = order,
		_pending = {} :: { [string]: { [number]: number } }, -- [store name][UserId] = value not written yet
		_stores = {} :: { [string]: any },
		_names = {} :: { [number]: string },
		_entries = {} :: { [string]: any }, -- [board id] = { Store, Entries, UpdatedAt }
		_final = {} :: { [number]: { [number]: number } }, -- [week][UserId] = rank, read once after the week settled
		_next = 0,
		_wanted = nil :: string?, -- a board somebody opened before this server had read it
		_settling = {} :: { [any]: boolean },
		_flushing = false,
	}, Class)
end

function Class._store(self: any, name: string): any?
	local store = self._stores[name]
	if store == nil then
		store = self._deps.store(name)
		self._stores[name] = store
	end
	return store
end

function Class._submit(self: any, storeName: string, player: any, value: number)
	local userId = player.UserId
	if userId <= 0 or value <= 0 then
		return
	end
	local pending = self._pending[storeName]
	if pending == nil then
		pending = {}
		self._pending[storeName] = pending
	end
	pending[userId] = math.max(pending[userId] or 0, math.floor(value))
	self._names[userId] = player.DisplayName or player.Name
end

-- The player's record for this week. Moves a finished week to Due first.
function Class._rollWeek(self: any, player: any): any
	local core = self._deps.core
	local week = weekOf(core.now())
	local record = core.area(player, "Progression").Weekly
	if record ~= nil and record.Week == week then
		return record
	end
	core.update(player, "Progression", function(p)
		local old = p.Weekly
		local due = old and old.Due or {}
		if old and old.Points > 0 then
			table.insert(due, { Week = old.Week, Points = old.Points })
			while #due > MAX_DUE do
				table.remove(due, 1)
			end
		end
		p.Weekly = { Week = week, Points = 0, Due = due }
		return p
	end)
	return core.area(player, "Progression").Weekly
end

function Class.AddPoints(self: any, player: any, points: number)
	local core = self._deps.core
	if points <= 0 or not core.isLoaded(player) then
		return
	end
	local record = self:_rollWeek(player)
	local total = record.Points + points
	core.update(player, "Progression", function(p)
		p.Weekly.Points = total
		return p
	end)
	self:_submit(weeklyStore(self._deps.config, record.Week), player, total)
end

function Class.SubmitSeason(self: any, player: any, key: string, total: number)
	self:_submit(self._deps.config.Boards.Season.Store .. "_" .. key, player, total)
end

function Class.SubmitAllTime(self: any, player: any, slow: boolean?)
	local core = self._deps.core
	if not core.isLoaded(player) then
		return
	end
	local read = Metrics.reader(core, player)
	local sent = core.area(player, "Progression").Boards or {}
	local improved = {}
	for id, board in self._deps.config.Boards do
		if board.Period == "AllTime" and (board.Slow == true) == (slow == true) then
			local value = read(board.Metric)
			if value > (sent[id] or 0) then
				improved[id] = value
			end
		end
	end
	if next(improved) == nil then
		return
	end
	core.update(player, "Progression", function(p)
		p.Boards = p.Boards or {}
		for id, value in improved do
			p.Boards[id] = value
		end
		return p
	end)
	for id, value in improved do
		self:_submit(self._deps.config.Boards[id].Store, player, value)
	end
end

function Class.PlayerWeek(self: any, player: any): any?
	if not self._deps.core.isLoaded(player) then
		return nil
	end
	local record = self:_rollWeek(player)
	return { Points = record.Points, EndsAt = weekStart(record.Week + 1) }
end

-- The store and end time of a board's current period. No store = no period running (no season).
function Class._period(self: any, id: string): (string?, number?)
	local board = self._deps.config.Boards[id]
	local now = self._deps.core.now()
	if board.Period == "Week" then
		local week = weekOf(now)
		return weeklyStore(self._deps.config, week), weekStart(week + 1)
	elseif board.Period == "Season" then
		local season = self._deps.season(now)
		if season == nil then
			return nil, nil
		end
		return board.Store .. "_" .. season.Key, season.EndsAt
	end
	return board.Store, nil
end

function Class.Get(self: any, boardId: string): any?
	if boardId == "Global" then
		local ranked = self._deps.global()
		local entries = {}
		for _, e in ranked and ranked.Entries or {} do
			table.insert(entries, { Rank = e.Rank, UserId = e.UserId, Name = e.Name, Value = e.Rating, Division = e.Division })
		end
		return { Id = "Global", DisplayName = "Ranked", ValueName = "Rating", Entries = entries }
	end
	local board = self._deps.config.Boards[boardId]
	if board == nil then
		return nil
	end
	local storeName, endsAt = self:_period(boardId)
	local cached = self._entries[boardId]
	if cached and cached.Store ~= storeName then
		cached = nil -- last period's list: never show it as this one's
	end
	if cached == nil and storeName ~= nil then
		self._wanted = boardId
	end
	return {
		Id = boardId,
		DisplayName = board.DisplayName,
		ValueName = board.ValueName,
		Entries = cached and cached.Entries or {},
		UpdatedAt = cached and cached.UpdatedAt,
		EndsAt = endsAt,
	}
end

-- Writes waiting scores, at most MaxWritesPerFlush unless `all` (server shutdown). Yields.
function Class.Flush(self: any, all: boolean?)
	if self._flushing and not all then
		return
	end
	self._flushing = true
	local budget = if all then math.huge else self._deps.config.MaxWritesPerFlush
	for storeName, pending in table.clone(self._pending) do
		local store = self:_store(storeName)
		if store then
			for userId, value in table.clone(pending) do
				if budget <= 0 then
					break
				end
				budget -= 1
				local ok, err = pcall(store.Raise, userId, value)
				if not ok then
					self._deps.core.log(`[Leaderboards] {storeName}: write failed: {tostring(err)}`)
				elseif pending[userId] == value then
					pending[userId] = nil -- nothing higher arrived while we waited
				end
			end
		end
	end
	self._flushing = false
end

function Class._read(self: any, storeName: string): { any }?
	local store = self:_store(storeName)
	if store == nil then
		return nil
	end
	local ok, top = pcall(store.Top, self._deps.config.Size)
	if not ok or type(top) ~= "table" then
		self._deps.core.log(`[Leaderboards] {storeName}: read failed: {tostring(top)}`)
		return nil
	end
	return top
end

-- Reads the next board's top list. Yields.
function Class.RefreshNext(self: any)
	local id = self._wanted
	self._wanted = nil
	if id == nil then
		self._next = self._next % #self._order + 1
		id = self._order[self._next]
	end
	local storeName = self:_period(id)
	if storeName == nil then
		return
	end
	local top = self:_read(storeName)
	if top == nil then
		return
	end
	local missing = {}
	for _, item in top do
		if self._names[item.UserId] == nil then
			table.insert(missing, item.UserId)
		end
	end
	if #missing > 0 then
		local ok, names = pcall(self._deps.getNames, missing)
		if ok and type(names) == "table" then
			for userId, name in names do
				self._names[userId] = name
			end
		end
	end
	local entries = {}
	for rank, item in top do
		table.insert(entries, { Rank = rank, UserId = item.UserId, Name = self._names[item.UserId] or "Player", Value = item.Value })
	end
	self._entries[id] = { Store = storeName, Entries = entries, UpdatedAt = self._deps.core.now() }
end

-- [UserId] = rank on a settled week's board, or nil if it can't be read right now. Yields.
function Class._finalRanks(self: any, week: number): { [number]: number }?
	if self._final[week] == nil then
		local top = self:_read(weeklyStore(self._deps.config, week))
		if top == nil then
			return nil
		end
		local ranks = {}
		for rank, item in top do
			ranks[item.UserId] = rank
		end
		self._final[week] = ranks
	end
	return self._final[week]
end

-- Pays the player's finished weeks whose board has settled. Yields while reading a board.
function Class.Settle(self: any, player: any)
	local deps: Deps = self._deps
	local core = deps.core
	if self._settling[player] or not core.isLoaded(player) then
		return
	end
	local record = self:_rollWeek(player)
	if #record.Due == 0 then
		return
	end
	self._settling[player] = true
	for _, due in record.Due do
		if core.now() >= weekStart(due.Week + 1) + deps.config.Weekly.SettleDelaySeconds then
			local ranks = self:_finalRanks(due.Week)
			-- No list (DataStores down): it stays in Due and is tried again later.
			if ranks and core.isLoaded(player) then
				self:_payWeek(player, due, ranks[player.UserId])
			end
		end
	end
	self._settling[player] = nil
end

function Class._payWeek(self: any, player: any, due: any, rank: number?)
	local deps: Deps = self._deps
	local core = deps.core
	local rewards: any = nil
	if rank then
		for _, tier in deps.config.Weekly.Prizes do
			if rank <= tier.MaxRank then
				rewards = tier.Rewards
				break
			end
		end
	end
	if rewards == nil and due.Points >= deps.config.Weekly.Participation.MinPoints then
		rewards = deps.config.Weekly.Participation.Rewards
	end
	-- Take it off the list first, in one update, so it can only ever be paid once.
	local taken = false
	core.update(player, "Progression", function(p)
		for i, d in p.Weekly.Due do
			if d.Week == due.Week then
				table.remove(p.Weekly.Due, i)
				taken = true
				break
			end
		end
		return p
	end)
	if taken and rewards then
		local granted = Rewards.grant(core, player, rewards, "WeeklyPrize")
		deps.notify(player, { Type = "WeeklyPrize", Week = due.Week, Rank = rank, Points = due.Points, Granted = granted })
	end
end

function Class.Forget(self: any, player: any)
	self._settling[player] = nil
end

return { new = Class.new, Class = Class, weekOf = weekOf, weekStart = weekStart }
