--!strict
--[[
	FightDamage
	Owner: Person 2 (Combat). Client-side looks only: it follows the health the server sends and changes nothing.

	A robot falls apart as its health goes down, in three steps that grow on the same places:
	  light (75 %)     dents and cracks, a star in the visor
	  heavy (40 %)     plates torn open round a hole, a severed cable that sparks, a burst seal that leaks
	  critical (10 %)  the chest wide open with the drive showing, bare pistons, smoke, arcs, flickering lights
	A fresh fight starts with a whole robot (Reset).

	  local damage = FightDamage.new(rig, { Folder, Calm?, Few?, Sound = fn(name, position, volume)? })
	      Calm = Reduced Motion: marks and a little smoke, no flicker. Few = robots in the background: only the marks.
	  damage:Set(share, position?, direction?)   health 0..1; where the blow landed and which way it went
	  damage:Break(position, direction, power)   a few splinters from a very hard blow
	  damage:PowerDown(after, seconds)           knocked out: the lights stutter and go out
	  damage:Step(dt)      damage:Reset()      damage:Destroy()
	  FightDamage.StageAt(share) -> number     how many of the STAGES a robot at that health has been through (pure)

	The wounds are small models made in Blender (tools/blender/robots/player/damage.py, loaded once by MeshRobots and
	shared by all robots). They take the colour of the plate they sit on and the robot's own glow, and stand on its real
	surface (RobotRig:Surface). Until they have loaded, or when this game can't make meshes, plain parts stand in.
	Everything else is a small pool of parts moved by hand (no physics).
]]

local MeshRobots = require(script.Parent.MeshRobots) :: any

local FightDamage = {}
FightDamage.__index = FightDamage

