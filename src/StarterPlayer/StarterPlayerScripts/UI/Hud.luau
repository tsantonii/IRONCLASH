--!strict
--[[
	Hud
	Owner: Person 3 (World, UI and Events)

	Always-on interface, kept calm: nothing at the top centre, nothing that moves by itself.
	  - top left: currency pills; the "+" on Cores opens the Store
	  - what is active now (weather, events, boosts, friends): small round icons, UI/EffectIcons. Bottom left; on
	    touch under the currencies, because the thumbstick has the bottom left
	  - navigation: every screen in one block. Desktop: a column at the right, four big ones (Robots, Craft, Shop with
	    the time until its restock, Market) and six small ones. Touch: two rows at the top right, away from Jump
	  - bottom middle: FIGHT, with "Go weld" beside it, which shows the trail to the player's own station.
	    At the station: WELD in the middle (heat, combo and pay: UI/WeldMeter), "Upgrade station" with its price at
	    its left and FIGHT at its right

	  Hud.Init()
	  Hud.GetButton(name)   a screen's button ("Robots", "Craft", ...), "Forge" (WELD), "Upgrade" or "GoWeld",
	                        for the tutorial to point at
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local Station = require(script.Parent.Lib.Station)
local ScreenManager = require(script.Parent.Screens.ScreenManager)
local EffectIcons = require(script.Parent.EffectIcons)
local EmoteWheel = require(script.Parent.EmoteWheel)
local WeldMeter = require(script.Parent.WeldMeter)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local Settings = require(script.Parent.Lib.Settings)
local PartShop = require(ReplicatedStorage.Config.PartShop)
local Weld = require(ReplicatedStorage.Config.Weld)

local Theme = Ui.Theme
local P = Ui.P
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)

local Hud = {}

local gui: ScreenGui
local scale: UIScale
local currencyLabels: { [string]: TextLabel } = {}

-- Main: one of the four big ones, in its own colour. The rest are small and quiet.
local NAV = {
	{ Name = "Robots", Icon = "🤖", Key = Enum.KeyCode.R, Main = true, Color = Color3.fromRGB(38, 140, 255) },
	{ Name = "Craft", Icon = "🔧", Key = Enum.KeyCode.M, Main = true, Color = Color3.fromRGB(255, 122, 26) },
	{ Name = "Shop", Icon = "🛒", Key = Enum.KeyCode.X, Main = true, Color = Color3.fromRGB(16, 178, 150) },
	{ Name = "Market", Icon = "🏪", Key = Enum.KeyCode.T, Main = true, Color = Color3.fromRGB(46, 176, 80) },
	{ Name = "Collection", Icon = "📖", Key = Enum.KeyCode.C },
	{ Name = "Players", Icon = "🏆", Key = Enum.KeyCode.P },
	{ Name = "Events", Icon = "🎉", Key = Enum.KeyCode.E },
	{ Name = "Store", Icon = "💎", Key = Enum.KeyCode.B },
	{ Name = "Dance", Icon = "🕺" }, -- the emote wheel has its own key (V)
	{ Name = "Settings", Icon = "⚙" },
} :: { { Name: string, Icon: string, Key: Enum.KeyCode?, Main: boolean?, Color: Color3? } }
local FIGHT_KEY = Enum.KeyCode.G

local navButtons: { [string]: TextButton } = {}
local fightButton: TextButton
local HOLD_SECONDS = 0.16 -- between welds while WELD is held down
local weldButton: TextButton
local goButton: TextButton
local upgradeButton: TextButton
local upgradePrice: CurrencyIcon.Price
local couldUpgrade = false
local shopClock: TextLabel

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
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.fromOffset(184, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = gui,
	})
	Ui.list(column, Enum.FillDirection.Vertical, 6)
	for i, id in CURRENCIES do
		local color = CurrencyIcon.Colors[id]
		local pill = Ui.make("Frame", { Name = id, Size = UDim2.fromOffset(184, 38), LayoutOrder = i, BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.12, BorderSizePixel = 0, Parent = column })
		Ui.corner(pill, 19)
		Ui.stroke(pill, color, 1.5, 0.45)
		currencyIcons[id] = CurrencyIcon.new({ Size = 28, Position = UDim2.fromOffset(7, 5), Parent = pill }, id)
		currencyLabels[id] = Ui.label({
			Text = "0",
			Font = Theme.Fonts.Display,
			TextSize = 20,
			TextWrapped = false,
			TextYAlignment = Enum.TextYAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.None,
			Position = UDim2.fromOffset(44, 0),
			Size = UDim2.new(1, -52, 1, 0),
			Parent = pill,
		})
		if id == "Cores" then
			-- Cores are bought with Robux: the "+" opens the Store. The part that takes the tap is bigger than it looks.
			local plus = Ui.make("TextButton", { Name = "GetCores", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 6, 0.5, 0), Size = UDim2.fromOffset(46, 46), Parent = pill }) :: TextButton
			local face = Ui.make("TextLabel", { Text = "+", Font = Theme.Fonts.Display, TextSize = 21, TextColor3 = P.White, BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), Parent = plus })
			Ui.corner(face, 14)
			Ui.sounds(plus)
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
-- Welding: WELD, "Upgrade station", "Go weld"
----------------------------------------------------------------------

