--!strict
--[[
	RevealScenes
	Owner: Person 3 (World, UI and Events)

	What happens round the capsule while it opens: one small scene per rarity, in its own colours. Common parts
	drop bolts, Rare ones crackle, Mythic ones are cut open, Celestial ones fly through the stars, and so on.
	From Mythic up a flash teaser comes first (Teaser).

	Drawn from frames only. A scene never decides anything: it is chosen by the real rarity (see Reveal).

	  local scene = RevealScenes.Start(parent, rarityId)   the build-up
	  scene:Pop()                                          the capsule opens; the scene slows down and comes to rest
	  scene:Stop()                                         fades out and cleans up
	  RevealScenes.Teaser(parent, rarityId, skipped)       yields; does nothing below Mythic
	  RevealScenes.Color(rarityId)                         the scene's main colour
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Lib.Ui)
local Settings = require(script.Parent.Lib.Settings)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)

local Theme = Ui.Theme
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

local RevealScenes = {}

local TEASER_TIER = 5 -- Mythic
local MAX_PARTICLES = 90
local SETTLE = 2.5 -- seconds after the capsule opens until everything stands still

----------------------------------------------------------------------
-- The stage: particles and a few set pieces. Places are fractions of the screen.
----------------------------------------------------------------------

local Stage = {}
Stage.__index = Stage

export type Particle = {
	X: number, Y: number, -- where it starts
	VX: number?, VY: number?, -- screens per second
	Gravity: number?,
	Life: number,
	W: number, H: number?, -- pixels
	Color: Color3,
	Round: boolean?,
	Spin: number?, Rotation: number?,
	Grow: number?, -- size at the end, times the start
	Alpha: number?, -- transparency at its clearest
	Text: string?,
	Sway: number?,
}

local function newStage(parent: GuiObject, colors: { Color3 }): any
	local layer = Ui.make("Frame", { Name = "Scene", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, ZIndex = 1, Parent = parent })
	local self = setmetatable({ Layer = layer, Colors = colors, Building = true, Alive = true, _clock = 0, _rate = 1, _parts = {} :: { any }, _steps = {} :: { any }, _pop = {} :: { any } }, Stage)
	self._loop = RunService.RenderStepped:Connect(function(dt)
		self:_step(math.min(dt, 0.1))
	end)
	return self
end

function Stage._step(self: any, dt: number)
	-- The scene has its own clock, which runs down once the capsule is open.
	if not self.Building then
		self._rate = math.max(0, self._rate - dt / SETTLE)
	end
	self._clock += dt * self._rate
	local now = self._clock
	for _, s in self._steps do
		if self._rate > 0 and now >= s.Next then
			s.Next = now + s.Every * (if self.Building then 1 else s.Calm)
			s.Run(now)
		end
	end
	for i = #self._parts, 1, -1 do
		local p = self._parts[i]
		p.Age += dt
		local a = p.Age / p.Life
		if a >= 1 then
			p.Gui:Destroy()
			table.remove(self._parts, i)
			continue
		end
		p.VY += p.Gravity * dt
		p.X += p.VX * dt
		p.Y += p.VY * dt
		p.Rotation += p.Spin * dt
		p.Gui.Position = UDim2.fromScale(p.X + (if p.Sway > 0 then math.sin(p.Age * 3 + p.Phase) * p.Sway else 0), p.Y)
		p.Gui.Rotation = p.Rotation
		-- In quickly, out slowly.
		local fade = if a < 0.15 then 1 - a / 0.15 elseif a > 0.55 then (a - 0.55) / 0.45 else 0
		local see = p.Alpha + (1 - p.Alpha) * fade
		if p.Text then
			p.Gui.TextTransparency = see
		else
			p.Gui.BackgroundTransparency = see
		end
		if p.Grow ~= 1 then
			local k = 1 + (p.Grow - 1) * a
			p.Gui.Size = UDim2.fromOffset(p.W * k, p.H * k)
		end
	end
end