-- At or below `At`, these marks appear. Kind = the model. Spot = where: a mark on the same spot takes the place of the one
-- before, so that a dent grows into a hole. Turn = how much it may be rolled about its place.
type Mark = { Kind: string, Spot: string, Size: number, Turn: number? }
local STAGES: { { At: number, Marks: { Mark } } } = {
	{ At = 0.86, Marks = { { Kind = "cracks", Spot = "Shoulder", Size = 0.75, Turn = 3 } } },
	{ At = 0.75, Marks = { { Kind = "dent", Spot = "Chest", Size = 0.82, Turn = 3 }, { Kind = "glass", Spot = "Face", Size = 0.62, Turn = 3 } } },
	{ At = 0.62, Marks = { { Kind = "dent", Spot = "Thigh", Size = 0.55, Turn = 3 }, { Kind = "cracks", Spot = "Belly", Size = 0.8, Turn = 3 } } },
	{ At = 0.5, Marks = { { Kind = "breach", Spot = "Shoulder", Size = 0.68, Turn = 0.5 }, { Kind = "ice", Spot = "Shoulder2", Size = 0.8, Turn = 3 } } },
	{ At = 0.4, Marks = { { Kind = "breach", Spot = "Chest", Size = 0.92, Turn = 0.4 }, { Kind = "cable", Spot = "Side", Size = 0.95 } } },
	{ At = 0.3, Marks = { { Kind = "piston", Spot = "Knee", Size = 0.82 }, { Kind = "oil", Spot = "Knee2", Size = 0.62 }, { Kind = "ice", Spot = "Knee3", Size = 0.75, Turn = 3 } } },
	{ At = 0.2, Marks = { { Kind = "gash", Spot = "Temple", Size = 0.52, Turn = 0.4 }, { Kind = "gash", Spot = "Forearm", Size = 0.5, Turn = 0.3 } } },
	{ At = 0.1, Marks = { { Kind = "ruin", Spot = "Chest", Size = 0.92, Turn = 0.25 }, { Kind = "breach", Spot = "Face", Size = 0.62, Turn = 0.4 }, { Kind = "oil", Spot = "Belly2", Size = 0.9 }, { Kind = "cable", Spot = "Hip", Size = 0.8 } } },
}
-- From = a point in front of the joint, Way = towards it (studs at scale 1). Limbs have it on one side.
local SPOTS: { [string]: { Joint: string, From: Vector3, Way: Vector3 } } = {
	Chest = { Joint = "Torso", From = Vector3.new(-0.42, 1.36, -3), Way = Vector3.new(0, 0, 4) },
	Side = { Joint = "Torso", From = Vector3.new(0.62, 1.05, -3), Way = Vector3.new(0, 0, 4) },
	Belly = { Joint = "Torso", From = Vector3.new(0.35, 0.55, -3), Way = Vector3.new(0, 0, 4) },
	Belly2 = { Joint = "Torso", From = Vector3.new(-0.4, 0.82, -3), Way = Vector3.new(0, 0, 4) },
	Hip = { Joint = "Torso", From = Vector3.new(3, 0.6, 0.1), Way = Vector3.new(-4, 0, 0) },
	Face = { Joint = "Head", From = Vector3.new(0.22, 0.52, -3), Way = Vector3.new(0, 0, 4) },
	Temple = { Joint = "Head", From = Vector3.new(2, 1.2, -1.4), Way = Vector3.new(-3, -1, 2.1) },
	Shoulder = { Joint = "UpperArm", From = Vector3.new(2.6, 0.5, -1.6), Way = Vector3.new(-3.4, -0.6, 2.1) },
	Shoulder2 = { Joint = "UpperArm", From = Vector3.new(0.4, 3, -0.2), Way = Vector3.new(0, -4, 0) },
	Forearm = { Joint = "Forearm", From = Vector3.new(3, -0.45, -0.1), Way = Vector3.new(-4, 0, 0) },
	Thigh = { Joint = "Thigh", From = Vector3.new(0.05, -0.5, -3), Way = Vector3.new(0, 0, 4) },
	Knee = { Joint = "Shin", From = Vector3.new(0.02, -0.38, -3), Way = Vector3.new(0, 0, 4) },
	Knee2 = { Joint = "Shin", From = Vector3.new(3, -0.3, 0), Way = Vector3.new(-4, 0, 0) },
	Knee3 = { Joint = "Shin", From = Vector3.new(0.05, -0.1, -3), Way = Vector3.new(0, 0, 4) },
}
local OPEN = { breach = 0.7, ruin = 1, gash = 0.55, piston = 0.6 } -- these tear plate off: how much flies away
local KIT = { "Extra_dent", "Extra_cracks", "Extra_glass", "Extra_breach", "Extra_ruin", "Extra_gash", "Extra_piston", "Extra_cable", "Extra_oil", "Extra_scrap", "Extra_cracksround", "Extra_breachround", "Extra_gashround", "Extra_dentround" }
local ROUND = { cracks = true, breach = true, gash = true, dent = true } -- also made to fit a ball or an edge
local CABLE_END = Vector3.new(0.09, 0.36, -0.68) -- where the bare copper is, in the cable's own space
FightDamage.Stages = STAGES
local LIMB = { UpperArm = true, Forearm = true, Thigh = true, Shin = true }

local SPLINTERS = 14 -- in the air or on the floor at once, per robot
local LIE = 3.5 -- seconds a splinter stays on the floor
local GRAVITY = 62
local DARK = Color3.fromRGB(26, 26, 30)
local BARE = Color3.fromRGB(168, 170, 176)
local EMBER = Color3.fromRGB(255, 150, 60)
local ARC = Color3.fromRGB(150, 220, 255)
local FILES = "rbxasset://textures/particles/"

function FightDamage.StageAt(share: number): number
	local n = 0
	for i, stage in STAGES do
		if share <= stage.At then
			n = i
		end
	end
	return n
end

local function bit(size: Vector3, color: Color3, material: Enum.Material, wedge: boolean?): BasePart
	local part: any = Instance.new(if wedge then "WedgePart" else "Part")
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	return part
end

