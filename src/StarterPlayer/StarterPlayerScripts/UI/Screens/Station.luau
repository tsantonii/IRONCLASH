--!strict
--[[
	Station screen: what your welding station makes now, what the next level makes, and one big button
	Owner: Person 3 (World, UI and Events)

	Left: "now -> next" in Scrap per weld, what the next level looks like, how much Scrap is still missing, and Upgrade.
	Right: all levels in one compact ladder.
	Levels, bonuses and prices are Config.Weld's; the server checks and charges every upgrade, which is done at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Lib.Ui)
local GameData = require(script.Parent.Parent.Lib.GameData)
local ActionButton = require(script.Parent.Parent.Components.ActionButton)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)
local Fluid = require(script.Parent.Parent.Components.Fluid)
local Toast = require(script.Parent.Parent.Components.Toast)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Weld = require(ReplicatedStorage.Config.Weld)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Welding Station" }

type Side = { Frame: Frame, Level: TextLabel, Name: TextLabel, Times: TextLabel, Stroke: UIStroke }
type Rung = { Frame: Frame, Stroke: UIStroke, Number: TextLabel, Name: TextLabel, Times: TextLabel }

local now: Side
local after: Side
local arrow: TextLabel
local look: TextLabel
local missing: Frame
local missingText: Frame -- a CurrencyIcon line; it can only be changed while a script holds on to it
local fill: Frame
local upgrade: any
local rungs: { Rung } = {}
local shownLevel = 0

-- "x5": what one weld makes at this level, against a plain bench.
function Screen.TimesText(level: number): string
	local times = 1 + Weld.Levels[level].Bonus
	return "x" .. (if times >= 1000 then Ui.formatNumber(times) else string.format("%g", math.floor(times * 100 + 0.5) / 100))
end

local function buildSide(parent: Instance, name: string, x: number, color: Color3): Side
	local frame = Ui.panel({ Name = name, BackgroundColor3 = P.Steel800, Position = UDim2.new(x, if x > 0 then 30 else 0, 0, 0), Size = UDim2.new(0.5, -30, 1, 0), Parent = parent })
	local function text(props: { [string]: any }): TextLabel
		props.TextXAlignment, props.TextYAlignment, props.AutomaticSize = Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Enum.AutomaticSize.None
		props.Parent = frame
		return Ui.label(props)
	end
	local side: Side = {
		Frame = frame,
		Stroke = frame:FindFirstChildOfClass("UIStroke") :: UIStroke,
		Level = text({ Text = "", TextColor3 = P.Steel400:Lerp(P.White, 0.3), Font = Theme.Fonts.Heading, Position = UDim2.fromScale(0.05, 0.05), Size = UDim2.fromScale(0.9, 0.11) }),
		Name = text({ Text = "", Font = Theme.Fonts.Display, Position = UDim2.fromScale(0.05, 0.16), Size = UDim2.fromScale(0.9, 0.15) }),
		Times = text({ Text = "", Font = Theme.Fonts.Display, TextColor3 = color, Position = UDim2.fromScale(0.05, 0.33), Size = UDim2.fromScale(0.9, 0.4) }),
	}
	Fluid.fitText(side.Level, 17)
	Fluid.fitText(side.Name, 28)
	Fluid.fitText(side.Times, 124)
	local unit = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.88), Size = UDim2.new(0.9, 0, 0, 28), Parent = frame })
	Ui.make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = unit })
	CurrencyIcon.line({ TextSize = 21, Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, Parent = unit }, "{" .. Weld.Currency .. "} per weld")
	return side
end

local function render()
	local level = GameData.GetStation().Level
	local nextLevel = Weld.Levels[level + 1]
	local have = GameData.GetCurrencies()[Weld.Currency] or 0
	if level ~= shownLevel then
		shownLevel = level
		now.Level.Text = "Now: level " .. level
		now.Name.Text = Weld.Levels[level].Name
		now.Times.Text = Screen.TimesText(level)
		arrow.Visible, after.Frame.Visible = nextLevel ~= nil, nextLevel ~= nil
		now.Frame.Size = if nextLevel then UDim2.new(0.5, -30, 1, 0) else UDim2.fromScale(1, 1)
		if nextLevel then
			after.Level.Text = "Next: level " .. (level + 1)
			after.Name.Text = nextLevel.Name
			after.Times.Text = Screen.TimesText(level + 1)
			look.Text = "New look: " .. nextLevel.New
		else
			look.Text = "Your station is as good as it gets!"
			look.TextColor3 = P.Gold
		end
		for i, rung in rungs do
			local done, current = i < level, i == level
			local color = if current then P.NeonOrange elseif done then P.SuccessGreen else P.Steel400
			rung.Frame.BackgroundColor3 = if current then P.Steel700 else P.Steel900
			rung.Stroke.Color = if current then P.NeonOrange else P.Steel600
			rung.Stroke.Transparency = if current then 0 else 0.6
			rung.Number.Text = if done then "✓" else tostring(i)
			rung.Number.TextColor3 = color
			rung.Name.TextColor3 = if done or current then P.White else P.Steel400:Lerp(P.White, 0.3)
			rung.Times.TextColor3 = color
		end
	end
	local cost = nextLevel and nextLevel.Cost
	missing.Visible = cost ~= nil
	if cost then
		fill.Size = UDim2.fromScale(math.clamp(have / cost, 0, 1), 1)
		CurrencyIcon.setLine(missingText, if have < cost then string.format("{%s:%d} to go", Weld.Currency, cost - have) else "You have enough!")
		upgrade.Set("Upgrade", cost, if have < cost then "" else nil)
	else
		upgrade.Set("Fully upgraded", nil, "")
	end
