--!strict
--[[
	InfoPanel
	Owner: Person 3 (World, UI and Events)

	A page of explanations over a screen, opened by a small "i" button:
	  InfoPanel.button(parent, props, fn) -> TextButton
	  InfoPanel.open(parent, title, { { Title, Text, Color? } })
	Text can hold currency pictures: "You get {Credits:1200}" (CurrencyIcon.line).
	It covers the parent; a press beside the page closes it too.
]]

local Ui = require(script.Parent.Ui)
local ScreenKit = require(script.Parent.ScreenKit)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)

local Theme = Ui.Theme
local P = Ui.P

local InfoPanel = {}

function InfoPanel.button(parent: Instance, props: any, onClick: () -> ()): TextButton
	local merged = { Name = "Info", Text = "i", Font = Theme.Fonts.Display, TextSize = 20, Size = UDim2.fromOffset(44, 44), Parent = parent }
	for k, v in props do
		merged[k] = v
	end
	local b = Ui.button(merged, "Ghost")
	local corner = b:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(1, 0)
	end
	b.Activated:Connect(onClick)
	return b
end

function InfoPanel.open(parent: GuiObject, title: string, sections: { { Title: string, Text: string, Color: Color3? } })
	local shade = Ui.make("TextButton", { Name = "InfoPanel", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = parent })
	local box = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.8, 0, 0.94, 0), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, Active = true, ZIndex = 51, Parent = shade })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(640, 900), Parent = box })
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Position = UDim2.fromOffset(18, 14), Size = UDim2.new(1, -80, 0, 0), ZIndex = 52, Parent = box })
	local close = Ui.button({ Text = "X", Font = Theme.Fonts.Display, TextSize = 18, Sound = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(44, 44), ZIndex = 53, Parent = box }, "Ghost")
	local list = ScreenKit.scroll({ Position = UDim2.fromOffset(15, 56), Size = UDim2.new(1, -20, 1, -64), ZIndex = 52, Parent = box }, 14)
	for i, s in sections do
		local block = ScreenKit.box({ Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, ZIndex = 52, Parent = list })
		Ui.list(block, Enum.FillDirection.Vertical, 3)
		Ui.label({ Text = s.Title, Font = Theme.Fonts.Heading, TextColor3 = s.Color or P.ElectricBlue, LayoutOrder = 1, ZIndex = 52, Parent = block })
		if string.find(s.Text, "{", 1, true) then
			CurrencyIcon.line({ TextSize = Theme.TextSize.Small + 1, LayoutOrder = 2, ZIndex = 52, Parent = block }, s.Text)
		else
			Ui.label({ Text = s.Text, TextSize = Theme.TextSize.Small + 1, LayoutOrder = 2, ZIndex = 52, Parent = block })
		end
	end
	-- It closes with the screen it covers, so it is gone when that screen opens again.
	local hidden: RBXScriptConnection
	local function shut()
		hidden:Disconnect()
		shade:Destroy()
	end
	hidden = parent:GetPropertyChangedSignal("Visible"):Connect(shut)
	shade.Activated:Connect(shut)
	close.Activated:Connect(shut)
end

return InfoPanel