function FightDamage.new(rig: any, options: any)
	local self = setmetatable({}, FightDamage)
	self.Rig = rig
	self.Folder = options.Folder
	self._calm, self._few = options.Calm == true, options.Few == true
	self._sound = options.Sound
	self._rng = Random.new()
	self._share = 1
	self._stage = 0
	self._marks = {} :: { [string]: any } -- by spot: { Kind, Parts, Joint, Wound?, Cable? }
	self._side = self._rng:NextNumber() < 0.5 -- the side of the body that takes it
	self._ice = false
	self._gone = {} :: { [BasePart]: number } -- pieces of the robot that broke off, and how see-through they were
	self._splinters = {} :: { any }
	self._free = {} :: { BasePart }
	self._todo = {} :: { any } -- marks still to be made, one a frame
	self._wounds = {} :: { any } -- { Joint, At }: where it sparks
	self._t, self._nextSpark, self._nextFlicker, self._flicker = 0, 0, 0, 0
	self._off = nil :: any
	-- The models: asked for now, needed at the first hit that shows.
	self._token = Instance.new("Folder")
	self._held = {} :: { [string]: boolean }
	local looks = rig._looks
	local shell = if type(looks) == "table" and type(looks.Shell) == "table" then looks.Shell.DefinitionId else nil
	local kit = KIT
	if shell == "Shell_Winter" then -- frozen armour shatters
		self._ice = true
		kit = table.clone(KIT)
		table.insert(kit, "Extra_ice")
	end
	MeshRobots.Preload(kit)
	return self
end

---------------------------------------------------------------- Smoke, sparks and arcs (made when first needed)

function FightDamage:_fx(): any
	if self._made then
		return self._made
	end
	local holder = bit(Vector3.one * 0.1, DARK, Enum.Material.SmoothPlastic)
	holder.Name = "DamageFx"
	holder.Transparency = 1
	holder.Parent = self.Folder
	local k = self.Rig.Scale
	local function emitter(texture: string): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Texture = FILES .. texture
		e.Enabled = false
		e.Parent = holder
		return e
	end
	local smoke = emitter("smoke_main.dds")
	smoke.Color = ColorSequence.new(Color3.fromRGB(60, 60, 66), Color3.fromRGB(110, 110, 116))
	smoke.Lifetime = NumberRange.new(0.9, 1.6)
	smoke.Speed = NumberRange.new(1.2 * k, 2.4 * k)
	smoke.SpreadAngle = Vector2.new(18, 18)
	smoke.Acceleration = Vector3.new(0, 2.5 * k, 0)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-50, 50)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35 * k), NumberSequenceKeypoint.new(1, 1.6 * k) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(0.3, 0.62), NumberSequenceKeypoint.new(1, 1) })
	local sparks = emitter("sparkles_main.dds")
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), EMBER)
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(0.2, 0.55)
	sparks.Speed = NumberRange.new(4 * k, 10 * k)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Acceleration = Vector3.new(0, -30 * k, 0)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22 * k), NumberSequenceKeypoint.new(1, 0) })
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = holder, holder
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a, b
	beam.Color = ColorSequence.new(ARC)
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Width0, beam.Width1 = 0.05 * k, 0.02 * k
	beam.Segments = 6
	beam.Enabled = false
	beam.Parent = holder
	local oil = emitter("smoke_main.dds")
	oil.Color = ColorSequence.new(Color3.fromRGB(8, 7, 9))
	oil.Lifetime = NumberRange.new(0.45, 0.7)
	oil.Speed = NumberRange.new(0, 0.4 * k)
	oil.Acceleration = Vector3.new(0, -26 * k, 0)
	oil.Size = NumberSequence.new(0.13 * k, 0.08 * k)
	oil.Transparency = NumberSequence.new(0)
	oil.Rate = 0
	self._made = { Oil = oil, Holder = holder, Smoke = smoke, Sparks = sparks, A = a, B = b, Beam = beam, ArcFor = 0 }
	return self._made
end

