--!strict
-- RobotRig
-- Owner: Person 2 (Combat). Client-only visuals.
--
-- Builds a fighting robot from RobotAnimations (exported from the Blender rig in tools/blender) and plays
-- its animations with crossfades. Every body section shows one equipped component:
--   Skeleton = legs, hips and upper arms   Systems = torso and fists   Neuroptics = head and visor
--   Wiring   = glowing cables and core     Shell   = chest plate and shoulder armour
-- A component with a DefinitionId shows its own model (Shared.PartModels: shape, variant, mutation, wear);
-- one without shows the plain rig coloured by rarity (statues, tests).
-- Parts are anchored and moved with BulkMoveTo each frame: no physics, no Motor6D replication.
--
--   local rig = RobotRig.new(visual, { Scale = 1.5, Tint = color?, Name = "...", Detail = 1 })
--     Detail 0..1: how many of each part's pieces to build (background robots use fewer)
--   rig:SetStride(speed)             0..1: legs walk under any animation while the robot moves
--   rig:SetBase(cframe)            ground position, facing along LookVector
--   rig:Play("Jab", { Speed = 1 })  one-shots return to Idle; KO and Defeat hold their last pose
--   rig:Step(dt)                    advance and draw
--   rig:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.RobotAnimations) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local PartModels = require(script.Parent.Parent.PartModels)

local P = CombatConfig.Presentation
local HOLD = { KO = true, Defeat = true }
local DEFAULT_FADE = 0.08
local SLIM = Vector3.new(0.58, 1, 0.58)
local LEGS = { "ThighL", "ThighR", "ShinL", "ShinR" }
local STRIDE_RESPONSE = 9 -- how fast the legs pick up or stop walking

-- Precompute key poses as CFrames (rotation only) and root offsets as Vector3.
local function quatCFrame(q: { number }): CFrame
	return CFrame.new(0, 0, 0, q[2], q[3], q[4], q[1])
end

