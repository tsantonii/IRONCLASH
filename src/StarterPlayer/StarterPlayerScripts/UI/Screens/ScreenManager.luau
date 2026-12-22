--!strict
--[[
	ScreenManager
	Owner: Person 3 (World, UI and Events)

	Opens one full screen at a time (inventory, robots, collection, ...) inside
	a shared modal window with a title bar, close button and a short
	open/close animation. Screens are built lazily on first open.

	A screen module returns { Title: string, Build: (container: Frame, manager) -> (), Refresh: (() -> ())? }.
]]

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Parent.Lib.Ui)
local Settings = require(script.Parent.Parent.Lib.Settings)
local SoundKit = require(game:GetService("ReplicatedStorage").Shared.SoundKit)
local Theme = Ui.Theme
local P = Ui.P

local ScreenManager = {}

type ScreenDef = { Title: string, Build: (Frame, any) -> (), Refresh: (() -> ())?, OnOpen: (() -> ())? }

local registry: { [string]: ScreenDef } = {}
local built: { [string]: Frame } = {}
local current: string? = nil

local gui: ScreenGui
local dim: Frame
local window: Frame
local titleLabel: TextLabel
local body: Frame
local windowScale: UIScale
local spark: Frame

local opened = Instance.new("BindableEvent")
ScreenManager.Opened = opened.Event -- (name | nil)

function ScreenManager.Init()
	gui = Ui.screenGui("IRONCLASH_Screens", 10)
	Ui.attachScale(gui)

	dim = Ui.make("Frame", {
		Name = "Dim",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	})
	window = Ui.panel({
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.92, 0.86),
		Visible = false,
		Parent = gui,
	})
	Ui.make("UISizeConstraint", { MaxSize = Vector2.new(1080, 680), Parent = window })
	windowScale = Ui.make("UIScale", { Parent = window })

	local header = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), Parent = window })
	local accent = Ui.make("Frame", {
		BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.new(0, 0, 1, -2),
		Size = UDim2.new(1, 0, 0, 2),
		ClipsDescendants = true,
		Parent = header,
	})
	-- A light that runs along the title's line now and then.
	spark = Ui.make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromScale(-0.25, 0), Size = UDim2.fromScale(0.22, 1), Parent = accent })
	Ui.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = spark })
	TweenService:Create(spark, TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 1.6), { Position = UDim2.fromScale(1.05, 0) }):Play()
	Ui.gradient(accent, { P.ElectricBlue, P.EnergyPurple, P.NeonOrange })
	titleLabel = Ui.label({
		Font = Theme.Fonts.Display,
		TextSize = Theme.TextSize.Title,
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.new(1, -100, 0, 0),
		Parent = header,
	})
	local close = Ui.button({
		Text = "X",
		Sound = "",
		Size = UDim2.fromOffset(44, 44),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
		TextSize = 20,
		Parent = header,
	}, "Ghost")
	close.Activated:Connect(function()
		ScreenManager.Close()
	end)

	body = Ui.make("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(16, 64),
		Size = UDim2.new(1, -32, 1, -80),
		Parent = window,
	})

	-- Escape / gamepad B closes the open screen.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not current then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
			ScreenManager.Close()
		end
	end)
end

function ScreenManager.Register(name: string, def: ScreenDef)
	registry[name] = def
end

function ScreenManager.IsOpen(name: string): boolean
	return current == name
end

function ScreenManager.Open(name: string)
	local def = registry[name]
	assert(def, "unknown screen " .. name)
	if current == name then
		return
	end
	if current and built[current] then
		built[current].Visible = false
	end
	current = name

	local container = built[name]
	if not container then
		container = Ui.make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = body })
		built[name] = container
		def.Build(container, ScreenManager)
	elseif def.Refresh then
		def.Refresh()
	end
	if def.OnOpen then
		def.OnOpen()
	end
	container.Visible = true
	titleLabel.Text = string.upper(def.Title)
	spark.Visible = not Settings.Get("ReduceEffects")
	if window.Visible then
		-- Switching screens: the new one slides and fades in.
		container.Position = UDim2.fromOffset(0, 14)
		Ui.tween(container, Theme.TweenNormal, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
	else
		container.Position = UDim2.fromOffset(0, 0)
	end

	if not window.Visible then
		dim.Visible = true
		window.Visible = true
		windowScale.Scale = 0.92
		Ui.tween(dim, Theme.TweenNormal, { BackgroundTransparency = 0.45 })
		Ui.tween(windowScale, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	SoundKit.Play("Open")
	GuiService.SelectedObject = nil
	opened:Fire(name)
end

function ScreenManager.Toggle(name: string)
	if current == name then
		ScreenManager.Close()
	else
		ScreenManager.Open(name)
	end
end

function ScreenManager.Close()
	if not current then
		return
	end
	local closing = built[current]
	current = nil
	SoundKit.Play("Close")
	Ui.tween(dim, Theme.TweenFast, { BackgroundTransparency = 1 })
	local tw = Ui.tween(windowScale, Theme.TweenFast, { Scale = 0.94 })
	tw.Completed:Once(function()
		if current == nil then
			window.Visible = false
			dim.Visible = false
			if closing then
				closing.Visible = false
			end
		end
	end)
	opened:Fire(nil)
end

-- Rebuilds the open screen's contents if it has a Refresh function (called when data changes).
function ScreenManager.RefreshIfOpen(name: string)
	local def = registry[name]
	if current == name and def and def.Refresh then
		def.Refresh()
	end
end

return ScreenManager
