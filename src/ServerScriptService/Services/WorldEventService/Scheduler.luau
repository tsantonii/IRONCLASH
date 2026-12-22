--!strict
--[[
	WorldEventService.Scheduler
	Owner: Person 3 (World, UI and Events)

	Pure logic for weather rotation, random global events, seasons and
	modifier stacking. No Roblox services, no clock, no randomness of its own:
	time and random numbers are passed in, so every function is unit-testable
	(tests/Cases/WorldScheduler_Test.luau).
]]

local Scheduler = {}

export type Rng = { NextNumber: (self: Rng) -> number } -- returns [0, 1)

export type Active = { Id: string, StartedAt: number, EndsAt: number }

export type HistoryEntry = { Id: string, Kind: string, StartedAt: number, EndedAt: number }

export type State = {
	Weather: Active,
	Events: { Active },
	LastEventStart: number,
	Cooldowns: { [string]: number }, -- event id -> time it may start again
	History: { HistoryEntry }, -- newest first
	Season: { Id: string, EndsAt: number }?,
}

export type Change = { Kind: "Weather" | "Event" | "Season", Action: "Start" | "End", Id: string }

type WeightedDef = { Id: string, Weight: number }

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

-- Picks one entry by Weight. Entries with Weight <= 0 are never picked.
function Scheduler.PickWeighted<T>(defs: { T }, rng: Rng): T?
	local total = 0
	for _, def in defs do
		local w = (def :: any).Weight
		if w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local last: T? = nil
	for _, def in defs do
		local w = (def :: any).Weight
		if w > 0 then
			last = def
			roll -= w
			if roll < 0 then
				return def
			end
		end
	end
	return last -- floating point safety
end

-- Weathers and events marked with a Season only happen while that season runs.
local function inSeason(state: State, defs: { any }): { any }
	local id = if state.Season then state.Season.Id else nil
	local list = {}
	for _, def in defs do
		if def.Season == nil or def.Season == id then
			table.insert(list, def)
		end
	end
	return list
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function pushHistory(state: State, entry: HistoryEntry, maxSize: number)
	table.insert(state.History, 1, entry)
	while #state.History > maxSize do
		table.remove(state.History)
	end
end

