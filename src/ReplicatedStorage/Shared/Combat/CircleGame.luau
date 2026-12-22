--!strict
-- CircleGame
-- Owner: Person 2 (Combat). Client-only: the timing circles in your own fight (CombatConfig.Circles).
--
-- A ring closes on a small circle; clicking when they meet is a hit. Blue "2x" circles speed your robot up, green
-- "+20" ones give it energy. Mouse, touch, F on a keyboard or X on a gamepad (the last two take the circle whose
-- turn it is). This only judges the click and shows it: the server checks every hit and decides what it changes.
--
--   local circles = CircleGame.new(screenGui, { OnHit = function(kind, beat) end, Sound = function(name) end, Calm = false })
--   circles:Step(game, time, duration, speed)   every frame while a game is fought (time: its own clock)
--   circles:Clear()                             between games
--   CircleGame.Due(kind, beat)                  when a circle is due, in seconds of the game
--   CircleGame.Judge(kind, beat, time, speed)   "Early" | "Hit" | "Late"

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local C = CombatConfig.Circles
local WHITE = Color3.new(1, 1, 1)
local SIZE = 74
local RING_FROM = 2.7 -- how big the ring starts, in circles

local CircleGame = {}
CircleGame.__index = CircleGame

local KINDS = {}
for kind in C.Kinds do
	table.insert(KINDS, kind)
end
table.sort(KINDS)

function CircleGame.Due(kind: string, beat: number): number
	local cfg = C.Kinds[kind]
	return cfg.First + (beat - 1) * cfg.Every
end

function CircleGame.Judge(kind: string, beat: number, time: number, speed: number): string
	local off = time - CircleGame.Due(kind, beat)
	local window = C.Window * speed
	return if off < -window then "Early" elseif off > window then "Late" else "Hit"
end

local function round(parent: Instance)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
	return s
end

function CircleGame.new(gui: Instance, opts: any)
	local self = setmetatable({}, CircleGame)
	self._opts = opts
	self._live = {} :: { any }
	self._next = {} :: { [string]: number }
	self._game = 0
	self._time, self._speed = 0, 1
	local layer = Instance.new("Frame")
	layer.Name = "Circles"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = 4
	layer.Parent = gui
	self.Layer = layer
	self._keys = UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and (input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonX) then
			local first = nil
			for _, circle in self._live do
				if first == nil or circle.Due < first.Due then
					first = circle
				end
			end
			if first then
				self:_click(first)
			end
		end
	end)
	return self
end

-- Somewhere in the middle of the screen, never on top of another circle.
function CircleGame:_place(kind: string, beat: number): Vector2
	local rng = Random.new(self._game * 1000 + beat * 7 + (if kind == "Speed" then 0 else 500))
	local size = self.Layer.AbsoluteSize
	local best, bestGap = Vector2.new(0.5, 0.55), -1
	for _ = 1, 8 do
		local at = Vector2.new(rng:NextNumber(0.27, 0.73), rng:NextNumber(0.4, 0.76))
		local gap = math.huge
		for _, other in self._live do
			gap = math.min(gap, ((at - other.At) * size).Magnitude)
		end
		if gap > SIZE * 2 then
			return at
		elseif gap > bestGap then
			best, bestGap = at, gap
		end
	end
	return best
end

function CircleGame:_spawn(kind: string, beat: number)
	local cfg = C.Kinds[kind]
	local at = self:_place(kind, beat)
	local holder = Instance.new("Frame")
	holder.Name = kind
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(at.X, at.Y)
	holder.Size = UDim2.fromOffset(SIZE, SIZE)
	holder.BackgroundTransparency = 1
	holder.Parent = self.Layer
	local scale = Instance.new("UIScale")
	scale.Scale = if self._opts.Calm then 1 else 0.4
	scale.Parent = holder

	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(RING_FROM, RING_FROM)
	ring.BackgroundTransparency = 1
	ring.Parent = holder
	round(ring)
	local ringStroke = stroke(ring, cfg.Color:Lerp(WHITE, 0.35), 4)

	local button = Instance.new("TextButton")
	button.AutoButtonColor = false
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundColor3 = WHITE
	button.Text = ""
	button.ZIndex = 2
	button.Parent = holder
	round(button)
	local edge = stroke(button, WHITE, 3)
	local text = Instance.new("UIStroke") -- the words, over a bright ring or sign
	text.Color = cfg.Color:Lerp(Color3.new(0, 0, 0), 0.65)
	text.Thickness = 2
	-- The words are their own label: the fill's gradient would tint them.
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBlack
	label.Text = cfg.Text
	label.TextColor3 = WHITE
	label.TextSize = 27
	label.ZIndex = 3
	label.Parent = holder
	text.Parent = label
	local fill = Instance.new("UIGradient")
	fill.Color = ColorSequence.new(cfg.Color:Lerp(WHITE, 0.25), cfg.Color:Lerp(Color3.new(0, 0, 0), 0.45))
	fill.Rotation = 70
	fill.Parent = button

	local circle = { Kind = kind, Beat = beat, Due = CircleGame.Due(kind, beat), At = at, Holder = holder, Scale = scale, Ring = ring, RingStroke = ringStroke, Button = button, Label = label, Edge = edge, Text = text, Color = cfg.Color }
	button.InputBegan:Connect(function(input) -- when it goes down, not when it is let go
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self:_click(circle)
		end
	end)
	table.insert(self._live, circle)
	if not self._opts.Calm then
		TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

