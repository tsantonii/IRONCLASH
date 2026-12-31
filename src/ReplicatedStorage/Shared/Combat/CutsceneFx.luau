--!strict
--[[
	CutsceneFx
	Owner: Person 3 (World, UI and Events). Client-only. Only for show.

	Props, lights and particles around the cosmetic knock-outs and victory scenes of Config.Cosmetics, and where
	the camera goes. The robots' motions are in CosmeticAnimations.

	  local scene = CutsceneFx.new(id, {
	      Parent = folder, Rig = the robot it is about, Shake = fn(0..1)?, Calm = true?  (Reduced Motion / few effects),
	      Sound = fn(name, volume)?, Grade = fn(color, seconds)?  (the arena takes on that colour for a while)
	  })                                nil when the id has no effects (classic, unknown)
	  scene:Step(dt)                    dt in fight time, so slow motion slows it too
	  scene:Camera() -> (angle, distance, height)?   where to look from: angle in degrees round the robot, 0 = its
	                                    front; distance and height in studs at the normal robot size
	  scene:Destroy()                   everything it made is in one folder

	  CutsceneFx.KoAnim(id?) / CutsceneFx.VictoryAnim(id?)   the RobotRig animation to play; classic when unknown
]]

local RobotRig = require(script.Parent.RobotRig) :: any

local CutsceneFx = {}
local Scene = {}
Scene.__index = Scene

local RNG = Random.new()
local GOLD, WHITE = Color3.fromRGB(255, 200, 60), Color3.new(1, 1, 1)
local PARTY = {
	Color3.fromRGB(255, 70, 90), Color3.fromRGB(255, 200, 50), Color3.fromRGB(70, 210, 120), Color3.fromRGB(70, 160, 255), Color3.fromRGB(200, 100, 255), Color3.fromRGB(255, 130, 40),
}
local SMOKE, SPARKLE, FIRE = "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/sparkles_main.dds", "rbxasset://textures/particles/fire_main.dds"

function CutsceneFx.KoAnim(id: any): string
	return if type(id) == "string" and RobotRig.Animations[id] and RobotRig.Animations[id].Down then id else "KO"
end

function CutsceneFx.VictoryAnim(id: any): string
	return if type(id) == "string" and string.sub(id, 1, 4) == "Win_" and RobotRig.Animations[id] then id else "Victory"
end

---------------------------------------------------------------- Toolkit

-- A prop. Positions are in robot units on the ground under the robot (-Z = its front), scaled with it.
function Scene:Part(shape: Enum.PartType, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size * self.K
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.CFrame = self:World(at)
	p.Parent = self.Folder
	return p
end

function Scene:World(at: CFrame): CFrame
	return self.Base * CFrame.new(at.Position * self.K) * at.Rotation
end

function Scene:At(t: number, fn: () -> ())
	table.insert(self._later, { At = t, Fn = fn })
end

-- fn(alpha 0..1, dt) from t for `seconds`.
function Scene:During(t: number, seconds: number, fn: (number, number) -> ())
	table.insert(self._during, { From = t, For = seconds, Fn = fn })
end

function Scene:Shake(amount: number)
	if self._shake then
		self._shake(amount)
	end
end

function Scene:Sound(name: string, volume: number?)
	if self._sound then
		self._sound(name, volume or 1)
	end
end

function Scene:Grade(color: Color3, seconds: number)
	if self._grade and not self.Calm then
		self._grade(color, seconds)
	end
end

-- A burst or a stream of particles at a point.
function Scene:Emitter(at: CFrame, o: any): ParticleEmitter
	local holder = self:Part(Enum.PartType.Block, Vector3.one * 0.1, at, WHITE, nil, 1)
	local e = Instance.new("ParticleEmitter")
	e.Texture = o.Texture or SPARKLE
	e.Color = ColorSequence.new(o.Color or WHITE, o.Color2 or o.Color or WHITE)
	e.LightEmission = o.Glow or 0
	e.Lifetime = NumberRange.new(o.Life * 0.6, o.Life)
	e.Speed = NumberRange.new((o.Speed or 0) * 0.5 * self.K, (o.Speed or 0) * self.K)
	e.SpreadAngle = Vector2.new(o.Spread or 180, o.Spread or 180)
	e.Acceleration = Vector3.new(0, o.Lift or 0, 0) * self.K
	e.Drag = o.Drag or 0
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-120, 120)
	local size = (o.Size or 0.5) * self.K
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * (o.Start or 1)), NumberSequenceKeypoint.new(1, size * (o.End or 0)) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, o.Clear or 0), NumberSequenceKeypoint.new(0.7, o.Clear or 0), NumberSequenceKeypoint.new(1, 1) })
	e.Rate = 0
	e.EmissionDirection = o.Direction or Enum.NormalId.Top
	e.Parent = holder
	if o.Follow then
		table.insert(self._follow, { Part = holder, Joint = o.Follow, Offset = o.Offset or CFrame.identity })
	end
	return e
end

function Scene:Burst(at: CFrame, count: number, o: any)
	local e = self:Emitter(at, o)
	task.defer(function() -- a new emitter emits from its second frame on
		if e.Parent then
			e:Emit(if self.Calm then math.ceil(count / 3) else count)
		end
	end)
end

function Scene:Stream(at: CFrame, from: number, seconds: number, rate: number, o: any)
	local e = self:Emitter(at, o)
	self:At(from, function()
		e.Rate = if self.Calm then rate / 3 else rate
	end)
	self:At(from + seconds, function()
		e.Rate = 0
	end)
end

-- Little solid things thrown up that fall and bounce: coins, confetti, petals.
function Scene:Toss(from: Vector3, count: number, make: (number) -> Part, o: any)
	if self.Calm then
		count = math.ceil(count / 3)
	end
	for i = 1, count do
		local p = make(i)
		local a = RNG:NextNumber(0, 2 * math.pi)
		local out = RNG:NextNumber(0.2, 1) * o.Out
		table.insert(self._tossed, {
			Part = p, At = from + (o.Around or Vector3.zero) * RNG:NextNumber(-1, 1),
			V = Vector3.new(math.cos(a) * out, RNG:NextNumber(0.6, 1) * o.Up, math.sin(a) * out),
			Fall = o.Fall, Drag = o.Drag or 0, Spin = Vector3.new(RNG:NextNumber(-8, 8), RNG:NextNumber(-8, 8), RNG:NextNumber(-8, 8)) * (o.Spin or 1), Turn = CFrame.Angles(a, a, 0), Bounce = o.Bounce or 0,
		})
	end
end