end

function Screen.Build(container: Frame)
	local left = Ui.make("Frame", { Name = "Left", BackgroundTransparency = 1, Size = UDim2.new(0.62, -10, 1, 0), Parent = container })
	local compare = Ui.make("Frame", { Name = "Compare", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -158), Parent = left })
	now = buildSide(compare, "Now", 0, P.White)
	after = buildSide(compare, "Next", 0.5, P.NeonOrange)
	after.Stroke.Color, after.Stroke.Transparency = P.NeonOrange, 0
	arrow = Ui.label({ Text = "→", Font = Theme.Fonts.Display, TextSize = 40, TextColor3 = P.NeonOrange, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(56, 56), Parent = compare })
	look = Ui.label({ Text = "", TextSize = 16, TextColor3 = P.Steel400:Lerp(P.White, 0.3), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextWrapped = false, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.new(0, 0, 1, -154), Size = UDim2.new(1, 0, 0, 28), Parent = left })

	-- How far the player's Scrap goes towards the next level.
	missing = Ui.make("Frame", { Name = "Missing", BackgroundColor3 = P.Steel900, BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.new(0, 0, 1, -122), Size = UDim2.new(1, 0, 0, 34), Parent = left })
	Ui.corner(missing, 17)
	fill = Ui.make("Frame", { BackgroundColor3 = CurrencyIcon.Colors[Weld.Currency], BackgroundTransparency = 0.55, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = missing })
	Ui.corner(fill, 17)
	missingText = CurrencyIcon.line({ TextSize = 17, Font = Theme.Fonts.Heading, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), ZIndex = 2, Parent = missing }, "")

	local say = Toast.new(compare, { Bottom = 10 })
	upgrade = ActionButton.new({ Name = "UpgradeButton", TextSize = 28, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 78), Parent = left }, "Accent", Weld.Currency, function()
		local ok, err = GameData.RequestUpgradeStation(GameData.GetStation().Level)
		if ok then
			SoundKit.Play("Upgrade")
			render()
		else
			say(GameData.ErrorText(err, Weld.Currency))
		end
	end, function()
		local step = Weld.Levels[GameData.GetStation().Level + 1]
		if step then
			say(string.format("You need {%s:%d} more", Weld.Currency, math.max(1, (step.Cost or 0) - (GameData.GetCurrencies()[Weld.Currency] or 0))))
		end
	end)

	-- The ladder: every level fits, however small the window.
	local ladder = Ui.make("Frame", { Name = "Ladder", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.38, 0, 1, 0), Parent = container })
	Ui.list(ladder, Enum.FillDirection.Vertical, 4)
	for i, def in Weld.Levels do
		local row = Ui.panel({ Name = "Level" .. i, Size = UDim2.new(1, 0, 1 / Weld.MaxLevel, -4), LayoutOrder = i, Parent = ladder })
		local function text(x: number, width: number, align: Enum.TextXAlignment, props: { [string]: any }): TextLabel
			props.TextXAlignment, props.TextYAlignment, props.AutomaticSize, props.Parent = align, Enum.TextYAlignment.Center, Enum.AutomaticSize.None, row
			props.Position, props.Size = UDim2.fromScale(x, 0.1), UDim2.fromScale(width, 0.8)
			local label = Ui.label(props)
			Fluid.fitText(label, 16)
			return label
		end
		rungs[i] = {
			Frame = row,
			Stroke = row:FindFirstChildOfClass("UIStroke") :: UIStroke,
			Number = text(0.02, 0.08, Enum.TextXAlignment.Center, { Text = "", Font = Theme.Fonts.Display }),
			Name = text(0.12, 0.38, Enum.TextXAlignment.Left, { Text = def.Name, Font = Theme.Fonts.Heading }),
			Times = text(0.5, 0.17, Enum.TextXAlignment.Right, { Text = Screen.TimesText(i), Font = Theme.Fonts.Display }),
		}
		if def.Cost then
			local price = text(0.69, 0.21, Enum.TextXAlignment.Right, { Text = Ui.formatNumber(def.Cost), Font = Theme.Fonts.Body })
			price.TextColor3 = P.Steel400:Lerp(P.White, 0.3)
			CurrencyIcon.new({ Size = 18, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.98, 0.5), Parent = row }, Weld.Currency)
		end
	end
	render()
end

function Screen.Refresh()
	render()
end

return Screen