function FightDamage:_wound(): (Vector3, CFrame?)
	local wounds = self._wounds
	if #wounds > 0 then
		local w = wounds[self._rng:NextInteger(1, #wounds)]
		local joint = self.Rig._world[w.Joint]
		if joint then
			local at = joint * CFrame.new(w.At * self.Rig.Scale)
			return at.Position, at
		end
	end
	return self.Rig:GetChest(), nil
end

---------------------------------------------------------------- Splinters

function FightDamage:_throw(position: Vector3, direction: Vector3, count: number, power: number)
	if self._few then
		return
	end
	local rng, k = self._rng, self.Rig.Scale
	if self._paint == nil then
		local _, _, paint = self.Rig:Surface("Torso", Vector3.new(0.6, 1.5, -3), Vector3.new(0, 0, 4))
		self._paint = paint or self.Rig.ArmourColor
	end
	local out = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.yAxis
	for _ = 1, if self._calm then math.ceil(count / 2) else count do
		local part = table.remove(self._free)
		if part == nil then
			if #self._splinters >= SPLINTERS then
				part = table.remove(self._splinters, 1).Part -- the oldest flies again
			else
				local scrap = self:_kit("scrap")
				if scrap then
					part = scrap.Pieces[1].Part:Clone()
					part.Material = Enum.Material.Metal
				else
					part = bit(Vector3.one, BARE, Enum.Material.Metal, rng:NextNumber() < 0.6)
				end
				part.Name = "Splinter"
			end
		end
		local p = part :: BasePart
		local big = k * (0.65 + 0.4 * power) * (if rng:NextNumber() < 0.25 * power then 1.7 else 1)
		p.Size = Vector3.new(rng:NextNumber(0.2, 0.42), rng:NextNumber(0.07, 0.14), rng:NextNumber(0.2, 0.46)) * big
		p.Color = if rng:NextNumber() < 0.7 then self._paint else BARE
		p.CFrame = CFrame.new(position)
		p.Parent = self.Folder
		local side = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.1, 1.1), rng:NextNumber(-1, 1))
		table.insert(self._splinters, {
			Part = p, At = position, V = (out * rng:NextNumber(5, 10) + side * 7) * (0.7 + 0.6 * power) * math.sqrt(k),
			Turn = CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
			Spin = Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-9, 9), rng:NextNumber(-14, 14)), Size = p.Size, Bounced = 0, T = 0,
		})
	end
end

function FightDamage:Break(position: Vector3, direction: Vector3, power: number)
	self:_throw(position, direction, 1 + math.floor(power * 3), power)
end

function FightDamage:_fly(dt: number)
	local floor = self.Rig.Base.Position.Y
	for i = #self._splinters, 1, -1 do
		local s = self._splinters[i]
		if s.Rest then
			s.T += dt
			if s.T > LIE then
				local left = 1 - (s.T - LIE) / 0.4
				if left <= 0 then
					s.Part.Parent = nil
					table.insert(self._free, s.Part)
					table.remove(self._splinters, i)
				else
					s.Part.Size = s.Size * math.max(left, 0.05)
				end
			end
			continue
		end
		s.V -= Vector3.new(0, GRAVITY * dt, 0)
		s.At += s.V * dt
		s.Turn *= CFrame.Angles(s.Spin.X * dt, s.Spin.Y * dt, s.Spin.Z * dt)
		local low = floor + s.Size.Y * 0.5
		if s.At.Y < low then
			s.At = Vector3.new(s.At.X, low, s.At.Z)
			if s.V.Y < -7 and s.Bounced < 2 then
				s.Bounced += 1
				s.V = Vector3.new(s.V.X * 0.55, -s.V.Y * 0.32, s.V.Z * 0.55)
				if s.Bounced == 1 and self._sound then
					self._sound("Debris", s.At, 0.35)
				end
			else
				s.Rest = true
				s.Turn = CFrame.Angles(0, s.Spin.Y, 0) -- flat on the floor
			end
		end
		s.Part.CFrame = CFrame.new(s.At) * s.Turn
	end
end

---------------------------------------------------------------- Marks on the armour

-- The model of a mark, if it is here. While this robot is being hurt it stays loaded.
function FightDamage:_kit(kind: string): any
	local id = "Extra_" .. kind
	local body = MeshRobots.Get(id)
	if body and not self._held[id] then
		self._held[id] = true
		MeshRobots.Hold(id, self._token)
	end
	return body
