--!strict
--[[
	WorldState (client)
	Owner: Person 3 (World, UI and Events)

	Reads the server's world state from attributes on ReplicatedStorage.WorldState
	(SHARED_CONTRACTS.md 9.4) and turns it into Lua tables with config attached.
	Display only: nothing here can change weather, events or rewards.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldConfig = ReplicatedStorage:WaitForChild("Config"):WaitForChild("World")
local Weather = require(WorldConfig:WaitForChild("Weather")) :: any
local GlobalEvents = require(WorldConfig:WaitForChild("GlobalEvents")) :: any
local Seasons = require(WorldConfig:WaitForChild("Seasons")) :: any

local WorldState = {}

local folder = ReplicatedStorage:WaitForChild("WorldState")
local changed = Instance.new("BindableEvent")
WorldState.Changed = changed.Event -- (snapshot)

local function decode(attr: string, fallback: any): any
	local raw = folder:GetAttribute(attr)
	if type(raw) ~= "string" or raw == "" then
		return fallback
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then value else fallback
end

export type Snapshot = {
	Weather: { Id: string, Def: any, StartedAt: number, EndsAt: number },
	Events: { { Id: string, Def: any, StartedAt: number, EndsAt: number } },
	Season: { Id: string, Def: any, EndsAt: number }?,
	-- Per Core modifier kind: { Add, Multiply, Sources = { { Source, Mode, Value } } }.
	-- Only what Core's EventModifierService accepted from weather, events and season.
	Modifiers: { [string]: any },
	History: { any },
}

-- Core modifier kinds, in display order, with player-facing names.
WorldState.KIND_ORDER = { "Luck", "ClickScrap", "AutoScavenge", "MutationChance", "VariantChance", "ShopLuck" }
local KIND_NAMES = {
	Luck = "Luck",
	ClickScrap = "Click scrap",
	AutoScavenge = "Auto-scavenge scrap",
	MutationChance = "Mutation chance",
	VariantChance = "Special variant chance",
	ShopLuck = "Rare shop stock",
}

-- "Luck x2", "Luck +0.5", "Luck +0.5 then x2" (Core adds first, then multiplies). nil if neutral.
function WorldState.FormatKind(kind: string, s: { Add: number, Multiply: number }): string?
	local parts = {}
	if s.Add ~= 0 then
		table.insert(parts, string.format("+%g", s.Add))
	end
	if s.Multiply ~= 1 then
		table.insert(parts, string.format("x%g", s.Multiply))
	end
	if #parts == 0 then
		return nil
	end
	return (KIND_NAMES[kind] or kind) .. " " .. table.concat(parts, " then ")
end

function WorldState.Get(): Snapshot
	local weatherId = folder:GetAttribute("WeatherId") or "Clear"
	local events = {}
	for _, ev in decode("EventsJson", {}) do
		local def = GlobalEvents.Get(ev.Id)
		if def then
			table.insert(events, { Id = ev.Id, Def = def, StartedAt = ev.StartedAt, EndsAt = ev.EndsAt })
		end
	end
	local seasonId = folder:GetAttribute("SeasonId") or ""
	local seasonDef = if seasonId ~= "" then Seasons.Get(seasonId) else nil
	return {
		Weather = {
			Id = weatherId,
			Def = Weather.Get(weatherId) or Weather.Clear,
			StartedAt = folder:GetAttribute("WeatherStartedAt") or 0,
			EndsAt = folder:GetAttribute("WeatherEndsAt") or 0,
		},
		Events = events,
		Season = if seasonDef then { Id = seasonId, Def = seasonDef, EndsAt = folder:GetAttribute("SeasonEndsAt") or 0 } else nil,
		Modifiers = decode("ModifiersJson", {}),
		History = decode("HistoryJson", {}),
	}
end

-- Batch attribute changes that arrive together into one Changed fire.
local pending = false
folder.AttributeChanged:Connect(function()
	if pending then
		return
	end
	pending = true
	task.defer(function()
		pending = false
		changed:Fire(WorldState.Get())
	end)
end)

return WorldState