function Stage.Emit(self: any, p: Particle)
	if #self._parts >= MAX_PARTICLES then
		return
	end
	local h = p.H or p.W
	local gui: any
	if p.Text then
		gui = Ui.make("TextLabel", { BackgroundTransparency = 1, Text = p.Text, Font = Theme.Fonts.Display, TextSize = p.W, TextColor3 = p.Color, TextTransparency = 1 })
	else
		gui = Ui.make("Frame", { BackgroundColor3 = p.Color, BackgroundTransparency = 1, BorderSizePixel = 0 })
		if p.Round then
			Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = gui })
		end
	end
	gui.AnchorPoint = Vector2.new(0.5, 0.5)
	gui.Size = UDim2.fromOffset(p.W, h)
	gui.Position = UDim2.fromScale(p.X, p.Y)
	gui.Rotation = p.Rotation or 0
	gui.Parent = self.Layer
	table.insert(self._parts, {
		Gui = gui, Age = 0, Life = p.Life, X = p.X, Y = p.Y, VX = p.VX or 0, VY = p.VY or 0, Gravity = p.Gravity or 0, Spin = p.Spin or 0,
		Rotation = p.Rotation or 0, W = p.W, H = h, Grow = p.Grow or 1, Alpha = p.Alpha or 0, Text = p.Text, Sway = p.Sway or 0, Phase = math.random() * 6,
	})
end

-- Runs fn(seconds on the scene's clock) again and again; `calm` times slower once the capsule is open. 0 = every frame.
function Stage.Every(self: any, seconds: number, calm: number, fn: (number) -> ())
	table.insert(self._steps, { Every = seconds, Calm = calm, Next = 0, Run = fn })
end

function Stage.OnPop(self: any, fn: () -> ())
	table.insert(self._pop, fn)
end

function Stage.Color(self: any): Color3
	return self.Colors[math.random(1, #self.Colors)]
end

-- A soft round glow in the middle, made of rings of light.
function Stage.Glow(self: any, color: Color3, size: number, strength: number)
	for i = 1, 6 do
		local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(0, 0), BackgroundColor3 = color, BackgroundTransparency = 1 - strength / 6, BorderSizePixel = 0, ZIndex = 0, Parent = self.Layer })
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
		local d = size * (0.35 + i * 0.13)
		Ui.tween(f, 0.7, { Size = UDim2.fromOffset(d, d) }, Enum.EasingStyle.Quint)
	end
end

-- A ring that runs outward, or inward when `inward`.
function Stage.Ring(self: any, color: Color3, size: number, time: number, thickness: number, inward: boolean?)
	local small, big = UDim2.fromOffset(60, 60), UDim2.fromOffset(size, size)
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = if inward then big else small, BackgroundTransparency = 1, Parent = self.Layer })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	local stroke = Ui.make("UIStroke", { Color = color, Thickness = thickness, Transparency = if inward then 1 else 0.1, Parent = f })
	Ui.tween(f, time, { Size = if inward then small else big }, if inward then Enum.EasingStyle.Quad else Enum.EasingStyle.Quint, if inward then Enum.EasingDirection.In else Enum.EasingDirection.Out)
	Ui.tween(stroke, time, { Transparency = if inward then 0.1 else 1 })
	task.delay(time, f.Destroy, f)
end

-- A pillar of light from the top.
function Stage.Beam(self: any, x: number, width: number, color: Color3, time: number, tilt: number?)
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(x, -0.2), Size = UDim2.new(0, width, 1.4, 0), Rotation = tilt or 0, BackgroundColor3 = color, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = self.Layer })
	Ui.make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = f })
	Ui.tween(f, time * 0.35, { BackgroundTransparency = 0.55 })
	task.delay(time * 0.4, function()
		Ui.tween(f, time * 0.6, { BackgroundTransparency = 1, Size = UDim2.new(0, width * 0.3, 1.4, 0) })
		task.wait(time * 0.6)
		f:Destroy()
	end)
end