end

local function strength(color: Color3): number -- plates rather than the dark metal between them
	local _, s, v = color:ToHSV()
	return v * (0.6 + 0.4 * s)
end

-- Where a mark goes: the middle of the plate there, and the way the plate faces round it (one bevel must not tilt it),
-- its paint, and how much it curves away.
function FightDamage:_place(joint: string, from: Vector3, way: Vector3, reach: number): (Vector3?, Vector3?, Color3?, number)
	local at, normal, paint = self.Rig:Surface(joint, from, way)
	if at == nil or normal == nil then
		return nil, nil, nil, 0
	end
	local side = way:Cross(if math.abs(way.Unit.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis).Unit
	local up = side:Cross(way).Unit
	local sum, height, drop = normal - way.Unit * 2, 0, 0
	for _, o in { side, -side, up, -up } do
		local p, n, c = self.Rig:Surface(joint, from + o * reach, way)
		if p and n then
			sum += n
			height = math.max(height, math.min((p - at):Dot(-way.Unit), 0.12))
			drop += math.min(math.abs((p - at):Dot(normal)), 0.12) / 4
			paint = if c and (paint == nil or strength(c) > strength(paint)) then c else paint
		else
			drop += 0.03 -- past the edge
		end
	end
	local n = if sum.Magnitude > 0.5 then sum.Unit else normal
	return at - way.Unit * height * 0.6, n, paint, drop
end

local function plain(color: Color3): Color3 -- the shade baked into a mesh is not the plate's own colour
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v * 1.25, 0.12, 1))
end

function FightDamage:_remove(spot: string)
	local mark = self._marks[spot]
	if mark then
		for _, part in mark.Parts do
			self.Rig:TakeOff(part)
		end
		self._marks[spot] = nil
		if mark.Wound then
			table.remove(self._wounds, table.find(self._wounds, mark.Wound) :: number)
		end
	end
end

-- One mark on the armour, well under a millisecond. Returns it, or nil when the robot has nothing there.
function FightDamage:_mark(what: Mark, roll: number?): any
	local spot = SPOTS[what.Spot]
	local joint, flip = spot.Joint, if self._side then Vector3.new(-1, 1, 1) else Vector3.one
	if LIMB[joint] then
		joint ..= if self._side then "L" else "R"
	end
	local s = what.Size
	local at, normal, paint, drop = self:_place(joint, spot.From * flip, spot.Way * flip, s * 0.28)
	if at == nil or normal == nil then
		return nil
	end
	self:_remove(what.Spot)
	local color = plain(paint or self._paint or self.Rig.ArmourColor)
	self._paint = color
	-- Y looks out of the plate, Z up along it
	local up = Vector3.yAxis - normal * normal.Y
	up = if up.Magnitude > 0.2 then up.Unit else (Vector3.zAxis - normal * normal.Z).Unit
	local turn = roll or self._rng:NextNumber(-1, 1) * (what.Turn or 0)
	local face = CFrame.fromMatrix(at, normal:Cross(up), normal, up) * CFrame.Angles(0, turn, 0)
	local mark: any = { What = what, Kind = what.Kind, Parts = {}, Joint = joint, Roll = turn }
	local round = ROUND[what.Kind] and drop > 0.02 * s
	local body = (if round then self:_kit(what.Kind .. "round") else nil) or self:_kit(what.Kind)
	mark.Plain = body == nil
	local pieces = {}
	if body then
		for _, piece in body.Pieces do
			local part = piece.Part:Clone()
			part.Size = piece.Size * s
			local glows = piece.Group == "glow"
			if piece.Group == "ice" then
				part.Color, part.Material, part.Transparency = Color3.fromRGB(196, 236, 255), Enum.Material.Glass, 0.2
			elseif glows then
				-- (half as bright deep inside: the machinery must stay readable)
				part.Color, part.Material = self.Rig.GlowColor:Lerp(DARK, if what.Kind == "cable" then 0 else 0.5), Enum.Material.Neon
			else
				part.Material = Enum.Material.Metal
				part.Color = if piece.Group == "paint" then color else Color3.new(1, 1, 1)
			end
			part.CastShadow = false
			part.Name = "Damage"
			table.insert(mark.Parts, part)
			table.insert(pieces, { Entry = self.Rig:PutOn(joint, part, face * CFrame.new(piece.Centre * s), glows), Centre = piece.Centre * s })
		end
	else
		self:_stand(mark, what, face, color)
	end
	local scale = self.Rig.Scale
	if what.Kind == "cable" then
		mark.Wound = { Joint = joint, At = face * (CABLE_END * s), Cable = true }
		mark.Cable = { Pieces = pieces, Face = face, Swing = 0, Speed = 0, Scale = scale }
	elseif OPEN[what.Kind] then
		mark.Wound = { Joint = joint, At = at + normal * 0.15 }
	elseif what.Kind == "oil" then
		mark.Drip = { Joint = joint, At = face * Vector3.new(0, 0.04, -0.75 * s) }
	end
	if mark.Wound then
		table.insert(self._wounds, mark.Wound)
	end
	self._marks[what.Spot] = mark
	return mark
