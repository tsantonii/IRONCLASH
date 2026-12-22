--!strict
--[[
	Ui
	Owner: Person 3 (World, UI and Events)

	Small helpers for building IRONCLASH interfaces in code: instance
	creation, theme styling, buttons with feedback, responsive scaling and
	animated gradients. Every screen uses these so the look stays consistent.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Theme")) :: any
local Settings = require(script.Parent.Settings)
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))

local Ui = {}
Ui.Theme = Theme
Ui.P = Theme.Palette

-- Creates an instance, sets properties, adds children, and sets Parent last.
function Ui.make(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Ui.corner(parent: Instance, radius: number?): UICorner
	return Ui.make("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Corner), Parent = parent })
end

function Ui.stroke(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Ui.make("UIStroke", {
		Color = color or Ui.P.Steel600,
		Thickness = thickness or 1.5,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function Ui.padding(parent: Instance, px: number)
	return Ui.make("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
		Parent = parent,
	})
end

function Ui.list(parent: Instance, direction: Enum.FillDirection?, gap: number?, hAlign: Enum.HorizontalAlignment?, vAlign: Enum.VerticalAlignment?): UIListLayout
	return Ui.make("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or 8),
		HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vAlign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = parent,
	})
end

----------------------------------------------------------------------
-- Gradients (animated ones share one Heartbeat connection)
----------------------------------------------------------------------

local animated: { [UIGradient]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local animConn: RBXScriptConnection? = nil

local function ensureAnimator()
	if animConn then
		return
	end
	animConn = RunService.Heartbeat:Connect(function(dt)
		if Settings.Get("ReduceEffects") then
			return
		end
		for g in animated do
			local host = g.Parent
			if host and not host:IsA("GuiObject") then
				host = host.Parent -- a border's gradient
			end
			if host and host:IsA("GuiObject") and host.Visible then
				g.Rotation = (g.Rotation + dt * 60) % 360
			end
		end
	end)
end

function Ui.gradient(parent: Instance, colors: { Color3 }, animate: boolean?, rotation: number?): UIGradient
	local keypoints = {}
	if #colors == 1 then
		colors = { colors[1], colors[1] }
	end
	for i, c in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
	end
	local g = Ui.make("UIGradient", { Color = ColorSequence.new(keypoints), Rotation = rotation or 0, Parent = parent })
	if animate then
		animated[g] = true
		ensureAnimator()
	end
	return g
end

-- Applies a rarity or variant style (flat colour or gradient) to a stroke or text.
function Ui.styleWith(target: Instance, style: { Color: Color3, Gradient: { Color3 }?, Animated: boolean? })
	if target:IsA("UIStroke") then
		target.Color = if style.Gradient then Color3.new(1, 1, 1) else style.Color
	elseif target:IsA("TextLabel") or target:IsA("TextButton") then
		target.TextColor3 = if style.Gradient then Color3.new(1, 1, 1) else style.Color
	elseif target:IsA("GuiObject") then
		(target :: any).BackgroundColor3 = if style.Gradient then Color3.new(1, 1, 1) else style.Color
	end
	if style.Gradient then
		Ui.gradient(target, style.Gradient, style.Animated)
	end
end

----------------------------------------------------------------------
-- Text and controls
----------------------------------------------------------------------

function Ui.label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Theme.Fonts.Body,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Ui.P.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
	}
	for k, v in props do
		base[k] = v
	end
	return Ui.make("TextLabel", base)
end

function Ui.tween(inst: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), goal)
	tw:Play()
	return tw
end

-- Hover and click sounds for any button. `click` is a Config/Sounds name; "" = silent (the caller plays its own).
function Ui.sounds(btn: GuiButton, click: string?)
	btn.MouseEnter:Connect(function()
		SoundKit.Play("Hover")
	end)
	if click ~= "" then
		btn.Activated:Connect(function()
			SoundKit.Play(click or "Click")
		end)
	end
end

-- A themed button with hover and press feedback. `kind` = "Primary" | "Accent" | "Ghost" | "Danger".
-- `Sound` in props names its click sound ("" = none).
function Ui.button(props: { [string]: any }, kind: string?): TextButton
	local colors = {
		Primary = Ui.P.ElectricBlue,
		Accent = Ui.P.NeonOrange,
		Ghost = Ui.P.Steel700,
		Danger = Ui.P.WarningRed,
	}
	local base = colors[kind or "Ghost"] or Ui.P.Steel700
	local merged = {
		AutoButtonColor = false,
		BackgroundColor3 = base,
		Font = Theme.Fonts.Heading,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Ui.P.White,
		Size = UDim2.fromOffset(160, 44),
	}
	local click = props.Sound
	for k, v in props do
		if k ~= "Sound" then
			merged[k] = v
		end
	end
	local btn: TextButton = Ui.make("TextButton", merged)
	Ui.corner(btn, 8)
	local stroke = Ui.stroke(btn, base:Lerp(Color3.new(1, 1, 1), 0.25), 1.5, 0.2)
	local scale = Ui.make("UIScale", { Parent = btn })

	btn.MouseEnter:Connect(function()
		Ui.tween(btn, Theme.TweenFast, { BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.12) })
		stroke.Transparency = 0
		Ui.tween(scale, Theme.TweenFast, { Scale = 1.025 })
	end)
	btn.MouseLeave:Connect(function()
		Ui.tween(btn, Theme.TweenFast, { BackgroundColor3 = base })
		stroke.Transparency = 0.2
		Ui.tween(scale, Theme.TweenFast, { Scale = 1 })
	end)
	btn.MouseButton1Down:Connect(function()
		Ui.tween(scale, 0.08, { Scale = 0.94 })
	end)
	btn.MouseButton1Up:Connect(function()
		Ui.tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	end)
	Ui.sounds(btn, click)
	return btn
end

-- A dark panel with border, corners and padding.
function Ui.panel(props: { [string]: any }): Frame
	local merged = {
		BackgroundColor3 = Ui.P.Steel800,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
	}
	for k, v in props do
		merged[k] = v
	end
	local f: Frame = Ui.make("Frame", merged)
	Ui.corner(f)
	Ui.stroke(f, Ui.P.Steel600, 1.5, 0.3)
	return f
end

----------------------------------------------------------------------
-- Formatting
----------------------------------------------------------------------

-- 1234 -> "1,234"; 1234567 -> "1.23M"
function Ui.formatNumber(n: number): string
	local abs = math.abs(n)
	if abs >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	elseif abs >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	elseif abs >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	end
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

-- 3725 -> "1:02:05"; 125 -> "2:05"; days shown as "3d 4h"
function Ui.formatDuration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local d = seconds // 86400
	local h = (seconds % 86400) // 3600
	local m = (seconds % 3600) // 60
	local s = seconds % 60
	if d > 0 then
		return string.format("%dd %dh", d, h)
	elseif h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

function Ui.serverNow(): number
	return workspace:GetServerTimeNow()
end

----------------------------------------------------------------------
-- Responsive scaling
----------------------------------------------------------------------

-- True when the player is mainly using touch (UserInputService.PreferredInput).
function Ui.isTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

-- Adds a UIScale to a ScreenGui that follows viewport height and the text-size setting.
-- Designed at 1280x720; small phones are floored at 0.75 so text stays readable.
function Ui.attachScale(gui: ScreenGui): UIScale
	local scale = Ui.make("UIScale", { Parent = gui })
	local function update()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local vp = camera.ViewportSize
		local s = math.clamp(math.min(vp.Y / 720, vp.X / 1100), 0.75, 1.5)
		if Ui.isTouch() then
			s *= 1.08 -- bigger touch targets
		end
		scale.Scale = s * Settings.TextScale()
	end
	update()
	local function hookCamera()
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
	end
	hookCamera()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		hookCamera()
		update()
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(update)
	Settings.Changed:Connect(update)
	return scale
end

function Ui.playerGui(): PlayerGui
	return (Players.LocalPlayer :: Player):WaitForChild("PlayerGui") :: PlayerGui
end

function Ui.screenGui(name: string, displayOrder: number): ScreenGui
	return Ui.make("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder,
		Parent = Ui.playerGui(),
	})
end

return Ui