-- A cut across the screen.
function Stage.Slash(self: any, color: Color3, rotation: number, y: number)
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.new(0, 0, 0, 10), Rotation = rotation, BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = self.Layer })
	Ui.make("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, color), ColorSequenceKeypoint.new(0.5, WHITE), ColorSequenceKeypoint.new(1, color) }), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = f })
	Ui.tween(f, 0.16, { Size = UDim2.new(1.5, 0, 0, 14) }, Enum.EasingStyle.Quint)
	task.delay(0.16, function()
		Ui.tween(f, 0.45, { Size = UDim2.new(1.6, 0, 0, 0), BackgroundTransparency = 1 })
		task.wait(0.45)
		f:Destroy()
	end)
end

-- A lightning bolt from one place to another (fractions of the screen).
function Stage.Bolt(self: any, from: Vector2, to: Vector2, color: Color3, thickness: number)
	local size = self.Layer.AbsoluteSize
	if size.X < 1 then
		return
	end
	local scale = self.Layer.AbsoluteSize.Y / math.max(1, self.Layer.Parent.AbsoluteSize.Y)
	local holder = Ui.make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = self.Layer })
	local last = from
	local n = 7
	for i = 1, n do
		local at = from:Lerp(to, i / n)
		if i < n then
			at += Vector2.new(math.random() - 0.5, math.random() - 0.5) * 0.07
		end
		local d = (at - last) * size
		local mid = (at + last) / 2
		-- Lengths in fractions of the width, so the interface's scale doesn't matter.
		Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(mid.X, mid.Y), Size = UDim2.new(d.Magnitude / size.X * scale, 2, 0, thickness), Rotation = math.deg(math.atan2(d.Y, d.X)), BackgroundColor3 = color:Lerp(WHITE, 0.5), BorderSizePixel = 0, Parent = holder })
		last = at
	end
	task.delay(0.09, function()
		for _, f in holder:GetChildren() do
			Ui.tween(f, 0.22, { BackgroundTransparency = 1 })
		end
		task.wait(0.24)
		holder:Destroy()
	end)
end

-- A slowly turning circle of signs round the capsule.
function Stage.Runes(self: any, signs: { string }, radius: number, size: number, color: Color3, speed: number)
	local holder = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, Parent = self.Layer })
	for i, sign in signs do
		local a = i / #signs * math.pi * 2
		local label = Ui.make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(math.cos(a) * radius, math.sin(a) * radius), Size = UDim2.fromOffset(size, size), Rotation = math.deg(a) + 90, BackgroundTransparency = 1, Font = Theme.Fonts.Display, Text = sign, TextSize = size, TextColor3 = color, TextTransparency = 1, Parent = holder })
		task.delay(i * 0.06, function()
			Ui.tween(label, 0.4, { TextTransparency = 0.15 })
		end)
	end
	self:Every(0, 1, function(t)
		holder.Rotation = t * speed
	end)
end

-- A wide, slanted band of colour that drifts.
function Stage.Band(self: any, y: number, color: Color3, height: number, phase: number)
	local f = Ui.make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, y), Size = UDim2.new(1.6, 0, 0, height), Rotation = -8, BackgroundColor3 = color, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0, Parent = self.Layer })
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = f })
	Ui.tween(f, 0.8, { BackgroundTransparency = 0.6 })
	self:Every(0, 1, function(t)
		f.Position = UDim2.fromScale(0.5 + 0.08 * math.sin(t * 0.7 + phase), y + 0.03 * math.sin(t * 1.1 + phase))
		f.Rotation = -8 + 4 * math.sin(t * 0.5 + phase)
	end)
end

function Stage.Pop(self: any)
	self.Building = false
	for _, fn in self._pop do
		fn()
	end
end

function Stage.Stop(self: any)
	if not self.Alive then
		return
	end
	self.Alive = false
	self._loop:Disconnect()
	for _, p in self._parts do
		p.Gui:Destroy()
	end
	table.clear(self._parts)
	self.Layer:Destroy()
end

----------------------------------------------------------------------
-- The scenes
----------------------------------------------------------------------

local function r(low: number, high: number): number
	return low + math.random() * (high - low)
end

-- Things pulled in from the edges to the capsule.
local function gather(s: any, make: (number, number) -> any)
	local a, d = r(0, math.pi * 2), r(0.45, 0.6)
	local p = make(0.5 + math.cos(a) * d, 0.48 + math.sin(a) * d)
	p.VX, p.VY = -math.cos(a) * d / p.Life, -math.sin(a) * d / p.Life
	s:Emit(p)
end

type Scene = { Colors: { Color3 }, Run: (any) -> () }

local SCENES: { [string]: Scene } = {}

-- Loose bolts drop past.
SCENES.Common = { Colors = { rgb(170, 178, 190), rgb(122, 132, 150) }, Run = function(s)
	s:Every(0.07, 8, function()
		s:Emit({ X = r(0.25, 0.75), Y = -0.03, VY = r(0.5, 0.8), Gravity = 0.8, Life = 1.1, W = r(6, 11), Color = s:Color(), Spin = r(-300, 300) })
	end)
end }

