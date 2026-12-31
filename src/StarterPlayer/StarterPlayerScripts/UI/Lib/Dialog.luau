--!strict
--[[
	Dialog
	Owner: Person 3 (World, UI and Events)

	One confirm pop-up for every screen, so they all look and behave the same:
	  Dialog.Confirm(parent, { Title, Text, Yes = "Confirm", No = "Cancel", Danger = false }, onYes)
	It covers `parent`, animates in and out, and closes on either button.
	Text can hold currency pictures: "You get {Credits:1200}" (Components/CurrencyIcon.line).
]]

local Ui = require(script.Parent.Ui)
local CurrencyIcon = require(script.Parent.Parent.Components.CurrencyIcon)

local Theme = Ui.Theme
local P = Ui.P

local Dialog = {}

export type Options = { Title: string?, Text: string, Yes: string?, No: string?, Danger: boolean? }

function Dialog.Confirm(parent: GuiObject, opts: Options, onYes: () -> ())
	local shade = Ui.make("TextButton", {
		Name = "Dialog",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = parent,
	})
	local box = Ui.panel({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(420, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = P.Steel900,
		BackgroundTransparency = 0,
		ZIndex = 51,
		Parent = shade,
	})
	Ui.padding(box, 18)
	Ui.list(box, Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Center)
	local scale = Ui.make("UIScale", { Scale = 0.9, Parent = box })
	if opts.Title then
		local t = Ui.label({ Text = opts.Title, Font = Theme.Fonts.Display, TextSize = Theme.TextSize.Heading, LayoutOrder = 1, ZIndex = 52, Parent = box })
		t.TextXAlignment = Enum.TextXAlignment.Center
	end
	CurrencyIcon.line({ LayoutOrder = 2, ZIndex = 52, TextXAlignment = Enum.TextXAlignment.Center, Parent = box }, opts.Text)
	local row = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 3, ZIndex = 52, Parent = box })
	Ui.list(row, Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Center)
	local no = Ui.button({ Text = opts.No or "Cancel", Sound = "Cancel", Size = UDim2.fromOffset(160, 48), LayoutOrder = 1, ZIndex = 53, Parent = row }, "Ghost")
	local yes = Ui.button({ Text = opts.Yes or "Confirm", Sound = "Confirm", Size = UDim2.fromOffset(160, 48), LayoutOrder = 2, ZIndex = 53, Parent = row }, if opts.Danger then "Danger" else "Primary")

	Ui.tween(shade, Theme.TweenFast, { BackgroundTransparency = 0.35 })
	Ui.tween(scale, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)

	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		Ui.tween(shade, Theme.TweenFast, { BackgroundTransparency = 1 })
		Ui.tween(scale, Theme.TweenFast, { Scale = 0.9 }).Completed:Once(function()
			shade:Destroy()
		end)
	end
	no.Activated:Connect(close)
	yes.Activated:Connect(function()
		close()
		onYes()
	end)
	return close
end

return Dialog