end

-- The same mark from plain parts, for when there is no model.
function FightDamage:_stand(mark: any, what: Mark, face: CFrame, paint: Color3)
	if what.Kind == "cable" or what.Kind == "oil" or what.Kind == "ice" then
		return -- only as models
	end
	local s = what.Size
	local function put(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, wedge: boolean?)
		local part = bit(size, color, material, wedge)
		part.Name = "Damage"
		self.Rig:PutOn(mark.Joint, part, face * CFrame.Angles(-math.pi / 2, 0, 0) * offset, material == Enum.Material.Neon)
		table.insert(mark.Parts, part)
	end
	if not OPEN[what.Kind] then
		for i = -1, 1 do
			put(Vector3.new(0.045, s * (0.7 + 0.2 * i), 0.05), CFrame.new(i * 0.15, i * 0.07, 0) * CFrame.Angles(0, 0, 0.5 + i * 0.12), if i == 0 then BARE else DARK, Enum.Material.Metal)
		end
		return
	end
	put(Vector3.new(s * 0.62, s * 0.5, 0.1), CFrame.Angles(0, 0, 0.35), DARK, Enum.Material.Slate)
	put(Vector3.new(s * 0.4, s * 0.62, 0.11), CFrame.Angles(0, 0, -0.5), DARK, Enum.Material.Slate)
	put(Vector3.new(0.05, s * 0.3, s * 0.2), CFrame.new(-s * 0.32, s * 0.1, -0.05) * CFrame.Angles(0.5, 0.4, 0.3), BARE, Enum.Material.Metal, true)
	put(Vector3.new(0.05, s * 0.24, s * 0.16), CFrame.new(s * 0.27, -s * 0.18, -0.05) * CFrame.Angles(-0.4, -0.5, 2.4), paint, Enum.Material.Metal, true)
	put(Vector3.new(0.05, s * 0.4, 0.06), CFrame.new(0, 0, -0.06) * CFrame.Angles(0.15, 0, 0.9), self.Rig.GlowColor, Enum.Material.Neon)
end

-- The robot got its modelled body, or the wounds their models, after it was hit: the marks are made again, one a frame.
function FightDamage:_renew()
	local skins = #self.Rig._skin
	if skins ~= self._skins then
		self._skins = skins
		for _, mark in self._marks do
			mark.Stale = true
		end
	end
	for spot, mark in self._marks do
		if mark.Stale or (mark.Plain and MeshRobots.Get("Extra_" .. mark.Kind)) then
			if self:_mark(mark.What, mark.Roll) == nil then
				self:_remove(spot)
			end
			return
		end
	end
end