-- A green scanner checks the capsule.
SCENES.Uncommon = { Colors = { rgb(90, 220, 110), rgb(170, 255, 170) }, Run = function(s)
	s:Glow(s.Colors[1], 420, 0.35)
	s:Every(0.16, 6, function()
		s:Emit({ X = 0.5, Y = r(0.2, 0.3), VY = 0.9, Life = 0.6, W = 460, H = 3, Color = s:Color(), Alpha = 0.2 })
	end)
	s:Every(0.08, 5, function()
		s:Emit({ X = r(0.2, 0.8), Y = r(0.3, 0.9), VY = -0.2, Life = 0.9, W = 14, Color = s:Color(), Text = "+", Alpha = 0.3 })
	end)
end }

-- Electric arcs strike it.
SCENES.Rare = { Colors = { rgb(40, 150, 255), rgb(150, 215, 255) }, Run = function(s)
	s:Glow(s.Colors[1], 520, 0.5)
	s:Every(0.1, 14, function()
		local a = r(0, math.pi * 2)
		s:Bolt(Vector2.new(0.5 + math.cos(a) * 0.5, 0.48 + math.sin(a) * 0.55), Vector2.new(0.5, 0.48), s:Color(), r(2, 5))
	end)
	s:Every(0.06, 3, function()
		s:Emit({ X = r(0.35, 0.65), Y = r(0.3, 0.7), VX = r(-0.15, 0.15), VY = r(-0.2, 0.1), Life = 0.5, W = 4, Color = s:Color(), Round = true })
	end)
	s:OnPop(function()
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			s:Bolt(Vector2.new(0.5, 0.48), Vector2.new(0.5 + math.cos(a) * 0.55, 0.48 + math.sin(a) * 0.55), s.Colors[2], 5)
		end
	end)
end }

-- A purple whirl is sucked in, then thrown out.
SCENES.Epic = { Colors = { rgb(170, 80, 255), rgb(110, 40, 210), rgb(226, 170, 255) }, Run = function(s)
	s:Glow(s.Colors[2], 640, 0.6)
	s:Every(0.03, 5, function(t)
		local a, d = t * 7 + math.random(0, 2) * 2.1, 0.42
		s:Emit({ X = 0.5 + math.cos(a) * d * 0.7, Y = 0.48 + math.sin(a) * d, VX = -math.cos(a) * 0.42 - math.sin(a) * 0.3, VY = -math.sin(a) * 0.55 + math.cos(a) * 0.3, Life = 0.7, W = r(6, 13), Color = s:Color(), Round = true, Grow = 0.2 })
	end)
	s:Every(0.45, 5, function()
		s:Ring(s.Colors[1], 620, 0.6, 3, s.Building)
	end)
	s:OnPop(function()
		s:Ring(s.Colors[3], 1200, 0.9, 8)
	end)
end }

-- A vault of gold: light from above and falling leaf.
SCENES.Legendary = { Colors = { rgb(255, 214, 80), rgb(255, 160, 30), rgb(255, 244, 180) }, Run = function(s)
	s:Glow(s.Colors[2], 760, 0.6)
	s:Every(0.28, 4, function()
		s:Beam(r(0.15, 0.85), r(50, 130), s:Color(), 0.9, r(-14, 14))
	end)
	s:Every(0.04, 2, function()
		s:Emit({ X = r(0.05, 0.95), Y = -0.03, VY = r(0.25, 0.5), Life = 2, W = r(6, 11), H = r(4, 7), Color = s:Color(), Spin = r(-400, 400), Sway = 0.012 })
	end)
	s:OnPop(function()
		s:Beam(0.5, 420, s.Colors[3], 1.4)
		s:Ring(s.Colors[1], 1300, 1, 10)
	end)
end }

-- Something alive and acid boils over.
SCENES.Exotic = { Colors = { rgb(190, 255, 60), rgb(90, 210, 40), rgb(240, 255, 150) }, Run = function(s)
	s:Glow(s.Colors[2], 760, 0.55)
	s:Every(0.04, 2, function()
		s:Emit({ X = r(0.05, 0.95), Y = 1.05, VY = r(-0.75, -0.35), Life = r(1, 1.8), W = r(8, 34), Color = s:Color(), Round = true, Alpha = 0.35, Grow = 1.5, Sway = 0.02 })
	end)
	s:Every(0.4, 5, function()
		s:Ring(s.Colors[1], 560, 0.7, 5)
	end)
	s:OnPop(function()
		for _ = 1, 26 do
			s:Emit({ X = 0.5, Y = 0.5, VX = r(-0.6, 0.6), VY = r(-1, 0.1), Gravity = 1.4, Life = 1.2, W = r(12, 30), Color = s:Color(), Round = true, Grow = 0.3 })
		end
	end)
end }