local ANIMS: { [string]: any } = {}
for name, anim in Data.Animations do
	local tracks = {}
	for part, keys in anim.Tracks do
		local list = table.create(#keys)
		for i, q in keys do
			list[i] = quatCFrame(q)
		end
		tracks[part] = list
	end
	local root = table.create(#anim.Root)
	for i, r in anim.Root do
		root[i] = Vector3.new(r[1], r[2], r[3])
	end
	ANIMS[name] = { Name = name, Loop = anim.Loop, Times = anim.Times, Length = anim.Times[#anim.Times], Tracks = tracks, Root = root }
end

local function v3(t: { number }, scale: number): Vector3
	return Vector3.new(t[1], t[2], t[3]) * scale
end

local function rarityColor(rarity: any): Color3?
	if type(rarity) ~= "string" then
		return nil
	end
	local config = ReplicatedStorage:FindFirstChild("Config")
	local rarities = config and config:FindFirstChild("Rarities")
	if rarities and rarities:IsA("ModuleScript") then
		local ok, list = pcall(require, rarities)
		if ok and type(list) == "table" and type(list[rarity]) == "table" and typeof(list[rarity].Color) == "Color3" then
			return list[rarity].Color
		end
	end
	return P.RarityColors[rarity]
end

-- Colour of each category's parts and of the glowing pieces.
local function palette(visual: any, tint: Color3?): ({ [string]: Color3 }, Color3)
	local metal, dark = P.Colors.Metal, P.Colors.DarkMetal
	local colors = { Skeleton = dark, Systems = metal, Neuroptics = dark, Wiring = metal, Shell = metal }
	local glow = Color3.fromRGB(80, 220, 255)
	if tint then
		colors.Shell = tint
		colors.Systems = metal:Lerp(tint, 0.25)
		glow = tint:Lerp(Color3.new(1, 1, 1), 0.35)
		return colors, glow
	end
	if type(visual) == "table" then
		for category, base in colors do
			local c = rarityColor(type(visual[category]) == "table" and visual[category].Rarity)
			if c then
				colors[category] = if category == "Shell" then c else base:Lerp(c, 0.3)
			end
		end
		local wiring = rarityColor(type(visual.Wiring) == "table" and visual.Wiring.Rarity)
		if wiring then
			glow = wiring:Lerp(Color3.new(1, 1, 1), 0.25)
		end
	end
	return colors, glow
end

local RobotRig = {}
RobotRig.__index = RobotRig
RobotRig.Animations = ANIMS

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function RobotRig.new(visual: any, options: any?)
	local opts = options or {}
	local scale = opts.Scale or P.RigScale
	local self = setmetatable({}, RobotRig)
	self.Scale = scale
	self._direct = opts.Direct == true -- inside a ViewportFrame: BulkMoveTo is for the workspace
	self.Model = Instance.new("Model")
	self.Model.Name = opts.Name or "CombatRobot"
	local colors, glow = palette(visual, opts.Tint)
	self.GlowColor = glow

	self._joints = {} -- ordered (parents first): { Name, Parent, Joint, Offset, Part }
	self._byName = {}
	self._parts = {}
	self._glow = {}
	self._ownGlow = {} :: { [BasePart]: Color3 }
	local modelled: { [string]: any } = {}
	if type(visual) == "table" and opts.Tint == nil then
		for category in colors do
			local look = visual[category]
			if type(look) == "table" and PartModels.has(look.DefinitionId) then
				modelled[category] = look
			end
		end
	end
	for _, spec in Data.Parts do
		-- Under a modelled part only a slim inner frame shows.
		local own = modelled[spec.Category] ~= nil
		local size = if own then v3(spec.Size, scale) * SLIM else v3(spec.Size, scale)
		local part = newPart(spec.Name, size, if own then P.Colors.DarkMetal else colors[spec.Category], if own then Enum.Material.Metal else Enum.Material.DiamondPlate, self.Model)
		local joint = { Name = spec.Name, Parent = spec.Parent, Joint = v3(spec.Joint, scale), Offset = v3(spec.Offset, scale), Part = part }
		table.insert(self._joints, joint)
		self._byName[spec.Name] = joint
	end
	self._decor = {}
	for _, spec in Data.Decor do
		if modelled[spec.Category] then
			continue
		end
		local color = if spec.Glow then glow else colors[spec.Category]
		local part = newPart(spec.Name, v3(spec.Size, scale), color, if spec.Glow then Enum.Material.Neon else Enum.Material.Metal, self.Model)
		table.insert(self._decor, { Parent = spec.Parent, Offset = v3(spec.Offset, scale), Part = part })
		if spec.Glow then
			table.insert(self._glow, part)
		end
	end
	local wiringGlow: Color3? = nil
	for category, look in modelled do
		for _, piece in PartModels.pieces(look, opts.Detail) do
			local joint = self._byName[piece.Joint]
			local part, offset = PartModels.make(piece, scale)
			part.Parent = self.Model
			table.insert(self._decor, { Parent = piece.Joint, Local = CFrame.new(joint.Offset) * offset, Part = part })
			if piece.Role == "g" then
				table.insert(self._glow, part)
				self._ownGlow[part] = part.Color
				if category == "Wiring" then
					wiringGlow = wiringGlow or part.Color
				end
			end
		end
	end
	self.GlowColor = wiringGlow or glow
	for _, j in self._joints do
		table.insert(self._parts, j.Part)
	end
	for _, d in self._decor do
		table.insert(self._parts, d.Part)
	end
	self.Model.PrimaryPart = self._byName.Torso.Part
	self._cframes = table.create(#self._parts)
	self._world = {}

	self.Base = CFrame.new()
	self.Offset = Vector3.zero -- extra local offset (knockback), in the rig's own space
	self._current = nil
	self._time = 0
	self._speed = 1
	self._fade = 0
	self._fadeTime = 0
	self._from = nil -- pose snapshot we are fading from
	self._pose = { Rot = {}, Root = Vector3.zero }
	self._walkPose = { Rot = {}, Root = Vector3.zero }
	self._strideTarget, self._strideNow, self._strideTime = 0, 0, 0
	self:Play("Idle", { Fade = 0 })
	self.Model.Parent = opts.Parent or workspace
	self:Step(0)
	return self
end

-- Fixes an extra piece (gloves, a belt...) to a body part; `offset` is from that part's middle, in studs.
-- The rig moves and destroys it.
function RobotRig:AddPart(parentName: string, part: BasePart, offset: CFrame)
	local joint = self._byName[parentName]
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = self.Model
	table.insert(self._decor, { Parent = parentName, Local = CFrame.new(joint.Offset) * offset, Part = part })
	table.insert(self._parts, part)
end

function RobotRig:SetBase(cframe: CFrame)
	self.Base = cframe
end

function RobotRig:GetPart(name: string): BasePart?
	local j = self._byName[name]
	return j and j.Part
end

-- World position of the chest, for effects.
function RobotRig:GetChest(): Vector3
	local cf = self._world.Torso
	return if cf then (cf * CFrame.new(0, 1 * self.Scale, -0.8 * self.Scale)).Position else self.Base.Position
end

function RobotRig:GetHead(): Vector3
	local cf = self._world.Head
	return if cf then (cf * CFrame.new(0, 1.5 * self.Scale, 0)).Position else self.Base.Position
end

function RobotRig:SetGlow(color: Color3?)
	for _, part in self._glow do
		part.Color = color or self._ownGlow[part] or self.GlowColor
	end
end

function RobotRig:Playing(): string?
	return self._current and self._current.Name
end

function RobotRig:Play(name: string, options: any?)
	local anim = ANIMS[name]
	if anim == nil then
		return
	end
	local opts = options or {}
	if self._current then
		self._from = { Rot = table.clone(self._pose.Rot), Root = self._pose.Root }
		self._fadeTime = opts.Fade or DEFAULT_FADE
		self._fade = 0
	end
	self._current = anim
	self._time = 0
	self._speed = opts.Speed or 1
end

-- Length of an animation in seconds at speed 1 (0 if unknown).
function RobotRig.Length(name: string): number
	local anim = ANIMS[name]
	return if anim then anim.Length else 0
end

local function smooth(a: number): number
	return a * a * (3 - 2 * a)
end

local function sample(anim: any, t: number, out: any)
	local times = anim.Times
	local n = #times
	local i = 1
	while i < n and times[i + 1] <= t do
		i += 1
	end
	if i >= n then
		for part, keys in anim.Tracks do
			out.Rot[part] = keys[n]
		end
		out.Root = anim.Root[n]
		return
	end
	local a = smooth(math.clamp((t - times[i]) / (times[i + 1] - times[i]), 0, 1))
	for part, keys in anim.Tracks do
		out.Rot[part] = keys[i]:Lerp(keys[i + 1], a)
	end
	out.Root = anim.Root[i]:Lerp(anim.Root[i + 1], a)
end

function RobotRig:Step(dt: number)
	local anim = self._current
	if anim then
		self._time += dt * self._speed
		if self._time >= anim.Length then
			if anim.Loop then
				self._time %= math.max(anim.Length, 1e-3)
			elseif not HOLD[anim.Name] then
				self:Play("Idle", { Fade = 0.15 })
				anim = self._current
			end
		end
		sample(anim, math.min(self._time, anim.Length), self._pose)
	end
	if self._from then
		self._fade += dt
		local w = if self._fadeTime > 0 then math.clamp(self._fade / self._fadeTime, 0, 1) else 1
		if w >= 1 then
			self._from = nil
		else
			for part, rot in self._pose.Rot do
				local from = self._from.Rot[part]
				if from then
					self._pose.Rot[part] = from:Lerp(rot, w)
				end
			end
			self._pose.Root = self._from.Root:Lerp(self._pose.Root, w)
		end
	end
	self:_stride(dt)
	self:_draw()
end

-- How fast the robot is moving over the ground, 0 (standing) .. 1 (walking) .. more (running).
function RobotRig:SetStride(speed: number)
	self._strideTarget = math.max(0, speed)
end

-- Blends the walk cycle's legs under whatever the upper body is doing.
function RobotRig:_stride(dt: number)
	local s = self._strideNow + (self._strideTarget - self._strideNow) * (1 - math.exp(-STRIDE_RESPONSE * dt))
	self._strideNow = s
	local name = self._current and self._current.Name
	if s < 0.02 or name == "KO" or name == "Defeat" or name == "Walk" then
		return
	end
	local walk = ANIMS.Walk
	self._strideTime = (self._strideTime + dt * math.clamp(s, 0.6, 2.4)) % walk.Length
	sample(walk, self._strideTime, self._walkPose)
	local w = math.min(1, s)
	for _, leg in LEGS do
		local rot, walkRot = self._pose.Rot[leg], self._walkPose.Rot[leg]
		if rot and walkRot then
			self._pose.Rot[leg] = rot:Lerp(walkRot, w)
		end
	end
	self._pose.Root += Vector3.new(0, self._walkPose.Root.Y * w, 0)
end

function RobotRig:_draw()
	local base = self.Base * CFrame.new(self.Offset)
	local world = self._world
	local rootOffset = self._pose.Root * self.Scale
	local cframes = self._cframes
	local i = 0
	for _, j in self._joints do
		local parent = if j.Parent then world[j.Parent] else base
		local position = if j.Parent then j.Joint else j.Joint + rootOffset
		local cf = parent * CFrame.new(position) * (self._pose.Rot[j.Name] or CFrame.identity)
		world[j.Name] = cf
		i += 1
		cframes[i] = cf * CFrame.new(j.Offset)
	end
	for _, d in self._decor do
		i += 1
		cframes[i] = world[d.Parent] * (d.Local or CFrame.new(d.Offset))
	end
	if self._direct then
		for n, part in self._parts do
			part.CFrame = cframes[n]
		end
		return
	end
	workspace:BulkMoveTo(self._parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function RobotRig:Destroy()
	self.Model:Destroy()
	self._current = nil
end

return RobotRig
