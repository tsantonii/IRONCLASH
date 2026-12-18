--!strict
--[[
	WorldEventService
	Owner: Person 3 (World, UI and Events)
	Contract: SHARED_CONTRACTS.md sections 8 and 13

	Decides which weather, global events and season are active on this server
	and publishes them for clients as attributes on ReplicatedStorage.WorldState.

	Boosts go through Person 1's EventModifierService (section 8): each active
	weather, event or season pushes its configured modifiers there, with ids
	"Weather:<n>", "Event:<Id>:<n>" and "Season:<Id>:<n>", and clears them when it
	ends. Core validates, stacks and applies them. This service never changes
	odds, currency or inventory itself.

	Public API (server only):
	  WorldEventService.Start()                     -- once, from WorldBootstrap
	  WorldEventService.GetAppliedModifiers(): table -- what this service has pushed to Core
	  WorldEventService.GetState(): table           -- frozen snapshot
	  WorldEventService.IsSeasonActive(id): boolean
	  WorldEventService.Changed                     -- RBXScriptSignal(state)

	Live ops / Studio testing (server only, never exposed to clients):
	  WorldEventService.StartEvent(id) / SetWeather(id, durationSeconds) from server code, or from
	  the command bar (Server) via the BindableFunction ServerStorage.WorldEventAdmin:
	    game.ServerStorage.WorldEventAdmin:Invoke("StartEvent", "LuckyHour")
	    game.ServerStorage.WorldEventAdmin:Invoke("SetWeather", "Blizzard", 300)
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Scheduler = require(script.Scheduler)

local WorldConfig = ReplicatedStorage:WaitForChild("Config"):WaitForChild("World")
local Weather = require(WorldConfig:WaitForChild("Weather")) :: any
local GlobalEvents = require(WorldConfig:WaitForChild("GlobalEvents")) :: any
local Seasons = require(WorldConfig:WaitForChild("Seasons")) :: any
local InventoryConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Inventory")) :: any
-- Person 1's Core service; built on first use, so it is safe to call at any time.
local EventModifierService =
	require(game:GetService("ServerScriptService"):WaitForChild("Core"):WaitForChild("EventModifierService")) :: any

local config: Scheduler.Config = { Weather = Weather, GlobalEvents = GlobalEvents, Seasons = Seasons }

local WorldEventService = {}

local changedEvent = Instance.new("BindableEvent")
WorldEventService.Changed = changedEvent.Event

local started = false
local state: Scheduler.State? = nil
local applied: Scheduler.Desired = {} -- what we last pushed to EventModifierService
local stateFolder: Folder? = nil
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function utcDate(t: number)
	local d = os.date("!*t", math.floor(t)) :: any
	return { year = d.year, month = d.month, day = d.day }
end

local function deepFreeze<T>(t: T): T
	if type(t) == "table" and not table.isfrozen(t :: any) then
		for _, v in t :: any do
			deepFreeze(v)
		end
		table.freeze(t :: any)
	end
	return t
end

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t do
		c[k] = deepCopy(v)
	end
	return c
end

local function collectSources(s: Scheduler.State): { Scheduler.Source }
	local sources: { Scheduler.Source } = {}
	local w = Weather.Get(s.Weather.Id)
	if w and w.Modifiers then
		table.insert(sources, { Base = "Weather", Name = w.DisplayName, EndsAt = s.Weather.EndsAt, Modifiers = w.Modifiers })
	end
	for _, ev in s.Events do
		local def = GlobalEvents.Get(ev.Id)
		if def then
			table.insert(sources, { Base = "Event:" .. def.Id, Name = def.DisplayName, EndsAt = ev.EndsAt, Modifiers = def.Modifiers })
		end
	end
	if s.Season then
		local def = Seasons.Get(s.Season.Id)
		if def and def.Modifiers then
			table.insert(sources, { Base = "Season:" .. def.Id, Name = def.DisplayName, EndsAt = s.Season.EndsAt, Modifiers = def.Modifiers })
		end
	end
	return sources
end

local function sameModifier(a: any, b: any): boolean
	return a.Kind == b.Kind and a.Mode == b.Mode and a.Value == b.Value and a.ExpiresAt == b.ExpiresAt
end

-- Makes Core's EventModifierService hold exactly the modifiers the active sources declare.
-- Only ids this service created are touched; other areas' modifiers are left alone.
local function syncCore(desired: Scheduler.Desired)
	for id in applied do
		if desired[id] == nil then
			local ok, err = pcall(EventModifierService.Clear, id)
			if not ok then
				warn("[WorldEventService] could not clear " .. id .. ": " .. tostring(err))
			end
		end
	end
	local nowApplied: Scheduler.Desired = {}
	for id, m in desired do
		if applied[id] ~= nil and sameModifier(applied[id], m) then
			nowApplied[id] = m
		else
			local ok, setOk, err = pcall(EventModifierService.Set, id, m)
			if ok and setOk then
				nowApplied[id] = m
			else
				warn(string.format("[WorldEventService] Core refused %s: %s", id, tostring(if ok then err else setOk)))
			end
		end
	end
	applied = nowApplied
end

local function publish(changes: { Scheduler.Change })
	local s = state :: Scheduler.State
	local desired, rejected = Scheduler.BuildCoreModifiers(collectSources(s), InventoryConfig.ModifierKinds, InventoryConfig.ModifierLimits)
	for _, id in rejected do
		warn("[WorldEventService] invalid modifier in config, skipped: " .. id)
	end
	syncCore(desired)
	-- Players see only what Core actually accepted.
	local summary = Scheduler.Summarize(applied)

	local folder = stateFolder :: Folder
	folder:SetAttribute("WeatherId", s.Weather.Id)
	folder:SetAttribute("WeatherStartedAt", s.Weather.StartedAt)
	folder:SetAttribute("WeatherEndsAt", s.Weather.EndsAt)
	folder:SetAttribute("EventsJson", HttpService:JSONEncode(s.Events))
	folder:SetAttribute("SeasonId", if s.Season then s.Season.Id else "")
	folder:SetAttribute("SeasonEndsAt", if s.Season then s.Season.EndsAt else 0)
	folder:SetAttribute("ModifiersJson", HttpService:JSONEncode(summary))
	folder:SetAttribute("HistoryJson", HttpService:JSONEncode(s.History))

	if #changes > 0 then
		for _, c in changes do
			print(string.format("[WorldEventService] %s %s: %s", c.Kind, c.Action, c.Id))
		end
		changedEvent:Fire(WorldEventService.GetState())
	end
end

local function appendAll(into: { Scheduler.Change }, from: { Scheduler.Change })
	for _, c in from do
		table.insert(into, c)
	end
end

local function tickWeatherAndExpiry()
	local s = state :: Scheduler.State
	local t = now()
	local changes = {}
	appendAll(changes, Scheduler.ExpireEvents(s, t, config))
	appendAll(changes, Scheduler.UpdateWeather(s, t, rng :: any, config))
	appendAll(changes, Scheduler.UpdateSeason(s, utcDate(t), config))
	publish(changes)
end

local function tickEventRoll()
	local s = state :: Scheduler.State
	local c = Scheduler.RollEvent(s, now(), rng :: any, config)
	publish(if c then { c } else {})
end

function WorldEventService.Start()
	assert(not started, "WorldEventService.Start called twice")
	started = true

	local folder = ReplicatedStorage:FindFirstChild("WorldState")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WorldState"
		folder.Parent = ReplicatedStorage
	end
	stateFolder = folder :: Folder

	-- Live-ops hook for the server command bar, which can't reach this module's state
	-- through require(). ServerStorage never replicates, so clients can't see or call it.
	--   game.ServerStorage.WorldEventAdmin:Invoke("StartEvent", "LuckyHour")
	--   game.ServerStorage.WorldEventAdmin:Invoke("SetWeather", "Blizzard", 300)
	local admin = Instance.new("BindableFunction")
	admin.Name = "WorldEventAdmin"
	admin.OnInvoke = function(action: string, ...: any)
		if action == "StartEvent" then
			WorldEventService.StartEvent(...)
		elseif action == "SetWeather" then
			WorldEventService.SetWeather(...)
		elseif action == "GetModifiers" then
			return { Applied = WorldEventService.GetAppliedModifiers(), CoreActive = EventModifierService.GetActive() }
		else
			error("unknown action " .. tostring(action))
		end
		return true
	end
	admin.Parent = game:GetService("ServerStorage")

	state = Scheduler.NewState(now(), rng :: any, config)
	local initial = Scheduler.UpdateSeason(state :: Scheduler.State, utcDate(now()), config)
	publish(initial)

	task.spawn(function()
		while true do
			task.wait(Weather.CheckInterval)
			local ok, err = pcall(tickWeatherAndExpiry)
			if not ok then
				warn("[WorldEventService] weather tick failed: " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(GlobalEvents.CheckInterval)
			local ok, err = pcall(tickEventRoll)
			if not ok then
				warn("[WorldEventService] event roll failed: " .. tostring(err))
			end
		end
	end)
end

-- The modifiers this service currently has in Core's EventModifierService, by id.
-- To apply boosts, read Core (ModifierService.GetLuck and friends), not this.
function WorldEventService.GetAppliedModifiers(): Scheduler.Desired
	return deepFreeze(deepCopy(applied))
end

function WorldEventService.GetState(): any
	if not state then
		return nil
	end
	return deepFreeze(deepCopy(state))
end

function WorldEventService.IsSeasonActive(seasonId: string): boolean
	return state ~= nil and (state :: Scheduler.State).Season ~= nil and ((state :: any).Season.Id == seasonId)
end

-- Live ops / testing. Server only.
function WorldEventService.StartEvent(eventId: string)
	assert(state, "WorldEventService not started")
	local c = Scheduler.StartEvent(state :: Scheduler.State, eventId, now(), config)
	publish(if c then { c } else {})
end

function WorldEventService.SetWeather(weatherId: string, duration: number)
	assert(state, "WorldEventService not started")
	publish(Scheduler.SetWeather(state :: Scheduler.State, weatherId, duration, now(), config))
end

return WorldEventService