-- Crimson cuts open the dark, embers rise.
SCENES.Mythic = { Colors = { rgb(255, 50, 80), rgb(255, 40, 170), rgb(255, 130, 90) }, Run = function(s)
	s:Glow(s.Colors[1], 820, 0.6)
	s:Every(0.34, 9, function()
		if s.Building then
			s:Slash(s:Color(), r(-60, 60), r(0.35, 0.62))
			SoundKit.Play("Swing", { Volume = 0.35 })
		end
	end)
	s:Every(0.03, 2, function()
		s:Emit({ X = r(0, 1), Y = 1.03, VX = r(-0.05, 0.05), VY = r(-0.7, -0.3), Life = r(1.1, 1.9), W = r(4, 9), Color = s:Color(), Spin = r(-200, 200), Sway = 0.015, Grow = 0.3 })
	end)
	s:OnPop(function()
		s:Slash(s.Colors[1], 38, 0.48)
		s:Slash(s.Colors[2], -38, 0.48)
		s:Ring(s.Colors[1], 1500, 1, 12)
	end)
end }

-- Heaven opens: pillars of light, halos and feathers.
SCENES.Divine = { Colors = { rgb(255, 250, 220), rgb(255, 222, 130), WHITE }, Run = function(s)
	s:Glow(s.Colors[2], 900, 0.7)
	s:Every(0.22, 4, function()
		s:Beam(r(0.05, 0.95), r(70, 190), s:Color(), 1.3)
	end)
	s:Every(0.55, 3, function()
		s:Ring(s.Colors[2], 520, 1, 5)
	end)
	s:Every(0.08, 2, function()
		s:Emit({ X = r(0.02, 0.98), Y = -0.04, VY = r(0.12, 0.24), Life = 3, W = r(5, 8), H = r(18, 30), Color = s.Colors[3], Round = true, Rotation = r(-60, 60), Spin = r(-70, 70), Sway = 0.04, Alpha = 0.15 })
	end)
	s:OnPop(function()
		s:Beam(0.5, 640, WHITE, 1.8)
		s:Ring(s.Colors[2], 1500, 1.2, 14)
	end)
end }

-- A flight through the stars.
SCENES.Celestial = { Colors = { rgb(120, 200, 255), rgb(255, 140, 240), rgb(230, 235, 255) }, Run = function(s)
	s:Band(0.3, rgb(80, 50, 190), 320, 0)
	s:Band(0.62, rgb(40, 110, 220), 260, 2)
	s:Band(0.48, rgb(200, 70, 200), 180, 4)
	s:Every(0.018, 5, function()
		local a, speed = r(0, math.pi * 2), r(0.6, 1.3)
		s:Emit({ X = 0.5 + math.cos(a) * 0.08, Y = 0.48 + math.sin(a) * 0.08, VX = math.cos(a) * speed * 0.7, VY = math.sin(a) * speed, Life = 0.75, W = r(24, 70), H = 3, Rotation = math.deg(math.atan2(math.sin(a) * speed * 0.6, math.cos(a) * speed * 0.7)), Color = s:Color(), Grow = 1.8 })
	end)
	s:Every(0.2, 1, function()
		s:Emit({ X = r(0, 1), Y = r(0, 1), Life = 1.4, W = r(12, 26), Color = s:Color(), Text = "★" })
	end)
	s:OnPop(function()
		s:Ring(s.Colors[1], 1500, 1.2, 10)
		s:Ring(s.Colors[2], 1100, 1.4, 6)
	end)
end }

-- An old seal turns and breaks in a cloud of dust.
SCENES.Relic = { Colors = { rgb(255, 160, 80), rgb(190, 90, 40), rgb(255, 214, 150) }, Run = function(s)
	s:Glow(s.Colors[2], 860, 0.6)
	s:Runes({ "◇", "△", "◈", "▽", "◇", "△", "◈", "▽", "◇", "△" }, 190, 34, s.Colors[1], 50)
	s:Runes({ "I", "V", "X", "I", "X", "V", "I", "I", "X", "V", "I", "V", "X", "X" }, 265, 26, s.Colors[3], -34)
	s:Every(0.04, 2, function()
		s:Emit({ X = -0.03, Y = r(0.1, 1), VX = r(0.4, 0.8), VY = r(-0.08, 0.02), Life = 1.7, W = r(3, 8), Color = s:Color(), Round = true, Sway = 0.01 })
	end)
	s:OnPop(function()
		for _ = 1, 24 do
			s:Emit({ X = 0.5, Y = 0.48, VX = r(-0.7, 0.7), VY = r(-0.9, 0.3), Gravity = 1.6, Life = 1.1, W = r(10, 26), Color = s:Color(), Spin = r(-500, 500) })
		end
	end)
end }