-- A cut cable hangs down whichever way the robot leans, and swings when it moves.
function FightDamage:_swing(mark: any, dt: number)
	local cable = mark.Cable
	local joint = self.Rig._world[mark.Joint]
	if joint == nil or #cable.Pieces == 0 then
		return
	end
	local face = joint.Rotation * cable.Face.Rotation
	local at = joint.Position
	local moved = if cable.Was and dt > 0 then (at - cable.Was) / dt else Vector3.zero
	cable.Was = at
	local pull = if cable.Moved and dt > 0 then (cable.Moved - moved) / dt / cable.Scale else Vector3.zero
	cable.Moved = moved
	local down = Vector3.new(0, -40, 0) + (if pull.Magnitude > 60 then pull.Unit * 60 else pull)
	local x, z = down:Dot(face.RightVector), down:Dot(-face.ZVector)
	local flat = math.sqrt(x * x + z * z)
	if flat > 6 then -- (lying on its back there is no down along the plate)
		local want = math.atan2(-x, z)
		local off = (want - cable.Swing + math.pi) % (2 * math.pi) - math.pi
		cable.Speed += (off * 60 * flat / 40 - cable.Speed * 5) * dt
	else
		cable.Speed *= math.max(0, 1 - 5 * dt)
	end
	cable.Swing += math.clamp(cable.Speed, -14, 14) * dt
	local turned = cable.Face * CFrame.Angles(0, cable.Swing, 0)
	for _, piece in cable.Pieces do
		local cf = turned * CFrame.new(piece.Centre)
		piece.Entry.Local = cf.Rotation + cf.Position * cable.Scale
	end
	mark.Wound.At = turned * (CABLE_END * mark.What.Size)
end

function FightDamage:Set(share: number, position: Vector3?, direction: Vector3?)
	self._share = math.clamp(share, 0, 1)
	local now = FightDamage.StageAt(self._share)
	while self._stage < now do
		self._stage += 1
		for _, mark in STAGES[self._stage].Marks do
			if mark.Kind ~= "ice" or self._ice then
				table.insert(self._todo, { Mark = mark, Position = position, Direction = direction })
			end
		end
	end
end

