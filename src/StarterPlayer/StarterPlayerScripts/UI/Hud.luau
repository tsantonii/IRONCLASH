--!strict
--[[
	Hud
	Owner: Person 3 (World, UI and Events)

	Always-on interface:
	  - currency pills (top left)
	  - world status chips: weather, global events, season, with live countdowns (top centre)
	  - the WELD button (bottom centre): welds at your station, or shows the way to it
	  - daily, weekly and event missions under the currencies (UI/MissionPanel)
	  - how many friends are here and the luck and currency they give (Config.FriendLuck)
	  - navigation: big buttons (right column on desktop/gamepad, bottom row on touch), every
	    screen one tap away; Settings is the small gear at the top right
	  - the parts shop's chip: time until its next restock, opens the Shop screen
	  - the dancer button next to WELD opens the emote wheel (UI/EmoteWheel); a red number on Book = rewards waiting
	  - a gift chip when the daily gift is ready (opens the Daily screen)
	  - Market and Store (Robux) in the navigation, and a "+" on the Cores pill that opens the Store (Person 4)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local WorldState = require(script.Parent.Lib.WorldState)
local Station = require(script.Parent.Lib.Station)
local ScreenManager = require(script.Parent.Screens.ScreenManager)
local EmoteWheel = require(script.Parent.EmoteWheel)
local MissionPanel = require(script.Parent.MissionPanel)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local Settings = require(script.Parent.Lib.Settings)
local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
local PartShop = require(ReplicatedStorage.Config.PartShop)

local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local Hud = {}

local gui: ScreenGui
local currencyLabels: { [string]: TextLabel } = {}
local statusRow: Frame
local countdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}
local nav: Frame

local NAV = {
	{ Screen = "Robots", Text = "Robots", Icon = "🤖", Key = Enum.KeyCode.R },
	{ Screen = "Craft", Text = "Craft", Icon = "⚙", Key = Enum.KeyCode.M },
	{ Screen = "Fight", Text = "Fight", Icon = "🥊", Key = Enum.KeyCode.G },
	{ Screen = "Collection", Text = "Collection", Icon = "★", Key = Enum.KeyCode.C },
	{ Screen = "Players", Text = "Players", Icon = "🏆", Key = Enum.KeyCode.P },
	{ Screen = "Events", Text = "Events", Icon = "⚡", Key = Enum.KeyCode.E },
	{ Screen = "Market", Text = "Market", Icon = "🏪", Key = Enum.KeyCode.T },
	{ Screen = "Achievements", Text = "Book", Icon = "📖", Key = Enum.KeyCode.J },
	{ Screen = "Store", Text = "Store", Icon = "💎", Key = Enum.KeyCode.B },
}
local navButtons: { [string]: TextButton } = {}
local forgeButton: TextButton? = nil
local dailyReady = false

local CURRENCIES = { "Scrap", "Credits", "Cores" }
local currencyIcons: { [string]: Frame } = {}
local currencyShown: { [string]: number } = {} -- what the pill says now, on its way to the real amount
local currencyRun = 0

----------------------------------------------------------------------
-- Currencies
----------------------------------------------------------------------

local function buildCurrencies()
	local column = Ui.make("Frame", {
		Name = "Currencies",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(200, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Ui.list(column, Enum.FillDirection.Vertical, 6)
	for i, id in CURRENCIES do
		local color = CurrencyIcon.Colors[id]
		local pill = Ui.panel({ Size = UDim2.fromOffset(190, 36), LayoutOrder = i, BackgroundColor3 = Color3.new(1, 1, 1), Parent = column })
		Ui.gradient(pill, { P.Steel900:Lerp(color, 0.28), P.Steel900, P.Steel900 })
		currencyIcons[id] = CurrencyIcon.new({ Size = 28, Position = UDim2.fromOffset(6, 4), Parent = pill }, id)
		currencyLabels[id] = Ui.label({
			Text = "0",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Heading - 2,
			Position = UDim2.fromOffset(42, 7),
			Size = UDim2.new(1, -50, 0, 0),
			Parent = pill,
		})
		if id == "Cores" then
			-- Cores are bought with Robux: the "+" opens the Store.
			local plus = Ui.button({ Name = "GetCores", Text = "+", Font = Theme.Fonts.Display, TextSize = 20, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(28, 28), Parent = pill }, "Primary")
			plus.BackgroundColor3 = color
			plus.Activated:Connect(function()
				ScreenManager.Open("Store")
			end)
		end
	end
end

local function refreshCurrencies()
	local values = GameData.GetCurrencies()
	currencyRun += 1
	local run = currencyRun
	for id, label in currencyLabels do
		local target = (values :: any)[id] or 0
		local from = currencyShown[id]
		if from == nil or from == target or Settings.Get("ReduceEffects") then
			currencyShown[id] = target
			label.Text = Ui.formatNumber(target)
			continue
		end
		-- The number runs to its new value; gains make the icon jump and the number light up.
		if target > from then
			CurrencyIcon.bump(currencyIcons[id])
			label.TextColor3 = CurrencyIcon.Colors[id]:Lerp(P.White, 0.2)
		else
			label.TextColor3 = P.Steel400
		end
		Ui.tween(label, 0.6, { TextColor3 = P.White })
		task.spawn(function()
			local start = os.clock()
			while run == currencyRun do
				local a = math.min(1, (os.clock() - start) / 0.35)
				currencyShown[id] = if a >= 1 then target else math.floor(from + (target - from) * a)
				label.Text = Ui.formatNumber(currencyShown[id])
				if a >= 1 then
					return
				end
				task.wait()
			end
		end)
	end
end

----------------------------------------------------------------------
-- World status chips
----------------------------------------------------------------------

local function chip(text: string, accent: Color3, order: number, endsAt: number?, screen: string?): TextButton
	local btn = Ui.make("TextButton", {
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = P.Steel900,
		BackgroundTransparency = 0.1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		LayoutOrder = order,
		Parent = statusRow,
	})
	Ui.corner(btn, 17)
	Ui.stroke(btn, accent, 2)
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = btn })
	Ui.list(btn, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	Ui.make("TextLabel", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		Text = text,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Small + 1,
		TextColor3 = accent,
		LayoutOrder = 1,
		Parent = btn,
	})
	if endsAt then
		local timer = Ui.make("TextLabel", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			Text = "",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small + 1,
			TextColor3 = P.White,
			LayoutOrder = 2,
			Parent = btn,
		})
		table.insert(countdowns, { label = timer, endsAt = endsAt, prefix = "" })
	end
	Ui.sounds(btn, "")
	btn.Activated:Connect(function()
		ScreenManager.Open(screen or "Events")
	end)
	return btn
end

local function refreshStatus(snapshot: WorldState.Snapshot)
	for _, child in statusRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	table.clear(countdowns)

	-- The weather is always shown, with its boost (Core applies it; this is display only).
	local w = snapshot.Weather
	local boosts = {}
	for _, m in w.Def.Modifiers or {} do
		local s = if m.Mode == "Add" then { Add = m.Value, Multiply = 1 } else { Add = 0, Multiply = m.Value }
		local text = WorldState.FormatKind(m.Kind, s)
		if text then
			table.insert(boosts, text)
		end
	end
	local accent = if w.Def.Presentation and w.Def.Presentation.Accent then w.Def.Presentation.Accent else P.ElectricBlue
	chip((if w.Id == "Clear" then "☀ " else "☁ ") .. w.Def.DisplayName .. (if #boosts > 0 then " · " .. table.concat(boosts, ", ") else ""), accent, 1, if w.Id ~= "Clear" then w.EndsAt else nil)
	if dailyReady then
		chip("🎁 Daily gift ready!", P.Gold, 0, nil, "Daily")
	end
	chip("🛒 Shop", Color3.fromRGB(70, 230, 180), 2, 0, "Shop") -- 0: always the next restock
	for i, ev in snapshot.Events do
		chip(ev.Def.Icon .. " " .. ev.Def.DisplayName, ev.Def.Accent, 10 + i, ev.EndsAt)
	end
	if snapshot.Season then
		chip("🎉 " .. snapshot.Season.Def.DisplayName, snapshot.Season.Def.Palette.Primary, 50, snapshot.Season.EndsAt)
	end
	local friends = (Players.LocalPlayer :: Player):GetAttribute("FriendsHere")
	if type(friends) == "number" and friends > 0 then
		local counted = math.min(friends, FriendLuck.MaxFriends)
		chip(string.format("👥 %d friend%s: +%d%% luck, +%d%% Scrap and Credits", friends, if friends == 1 then "" else "s", math.floor(counted * FriendLuck.PerFriend * 100 + 0.5), math.floor(counted * FriendLuck.CurrencyPerFriend * 100 + 0.5)), P.SuccessGreen, 55, nil, "Craft")
	else
		chip(string.format("👥 +%d%% per friend here", math.floor(FriendLuck.PerFriend * 100 + 0.5)), P.Steel400, 55, nil, "Craft")
	end
	local luck = snapshot.Modifiers.Luck
	local luckText = luck and WorldState.FormatKind("Luck", luck)
	if luckText then
		chip("🍀 " .. luckText, P.SuccessGreen, 60)
	end
end

local function tickCountdowns()
	local now = Ui.serverNow()
	for _, c in countdowns do
		c.label.Text = Ui.formatDuration((if c.endsAt == 0 then PartShop.endsAt(now) else c.endsAt) - now)
	end
end

----------------------------------------------------------------------
-- WELD button
----------------------------------------------------------------------

local function popText(parent: GuiObject, text: string, color: Color3)
	local pop = Ui.make("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.random(-40, 40), 0, -10),
		Size = UDim2.fromOffset(120, 30),
		Text = text,
		Font = Theme.Fonts.Display,
		TextSize = 24,
		TextColor3 = color,
		TextStrokeTransparency = 0.4,
		Parent = parent,
	})
	Ui.tween(pop, 0.7, { Position = pop.Position - UDim2.fromOffset(0, 60), TextTransparency = 1, TextStrokeTransparency = 1 })
	task.delay(0.75, function()
		pop:Destroy()
	end)
end

local function buildForge()
	local forge = Ui.button({
		Name = "Forge",
		Text = "WELD",
		Sound = "",
		Font = Theme.Fonts.Display,
		TextSize = 28,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(220, 72),
		Parent = gui,
	}, "Accent")
	-- At your station it welds; anywhere else it switches on the trail that leads there.
	forge.Activated:Connect(function()
		if Station.IsWelding() then
			GameData.RequestClick()
		else
			SoundKit.Play("Click")
			Station.SetGuide(not Station.Guide)
		end
	end)
	local function mode()
		local welding = Station.IsWelding()
		forge.Text = if welding then "WELD" elseif Station.Guide then "FOLLOW THE TRAIL" else "GO TO MY STATION"
		forge.TextSize = if welding then 30 else 17
	end
	Station.Init()
	Station.Changed:Connect(mode)
	mode()
	forgeButton = forge
	local emotes = Ui.button({ Name = "Emotes", Text = "🕺", TextSize = 30, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 120, 1, -28), Size = UDim2.fromOffset(64, 64), Parent = gui }, "Ghost")
	emotes.Activated:Connect(EmoteWheel.Toggle)
	-- Show what the server actually paid (crits and combos included), not a guess.
	GameData.ClickConfirmed:Connect(function(result)
		if type(result) == "table" and type(result.Scrap) == "number" and result.Scrap > 0 then
			popText(forge, (if result.Crit then "CRIT +" else "+") .. Ui.formatNumber(result.Scrap), if result.Crit then P.NeonOrange else P.Gold)
		end
	end)
	return forge
end

----------------------------------------------------------------------
-- Navigation
----------------------------------------------------------------------

local function layoutNav()
	local touch = Ui.isTouch()
	local layout = nav:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	if touch then
		nav.AnchorPoint = Vector2.new(0.5, 1)
		nav.Position = UDim2.new(0.5, 0, 1, -110)
		nav.Size = UDim2.fromOffset(0, 64)
		nav.AutomaticSize = Enum.AutomaticSize.X
		layout.FillDirection = Enum.FillDirection.Horizontal
	else
		nav.AnchorPoint = Vector2.new(1, 0.5)
		nav.Position = UDim2.new(1, -16, 0.5, 0)
		nav.Size = UDim2.fromOffset(170, 0)
		nav.AutomaticSize = Enum.AutomaticSize.Y
		layout.FillDirection = Enum.FillDirection.Vertical
	end
	for _, b in nav:GetChildren() do
		if b:IsA("TextButton") then
			b.Size = if touch then UDim2.fromOffset(72, 64) else UDim2.fromOffset(170, 54)
			local entry = NAV[b.LayoutOrder]
			b.Text = if touch then entry.Icon else entry.Icon .. "  " .. entry.Text
			b.TextSize = if touch then 26 else Theme.TextSize.Body + 2
		end
	end
end

local function buildNav()
	nav = Ui.make("Frame", { Name = "Nav", BackgroundTransparency = 1, Parent = gui })
	Ui.list(nav, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	for i, entry in NAV do
		local btn = Ui.button({ Name = entry.Screen, LayoutOrder = i, TextXAlignment = Enum.TextXAlignment.Center, Parent = nav }, if entry.Screen == "Store" then "Accent" else "Ghost")
		navButtons[entry.Screen] = btn
		btn.Activated:Connect(function()
			ScreenManager.Toggle(entry.Screen)
		end)
	end
	layoutNav()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layoutNav)

	-- Keyboard shortcuts.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not gui.Enabled then
			return
		end
		for _, entry in NAV do
			if entry.Key and input.KeyCode == entry.Key then
				ScreenManager.Toggle(entry.Screen)
			end
		end
	end)