-- Northern lights over falling snow.
SCENES.Seasonal = { Colors = { rgb(120, 255, 230), rgb(90, 150, 255), rgb(255, 130, 200) }, Run = function(s)
	for i = 1, 3 do
		s:Band(0.12 + i * 0.17, s.Colors[i], 230, i * 2)
	end
	s:Every(0.05, 1.5, function()
		s:Emit({ X = r(0, 1), Y = -0.04, VY = r(0.16, 0.34), Life = 3, W = r(14, 30), Color = WHITE, Text = "❄", Spin = r(-80, 80), Sway = 0.03, Alpha = 0.2 })
	end)
	s:Every(0.5, 4, function()
		s:Ring(s:Color(), 640, 0.8, 4, s.Building)
	end)
	s:OnPop(function()
		for i, color in s.Colors do
			s:Ring(color, 900 + i * 250, 0.9 + i * 0.2, 8)
		end
	end)
end }

-- Shards of light climb and climb.
SCENES.Ascendant = { Colors = { rgb(255, 170, 240), rgb(160, 215, 255), WHITE }, Run = function(s)
	s:Glow(s.Colors[1], 920, 0.6)
	s:Every(0.025, 3, function()
		s:Emit({ X = r(0, 1), Y = 1.08, VY = r(-1.5, -0.7), Life = 1.5, W = r(4, 9), H = r(50, 150), Color = s:Color(), Alpha = 0.25, Round = true })
	end)
	s:Every(0.3, 6, function()
		s:Emit({ X = 0.5, Y = 0.95, VY = -0.8, Life = 0.9, W = 420, H = 6, Color = s:Color(), Round = true, Grow = 0.3 })
	end)
	s:OnPop(function()
		s:Beam(0.5, 520, s.Colors[1], 1.6)
		s:Beam(0.36, 160, s.Colors[2], 1.6, -10)
		s:Beam(0.64, 160, s.Colors[2], 1.6, 10)
		s:Ring(WHITE, 1500, 1.1, 12)
	end)
end }

-- Nobody was meant to see this: the picture breaks up.
SCENES.Secret = { Colors = { rgb(255, 30, 50), rgb(90, 6, 16), rgb(230, 230, 235) }, Run = function(s)
	s.Layer.BackgroundColor3 = Color3.new(0, 0, 0)
	Ui.tween(s.Layer, 0.4, { BackgroundTransparency = 0.15 })
	s:Glow(s.Colors[1], 600, 0.45)
	s:Every(0.05, 4, function()
		s:Emit({ X = r(0, 1), Y = r(0, 1), VX = r(-0.3, 0.3), Life = r(0.12, 0.3), W = r(60, 420), H = r(3, 26), Color = s:Color(), Alpha = 0.3 })
	end)
	s:Every(0.12, 5, function()
		s:Emit({ X = r(0.05, 0.95), Y = r(0.05, 0.95), Life = 0.5, W = r(18, 46), Color = s.Colors[1], Text = ({ "?", "///", "#", "=", "0x", "!" })[math.random(1, 6)] })
	end)
	s:OnPop(function()
		for i = 1, 5 do
			s:Slash(s.Colors[1], 0, i / 6)
		end
	end)
end }

-- The first forge wakes: green cells multiply in the dark.
SCENES.Primordial = { Colors = { rgb(60, 255, 140), rgb(255, 232, 100), rgb(14, 130, 70) }, Run = function(s)
	s:Glow(s.Colors[3], 980, 0.8)
	s:Every(0.22, 5, function()
		s:Ring(s:Color(), r(500, 900), 1.1, r(3, 9), s.Building)
	end)
	s:Every(0.03, 3, function(t)
		-- Two strands wind round each other, bottom to top.
		for side = 0, 1 do
			local y = 1 - (t * 0.7) % 1.1
			s:Emit({ X = 0.5 + 0.22 * math.sin(t * 5 + side * math.pi), Y = y, Life = 0.8, W = 18, Color = s.Colors[side + 1], Round = true, Grow = 0.2 })
		end
	end)
	s:Every(0.07, 2, function()
		gather(s, function(x, y)
			return { X = x, Y = y, Life = 1, W = r(8, 20), Color = s:Color(), Round = true, Grow = 0.2 }
		end)
	end)
	s:OnPop(function()
		for i = 1, 4 do
			s:Ring(s.Colors[i % 2 + 1], 500 + i * 320, 0.7 + i * 0.2, 14 - i * 2)
		end
	end)
end }