local function fade(circle: any, seconds: number)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(circle.Button, info, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(circle.Label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(circle.Edge, info, { Transparency = 1 }):Play()
	TweenService:Create(circle.Text, info, { Transparency = 1 }):Play()
	TweenService:Create(circle.RingStroke, info, { Transparency = 1 }):Play()
	task.delay(seconds + 0.05, function()
		circle.Holder:Destroy()
	end)
end

function CircleGame:_take(circle: any)
	local i = table.find(self._live, circle)
	if i then
		table.remove(self._live, i)
	end
	circle.Button.Active = false
end

function CircleGame:_miss(circle: any)
	self:_take(circle)
	circle.Button.BackgroundColor3 = Color3.fromRGB(150, 150, 160)
	circle.Label.TextTransparency = 0.4
	circle.RingStroke.Color = Color3.fromRGB(255, 90, 90)
	if not self._opts.Calm then
		TweenService:Create(circle.Scale, TweenInfo.new(0.3), { Scale = 0.7 }):Play()
	end
	fade(circle, 0.3)
end

-- The pop: the circle bursts outward and throws little dots.
function CircleGame:_pop(circle: any)
	self:_take(circle)
	circle.Ring.Size = UDim2.fromScale(1, 1)
	if self._opts.Calm then
		fade(circle, 0.45)
		return
	end
	circle.Scale.Scale = 1.15
	TweenService:Create(circle.Scale, TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.5 }):Play()
	TweenService:Create(circle.Ring, TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = UDim2.fromScale(2.2, 2.2) }):Play()
	for i = 1, 10 do
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromOffset(9, 9)
		dot.BackgroundColor3 = if i % 2 == 0 then WHITE else circle.Color
		dot.BorderSizePixel = 0
		dot.Parent = circle.Holder
		round(dot)
		local a = i / 10 * math.pi * 2
		TweenService:Create(dot, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Position = UDim2.fromScale(0.5 + 1.15 * math.cos(a), 0.5 + 1.15 * math.sin(a)), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 0.4,
		}):Play()
	end
	task.delay(0.12, fade, circle, 0.33)
end

function CircleGame:_click(circle: any)
	if table.find(self._live, circle) == nil then
		return
	end
	if CircleGame.Judge(circle.Kind, circle.Beat, self._time, self._speed) == "Hit" then
		self:_pop(circle)
		self._opts.Sound("Confirm")
		self._opts.OnHit(circle.Kind, circle.Beat)
	else
		self:_miss(circle)
	end
end

function CircleGame:Step(game: number, time: number, duration: number, speed: number)
	if game ~= self._game then
		self:Clear()
		self._game = game
		for _, kind in KINDS do
			-- Joining in the middle: only circles whose ring can still be seen closing.
			local beat = 1
			while CircleGame.Due(kind, beat) < time + C.Approach * speed * 0.6 do
				beat += 1
			end
			self._next[kind] = beat
		end
	end
	self._time, self._speed = time, speed
	local approach = C.Approach * speed
	for _, kind in KINDS do
		local beat = self._next[kind]
		local due = CircleGame.Due(kind, beat)
		if time >= due - approach then
			self._next[kind] = beat + 1
			if due + C.Window * speed + C.Lead < duration then -- one that can still change something
				self:_spawn(kind, beat)
			end
		end
	end
	for _, circle in table.clone(self._live) do
		local left = circle.Due - time
		if left < -C.Window * speed then
			self:_miss(circle)
		else
			local size = 1 + (RING_FROM - 1) * math.clamp(left / approach, 0, 1)
			circle.Ring.Size = UDim2.fromScale(size, size)
			-- White-hot while it counts.
			local now = math.abs(left) <= C.Window * speed
			circle.Edge.Thickness = if now then 5 else 3
			circle.RingStroke.Color = if now then WHITE else circle.Color:Lerp(WHITE, 0.35)
		end
	end
end

function CircleGame:Clear()
	for _, circle in self._live do
		circle.Holder:Destroy()
	end
	table.clear(self._live)
end

function CircleGame:Destroy()
	self._keys:Disconnect()
	self:Clear()
	self.Layer:Destroy()
end

return CircleGame