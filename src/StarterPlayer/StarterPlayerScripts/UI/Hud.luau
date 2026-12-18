--!strict
--[[
	Hud
	Owner: Person 3 (World, UI and Events)

	Always-on interface:
	  - currency pills (top left)
	  - world status chips: weather, global events, season, with live countdowns (top centre)
	  - the FORGE click button (bottom centre)
	  - navigation (right column on desktop/gamepad, bottom row on touch)
]]

local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local WorldState = require(script.Parent.Lib.WorldState)
local ScreenManager = require(script.Parent.Screens.ScreenManager)

local Theme = Ui.Theme
local P = Ui.P

local Hud = {}

local gui: ScreenGui
local currencyLabels: { [string]: TextLabel } = {}
local statusRow: Frame
local countdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}
local nav: Frame

local NAV = {
	{ Screen = "Inventory", Text = "Inventory", Icon = "▦", Key = Enum.KeyCode.I },
	{ Screen = "Assembly", Text = "Robots", Icon = "🤖", Key = Enum.KeyCode.R },
	{ Screen = "Fight", Text = "Fight", Icon = "🥊", Key = Enum.KeyCode.G },
	{ Screen = "Machines", Text = "Machines", Icon = "⚙", Key = Enum.KeyCode.M },
	{ Screen = "Collection", Text = "Collection", Icon = "★", Key = Enum.KeyCode.C },
	{ Screen = "Events", Text = "Events", Icon = "⚡", Key = Enum.KeyCode.E },
	{ Screen = "Settings", Text = "Settings", Icon = "🔧", Key = nil },
}

local CURRENCIES = {
	{ Id = "Scrap", Icon = "⚙", Color = P.NeonOrange },
	{ Id = "Credits", Icon = "◈", Color = P.ElectricBlue },
	{ Id = "Cores", Icon = "◆", Color = P.EnergyPurple },
}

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
	for i, c in CURRENCIES do
		local pill = Ui.panel({ Size = UDim2.fromOffset(190, 36), LayoutOrder = i, BackgroundColor3 = P.Steel900, Parent = column })
		local icon = Ui.make("TextLabel", {
			BackgroundColor3 = c.Color,
			Size = UDim2.fromOffset(28, 28),
			Position = UDim2.fromOffset(4, 4),
			Text = c.Icon,
			Font = Theme.Fonts.Display,
			TextSize = 16,
			TextColor3 = P.Steel900,
			Parent = pill,
		})
		Ui.corner(icon, 6)
		currencyLabels[c.Id] = Ui.label({
			Text = "0",
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Heading - 2,
			Position = UDim2.fromOffset(42, 7),
			Size = UDim2.new(1, -50, 0, 0),
			Parent = pill,
		})
	end
end

local function refreshCurrencies()
	local values = GameData.GetCurrencies()
	for id, label in currencyLabels do
		local v = (values :: any)[id] or 0
		label.Text = Ui.formatNumber(v)
	end
end

----------------------------------------------------------------------
-- World status chips
----------------------------------------------------------------------

local function chip(text: string, accent: Color3, order: number, endsAt: number?): TextButton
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
	btn.Activated:Connect(function()
		ScreenManager.Open("Events")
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

	local w = snapshot.Weather
	if w.Id ~= "Clear" then
		chip("☁ " .. w.Def.DisplayName, w.Def.Presentation.Accent, 1, w.EndsAt)
	end
	for i, ev in snapshot.Events do
		chip(ev.Def.Icon .. " " .. ev.Def.DisplayName, ev.Def.Accent, 10 + i, ev.EndsAt)
	end
	if snapshot.Season then
		chip("🎉 " .. snapshot.Season.Def.DisplayName, snapshot.Season.Def.Palette.Primary, 50, snapshot.Season.EndsAt)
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
		c.label.Text = Ui.formatDuration(c.endsAt - now)
	end
end

----------------------------------------------------------------------
-- FORGE (click) button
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
		Text = "FORGE",
		Font = Theme.Fonts.Display,
		TextSize = 28,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(220, 72),
		Parent = gui,
	}, "Accent")
	forge.Activated:Connect(function()
		GameData.RequestClick()
	end)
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
		nav.Position = UDim2.new(0.5, 0, 1, -104)
		nav.Size = UDim2.fromOffset(0, 56)
		nav.AutomaticSize = Enum.AutomaticSize.X
		layout.FillDirection = Enum.FillDirection.Horizontal
	else
		nav.AnchorPoint = Vector2.new(1, 0.5)
		nav.Position = UDim2.new(1, -16, 0.5, 0)
		nav.Size = UDim2.fromOffset(150, 0)
		nav.AutomaticSize = Enum.AutomaticSize.Y
		layout.FillDirection = Enum.FillDirection.Vertical
	end
	for _, b in nav:GetChildren() do
		if b:IsA("TextButton") then
			b.Size = if touch then UDim2.fromOffset(64, 56) else UDim2.fromOffset(150, 44)
			local entry = NAV[b.LayoutOrder]
			b.Text = if touch then entry.Icon else entry.Icon .. "  " .. entry.Text
			b.TextSize = if touch then 22 else Theme.TextSize.Body
		end
	end
end

local function buildNav()
	nav = Ui.make("Frame", { Name = "Nav", BackgroundTransparency = 1, Parent = gui })
	Ui.list(nav, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	for i, entry in NAV do
		local btn = Ui.button({ Name = entry.Screen, LayoutOrder = i, TextXAlignment = Enum.TextXAlignment.Center, Parent = nav }, "Ghost")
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

function Hud.Init()
	gui = Ui.screenGui("IRONCLASH_Hud", 1)
	Ui.attachScale(gui)

	buildCurrencies()
	statusRow = Ui.make("Frame", {
		Name = "WorldStatus",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.new(0.6, 0, 0, 34),
		Parent = gui,
	})
	Ui.list(statusRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	buildForge()
	buildNav()

	refreshCurrencies()
	refreshStatus(WorldState.Get())
	GameData.Changed:Connect(function(what)
		if what == "Currencies" then
			refreshCurrencies()
		end
	end)
	WorldState.Changed:Connect(refreshStatus)

	-- Step aside while a fight is on screen: Person 2's combat HUD ("CombatHUD") uses the same
	-- corners, and the FORGE button would sit over the ring. Covers fighting and spectating.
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