-- Spotlights and ticker tape: the only one there is.
SCENES.Exclusive = { Colors = { rgb(255, 120, 30), rgb(255, 220, 60), rgb(40, 170, 255) }, Run = function(s)
	s:Glow(s.Colors[1], 820, 0.6)
	s:Every(0.4, 3, function(t)
		s:Beam(0.25, 130, s.Colors[2], 0.9, 25 + 18 * math.sin(t * 2))
		s:Beam(0.75, 130, s.Colors[3], 0.9, -25 - 18 * math.sin(t * 2))
	end)
	s:Every(0.03, 2, function()
		s:Emit({ X = r(0, 1), Y = -0.03, VY = r(0.25, 0.5), Life = 2.2, W = r(7, 12), H = r(12, 20), Color = s:Color(), Spin = r(-500, 500), Sway = 0.025 })
	end)
	s:OnPop(function()
		for _ = 1, 30 do
			s:Emit({ X = 0.5, Y = 0.5, VX = r(-0.8, 0.8), VY = r(-1.2, -0.1), Gravity = 1.3, Life = 1.6, W = 10, H = 18, Color = s:Color(), Spin = r(-600, 600) })
		end
	end)
end }

local function sceneOf(rarity: string): Scene
	return SCENES[rarity] or SCENES.Common
end
RevealScenes.All = SCENES

function RevealScenes.Color(rarity: string): Color3
	return sceneOf(rarity).Colors[1]
end

function RevealScenes.Start(parent: GuiObject, rarity: string): any
	local scene = sceneOf(rarity)
	local s = newStage(parent, scene.Colors)
	if not Settings.Get("ReduceEffects") then
		scene.Run(s)
	end
	return s
end

-- Dark, then three slow flashes in the rarity's colours, each brighter: something rare is coming. Never more than
-- three flashes in a second. With "Reduce effects" on, one soft glow instead.
function RevealScenes.Teaser(parent: GuiObject, rarity: string, skipped: (() -> boolean)?)
	if Theme.GetRarity(rarity).Tier < TEASER_TIER then
		return
	end
	local colors = sceneOf(rarity).Colors
	local dark = Ui.make("Frame", { Name = "Teaser", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 15, Parent = parent })
	local light = Ui.make("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = dark })
	-- Bright along the middle, dark at the top and bottom.
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }), Parent = light })
	local function wait(seconds: number): boolean
		local untilTime = os.clock() + seconds
		while os.clock() < untilTime do
			if skipped and skipped() then
				return true
			end
			task.wait()
		end
		return false
	end
	SoundKit.Play("TeaserRise")
	if Settings.Get("ReduceEffects") then
		Ui.tween(dark, 0.3, { BackgroundTransparency = 0.2 })
		light.BackgroundColor3 = colors[1]
		Ui.tween(light, 0.8, { BackgroundTransparency = 0.6 })
		wait(1)
	else
		Ui.tween(dark, 0.25, { BackgroundTransparency = 0 })
		local stop = wait(0.45)
		for i = 1, 3 do
			if stop then
				break
			end
			SoundKit.Play("TeaserHit", { Pitch = 0.9 + i * 0.1 })
			light.BackgroundColor3 = colors[(i - 1) % #colors + 1]
			light.BackgroundTransparency = 0.6 - i * 0.17
			light.Size = UDim2.fromScale(1, 0.12 + i * 0.24)
			Ui.tween(light, 0.42, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 0.02) }, Enum.EasingStyle.Quint)
			stop = wait(0.62 - i * 0.05)
		end
	end
	Ui.tween(dark, 0.25, { BackgroundTransparency = 1 })
	Ui.tween(light, 0.25, { BackgroundTransparency = 1 })
	task.delay(0.3, dark.Destroy, dark)
end

return RevealScenes
