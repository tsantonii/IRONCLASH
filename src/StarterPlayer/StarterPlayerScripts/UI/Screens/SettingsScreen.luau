--!strict
--[[
	Settings screen
	Owner: Person 3 (World, UI and Events)
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local Settings = require(script.Parent.Parent.Lib.Settings)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Settings" }

local list: Frame

local function row(title: string, help: string, order: number): Frame
	local r = Ui.panel({ Size = UDim2.new(1, 0, 0, 64), BackgroundColor3 = P.Steel900, LayoutOrder = order, Parent = list })
	Ui.label({ Text = title, Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(0.6, 0, 0, 0), Parent = r })
	Ui.label({ Text = help, TextSize = Theme.TextSize.Small, TextColor3 = P.Steel400, Position = UDim2.fromOffset(14, 34), Size = UDim2.new(0.6, 0, 0, 0), Parent = r })
	local controls = Ui.make("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(330, 40), Parent = r })
	Ui.list(controls, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	return controls
end

local function choice(controls: Frame, key: string, options: { { Label: string, Value: any } })
	local function draw()
		for _, c in controls:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, o in options do
			local b = Ui.button({ Text = o.Label, Size = UDim2.fromOffset(96, 36), LayoutOrder = i, Parent = controls }, if Settings.Get(key) == o.Value then "Primary" else "Ghost")
			b.Activated:Connect(function()
				Settings.Set(key, o.Value)
				draw()
			end)
		end
	end
	draw()
end

function Screen.Build(container: Frame)
	list = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	Ui.list(list, Enum.FillDirection.Vertical, 10)

	choice(row("Text size", "Makes every interface bigger or smaller.", 1), "TextSize", {
		{ Label = "Small", Value = "Small" },
		{ Label = "Medium", Value = "Medium" },
		{ Label = "Large", Value = "Large" },
	})
	choice(row("Reduce effects", "Fewer particles, no screen shake or flashing.", 2), "ReduceEffects", {
		{ Label = "Off", Value = false },
		{ Label = "On", Value = true },
	})
	choice(row("Weather particles", "Snow, sparks and motes during weather.", 3), "WeatherParticles", {
		{ Label = "Off", Value = false },
		{ Label = "On", Value = true },
	})
	choice(row("Ambience volume", "Weather and event sounds.", 4), "AmbienceVolume", {
		{ Label = "Off", Value = 0 },
		{ Label = "Low", Value = 0.3 },
		{ Label = "Normal", Value = 0.6 },
		{ Label = "High", Value = 1 },
	})
	Ui.label({
		Text = "Settings reset when you rejoin (saving them is coming).",
		TextSize = Theme.TextSize.Small,
		TextColor3 = P.Steel400,
		LayoutOrder = 99,
		Parent = list,
	})
end

return Screen
