--!strict
-- CombatHUD
-- Owner: Person 2 (Combat). Client-only UI for a battle being watched.
-- Functional and readable; Person 3 owns the game's UI style and may restyle or replace this freely
-- (the presenter only calls the methods below).
--
--   SetFighters(packet)             names, styles, ratings, ability slots
--   SetBars(side, health, maxHealth, energy, maxEnergy)
--   AbilityUsed(side, abilityId, cooldownSeconds)
--   SetTimer(seconds) / SetSeries(winners, current)
--   Banner(text, color, seconds?)   big centre text (KO!, ability names, VICTORY ...)
--   ShowResult(lines, color)        result card with a Close button
--   OnSpeed(callback)               the 2x button was pressed
--   SetSpeed(speed, votes, voters)  how the button looks; voters = players who must want it (0 hides it)
--   Step(dt) / Destroy()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local P = CombatConfig.Presentation

local CombatHUD = {}
CombatHUD.__index = CombatHUD

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function frame(parent: Instance, props: any): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end

local function label(parent: Instance, props: any): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function bar(parent: Instance, position: UDim2, size: UDim2, color: Color3, mirrored: boolean): any
	local back = frame(parent, { Position = position, Size = size, BackgroundColor3 = Color3.fromRGB(25, 25, 30) })
	corner(back, 4)
	local anchor = if mirrored then Vector2.new(1, 0) else Vector2.new(0, 0)
	local pos = if mirrored then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0)
	local trail = frame(back, { AnchorPoint = anchor, Position = pos, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(240, 240, 240) })
	corner(trail, 4)
	local fill = frame(back, { AnchorPoint = anchor, Position = pos, Size = UDim2.fromScale(1, 1), BackgroundColor3 = color })
	corner(fill, 4)
	return { Back = back, Trail = trail, Fill = fill, Value = 1, TrailValue = 1, Hold = 0 }
end

local function short(seconds: number): string
	return string.format("%d:%02d", math.floor(seconds / 60), math.floor(seconds % 60))
end

