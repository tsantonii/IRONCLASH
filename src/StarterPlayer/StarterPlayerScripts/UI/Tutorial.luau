--!strict
--[[
	Tutorial
	Owner: Person 3 (World, UI and Events)

	The first minutes, one short sentence at a time: walk to the station, weld, craft a part, equip it, fight,
	take the reward, upgrade the station. A slim card says what to do, with a Skip button that is always there; a ring
	points at the button for it, also inside an open screen, where the rest is dimmed.

	The step is worked out from what the player already has and did (Tutorial.current), never counted: a step that is
	done early or in another order is simply passed, and rejoining goes on where it was. Only the first fight is not
	saved anywhere, so leaving between the fight and the upgrade asks for that short fight again.
	It starts once the player is fully connected (contracts section 10) and Core says the tutorial isn't done.
	Finishing or skipping calls CoreClient.SetTutorialDone(), so it never shows again on any device.

	During the first fight a line at the bottom says what the circles are for.
	The card keeps out of the way: at the top while walking around, in the title bar of an open screen when there is
	room, else on the side away from the button. It hides during a fight until the result card,
	and while a robot's panel is open.

	Buttons it points at, by name: Craft "OpenButton", Robots "EquipBest" or "EquipButton", Fight "StartFight",
	Station "UpgradeButton". A name that isn't there: the ring goes around the whole screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local Settings = require(script.Parent.Lib.Settings)
local Station = require(script.Parent.Lib.Station)
local Reveal = require(script.Parent.Reveal)
local CurrencyIcon = require(script.Parent.Components.CurrencyIcon)
local CoreClient = require(ReplicatedStorage.Shared.CoreClient)
local CombatNet = require(ReplicatedStorage.Shared.Combat.CombatNet) :: any
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Weld = require(ReplicatedStorage.Config.Weld)

local Theme = Ui.Theme
local P = Ui.P

local Tutorial = {}

Tutorial.STEPS = { "Walk", "Weld", "Craft", "Equip", "Fight", "Collect", "Upgrade" }

-- What the steps look at. Walked, Fought and Collected are of this session, the rest is the player's data.
export type Facts = {
	Walked: boolean, Welded: boolean, HasPart: boolean, Equipped: boolean, Fought: boolean, Collected: boolean, Level: number,
}

type Deps = { GetButton: (string) -> GuiObject?, OpenScreen: (string) -> (), CloseScreen: () -> (), Opened: RBXScriptSignal }
-- What the card shows now. Target: what the ring goes around. Need: a bar towards this much Scrap.
type View = { Text: string, Target: GuiObject?, Dim: boolean?, Need: number?, Action: string?, Run: (() -> ())? }

local CARD_WIDTH, SLIM_WIDTH, LEAST_WIDTH = 500, 470, 400
local SCREEN_BUTTONS = {
	Craft = { "OpenButton" }, Robots = { "EquipBest", "EquipButton" }, Fight = { "StartFight" }, Station = { "UpgradeButton" },
} :: { [string]: { string } }

local deps: Deps
local gui: ScreenGui
local pointerGui: ScreenGui
local hintGui: ScreenGui -- what the circles are for, during the first fight
local card: Frame
local dots: { Frame } = {}
local count: TextLabel
local sentence: Frame
local bar: Frame
local barFill: Frame
local barText: TextLabel
local actionButton: TextButton
local skipButton: TextButton
local ring: Frame
local dims: { Frame } = {}

local running = false
local finished = false
local openScreen: string? = nil
local walked, welded, fought, won, collected = false, false, false, false, false
local starting = false
local fightError: string? = nil
local view: View? = nil
local stepShown = 0
local slimWidth = SLIM_WIDTH -- narrower in the title bar of a screen with a long title
local grow = 0 -- how far the ring still is from its target (it closes in when the target changes)
local ringOn: GuiObject? = nil

----------------------------------------------------------------------
-- Which step
----------------------------------------------------------------------

-- The first step that isn't done, or #STEPS + 1. Later steps carry the earlier ones with them.
function Tutorial.current(f: Facts): number
	if f.Level >= 2 and f.Fought and f.Collected and f.Equipped then
		return 8
	elseif f.Fought and f.Equipped then
		return if not f.Collected then 6 else 7
	elseif f.Equipped then
		return 5
	elseif f.HasPart then
		return 4
	elseif f.Welded then
		return 3
	end
	return if f.Walked then 2 else 1
end

local function craftPrice(): number
	local cheapest = math.huge
	for _, m in GameData.GetMachines() do
		if m.Price.Currency == "Scrap" then
			cheapest = math.min(cheapest, m.Price.Amount)
		end
	end
	return if cheapest == math.huge then 0 else cheapest
end

local function scrap(): number
	return GameData.GetCurrencies().Scrap or 0
end

-- How many parts the robot that fights has on.
local function partsOn(): number
	local count = 0
	for _, robot in GameData.GetRobots() do
		if robot.Active then
			for _ in robot.Parts do
				count += 1
			end
		end
	end
	return count
end

local function facts(): Facts
	local hasPart = next(GameData.GetInventory()) ~= nil
	walked = walked or Station.IsWelding()
	welded = welded or hasPart or scrap() >= craftPrice()
	return { Walked = walked, Welded = welded, HasPart = hasPart, Equipped = partsOn() > 0, Fought = fought, Collected = collected, Level = GameData.GetStation().Level }
end

----------------------------------------------------------------------
-- What to show for it
----------------------------------------------------------------------

local function onScreen(target: Instance?): boolean
	local at = target
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		at = at.Parent
	end
	return at ~= nil and (not at:IsA("ScreenGui") or at.Enabled)
end

-- The button for a step inside its open screen, or the whole screen when it has no such button (yet).
local function inScreen(name: string): (GuiObject?, string?)
	local window = Ui.playerGui():FindFirstChild("IRONCLASH_Screens")
	window = window and window:FindFirstChild("Window")
	local body = window and window:FindFirstChild("Body")
	local screen = body and body:FindFirstChild(name)
	if not screen then
		return nil, nil
	end
	for _, id in SCREEN_BUTTONS[name] do
		local button = screen:FindFirstChild(id, true)
		if button and button:IsA("GuiObject") and onScreen(button) then
			return button, id
		end
	end
	return screen :: GuiObject, nil
end

-- "Go to a screen and press its button": the HUD button, then the one inside; another screen gets a button to it.
local function goTo(name: string, outside: string, inside: string): View
	if openScreen == name then
		local target, id = inScreen(name)
		return { Text = if name == "Robots" and id == "EquipBest" then "Press Equip best" else inside, Target = target, Dim = id ~= nil }
	elseif openScreen then
		return { Text = outside, Action = "Go to " .. name, Run = function()
			deps.OpenScreen(name)
		end }
	end
	return { Text = outside, Target = deps.GetButton(name) }
end

-- Welding until there is enough Scrap for something.
local function weldFor(text: string, need: number): View
	if openScreen then
		return { Text = string.format("Weld for {Scrap:%d} more", math.max(0, need - scrap())), Action = "Go weld", Run = function()
			deps.CloseScreen()
			if not Station.IsWelding() then
				Station.SetGuide(true)
			end
		end }
	elseif not Station.IsWelding() then
		return { Text = "Follow the trail to your station", Target = if Station.Guide then nil else deps.GetButton("GoWeld"), Need = need }
	end
	return { Text = text, Target = deps.GetButton("Forge"), Need = need }
end

local function startFight()
	if starting then
		return
	end
	starting = true
	fightError = nil
	task.spawn(function()
		local ok = CombatNet.StartTutorial()
		if ok then
			task.wait(3) -- the fight takes the screen
		else
			fightError = "That didn't start. Try again"
			SoundKit.Play("Error")
		end
		starting = false
	end)
end

local function resultCard(): Instance?
	local hud = Ui.playerGui():FindFirstChild("CombatHUD")
	return hud and hud:FindFirstChild("Result")
end

local function viewFor(step: number): View
	if step == 1 then
		if openScreen then
			return weldFor("", craftPrice())
		end
		return { Text = "Follow the trail to your station", Target = if Station.Guide then nil else deps.GetButton("GoWeld") }
	elseif step == 2 then
		return weldFor("Hold WELD to make {Scrap}", craftPrice())
	elseif step == 3 then
		if scrap() < craftPrice() then
			return weldFor("Weld until you can craft a part", craftPrice())
		end
		return goTo("Craft", "Craft your first part", "Make your first part here")
	elseif step == 4 then
		return goTo("Robots", "Equip your part", "Pick your part, then press Equip")
	elseif step == 5 then
		local target, id = nil, nil
		if openScreen == "Fight" then
			target, id = inScreen("Fight")
		end
		if id then
			return { Text = "Win your first fight", Target = target, Dim = true } -- a robot with every part can go straight in
		end
		return { Text = fightError or "Win your first fight", Action = if starting then "..." else "Start fight", Run = startFight }
	elseif step == 6 then
		local result = resultCard()
		local button = result and result:FindFirstChild("Continue", true)
		local paid = result and result:FindFirstChild("Rewards", true) :: GuiObject?
		return { Text = if paid and paid.Visible then "This is what you won. Take it!" elseif won then "You won! Press Continue" else "Good try! Press Continue", Target = button :: GuiObject? }
	end
	local nextLevel = Weld.Levels[2]
	if scrap() < (nextLevel.Cost or 0) then
		return weldFor("Weld for your first station upgrade", nextLevel.Cost or 0)
	elseif openScreen == "Station" or openScreen == nil and Station.IsWelding() then
		local v = goTo("Station", "Upgrade for more {Scrap} per weld", "Upgrade your station")
		if openScreen == nil then
			v.Target = deps.GetButton("Upgrade")
		end
		return v
	elseif openScreen then
		return { Text = "Upgrade your station", Action = "Go to Station", Run = function()
			deps.OpenScreen("Station")
		end }
	end
	return { Text = "Upgrade your station", Action = "Open Station", Run = function()
		deps.OpenScreen("Station")
	end }
end

----------------------------------------------------------------------
-- The card
----------------------------------------------------------------------

local function layoutCard(slim: boolean, v: View)
	local buttons = 72 + (if v.Action then 142 else 0)
	card.Size = UDim2.fromOffset(if slim then slimWidth else CARD_WIDTH, if slim then 52 elseif v.Need then 96 else 70)
	skipButton.Position = UDim2.new(1, -8, 0.5, 0)
	actionButton.Position = UDim2.new(1, -8 - 64 - 8, 0.5, 0)
	actionButton.Visible = v.Action ~= nil
	actionButton.Text = v.Action or ""
	for _, dot in dots do
		dot.Visible = not slim
	end
	count.Position = if slim then UDim2.fromOffset(14, 0) else UDim2.fromOffset(14 + #dots * 14 + 12, 10)
	count.Size = UDim2.new(0, 40, if slim then 1 else 0, if slim then 0 else 14)
	sentence.Position = if slim then UDim2.fromOffset(56, 0) else UDim2.fromOffset(14, 28)
	sentence.Size = UDim2.new(1, -(if slim then 56 else 14) - buttons - 8, if slim then 1 else 0, if slim then 0 else 36)
	bar.Visible = not slim and v.Need ~= nil
end

local function draw(step: number, v: View, slim: boolean)
	if step ~= stepShown then
		stepShown = step
		count.Text = step .. " / " .. #Tutorial.STEPS
		for i, dot in dots do
			dot.BackgroundColor3 = if i < step then P.SuccessGreen elseif i == step then P.Gold else P.Steel600
		end
		if step > 1 then
			SoundKit.Play("Confirm")
		end
		if not Settings.Get("ReduceEffects") then
			local pop = card:FindFirstChildOfClass("UIScale") :: UIScale
			pop.Scale = 0.95
			Ui.tween(pop, Theme.TweenNormal, { Scale = 1 })
		end
	end
	layoutCard(slim, v)
	CurrencyIcon.setLine(sentence, v.Text)
	if v.Need then
		local have = math.min(scrap(), v.Need)
		barText.Text = Ui.formatNumber(have) .. " / " .. Ui.formatNumber(v.Need)
		Ui.tween(barFill, 0.2, { Size = UDim2.fromScale(math.clamp(have / math.max(1, v.Need), 0, 1), 1) })
	end
end

-- Works out the step and what belongs to it. Safe to call any time.
local function update()
	if not running then
		return
	end
	local step = Tutorial.current(facts())
	if step > #Tutorial.STEPS then
		Tutorial._finish(true)
		return
	end
	-- Wherever welding is the thing to do, the trail helps.
	if step <= 2 and stepShown ~= step and not Station.IsWelding() then
		Station.SetGuide(true)
	elseif step == 3 and stepShown < 3 then
		Station.SetGuide(false)
	end
	local v = viewFor(step)
	view = v
	if v.Target ~= ringOn then
		ringOn = v.Target
		grow = if Settings.Get("ReduceEffects") then 0 else 1
	end
	draw(step, v, openScreen ~= nil or (Ui.isTouch() and v.Need == nil)) -- little room on a phone
end

-- Where the card goes, in its gui's own (unscaled) pixels. Never over what the ring points at.
local function cardSpot(scale: number): Vector2
	local size = gui.AbsoluteSize / scale
	local height = card.Size.Y.Offset
	slimWidth = SLIM_WIDTH
	local x = size.X / 2
	local target = if view and view.Target and onScreen(view.Target) then view.Target else nil
	local low = target ~= nil and (target.AbsolutePosition.Y + target.AbsoluteSize.Y / 2) / scale > size.Y / 2
	local result = resultCard()
	if result then
		local room = math.ceil((height + 8) * scale)
		if result:GetAttribute("TopRoom") ~= room then
			result:SetAttribute("TopRoom", room) -- the result card (VictoryCard) moves down for it
		end
		return Vector2.new(x, 4)
	elseif openScreen then
		-- In the title bar, between the title and the balances, when there is room.
		local screens = Ui.playerGui():FindFirstChild("IRONCLASH_Screens")
		local balances = screens and screens:FindFirstChild("Balances", true)
		if balances and balances:IsA("GuiObject") then
			local title = (balances.Parent :: Instance):FindFirstChildWhichIsA("TextLabel")
			local from = if title then (title.AbsolutePosition.X + title.TextBounds.X) / scale + 14 else 210
			local to = balances.AbsolutePosition.X / scale - 10
			if to - from >= LEAST_WIDTH then
				slimWidth = math.floor(math.min(SLIM_WIDTH, to - from))
				return Vector2.new(math.floor(math.clamp(x, from + slimWidth / 2, to - slimWidth / 2)), 7)
			end
		end
		return Vector2.new(x, if low or target == nil then 62 else size.Y - height - 12)
	end
	local top = if Ui.isTouch() then 138 else 10
	local banners = Ui.playerGui():FindFirstChild("IRONCLASH_Announcements")
	if banners and banners:FindFirstChildWhichIsA("Frame") then
		top = math.max(top, 172) -- under a banner
	end
	return Vector2.new(x, top)
end

local function frame(dt: number)
	local fighting = Ui.playerGui():FindFirstChild("CombatHUD") ~= nil
	local looking = Ui.playerGui():FindFirstChild("IRONCLASH_Inspect") ~= nil -- somebody's robot panel (RobotInspect)
	local show = running and not looking and not Reveal.IsPlaying() and (not fighting or (stepShown == 6 and resultCard() ~= nil))
	gui.Enabled, pointerGui.Enabled = show, show
	hintGui.Enabled = running and fighting and stepShown == 5 and resultCard() == nil
	if not show then
		return
	end
	local scale = (gui:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local spot = cardSpot(scale)
	if card.Size.Y.Offset == 52 and card.Size.X.Offset ~= slimWidth then
		card.Size = UDim2.fromOffset(slimWidth, 52)
	end
	local goal = UDim2.fromOffset(spot.X, spot.Y)
	if card.Position ~= goal then
		card.Position = goal
	end

	local target = view and view.Target
	local visible = target ~= nil and onScreen(target)
	ring.Visible = visible
	if target and visible then
		grow = math.max(0, grow - dt / 0.3)
		local pad = 6 + 26 * grow * grow
		local at, size = target.AbsolutePosition, target.AbsoluteSize
		ring.Position = UDim2.fromOffset(at.X - pad, at.Y - pad)
		ring.Size = UDim2.fromOffset(size.X + pad * 2, size.Y + pad * 2)
		-- Four dark frames leave the button in the light.
		local dim = view ~= nil and view.Dim == true
		local all = pointerGui.AbsoluteSize
		local x0, y0 = math.floor(at.X - 6), math.floor(at.Y - 6) -- whole pixels: no seam between the four
		local x1, y1 = math.ceil(at.X + size.X + 6), math.ceil(at.Y + size.Y + 6)
		dims[1].Position, dims[1].Size = UDim2.fromOffset(0, -100), UDim2.fromOffset(all.X, y0 + 100)
		dims[2].Position, dims[2].Size = UDim2.fromOffset(0, y1), UDim2.fromOffset(all.X, math.max(0, all.Y - y1))
		dims[3].Position, dims[3].Size = UDim2.fromOffset(0, y0), UDim2.fromOffset(x0, y1 - y0)
		dims[4].Position, dims[4].Size = UDim2.fromOffset(x1, y0), UDim2.fromOffset(math.max(0, all.X - x1), y1 - y0)
		for _, d in dims do
			d.Visible = dim
		end
	else
		for _, d in dims do
			d.Visible = false
		end
	end
end

----------------------------------------------------------------------
-- Start and end
----------------------------------------------------------------------

local function celebrate()
	local screen = Ui.screenGui("IRONCLASH_TutorialDone", 35)
	screen.IgnoreGuiInset = true
	Ui.attachScale(screen)
	Ui.make("Frame", { Name = "Dim", Active = true, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0, Parent = screen })
	local panel = Ui.panel({ Name = "Done", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(460, 226), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Parent = screen })
	local edge = panel:FindFirstChildOfClass("UIStroke") :: UIStroke
	edge.Color, edge.Thickness, edge.Transparency = P.Gold, 2.5, 0
	Ui.label({ Text = "🏆 You're ready!", Font = Theme.Fonts.Display, TextSize = 30, TextColor3 = P.Gold, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 24), Parent = panel })
	Ui.label({ Text = (if partsOn() < 5 then "Craft all five parts, then beat the campaign." else "Beat the campaign and craft better parts.") .. "\nEvery win pays for the next upgrade.", TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(16, 76), Size = UDim2.new(1, -32, 0, 0), Parent = panel })
	local go = Ui.button({ Name = "Go", Text = "Let's go", Font = Theme.Fonts.Display, TextSize = 22, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -22), Size = UDim2.fromOffset(240, 58), Parent = panel }, "Accent")
	SoundKit.Play("Victory")
	if not Settings.Get("ReduceEffects") then
		local pop = Ui.make("UIScale", { Scale = 0.8, Parent = panel })
		Ui.tween(pop, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)
		-- One small burst of paper from behind the card.
		local rng = Random.new()
		for i = 1, 26 do
			local side = if i % 2 == 0 then 1 else -1
			local bit = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = ({ P.Gold, P.ElectricBlue, P.NeonOrange, P.SuccessGreen })[i % 4 + 1], BorderSizePixel = 0, Position = UDim2.new(0.5, side * 190, 0.45, -60), Size = UDim2.fromOffset(8, 12), Rotation = rng:NextInteger(0, 180), ZIndex = 0, Parent = screen })
			local up = UDim2.new(0.5, side * rng:NextInteger(200, 420), 0.45, -rng:NextInteger(60, 240))
			local rise = Ui.tween(bit, 0.45, { Position = up, Rotation = rng:NextInteger(-200, 200) })
			rise.Completed:Once(function()
				Ui.tween(bit, 1.1, { Position = up + UDim2.fromOffset(side * 30, 320), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end)
		end
	end
	go.Activated:Connect(function()
		screen:Destroy()
		deps.CloseScreen()
	end)
	task.delay(20, screen.Destroy, screen)
end

function Tutorial._finish(won: boolean)
	if finished then
		return
	end
	finished = true
	running = false
	Station.SetGuide(false)
	gui:Destroy()
	pointerGui:Destroy()
	hintGui:Destroy()
	task.spawn(CoreClient.SetTutorialDone)
	if won then
		task.spawn(function()
			-- The station's own upgrade and its banner show first.
			local latest = os.clock() + 6
			repeat
				task.wait(0.6)
				local banners = Ui.playerGui():FindFirstChild("IRONCLASH_Announcements")
			until not (banners and banners:FindFirstChildWhichIsA("Frame")) or os.clock() > latest
			celebrate()
		end)
	end
end

local function build()
	-- The ring lives in its own unscaled gui so it can copy the target's on-screen position.
	pointerGui = Ui.screenGui("IRONCLASH_TutorialPointer", 28)
	for i = 1, 4 do
		dims[i] = Ui.make("Frame", { Name = "Dim" .. i, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0, Visible = false, Parent = pointerGui })
	end
	ring = Ui.make("Frame", { Name = "Ring", BackgroundTransparency = 1, Visible = false, Parent = pointerGui })
	Ui.corner(ring, 14)
	Ui.stroke(ring, P.Gold, 4)

	hintGui = Ui.screenGui("IRONCLASH_TutorialHint", 19)
	hintGui.Enabled = false
	Ui.attachScale(hintGui)
	local hint = Ui.panel({ Name = "Hint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(400, 66), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.15, Parent = hintGui })
	local press = if Ui.isTouch() then "Tap" else "Click"
	Ui.label({ Text = press .. " a circle when its ring closes", Font = Theme.Fonts.Heading, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Parent = hint })
	Ui.label({ Text = "Blue: faster punches.  Green: more energy.", TextSize = 15, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 36), Parent = hint })

	gui = Ui.screenGui("IRONCLASH_Tutorial", 29)
	Ui.attachScale(gui)
	card = Ui.panel({ Name = "Card", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(CARD_WIDTH, 70), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Parent = gui })
	Ui.make("UIScale", { Parent = card })
	local edge = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	edge.Color, edge.Thickness, edge.Transparency = P.Gold, 2, 0.2
	for i = 1, #Tutorial.STEPS do
		dots[i] = Ui.make("Frame", { Name = "Dot" .. i, BackgroundColor3 = P.Steel600, BorderSizePixel = 0, Position = UDim2.fromOffset(14 + (i - 1) * 14, 13), Size = UDim2.fromOffset(8, 8), Parent = card })
		Ui.corner(dots[i], 4)
	end
	count = Ui.make("TextLabel", { Name = "Count", BackgroundTransparency = 1, Font = Theme.Fonts.Heading, TextSize = 14, TextColor3 = P.Gold, TextXAlignment = Enum.TextXAlignment.Left, Text = "", Parent = card })
	sentence = CurrencyIcon.line({ Name = "Sentence", Font = Theme.Fonts.Heading, TextSize = 18, AutomaticSize = Enum.AutomaticSize.None, Parent = card }, "")
	;(sentence:FindFirstChildOfClass("UIListLayout") :: UIListLayout).VerticalAlignment = Enum.VerticalAlignment.Center
	bar = Ui.make("Frame", { Name = "Bar", BackgroundColor3 = P.Steel700, BorderSizePixel = 0, Position = UDim2.fromOffset(44, 68), Size = UDim2.new(1, -44 - 86, 0, 18), Visible = false, Parent = card })
	Ui.corner(bar, 9)
	barFill = Ui.make("Frame", { Name = "Fill", BackgroundColor3 = CurrencyIcon.Colors.Scrap, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
	Ui.corner(barFill, 9)
	barText = Ui.make("TextLabel", { Name = "Amount", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Theme.Fonts.Display, TextSize = 14, TextColor3 = P.White, Text = "", ZIndex = 2, Parent = bar })
	Ui.make("UIStroke", { Color = P.Steel900, Thickness = 1.5, Parent = barText })
	CurrencyIcon.new({ Size = 24, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -30, 0.5, 0), Parent = bar }, "Scrap")
	skipButton = Ui.button({ Name = "Skip", Text = "Skip", TextSize = 15, AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(64, 44), Parent = card }, "Ghost")
	skipButton.Activated:Connect(function()
		Tutorial._finish(false)
	end)
	actionButton = Ui.button({ Name = "Action", Text = "", TextSize = 16, AnchorPoint = Vector2.new(1, 0.5), Size = UDim2.fromOffset(134, 44), Visible = false, Parent = card }, "Accent")
	actionButton.Activated:Connect(function()
		if view and view.Run then
			view.Run()
			update()
		end
	end)
end

-- A fight of the player's own that ended: the result card is the reward step, closing it is taking the reward.
local function watchFights()
	local playerGui = Ui.playerGui()
	task.spawn(CombatNet.On, "Combat_BattleFinished", function(summary: any)
		if type(summary) == "table" and (summary.Tutorial or summary.Level) then
			won = summary.Winner == "A"
			fought = fought or summary.Tutorial == true or summary.Winner == "A"
			update()
		end
	end)
	playerGui.ChildRemoved:Connect(function(child)
		if child.Name == "CombatHUD" and fought then
			collected = true
			update()
		end
	end)
end

function Tutorial.Start(d: Deps)
	deps = d
	deps.Opened:Connect(function(name: string?)
		openScreen = name
		update()
	end)
	task.spawn(function()
		local player = Players.LocalPlayer :: Player
		-- Contracts section 10: start gameplay only once the player is connected.
		local function connected(): boolean
			local ok, presence = pcall(function()
				return (player :: any).Presence
			end)
			return not ok or presence == nil or presence == Enum.PlayerPresence.Connected
		end
		while not connected() or CoreClient.IsTutorialDone() == nil do
			task.wait(0.5)
		end
		if CoreClient.IsTutorialDone() then
			return
		end
		build()
		running = true
		watchFights()
		update()
		local drawing = RunService.RenderStepped:Connect(frame)
		Station.Changed:Connect(update)
		GameData.Changed:Connect(update)
		-- Buttons inside a screen come and go without telling: look again now and then.
		while running do
			task.wait(0.25)
			if CoreClient.IsTutorialDone() then
				Tutorial._finish(false) -- another device, or Core, finished it
			end
			update()
		end
		drawing:Disconnect()
	end)
end

return Tutorial
