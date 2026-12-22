--!strict
--[[
	InfoPanel
	Owner: Person 3 (World, UI and Events)

	A page of explanations over a screen, opened by a small "i" button:
	  InfoPanel.button(parent, props, fn) -> TextButton
	  InfoPanel.open(parent, title, { { Title, Text, Color? } })
]]

local Ui = require(script.Parent.Ui)

local Theme = Ui.Theme
local P = Ui.P

local InfoPanel = {}

function InfoPanel.button(parent: Instance, props: any, onClick: () -> ()): TextButton
	local merged = { Name = "Info", Text = "i", Font = Theme.Fonts.Display, TextSize = 20, Size = UDim2.fromOffset(36, 36), Parent = parent }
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
	local box = Ui.panel({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.8, 0, 0.94, 0), BackgroundColor3 = P.Steel900, BackgroundTransparency = 0, ZIndex = 51, Parent = shade })
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(640, 900), Parent = box })
	Ui.label({ Text = title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, Position = UDim2.fromOffset(18, 14), Size = UDim2.new(1, -80, 0, 0), ZIndex = 52, Parent = box })
	local close = Ui.button({ Text = "X", Font = Theme.Fonts.Display, TextSize = 18, Sound = "Cancel", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(40, 40), ZIndex = 53, Parent = box }, "Ghost")
	local list = Ui.make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 1, -62), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ZIndex = 52, Parent = box })
	Ui.padding(list, 18)
	Ui.list(list, Enum.FillDirection.Vertical, 4)
	for i, s in sections do
		Ui.label({ Text = s.Title, Font = Theme.Fonts.Heading, TextColor3 = s.Color or P.ElectricBlue, LayoutOrder = i * 3, ZIndex = 52, Parent = list })
		Ui.label({ Text = s.Text, TextSize = Theme.TextSize.Small + 1, LayoutOrder = i * 3 + 1, ZIndex = 52, Parent = list })
		Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 6), LayoutOrder = i * 3 + 2, Parent = list })
	end
	local function shut()
		shade:Destroy()
	end
	shade.Activated:Connect(shut)
	close.Activated:Connect(shut)
end

return InfoPanel
