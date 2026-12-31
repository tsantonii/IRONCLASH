--!strict
-- RobotRig
-- Owner: Person 2 (Combat). Client-only visuals.
--
-- Builds a fighting robot from RobotAnimations (exported from the Blender rig in tools/blender) and plays
-- its animations. How it gets from pose to pose, its weight, its feet: Shared.Combat.RobotMotion. Every body section shows one equipped component:
--   Skeleton = legs, hips and upper arms   Systems = torso and fists   Neuroptics = head and visor
--   Wiring   = glowing cables and core     Shell   = chest plate and shoulder armour
-- A campaign character with a modelled body (Shared.Combat.MeshRobots) wears that instead of parts and gear.
-- Components with a DefinitionId show their own models on one mechanical frame (Shared.PartMeshes: variant, mutation,
-- wear); until those have arrived, or where meshes can't be made, the look built from blocks (Shared.PartModels).
-- One without shows the plain rig coloured by rarity (statues, tests).
-- Parts are anchored and moved with BulkMoveTo each frame: no physics, no Motor6D replication.
--
--   local rig = RobotRig.new(visual, { Scale = 1.5, Tint = color?, Name = "...", Detail = 1 })
--     Detail 0..1: below 1 the light models, and fewer pieces of a block-built look (background robots); from 0.5 up a
--     robot in the world also shows its parts' effects (Shared.PartAura)
--     Heavy = true: walks and runs like a heavy machine (RobotMotion's Gait), looks about when it stands, and calls
--     rig.OnStep(position, strength) each time a foot lands
--     Plain = true: a player's robot keeps the look built from blocks. Humble = true: it never takes another robot's
--     mesh memory; rig.Short says that it had to stay plain.
--     Wait = true: a modelled robot stays unseen until its body has arrived (rig.Ready), instead of
--     showing its block-built look first. For pictures; if there is no body to be had, that look appears after all.
--   rig:SetStride(speed)             not needed any more: a robot steps by itself when its base is moved
--   rig:SetMass(0..1)                how heavily it moves (a campaign character's own unless set)
--   rig:LookAt(position?)            the head follows this point while the move allows it
--   rig:Lunge(studs, contact, seconds)   steps into a punch: this much closer at `contact`, then back
--   rig:Push(position, direction, power, "Head" | "Body" | "Guard")   a blow, over whatever is playing
--   rig:Fist(anim) -> position, velocity   the hand (or foot, or head) that strikes in this move
--   rig.OnFoot = fn(position, strength)    a foot came down
--   rig:SetBase(cframe)            ground position, facing along LookVector
--   rig:Play("Jab", { Speed = 1 })  one-shots return to Idle; KO, Defeat and cosmetic scenes hold their last pose
--     also plays Shared.Combat.CosmeticAnimations (emotes, KO finishers, victory scenes) by cosmetic id
--   rig:IsDown()                    knocked out, whichever way it went down
--   RobotRig.Sample(name, seconds, pose)   any animation's pose, for something else than this rig
--   rig:Taunt() -> boolean          a campaign character's own taunt; false when this robot has none
--   rig:Step(dt)                    advance and draw
--   rig:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(script.Parent.RobotAnimations) :: any
local CharacterAnimations = require(script.Parent.CharacterAnimations)
local CosmeticAnimations = require(script.Parent.CosmeticAnimations)
local FightAnimations = require(script.Parent.FightAnimations) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local Characters = require(script.Parent.Characters)
local MeshRobots = require(script.Parent.MeshRobots)
local RobotGear = require(script.Parent.RobotGear)
local RobotMotion = require(script.Parent.RobotMotion)
local RobotClearance = require(script.Parent.RobotClearance)
local PartAura = require(script.Parent.Parent.PartAura)
local PartMeshes = require(script.Parent.Parent.PartMeshes)
local PartModels = require(script.Parent.Parent.PartModels)

local P = CombatConfig.Presentation
local DEFAULT_FADE = 0.16
local SLIM = Vector3.new(0.58, 1, 0.58)
local HOVERS = { Idle = true, Walk = true, Victory = true } -- a floating character's own versions already float
local HOVER_HEIGHT = 0.6
local ORBIT_SPEED = 1.1 -- radians a second

local SERVO_SPEED = 1.5 -- how fast the head and waist motors turn; they start and stop dead
local LOOKS = { 0, 0.55, -0.55, 0.28, -0.28 } -- where a standing robot looks, one after the other
local LIFT_MOST = 0.8 -- studs at scale 1 that a robot is put up at most to keep all of it out of the floor
local WATCH_MORE, WATCH_LESS = 14, 6 -- how quickly (per second) that sets in, and leaves off when the boots stand again
local LIFT_UP, LIFT_DOWN = 50, 16 -- how quickly it is put up, and let down again
local GIVE = 34 -- how quickly an arm gives way to the chest it touches (a spring that never swings past)
local ANKLE = Vector3.new(0, RobotMotion.AnkleY, 0)
local SIDES = { "L", "R" }
local ANKLE_MOST = 0.95 -- radians a boot turns against its shin
local ANKLE_PLANTED = 1.6 -- and one that stands on the floor under a deep knee
-- Moves whose feet glide over the floor: dances, and spins on the balls of the feet. In the others every foot stays where
-- it was put until it steps.
local SLIDES = { HeavySpin = true, TauntSpin = true, Emote_Moonwalk = true, Emote_RunningMan = true, Emote_Worm = true, Emote_Breakdance = true }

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
-- Hold: keeps its last pose. FullBody: the walk leaves the legs alone. Down: this one is knocked out.
for name, anim in ANIMS do -- the campaign characters have their own KO animations
	if string.sub(name, 1, 2) == "KO" then
		anim.Hold, anim.FullBody, anim.Down = true, true, true
	end
end
ANIMS.Defeat.Hold, ANIMS.Defeat.FullBody = true, true
for name, anim in CosmeticAnimations.Build(Data) do
	ANIMS[name] = anim
end
for name, anim in CharacterAnimations.Build(Data) do
	ANIMS[name] = anim
end
-- The fight's own moves, knock-outs and victories (tools/blender/combat), over the first versions in RobotAnimations.
for name, anim in CosmeticAnimations.Compile(Data, FightAnimations) do
	local move = FightAnimations[name]
	anim.Hold, anim.FullBody, anim.Cosmetic = move.Hold == true, move.Full == true, false
	anim.Fit, anim.Kind = move.Fit == true, move.Kind
	ANIMS[name] = anim
end
local lift = CosmeticAnimations.Ground(Data)
-- When each kind of blow lands, in seconds: these are the fight's own times (CombatPresenter's CONTACT) and must not move.
local STRIKES = { Jab = 4 / 30, Cross = 5 / 30, Heavy = 12 / 30, Titan = 16 / 30 }
local SHARP = { Emote_Robot = true, RustJabber_Idle = true, Chronos_Idle = true, Chronos_Taunt = true, Chronos_Victory = true } -- meant to stop dead
local function strikeOf(name: string): number?
	if string.sub(name, -6) == "_Heavy" then
		return STRIKES.Heavy
	end
	for move, at in STRIKES do
		if string.sub(name, 1, #move) == move then
			return at
		end
	end
	return nil
end
for name, anim in ANIMS do
	local strike = strikeOf(name)
	local kind = if strike then "Attack" elseif anim.Down or name == "Defeat" then "Fall" elseif anim.Loop then "Loop" else "Act"
	RobotMotion.Prepare(anim, anim.Kind or kind, strike, SHARP[name])
end
-- Each character's moves: the shared versions it was given, and over those its very own.
local OWN: { [string]: { [string]: string } } = {}
for id, character in Characters.List do
	local moves = table.clone(character.Moves)
	for move, name in CharacterAnimations.Moves[id] or {} do
		moves[move] = name
	end
	if ANIMS[id .. "_KO"] then -- a boss goes down its own way
		moves.KO = id .. "_KO"
	end
	OWN[id] = moves
end

-- Gear (Shared.Combat.RobotGear) in a character's colours.
local function gearPaint(character: any, role: string): (Color3, Enum.Material, number)
	if role == "g" then
		return character.Glow, Enum.Material.Neon, 0
	elseif role == "l" then
		return character.Glow:Lerp(Color3.new(1, 1, 1), 0.5), Enum.Material.Glass, 0.6
	elseif role == "c" then
		return character.Accent, Enum.Material.Fabric, 0
	elseif role == "k" then
		return character.Second, Enum.Material.Fabric, 0
	elseif role == "t" then
		return character.Second, Enum.Material.Metal, 0
	elseif role == "w" then
		return Color3.fromRGB(232, 226, 210), Enum.Material.SmoothPlastic, 0
	elseif role == "d" then
		return Color3.fromRGB(38, 38, 46), Enum.Material.Metal, 0
	end
	return character.Accent, Enum.Material.SmoothPlastic, 0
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
RobotRig.Strikes = STRIKES
RobotRig.Slides = SLIDES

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

-- Putting on a modelled body takes a few milliseconds: in pictures they do it one per frame, not a whole page at once.
local TURN_SECONDS = 0.012
local lastTurn, taken = 0, false
local function myTurn(): boolean
	if taken or os.clock() - lastTurn < TURN_SECONDS then
		return false
	end
	taken = true -- until the next frame, however long putting it on takes
	lastTurn = os.clock()
	task.delay(0, function()
		taken = false
	end)
	return true
end

local VIEW_HEIGHT = 6.4 -- a robot this tall fits a picture whose ViewScale is 1

function RobotRig.new(visual: any, options: any?)
	local opts = options or {}
	local character = if type(visual) == "table" then Characters.Get(visual.Character) else nil
	local scale = (opts.Scale or P.RigScale) * (if character then character.Scale else 1)
	local self = setmetatable({}, RobotRig)
	self.Character = character
	self._moves = if character then OWN[character.Id] else {}
	self._hover, self._orbit, self._watched, self._lift = 0, 0, 0, 0
	self.Scale = scale
	self._direct = opts.Direct == true -- inside a ViewportFrame
	local parent: Instance = opts.Parent or workspace
	if self._direct then
		-- Moving meshes straight inside a ViewportFrame costs about 5 ms a frame; in a WorldModel next to nothing.
		if parent:IsA("ViewportFrame") then
			local stage = parent:FindFirstChildOfClass("WorldModel")
			if stage == nil then
				stage = Instance.new("WorldModel")
				stage.Parent = parent
			end
			parent = stage :: Instance
		end
		self._stage = if parent:IsA("WorldRoot") then parent else parent:FindFirstAncestorWhichIsA("WorldRoot")
	end
	self.Model = Instance.new("Model")
	self.Model.Name = opts.Name or "CombatRobot"
	local colors, glow = palette(visual, opts.Tint)
	self.GlowColor = glow
	self.ArmourColor = if character then character.Accent else colors.Shell -- what breaks off it (FightDamage)
	self._skin = {} -- the worn meshes, for Surface: { Joint, Mesh, Offset, Grow, Part }

	self._joints = {} -- ordered (parents first): { Name, Parent, Joint, Offset, Part }
	self._byName = {}
	self._parts = {}
	self._glow = {}
	self._ownGlow = {} :: { [BasePart]: Color3 }
	local modelled: { [string]: any } = {}
	-- A modelled body replaces the parts and gear; the joints stay (unseen) for the animations and effects.
	-- Until it has arrived, the robot shows its original look.
	local wanted: string? = if character and opts.Tint == nil and MeshRobots.Has(visual.Character) then visual.Character else nil
	local meshId: string? = if wanted and MeshRobots.Get(wanted) and (opts.Wait ~= true or myTurn()) then wanted else nil
	if wanted == nil and type(visual) == "table" and opts.Tint == nil then
		for category in colors do
			local look = visual[category]
			if type(look) == "table" and (PartModels.has(look.DefinitionId) or MeshRobots.Has(look.DefinitionId)) then
				modelled[category] = look
			end
		end
	end
	-- The same for a player's robot: all its parts at once.
	local set = if next(modelled) and opts.Plain ~= true then PartMeshes.request(modelled, (opts.Detail or 1) < 1) else nil
	self.Short = set == nil and opts.Plain ~= true and next(modelled) ~= nil and MeshRobots.Works() -- a part failed a moment ago
	local dressed = meshId ~= nil or (set ~= nil and PartMeshes.ready(set) and (opts.Wait ~= true or myTurn()))
	local hidden = (wanted ~= nil or set ~= nil) and not dressed and opts.Wait == true
	self.Ready = not hidden
	for _, spec in Data.Parts do
		-- Under a modelled part only a slim inner frame shows.
		local own = modelled[spec.Category] ~= nil
		local size = if own then v3(spec.Size, scale) * SLIM else v3(spec.Size, scale)
		local part = newPart(spec.Name, size, if own then P.Colors.DarkMetal else colors[spec.Category], if own then Enum.Material.Metal else Enum.Material.DiamondPlate, self.Model)
		if dressed or hidden then
			part.Transparency = 1
			part.CastShadow = false
		end
		local joint = { Name = spec.Name, Parent = spec.Parent, Joint = v3(spec.Joint, scale), Offset = v3(spec.Offset, scale), Part = part }
		table.insert(self._joints, joint)
		self._byName[spec.Name] = joint
	end
	self._decor = {}
	for _, spec in Data.Decor do
		if dressed or hidden or modelled[spec.Category] then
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
	for category, look in if dressed or hidden then {} else modelled do
		for _, piece in PartModels.pieces(look, opts.Detail) do
			local joint = self._byName[piece.Joint]
			local part, offset = PartModels.make(piece, scale)
			if character and character.Paint and piece.Role == "p" then
				part.Color = part.Color:Lerp(character.Paint, 0.8)
			end
			part.Parent = self.Model
			local at = CFrame.new(joint.Offset) * offset
			local side = string.match(piece.Joint, "^Shin([LR])$")
			local boot = side and at.Y / scale < -0.9 and part.Size.Y / scale < 0.7
			table.insert(self._decor, { Parent = if boot then "Foot" .. side else piece.Joint, Local = at, Part = part })
			if piece.Role == "g" then
				table.insert(self._glow, part)
				self._ownGlow[part] = part.Color
				if category == "Wiring" then
					wiringGlow = wiringGlow or part.Color
				end
			end
		end
	end
	if character and not dressed and not hidden then
		for _, name in character.Gear do
			for _, piece in RobotGear.pieces(name) do
				local color, material, transparency = gearPaint(character, piece.Role)
				local part, offset = PartModels.make({
					Joint = piece.Joint, Shape = piece.Shape, Size = piece.Size, Offset = piece.Offset, Role = piece.Role,
					Color = color, Material = material, Transparency = transparency, Reflectance = 0,
				}, scale)
				part.Name = "Gear"
				part.Parent = self.Model
				local centre = CFrame.new(self._byName[piece.Joint].Offset)
				table.insert(self._decor, {
					Parent = piece.Joint, Local = centre * offset, Part = part,
					Centre = if piece.Orbit then centre else nil, Orbit = if piece.Orbit then offset else nil,
				})
				if piece.Role == "g" then
					table.insert(self._glow, part)
					self._ownGlow[part] = part.Color
				end
			end
		end
	end
	self.GlowColor = wiringGlow or glow
	local detail = opts.Detail or 1
	if not self._direct and detail >= 0.5 and next(modelled) then
		local places = {}
		for name, joint in self._byName do
			places[name] = joint.Part
		end
		PartAura.attach(places, modelled, scale, if detail >= 0.8 then 1 else 0.5)
	end
	for _, j in self._joints do
		table.insert(self._parts, j.Part)
	end
	for _, d in self._decor do
		table.insert(self._parts, d.Part)
	end
	self.Model.PrimaryPart = self._byName.Torso.Part
	self._size = if character then character.Scale else 1
	self.ViewScale = math.max(1, self._size) -- pictures of this robot: the camera this many times further away
	self._humble = opts.Humble == true
	self._looks = modelled
	if meshId then
		self:_wear(meshId)
	elseif set and dressed then
		self:_wearParts(set)
	end
	self._cframes = table.create(#self._parts)
	self._world = {}
	self._careful = (opts.Detail or 1) >= 0.5 -- far away nobody sees an arm touch a chest
	self._room = { L = { X = Vector3.zero, V = Vector3.zero, Want = Vector3.zero }, R = { X = Vector3.zero, V = Vector3.zero, Want = Vector3.zero } } -- how far each arm has given way
	self._armJoints = { L = {}, R = {} }

	self.Base = CFrame.new()
	self.Offset = Vector3.zero -- extra local offset (knockback), in the rig's own space
	self._current = nil
	self._time = 0
	self._speed = 1
	self._pose = { Rot = {}, Root = Vector3.zero }
	self._first = { Rot = {}, Root = Vector3.zero }
	self._idleTime = math.random() * 3
	self._ending = 0 -- seconds left of a move that is already easing back into the stance
	self._motion = RobotMotion.new()
	self._motion.Mass = math.clamp((self._size - 0.94) / 0.24 * 0.9 + 0.12, 0, 1)
	local walk = ANIMS[self._moves.Walk or "Walk"]
	self._motion.LiftStyle = if walk and walk.Name == "WalkStomp" then 1.8 else 1
	self.OnFoot = nil :: ((Vector3, number) -> ())?
	self._heavy = if opts.Heavy then { Look = 0, Want = 0, Wait = 1 } else nil
	self._motion.Ankles = self._boots == true
	for _, d in self._decor do
		if string.sub(d.Parent, 1, 4) == "Foot" then
			self._motion.Ankles = true
		end
	end
	self._motion.Heavy = opts.Heavy == true
	if self._motion.Heavy and character == nil then
		self._motion.Mass = 0.75
	end
	self.OnStep = nil :: ((Vector3, number) -> ())?
	self:Play("Idle", { Fade = 0 })
	self.Model.Parent = parent
	self:Step(0)
	if not dressed and (wanted or set) then -- last: what it waits for may be there already, and then it is put on at once
		self:_await(wanted, set, if hidden then function() return RobotRig.new(visual, { Scale = opts.Scale, Direct = true, Parent = Instance.new("Folder"), Detail = opts.Detail }) end else nil)
	end
	return self
end

-- Swaps the original look for the modelled body as soon as that has arrived.
-- `plain` makes this robot in its original look, for one that was waiting unseen when no body can be had.
function RobotRig:_await(id: string?, set: any, plain: (() -> any)?)
	local original = table.clone(self._decor)
	task.spawn(function()
		local function wanted(): boolean
			return not self._destroyed and self.Model.Parent ~= nil
		end
		local function load(): boolean
			return if id then MeshRobots.Load(id, wanted, self._humble) ~= nil else PartMeshes.load(set, wanted, self._humble)
		end
		local here = load()
		if not here and set and not set.Lite and wanted() then -- no room for the full model
			set = PartMeshes.request(self._looks, true) or set
			here = load()
		end
		while (plain or set) and here and not self._destroyed and not myTurn() do
			task.wait()
			here = load() -- still there, as a rule
		end
		if self._destroyed then
			return
		elseif not here then
			self.Short = true
			if plain and self.Model.Parent then
				self:_become(plain())
			end
			return
		end
		local gone = {}
		for _, d in original do
			gone[d.Part] = true
			d.Part:Destroy()
		end
		local function kept(list: { any }, part: (any) -> BasePart): { any }
			local left = {}
			for _, item in list do
				if not gone[part(item)] then
					table.insert(left, item)
				end
			end
			return left
		end
		self._decor = kept(self._decor, function(d) return d.Part end)
		self._parts = kept(self._parts, function(p) return p end)
		self._glow = kept(self._glow, function(p) return p end)
		table.clear(self._cframes) -- as many as there are parts, never more
		for _, joint in self._joints do
			joint.Part.Transparency = 1
			joint.Part.CastShadow = false
		end
		if id then
			self:_wear(id)
		else
			self:_wearParts(set)
		end
		self:_draw(0, true)
		self.Ready = true
	end)
end

-- Takes over the parts of another, freshly made rig of the same robot.
function RobotRig:_become(other: any)
	for _, part in self._parts do
		part:Destroy()
	end
	for _, field in { "_joints", "_byName", "_parts", "_glow", "_ownGlow", "_decor", "_skin", "_cframes", "_boots", "_clearance", "GlowColor", "ViewScale" } do
		self[field] = other[field]
	end
	for _, part in self._parts do
		part.Parent = self.Model
	end
	self.Model.PrimaryPart = self._byName.Torso.Part
	self._motion.Ankles = other._motion.Ankles
	other:Destroy()
	self:_draw(0, true)
	self.Ready = true
end

-- Puts on a modelled body that is loaded.
function RobotRig:_wear(id: string)
	local body = MeshRobots.Get(id)
	if body == nil then
		return
	end
	for name, joint in body.Joints do
		self._byName[name].Joint = joint * self.Scale
	end
	for i, piece in body.Pieces do
		local part = piece.Part:Clone()
		if i == 1 then
			MeshRobots.Hold(id, part)
		end
		part.Size = piece.Size * self.Scale
		part.Parent = self.Model
		table.insert(self._decor, { Parent = piece.Joint, Local = CFrame.new(piece.Centre * self.Scale), Part = part })
		table.insert(self._parts, part)
		table.insert(self._skin, { Joint = piece.Joint, Mesh = piece.Mesh, Offset = CFrame.new(piece.Centre), Grow = 1, Part = part })
		if part.Material == Enum.Material.Neon then
			table.insert(self._glow, part)
			self._ownGlow[part] = part.Color
		end
	end
	self._clearance = if body.Shape then RobotClearance.new({ body.Shape }) else nil
	self.GlowColor = body.Glow
	local float = if self.Character and self.Character.Float then 1 else 0 -- room above a robot that hangs in the air
	self.ViewScale = math.max(1, self._size * (body.Height + float) / VIEW_HEIGHT)
	self._boots = true
	if self._motion then
		self._motion.Ankles = true
	end
end

-- Puts on a player's modelled parts, which are loaded.
function RobotRig:_wearParts(set: any)
	for name, at in PartMeshes.Joints do
		self._byName[name].Joint = at * self.Scale
	end
	local top = 0
	for _, piece in PartMeshes.pieces(set) do
		local part = piece.Part
		local offset = piece.Offset
		top = math.max(top, PartMeshes.Rest[piece.Joint].Y + offset.Position.Y + part.Size.Y / 2)
		part.Size *= self.Scale
		part.Parent = self.Model
		table.insert(self._skin, { Joint = piece.Joint, Mesh = piece.Mesh, Offset = offset, Grow = piece.Grow, Part = part })
		table.insert(self._decor, { Parent = piece.Joint, Local = offset.Rotation + offset.Position * self.Scale, Part = part })
		table.insert(self._parts, part)
		if piece.Glow then
			table.insert(self._glow, part)
			self._ownGlow[part] = part.Color
		end
	end
	local shapes = {}
	for _, id in set.Ids do
		local body = MeshRobots.Get(id)
		if body and body.Shape then
			table.insert(shapes, body.Shape)
		end
	end
	self._clearance = if #shapes > 0 then RobotClearance.new(shapes) else nil
	self.GlowColor = PartMeshes.glow(set) or self.GlowColor
	self.ViewScale = math.max(1, self._size * (top + 0.2) / VIEW_HEIGHT)
	self._boots = true
	if self._motion then
		self._motion.Ankles = true
	end
end

-- Puts the robot on the floor when any piece of it would be in it: a boot in a deep crouch, a shoulder of one lying down.
function RobotRig:_ground(base: CFrame, count: number, dt: number, jump: boolean)
	local lift = math.min(self._clearance:Below(self._world, self.Scale, base.Position.Y), LIFT_MOST * self.Scale) * self._watched
	-- Up nearly at once, down without haste: a boot that turns over does not make the whole body hop.
	lift = if jump then lift else self._lift + (lift - self._lift) * (1 - math.exp(-(if lift > self._lift then LIFT_UP else LIFT_DOWN) * dt))
	self._lift = lift
	if lift < 1e-3 then
		return
	end
	local up = Vector3.new(0, lift, 0)
	for name, cf in self._world do
		self._world[name] = cf + up
	end
	for i = 1, count do
		self._cframes[i] += up
	end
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
	self._tone = color
	local light = self._light or 1
	for _, part in self._glow do
		local c = color or self._ownGlow[part] or self.GlowColor
		part.Color = if light < 1 then Color3.new(0.05, 0.05, 0.06):Lerp(c, light) else c
	end
end

-- How bright its lights burn, 1 = as always, 0 = out. Keeps whatever colour SetGlow gave them.
function RobotRig:SetLight(light: number)
	if self._light ~= light then
		self._light = light
		self:SetGlow(self._tone)
	end
end

-- The clip this robot plays for a move ("Heavy" -> "HeavySpin").
function RobotRig:ClipOf(move: string): string
	return self._moves[move] or move
end

local function boxHit(half: Vector3, from: Vector3, direction: Vector3): number?
	local near, far = 0, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local o, d, h = (from :: any)[axis], (direction :: any)[axis], (half :: any)[axis]
		if math.abs(d) < 1e-5 then
			if math.abs(o) > h then
				return nil
			end
		else
			local a, b = (-h - o) / d, (h - o) / d
			near, far = math.max(near, math.min(a, b)), math.min(far, math.max(a, b))
		end
	end
	return if near <= far then near else nil
end

-- Where a line meets what the robot wears: `from` and `direction` in the joint's space, in studs at scale 1. Gives the
-- point, the way the surface faces there, and its colour.
function RobotRig:Surface(jointName: string, from: Vector3, direction: Vector3): (Vector3?, Vector3?, Color3?)
	local best: number, point: Vector3?, normal: Vector3?, color: Color3? = math.huge, nil, nil, nil
	for _, skin in self._skin do
		if skin.Joint == jointName and skin.Mesh then
			pcall(function() -- (the mesh may be gone)
				local offset: CFrame, grow = skin.Offset, skin.Grow or 1
				local o, d = offset:PointToObjectSpace(from) / grow, offset:VectorToObjectSpace(direction) / grow
				local face, at = skin.Mesh:RaycastLocal(o, d)
				if face and at then
					local world = offset * (at * grow)
					local far = (world - from).Magnitude
					if far < best then
						local v = skin.Mesh:GetFaceVertices(face)
						local a, b, c = skin.Mesh:GetPosition(v[1]), skin.Mesh:GetPosition(v[2]), skin.Mesh:GetPosition(v[3])
						local n = (b - a):Cross(c - a)
						n = if n.Magnitude > 1e-8 then offset:VectorToWorldSpace(n.Unit) else -direction.Unit
						best, point, normal = far, world, if n:Dot(direction) > 0 then -n else n
						local ids = skin.Mesh:GetFaceColors(face)
						local paint, tint = if ids[1] then skin.Mesh:GetColor(ids[1]) else nil, skin.Part.Color
						color = if skin.Part.Material == Enum.Material.Neon then nil -- a light has no paint
							elseif paint then Color3.new(paint.R * tint.R, paint.G * tint.G, paint.B * tint.B) else tint
					end
				end
			end)
		end
	end
	if point then
		return point, normal, color
	end
	if next(self._skin) == nil then -- built from blocks
		local joint = self._byName[jointName]
		local function try(part: BasePart, at: CFrame)
			if part.Transparency >= 0.9 then
				return
			end
			local t = boxHit(part.Size / 2, at:PointToObjectSpace(from * self.Scale), at:VectorToObjectSpace(direction * self.Scale))
			if t and t * direction.Magnitude < best then
				best, point, normal, color = t * direction.Magnitude, from + direction * t, -direction.Unit, part.Color
			end
		end
		try(joint.Part, CFrame.new(joint.Offset))
		for _, d in self._decor do
			if d.Parent == jointName and not d.Orbit and not d.Loose then
				try(d.Part, d.Local or CFrame.new(d.Offset))
			end
		end
	end
	return point, normal, color
end

-- Puts a small piece on a joint, in the joint's space (studs at scale 1), until TakeOff(part).
function RobotRig:PutOn(jointName: string, part: BasePart, at: CFrame, glows: boolean?): any
	part.Size *= self.Scale
	part.Parent = self.Model
	local entry = { Parent = jointName, Local = at.Rotation + at.Position * self.Scale, Part = part, Loose = true }
	table.insert(self._decor, entry)
	table.insert(self._parts, part)
	if glows then -- burns and goes out with the robot's own lights
		self._ownGlow[part] = part.Color
		table.insert(self._glow, part)
		if self._light and self._light ~= 1 then
			self:SetGlow(self._tone)
		end
	end
	return entry
end

function RobotRig:TakeOff(part: BasePart)
	for i, d in self._decor do
		if d.Part == part then
			table.remove(self._decor, i)
			break
		end
	end
	for _, list in { self._parts, self._glow } do
		local at = table.find(list, part)
		if at then
			table.remove(list, at)
		end
	end
	table.clear(self._cframes)
	self._ownGlow[part] = nil
	part:Destroy()
end

-- Small loose-looking pieces of the block-built look that can break off: { Part }.
function RobotRig:SmallPieces(): { BasePart }
	local list = {}
	local limit = 0.85 * self.Scale
	for _, d in self._decor do
		local size = d.Part.Size
		if not d.Loose and not d.Part:IsA("MeshPart") and d.Part.Material ~= Enum.Material.Neon and math.max(size.X, size.Y, size.Z) < limit and d.Part.Transparency < 0.5 then
			table.insert(list, d.Part)
		end
	end
	return list
end

function RobotRig:Playing(): string?
	return self._current and (if self._ending > 0 then self._was else self._name)
end

function RobotRig:SetMass(mass: number)
	self._motion.Mass = math.clamp(mass, 0, 1)
end

function RobotRig:LookAt(at: Vector3?)
	self._motion.LookAt = at
end

function RobotRig:Lunge(studs: number, contact: number, seconds: number)
	self._lunge = { Far = studs / self.Scale, T = 0, Contact = contact, For = seconds }
end

function RobotRig:Push(position: Vector3, direction: Vector3, power: number, where: string)
	local base = self.Base * CFrame.new(self.Offset + Vector3.new(0, 0, self._stepIn or 0))
	self._motion:Push(base:PointToObjectSpace(position) / self.Scale, base:VectorToObjectSpace(direction), power, where)
end

function RobotRig:Jolt(power: number)
	self._motion:Jolt(power)
end

-- What strikes in a move: a part and the point on it, in rig units.
local function striker(name: string, move: string): (string, Vector3)
	local fist = Vector3.new(0, -1.1, 0)
	if name == "HeavyKick" then
		return "ShinR", Vector3.new(0, -1.15, -0.3)
	elseif name == "HeavyHeadbutt" then
		return "Head", Vector3.new(0, 0.7, -0.6)
	elseif move == "Cross" then
		return "ForearmL", fist
	end
	return "ForearmR", fist
end

function RobotRig:Fist(move: string): (Vector3, Vector3)
	local anim = ANIMS[self._moves[move] or move]
	local part, point = striker(if anim then anim.Name else move, move)
	local now = self._world[part]
	if now == nil then
		return self.Base.Position, Vector3.zero
	end
	local before = self._before and self._before[part] or now
	local at = now * (point * self.Scale)
	return at, (at - before * (point * self.Scale)) / math.max(self._beforeFor or 1, 1e-3)
end

-- How far in front of the robot's middle the striking hand is when a move lands, in studs.
function RobotRig:ReachOf(move: string): number
	local anim = ANIMS[self._moves[move] or move]
	if anim == nil or anim.Strike == nil then
		return 0
	end
	local cache = self._reach or {}
	self._reach = cache
	if cache[anim.Name] == nil then
		local pose: any = { Rot = {}, Root = Vector3.zero }
		RobotMotion.Sample(anim, anim.Strike, pose)
		local part, point = striker(anim.Name, move)
		local world: { [string]: CFrame } = {}
		for _, j in self._joints do
			local parent = if j.Parent then world[j.Parent] else CFrame.new(pose.Root * self.Scale)
			world[j.Name] = parent * CFrame.new(j.Joint) * (pose.Rot[j.Name] or CFrame.identity)
		end
		cache[anim.Name] = -(world[part] * (point * self.Scale)).Z
	end
	return cache[anim.Name]
end

function RobotRig:Taunt(): boolean
	if self._moves.Taunt == nil then
		return false
	end
	self:Play("Taunt", { Fade = 0.12 })
	return true
end

-- How long this robot's version of a move takes, in seconds.
function RobotRig:MoveLength(name: string): number
	return RobotRig.Length(self._moves[name] or name)
end

function RobotRig:IsDown(): boolean
	return self._current ~= nil and self._current.Down == true
end

function RobotRig:Play(name: string, options: any?)
	-- A character plays its own version; everyone else keeps calling it by the usual name (Playing() too).
	local anim = ANIMS[self._moves[name] or name]
	if anim == nil then
		return
	end
	local opts = options or {}
	self._ending = 0
	self:_begin(anim, name, opts.Fade or DEFAULT_FADE, opts.Speed or 1)
end

local function sample(anim: any, t: number, pose: any)
	RobotMotion.Sample(anim, t, pose)
	if anim.Fit then
		pose.Root += Vector3.new(0, lift(pose.Rot), 0)
	elseif anim.Up and not anim.Down then
		-- Its keys stand on the ground; so does everything in between. In the air it follows the keys alone.
		local times, i = anim.Times, 1
		while i < #times - 1 and times[i + 1] <= t do
			i += 1
		end
		local a, b = anim.Up[i], anim.Up[i + 1] or anim.Up[i]
		local s = if times[i + 1] then math.clamp((t - times[i]) / (times[i + 1] - times[i]), 0, 1) else 0
		local up = math.max(if anim.Loop then -0.15 else 0, a + (b - a) * s * s * (3 - 2 * s)) -- (a kneeling robot settles a little: its knee is rounder than the box)
		local much = math.clamp(1 - math.max(up, 0) / 0.5, 0, 1)
		if much > 0 then
			pose.Root += Vector3.new(0, (up + lift(pose.Rot) - pose.Root.Y) * much, 0)
		end
	end
end

-- Starts a move. It plays from its first moment on; only what was left of the last one fades, with the speed it had. A
-- blow must be itself by the time it lands, so its fade ends before that.
function RobotRig:_begin(anim: any, name: string, seconds: number, speed: number)
	local resting = name == "Idle"
	self._current = anim
	self._name = name
	self._time = if resting then self._idleTime % math.max(anim.Length, 1e-3) else 0
	self._speed = speed
	if seconds > 0 then
		if anim.Strike then
			seconds = math.clamp(anim.Strike * 0.8, 0.1, 0.24)
		else
			seconds = math.max(seconds, if resting then 0.26 elseif anim.Down then 0.2 else 0.13)
		end
		sample(anim, self._time, self._first)
	end
	self._motion:Blend(self._first, seconds)
end

-- Length of an animation in seconds at speed 1 (0 if unknown).
function RobotRig.Length(name: string): number
	local anim = ANIMS[name]
	return if anim then anim.Length else 0
end

-- Fills pose = { Rot = {}, Root = Vector3 } with an animation at a time (looping ones go round).
function RobotRig.Sample(name: string, t: number, pose: any): boolean
	local anim = ANIMS[name]
	if anim == nil then
		return false
	end
	sample(anim, if anim.Loop then t % math.max(anim.Length, 1e-3) else math.min(t, anim.Length), pose)
	return true
end

-- How much the head follows LookAt, by what the robot is doing. Taunts and scenes look where they were made to.
local WATCH = { Idle = 0.6, Walk = 0.6, Jab = 0.75, Cross = 0.75, Heavy = 0.6, Titan = 0.35, Dodge = 0.8, DodgeBack = 0.8, Block = 0.75, Hit = 0.25, Stagger = 0.2, Charge = 0.4 }

function RobotRig:Step(dt: number)
	local anim = self._current
	local motion = self._motion
	local pose = self._pose
	if dt > 0.4 then -- jumped ahead: nothing is left of what came before
		motion:Reset()
	end
	self._idleTime += dt
	if anim then
		self._time += dt * self._speed
		self._ending = math.max(0, self._ending - dt * self._speed)
		local times = anim.Times
		if anim.Loop then
			if self._time >= anim.Length then
				self._time %= math.max(anim.Length, 1e-3)
			end
		elseif not anim.Hold and self._time >= times[math.max(1, #times - 1)] then
			-- The last stretch only leads back to the stance: ease into the stance itself, without stopping in between.
			local left = math.max(0, anim.Length - self._time)
			self._was = self._name
			self:_begin(ANIMS[self._moves.Idle or "Idle"], "Idle", math.clamp(left * 1.3, 0.26, 0.45), 1)
			self._ending = left
			anim = self._current
		end
		sample(anim, math.min(self._time, anim.Length), pose)
	end
	motion:ApplyBlend(pose, dt)
	motion:Measure(pose, dt)
	local lunge = self._lunge
	if lunge then
		lunge.T += dt
		local k
		if lunge.T < lunge.Contact then
			local a = lunge.T / lunge.Contact
			k = a * a * (2 - a) -- drives off the back foot, fastest when it lands
		else
			local a = math.clamp((lunge.T - lunge.Contact - 0.05) / math.max(lunge.For, 0.2), 0, 1)
			k = 1 - a * a * (3 - 2 * a)
			if a >= 1 then
				self._lunge = nil
			end
		end
		pose.Root -= Vector3.new(0, 0, lunge.Far * k * 0.45)
		self._stepIn = -lunge.Far * k * 0.55 * self.Scale
	else
		self._stepIn = 0
	end
	local floats = self.Character ~= nil and self.Character.Float
	local plant = 0
	local still = anim ~= nil and (anim.Down or anim.Cosmetic or anim.Hold)
	local dance: string? = if anim == nil or anim.Down then nil elseif SLIDES[anim.Name] then "slide" elseif anim.Cosmetic then "step" else nil
	if floats then
		local up = if HOVERS[self._name] or (anim and anim.Hold) then 0 else HOVER_HEIGHT
		self._hover += (up - self._hover) * (1 - math.exp(-12 * dt))
	elseif not still or dance then
		plant = 1
	end
	local base = self.Base * CFrame.new(self.Offset + Vector3.new(0, 0, self._stepIn or 0))
	motion:Track(base, dt)
	if self._heavy and not floats then
		motion:Gait(pose, base, self.Scale, dt, not still)
		self:_lookAbout(dt)
	end
	motion:Layers(pose, dt, if still then 0 elseif self._name == "Idle" then 1 else 0.35)
	if motion.LookAt or motion.Look > 0.02 then
		local hips = base * CFrame.new(self._byName.Hips.Joint + pose.Root * self.Scale) * pose.Rot.Hips
		local torso = hips * CFrame.new(self._byName.Torso.Joint) * pose.Rot.Torso
		motion:Watch(pose, torso, self._byName.Head.Joint, WATCH[self._name] or 0, dt)
	end
	if not floats then
		if self._clearance and self._clearance ~= self._measured then
			self._measured = self._clearance
			motion.Crouch = self._clearance:Crouch(self._byName.ShinL.Joint.Magnitude / self.Scale, motion.Ankle, motion.Boot)
		end
		local neutral = nil
		if self._name == "Walk" then
			neutral = self._stance
			if neutral == nil then
				neutral = { Rot = {}, Root = Vector3.zero }
				sample(ANIMS[self._moves.Idle or "Idle"], 0, neutral)
				self._stance = neutral
			end
		end
		motion:Feet(pose, self._byName, base, self.Scale, dt, plant, neutral, dance, self._name == "Idle" and motion:Blending())
		local heard = self.OnStep or self.OnFoot
		if motion.Landed and heard then
			heard(motion.Landed.Position, motion.Landed.Strength)
		end
	end
	if self._clearance and self._careful then
		self:_makeRoom(pose, dt)
	end
	self._orbit = (self._orbit + ORBIT_SPEED * dt) % (2 * math.pi)
	if dt > 0 then
		-- Last frame's places, for how fast a fist is; the two tables take turns.
		self._before, self._world = self._world, self._before or {}
		self._beforeFor = dt
	end
	-- Boots that RobotMotion plants are on the floor by themselves; everything else is watched. It takes over gently.
	local watched = self._motion._feetWeight < 0.5 or (anim ~= nil and (anim.Cosmetic or anim.Hold))
	local want = if watched then 1 else 0
	local jump = dt <= 0 or dt > 0.3
	self._watched = if jump then want else self._watched + math.clamp(want - self._watched, -WATCH_LESS * dt, WATCH_MORE * dt)
	self:_draw(dt, jump)
end

-- The arms lie on the chest and the head, not in them (RobotClearance).
function RobotRig:_makeRoom(pose: any, dt: number)
	local rot, by, s = pose.Rot, self._byName, self.Scale
	local jump = dt <= 0 or dt > 0.3
	self._turn = if self._turn == "L" then "R" else "L" -- at a good frame rate the arms are felt by turns; the spring evens it out
	for _, side in SIDES do
		local arm, give = "UpperArm" .. side, self._room[side]
		if jump or dt > 0.02 or side == self._turn then
			local places = self._armJoints[side]
			places.Shoulder, places.Elbow, places.Neck = by[arm].Joint / s, by["Forearm" .. side].Joint / s, by.Head.Joint / s
			give.Want = self._clearance:Arm(side, rot[arm], places, rot["Forearm" .. side], rot.Head)
		end
		local want: Vector3 = give.Want
		if jump then
			give.X, give.V = want, Vector3.zero
		else -- a critically damped spring, exactly
			local off, fade = give.X - want, math.exp(-GIVE * dt)
			local k = (give.V + off * GIVE) * dt
			give.X, give.V = want + (off + k) * fade, (give.V - k * GIVE) * fade
		end
		local now: Vector3 = give.X
		local angle = now.Magnitude
		if angle > 1e-3 then
			local before = rot[arm]
			rot[arm] = CFrame.fromAxisAngle(now / angle, angle) * before
			local fore = "Forearm" .. side
			rot[fore] = rot[arm]:ToObjectSpace(CFrame.fromAxisAngle(now / angle, angle * RobotClearance.Tilt) * before * rot[fore])
		end
	end
end

function RobotRig:SetStride(_speed: number) end

-- Standing: the head motor turns to look somewhere, stops dead, waits.
function RobotRig:_lookAbout(dt: number)
	local h = self._heavy
	if self._name ~= "Idle" or self._motion._gait then
		h.Look *= math.exp(-6 * dt)
		return
	end
	h.Wait -= dt
	if h.Wait <= 0 then
		h.Wait = 1.6 + math.random() * 2.6
		h.Want = LOOKS[math.random(#LOOKS)]
	end
	h.Look += math.clamp(h.Want - h.Look, -SERVO_SPEED * dt, SERVO_SPEED * dt)
	local rot = self._pose.Rot
	rot.Head *= CFrame.Angles(0, h.Look, 0)
	rot.Torso *= CFrame.Angles(0, h.Look * 0.25, 0)
end

-- The boots. Where RobotMotion planted one it says how that lies; otherwise a boot lies flat under an upright leg near the
-- floor and hangs from the shin in the air.
function RobotRig:_feet(base: CFrame)
	local world, s = self._world, self.Scale
	local planted = self._pose.Foot
	local floor = base.Position.Y
	for _, side in SIDES do
		local shin: CFrame = world["Shin" .. side]
		if not self._motion.Ankles then
			world["Foot" .. side] = shin
			continue
		end
		local ankle = shin * (ANKLE * s)
		local rot = shin.Rotation
		local flat = RobotMotion.Flat(shin.UpVector.Y, (ankle.Y - floor) / s - RobotMotion.Boot)
		if flat > 0 then
			local look = shin.LookVector
			look = Vector3.new(look.X, 0, look.Z)
			if look.Magnitude > 0.05 then
				rot = rot:Lerp(CFrame.lookAlong(Vector3.zero, look), flat)
			end
		end
		local own = planted and planted[side]
		if own then
			rot = rot:Lerp(base.Rotation * own[1], own[2])
		end
		local axis, angle = shin.Rotation:ToObjectSpace(rot):ToAxisAngle()
		local most = if own then ANKLE_MOST + (ANKLE_PLANTED - ANKLE_MOST) * own[2] else ANKLE_MOST
		if angle > most then
			rot = shin.Rotation * CFrame.fromAxisAngle(axis, most)
		end
		world["Foot" .. side] = rot + ankle - rot * (ANKLE * s)
	end
end

function RobotRig:_draw(dt: number, jump: boolean)
	local base = self.Base * CFrame.new(self.Offset + Vector3.new(0, 0, self._stepIn or 0))
	local world = self._world
	local rootOffset = (self._pose.Root + Vector3.new(0, self._hover, 0)) * self.Scale
	local turn = CFrame.Angles(0, self._orbit, 0)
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
	self:_feet(base)
	if self._clearance and (self._watched > 0 or self._lift > 1e-3) then
		self:_ground(base, i, dt, jump)
	end
	for _, d in self._decor do
		i += 1
		cframes[i] = world[d.Parent] * (if d.Orbit then d.Centre * turn * d.Orbit else d.Local or CFrame.new(d.Offset))
	end
	if self._stage then
		self._stage:BulkMoveTo(self._parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		return
	elseif self._direct then
		for n, part in self._parts do
			part.CFrame = cframes[n]
		end
		return
	end
	workspace:BulkMoveTo(self._parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function RobotRig:Destroy()
	self._destroyed = true
	self.Model:Destroy()
	self._current = nil
end

return RobotRig