end

----------------------------------------------------------------------

-- The button for a screen ("Robots", "Craft", ...) or "Forge", for the tutorial to point at.
function Hud.GetButton(name: string): GuiObject?
	if name == "Forge" then
		return forgeButton
	end
	return navButtons[name]
end

-- How many achievement rewards are waiting: a red number on the Book button.
function Hud.SetBookReady(ready: number)
	local button = navButtons.Achievements
	if not button then
		return
	end
	local dot = button:FindFirstChild("Ready") :: any
	if dot == nil then
		dot = Ui.make("TextLabel", { Name = "Ready", BackgroundColor3 = P.WarningRed, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 6, 0, -6), Size = UDim2.fromOffset(26, 26), Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = P.White, Parent = button })
		Ui.corner(dot, 13)
	end
	dot.Text = tostring(ready)
	dot.Visible = ready > 0
end

-- Shows or hides the daily-gift chip.
function Hud.SetDailyReady(ready: boolean)
	if ready ~= dailyReady then
		dailyReady = ready
		refreshStatus(WorldState.Get())
	end
end

function Hud.Init()
	gui = Ui.screenGui("IRONCLASH_Hud", 1)
	Ui.attachScale(gui)

	buildCurrencies()
	statusRow = Ui.make("Frame", {
		Name = "WorldStatus",
		BackgroundTransparency = 1,
		-- Between the currencies and the gear; on a narrow screen the chips go on to a second line.
		Position = UDim2.fromOffset(218, 12),
		Size = UDim2.new(1, -290, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Ui.list(statusRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center).Wraps = true
	buildForge()
	buildNav()
	MissionPanel.Init(gui, UDim2.fromOffset(16, 150))
	-- Settings: a small gear in the top right, out of the way of the main buttons.
	local gear = Ui.button({ Name = "Settings", Text = "⚙", TextSize = 22, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(44, 44), Parent = gui }, "Ghost")
	gear.Activated:Connect(function()
		ScreenManager.Toggle("Settings")
	end)
	navButtons.Settings = gear

	refreshCurrencies()
	refreshStatus(WorldState.Get())
	GameData.Changed:Connect(function(what)
		if what == "Currencies" then
			refreshCurrencies()
		end
	end)
	WorldState.Changed:Connect(refreshStatus)
	;(Players.LocalPlayer :: Player):GetAttributeChangedSignal("FriendsHere"):Connect(function()
		refreshStatus(WorldState.Get())
	end)

	-- Step aside while a fight is on screen: Person 2's combat HUD ("CombatHUD") uses the same
	-- corners, and the WELD button would sit over the ring. Covers fighting and spectating.
	local playerGui = gui.Parent :: Instance
	local function syncCombat()
		gui.Enabled = playerGui:FindFirstChild("CombatHUD") == nil
	end
	playerGui.ChildAdded:Connect(function(child)
		if child.Name == "CombatHUD" then
			syncCombat()
		end
	end)
	playerGui.ChildRemoved:Connect(function(child)
		if child.Name == "CombatHUD" then
			syncCombat()
		end
	end)
	syncCombat()

	task.spawn(function()
		while true do
			tickCountdowns()
			task.wait(1)
		end
	end)
end

return Hud