function FightDamage:_make(job: any)
	local mark = self:_mark(job.Mark)
	local open = OPEN[job.Mark.Kind] or (if job.Mark.Kind == "ice" then 0.5 else nil)
	if mark == nil or open == nil or job.Position == nil then
		return
	end
	local world = self.Rig._world[mark.Joint]
	local wound = mark.Wound
	local from = if world and wound then (world * CFrame.new(wound.At * self.Rig.Scale)).Position else job.Position
	self:_throw(from, (job.Direction or Vector3.yAxis), 2 + math.floor(open * 5), 0.6 + open * 0.6)
	-- With the look built from blocks a real piece comes off as well.
	local small = self.Rig:SmallPieces()
	if #small > 0 then
		local piece = small[self._rng:NextInteger(1, #small)]
		if self._gone[piece] == nil then
			self._gone[piece] = piece.Transparency
			piece.Transparency = 1
		end
	end
	if self._sound then
		self._sound("ArmorChip", from, 0.7)
	end
	if not self._few then
		local fx = self:_fx()
		fx.Holder.Position = from
		fx.Sparks:Emit(if self._calm then 5 else math.floor(10 + 14 * open))
	end
end

---------------------------------------------------------------- Per frame

function FightDamage:PowerDown(after: number, seconds: number)
	self._off = { T = -after, For = math.max(seconds, 0.05) }
end

-- Back on its feet between two games: the lights come on again, the marks stay until Reset.
function FightDamage:PowerUp()
	self._off = nil
	self.Rig:SetLight(1)
end

function FightDamage:Step(dt: number)
	self._t += dt
	local job = table.remove(self._todo, 1)
	if job then
		self:_make(job)
	end
	if #self._splinters > 0 then
		self:_fly(dt)
	end
	if next(self._marks) ~= nil then
		self:_renew()
		if not self._few then
			for _, mark in self._marks do
				if mark.Cable then
					self:_swing(mark, dt)
				end
			end
		end
	end
	local rng, t = self._rng, self._t
	local off = self._off
	if off then
		off.T += dt
		if off.T >= 0 then
			local a = off.T / off.For
			-- stutters, then goes
			self.Rig:SetLight(if a >= 1 then 0 elseif self._calm then 1 - a elseif math.noise(off.T * 22, 3.3) > a - 0.45 then 1 - a * 0.6 else 0.08)
		end
	end
	if self._few or dt <= 0 then
		return
	end
	local share = self._share
	local made = self._made
	if share <= 0.24 or made then
		local fx = self:_fx()
		-- smoke, from one of the holes
		local rate = if share > 0.24 then 0 elseif share > 0.1 then 5 else 9
		rate *= if self._calm then 0.5 else 1
		if fx.Rate ~= rate then
			fx.Rate = rate
			fx.Smoke.Rate = rate
			fx.Smoke.Enabled = rate > 0
		end
	end
	if share <= 0.49 and t >= self._nextSpark and not (off and off.T > off.For) then
		local worn = 1 - share / 0.49
		self._nextSpark = t + rng:NextNumber(0.7, 1.7) * (1.5 - worn)
		local at = self:_wound()
		local fx = self:_fx()
		fx.Holder.Position = at
		fx.Sparks:Emit(math.floor((3 + 8 * worn) * (if self._calm then 0.4 else 1)) + 1)
		if share <= 0.1 and not self._calm then
			-- an arc over the armour
			fx.A.WorldPosition = at
			fx.B.WorldPosition = self.Rig:GetChest() + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.8, 1.2), rng:NextNumber(-1, 1)) * self.Rig.Scale
			fx.Beam.CurveSize0, fx.Beam.CurveSize1 = rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.7, 0.7)
			fx.Beam.Enabled = true
			fx.ArcFor = 0.09
			if self._sound then
				self._sound("Zap", at, 0.3)
			end
		end
	elseif made then
		made.Holder.Position = self:_smokeAt()
	end
	local drip = self._marks.Belly2 or self._marks.Knee2
	if drip and drip.Drip and made and t >= (self._nextDrip or 0) then
		self._nextDrip = t + rng:NextNumber(0.25, 0.8)
		local joint = self.Rig._world[drip.Joint]
		if joint and not (off and off.T > 3) then
			made.Holder.Position = (joint * CFrame.new(drip.Drip.At * self.Rig.Scale)).Position
			made.Oil:Emit(1)
		end
	end
	if made and made.ArcFor > 0 then
		made.ArcFor -= dt
		if made.ArcFor <= 0 then
			made.Beam.Enabled = false
		end
	end
	if share <= 0.24 and not self._calm and off == nil then
		if self._flicker > 0 then
			self._flicker -= dt
			self.Rig:SetLight(if self._flicker > 0 then 0.15 else 1)
		elseif t >= self._nextFlicker then
			self._nextFlicker = t + rng:NextNumber(0.25, 2.2) * (if share <= 0.1 then 0.5 else 1)
			self._flicker = rng:NextNumber(0.04, 0.11)
		end
	end
end

function FightDamage:_smokeAt(): Vector3
	local w = self._wounds[#self._wounds]
	local joint = w and self.Rig._world[w.Joint]
	return if joint then (joint * CFrame.new(w.At * self.Rig.Scale)).Position else self.Rig:GetChest()
end

-- Whole again, for the next fight.
function FightDamage:Reset()
	self._share, self._stage, self._off, self._flicker = 1, 0, nil, 0
	table.clear(self._todo)
	for spot in table.clone(self._marks) do
		self:_remove(spot)
	end
	self._side = self._rng:NextNumber() < 0.5
	for part, transparency in self._gone do
		part.Transparency = transparency
	end
	table.clear(self._gone)
	self.Rig:SetLight(1)
	local fx = self._made
	if fx then
		fx.Smoke.Enabled, fx.Beam.Enabled, fx.Rate = false, false, 0
	end
end

function FightDamage:Destroy()
	for _, s in self._splinters do
		s.Part:Destroy()
	end
	for _, part in self._free do
		part:Destroy()
	end
	table.clear(self._splinters)
	table.clear(self._free)
	self._token:Destroy() -- the models may go now
	if self._made then
		self._made.Holder:Destroy()
		self._made = nil
	end
end

return FightDamage