function Scene:Confetti(from: Vector3, count: number, up: number, out: number)
	self:Toss(from, count, function(i)
		return self:Part(Enum.PartType.Block, Vector3.new(0.22, 0.03, 0.14), CFrame.new(from), PARTY[i % #PARTY + 1])
	end, { Up = up, Out = out, Fall = 5.5, Drag = 1.3 })
end

function Scene:Ring(at: Vector3, color: Color3, t: number, seconds: number, size: number)
	local ring = self:Part(Enum.PartType.Cylinder, Vector3.new(0.12, 0.2, 0.2), CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Neon, 1)
	self:During(t, seconds, function(a)
		local s = (0.3 + size * (1 - (1 - a) ^ 2)) * self.K
		ring.Size = Vector3.new(0.12 * self.K, s, s)
		ring.Transparency = 0.15 + 0.85 * a
	end)
end

function Scene:Light(at: Vector3, color: Color3, brightness: number, range: number): PointLight
	local holder = self:Part(Enum.PartType.Block, Vector3.one * 0.1, CFrame.new(at), WHITE, nil, 1)
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, brightness, math.min(range * self.K, 60), false
	light.Parent = holder
	return light
end

-- A beam of light from above that lands on `at`.
function Scene:Spot(at: Vector3, color: Color3, from: Vector3, width: number): Part
	local length = (from - at).Magnitude
	local cone = self:Part(Enum.PartType.Cylinder, Vector3.new(length, width, width), CFrame.lookAt((from + at) / 2, at) * CFrame.Angles(0, math.pi / 2, 0), color, Enum.Material.Neon, 0.955)
	return cone
end

-- A jagged bolt between two points; gone after a moment.
function Scene:Bolt(from: Vector3, to: Vector3, color: Color3, width: number, t: number, seconds: number)
	self:At(t, function()
		local last = from
		local parts = {}
		local n = 6
		for i = 1, n do
			local p = from:Lerp(to, i / n)
			if i < n then
				p += Vector3.new(RNG:NextNumber(-1, 1), RNG:NextNumber(-0.4, 0.4), RNG:NextNumber(-1, 1)) * (to - from).Magnitude * 0.07
			end
			table.insert(parts, self:Part(Enum.PartType.Block, Vector3.new(width, width, (p - last).Magnitude + width), CFrame.lookAt((last + p) / 2, p), color, Enum.Material.Neon))
			last = p
		end
		self:During(self._t, seconds, function(a)
			for _, p in parts do
				p.Transparency = a
			end
		end)
	end)
end

function Scene:Word(text: string, at: Vector3, color: Color3, t: number, seconds: number, size: number, rise: number?)
	self:At(t, function()
		local holder = self:Part(Enum.PartType.Block, Vector3.one * 0.1, CFrame.new(at), WHITE, nil, 1)
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(size * self.K * #text * 0.62, size * self.K)
		gui.LightInfluence = 0
		gui.Parent = holder
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.LuckiestGuy
		label.Text = text
		label.TextScaled = true
		label.TextColor3 = color
		label.TextStrokeTransparency = 0
		label.Parent = gui
		self:During(self._t, seconds, function(a)
			holder.CFrame = self:World(CFrame.new(at + Vector3.new(math.sin(a * 6) * 0.2, a * (rise or 1), 0)))
			label.TextTransparency = math.clamp((a - 0.7) / 0.3, 0, 1)
			label.TextStrokeTransparency = label.TextTransparency
		end)
	end)
end

---------------------------------------------------------------- Knock-outs. Pose times: CosmeticAnimations.

local SCENES: { [string]: (any) -> () } = {}
local CAMERA: { [string]: { any } } = {} -- { { seconds, angle, distance, height } }

local function dust(s: any, t: number, at: Vector3, count: number)
	s:At(t, function()
		s:Burst(CFrame.new(at), count, { Texture = SMOKE, Color = Color3.fromRGB(205, 195, 180), Life = 1, Speed = 9, Drag = 4, Size = 1.6, Start = 0.5, End = 1.6, Clear = 0.45, Spread = 85 })
	end)
end

function SCENES.KO_Timber(s)
	s:Word("TIMBER!", Vector3.new(0, 6.6, 0), Color3.fromRGB(120, 200, 80), 0.25, 1.3, 1.1)
	dust(s, 1.05, Vector3.new(0, 0.2, 4), 26)
	s:At(1.05, function()
		s:Shake(0.9)
		s:Toss(Vector3.new(0, 0.3, 4), 14, function(i)
			return s:Part(Enum.PartType.Block, Vector3.new(0.4, 0.05, 0.22), CFrame.new(0, 0.3, 4), if i % 3 == 0 then Color3.fromRGB(200, 130, 50) else Color3.fromRGB(90, 160, 70), Enum.Material.Grass)
		end, { Up = 9, Out = 6, Fall = 8, Drag = 1 })
	end)
	s:Ring(Vector3.new(0, 0.15, 3.5), Color3.fromRGB(230, 220, 200), 1.05, 0.5, 9)
end

function SCENES.KO_FaceFirst(s)
	dust(s, 1.2, Vector3.new(0, 0.2, -3), 18)
	s:At(1.2, function()
		s:Shake(0.7)
	end)
	for i = 0, 4 do
		s:Word(if i % 2 == 0 then "Z" else "z", Vector3.new(0.5 + i * 0.15, 2, -3.6), Color3.fromRGB(130, 190, 255), 1.5 + i * 0.55, 1.6, 0.8 + (i % 3) * 0.3, 3)
	end
end

function SCENES.KO_Corkscrew(s)
	s:Stream(CFrame.new(0, 3, 0), 0.1, 1, 90, { Color = Color3.fromRGB(255, 220, 120), Color2 = Color3.fromRGB(255, 120, 40), Glow = 1, Life = 0.5, Speed = 14, Size = 0.4, Drag = 3, Follow = "Torso" })
	for i = 1, 5 do
		s:Ring(Vector3.new(0, 0.6 + i * 0.9, 0.3), Color3.fromRGB(225, 235, 255), 0.08 + i * 0.16, 0.45, 5 + i * 0.6)
	end
	dust(s, 1.35, Vector3.new(0, 0.2, 2), 18)
	s:At(1.35, function()
		s:Shake(0.7)
	end)
end

function SCENES.KO_ShortCircuit(s)
	local blue = Color3.fromRGB(110, 210, 255)
	for i = 0, 11 do
		local a, b = RNG:NextNumber(0, 6.28), RNG:NextNumber(0, 6.28)
		s:Bolt(Vector3.new(math.cos(a) * 2.2, RNG:NextNumber(1, 5.5), math.sin(a) * 2.2), Vector3.new(math.cos(b) * 1.8, RNG:NextNumber(1, 5.5), math.sin(b) * 1.8), if i % 3 == 0 then WHITE else blue, 0.09, 0.08 + i * 0.085, 0.14)
	end
	s:Stream(CFrame.new(0, 3.4, 0), 0.1, 0.95, 70, { Color = WHITE, Color2 = blue, Glow = 1, Life = 0.35, Speed = 20, Size = 0.35, Drag = 4, Follow = "Torso" })
	local light = s:Light(Vector3.new(0, 4, -1.5), blue, 0, 14)
	s:During(0.05, 1.05, function()
		light.Brightness = if RNG:NextNumber() < 0.5 then 6 else 0.5
	end)
	s:At(1.12, function()
		light.Brightness = 0
	end)
	s:Stream(CFrame.new(0, 4.6, 0), 1.1, 2.2, 14, { Texture = SMOKE, Color = Color3.fromRGB(70, 70, 80), Life = 1.6, Speed = 3, Size = 1.4, Start = 0.4, End = 1.4, Clear = 0.35, Spread = 20, Lift = 2, Follow = "Head" })
end

function SCENES.KO_BlastOff(s)
	s:Stream(CFrame.new(0, 1, 0), 0.15, 0.6, 140, { Texture = FIRE, Color = Color3.fromRGB(255, 220, 90), Color2 = Color3.fromRGB(255, 80, 20), Glow = 1, Life = 0.45, Speed = 10, Size = 1.6, End = 0.2, Spread = 14, Direction = Enum.NormalId.Bottom, Follow = "Hips" })
	s:Stream(CFrame.new(0, 1, 0), 0.15, 0.9, 40, { Texture = SMOKE, Color = Color3.fromRGB(230, 230, 235), Life = 1.1, Speed = 3, Size = 1.6, Start = 0.5, End = 1.6, Clear = 0.4, Follow = "Hips" })
	dust(s, 0.15, Vector3.new(0, 0.2, 0), 24)
	dust(s, 1.25, Vector3.new(0, 0.2, 3), 34)
	s:Ring(Vector3.new(0, 0.15, 3), Color3.fromRGB(255, 200, 120), 1.25, 0.55, 14)
	s:At(1.25, function()
		s:Shake(1)
		for i = 1, 9 do -- the canvas cracks
			local a = i / 9 * 2 * math.pi
			s:Part(Enum.PartType.Block, Vector3.new(0.14, 0.03, 1.1 + (i % 3) * 0.6), CFrame.new(math.cos(a) * 2.3, 0.05, 3.2 + math.sin(a) * 2.3) * CFrame.Angles(0, -a + math.pi / 2, 0), Color3.fromRGB(45, 42, 48))
		end
	end)
end

function SCENES.KO_Meltdown(s)
	local hot = Color3.fromRGB(255, 110, 20)
	local light = s:Light(Vector3.new(0, 2.5, -1), hot, 0, 16)
	s:During(0, 1.6, function(a)
		light.Brightness = 7 * math.sin(math.pi * math.min(1, a * 1.1))
		s.Rig:SetGlow(Color3.fromRGB(80, 220, 255):Lerp(hot, math.min(1, a * 3)))
	end)
	local pool = s:Part(Enum.PartType.Cylinder, Vector3.new(0.06, 0.2, 0.2), CFrame.new(0, 0.07, 0) * CFrame.Angles(0, 0, math.pi / 2), hot, Enum.Material.Neon)
	s:During(0.5, 1.6, function(a)
		local w = (0.4 + 5.4 * math.sqrt(a)) * s.K
		pool.Size = Vector3.new(0.06 * s.K, w, w)
	end)
	s:During(2.2, 2.5, function(a)
		pool.Color = hot:Lerp(Color3.fromRGB(60, 40, 40), a)
	end)
	s:Stream(CFrame.new(0, 2, 0), 0.2, 1.6, 60, { Color = Color3.fromRGB(255, 220, 90), Color2 = hot, Glow = 1, Life = 0.9, Speed = 6, Size = 0.5, Lift = -9, Follow = "Torso" })
	s:Stream(CFrame.new(0, 2.4, 0), 0.7, 3, 22, { Texture = SMOKE, Color = Color3.fromRGB(60, 58, 62), Life = 1.8, Speed = 4, Size = 2, Start = 0.4, End = 1.4, Clear = 0.35, Spread = 25, Lift = 3 })
end

local function petals(s: any, t: number, seconds: number, rate: number)
	local acc = 0
	s:During(t, seconds, function(_, dt)
		acc += dt * rate * (if s.Calm then 0.35 else 1)
		while acc >= 1 do
			acc -= 1
			local from = Vector3.new(RNG:NextNumber(-3.6, 3.6), RNG:NextNumber(6.4, 7.6), RNG:NextNumber(-3, 3))
			s:Toss(from, 1, function()
				return s:Part(Enum.PartType.Ball, Vector3.new(0.3, 0.3, 0.3), CFrame.new(from), if RNG:NextNumber() < 0.75 then Color3.fromRGB(215, 30, 60) else Color3.fromRGB(255, 150, 170))
			end, { Up = 0.2, Out = 1.2, Fall = 3, Drag = 1.6, Spin = 0.6 })
		end
	end)
end

function SCENES.KO_LastBow(s)
	local cone = s:Spot(Vector3.new(0, 0, 0), Color3.fromRGB(255, 225, 190), Vector3.new(0, 15, -1), 5)
	s:During(0, 0.4, function(a)
		cone.Transparency = 1 - 0.05 * a
	end)
	petals(s, 0.2, 2.4, 22)
	dust(s, 1.7, Vector3.new(0, 0.2, 0), 10)
end

function SCENES.KO_Confetti(s)
	s:At(0.42, function()
		s:Shake(0.8)
		s:Confetti(Vector3.new(0, 3.4, 0), 90, 15, 11)
		s:Burst(CFrame.new(0, 3.5, 0), 40, { Color = GOLD, Glow = 1, Life = 0.6, Speed = 26, Drag = 4, Size = 0.6 })
	end)
	for i, c in PARTY do
		s:Ring(Vector3.new(0, 1 + i * 0.7, 0), c, 0.4 + i * 0.04, 0.5, 9)
	end
	for i, side in { -1, 1 } do
		s:At(0.7 + i * 0.12, function()
			s:Confetti(Vector3.new(side * 4, 0.4, -1), 34, 17, 4)
		end)
	end
end

function SCENES.KO_BlackHole(s)
	local at = Vector3.new(0, 7.6, 0)
	local hole = s:Part(Enum.PartType.Ball, Vector3.one * 0.2, CFrame.new(at), Color3.new(0, 0, 0), Enum.Material.Neon)
	local rings = {}
	for i = 1, 4 do
		rings[i] = s:Part(Enum.PartType.Cylinder, Vector3.new(0.05, 0.2, 0.2), CFrame.new(at), ({ Color3.fromRGB(170, 70, 255), Color3.fromRGB(255, 110, 220), Color3.fromRGB(90, 70, 255), Color3.fromRGB(230, 200, 255) })[i], Enum.Material.Neon, 0.35 + i * 0.1)
	end
	s:During(0.05, 1.25, function(a)
		local grow = math.min(1, a * 3) * (1 + 0.08 * math.sin(a * 60))
		hole.Size = Vector3.one * 2.4 * grow * s.K
		for i, ring in rings do
			local w = (2.8 + i * 0.75) * grow * s.K
			ring.Size = Vector3.new(0.05 * s.K, w, w)
			ring.CFrame = s:World(CFrame.new(at) * CFrame.Angles(0.35, a * (9 + i), 0) * CFrame.Angles(0, 0, math.pi / 2 + 0.12 * i))
		end
	end)
	s:Stream(CFrame.new(at), 0.1, 1.1, 90, { Color = Color3.fromRGB(230, 190, 255), Color2 = Color3.fromRGB(110, 40, 255), Glow = 1, Life = 0.55, Speed = 12, Drag = 5, Size = 0.4 })
	s:At(1.3, function()
		hole.Transparency = 1
		for _, ring in rings do
			ring.Transparency = 1
		end
		s:Burst(CFrame.new(at), 60, { Color = WHITE, Color2 = Color3.fromRGB(160, 80, 255), Glow = 1, Life = 0.7, Speed = 34, Drag = 3, Size = 0.7 })
		s:Shake(0.6)
	end)
	s:Ring(at, Color3.fromRGB(190, 110, 255), 1.3, 0.5, 13)
	dust(s, 1.45, Vector3.new(0, 0.2, 3), 24)
	s:At(1.45, function()
		s:Shake(1)
	end)
end

function SCENES.KO_Meteor(s)
	local rock = s:Part(Enum.PartType.Ball, Vector3.one * 3.2, CFrame.new(6, 40, 14), Color3.fromRGB(70, 50, 45), Enum.Material.CrackedLava)
	local fire = s:Emitter(CFrame.new(0, 40, 0), { Texture = FIRE, Color = Color3.fromRGB(255, 220, 90), Color2 = Color3.fromRGB(255, 70, 10), Glow = 1, Life = 0.6, Speed = 5, Size = 3.4, End = 0.3 })
	fire.Rate = if s.Calm then 40 else 130
	local light = s:Light(Vector3.new(0, 20, 6), Color3.fromRGB(255, 140, 40), 5, 30)
	s:During(0, 0.76, function(a)
		local at = Vector3.new(7, 34, 16):Lerp(Vector3.new(0, 1.2, 1.2), a * a)
		rock.CFrame = s:World(CFrame.new(at) * CFrame.Angles(a * 7, a * 4, 0))
		;(fire.Parent :: Part).CFrame = s:World(CFrame.new(at))
		;(light.Parent :: Part).CFrame = s:World(CFrame.new(at + Vector3.new(0, 3, 0)))
	end)
	s:At(0.77, function()
		rock.Transparency = 1
		fire.Rate = 0
		light.Brightness = 12
		s:Shake(1)
		s:Burst(CFrame.new(0, 1, 1), 70, { Texture = FIRE, Color = Color3.fromRGB(255, 220, 90), Color2 = Color3.fromRGB(255, 70, 10), Glow = 1, Life = 0.7, Speed = 26, Drag = 4, Size = 2.4 })
		s:Toss(Vector3.new(0, 1, 1), 18, function(i)
			return s:Part(Enum.PartType.Block, Vector3.one * RNG:NextNumber(0.25, 0.8), CFrame.new(0, 1, 1), Color3.fromRGB(80, 60, 55), if i % 3 == 0 then Enum.Material.CrackedLava else Enum.Material.Slate)
		end, { Up = 13, Out = 9, Fall = 22, Bounce = 0.3 })
		local scorch = s:Part(Enum.PartType.Cylinder, Vector3.new(0.05, 7.5, 7.5), CFrame.new(0, 0.05, 1.6) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(38, 32, 32), Enum.Material.Slate)
		scorch.Name = "Scorch"
	end)
	s:During(0.8, 0.8, function(a)
		light.Brightness = 12 * (1 - a)
	end)
	s:Ring(Vector3.new(0, 0.3, 1.2), Color3.fromRGB(255, 150, 50), 0.77, 0.6, 20)
	s:Ring(Vector3.new(0, 0.8, 1.2), WHITE, 0.77, 0.4, 12)
	dust(s, 0.8, Vector3.new(0, 0.4, 1.5), 40)
	s:Stream(CFrame.new(0, 0.4, 1.6), 1, 3, 18, { Texture = SMOKE, Color = Color3.fromRGB(70, 66, 66), Life = 1.8, Speed = 4, Size = 2.2, Start = 0.5, End = 1.4, Clear = 0.4, Spread = 30, Lift = 3 })
end

function SCENES.KO_GoldRush(s)
	local function coins(t: number, count: number, from: Vector3, up: number)
		s:At(t, function()
			s:Toss(from, count, function()
				return s:Part(Enum.PartType.Cylinder, Vector3.new(0.12, 0.55, 0.55), CFrame.new(from), GOLD, Enum.Material.Metal)
			end, { Up = up, Out = 7, Fall = 20, Bounce = 0.45 })
			s:Burst(CFrame.new(from), 26, { Color = Color3.fromRGB(255, 240, 160), Color2 = GOLD, Glow = 1, Life = 0.7, Speed = 18, Drag = 3, Size = 0.6 })
		end)
	end
	coins(0.05, 16, Vector3.new(0, 4, 0), 12)
	coins(0.4, 18, Vector3.new(0, 4, 0), 14)
	coins(0.8, 18, Vector3.new(0, 3, 0), 15)
	coins(1.3, 30, Vector3.new(0, 0.6, 2), 16)
	s:Ring(Vector3.new(0, 0.2, 2), GOLD, 1.3, 0.6, 13)
	s:At(1.3, function()
		s:Shake(0.8)
	end)
	local light = s:Light(Vector3.new(0, 4, -2), GOLD, 3, 18)
	s:During(1.4, 2, function(a)
		light.Brightness = 3 * (1 - a)
	end)
end

---------------------------------------------------------------- Victory scenes

CAMERA.Default = { { 0, 28, 14, 2 }, { 5, -22, 11.5, 1 } }

function SCENES.Win_Champion(s)
	s:Spot(Vector3.new(0, 0, 0), Color3.fromRGB(255, 240, 200), Vector3.new(-3, 18, -3), 5)
	s:Spot(Vector3.new(0, 0, 0), Color3.fromRGB(255, 240, 200), Vector3.new(4, 18, -2), 5)
	for i, side in { -1, 1 } do
		s:At(0.3 * i, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 40, 16, 4)
		end)
		s:At(3 + 0.2 * i, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 30, 16, 4)
		end)
	end
end
CAMERA.Win_Champion = { { 0, 35, 15, 0.5 }, { 2.6, 5, 12, -0.5 }, { 5, -25, 11, 1.5 } }

function SCENES.Win_FlexShow(s)
	-- Photographers: flashes from all round.
	for i = 1, if s.Calm then 0 else 22 do
		local a = math.rad(RNG:NextNumber(-80, 80))
		local at = Vector3.new(math.sin(a) * 9, RNG:NextNumber(0.6, 3), -math.cos(a) * 9)
		local t = 0.2 + i * 0.21
		s:At(t, function()
			local star = s:Part(Enum.PartType.Ball, Vector3.one * 0.5, CFrame.new(at), WHITE, Enum.Material.Neon)
			local light = s:Light(at, WHITE, 1.6, 9)
			s:During(s._t, 0.16, function(k)
				star.Transparency = k
				star.Size = Vector3.one * (0.5 + 0.7 * k) * s.K
				light.Brightness = 1.6 * (1 - k)
			end)
		end)
	end
	local carpet = s:Part(Enum.PartType.Block, Vector3.new(3.6, 0.06, 0.2), CFrame.new(0, 0.05, 0), Color3.fromRGB(170, 20, 40), Enum.Material.Fabric)
	s:During(0, 0.5, function(a)
		carpet.Size = Vector3.new(3.6, 0.06, 0.2 + 9 * a) * s.K
		carpet.CFrame = s:World(CFrame.new(0, 0.05, 2 - 4.5 * a))
	end)
	for _, side in { -1, 1 } do
		for i = 0, 2 do
			local post = CFrame.new(side * 2.4, 0.9, 1 - i * 3)
			s:Part(Enum.PartType.Cylinder, Vector3.new(1.8, 0.18, 0.18), post * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.Metal)
			s:Part(Enum.PartType.Ball, Vector3.one * 0.34, post * CFrame.new(0, 0.95, 0), GOLD, Enum.Material.Metal)
			if i < 2 then
				s:Part(Enum.PartType.Block, Vector3.new(0.12, 0.12, 2.9), CFrame.new(side * 2.4, 1.45, -0.5 - i * 3), Color3.fromRGB(150, 20, 40), Enum.Material.Fabric)
			end
		end
	end
end
CAMERA.Win_FlexShow = { { 0, 0, 14, 1 }, { 1.4, -30, 11, 0 }, { 2.3, 30, 11, 0 }, { 3.3, 0, 10, -0.5 }, { 5, 14, 12, 1 } }

function SCENES.Win_Fireworks(s)
	local night = { { -7, 11, 6 }, { 6, 13, 7 }, { 0, 15, 9 }, { -9, 14, 4 }, { 8, 10, 5 }, { -3, 12, 8 }, { 4, 16, 8 }, { 0, 13, 7 }, { -6, 15, 7 }, { 6, 15, 6 } }
	for i, p in night do
		local at = Vector3.new(p[1], p[2], p[3])
		local t = 0.2 + i * 0.42
		local c = PARTY[i % #PARTY + 1]
		local shell = s:Part(Enum.PartType.Ball, Vector3.one * 0.3, CFrame.new(at.X * 0.6, 0, at.Z), WHITE, Enum.Material.Neon, 1)
		s:During(t - 0.45, 0.45, function(a)
			shell.Transparency = 0
			shell.CFrame = s:World(CFrame.new(Vector3.new(at.X * 0.6, 0, at.Z):Lerp(at, 1 - (1 - a) ^ 2)))
		end)
		s:At(t, function()
			shell.Transparency = 1
			s:Burst(CFrame.new(at), 70, { Color = WHITE, Color2 = c, Glow = 1, Life = 1.3, Speed = 20, Drag = 2.4, Size = 0.75, Lift = -3 })
			s:Burst(CFrame.new(at), 24, { Color = c, Glow = 1, Life = 0.9, Speed = 9, Drag = 1.5, Size = 1.1, Lift = -3 })
			local light = s:Light(at + Vector3.new(0, -3, -3), c, 4, 30)
			s:During(s._t, 0.6, function(a)
				light.Brightness = 4 * (1 - a)
			end)
		end)
	end
end
CAMERA.Win_Fireworks = { { 0, 20, 15, -1.5 }, { 3, -12, 18, -2.5 }, { 5, -20, 16, -2 } }

function SCENES.Win_Disco(s)
	local tiles = {}
	for x = -3, 3 do
		for z = -3, 3 do
			table.insert(tiles, s:Part(Enum.PartType.Block, Vector3.new(1.42, 0.08, 1.42), CFrame.new(x * 1.5, 0.05, z * 1.5), PARTY[(x + z * 2) % #PARTY + 1], Enum.Material.Neon, 0.25))
		end
	end
	local ball = s:Part(Enum.PartType.Ball, Vector3.one * 2, CFrame.new(0, 14, 0), Color3.fromRGB(235, 240, 255), Enum.Material.DiamondPlate)
	ball.Reflectance = 0.4
	local cord = s:Part(Enum.PartType.Block, Vector3.new(0.08, 6, 0.08), CFrame.new(0, 17, 0), Color3.fromRGB(60, 60, 70))
	local beams = {}
	for i = 1, 6 do
		beams[i] = s:Part(Enum.PartType.Block, Vector3.new(0.16, 0.16, 12), CFrame.new(0, 9, 0), PARTY[i], Enum.Material.Neon, 0.55)
	end
	local light = s:Light(Vector3.new(0, 6, -3), PARTY[1], 3, 26)
	local beat = -1
	s:During(0, 60, function(_, _dt)
		local t = s._t
		local y = 8.4 + 6 * (1 - math.min(1, t / 0.6)) ^ 2
		ball.CFrame = s:World(CFrame.new(0, y, 0) * CFrame.Angles(0, t * 2.4, 0))
		cord.CFrame = s:World(CFrame.new(0, y + 4, 0))
		for i, beam in beams do
			beam.CFrame = s:World(CFrame.new(0, y, 0) * CFrame.Angles(0, t * 1.1 + i * math.pi / 3, 0) * CFrame.Angles(-0.85 - 0.2 * math.sin(t * 2 + i), 0, 0) * CFrame.new(0, 0, -6.5))
		end
		local now = math.floor(t / 0.4)
		if now ~= beat then
			beat = now
			for i, tile in tiles do
				tile.Color = PARTY[(i * 7 + now * 5) % #PARTY + 1]
			end
			light.Color = PARTY[now % #PARTY + 1]
		end
	end)
end
CAMERA.Win_Disco = { { 0, 40, 17, 3 }, { 2.5, 0, 14, 1 }, { 5, -40, 16, 2.5 } }

function SCENES.Win_TitleBelt(s)
	-- Held by both hands from 1.6 on.
	local belt = { { Vector3.new(2.6, 0.8, 0.16), Vector3.zero, Color3.fromRGB(110, 20, 30), Enum.Material.Leather } }
	local pieces = {}
	table.insert(belt, { Vector3.new(1.3, 1.2, 0.22), Vector3.new(0, 0, -0.06), GOLD, Enum.Material.Metal })
	table.insert(belt, { Vector3.new(0.6, 0.6, 0.3), Vector3.new(0, 0, -0.1), Color3.fromRGB(255, 90, 60), Enum.Material.Neon })
	for _, x in { -1, 1 } do
		table.insert(belt, { Vector3.new(0.5, 0.65, 0.22), Vector3.new(x, 0, -0.05), GOLD, Enum.Material.Metal })
	end
	for i, b in belt do
		pieces[i] = s:Part(Enum.PartType.Block, b[1], CFrame.new(0, 20, 0), b[3], b[4])
	end
	local glow = s:Emitter(CFrame.new(0, 14, 0), { Color = Color3.fromRGB(255, 245, 180), Color2 = GOLD, Glow = 1, Life = 0.9, Speed = 4, Size = 0.5 })
	glow.Rate = if s.Calm then 8 else 30
	local cone = s:Spot(Vector3.zero, Color3.fromRGB(255, 225, 140), Vector3.new(0, 20, 0), 4.6)
	s:During(0, 60, function()
		local t = s._t
		local hands = nil
		local l, r = s.Rig._world.ForearmL, s.Rig._world.ForearmR
		if l and r then
			hands = ((l * CFrame.new(0, -1.1 * s.Rig.Scale, 0)).Position + (r * CFrame.new(0, -1.1 * s.Rig.Scale, 0)).Position) / 2
		end
		local drop = s:World(CFrame.new(0, 7 + 9 * (1 - math.min(1, t / 1.3)) ^ 2, -0.8) * CFrame.Angles(0, t * 3 * math.max(0, 1 - t / 1.3), 0))
		local at = drop
		if hands then
			local held = CFrame.new(hands) * s.Base.Rotation * CFrame.new(0, 0.2 * s.K, 0)
			at = drop:Lerp(held, math.clamp((t - 1.2) / 0.5, 0, 1))
		end
		for i, b in belt do
			pieces[i].CFrame = at * CFrame.new(b[2] * s.K)
		end
		;(glow.Parent :: Part).CFrame = at
	end)
	s:At(2.1, function()
		s:Shake(0.3)
		s:Confetti(Vector3.new(0, 6, 0), 50, 9, 9)
	end)
end
CAMERA.Win_TitleBelt = { { 0, 16, 15, -1.5 }, { 1.6, 0, 13, -1.5 }, { 2.3, -10, 10, -1 }, { 5, 22, 13, -1.5 } }

function SCENES.Win_Thunder(s)
	local blue = Color3.fromRGB(150, 200, 255)
	local light = s:Light(Vector3.new(0, 9, -3), blue, 0, 36)
	local cloud = {}
	for i = 1, 9 do
		cloud[i] = s:Part(Enum.PartType.Ball, Vector3.new(6, 6, 6) * RNG:NextNumber(0.7, 1.1), CFrame.new(RNG:NextNumber(-7, 7), 17, RNG:NextNumber(-4, 7)), Color3.fromRGB(52, 54, 68), Enum.Material.Sandstone, 1)
	end
	s:During(0, 0.7, function(a)
		for _, c in cloud do
			c.Transparency = 1 - a
		end
	end)
	local function strike(t: number, to: Vector3, big: boolean?)
		s:Bolt(Vector3.new(to.X * 0.5, 16, to.Z + 1), to, WHITE, if big then 0.34 else 0.2, t, 0.35)
		s:Bolt(Vector3.new(to.X * 0.5 + 1, 16, to.Z + 1), to, blue, 0.14, t + 0.04, 0.3)
		s:Ring(Vector3.new(to.X, 0.2, to.Z), blue, t, 0.45, if big then 12 else 6)
		s:At(t, function()
			s:Shake(if big then 1 else 0.45)
			s:Burst(CFrame.new(to), 30, { Color = WHITE, Color2 = blue, Glow = 1, Life = 0.4, Speed = 24, Drag = 4, Size = 0.5 })
			if not s.Calm then
				s:During(s._t, 0.3, function(a)
					light.Brightness = (if big then 9 else 5) * (1 - a)
				end)
			end
		end)
	end
	strike(1, Vector3.new(0.6, 6.7, 0))
	strike(1.35, Vector3.new(5, 0.2, 2))
	strike(2.15, Vector3.new(-0.6, 6.7, 0))
	strike(2.45, Vector3.new(-5.4, 0.2, 1))
	strike(2.6, Vector3.new(3.4, 0.2, 5))
	strike(3.35, Vector3.new(0, 5.6, 0), true)
	strike(3.6, Vector3.new(4.6, 0.2, 3))
	strike(3.7, Vector3.new(-4.6, 0.2, 3))
	s:At(1, function()
		s.Rig:SetGlow(Color3.fromRGB(190, 225, 255))
	end)
	s:Stream(CFrame.new(0, 3, 0), 1, 4, 34, { Color = WHITE, Color2 = blue, Glow = 1, Life = 0.35, Speed = 12, Drag = 4, Size = 0.35, Follow = "Torso" })
end
CAMERA.Win_Thunder = { { 0, -30, 15, 0 }, { 1.6, -12, 13, -1.5 }, { 3.2, 6, 11, -1.5 }, { 5, 24, 15, 0 } }

function SCENES.Win_ZeroG(s)
	local planets = {
		{ 0.9, Color3.fromRGB(240, 170, 90), 4.4, 1.1, 0 }, { 0.6, Color3.fromRGB(110, 190, 255), 5.4, 0.8, 2 }, { 0.45, Color3.fromRGB(230, 110, 140), 3.7, 1.6, 4 }, { 1.2, Color3.fromRGB(160, 120, 230), 6.4, 0.55, 5 },
	}
	local orbs = {}
	for i, p in planets do
		orbs[i] = s:Part(Enum.PartType.Ball, Vector3.one * p[1], CFrame.new(0, 5, 0), p[2], Enum.Material.Slate, 1)
	end
	local halo = s:Part(Enum.PartType.Cylinder, Vector3.new(0.04, 2.1, 2.1), CFrame.new(0, 5, 0), Color3.fromRGB(250, 220, 170), Enum.Material.Neon, 1)
	local stars = {}
	for i = 1, 26 do
		stars[i] = { s:Part(Enum.PartType.Ball, Vector3.one * RNG:NextNumber(0.1, 0.24), CFrame.new(0, 5, 0), WHITE, Enum.Material.Neon, 1), Vector3.new(RNG:NextNumber(-8, 8), RNG:NextNumber(1, 11), RNG:NextNumber(2, 8)) }
	end
	s:During(0, 60, function()
		local t = s._t
		local there = math.clamp(t / 0.7, 0, 1) * math.clamp((4.9 - t) / 0.4, 0, 1)
		for i, p in planets do
			local a = t * p[4] + p[5]
			local at = Vector3.new(math.cos(a) * p[3], 5 + math.sin(a * 1.3) * 0.9, math.sin(a) * p[3])
			orbs[i].CFrame = s:World(CFrame.new(at) * CFrame.Angles(0, t, 0.3))
			orbs[i].Transparency = 1 - there
			if i == 1 then
				halo.CFrame = s:World(CFrame.new(at) * CFrame.Angles(0.4, 0, math.pi / 2 - 0.4))
				halo.Transparency = 1 - 0.6 * there
			end
		end
		for i, star in stars do
			star[1].CFrame = s:World(CFrame.new(star[2] + Vector3.new(0, math.sin(t + i) * 0.3, 0)))
			star[1].Transparency = 1 - there * (0.6 + 0.4 * math.sin(t * 5 + i))
		end
	end)
	dust(s, 0.2, Vector3.new(0, 0.2, 0), 10)
	s:Ring(Vector3.new(0, 0.2, 0), Color3.fromRGB(170, 140, 255), 0.25, 0.8, 11)
	s:Ring(Vector3.new(0, 0.2, 0), Color3.fromRGB(170, 140, 255), 4.65, 0.5, 9)
end
CAMERA.Win_ZeroG = { { 0, 24, 15, 0 }, { 1.5, 40, 17, -1.5 }, { 3.2, -20, 15, -1 }, { 5, 0, 13, 1 } }

function SCENES.Win_Encore(s)
	local red = Color3.fromRGB(150, 16, 34)
	for _, side in { -1, 1 } do
		for i = 0, 5 do -- folds of a curtain, drawn open
			local fold = s:Part(Enum.PartType.Cylinder, Vector3.new(9, 1.2, 1.2), CFrame.new(0, 4.5, 4), if i % 2 == 0 then red else red:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Fabric)
			s:During(0, 0.9, function(a)
				local open = 1 - (1 - a) ^ 3
				fold.CFrame = s:World(CFrame.new(side * (0.5 + i * (1 - open) + open * (4.4 + i * 0.55)), 4.5, 4 + (i % 2) * 0.3) * CFrame.Angles(0, 0, math.pi / 2))
			end)
		end
	end
	s:Part(Enum.PartType.Block, Vector3.new(16, 1.5, 0.5), CFrame.new(0, 9.4, 3.9), red, Enum.Material.Fabric)
	s:Part(Enum.PartType.Block, Vector3.new(16, 0.22, 0.6), CFrame.new(0, 8.65, 3.85), GOLD, Enum.Material.Metal)
	for i = 0, 6 do
		s:Part(Enum.PartType.Ball, Vector3.one * 0.4, CFrame.new(-6 + i * 2, 0.25, -3), Color3.fromRGB(255, 235, 180), Enum.Material.Neon)
	end
	local cone = s:Spot(Vector3.zero, Color3.fromRGB(255, 240, 210), Vector3.new(0, 18, -7), 5)
	-- Roses thrown on to the stage.
	for i = 1, if s.Calm then 4 else 14 do
		s:At(1 + i * 0.24, function()
			local x = RNG:NextNumber(-3.5, 3.5)
			local from, to = Vector3.new(x * 1.6, 2, -11), Vector3.new(x, 0.15, RNG:NextNumber(-2.6, -1.2))
			local flower = s:Part(Enum.PartType.Ball, Vector3.one * 0.42, CFrame.new(from), Color3.fromRGB(215, 25, 55))
			local stem = s:Part(Enum.PartType.Block, Vector3.new(0.08, 0.08, 1.1), CFrame.new(from), Color3.fromRGB(50, 130, 60))
			local spin = RNG:NextNumber(3, 8)
			s:During(s._t, 0.8, function(a)
				local at = CFrame.new(from:Lerp(to, a) + Vector3.new(0, 4.5 * 4 * a * (1 - a) / 2, 0)) * CFrame.Angles(0, x, 0) * CFrame.Angles(spin * (1 - a), 0, 0)
				flower.CFrame = s:World(at)
				stem.CFrame = s:World(at * CFrame.new(0, 0, 0.7))
			end)
		end)
	end
	petals(s, 1.2, 3.4, 12)
end
CAMERA.Win_Encore = { { 0, 0, 19, 2 }, { 1.2, 10, 15, 1 }, { 2.6, -12, 11, 0 }, { 5, 0, 17, 2 } }

function SCENES.Win_Rocket(s)
	local flame = { Texture = FIRE, Color = Color3.fromRGB(255, 230, 120), Color2 = Color3.fromRGB(255, 80, 20), Glow = 1, Life = 0.4, Speed = 16, Size = 1.3, End = 0.2, Spread = 10, Direction = Enum.NormalId.Bottom }
	for _, side in { "ShinL", "ShinR" } do
		local o = table.clone(flame)
		o.Follow = side
		o.Offset = CFrame.new(0, -1.2, 0)
		s:Stream(CFrame.new(0, 0.4, 0), 0.75, 1.75, 120, o)
	end
	s:Stream(CFrame.new(0, 0.3, 0), 0.75, 0.6, 90, { Texture = SMOKE, Color = Color3.fromRGB(235, 235, 240), Life = 1.5, Speed = 12, Drag = 3, Size = 2.6, Start = 0.4, End = 1.4, Clear = 0.35, Spread = 80 })
	s:Stream(CFrame.new(0, 0.3, 0), 1, 1.4, 60, { Texture = SMOKE, Color = Color3.fromRGB(235, 235, 240), Life = 1.4, Speed = 2, Size = 1.8, Start = 0.4, End = 1.4, Clear = 0.35, Follow = "Hips" })
	s:At(0.8, function()
		s:Shake(0.6)
	end)
	s:Ring(Vector3.new(0, 0.2, 0), Color3.fromRGB(255, 190, 90), 0.85, 0.6, 12)
	s:At(2.95, function()
		s:Shake(1)
		for i = 1, 11 do
			local a = i / 11 * 2 * math.pi
			s:Part(Enum.PartType.Block, Vector3.new(0.16, 0.03, 1.2 + (i % 3) * 0.7), CFrame.new(math.cos(a) * 2, 0.05, math.sin(a) * 2) * CFrame.Angles(0, -a + math.pi / 2, 0), Color3.fromRGB(45, 42, 48))
		end
		s:Burst(CFrame.new(0, 0.4, 0), 50, { Color = Color3.fromRGB(255, 220, 130), Color2 = Color3.fromRGB(255, 100, 30), Glow = 1, Life = 0.6, Speed = 26, Drag = 3, Size = 0.7 })
	end)
	s:Ring(Vector3.new(0, 0.25, 0), WHITE, 2.95, 0.5, 18)
	s:Ring(Vector3.new(0, 0.6, 0), Color3.fromRGB(255, 160, 60), 2.98, 0.6, 12)
	dust(s, 2.95, Vector3.new(0, 0.3, 0), 36)
	s:At(4.3, function()
		s:Confetti(Vector3.new(0, 1, 2), 40, 14, 8)
	end)
end
CAMERA.Win_Rocket = { { 0, 20, 15, 0 }, { 1, 24, 15, -1.5 }, { 2, 10, 20, -4 }, { 2.9, -10, 14, -1 }, { 5, -18, 12, 0 } }

function SCENES.Win_Throne(s)
	local dark, cloth = Color3.fromRGB(180, 125, 25), Color3.fromRGB(130, 20, 45)
	-- Offsets from the middle of the seat's top.
	local spec = {
		{ Vector3.new(3.2, 0.5, 2.6), Vector3.new(0, -0.25, 0), GOLD }, { Vector3.new(2.6, 0.2, 2.2), Vector3.new(0, 0.02, 0), cloth }, { Vector3.new(3.4, 2.4, 2.4), Vector3.new(0, -1.4, 0.2), dark },
		{ Vector3.new(3.4, 5.6, 0.5), Vector3.new(0, 2.4, 1.5), GOLD }, { Vector3.new(2.4, 4.4, 0.2), Vector3.new(0, 2.2, 1.2), cloth }, { Vector3.new(0.5, 0.4, 2.4), Vector3.new(-1.75, 1.1, 0.1), GOLD }, { Vector3.new(0.5, 0.4, 2.4), Vector3.new(1.75, 1.1, 0.1), GOLD },
		{ Vector3.new(0.4, 1.2, 0.4), Vector3.new(-1.75, 0.4, -0.9), dark }, { Vector3.new(0.4, 1.2, 0.4), Vector3.new(1.75, 0.4, -0.9), dark },
	}
	for i = -2, 2 do
		table.insert(spec, { Vector3.new(0.36, 1 + (2 - math.abs(i)) * 0.45, 0.4), Vector3.new(i * 0.7, 5.6 + (2 - math.abs(i)) * 0.2, 1.5), GOLD })
	end
	local pieces = {}
	for i, p in spec do
		pieces[i] = s:Part(Enum.PartType.Block, p[1], CFrame.new(0, -8, 2), p[3], if p[3] == cloth then Enum.Material.Fabric else Enum.Material.Metal)
		pieces[i].CastShadow = true
	end
	for i = -1, 1 do
		table.insert(spec, { Vector3.one * 0.5, Vector3.new(i * 1.4, 6.6 - math.abs(i) * 0.7, 1.4), Color3.fromRGB(255, 60, 90) })
		table.insert(pieces, s:Part(Enum.PartType.Ball, Vector3.one * 0.5, CFrame.new(0, -8, 2), Color3.fromRGB(255, 60, 90), Enum.Material.Neon))
	end
	-- The seat ends exactly under the robot, whatever its legs are like.
	local seat = 1.4
	s:During(0, 60, function()
		local t = s._t
		local hips = s.Rig._world.Hips
		if hips and t > 1.7 and t < 2.4 then
			seat = (s.Base:PointToObjectSpace(hips.Position).Y / s.K) - 0.42
		end
		local up = 1 - (1 - math.clamp((t - 0.1) / 1, 0, 1)) ^ 3
		local at = CFrame.new(0, seat - 9 * (1 - up), 1.2)
		for i, p in spec do
			pieces[i].CFrame = s:World(at * CFrame.new(p[2]))
		end
	end)
	dust(s, 0.15, Vector3.new(0, 0.2, 1.6), 30)
	s:During(0.1, 0.9, function()
		s:Shake(0.18)
	end)
	s:Stream(CFrame.new(0, 3, 1.4), 1, 4, 24, { Color = Color3.fromRGB(255, 245, 190), Color2 = GOLD, Glow = 1, Life = 1.2, Speed = 5, Size = 0.45, Lift = 1 })
	for i, side in { -1, 1 } do
		local x = side * 4.6
		s:Part(Enum.PartType.Cylinder, Vector3.new(2.4, 0.4, 0.4), CFrame.new(x, 1.2, 0.6) * CFrame.Angles(0, 0, math.pi / 2), dark, Enum.Material.Metal)
		s:Part(Enum.PartType.Cylinder, Vector3.new(0.4, 1.3, 1.3), CFrame.new(x, 2.5, 0.6) * CFrame.Angles(0, 0, math.pi / 2), GOLD, Enum.Material.Metal)
		s:Stream(CFrame.new(x, 2.7, 0.6), 0.2 * i, 6, 40, { Texture = FIRE, Color = Color3.fromRGB(255, 220, 110), Color2 = Color3.fromRGB(255, 90, 20), Glow = 1, Life = 0.7, Speed = 5, Size = 1.2, End = 0.2, Spread = 12 })
	end
	s:At(1.9, function()
		s:Shake(0.4)
		s:Toss(Vector3.new(0, 8, 0), 30, function()
			return s:Part(Enum.PartType.Cylinder, Vector3.new(0.1, 0.45, 0.45), CFrame.new(0, 8, 0), GOLD, Enum.Material.Metal)
		end, { Up = 5, Out = 5, Fall = 18, Bounce = 0.4, Around = Vector3.new(3, 0, 0) })
	end)
end
CAMERA.Win_Throne = { { 0, 18, 17, 1 }, { 1.8, 0, 16, 0 }, { 3, -8, 11, -0.5 }, { 5, 12, 14, 0 } }

function SCENES.Win_Inferno(s)
	local fire = { Texture = FIRE, Color = Color3.fromRGB(255, 220, 90), Color2 = Color3.fromRGB(255, 60, 10), Glow = 1, Life = 0.9, Speed = 8, Size = 2.2, End = 0.2, Spread = 10, Lift = 3 }
	for i = 1, 14 do
		local a = i / 14 * 2 * math.pi
		local front = -math.sin(a) > 0.75 -- a gap to walk out through
		local o = table.clone(fire)
		if front then
			o.Size = 1
		end
		s:Stream(CFrame.new(math.cos(a) * 4, 0.2, 0.8 + math.sin(a) * 4), 0.1 + i * 0.05, if front then 2 else 6, if front then 20 else 34, o)
	end
	local light = s:Light(Vector3.new(0, 4, 2.5), Color3.fromRGB(255, 120, 30), 5, 26)
	s:During(0, 60, function()
		light.Brightness = 4.5 + 1.2 * math.sin(s._t * 17) * math.sin(s._t * 7)
	end)
	s:At(1.1, function()
		s:Shake(0.8)
		s:Burst(CFrame.new(0, 1, 0.8), 60, { Texture = FIRE, Color = Color3.fromRGB(255, 220, 90), Color2 = Color3.fromRGB(255, 60, 10), Glow = 1, Life = 0.8, Speed = 22, Drag = 3, Size = 2.2 })
	end)
	s:Ring(Vector3.new(0, 0.2, 0.8), Color3.fromRGB(255, 120, 30), 1.1, 0.6, 15)
	s:At(3.75, function() -- it blows up behind it; it doesn't look
		s:Shake(1)
		s:Burst(CFrame.new(0, 2, 7), 90, { Texture = FIRE, Color = Color3.fromRGB(255, 230, 120), Color2 = Color3.fromRGB(255, 60, 10), Glow = 1, Life = 1.1, Speed = 24, Drag = 3, Size = 4 })
		s:Burst(CFrame.new(0, 2, 7), 40, { Texture = SMOKE, Color = Color3.fromRGB(60, 52, 50), Life = 1.8, Speed = 14, Drag = 3, Size = 3.6, Start = 0.5, End = 1.4, Clear = 0.3 })
		s:Toss(Vector3.new(0, 2, 6), 16, function()
			return s:Part(Enum.PartType.Block, Vector3.one * RNG:NextNumber(0.3, 0.8), CFrame.new(0, 2, 6), Color3.fromRGB(70, 60, 58), Enum.Material.DiamondPlate)
		end, { Up = 16, Out = 9, Fall = 22, Bounce = 0.3 })
	end)
	s:Stream(CFrame.new(0, 0.5, 0), 0.2, 5, 26, { Color = Color3.fromRGB(255, 190, 90), Color2 = Color3.fromRGB(255, 80, 20), Glow = 1, Life = 1.6, Speed = 6, Size = 0.3, Lift = 3 })
end
CAMERA.Win_Inferno = { { 0, 14, 17, 0 }, { 2.2, 4, 15, -1.5 }, { 3.7, -4, 12, -1.5 }, { 5, -10, 14, -1 } }

---------------------------------------------------------------- Life

function CutsceneFx.new(id: any, opts: any): any?
	local build = type(id) == "string" and SCENES[id] or nil
	if build == nil then
		return nil
	end
	local self = setmetatable({}, Scene) :: any
	self.Id = id
	self.Rig = opts.Rig
	self.Base = opts.Rig.Base
	self.K = opts.Rig.Scale
	self.Calm = opts.Calm == true
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "Cutscene"
	self.Folder.Parent = opts.Parent
	self._shake, self._sound, self._grade = opts.Shake, opts.Sound, opts.Grade
	self._t = 0
	self._later, self._during, self._tossed, self._follow = {}, {}, {}, {}
	build(self)
	return self
end

function Scene:Step(dt: number)
	self._t += dt
	local t = self._t
	for i = #self._later, 1, -1 do
		local e = self._later[i]
		if e.At <= t then
			table.remove(self._later, i)
			e.Fn()
		end
	end
	for i = #self._during, 1, -1 do
		local e = self._during[i]
		if e.From <= t then
			local a = math.clamp((t - e.From) / e.For, 0, 1)
			if a >= 1 then
				table.remove(self._during, i)
			end
			e.Fn(a, dt)
		end
	end
	for _, f in self._follow do
		local cf = self.Rig._world[f.Joint]
		if cf then
			f.Part.CFrame = cf * CFrame.new(f.Offset.Position * self.K) * f.Offset.Rotation
		end
	end
	for _, p in self._tossed do
		if p.Rest then
			continue
		end
		p.V = p.V * math.exp(-p.Drag * dt) - Vector3.new(0, p.Fall * dt, 0)
		p.At += p.V * dt
		if p.At.Y < 0.06 then
			p.At = Vector3.new(p.At.X, 0.06, p.At.Z)
			if p.Bounce > 0 and p.V.Y < -2 then
				p.V = Vector3.new(p.V.X * 0.6, -p.V.Y * p.Bounce, p.V.Z * 0.6)
			else
				p.Rest = true
				p.Turn = CFrame.Angles(0, p.Turn.X, if p.Part.Shape == Enum.PartType.Cylinder then math.pi / 2 else 0)
			end
		end
		if not p.Rest then
			p.Turn *= CFrame.Angles(p.Spin.X * dt, p.Spin.Y * dt, p.Spin.Z * dt)
		end
		p.Part.CFrame = self:World(CFrame.new(p.At) * p.Turn)
	end
end

function Scene:Camera(): (number?, number?, number?)
	local path = CAMERA[self.Id] or (string.sub(self.Id, 1, 4) == "Win_" and CAMERA.Default or nil)
	if path == nil then
		return nil
	end
	local t = self._t
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		if t <= b[1] then
			local k = math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			k = k * k * (3 - 2 * k)
			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, a[4] + (b[4] - a[4]) * k
		end
	end
	local last = path[#path]
	return last[2], last[3], last[4]
end

function Scene:Destroy()
	table.clear(self._later)
	table.clear(self._during)
	table.clear(self._tossed)
	self.Folder:Destroy()
end

CutsceneFx.Ids = SCENES
CutsceneFx.Cameras = CAMERA -- (BossScenes adds its own to both)

return CutsceneFx