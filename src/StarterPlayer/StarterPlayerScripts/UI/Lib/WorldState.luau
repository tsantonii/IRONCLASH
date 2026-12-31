--!strict
--[[
	WorldState (client)
	Owner: Person 3 (World, UI and Events)

	Reads the server's world state from attributes on ReplicatedStorage.WorldState
	(SHARED_CONTRACTS.md 9.4) and turns it into Lua tables with config attached.
	Display only: nothing here can change weather, events or rewards.

	  WorldState.Get() -> Snapshot            WorldState.Changed (snapshot)
	  WorldState.FormatKind(kind, s)          "Luck x2", short, for chips
	  WorldState.Effect(kind, mode, value, look?)   the same in plain words, with currency pictures ({Scrap}: CurrencyIcon.line)
	  WorldState.Effects(modifiers)           one such line for each of a definition's Modifiers
	  WorldState.NameOf(id)                   what players call a weather or an event
	  WorldState.Icon(id)                     a sign for a weather, an event or a season
	  WorldState.NextSeason(now) -> (Def, startsAt)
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
	ClickScrap = "Scrap from welding",
	AutoScavenge = "Auto-scavenge scrap",
	MutationChance = "Mutation chance",
	VariantChance = "Special variant chance",
	ShopLuck = "Rare shop stock",
}

-- "+25%". Core's additions are shares of 1, except automatic Scrap, which adds whole Scrap.
local function added(kind: string, value: number): string
	return if kind == "AutoScavenge" then string.format("%+g", value) else string.format("%+d%%", math.floor(value * 100 + 0.5))
end

-- "Luck x2", "Luck +50%", "Luck +50% then x2" (Core adds first, then multiplies). nil if neutral.
function WorldState.FormatKind(kind: string, s: { Add: number, Multiply: number }): string?
	local parts = {}
	if s.Add ~= 0 then
		table.insert(parts, added(kind, s.Add))
	end
	if s.Multiply ~= 1 then
		table.insert(parts, string.format("x%g", s.Multiply))
	end
	if #parts == 0 then
		return nil
	end
	return (KIND_NAMES[kind] or kind) .. " " .. table.concat(parts, " then ")
end

-- What a boost does, in plain words. Text in {} is a currency's picture.
local PLAIN: { [string]: string } = {
	Luck = "luck when crafting",
	ClickScrap = "{Scrap} from welding",
	AutoScavenge = "automatic {Scrap}",
	MutationChance = "chance of a mutation",
	VariantChance = "chance of a special look",
	ShopLuck = "chance of rare parts in the Shop",
}

-- "+25% luck when crafting", "x2 {Scrap} from welding". look: which special look a bonus goes to ("Frozen").
function WorldState.Effect(kind: string, mode: string, value: number, look: string?): string
	local words = if kind == "VariantChance" and look then "chance of " .. look .. " parts" else PLAIN[kind] or kind
	return (if mode == "Add" then added(kind, value) else string.format("x%g", value)) .. " " .. words
end

function WorldState.Effects(modifiers: { { Kind: string, Mode: string, Value: number } }?): { string }
	local lines = {}
	for _, m in modifiers or {} do
		table.insert(lines, WorldState.Effect(m.Kind, m.Mode, m.Value))
	end
	return lines
end

-- A sign for each weather and season (events have their own in Config.World.GlobalEvents).
local ICONS: { [string]: string } = {
	Clear = "\u{2600}\u{FE0F}", ElectricalStorm = "\u{26C8}\u{FE0F}", Blizzard = "\u{1F328}\u{FE0F}", RadiationLeak = "\u{2622}\u{FE0F}", GoldenAtmosphere = "\u{1F305}",
	VoidDistortion = "\u{1F30C}", AuroraBorealis = "\u{1F30C}", DeepFreeze = "\u{1F9CA}",
	Winter = "\u{2744}\u{FE0F}", Valentines = "\u{1F49E}", Spring = "\u{1F331}", AprilEvent = "\u{1F916}", Summer = "\u{1F3D6}\u{FE0F}", Halloween = "\u{1F383}",
}

function WorldState.Icon(id: string): string
	local event = GlobalEvents.Get(id)
	return if event then event.Icon elseif ICONS[id] then ICONS[id] elseif Weather.Get(id) then "\u{1F326}\u{FE0F}" else "\u{1F4C5}"
end

function WorldState.NameOf(id: string): string
	local def = GlobalEvents.Get(id) or Weather.Get(id)
	return if def then def.DisplayName else id
end

-- The next season to start after `now` (unix seconds), and when that is. One-time seasons only in their own year.
function WorldState.NextSeason(now: number): (any?, number?)
	local year = os.date("!*t", now).year
	local best, bestAt = nil, math.huge
	for _, def in Seasons.List do
		for y = def.Year or year, def.Year or year + 1 do
			local at = os.time({ year = y, month = def.Start.Month, day = def.Start.Day, hour = 0 })
			if at > now and at < bestAt then
				best, bestAt = def, at
			end
		end
	end
	return best, if best then bestAt else nil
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
