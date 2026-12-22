--!strict
--[[
	CraftStyles: the Styles tab of the Craft screen
	Owner: Person 3 (World, UI and Events), rolls and styles from Person 2 (Combat.StyleService)

	Shows every fighting style that can be rolled with its exact chance, which ones the player has, and rolls.
	The spinning names before a result are only for show and never stop on anything but the real one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local PartIcon = require(script.Parent.Parent.Components.PartIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Net = require(ReplicatedStorage.Shared.Combat.CombatNet) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local Currencies = require(ReplicatedStorage.Config.Currencies)

local Theme = Ui.Theme
local P = Ui.P

local CraftStyles = {}

local MOVES = { "Jab", "Cross", "Dodge", "Heavy" }
local SPIN_STEPS = 14
local rolling = false

function CraftStyles.Render(card: Frame, _root: Frame)
	local left = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.4, -8, 1, 0), Parent = card })
	local show = PartIcon.robot({ Size = UDim2.new(1, 0, 1, -170), Parent = left }, GameData.GetActiveVisual(), { Moves = MOVES, Turn = false, Angle = 0.55, Color = P.WarningRed })
	Ui.stroke(show, P.Steel600, 1.5)
	local name = Ui.label({ Text = "FIGHTING STYLES", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -164), Parent = left })
	local about = Ui.label({ Text = "Roll for new ways to fight. Pick the one your robot uses in Fight, Setup.", TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -136), Parent = left })
	local roll = Ui.button({ Text = "Loading...", Font = Theme.Fonts.Display, TextSize = 20, Sound = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 60), Parent = left }, "Accent")

	local list = Ui.make("ScrollingFrame", { BackgroundColor3 = P.Steel800, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.6, 0, 1, 0), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = card })
	Ui.corner(list, 8)
	Ui.padding(list, 10)
	Ui.list(list, Enum.FillDirection.Vertical, 6)

	local state: any = nil
	local function draw()
		for _, c in list:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local percent: { [string]: number } = {}
		for _, entry in state.Odds do
			percent[entry.Style] = entry.Percent
		end
		local rules = if state.Complete
			then "You have every fighting style."
			elseif state.UntilNew == 0 then "Your next roll is a new style for sure."
			else string.format("A style you already have pays %d %s back. After %d more in a row like that, the next one is new for sure.", state.Refund, Currencies.Info[state.Currency].DisplayName, state.UntilNew)
		Ui.label({ Text = "EXACT ODDS OF YOUR NEXT ROLL", Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, LayoutOrder = 0, Parent = list })
		Ui.label({ Text = rules, TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, LayoutOrder = 1, Parent = list })
		for i, id in CombatConfig.StyleOrder do
			local style = CombatConfig.Styles[id]
			if not style.Rarity then
				continue
			end
			local rarity = Theme.GetRarity(style.Rarity)
			local owned = state.Owned[id] == true
			local row = Ui.panel({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = P.Steel900, LayoutOrder = 10 + i, Parent = list })
			Ui.padding(row, 8)
			local stroke = row:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Color = rarity.Color
			stroke.Transparency = if owned then 0 else 0.6
			Ui.label({ Text = style.DisplayName .. (if owned then "  ✓" else ""), Font = Theme.Fonts.Display, TextColor3 = rarity.Color, Size = UDim2.new(0.62, 0, 0, 0), Parent = row })
			local chance = percent[id]
			Ui.label({ Text = style.Rarity .. (if chance then string.format("  %.2f%%", chance) else "  owned"), Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Small, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.62, 0), Size = UDim2.new(0.38, 0, 0, 0), Parent = row })
			Ui.label({ Text = style.Description, TextSize = Theme.TextSize.Small - 1, TextColor3 = P.Steel400, Position = UDim2.fromOffset(0, 23), Parent = row })
		end
		roll.Text = if state.Complete then "ALL STYLES UNLOCKED" else "ROLL\n" .. Ui.formatNumber(state.Cost) .. " " .. Currencies.Info[state.Currency].DisplayName
	end

	local function result(value: any)
		local style = CombatConfig.Styles[value.Style]
		local names = {}
		for _, entry in state.Odds do
			table.insert(names, CombatConfig.Styles[entry.Style].DisplayName)
		end
		about.Text = ""
		for step = 1, SPIN_STEPS do
			if not card.Parent then
				return
			end
			name.TextColor3 = P.Steel400
			name.Text = string.upper(names[(step - 1) % #names + 1])
			task.wait(0.03 + 0.09 * (step / SPIN_STEPS) ^ 2)
		end
		if not card.Parent then
			return
		end
		name.Text = string.upper(style.DisplayName)
		name.TextColor3 = Theme.GetRarity(style.Rarity).Color
		about.Text = if value.New
			then "NEW " .. style.Rarity .. " style! " .. style.Description
			else string.format("You already have this one: %d %s back.", value.Refund, Currencies.Info[state.Currency].DisplayName)
		SoundKit.Play(if value.New then "Announce" else "Click")
		state = value.State or state
		draw()
	end

	roll.Activated:Connect(function()
		if rolling or state == nil or state.Complete then
			return
		end
		rolling = true
		local value, err = Net.RollStyle()
		if value then
			local ok, problem = pcall(result, value)
			if not ok then
				warn("[Craft] " .. tostring(problem))
			end
		elseif card.Parent then
			SoundKit.Play("Error")
			about.Text = GameData.ErrorText(err, state.Currency)
		end
		rolling = false
	end)
	task.spawn(function()
		local value, err = Net.GetStyles()
		if not card.Parent then
			return
		elseif value then
			state = value
			draw()
		else
			roll.Text = "Not available"
			about.Text = GameData.ErrorText(err)
		end
	end)
end

return CraftStyles
