--!strict
--[[
	CraftStyles: the Styles tab of the Craft screen
	Owner: Person 3 (World, UI and Events), rolls and styles from Person 2 (Combat.StyleService)

	Left: your robot, what the tapped (or just rolled) style does, and the Roll button. Right: a card for every style
	with its exact chance on the next roll, and which ones the player has.
	The spinning names before a result are only for show and never stop on anything but the real one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = script.Parent.Parent
local Ui = require(UI.Lib.Ui)
local GameData = require(UI.Lib.GameData)
local ActionButton = require(UI.Components.ActionButton)
local CurrencyIcon = require(UI.Components.CurrencyIcon)
local Fluid = require(UI.Components.Fluid)
local ItemCard = require(UI.Components.ItemCard)
local PartIcon = require(UI.Components.PartIcon)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Net = require(ReplicatedStorage.Shared.Combat.CombatNet) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local StyleRolls = require(ReplicatedStorage.Config.StyleRolls)

local Theme = Ui.Theme
local P = Ui.P

local CraftStyles = {}

local MOVES = { "Jab", "Cross", "Dodge", "Heavy" }
local SPIN_STEPS = 14
local WORDS = 74 -- the name and the line about it
local rolling = false
local ROLLED = 0 -- how many styles can be rolled
for _, style in CombatConfig.Styles do
	ROLLED += if style.Rarity then 1 else 0
end

function CraftStyles.Render(card: Frame, _root: Frame)
	local left = Ui.make("Frame", { Name = "Styles", BackgroundTransparency = 1, Size = UDim2.new(0.42, -10, 1, 0), Parent = card })
	local show = PartIcon.robot({ Size = UDim2.new(1, 0, 1, -72 - WORDS), Parent = left }, GameData.GetActiveVisual(), { Moves = MOVES, Turn = false, Angle = 0.55, Color = P.WarningRed })
	Ui.stroke(show, P.Steel600, 1.5)
	local name = Ui.label({ Text = "Fighting styles", Font = Theme.Fonts.Display, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Position = UDim2.new(0, 0, 1, -68 - WORDS), Parent = left })
	local about = CurrencyIcon.line({ TextSize = 15, TextColor3 = P.Steel400:Lerp(P.White, 0.4), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -42 - WORDS), Parent = left }, "Roll for new ways to fight. Pick yours in Fight.")

	local right = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.58, -4, 1, 0), Parent = card })
	Ui.label({ Text = "Exact odds of your next roll", Font = Theme.Fonts.Heading, TextSize = 16, TextWrapped = false, Parent = right })
	local rules = CurrencyIcon.line({ TextSize = 14, TextColor3 = P.Steel400:Lerp(P.White, 0.3), Position = UDim2.fromOffset(0, 22), Parent = right }, "")
	local list: ScrollingFrame = Ui.make("ScrollingFrame", { Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -48), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = P.Steel600, Parent = right })
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 3), Parent = list })
	local grid: UIGridLayout = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	Fluid.watch(list, function(size)
		local columns = if size.X > 560 then 3 else 2
		-- As tall as there is room for, so nothing has to scroll on a normal window.
		local rows = math.ceil(ROLLED / columns)
		grid.CellSize = UDim2.new(1 / columns, -6, 0, math.clamp(math.floor((size.Y - 6 - (rows - 1) * 8) / rows), 52, 120))
	end)

	local state: any = nil
	local selected: string? = nil
	local roll: ActionButton.ActionButton
	local draw: () -> ()

	local function describe(id: string, text: string?)
		local style = CombatConfig.Styles[id]
		name.Text = style.DisplayName
		name.TextColor3 = ItemCard.color(style.Rarity)
		CurrencyIcon.setLine(about, text or style.Description)
	end

	local function refreshButton()
		if state == nil then
			roll.Set("Loading...", nil, "")
		elseif state.Complete then
			roll.Set("You have them all", nil, "")
		else
			roll.Set("Roll", state.Cost, if (GameData.GetCurrencies()[state.Currency] or 0) < state.Cost then "Not enough" else nil)
		end
	end

	draw = function()
		for _, c in list:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		local percent: { [string]: number } = {}
		for _, entry in state.Odds do
			percent[entry.Style] = entry.Percent
		end
		CurrencyIcon.setLine(rules, if state.Complete
			then "You have every fighting style!"
			elseif state.UntilNew == 0 then "Your next roll is a new style for sure."
			else string.format("A repeat pays {%s:%d} back. New for sure after %d repeat%s.", state.Currency, state.Refund, state.UntilNew, if state.UntilNew == 1 then "" else "s"))
		for i, id in CombatConfig.StyleOrder do
			local style = CombatConfig.Styles[id]
			if not style.Rarity then
				continue
			end
			local color = ItemCard.color(style.Rarity)
			local owned = state.Owned[id] == true
			local tile = Ui.make("TextButton", { Name = id, Text = "", AutoButtonColor = true, BackgroundColor3 = P.Steel700:Lerp(color, if owned then 0.3 else 0.08), BorderSizePixel = 0, LayoutOrder = i, Parent = list })
			Ui.corner(tile, 8)
			Ui.stroke(tile, if id == selected then P.White else color, if id == selected then 3 else 2, if owned or id == selected then 0 else 0.6)
			Ui.sounds(tile)
			local function text(y: number, props: { [string]: any }): TextLabel
				props.AutomaticSize, props.TextYAlignment, props.TextXAlignment, props.Parent = Enum.AutomaticSize.None, Enum.TextYAlignment.Center, Enum.TextXAlignment.Center, tile
				props.Position, props.Size = UDim2.fromScale(0.04, y), UDim2.fromScale(0.92, 0.4)
				return Ui.label(props)
			end
			Fluid.fitText(text(0.1, { Text = (if owned then "✓ " else "") .. style.DisplayName, Font = Theme.Fonts.Display, TextColor3 = P.White }), 19)
			local chance = percent[id]
			Fluid.fitText(text(0.52, { Text = style.Rarity .. (if chance then string.format(" · %.2f%%", chance) else " · owned"), Font = Theme.Fonts.Heading, TextColor3 = color }), 15)
			tile.Activated:Connect(function()
				if not rolling then
					selected = id
					describe(id)
					draw()
				end
			end)
		end
		refreshButton()
	end

	local function result(value: any)
		local names = {}
		for _, entry in state.Odds do
			table.insert(names, CombatConfig.Styles[entry.Style].DisplayName)
		end
		CurrencyIcon.setLine(about, "")
		for step = 1, SPIN_STEPS do
			if not card.Parent or not left.Parent then
				return
			end
			name.TextColor3 = P.Steel400
			name.Text = names[(step - 1) % #names + 1]
			task.wait(0.03 + 0.09 * (step / SPIN_STEPS) ^ 2)
		end
		if not left.Parent then
			return
		end
		describe(value.Style, if value.New then "New! " .. CombatConfig.Styles[value.Style].Description else string.format("You already have this one: {%s:%d} back.", state.Currency, value.Refund))
		SoundKit.Play(if value.New then "Announce" else "Click")
		selected = value.Style
		state = value.State or state
		draw()
	end

	roll = ActionButton.new({ Name = "RollButton", TextSize = 24, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 64), Parent = left }, "Accent", StyleRolls.Currency, function()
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
		elseif left.Parent then
			SoundKit.Play("Error")
			CurrencyIcon.setLine(about, GameData.ErrorText(err, state.Currency))
		end
		rolling = false
	end, function(reason)
		if reason ~= "" then
			CurrencyIcon.setLine(about, string.format("You need {%s:%d} more", state.Currency, math.max(1, state.Cost - (GameData.GetCurrencies()[state.Currency] or 0))))
		end
	end)
	refreshButton()
	local money = GameData.Changed:Connect(function(what)
		if what == "Currencies" and not rolling then
			refreshButton()
		end
	end)
	left.Destroying:Once(function()
		money:Disconnect()
	end)
	task.spawn(function()
		local value, err = Net.GetStyles()
		if not left.Parent then
			return
		elseif value then
			state = value
			draw()
		else
			roll.Set("Not available", nil, "")
			CurrencyIcon.setLine(about, GameData.ErrorText(err))
		end
	end)
end

return CraftStyles