local function refreshUpgrade()
	local level = GameData.GetStation().Level
	local nextLevel = Weld.Levels[level + 1]
	upgradeButton.Visible = Station.IsWelding() and nextLevel ~= nil
	if not nextLevel then
		return
	end
	local cost = nextLevel.Cost or 0
	local can = (GameData.GetCurrencies()[Weld.Currency] or 0) >= cost
	upgradePrice.Set("", cost)
	upgradePrice.Enable(can)
	;(upgradeButton:FindFirstChild("Caption") :: TextLabel).TextTransparency = if can then 0 else 0.35
	;(upgradeButton:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = if can then P.Gold else P.Steel400
	if can and not couldUpgrade and upgradeButton.Visible then
		CurrencyIcon.bump(upgradePrice.Icon) -- just now affordable
	end
	couldUpgrade = can
end

local function buildWelding()
	weldButton = Ui.button({ Name = "Forge", Text = "WELD", Sound = "", Font = Theme.Fonts.Display, TextSize = 32, Visible = false, AnchorPoint = Vector2.new(0.5, 1), Parent = gui }, "Accent")
	-- Only there while the player stands at their own station. Holding it welds on and on; quick taps are a bit faster.
	local holding: InputObject? = nil
	weldButton.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		holding = input
		task.spawn(function()
			while holding == input and gui.Enabled and weldButton.Visible and Station.IsWelding() do
				GameData.RequestClick()
				task.wait(HOLD_SECONDS)
			end
		end)
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input == holding or (holding and input.UserInputType == Enum.UserInputType.MouseButton1) then
			holding = nil
		end
	end)
	weldButton.Activated:Connect(function(input)
		-- A gamepad or the keyboard; the mouse and fingers are handled above.
		if input and input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch and Station.IsWelding() then
			GameData.RequestClick()
		end
	end)
	WeldMeter.Attach(weldButton) -- heat, combo and what each press paid (the server's numbers)

	upgradeButton = Ui.button({ Name = "Upgrade", Text = "", Font = Theme.Fonts.Heading, TextSize = 22, Visible = false, AnchorPoint = Vector2.new(0.5, 1), Parent = gui }, "Primary")
	upgradePrice = CurrencyIcon.price(upgradeButton, Weld.Currency)
	;(upgradeButton:FindFirstChild("Price") :: Frame).Position = UDim2.fromScale(0.5, 0.67)
	Ui.make("TextLabel", { Name = "Caption", BackgroundTransparency = 1, Position = UDim2.fromScale(0, 0.12), Size = UDim2.fromScale(1, 0.32), Font = Theme.Fonts.Heading, TextSize = 16, TextColor3 = P.White, Text = "Upgrade station", Parent = upgradeButton })
	upgradeButton.Activated:Connect(function()
		ScreenManager.Open("Station")
	end)

	goButton = Ui.button({ Name = "GoWeld", Text = "⚒ Go weld", TextSize = 17, AnchorPoint = Vector2.new(0.5, 1), Parent = gui }, "Ghost")
	goButton.Activated:Connect(function()
		Station.SetGuide(not Station.Guide)
	end)
end

----------------------------------------------------------------------
-- Navigation
----------------------------------------------------------------------

local function feedback(button: TextButton, stroke: UIStroke, rest: number)
	local press = Ui.make("UIScale", { Parent = button })
	button.MouseEnter:Connect(function()
		stroke.Transparency = 0
		Ui.tween(press, Theme.TweenFast, { Scale = 1.03 })
	end)
	button.MouseLeave:Connect(function()
		stroke.Transparency = rest
		Ui.tween(press, Theme.TweenFast, { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		Ui.tween(press, 0.08, { Scale = 0.95 })
	end)
	button.MouseButton1Up:Connect(function()
		Ui.tween(press, 0.18, { Scale = 1 })
	end)
	Ui.sounds(button)
end

local function navButton(name: string, text: string, icon: string, color: Color3?): TextButton
	local button = Ui.make("TextButton", { Name = name, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = if color then WHITE else P.Steel800, BackgroundTransparency = if color then 0 else 0.08, BorderSizePixel = 0, Parent = gui }) :: TextButton
	Ui.corner(button, 12)
	if color then
		Ui.gradient(button, { color:Lerp(WHITE, 0.08), color:Lerp(BLACK, 0.3) }, false, 90)
	end
	local rest = if color then 0.35 else 0.5
	feedback(button, Ui.stroke(button, if color then color:Lerp(WHITE, 0.45) else P.Steel400, 1.5, rest), rest)
	Ui.make("TextLabel", { Name = "Icon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Font = Theme.Fonts.Heading, Text = icon, TextColor3 = P.White, Parent = button })
	local label = Ui.make("TextLabel", { Name = "Label", BackgroundTransparency = 1, Font = Theme.Fonts.Heading, Text = text, TextColor3 = P.White, Parent = button })
	if color then
		Ui.make("UIStroke", { Color = color:Lerp(BLACK, 0.7), Thickness = 1.5, Transparency = 0.2, Parent = label })
	end
	return button
end

-- Icon at the left with the word beside it, or the icon above the word.
local function arrange(button: TextButton, width: number, height: number, tile: boolean, textSize: number)
	button.Size = UDim2.fromOffset(width, height)
	local icon = button:FindFirstChild("Icon") :: TextLabel
	local label = button:FindFirstChild("Label") :: TextLabel
	label.TextSize = textSize
	if tile then
		icon.TextSize = math.floor(height * 0.42)
		icon.Position = UDim2.fromScale(0.5, 0.36)
		label.Position = UDim2.new(0, 0, 1, -21)
		label.Size = UDim2.new(1, 0, 0, 17)
		label.TextXAlignment = Enum.TextXAlignment.Center
	else
		icon.TextSize = math.floor(height * 0.5)
		icon.Position = UDim2.new(0, height * 0.52, 0.5, 0)
		label.Position = UDim2.fromOffset(height * 0.98, 0)
		label.Size = UDim2.new(1, -height * 0.98, 1, 0)
		label.TextXAlignment = Enum.TextXAlignment.Left
	end
end

local function layoutBottom()
	local touch = Ui.isTouch()
	local welding = Station.IsWelding()
	local gap = if touch then 8 else 10
	local height = if touch then 64 else 74
	local function place(button: TextButton, x: number, width: number, tall: number?)
		button.Size = UDim2.fromOffset(width, tall or height)
		button.Position = UDim2.new(0.5, x, 1, -16 - (height - (tall or height)) / 2)
	end
	weldButton.Visible = welding
	goButton.Visible = not welding
	local middle = if touch then 190 else 240
	local fight = if not welding then middle elseif touch then 140 else 180
	local left = if touch then 158 else 190
	place(weldButton, 0, middle)
	place(upgradeButton, -(middle + left) / 2 - gap, left)
	place(goButton, -(middle + 136) / 2 - gap, 136, if touch then 50 else 54)
	arrange(fightButton, fight, height, false, if welding or touch then 25 else 32)
	fightButton.Position = UDim2.new(0.5, if welding then (middle + fight) / 2 + gap else 0, 1, -16 - height / 2)
	goButton.Text = if Station.Guide then "Hide trail" else "⚒ Go weld"

	-- The icons keep clear of the widest bottom row, so they never move when it changes.
	if touch then
		EffectIcons.Place(false, 16, 12 + 3 * 44 + 6, 6)
	else
		local free = gui.AbsoluteSize.X / scale.Scale / 2 - middle / 2 - gap - left - 16 - 12
		EffectIcons.Place(true, 16, 24, math.clamp(math.floor((free + 8) / 52), 2, 8))
	end
	refreshUpgrade()
end

local function layoutNav()
	local touch = Ui.isTouch()
	local mains, small = 0, 0
	for _, entry in NAV do
		local button = navButtons[entry.Name]
		if touch then
			-- Two rows of five at the top right.
			local index = mains + small
			local col, line = index % 5, index // 5
			local height = if line == 0 then 62 else 54
			arrange(button, 74, height, true, 13)
			button.Position = UDim2.new(1, -16 - 37 - (4 - col) * 80, 0, if line == 0 then 12 + 31 else 12 + 62 + 6 + 27)
		elseif entry.Main then
			arrange(button, 176, 56, false, 20)
			button.Position = UDim2.new(1, -16 - 88, 0.5, -216 + 28 + mains * 64)
		else
			arrange(button, 84, 54, true, 13)
			button.Position = UDim2.new(1, -16 - 176 + 42 + (small % 2) * 92, 0.5, -216 + 4 * 64 + 6 + 27 + (small // 2) * 62)
		end
		if entry.Main then
			mains += 1
		else
			small += 1
		end
	end
	if touch then
		-- The shop's clock sits in the corner of its tile, its picture makes room.
		(navButtons.Shop:FindFirstChild("Icon") :: TextLabel).Position = UDim2.fromScale(0.27, 0.36)
		shopClock.Position = UDim2.new(1, -4, 0, 13)
	else
		shopClock.Position = UDim2.new(1, -12, 0.5, -8)
	end
end

local function layout()
	layoutBottom()
	layoutNav()
end

local function buildNav()
	fightButton = navButton("Fight", "FIGHT", "🥊", Color3.fromRGB(232, 48, 62))
	;(fightButton:FindFirstChild("Label") :: TextLabel).Font = Theme.Fonts.Display
	fightButton.Activated:Connect(function()
		ScreenManager.Toggle("Fight")
	end)
	for _, entry in NAV do
		local button = navButton(entry.Name, entry.Name, entry.Icon, entry.Color)
		navButtons[entry.Name] = button
		button.Activated:Connect(function()
			if entry.Name == "Dance" then
				EmoteWheel.Toggle()
			else
				ScreenManager.Toggle(entry.Name)
			end
		end)
	end
	shopClock = Ui.make("TextLabel", { Name = "Clock", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(40, 16), Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = P.White, TextXAlignment = Enum.TextXAlignment.Right, Text = "", Parent = navButtons.Shop })

	-- Keyboard shortcuts.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not gui.Enabled or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode == FIGHT_KEY then
			ScreenManager.Toggle("Fight")
		end
		for _, entry in NAV do
			if entry.Key == input.KeyCode then
				ScreenManager.Toggle(entry.Name)
			end
		end
	end)
end

----------------------------------------------------------------------

function Hud.GetButton(name: string): GuiObject?
	if name == "Forge" then
		return weldButton
	elseif name == "Upgrade" then
		return upgradeButton
	elseif name == "GoWeld" then
		return goButton
	elseif name == "Fight" then
		return fightButton
	end
	return navButtons[name]
end

function Hud.Init()
	gui = Ui.screenGui("IRONCLASH_Hud", 1)
	scale = Ui.attachScale(gui)

	Station.Init()
	buildCurrencies()
	EffectIcons.Init(gui, ScreenManager.Open)
	buildWelding()
	buildNav()
	layout()
	refreshCurrencies()

	Station.Changed:Connect(layoutBottom)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(layout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	scale:GetPropertyChangedSignal("Scale"):Connect(layout)
	GameData.Changed:Connect(function(what)
		if what == "Currencies" or what == "Ready" then
			refreshCurrencies()
		end
		if what == "Currencies" or what == "Station" or what == "Ready" then
			refreshUpgrade()
		end
	end)

	-- Step aside while a fight is on screen: the combat HUD ("CombatHUD") uses the same corners, and the WELD
	-- button would sit over the ring. Covers fighting and spectating.
	local playerGui = gui.Parent :: Instance
	local function syncCombat()
		gui.Enabled = playerGui:FindFirstChild("CombatHUD") == nil
	end
	for _, signal in { playerGui.ChildAdded, playerGui.ChildRemoved } do
		signal:Connect(function(child)
			if child.Name == "CombatHUD" then
				syncCombat()
			end
		end)
	end
	syncCombat()

	task.spawn(function()
		while true do
			local now = Ui.serverNow()
			shopClock.Text = Ui.formatDuration(PartShop.endsAt(now) - now)
			task.wait(1)
		end
	end)
end

return Hud