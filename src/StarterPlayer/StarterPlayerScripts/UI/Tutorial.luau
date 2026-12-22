--!strict
--[[
	Tutorial
	Owner: Person 3 (World, UI and Events)

	A short, fast first-time tutorial with a Skip button on every step:
	  1. Follow the trail to your welding station and weld some Scrap.
	  2. Craft one part.
	  3. Equip it on your robot.
	  4. The first fight (Person 2's tutorial fight: short, easy, always won).
	It starts only once the player is fully connected (player.Presence == Connected, contracts
	section 10) and Core's profile says the tutorial isn't done (CoreClient.IsTutorialDone()).
	Finishing or skipping calls CoreClient.SetTutorialDone(), so it never shows again on any device.
	(The tutorial fight also marks it done when it ends, in CombatClient.)

	The card sits above the WELD button and a pulsing ring points at the button for the step.
	While a screen is open the card shrinks to a slim hint at the top, so it never covers the screen,
	and during a fight the tutorial hides until the fight's own HUD is gone.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local Station = require(script.Parent.Lib.Station)
local CoreClient = require(ReplicatedStorage.Shared.CoreClient)

local Theme = Ui.Theme
local P = Ui.P

local Tutorial = {}

export type Step = { Id: string, Title: string, Text: string, Target: string?, Action: string? }

Tutorial.STEPS = {
	{ Id = "Click", Title = "Make Scrap", Text = "Follow the trail to your welding station, then press WELD.", Target = "Forge" },
	{ Id = "Craft", Title = "Craft a part", Text = "Open Craft and make your first part.", Target = "Craft" },
	{ Id = "Equip", Title = "Equip it", Text = "Open Robots, tap your new part, then Equip.", Target = "Robots" },
	{ Id = "Fight", Title = "First fight!", Text = "Your robot is ready. Take on the training dummy!", Action = "Start fight" },
} :: { Step }

Tutorial.CLICKS_NEEDED = 3

local gui: ScreenGui
local card: Frame
local titleLabel: TextLabel
local textLabel: TextLabel
local progress: TextLabel
local actionButton: TextButton
local pointer: Frame
local stepIndex = 0
local clicks = 0
local finished = false
local running = false
local getButton: ((string) -> GuiObject?)? = nil
local openScreen: ((string) -> ())? = nil
local screenOpen = false
local actionRow: Frame

local function scrapNeeded(): number?
	local cheapest = nil
	for _, m in GameData.GetMachines() do
		if m.Price.Currency == "Scrap" and (cheapest == nil or m.Price.Amount < cheapest) then
			cheapest = m.Price.Amount
		end
	end
	return cheapest
end

local function activeRobotHasPart(): boolean
	for _, robot in GameData.GetRobots() do
		if robot.Active then
			for _ in robot.Parts do
				return true
			end
		end
	end
	return false
end

local function finish()
	if finished then
		return
	end
	finished = true
	running = false
	task.spawn(CoreClient.SetTutorialDone)
	if card then
		Ui.tween(card, Theme.TweenNormal, { Position = card.Position + UDim2.fromOffset(0, 40), BackgroundTransparency = 1 })
		task.delay(Theme.TweenNormal, function()
			gui:Destroy()
		end)
	end
end

local function placePointer()
	local step = Tutorial.STEPS[stepIndex]
	local target = step and step.Target and getButton and getButton(step.Target)
	if screenOpen or not target or not target.Visible then
		pointer.Visible = false
		return
	end
	pointer.Visible = true
	local pad = 8
	pointer.Position = UDim2.fromOffset(target.AbsolutePosition.X - pad, target.AbsolutePosition.Y - pad)
	pointer.Size = UDim2.fromOffset(target.AbsoluteSize.X + pad * 2, target.AbsoluteSize.Y + pad * 2)
end

local function show(i: number)
	stepIndex = i
	local step = Tutorial.STEPS[i]
	if not step then
		finish()
		return
	end
	titleLabel.Text = string.format("%d/%d  %s", i, #Tutorial.STEPS, step.Title)
	textLabel.Text = step.Text
	progress.Text = ""
	actionButton.Visible = step.Action ~= nil
	actionButton.Text = step.Action or ""
	-- Pop the card in.
	local scale = card:FindFirstChildOfClass("UIScale") :: UIScale
	scale.Scale = 0.9
	Ui.tween(scale, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)
	placePointer()
end

-- Full card above WELD, or a slim hint at the top while a screen is open.
local function setCompact(compact: boolean)
	screenOpen = compact
	if not card then
		return
	end
	card.AnchorPoint = Vector2.new(0.5, if compact then 0 else 1)
	card.Position = if compact then UDim2.new(0.5, 0, 0, 8) else UDim2.new(0.5, 0, 1, -112)
	card.Size = UDim2.fromOffset(if compact then 520 else 460, 0)
	titleLabel.TextSize = if compact then Theme.TextSize.Body else Theme.TextSize.Heading
	progress.Visible = not compact
	actionRow.Visible = not compact
	placePointer()
end

-- Moves on when the current step's goal is met. Safe to call any time.
function Tutorial.Check()
	if not running then
		return
	end
	local step = Tutorial.STEPS[stepIndex]
	if not step then
		return
	end
	if step.Id == "Click" then
		local need = scrapNeeded()
		local have = GameData.GetCurrencies().Scrap or 0
		progress.Text = string.format("%d / %d welds", math.min(clicks, Tutorial.CLICKS_NEEDED), Tutorial.CLICKS_NEEDED)
		if clicks >= Tutorial.CLICKS_NEEDED then
			show(2)
			Tutorial.Check()
		elseif need and have >= need and clicks > 0 then
			show(2)
		end
	elseif step.Id == "Craft" then
		local need = scrapNeeded()
		local have = GameData.GetCurrencies().Scrap or 0
		if need and have < need then
			progress.Text = string.format("Keep welding: %s / %s Scrap", Ui.formatNumber(have), Ui.formatNumber(need))
		else
			progress.Text = "You have enough Scrap!"
		end
	elseif step.Id == "Equip" then
		if activeRobotHasPart() then
			show(4)
		end
	end
end

function Tutorial.Start(deps: { GetButton: (string) -> GuiObject?, OpenScreen: (string) -> (), Opened: RBXScriptSignal? })
	getButton = deps.GetButton
	openScreen = deps.OpenScreen
	if deps.Opened then
		deps.Opened:Connect(function(name)
			setCompact(name ~= nil)
		end)
	end
	task.spawn(function()
		local player = Players.LocalPlayer :: Player
		-- Contracts section 10: start gameplay only once the player is connected.
		local function connected(): boolean
			local ok, presence = pcall(function()
				return (player :: any).Presence
			end)
			return not ok or presence == nil or presence == Enum.PlayerPresence.Connected
		end
		while not connected() do
			task.wait(0.5)
		end
		while CoreClient.IsTutorialDone() == nil do
			task.wait(0.5)
		end
		if CoreClient.IsTutorialDone() then
			return
		end
		Tutorial._build()
		running = true
		show(1)
		if not Station.IsWelding() then
			Station.SetGuide(true)
		end
		setCompact(screenOpen)
		Tutorial.Check()
	end)
end

function Tutorial._build()
	gui = Ui.screenGui("IRONCLASH_Tutorial", 20)
	Ui.attachScale(gui)
	-- The pointer lives in its own unscaled gui so it can copy the target's on-screen position.
	local pointerGui = Ui.screenGui("IRONCLASH_TutorialPointer", 19)
	-- Step aside while a fight is on screen (Person 2's "CombatHUD"), like the HUD does.
	local playerGui = gui.Parent :: Instance
	local function syncCombat()
		local fighting = playerGui:FindFirstChild("CombatHUD") ~= nil
		gui.Enabled = not fighting
		pointerGui.Enabled = not fighting
	end
	local added = playerGui.ChildAdded:Connect(function(child)
		if child.Name == "CombatHUD" then
			syncCombat()
		end
	end)
	local removed = playerGui.ChildRemoved:Connect(function(child)
		if child.Name == "CombatHUD" then
			syncCombat()
		end
	end)
	syncCombat()
	gui.Destroying:Connect(function()
		added:Disconnect()
		removed:Disconnect()
		pointerGui:Destroy()
	end)
	pointer = Ui.make("Frame", { Name = "Pointer", BackgroundTransparency = 1, Visible = false, Parent = pointerGui })
	Ui.corner(pointer, 12)
	local ring = Ui.stroke(pointer, P.Gold, 4)
	task.spawn(function()
		-- A soft pulse on the pointer ring.
		while gui.Parent do
			Ui.tween(ring, 0.6, { Transparency = 0.7 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			task.wait(0.6)
			Ui.tween(ring, 0.6, { Transparency = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			task.wait(0.6)
			if CoreClient.IsTutorialDone() then
				finish()
				break
			end
			placePointer()
		end
	end)

	card = Ui.panel({
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -112),
		Size = UDim2.fromOffset(460, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.Steel900,
		Parent = gui,
	})
	Ui.make("UIScale", { Parent = card })
	Ui.padding(card, 14)
	Ui.list(card, Enum.FillDirection.Vertical, 6)
	titleLabel = Ui.label({ Text = "", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextColor3 = P.Gold, LayoutOrder = 1, Parent = card })
	textLabel = Ui.label({ Text = "", LayoutOrder = 2, Parent = card })
	progress = Ui.label({ Text = "", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 3, Parent = card })
	local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4, Parent = card })
	actionRow = row
	Ui.list(row, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right)
	actionButton = Ui.button({ Text = "", Size = UDim2.fromOffset(170, 44), LayoutOrder = 2, Parent = row }, "Accent")
	local skip = Ui.button({ Text = "Skip tutorial", TextSize = 14, Size = UDim2.fromOffset(140, 44), LayoutOrder = 1, Parent = row }, "Ghost")
	skip.Activated:Connect(finish)
	actionButton.Activated:Connect(function()
		local step = Tutorial.STEPS[stepIndex]
		if step and step.Id == "Fight" then
			actionButton.Text = "..."
			local ok, CombatNet = pcall(function()
				return require(ReplicatedStorage.Shared.Combat.CombatNet) :: any
			end)
			local reply = if ok then CombatNet.StartTutorial() else nil
			if type(reply) == "table" and reply.ok then
				-- The fight takes the screen; when it ends CombatClient saves the tutorial as done.
				card.Visible = false
			else
				actionButton.Text = "Try again"
				progress.Text = "Couldn't start the fight" .. (if type(reply) == "table" and reply.err then " (" .. tostring(reply.err) .. ")" else "")
			end
		end
	end)

	-- Step goals.
	GameData.ClickConfirmed:Connect(function()
		clicks += 1
		Tutorial.Check()
	end)
	GameData.Changed:Connect(function(what)
		if what == "Settings" and CoreClient.IsTutorialDone() then
			finish() -- the tutorial fight finished it (or another device did)
			return
		end
		Tutorial.Check()
	end)
	CoreClient.InventoryChanged:Connect(function(change)
		if stepIndex == 2 and type(change) == "table" and type(change.Added) == "table" and #change.Added > 0 then
			show(3)
			-- Let the reveal play first, then open Robots for the next step.
			task.delay(3.5, function()
				if running and stepIndex == 3 and openScreen then
					openScreen("Robots")
				end
			end)
			Tutorial.Check()
		end
	end)
end

return Tutorial
