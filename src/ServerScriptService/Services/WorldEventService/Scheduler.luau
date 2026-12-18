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
		local def = Scheduler.PickWeighted(w.List, rng)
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
	for _, def in g.List do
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
-- Modifiers
----------------------------------------------------------------------

export type Source = { Id: string, Kind: string, Modifiers: { [string]: any } }

export type Modifiers = {
	Luck: number,
	ScrapMultiplier: number,
	CritChanceBonus: number,
	RarityWeight: { [string]: number },
	VariantWeight: { [string]: number },
	CombatThemeBoost: { [string]: number },
}

-- breakdown[modifierPath] = { { Id, Value } } where modifierPath is e.g. "Luck" or "VariantWeight.Golden"
export type Breakdown = { [string]: { { Id: string, Value: number } } }

local SCALARS = { "Luck", "ScrapMultiplier", "CritChanceBonus" }
local MAPS = { "RarityWeight", "VariantWeight", "CombatThemeBoost" }

local function combine(values: { number }, rule: { Mode: string, Max: number }): number
	local result: number
	if rule.Mode == "Multiply" then
		result = 1
		for _, v in values do
			result *= v
		end
	elseif rule.Mode == "Highest" then
		result = 1
		for _, v in values do
			result = math.max(result, v)
		end
	elseif rule.Mode == "Add" then
		result = 0
		for _, v in values do
			result += v
		end
	else
		error("unknown stacking mode " .. tostring(rule.Mode))
	end
	return math.min(result, rule.Max)
end

-- Stacks modifiers from every active source using the rules in Config.World.Stacking.
function Scheduler.CombineModifiers(sources: { Source }, stacking: { [string]: any }): (Modifiers, Breakdown)
	local collected: { [string]: { number } } = {}
	local breakdown: Breakdown = {}

	local function add(path: string, id: string, value: any)
		if type(value) ~= "number" or value ~= value then -- skip non-numbers and NaN
			return
		end
		collected[path] = collected[path] or {}
		table.insert(collected[path], value)
		breakdown[path] = breakdown[path] or {}
		table.insert(breakdown[path], { Id = id, Value = value })
	end

	for _, src in sources do
		for _, name in SCALARS do
			add(name, src.Id, src.Modifiers[name])
		end
		for _, name in MAPS do
			local map = src.Modifiers[name]
			if type(map) == "table" then
				for k, v in map do
					add(name .. "." .. tostring(k), src.Id, v)
				end
			end
		end
	end

	local result: Modifiers = {
		Luck = combine(collected.Luck or {}, stacking.Luck),
		ScrapMultiplier = combine(collected.ScrapMultiplier or {}, stacking.ScrapMultiplier),
		CritChanceBonus = combine(collected.CritChanceBonus or {}, stacking.CritChanceBonus),
		RarityWeight = {},
		VariantWeight = {},
		CombatThemeBoost = {},
	}
	for path, values in collected do
		local name, sub = string.match(path, "^(%w+)%.(.+)$")
		if name and sub then
			(result :: any)[name][sub] = combine(values, stacking[name])
		end
	end
	return result, breakdown
end

return Scheduler
