--!strict
--[[
	Settings screen
	Owner: Person 3 (World, UI and Events)
]]

local Ui = require(script.Parent.Parent.Lib.Ui)
local Settings = require(script.Parent.Parent.Lib.Settings)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local UserInputService = game:GetService("UserInputService")

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Settings" }

local list: ScrollingFrame

local function row(title: string, help: string, order: number): Frame
	local r = Ui.panel({ Size = UDim2.new(1, -12, 0, 64), BackgroundColor3 = P.Steel900, LayoutOrder = order, Parent = list })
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

-- An on/off button and a volume bar: tap or drag anywhere on it, or use - and +.
local function volume(controls: Frame, onKey: string, volumeKey: string, sample: string?)
	local toggle = Ui.button({ Text = "", Size = UDim2.fromOffset(58, 36), LayoutOrder = 1, Sound = "", Parent = controls }, "Ghost")
	local minus = Ui.button({ Text = "-", TextSize = 22, Size = UDim2.fromOffset(36, 36), LayoutOrder = 2, Parent = controls }, "Ghost")
	local track = Ui.make("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = P.Steel700, Size = UDim2.fromOffset(130, 18), LayoutOrder = 3, Parent = controls })
	Ui.corner(track, 9)
	local fill = Ui.make("Frame", { BackgroundColor3 = P.ElectricBlue, BorderSizePixel = 0, Parent = track })
	Ui.corner(fill, 9)
	local plus = Ui.button({ Text = "+", TextSize = 22, Size = UDim2.fromOffset(36, 36), LayoutOrder = 4, Parent = controls }, "Ghost")

	local function draw()
		local on, v = Settings.Get(onKey), Settings.Get(volumeKey)
		toggle.Text = if on then "On" else "Off"
		fill.Size = UDim2.fromScale(math.max(v, 0.001), 1)
		fill.BackgroundColor3 = if on then P.ElectricBlue else P.Steel400
	end
	local function set(v: number, quiet: boolean?)
		v = math.clamp(math.floor(v * 20 + 0.5) / 20, 0, 1)
		if v > 0 then
			Settings.Set(onKey, true)
		end
		Settings.Set(volumeKey, v)
		if sample and not quiet then
			SoundKit.Play(sample)
		end
	end
	toggle.Activated:Connect(function()
		local on = not Settings.Get(onKey)
		Settings.Set(onKey, on)
		SoundKit.Play(if on then "ToggleOn" else "ToggleOff")
	end)
	minus.Activated:Connect(function()
		set(Settings.Get(volumeKey) - 0.1)
	end)
	plus.Activated:Connect(function()
		set(Settings.Get(volumeKey) + 0.1)
	end)
	local dragging = false
	local function follow(input: InputObject)
		set((input.Position.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), true)
	end
	local function pressed(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	track.InputBegan:Connect(function(input)
		if pressed(input) then
			dragging = true
			follow(input)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			follow(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and pressed(input) then
			dragging = false
			if sample then
				SoundKit.Play(sample)
			end
		end
	end)
	Settings.Changed:Connect(function(key)
		if key == onKey or key == volumeKey then
			draw()
		end
	end)
	draw()
end

function Screen.Build(container: Frame)
	list = Ui.make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = P.Steel600,
		Parent = container,
	})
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
	choice(row("Camera shake", "How much big hits shake the fight camera.", 3), "CameraShake", {
		{ Label = "Off", Value = 0 },
		{ Label = "Low", Value = 0.5 },
		{ Label = "Full", Value = 1 },
	})
	choice(row("Weather particles", "Snow, sparks and motes during weather.", 4), "WeatherParticles", {
		{ Label = "Off", Value = false },
		{ Label = "On", Value = true },
	})
	volume(row("Music", "The workshop and fight music.", 5), "Music", "MusicVolume")
	volume(row("Sound effects", "Buttons, welding and fights.", 6), "SoundEffects", "EffectsVolume", "Jab")
	volume(row("Crowd", "The fans' murmur and cheering in the background.", 7), "Crowd", "CrowdVolume")
	Ui.label({
		Text = "Sound and effect settings are saved. Text size and weather particles last until you leave.",
		TextSize = Theme.TextSize.Small,
		TextColor3 = P.Steel400,
		LayoutOrder = 99,
		Parent = list,
	})
end

return Screen
