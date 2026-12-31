--!strict
--[[
	ScreenKit
	Owner: Person 3 (World, UI and Events)

	The pieces the screens share, so they are built and behave the same:
	  ScreenKit.clear(parent)                     removes what is in it (layouts stay)
	  ScreenKit.box(props) -> Frame               a see-through frame
	  ScreenKit.scroll(props, gap?) -> ScrollingFrame   a list that scrolls; gap = nil: no list layout
	  ScreenKit.text(props) -> TextLabel          one line of a fixed height, cut off with "..." when it is too long
	  ScreenKit.center(props) -> TextLabel        the same, centred
	  ScreenKit.textOn(color) -> Color3           white or dark, whichever reads better on it
	  ScreenKit.choices(parent, options, onPick) -> set(id)
	      a row or grid of buttons of which one is on. options = { { Id, Text, Color? } }. set() marks one in place
	  ScreenKit.empty(parent, text, button?, onClick?)   what to say when there is nothing to show
	  ScreenKit.stats(stats) -> { string }        a part's stats in words: "Attack Speed 15"
	  ScreenKit.units(gui) -> Vector2             its size in the units the screens are laid out in
	  ScreenKit.onNarrow(container, below, fn)    fn(true) while the container is narrower than `below` units
]]

local Ui = require(script.Parent.Ui)

local Theme = Ui.Theme
local P = Ui.P

local ScreenKit = {}

local function with(base: { [string]: any }, props: { [string]: any }): { [string]: any }
	for k, v in props do
		base[k] = v
	end
	return base
end

function ScreenKit.clear(parent: Instance)
	for _, c in parent:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

function ScreenKit.box(props: { [string]: any }): Frame
	return Ui.make("Frame", with({ BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, props))
end

function ScreenKit.scroll(props: { [string]: any }, gap: number?): ScrollingFrame
	local s: ScrollingFrame = Ui.make("ScrollingFrame", with({
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel400,
	}, props))
	-- Room for the borders of what is in it, and for the scroll bar.
	Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 11), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 6), Parent = s })
	if gap then
		Ui.list(s, Enum.FillDirection.Vertical, gap)
	end
	return s
end

function ScreenKit.text(props: { [string]: any }): TextLabel
	return Ui.label(with({ AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.new(1, 0, 0, 22), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd }, props))
end

function ScreenKit.center(props: { [string]: any }): TextLabel
	return ScreenKit.text(with({ TextXAlignment = Enum.TextXAlignment.Center }, props))
end

-- White or dark, whichever reads better on a colour.
function ScreenKit.textOn(color: Color3): Color3
	return if color.R * 0.3 + color.G * 0.59 + color.B * 0.11 > 0.62 then P.Steel900 else Color3.new(1, 1, 1)
end

export type Option = { Id: any, Text: string, Color: Color3? }

function ScreenKit.choices(parent: Instance, options: { Option }, onPick: (any) -> ()): (any) -> ()
	local buttons: { [any]: { Button: TextButton, Color: Color3, Stroke: UIStroke } } = {}
	local function set(chosen: any)
		for id, b in buttons do
			local on = id == chosen
			b.Button.BackgroundColor3 = if on then b.Color else P.Steel700
			b.Button.AutoButtonColor = not on -- it darkens, which would make the chosen one look off
			b.Button.TextColor3 = if on then ScreenKit.textOn(b.Color) else P.White:Lerp(P.Steel400, 0.45)
			b.Stroke.Color = if on then b.Color:Lerp(Color3.new(1, 1, 1), 0.35) else P.Steel600
		end
	end
	for i, o in options do
		local b: TextButton = Ui.make("TextButton", { Name = tostring(o.Id), Text = o.Text, AutoButtonColor = true, Font = Theme.Fonts.Heading, TextSize = Theme.TextSize.Body, TextWrapped = true, BorderSizePixel = 0, LayoutOrder = i, Parent = parent })
		Ui.corner(b, 8)
		Ui.make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = b })
		buttons[o.Id] = { Button = b, Color = o.Color or P.ElectricBlue, Stroke = Ui.stroke(b, P.Steel600) }
		Ui.sounds(b, "Tab")
		b.Activated:Connect(function()
			set(o.Id)
			onPick(o.Id)
		end)
	end
	return set
end

function ScreenKit.empty(parent: Instance, text: string, button: string?, onClick: (() -> ())?): Frame
	local f = ScreenKit.box({ Name = "Empty", Size = if parent:IsA("ScrollingFrame") then UDim2.new(1, 0, 1, -9) else UDim2.fromScale(1, 1), Parent = parent })
	Ui.list(f, Enum.FillDirection.Vertical, 16, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	Ui.label({ Text = text, TextColor3 = P.Steel400, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(0.9, 0, 0, 0), LayoutOrder = 1, Parent = f })
	if button and onClick then
		Ui.button({ Name = "EmptyAction", Text = button, Size = UDim2.fromOffset(230, 52), LayoutOrder = 2, Parent = f }, "Primary").Activated:Connect(onClick)
	end
	return f
end

function ScreenKit.stats(stats: { [string]: number }): { string }
	local lines = {}
	for id, value in stats do
		table.insert(lines, (string.gsub(id, "(%l)(%u)", "%1 %2")) .. " " .. Ui.formatNumber(value))
	end
	table.sort(lines)
	return lines
end

function ScreenKit.units(gui: GuiObject): Vector2
	local screen = gui:FindFirstAncestorWhichIsA("ScreenGui")
	local scale = screen and screen:FindFirstChildOfClass("UIScale")
	return gui.AbsoluteSize / (if scale then scale.Scale else 1)
end

function ScreenKit.onNarrow(container: GuiObject, below: number, fn: (boolean) -> ())
	local last: boolean? = nil
	local function check()
		local width = ScreenKit.units(container).X
		local narrow = width < below
		if width > 0 and narrow ~= last then
			last = narrow
			fn(narrow)
		end
	end
	container:GetPropertyChangedSignal("AbsoluteSize"):Connect(check)
	check()
	if last == nil then
		fn(false)
	end
end

return ScreenKit
