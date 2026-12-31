--!strict
--[[
	Settings screen
	Owner: Person 3 (World, UI and Events)

	Every setting (Lib/Settings) in view: two beside each other, one under the other where the window is narrow.
	Sound comes first, then how the game looks. Changes work at once and are drawn in place.
]]

local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Parent.Lib.Ui)
local ScreenKit = require(script.Parent.Parent.Lib.ScreenKit)
local Settings = require(script.Parent.Parent.Lib.Settings)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)

local Theme = Ui.Theme
local P = Ui.P

local Screen = { Title = "Settings" }

local list: ScrollingFrame

local function row(title: string, help: string, order: number): Frame
	local r = Ui.panel({ Name = title, BackgroundColor3 = P.Steel900, LayoutOrder = order, Parent = list })
	ScreenKit.text({ Text = title, Font = Theme.Fonts.Heading, Position = UDim2.fromOffset(14, 13), Size = UDim2.new(1, -320, 0, 22), Parent = r })
	Ui.label({ Text = help, TextSize = 14, TextColor3 = P.Steel400, Position = UDim2.fromOffset(14, 36), Size = UDim2.new(1, -320, 0, 0), Parent = r })
	local controls = ScreenKit.box({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(290, 44), Parent = r })
	Ui.list(controls, Enum.FillDirection.Horizontal, 7, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	return controls
end

local function choice(controls: Frame, key: string, options: { ScreenKit.Option })
	local set = ScreenKit.choices(controls, options, function(value)
		Settings.Set(key, value)
	end)
	for _, c in controls:GetChildren() do
		if c:IsA("TextButton") then
			c.Size = UDim2.fromOffset(92, 44)
		end
	end
	set(Settings.Get(key))
	Settings.Changed:Connect(function(changed, value)
		if changed == key then
			set(value)
		end
	end)
end
-- An on/off button and a volume bar: tap or drag anywhere on it, or use - and +.
local function volume(controls: Frame, onKey: string, volumeKey: string, sample: string?)
	local toggle = Ui.button({ Text = "", Size = UDim2.fromOffset(62, 44), LayoutOrder = 1, Sound = "", Parent = controls }, "Ghost")
	local minus = Ui.button({ Text = "-", TextSize = 22, Size = UDim2.fromOffset(44, 44), LayoutOrder = 2, Parent = controls }, "Ghost")
	local track = Ui.make("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = P.Steel700, Size = UDim2.fromOffset(112, 22), LayoutOrder = 3, Parent = controls })
	Ui.corner(track, 11)
	local fill = Ui.make("Frame", { BackgroundColor3 = P.ElectricBlue, BorderSizePixel = 0, Parent = track })
	Ui.corner(fill, 11)
	local plus = Ui.button({ Text = "+", TextSize = 22, Size = UDim2.fromOffset(44, 44), LayoutOrder = 4, Parent = controls }, "Ghost")

	local function draw()
		local on, v = Settings.Get(onKey), Settings.Get(volumeKey)
		toggle.Text = if on then "On" else "Off"
		toggle.TextColor3 = if on then P.SuccessGreen else P.Steel400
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
	list = ScreenKit.scroll({ Size = UDim2.new(1, 0, 1, -24), Parent = container })
	local grid = Ui.make("UIGridLayout", { CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	ScreenKit.onNarrow(container, 960, function(narrow)
		grid.CellSize = if narrow then UDim2.new(1, 0, 0, 76) else UDim2.new(0.5, -5, 0, 76)
	end)

	volume(row("Sound effects", "Buttons, welding, fights", 1), "SoundEffects", "EffectsVolume", "Jab")
	volume(row("Music", "Workshop and fights", 2), "Music", "MusicVolume")
	volume(row("Crowd", "The fans at the rings", 3), "Crowd", "CrowdVolume")
	choice(row("Text size", "Of every screen", 4), "TextSize", {
		{ Id = "Small", Text = "Small" },
		{ Id = "Medium", Text = "Medium" },
		{ Id = "Large", Text = "Large" },
	})
	choice(row("Camera shake", "Big hits in fights", 5), "CameraShake", {
		{ Id = 0, Text = "Off" },
		{ Id = 0.5, Text = "Low" },
		{ Id = 1, Text = "Full" },
	})
	choice(row("Reduce effects", "Less motion and flashing", 6), "ReduceEffects", {
		{ Id = false, Text = "Off" },
		{ Id = true, Text = "On" },
	})
	choice(row("Weather effects", "Snow, rain and sparks", 7), "WeatherParticles", {
		{ Id = false, Text = "Off" },
		{ Id = true, Text = "On" },
	})
	ScreenKit.text({ Text = "Saved for next time, except text size and weather effects.", TextSize = 14, TextColor3 = P.Steel400, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, 0), Size = UDim2.new(1, -12, 0, 20), Parent = container })
end

return Screen