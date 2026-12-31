--!strict
--[[
	EffectIcons
	Owner: Person 3 (World, UI and Events)

	One row of small round icons for what is active right now: weather, global events, the season, the player's
	luck, friends in the server, and each timed boost with the time it has left. Nothing active = nothing shown.
	Hovering an icon (a tap on touch) opens a tooltip: its name, what it does with the real numbers, time left.
	A click (on touch: a tap on the tooltip) opens the screen that belongs to it, when there is one.

	Icons keep a fixed order and are reused, so a new number never moves or rebuilds them. A new one pops in once.

	  EffectIcons.Init(gui, openScreen)
	  EffectIcons.Place(fromBottom, x, y, perRow)   where the first icon goes, in the gui's own (unscaled) pixels
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Lib.Ui)
local Settings = require(script.Parent.Lib.Settings)
local WorldState = require(script.Parent.Lib.WorldState)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local CoreClient = require(ReplicatedStorage.Shared.CoreClient)
local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
local LootPools = require(ReplicatedStorage.Config.LootPools) :: any
local StoreConfig = require(ReplicatedStorage.Config.Store) :: any

local Theme = Ui.Theme
local P = Ui.P

local EffectIcons = {}

local SIZE = 44
local STEP_X, STEP_Y = 52, 58
local TIP_WIDTH = 270

type Effect = { Key: string, Icon: string, Accent: Color3, Name: string, Lines: { string }, EndsAt: number?, Screen: string? }
type Shown = { Button: TextButton, Icon: TextLabel, Edge: UIStroke, Clock: TextLabel, Effect: Effect }

local WEATHER_ICONS = {
	ElectricalStorm = "⛈", Blizzard = "🌨", RadiationLeak = "☢️", GoldenAtmosphere = "🌅", VoidDistortion = "🌀", AuroraBorealis = "🌌",
	DeepFreeze = "❄", BloodMoon = "🌕", SolarFlare = "☀", SignalNoise = "📡", PollenDrift = "🌼", RoseHaze = "🌸", AcidRain = "☔",
	MeteorShower = "☄", ScrapStorm = "🌪", NeonRain = "🌈", HeatHaze = "🔥", TotalEclipse = "🌑",
} :: { [string]: string }

local BOOST_ICONS = { Luck = "🧪", ShopLuck = "🛒", ClickScrap = "🔩", AutoScavenge = "⚙", MutationChance = "🧬", VariantChance = "✨" } :: { [string]: string }
local BOOST_NAMES = { Luck = "Luck boost", ShopLuck = "Shop luck boost", ClickScrap = "Scrap boost", AutoScavenge = "Automatic Scrap boost", MutationChance = "Mutation boost", VariantChance = "Special look boost" } :: { [string]: string }

local gui: ScreenGui
local row: Frame
local open: (string) -> ()
local shown: { [string]: Shown } = {}
local order: { string } = {}
local luck = 1 -- the total, from the server; the profile only has the one from when the player joined
local place = { FromBottom = true, X = 16, Y = 16, PerRow = 5 }

local tip: TextButton
local tipEdge: UIStroke
local tipName: TextLabel
local tipLines: Frame
local tipClock: TextLabel
local tipMore: TextLabel
local tipKey: string? = nil

----------------------------------------------------------------------
-- What is active, in words
----------------------------------------------------------------------

local function percent(value: number): string
	return string.format("%+d%%", math.floor(value * 100 + 0.5))
end

-- One modifier as a sentence: "+25% luck when crafting", "x2 {Scrap} from welding".
local function sentence(kind: string, mode: string, value: number, look: string?): string
	local much = if mode == "Add" then percent(value) else string.format("x%g", value)
	if kind == "Luck" then
		return much .. " luck when crafting"
	elseif kind == "ClickScrap" then
		return much .. " {Scrap} from welding"
	elseif kind == "AutoScavenge" then
		return much .. " automatic {Scrap}"
	elseif kind == "MutationChance" then
		return much .. " chance of a mutation"
	elseif kind == "VariantChance" then
		return much .. " chance of " .. (if look then look .. " parts" else "a special look")
	elseif kind == "ShopLuck" then
		return much .. " chance of rare parts in the shop"
	end
	return much .. " " .. kind
end

local function sentences(def: any): { string }
	-- The description names the look a special-look bonus goes to ("Frozen parts are 3x more likely").
	local look = string.match(def.Description or "", "(%u%a+) parts are")
	local out = {}
	for _, m in def.Modifiers or {} do
		table.insert(out, sentence(m.Kind, m.Mode, m.Value, look))
	end
	return out
end

local function boostName(id: string, kind: string): string
	for _, product in StoreConfig.Products or {} do
		for _, reward in product.Rewards or {} do
			if reward.Kind == "Boost" and reward.Id == id then
				return product.DisplayName
			end
		end
	end
	return BOOST_NAMES[kind] or "Boost"
end

local function collect(): { Effect }
	local out: { Effect } = {}
	local now = Ui.serverNow()
	local world = WorldState.Get()
	local weather = world.Weather
	if weather.Id ~= "Clear" then
		local look = weather.Def.Presentation
		table.insert(out, { Key = "Weather:" .. weather.Id, Icon = WEATHER_ICONS[weather.Id] or "☁", Accent = look and look.Accent or P.ElectricBlue, Name = weather.Def.DisplayName, Lines = sentences(weather.Def), EndsAt = weather.EndsAt, Screen = "Events" })
	end
	for _, ev in world.Events do
		local lines = sentences(ev.Def)
		table.insert(out, { Key = "Event:" .. ev.Id, Icon = ev.Def.Icon, Accent = ev.Def.Accent, Name = ev.Def.DisplayName, Lines = if #lines > 0 then lines else { ev.Def.Description }, EndsAt = ev.EndsAt, Screen = "Events" })
	end
	local season = world.Season
	if season then
		local lines = sentences(season.Def)
		table.insert(out, { Key = "Season:" .. season.Id, Icon = "🎉", Accent = season.Def.Palette.Primary, Name = season.Def.DisplayName, Lines = if #lines > 0 then lines else { season.Def.Tagline }, EndsAt = season.EndsAt, Screen = "Events" })
	end
	local profile = CoreClient.GetProfile() :: any
	if luck >= 1.05 then
		table.insert(out, { Key = "Luck", Icon = "🎲", Accent = P.SuccessGreen, Name = string.format("Luck x%.2f", luck), Lines = { "All your luck together.", "Rare parts come up more often when you craft." } })
	end
	local friends = (Players.LocalPlayer :: Player):GetAttribute("FriendsHere")
	if type(friends) == "number" and friends > 0 then
		local counted = math.min(friends, FriendLuck.MaxFriends)
		table.insert(out, {
			Key = "Friends", Icon = "👥", Accent = P.SuccessGreen, Name = if friends == 1 then "1 friend here" else friends .. " friends here",
			Lines = { percent(counted * FriendLuck.PerFriend) .. " luck when crafting", percent(counted * FriendLuck.CurrencyPerFriend) .. " {Scrap} and {Credits}" }, Screen = "Players",
		})
	end
	local boosts = {}
	for id, boost in (profile and profile.Boosts and profile.Boosts.Active or {}) :: { [string]: any } do
		if type(boost) == "table" and type(boost.ExpiresAt) == "number" and boost.ExpiresAt > now then
			table.insert(boosts, { Id = id, Boost = boost })
		end
	end
	table.sort(boosts, function(a, b)
		return a.Id < b.Id
	end)
	for _, entry in boosts do
		local b = entry.Boost
		table.insert(out, { Key = "Boost:" .. entry.Id, Icon = BOOST_ICONS[b.Kind] or "⬆", Accent = P.Gold, Name = boostName(entry.Id, b.Kind), Lines = { sentence(b.Kind, "Add", b.Value) }, EndsAt = b.ExpiresAt, Screen = "Store" })
	end
	return out
end

----------------------------------------------------------------------
-- Tooltip
----------------------------------------------------------------------

local function scaleNow(): number
	local s = gui:FindFirstChildOfClass("UIScale")
	return if s then s.Scale else 1
end

-- Just the number: "45s", "12m", "3h", "2d".
local function shortTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 86400 then
		return seconds // 86400 .. "d"
	elseif seconds >= 3600 then
		return seconds // 3600 .. "h"
	elseif seconds >= 60 then
		return seconds // 60 .. "m"
	end
	return seconds .. "s"
end

local function placeTip()
	local entry = if tipKey then shown[tipKey] else nil
	if not entry then
		return
	end
	local width = gui.AbsoluteSize.X / scaleNow()
	local at = entry.Button.Position
	local left = row.Position.X.Offset + at.X.Offset - SIZE / 2
	tip.Position = UDim2.new(0, math.clamp(left, 8, math.max(8, width - TIP_WIDTH - 8)), if place.FromBottom then 1 else 0, at.Y.Offset + (if place.FromBottom then -SIZE / 2 - 10 else SIZE / 2 + 14))
	tip.AnchorPoint = Vector2.new(0, if place.FromBottom then 1 else 0)
end

local function fillTip()
	local entry = if tipKey then shown[tipKey] else nil
	if not entry then
		return
	end
	local e = entry.Effect
	tipName.Text = e.Name
	tipName.TextColor3 = e.Accent:Lerp(P.White, 0.35)
	tipEdge.Color = e.Accent
	CurrencyIcon.setLine(tipLines, table.concat(e.Lines, "\n"))
	tipClock.Visible = e.EndsAt ~= nil
	if e.EndsAt then
		tipClock.Text = Ui.formatDuration(e.EndsAt - Ui.serverNow()) .. " left"
	end
	tipMore.Visible = e.Screen ~= nil
	tipMore.Text = if Ui.isTouch() then "Tap here to open" else "Click to open"
	placeTip()
end

local function hideTip()
	tipKey = nil
	tip.Visible = false
end

local function showTip(key: string)
	tipKey = key
	fillTip()
	tip.Visible = true
end

local function openFor(key: string)
	local entry = shown[key]
	local screen = entry and entry.Effect.Screen
	hideTip()
	if screen then
		open(screen)
	end
end

local function buildTip()
	tip = Ui.make("TextButton", { Name = "EffectTip", Text = "", AutoButtonColor = false, BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.04, BorderSizePixel = 0, Size = UDim2.fromOffset(TIP_WIDTH, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, ZIndex = 50, Parent = gui })
	Ui.corner(tip, 10)
	tipEdge = Ui.stroke(tip, P.Steel400, 2)
	Ui.padding(tip, 12)
	Ui.list(tip, Enum.FillDirection.Vertical, 5)
	tipName = Ui.label({ Font = Theme.Fonts.Heading, TextSize = 18, Text = "", LayoutOrder = 1, ZIndex = 50, Parent = tip })
	tipLines = CurrencyIcon.line({ TextSize = 15, LayoutOrder = 2, ZIndex = 50, Parent = tip }, "")
	tipClock = Ui.label({ Font = Theme.Fonts.Display, TextSize = 15, Text = "", LayoutOrder = 3, ZIndex = 50, Parent = tip })
	tipMore = Ui.label({ TextSize = 13, TextColor3 = P.Steel400, Text = "", LayoutOrder = 4, ZIndex = 50, Parent = tip })
	tip.Activated:Connect(function()
		if tipKey then
			openFor(tipKey)
		end
	end)
	-- On touch a tap anywhere else closes it.
	UserInputService.InputBegan:Connect(function(input)
		if tipKey == nil or input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local entry = shown[tipKey]
		for _, box in { tip :: GuiObject, entry and entry.Button } do
			local from, size = box.AbsolutePosition, box.AbsoluteSize
			if input.Position.X >= from.X and input.Position.X <= from.X + size.X and input.Position.Y >= from.Y and input.Position.Y <= from.Y + size.Y then
				return
			end
		end
		hideTip()
	end)
end

----------------------------------------------------------------------
-- The row
----------------------------------------------------------------------

local function build(effect: Effect): Shown
	local key = effect.Key
	local button = Ui.make("TextButton", { Name = string.gsub(key, ":", "_"), Text = "", AutoButtonColor = false, BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(SIZE, SIZE), Parent = row }) :: TextButton
	Ui.corner(button, SIZE / 2)
	local edge = Ui.stroke(button, effect.Accent, 2)
	local icon = Ui.make("TextLabel", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Theme.Fonts.Heading, TextSize = 23, TextColor3 = P.White, Text = "", Parent = button })
	local clock = Ui.make("TextLabel", { Name = "Clock", BackgroundColor3 = P.Steel900, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(36, 17), Font = Theme.Fonts.Display, TextSize = 13, TextColor3 = P.White, Text = "", ZIndex = 2, Parent = button })
	Ui.corner(clock, 8)
	local scale = Ui.make("UIScale", { Parent = button })
	if not Settings.Get("ReduceEffects") then
		scale.Scale = 0.3
		Ui.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	Ui.sounds(button, "")
	button.MouseEnter:Connect(function()
		if not Ui.isTouch() then
			showTip(key)
		end
	end)
	button.MouseLeave:Connect(function()
		if not Ui.isTouch() and tipKey == key then
			hideTip()
		end
	end)
	button.SelectionGained:Connect(function()
		showTip(key)
	end)
	button.SelectionLost:Connect(function()
		if tipKey == key then
			hideTip()
		end
	end)
	button.Activated:Connect(function()
		if not Ui.isTouch() then
			openFor(key)
		elseif tipKey == key then
			hideTip()
		else
			showTip(key)
		end
	end)
	return { Button = button, Icon = icon, Edge = edge, Clock = clock, Effect = effect }
end

local function layout()
	for i, key in order do
		local col, line = (i - 1) % place.PerRow, (i - 1) // place.PerRow
		local y = SIZE / 2 + place.Y + line * STEP_Y
		shown[key].Button.Position = UDim2.new(0, SIZE / 2 + col * STEP_X, if place.FromBottom then 1 else 0, if place.FromBottom then -y else y)
	end
	placeTip()
end

local function tick()
	local now = Ui.serverNow()
	for _, entry in shown do
		local ends = entry.Effect.EndsAt
		entry.Clock.Visible = ends ~= nil
		if ends then
			entry.Clock.Text = shortTime(ends - now)
		end
	end
	if tipKey then
		fillTip()
	end
end

local function refresh()
	local seen: { [string]: boolean } = {}
	order = {}
	for _, effect in collect() do
		local entry = shown[effect.Key]
		if entry then
			entry.Effect = effect
		else
			entry = build(effect)
			shown[effect.Key] = entry
		end
		entry.Icon.Text = effect.Icon
		entry.Edge.Color = effect.Accent
		seen[effect.Key] = true
		table.insert(order, effect.Key)
	end
	for key, entry in shown do
		if not seen[key] then
			if tipKey == key then
				hideTip()
			end
			entry.Button:Destroy()
			shown[key] = nil
		end
	end
	layout()
	tick()
end

-- Asks the server for the total luck, at most once every two seconds.
local asking = false
local function askLuck()
	if asking then
		return
	end
	asking = true
	task.delay(2, function()
		asking = false
		for id, pool in LootPools do
			if type(pool) == "table" and pool.Enabled ~= false and pool.LuckAllowed ~= false and pool.Cost then
				local reply = CoreClient.GetOdds(id)
				if reply.ok and type(reply.Odds.Luck) == "number" then
					luck = reply.Odds.Luck
					refresh()
				end
				return
			end
		end
	end)
end

local function changed()
	refresh()
	askLuck()
end

function EffectIcons.Place(fromBottom: boolean, x: number, y: number, perRow: number)
	place = { FromBottom = fromBottom, X = x, Y = y, PerRow = math.max(1, perRow) }
	row.Position = UDim2.fromOffset(x, 0)
	layout()
end

function EffectIcons.Init(parent: ScreenGui, openScreen: (string) -> ())
	gui = parent
	open = openScreen
	row = Ui.make("Frame", { Name = "Effects", BackgroundTransparency = 1, Position = UDim2.fromOffset(place.X, 0), Size = UDim2.fromScale(1, 1), Parent = gui })
	buildTip()
	refresh()
	WorldState.Changed:Connect(changed)
	;(Players.LocalPlayer :: Player):GetAttributeChangedSignal("FriendsHere"):Connect(changed)
	CoreClient.Ready:Connect(changed)
	CoreClient.DataChanged:Connect(function(area)
		if area == "Boosts" or area == "Upgrades" or area == "Collection" then
			changed()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			tick()
			-- A boost that ran out goes by itself.
			local now = Ui.serverNow()
			for key, entry in shown do
				if string.sub(key, 1, 6) == "Boost:" and (entry.Effect.EndsAt or math.huge) <= now then
					changed()
					break
				end
			end
		end
	end)
end

return EffectIcons