----------------------------------------------------------------------
-- Calendar (UTC, no dependence on os.time(table) or the server's time zone)
----------------------------------------------------------------------

-- Days since 1970-01-01 for a proleptic Gregorian date.
function Scheduler.DaysFromCivil(year: number, month: number, day: number): number
	local y = if month <= 2 then year - 1 else year
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local mp = if month > 2 then month - 3 else month + 9
	local doy = math.floor((153 * mp + 2) / 5) + day - 1
	local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
	return era * 146097 + doe - 719468
end

type Date = { year: number, month: number, day: number }
type SeasonLike = {
	Id: string,
	Start: { Month: number, Day: number },
	End: { Month: number, Day: number },
	Year: number?,
	Priority: number,
}

local function key(month: number, day: number): number
	return month * 100 + day
end

-- Is the season's window open on this UTC date? Returns the season's end time (unix seconds,
-- the first second after its last day) when active.
function Scheduler.SeasonWindow(def: SeasonLike, date: Date): (boolean, number?)
	local now = key(date.month, date.day)
	local s = key(def.Start.Month, def.Start.Day)
	local e = key(def.End.Month, def.End.Day)
	local wraps = e < s

	local active: boolean
	local endYear: number
	if not wraps then
		active = now >= s and now <= e
		endYear = date.year
		if def.Year ~= nil and def.Year ~= date.year then
			active = false
		end
	else
		if now >= s then
			active = true
			endYear = date.year + 1
			if def.Year ~= nil and def.Year ~= date.year then
				active = false
			end
		elseif now <= e then
			active = true
			endYear = date.year
			if def.Year ~= nil and def.Year ~= date.year - 1 then
				active = false
			end
		else
			active = false
			endYear = date.year
		end
	end

	if not active then
		return false, nil
	end
	local endsAt = (Scheduler.DaysFromCivil(endYear, def.End.Month, def.End.Day) + 1) * 86400
	return true, endsAt
end

-- The active season with the highest Priority, or nil.
function Scheduler.PickSeason<T>(seasons: { T }, date: Date): (T?, number?)
	local best: T? = nil
	local bestEnds: number? = nil
	local bestPriority = -math.huge
	for _, def in seasons do
		local active, endsAt = Scheduler.SeasonWindow(def :: any, date)
		local priority = (def :: any).Priority
		if active and priority > bestPriority then
			best, bestEnds, bestPriority = def, endsAt, priority
		end
	end
	return best, bestEnds
end

----------------------------------------------------------------------
-- State transitions
----------------------------------------------------------------------

export type Config = {
	Weather: any, -- Config.World.Weather
	GlobalEvents: any, -- Config.World.GlobalEvents
	Seasons: any, -- Config.World.Seasons
}

function Scheduler.NewState(now: number, rng: Rng, config: Config): State
	local w = config.Weather
	return {
		Weather = {
			Id = w.Clear.Id,
			StartedAt = now,
			EndsAt = now + lerp(w.ClearMin, w.ClearMax, rng:NextNumber()),
		},
		Events = {},
		LastEventStart = now, -- first random event no sooner than MinGap after server start
		Cooldowns = {},
		History = {},
		Season = nil,
	}
end

-- Advances the weather if the current one is over: weather -> clear -> weather...
function Scheduler.UpdateWeather(state: State, now: number, rng: Rng, config: Config): { Change }
	local changes: { Change } = {}
	if now < state.Weather.EndsAt then
		return changes
	end
	local w = config.Weather
	local old = state.Weather
	if old.Id ~= w.Clear.Id then
		pushHistory(
			state,
			{ Id = old.Id, Kind = "Weather", StartedAt = old.StartedAt, EndedAt = now },
			config.GlobalEvents.HistorySize
		)
		table.insert(changes, { Kind = "Weather", Action = "End", Id = old.Id })
		state.Weather = { Id = w.Clear.Id, StartedAt = now, EndsAt = now + lerp(w.ClearMin, w.ClearMax, rng:NextNumber()) }
	else
		local def = Scheduler.PickWeighted(inSeason(state, w.List), rng)
		if def then
			local d = def :: any
			state.Weather = {
				Id = d.Id,
				StartedAt = now,
				EndsAt = now + lerp(d.DurationMin, d.DurationMax, rng:NextNumber()),
			}
			table.insert(changes, { Kind = "Weather", Action = "Start", Id = d.Id })
		else
			state.Weather = { Id = w.Clear.Id, StartedAt = now, EndsAt = now + w.ClearMax }
		end
	end
	return changes
end

-- Forces a specific weather (live ops / Studio testing). Ends the current one.
function Scheduler.SetWeather(state: State, id: string, duration: number, now: number, config: Config): { Change }
	assert(config.Weather.Get(id) ~= nil, "unknown weather id " .. id)
	assert(duration > 0, "duration must be positive")
	local changes: { Change } = {}
	local old = state.Weather
	if old.Id ~= config.Weather.Clear.Id then
		pushHistory(state, { Id = old.Id, Kind = "Weather", StartedAt = old.StartedAt, EndedAt = now }, config.GlobalEvents.HistorySize)
		table.insert(changes, { Kind = "Weather", Action = "End", Id = old.Id })
	end
	state.Weather = { Id = id, StartedAt = now, EndsAt = now + duration }
	if id ~= config.Weather.Clear.Id then
		table.insert(changes, { Kind = "Weather", Action = "Start", Id = id })
	end
	return changes
end

-- Ends global events whose time is up and starts their cooldown.
function Scheduler.ExpireEvents(state: State, now: number, config: Config): { Change }
	local changes: { Change } = {}
	for i = #state.Events, 1, -1 do
		local ev = state.Events[i]
		if now >= ev.EndsAt then
			table.remove(state.Events, i)
			local def = config.GlobalEvents.Get(ev.Id)
			state.Cooldowns[ev.Id] = now + (if def then def.Cooldown else 0)
			pushHistory(state, { Id = ev.Id, Kind = "Event", StartedAt = ev.StartedAt, EndedAt = now }, config.GlobalEvents.HistorySize)
			table.insert(changes, { Kind = "Event", Action = "End", Id = ev.Id })
		end
	end
	return changes
end

local function isActive(state: State, id: string): boolean
	for _, ev in state.Events do
		if ev.Id == id then
			return true
		end
	end
	return false
end

-- Starts a specific event now. Returns nil (and changes nothing) if it is already running.
-- Ignores chance, gap and cooldown: this is the manual/live-ops path.
function Scheduler.StartEvent(state: State, id: string, now: number, config: Config): Change?
	local def = config.GlobalEvents.Get(id)
	assert(def ~= nil, "unknown event id " .. id)
	if isActive(state, id) then
		return nil
	end
	table.insert(state.Events, { Id = id, StartedAt = now, EndsAt = now + def.Duration })
	state.LastEventStart = now
	return { Kind = "Event", Action = "Start", Id = id }
end

-- The random path: maybe starts one event, respecting MaxConcurrent, MinGap, cooldowns and StartChance.
function Scheduler.RollEvent(state: State, now: number, rng: Rng, config: Config): Change?
	local g = config.GlobalEvents
	if #state.Events >= g.MaxConcurrent then
		return nil
	end
	if now - state.LastEventStart < g.MinGap then
		return nil
	end
	if rng:NextNumber() >= g.StartChance then
		return nil
	end
	local eligible: { WeightedDef } = {}
	for _, def in inSeason(state, g.List) do
		local ready = state.Cooldowns[def.Id] or -math.huge
		if def.Weight > 0 and not isActive(state, def.Id) and now >= ready then
			table.insert(eligible, def)
		end
	end
	local pick = Scheduler.PickWeighted(eligible, rng)
	if not pick then
		return nil
	end
	return Scheduler.StartEvent(state, pick.Id, now, config)
end

-- Sets the active season from the UTC date.
function Scheduler.UpdateSeason(state: State, date: Date, config: Config): { Change }
	local changes: { Change } = {}
	local def, endsAt = Scheduler.PickSeason(config.Seasons.List, date)
	local newId = if def then (def :: any).Id else nil
	local oldId = if state.Season then state.Season.Id else nil
	if newId == oldId then
		if def and state.Season then
			state.Season.EndsAt = endsAt :: number
		end
		return changes
	end
	if oldId then
		table.insert(changes, { Kind = "Season", Action = "End", Id = oldId })
	end
	if newId then
		state.Season = { Id = newId, EndsAt = endsAt :: number }
		table.insert(changes, { Kind = "Season", Action = "Start", Id = newId })
	else
		state.Season = nil
	end
	return changes
end

----------------------------------------------------------------------
-- Core event modifiers
--
-- Weather, events and seasons don't stack boosts themselves. Each one lists
-- modifiers in Core's format, and the service pushes them into Person 1's
-- EventModifierService (SHARED_CONTRACTS.md section 8), which validates, stacks
-- and applies them. These helpers only decide which modifiers should be active.
----------------------------------------------------------------------

export type CoreModifier = { Kind: string, Mode: string, Value: number }

-- A weather, event or season that is active right now.
export type Source = {
	Base: string, -- "Weather", "Event:<Id>" or "Season:<Id>"
	Name: string, -- shown to players, e.g. "Lucky Hour"
	EndsAt: number,
	Modifiers: { CoreModifier }?,
}

export type Desired = {
	[string]: { Kind: string, Mode: string, Value: number, ExpiresAt: number, Source: string },
}

-- How long Core keeps a modifier past its scheduled end, in case the world loop is late.
Scheduler.EXPIRY_GRACE = 15

local function isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Checks a modifier against Core's kinds and per-kind limits.
function Scheduler.IsValidCoreModifier(m: any, kinds: { string }, limits: { [string]: { [string]: number } }): boolean
	if type(m) ~= "table" or type(m.Kind) ~= "string" or table.find(kinds, m.Kind) == nil then
		return false
	end
	if m.Mode ~= "Add" and m.Mode ~= "Multiply" then
		return false
	end
	local limit = limits[m.Kind] and limits[m.Kind][m.Mode]
	return isFiniteNumber(m.Value) and m.Value > 0 and type(limit) == "number" and m.Value <= limit
end

-- Turns the active sources into the modifiers Core should hold, keyed by a stable id
-- ("Weather:1", "Event:LuckyHour:1", "Season:Winter:1"). Invalid entries are skipped
-- (Core would refuse them anyway) and returned so they can be reported.
function Scheduler.BuildCoreModifiers(
	sources: { Source },
	kinds: { string },
	limits: { [string]: { [string]: number } }
): (Desired, { string })
	local desired: Desired = {}
	local rejected: { string } = {}
	for _, src in sources do
		for i, m in src.Modifiers or {} do
			local id = src.Base .. ":" .. i
			if Scheduler.IsValidCoreModifier(m, kinds, limits) and #id <= 40 then
				desired[id] = {
					Kind = m.Kind,
					Mode = m.Mode,
					Value = m.Value,
					ExpiresAt = src.EndsAt + Scheduler.EXPIRY_GRACE,
					Source = string.sub(src.Name, 1, 64),
				}
			else
				table.insert(rejected, id)
			end
		end
	end
	return desired, rejected
end

export type KindSummary = { Add: number, Multiply: number, Sources: { { Source: string, Mode: string, Value: number } } }

-- What players see: per kind, the total that world sources add and multiply, using
-- the same rule as Core's EventModifierService.Aggregate (add sums, multiply multiplies).
function Scheduler.Summarize(desired: Desired): { [string]: KindSummary }
	local summary: { [string]: KindSummary } = {}
	local ids = {}
	for id in desired do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local m = desired[id]
		local s = summary[m.Kind] or { Add = 0, Multiply = 1, Sources = {} }
		if m.Mode == "Add" then
			s.Add += m.Value
		else
			s.Multiply *= m.Value
		end
		table.insert(s.Sources, { Source = m.Source, Mode = m.Mode, Value = m.Value })
		summary[m.Kind] = s
	end
	return summary
end

return Scheduler