function CombatHUD.new(parent: Instance?)
	local self = setmetatable({}, CombatHUD)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatHUD"
	gui.ResetOnSpawn = false
	-- Stay clear of Roblox's top bar and phone notches: on phones the top bar buttons are big
	-- and would cover the left robot's name.
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	self.Gui = gui

	self._panels = {}
	for _, side in { "A", "B" } do
		local mirrored = side == "B"
		local color = P.Colors[side]
		local panel = frame(gui, {
			AnchorPoint = if mirrored then Vector2.new(1, 0) else Vector2.new(0, 0),
			Position = if mirrored then UDim2.new(1, -16, 0, 6) else UDim2.new(0, 16, 0, 6),
			Size = UDim2.new(0.36, 0, 0, 112),
			BackgroundTransparency = 1,
		})
		local align = if mirrored then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		local name = label(panel, { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = align, Font = Enum.Font.GothamBlack, Text = "" })
		local stroke = Instance.new("UIStroke")
		stroke.Color = color
		stroke.Thickness = 1.5
		stroke.Parent = name
		local sub = label(panel, { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 16), TextXAlignment = align, TextColor3 = Color3.fromRGB(235, 235, 240), TextStrokeTransparency = 0.35, Font = Enum.Font.GothamBold, Text = "" })
		local health = bar(panel, UDim2.fromOffset(0, 46), UDim2.new(1, 0, 0, 22), color, mirrored)
		local healthText = label(health.Back, { Size = UDim2.fromScale(1, 1), ZIndex = 3, TextStrokeTransparency = 0.4, Font = Enum.Font.GothamBold, Text = "" })
		healthText.TextXAlignment = Enum.TextXAlignment.Center
		local energy = bar(panel, UDim2.fromOffset(0, 72), UDim2.new(1, 0, 0, 7), Color3.fromRGB(255, 210, 60), mirrored)
		local slots = {}
		-- The slots share the panel's width (a phone panel is ~240 px), up to 126 px each.
		local count = CombatConfig.MaxEquippedAbilities + 1 -- the last one is the passive
		local row = frame(panel, { Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 })
		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.HorizontalAlignment = if mirrored then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Padding = UDim.new(0, 6)
		rowLayout.Parent = row
		for i = 1, count do
			local slot = frame(row, {
				LayoutOrder = if mirrored then count - i else i,
				Size = UDim2.new(1 / count, -6, 1, 0),
				BackgroundColor3 = Color3.fromRGB(30, 30, 38),
				Visible = false,
			})
			local cap = Instance.new("UISizeConstraint")
			cap.MaxSize = Vector2.new(126, 24)
			cap.Parent = slot
			corner(slot, 5)
			local cooldown = frame(slot, { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(0, 0, 0), BackgroundTransparency = 0.35, ZIndex = 2 })
			corner(cooldown, 5)
			local text = label(slot, { Size = UDim2.new(1, -8, 1, -6), Position = UDim2.fromOffset(4, 3), ZIndex = 3, Font = Enum.Font.GothamBold, Text = "" })
			local slotStroke = Instance.new("UIStroke")
			slotStroke.Thickness = 1.5
			slotStroke.Parent = slot
			table.insert(slots, { Frame = slot, Cooldown = cooldown, Text = text, Stroke = slotStroke, Id = nil, Remaining = 0, Total = 0 })
		end
		self._panels[side] = { Name = name, Sub = sub, Health = health, HealthText = healthText, Energy = energy, Slots = slots }
	end

	local centre = frame(gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(120, 64), BackgroundColor3 = Color3.fromRGB(15, 15, 20), BackgroundTransparency = 0.05 })
	corner(centre, 8)
	self._timer = label(centre, { Size = UDim2.new(1, 0, 0, 38), Position = UDim2.fromOffset(0, 4), Font = Enum.Font.GothamBlack, Text = "0:00" })
	local timerStroke = Instance.new("UIStroke") -- readable over bright arena signs
	timerStroke.Thickness = 2
	timerStroke.Parent = self._timer
	self._pips = {}
	for i = 1, 3 do
		local pip = frame(centre, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, (i - 2) * 22, 0, 46), Size = UDim2.fromOffset(14, 10), BackgroundColor3 = Color3.fromRGB(70, 70, 80), Visible = false })
		corner(pip, 3)
		self._pips[i] = pip
	end

	self._banner = label(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.6, 0.11),
		Font = Enum.Font.GothamBlack, Text = "", TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 5,
	})
	self._bannerScale = Instance.new("UIScale")
	self._bannerScale.Parent = self._banner
	self._bannerToken = 0

	local fast = Instance.new("TextButton")
	fast.Name = "Speed"
	fast.AnchorPoint = Vector2.new(1, 1)
	fast.Position = UDim2.new(1, -16, 1, -16)
	fast.Size = UDim2.fromOffset(110, 50) -- big enough to tap
	fast.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	fast.TextColor3 = Color3.new(1, 1, 1)
	fast.Font = Enum.Font.GothamBlack
	fast.TextSize = 22
	fast.Text = ">> 2x"
	fast.Visible = false
	fast.Parent = gui
	corner(fast, 10)
	local fastStroke = Instance.new("UIStroke")
	fastStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	fastStroke.Thickness = 2
	fastStroke.Color = Color3.fromRGB(90, 90, 105)
	fastStroke.Parent = fast
	self._fast = fast
	self._fastStroke = fastStroke

	gui.Parent = parent or (Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui"))
	return self
end

function CombatHUD:OnSpeed(callback: () -> ())
	self._fast.Activated:Connect(callback)
end

function CombatHUD:SetSpeed(speed: number, votes: number, voters: number)
	local on = speed > 1
	local waiting = not on and votes > 0 and voters > 1
	self._fast.Visible = voters > 0 and self._result == nil
	self._fast.Text = if waiting then string.format(">> 2x  %d/%d", votes, voters) else ">> 2x"
	self._fast.BackgroundColor3 = if on then Color3.fromRGB(255, 150, 40) else Color3.fromRGB(30, 30, 38)
	self._fast.TextColor3 = if on then Color3.fromRGB(25, 20, 15) else Color3.new(1, 1, 1)
	self._fastStroke.Color = if on or waiting then Color3.fromRGB(255, 205, 110) else Color3.fromRGB(90, 90, 105)
end

function CombatHUD:SetFighters(packet: any)
	for _, side in { "A", "B" } do
		local f = packet.Fighters[side]
		local panel = self._panels[side]
		local you = packet.YourSide == side
		panel.Name.Text = (f.Name or "Robot") .. (if you then "  (You)" else "")
		local style = CombatConfig.Styles[f.Style]
		local styleName = if style and style.DisplayName then style.DisplayName else f.Style
		panel.Sub.Text = if f.Level
			then string.format("Level %d%s  ·  %s", f.Level, if f.Boss then "  ·  BOSS" else "", styleName)
			else string.format("%s%s  ·  Power %d", if type(f.OwnerName) == "string" then f.OwnerName .. (if f.Saved then " (saved)" else "") .. "  ·  " else "", styleName, f.PowerRating or 0)
		for i, slot in panel.Slots do
			local passive = i == #panel.Slots
			local id = if passive then f.Passive else f.Abilities and f.Abilities[i]
			local cfg = id and (if passive then CombatConfig.Passives[id] else CombatConfig.Abilities[id])
			slot.Id = id
			slot.Frame.BackgroundTransparency = if passive then 0.55 else 0
			slot.Stroke.Transparency = if passive then 0.45 else 0
			slot.Frame.Visible = cfg ~= nil
			if cfg then
				slot.Text.Text = cfg.DisplayName or id
				slot.Stroke.Color = cfg.Color or Color3.new(1, 1, 1)
				slot.Remaining = 0
				slot.Cooldown.Size = UDim2.fromScale(0, 1)
			end
		end
	end
	for i, pip in self._pips do
		pip.Visible = packet.BestOf > 1 and i <= packet.BestOf
	end
end

function CombatHUD:SetBars(side: string, health: number, maxHealth: number, energy: number?, maxEnergy: number?)
	local panel = self._panels[side]
	local h = panel.Health
	local value = math.clamp(health / math.max(maxHealth, 1), 0, 1)
	if value < h.Value then
		h.Hold = 0.35 -- trailing bar waits, then catches up: shows how big the hit was
	end
	h.Value = value
	if value > h.TrailValue then
		h.TrailValue = value
	end
	h.Fill.Size = UDim2.fromScale(value, 1)
	panel.HealthText.Text = string.format("%d / %d", math.ceil(health), math.ceil(maxHealth))
	if energy and maxEnergy then
		local e = math.clamp(energy / math.max(maxEnergy, 1), 0, 1)
		panel.Energy.Fill.Size = UDim2.fromScale(e, 1)
		panel.Energy.Trail.Size = UDim2.fromScale(e, 1)
	end
end

function CombatHUD:AbilityUsed(side: string, id: string, cooldown: number)
	for _, slot in self._panels[side].Slots do
		if slot.Id == id then
			slot.Total = math.max(cooldown, 0.01)
			slot.Remaining = cooldown
			slot.Frame.BackgroundColor3 = slot.Stroke.Color
			TweenService:Create(slot.Frame, TweenInfo.new(0.4), { BackgroundColor3 = Color3.fromRGB(30, 30, 38) }):Play()
		end
	end
end

function CombatHUD:ResetCooldowns()
	for _, panel in self._panels do
		for _, slot in panel.Slots do
			slot.Remaining = 0
			slot.Cooldown.Size = UDim2.fromScale(0, 1)
		end
	end
end

-- The clock and the series, out of the way of a victory cutscene.
function CombatHUD:ShowTimer(on: boolean)
	(self._timer.Parent :: GuiObject).Visible = on
end

function CombatHUD:SetTimer(seconds: number)
	self._timer.Text = short(math.max(seconds, 0))
end

-- winners: list of "A" / "B" / "Draw" for finished games; current: game being played.
function CombatHUD:SetSeries(winners: { string }, current: number)
	for i, pip in self._pips do
		local w = winners[i]
		pip.BackgroundColor3 = if w == "A" or w == "B" then P.Colors[w] elseif w == "Draw" then Color3.fromRGB(200, 200, 200)
			elseif i == current then Color3.fromRGB(140, 140, 150) else Color3.fromRGB(70, 70, 80)
	end
end

function CombatHUD:Banner(text: string, color: Color3?, seconds: number?)
	self._bannerToken += 1
	local token = self._bannerToken
	local b = self._banner
	b.Text = text
	b.TextColor3 = color or Color3.new(1, 1, 1)
	b.TextTransparency = 0
	b.TextStrokeTransparency = 0.3
	if self.ReducedMotion then
		self._bannerScale.Scale = 1 -- no pop for players who turned on Reduced Motion
	else
		self._bannerScale.Scale = 1.6
		TweenService:Create(self._bannerScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.delay(seconds or 1.2, function()
		if self._bannerToken == token and b.Parent then
			TweenService:Create(b, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

function CombatHUD:ShowResult(lines: { string }, color: Color3, onClose: (() -> ())?)
	self._fast.Visible = false
	local card = frame(self.Gui, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.58), Size = UDim2.fromOffset(360, 80 + #lines * 26),
		BackgroundColor3 = Color3.fromRGB(18, 18, 24), BackgroundTransparency = 0.1, ZIndex = 10,
	})
	corner(card, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 2
	stroke.Parent = card
	for i, line in lines do
		label(card, {
			Position = UDim2.fromOffset(16, 12 + (i - 1) * 26), Size = UDim2.new(1, -32, 0, if i == 1 then 26 else 20),
			Font = if i == 1 then Enum.Font.GothamBlack else Enum.Font.GothamMedium, TextColor3 = if i == 1 then color else Color3.fromRGB(220, 220, 230),
			Text = line, ZIndex = 11,
		})
	end
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(0.5, 1)
	close.Position = UDim2.new(0.5, 0, 1, -10)
	close.Size = UDim2.fromOffset(140, 40)
	close.BackgroundColor3 = color
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 16
	close.Text = "Continue"
	close.ZIndex = 11
	close.Parent = card
	corner(close, 6)
	close.Activated:Connect(function()
		if onClose then
			onClose()
		end
	end)
	self._result = card
end

function CombatHUD:Step(dt: number)
	for _, panel in self._panels do
		local h = panel.Health
		if h.TrailValue > h.Value then
			if h.Hold > 0 then
				h.Hold -= dt
			else
				h.TrailValue = math.max(h.Value, h.TrailValue - dt * 0.8)
			end
			h.Trail.Size = UDim2.fromScale(h.TrailValue, 1)
		else
			h.Trail.Size = UDim2.fromScale(h.Value, 1)
		end
		for _, slot in panel.Slots do
			if slot.Remaining > 0 then
				slot.Remaining = math.max(0, slot.Remaining - dt)
				slot.Cooldown.Size = UDim2.fromScale(slot.Remaining / slot.Total, 1)
			end
		end
	end
end

function CombatHUD:Destroy()
	self.Gui:Destroy()
end

return CombatHUD
