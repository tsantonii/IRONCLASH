--!strict
--[[
	RobotMotion
	Owner: Person 2 (Combat). Client-only visuals; nothing here knows about damage or time limits.

	What makes RobotRig's key poses move like a machine with weight. The poses and their times stay exactly as they were
	made (Blender, CharacterAnimations, CosmeticAnimations); this decides how a robot gets from one to the next:

	  Curves      Prepare / Sample: smooth curves through the keys, each joint a little ahead of or behind the others, so a
	              punch starts in the hips and ends in the fist. The fist is on its key at the key's time.
	  Blending    Motion:Blend: a new move starts at once and what was left of the old one, with its speed, fades out over it
	  Weight      springs on every joint: they trail a little when a limb starts and swing past when it stops
	  Reactions   Motion:Push: a blow turns head, chest and hips the way it came from, over whatever is playing
	  Life        breathing, weight shifting, small corrections of the guard, eyes on the opponent
	  Feet        planted in the world; they step when the body has moved away from them, in any direction. A boot turns at
	              the ankle: flat while it carries, heel first off the floor
	  Gait        how a heavy machine covers ground (Heavy): every foot stays where it came down until it leaves again, the
	              knees take the weight, and faster means longer steps, not quicker ones

	Joint axes: X+ leans the chest back and swings a limb forward, Y+ turns left, Z+ tips to the left (-X).
]]

local RobotMotion = {}

local ZERO = Vector3.zero
local IDENTITY = CFrame.identity

export type Pose = { Rot: { [string]: CFrame }, Root: Vector3 }

---------------------------------------------------------------- Curves

-- Seconds a joint is ahead of the clip (+) or behind it (-).
local LEADS: { [string]: { [string]: number } } = {
	-- Ground up: feet and hips, chest, shoulder, and the fist last, on time.
	Attack = { Hips = 0.05, ThighL = 0.05, ThighR = 0.05, ShinL = 0.05, ShinR = 0.05, Torso = 0.028, Head = 0.028, UpperArmL = 0.01, UpperArmR = 0.01, ForearmL = 0, ForearmR = 0 },
	Loop = { Hips = 0.035, ThighL = 0.02, ThighR = 0.02, ShinL = 0.02, ShinR = 0.02, Torso = 0.01, Head = -0.035, UpperArmL = 0, UpperArmR = 0, ForearmL = -0.035, ForearmR = -0.035 },
	-- Something else moves the body: it goes first and the limbs are dragged along.
	Fall = { Hips = 0, ThighL = 0, ThighR = 0, ShinL = 0, ShinR = 0, Torso = -0.02, Head = -0.07, UpperArmL = -0.05, UpperArmR = -0.06, ForearmL = -0.09, ForearmR = -0.1 },
	Act = { Hips = 0.03, ThighL = 0.02, ThighR = 0.02, ShinL = 0.02, ShinR = 0.02, Torso = 0.015, Head = -0.015, UpperArmL = 0, UpperArmR = 0, ForearmL = -0.015, ForearmR = -0.015 },
	Together = {},
}

local function log(cf: CFrame): Vector3
	local axis, angle = cf:ToAxisAngle()
	return if angle < 1e-5 then ZERO else axis * angle
end
RobotMotion.Log = log

local function exp(v: Vector3): CFrame
	local angle = v.Magnitude
	return if angle < 1e-5 then IDENTITY else CFrame.fromAxisAngle(v / angle, angle)
end
RobotMotion.Exp = exp

-- The speed through a key: as fast as the slower side, nothing where the joint turns round (no wobble past the pose).
local function through(before: number, after: number): number
	if before * after <= 0 then
		return 0
	end
	return 2 * before * after / (before + after)
end

-- Works out the curves of an animation once. `kind` = "Attack" | "Loop" | "Fall" | "Act" | "Together"; `strike` = the time of the
-- key where a blow lands: it goes through that one at full speed. Sharp animations keep their motor stops.
function RobotMotion.Prepare(anim: any, kind: string, strike: number?, sharp: boolean?)
	local times: { number } = anim.Times
	local n = #times
	local hit = 0
	if strike then
		for i, t in times do
			if math.abs(t - strike) < 0.02 then
				hit = i
			end
		end
	end
	local function tangents(steps: { Vector3 }): { Vector3 } -- per key, a speed
		local speed = table.create(n, ZERO)
		for i = 1, n do
			local before = if i > 1 then steps[i - 1] / (times[i] - times[i - 1]) elseif anim.Loop and n > 1 then steps[n - 1] / (times[n] - times[n - 1]) else nil
			local after = if i < n then steps[i] / (times[i + 1] - times[i]) elseif anim.Loop and n > 1 then steps[1] / (times[2] - times[1]) else nil
			if before == nil or after == nil or sharp then
				continue
			elseif i == hit then
				speed[i] = before * 0.85
			elseif anim.Flow and anim.Flow[i] then
				speed[i] = (before + after) / 2
			else
				speed[i] = Vector3.new(through(before.X, after.X), through(before.Y, after.Y), through(before.Z, after.Z))
			end
		end
		return speed
	end
	local leads = LEADS[kind] or LEADS.Together
	local groups: { [number]: any } = {}
	local list = {}
	local function group(lead: number): any
		local g = groups[lead]
		if g == nil then
			g = { Lead = lead, Joints = {} }
			groups[lead] = g
			table.insert(list, g)
		end
		return g
	end
	for joint, keys in anim.Tracks do
		local steps = table.create(n)
		for i = 1, n - 1 do
			steps[i] = log(keys[i]:ToObjectSpace(keys[i + 1]).Rotation)
		end
		local speed = tangents(steps)
		local from, to = table.create(n), table.create(n)
		for i = 1, n - 1 do
			local dt = times[i + 1] - times[i]
			from[i], to[i] = speed[i] * dt, speed[i + 1] * dt
		end
		table.insert(group(leads[joint] or 0).Joints, { Name = joint, Keys = keys, Step = steps, From = from, To = to })
	end
	local root = group(leads.Hips or 0)
	local steps = table.create(n)
	for i = 1, n - 1 do
		steps[i] = anim.Root[i + 1] - anim.Root[i]
	end
	local speed = tangents(steps)
	local from, to = table.create(n), table.create(n)
	for i = 1, n - 1 do
		local dt = times[i + 1] - times[i]
		from[i], to[i] = speed[i] * dt, speed[i + 1] * dt
	end
	root.Root = { Step = steps, From = from, To = to }
	anim.Curves = list
	anim.Sharp = sharp == true
	anim.Strike = strike
end

-- Fills `out` with the pose at `t`.
function RobotMotion.Sample(anim: any, t: number, out: Pose)
	local times: { number } = anim.Times
	local n = #times
	local length = anim.Length
	local rot = out.Rot
	for _, g in anim.Curves do
		local at = t + g.Lead
		if anim.Loop and length > 0 then
			at %= length
		else
			at = math.clamp(at, 0, length)
		end
		local i = 1
		while i < n - 1 and times[i + 1] <= at do
			i += 1
		end
		if n == 1 then
			for _, joint in g.Joints do
				rot[joint.Name] = joint.Keys[1]
			end
			if g.Root then
				out.Root = anim.Root[1]
			end
			continue
		end
		local s = math.clamp((at - times[i]) / (times[i + 1] - times[i]), 0, 1)
		if anim.Sharp then
			s = math.min(1, s / 0.6) -- there early, then dead still
		end
		local s2 = s * s
		local s3 = s2 * s
		local h10, h01, h11 = s3 - 2 * s2 + s, 3 * s2 - 2 * s3, s3 - s2
		for _, joint in g.Joints do
			rot[joint.Name] = joint.Keys[i] * exp(joint.From[i] * h10 + joint.Step[i] * h01 + joint.To[i] * h11)
		end
		if g.Root then
			out.Root = anim.Root[i] + g.Root.From[i] * h10 + g.Root.Step[i] * h01 + g.Root.To[i] * h11
		end
	end
end

---------------------------------------------------------------- One robot's motion

local Motion = {}
Motion.__index = Motion

-- Springs: how much of a joint's own change of speed they feel, and how fast they swing (radians a second, for a
-- middleweight).
local SPRINGS = {
	{ "Torso", 0.16, 21 }, { "Head", 0.3, 26 }, { "UpperArmL", 0.14, 27 }, { "UpperArmR", 0.14, 27 }, { "ForearmL", 0.22, 31 }, { "ForearmR", 0.22, 31 },
}
local REACT = { { "Hips", 15 }, { "Torso", 16 }, { "Head", 21 }, { "UpperArmL", 17 }, { "UpperArmR", 17 }, { "ForearmL", 20 }, { "ForearmR", 20 } }
local SPRING_MAX = 0.3 -- radians
local REACT_MAX = 0.75
local FREE_UP, FREE_DOWN = 14, 9 -- how fast a clip gets a foot to itself, and gives it back (whole feet a second)
local DROP_SOFT = 0.06 -- studs before a leg is straight that the hips start to give
local ROLL_SPEED = 10 -- radians a second a boot rolls onto its toe or heel, at most
local STEP_MAX = 1 / 60 -- springs are stepped at least this finely
local SNAP = 6 -- moved further than this in one frame: put down there, not walked
local THIGH_BONE = 1.1
local SOLE_Y, TOE, HEEL = -1.2, -0.62, 0.4 -- of a boot, from the knee
local ANKLE_Y = -0.92 -- where a boot turns, from the knee
local BOOT = ANKLE_Y - SOLE_Y -- the ankle above the floor
RobotMotion.AnkleY, RobotMotion.Boot = ANKLE_Y, BOOT

-- How flat a boot lies: 1 on the floor under an upright shin, 0 in the air or when the robot is lying down.
-- `up` = the shin's own up, upwards; `clear` = how far a flat sole would be above the floor (studs at scale 1).
function RobotMotion.Flat(up: number, clear: number): number
	return math.clamp((up - 0.3) / 0.3, 0, 1) * math.clamp((0.75 - clear) / 0.6, 0, 1)
end

local function spring(x: Vector3, v: Vector3, w: number, damping: number, dt: number): (Vector3, Vector3)
	v += (x * (-w * w) - v * (2 * damping * w)) * dt
	return x + v * dt, v
end

local function limit(v: Vector3, max: number): Vector3
	local m = v.Magnitude
	return if m > max then v * (max / m) else v
end

function RobotMotion.new(seed: number?)
	local self = setmetatable({}, Motion)
	self.Mass = 0.4 -- 0 = a lightweight, 1 = a titan
	self.Calm = false -- no springs, no life (tests, still pictures)
	self.LiftStyle = 1
	self.Ankles = false -- boots of their own; else they are one with the shins
	self.Ankle, self.Boot = ANKLE_Y, BOOT
	self.Crouch = 1.2 -- studs a hip stays from a planted ankle
	self.Heavy = false -- covers ground with Gait
	self._gait = nil :: any
	self._gaitW, self._run, self._impact = 0, 0, 0
	self.LookAt = nil :: Vector3?
	self.Look = 0 -- how much the head follows LookAt right now
	self._t = (seed or math.random()) * 100
	self._last = {} :: { [string]: CFrame }
	self._speed = {} :: { [string]: Vector3 }
	self._lastRoot, self._rootSpeed = ZERO, ZERO
	self._blend = nil :: any
	self._sway, self._react = {}, {}
	for _, s in SPRINGS do
		self._sway[s[1]] = { X = ZERO, V = ZERO, W = s[3], Feel = s[2] }
	end
	for _, s in REACT do
		self._react[s[1]] = { X = ZERO, V = ZERO, W = s[2] }
	end
	self._root = { X = ZERO, V = ZERO }
	self._feet = nil :: any
	self._shift = ZERO
	self._feetWeight = 0
	self._velocity = ZERO
	self._base = nil :: CFrame?
	self._rattle = 0
	self.Landed = nil :: { [string]: any }? -- the foot that came down this step { Position, Strength }
	return self
end

-- A new move begins, whose first pose is `first`. What was on screen is known from Measure.
function Motion:Blend(first: Pose, seconds: number)
	if seconds <= 0 or next(self._last) == nil then
		self._blend = nil
		table.clear(self._last)
		return
	end
	local rot = {}
	for joint, to in first.Rot do
		local from = self._last[joint]
		if from then
			local x = log(to:ToObjectSpace(from).Rotation)
			local v = limit((self._speed[joint] or ZERO) * seconds, 1.4)
			if x.Magnitude > 1e-3 or v.Magnitude > 1e-3 then
				rot[joint] = { x, v }
			end
		end
	end
	self._blend = { T = 0, For = seconds, Rot = rot, Root = self._lastRoot - first.Root, RootSpeed = limit(self._rootSpeed * seconds, 0.6) }
end

function Motion:Blending(): boolean
	return self._blend ~= nil
end

local function fade(s: number): (number, number) -- of what was left, and of its speed
	local s2 = s * s
	local s3 = s2 * s
	return 2 * s3 - 3 * s2 + 1, s3 - 2 * s2 + s
end

function Motion:ApplyBlend(pose: Pose, dt: number)
	local b = self._blend
	if b == nil then
		return
	end
	b.T += dt
	local s = b.T / b.For
	if s >= 1 then
		self._blend = nil
		return
	end
	local h00, h10 = fade(s)
	for joint, o in b.Rot do
		pose.Rot[joint] *= exp(o[1] * h00 + o[2] * h10)
	end
	pose.Root += b.Root * h00 + b.RootSpeed * h10
end

-- How fast the pose is moving, for the next blend and for the springs.
function Motion:Measure(pose: Pose, dt: number)
	if dt <= 0 then
		return
	end
	local last, speed = self._last, self._speed
	local react = not self.Calm and dt < 0.1
	for joint, now in pose.Rot do
		local before = last[joint]
		local v = if before then limit(log(before:ToObjectSpace(now).Rotation) / dt, 40) else ZERO
		local s = self._sway[joint]
		if s and react and before then
			s.V -= (v - (speed[joint] or ZERO)) * s.Feel
		end
		speed[joint] = v
		last[joint] = now
	end
	local rootV = limit((pose.Root - self._lastRoot) / dt, 12)
	if react then
		self._root.V -= (rootV - self._rootSpeed) * 0.12
	end
	self._rootSpeed, self._lastRoot = rootV, pose.Root
end

-- A blow. `at` and `direction` in the robot's own space (studs at scale 1; -Z = its front), power 0..1.
-- `where` = "Head" | "Body" | "Guard".
function Motion:Push(at: Vector3, direction: Vector3, power: number, where: string)
	local d = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.zAxis
	local k = power * (1.25 - 0.5 * self.Mass)
	local r = self._react
	local function turn(joint: string, pivot: Vector3, much: number)
		local arm = limit(at - pivot, 1.6)
		r[joint].V += limit(arm:Cross(d) * (much * k), 13)
	end
	if where == "Head" then
		turn("Head", Vector3.new(0, 4.9, 0), 24)
		turn("Torso", Vector3.new(0, 3.2, 0), 4.5)
		turn("Hips", Vector3.new(0, 2.6, 0), 1.1)
	elseif where == "Guard" then
		-- The forearms take it and are pushed back to the head; the chest braces.
		for side, sign in { L = 1, R = -1 } do
			r["Forearm" .. side].V += Vector3.new(5, 0, 2.2 * sign) * k
			r["UpperArm" .. side].V += Vector3.new(-3, 0, 1.5 * sign) * k
		end
		turn("Torso", Vector3.new(0, 3, 0), 2.6)
		r.Head.V += Vector3.new(-1.8, 0, 0) * k
	else
		-- In the ribs: it folds over the fist and turns away from it.
		local arm = at - Vector3.new(0, 3.4, 0)
		local twist = limit(arm:Cross(d), 1.4) * (7 * k)
		r.Torso.V += Vector3.new(-6.5 * math.max(0, d.Z) * k + 0.25 * twist.X, twist.Y, twist.Z)
		r.Head.V += Vector3.new(-7 * k, -0.4 * twist.Y, -0.5 * twist.Z)
		r.Hips.V += Vector3.new(2.2 * k, 0.5 * twist.Y, 0.3 * twist.Z)
	end
	for side, sign in { L = 1, R = -1 } do -- loose arms are thrown the other way
		if where ~= "Guard" then
			r["UpperArm" .. side].V += Vector3.new(4 * d.Z, 0, -2.4 * sign) * k
			r["Forearm" .. side].V += Vector3.new(-3, 0, 0) * k
		end
	end
	self._root.V += Vector3.new(d.X * 2.6, if d.Y > 0.4 then 1.8 * d.Y else -1.5, d.Z * 2.4) * k
	self._rattle = math.max(self._rattle, power)
end

-- A short knock through the whole machine: its own fist landing, a heavy step.
function Motion:Jolt(power: number)
	self._rattle = math.max(self._rattle, power)
	self._root.V += Vector3.new(0, -0.8 * power, 0.7 * power)
	self._react.Torso.V += Vector3.new(1.6 * power, 0, 0)
end

local function noise(t: number, n: number): number
	return math.noise(t, n * 7.31, 0.5) * 2
end

-- Springs, breathing, balance. `life` 0..1: how much of the standing movement shows.
function Motion:Layers(pose: Pose, dt: number, life: number)
	if self.Calm then
		return
	end
	self._t += dt
	local rot = pose.Rot
	local slow = 1.18 - 0.42 * self.Mass -- heavy machines swing slower
	local left = math.min(dt, 0.1)
	while left > 1e-5 do
		local h = math.min(left, STEP_MAX)
		left -= h
		for _, s in self._sway do
			s.X, s.V = spring(s.X, s.V, s.W * slow, 0.42, h)
		end
		for _, s in self._react do
			s.X, s.V = spring(s.X, s.V, s.W * slow, 0.5, h)
		end
		self._root.X, self._root.V = spring(self._root.X, self._root.V, 15 * slow, 0.55, h)
	end
	for joint, s in self._sway do
		s.X = limit(s.X, SPRING_MAX)
		local r = self._react[joint]
		local now = rot[joint]
		if now then
			rot[joint] = now * exp(s.X + if r then limit(r.X, REACT_MAX) else ZERO)
		end
	end
	if rot.Hips then
		rot.Hips *= exp(limit(self._react.Hips.X, REACT_MAX))
	end
	pose.Root += limit(self._root.X, 0.5)

	local t = self._t
	if life > 0.01 then
		local w = life
		local breath = math.sin(t * (2.3 - 0.8 * self.Mass))
		local sway = noise(t * 0.42, 1) * (0.7 + 0.5 * self.Mass)
		local lean = noise(t * 0.5, 2)
		pose.Root += Vector3.new(0.085 * sway, 0.018 * breath - 0.03 * math.abs(sway), 0.04 * lean) * w
		rot.Hips *= CFrame.Angles(0, 0.03 * lean * w, -0.03 * sway * w)
		rot.Torso *= CFrame.Angles((0.02 * breath + 0.02 * lean) * w, 0.035 * noise(t * 0.6, 3) * w, 0.04 * sway * w)
		rot.UpperArmL *= CFrame.Angles((0.05 * noise(t * 0.8, 4) - 0.025 * breath) * w, 0, 0.03 * noise(t * 0.7, 5) * w)
		rot.UpperArmR *= CFrame.Angles((0.05 * noise(t * 0.8, 6) - 0.025 * breath) * w, 0, 0.03 * noise(t * 0.7, 7) * w)
		rot.ForearmL *= CFrame.Angles(0.07 * noise(t * 1.1, 8) * w, 0.06 * noise(t * 0.9, 9) * w, 0)
		rot.ForearmR *= CFrame.Angles(0.07 * noise(t * 1.1, 10) * w, 0.06 * noise(t * 0.9, 11) * w, 0)
	end
	-- Loose plates ringing after a knock.
	self._rattle *= math.exp(-11 * dt)
	if self._rattle > 0.03 then
		local a = 0.028 * self._rattle
		rot.Torso *= CFrame.Angles(a * math.sin(t * 91), 0, a * math.sin(t * 77 + 1))
		rot.Head *= CFrame.Angles(a * math.sin(t * 103), a * math.sin(t * 83), 0)
	end
end

-- Turns the head toward LookAt, given where the chest is.
function Motion:Watch(pose: Pose, torso: CFrame, neck: Vector3, want: number, dt: number)
	self.Look += (want - self.Look) * (1 - math.exp(-9 * dt))
	local target = self.LookAt
	if target == nil or self.Look < 0.02 or pose.Rot.Head == nil then
		return
	end
	local to = torso:PointToObjectSpace(target) - neck
	local flat = math.sqrt(to.X * to.X + to.Z * to.Z)
	if flat < 0.5 then
		return
	end
	local yaw = math.clamp(math.atan2(-to.X, -to.Z), -1.25, 1.25)
	local pitch = math.clamp(math.atan2(to.Y, flat), -0.6, 0.6)
	pose.Rot.Head = pose.Rot.Head:Lerp(CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0), self.Look)
end

---------------------------------------------------------------- Feet

-- Bends one leg so that the middle of its sole is at `foot`. All in the robot's own space. Returns the turns of thigh and
-- shin against the hips.
local function solve(hips: CFrame, hip: Vector3, knee: Vector3, foot: Vector3, forward: Vector3, s: number, bone: number?): (CFrame, CFrame)
	local a, b = knee.Magnitude, bone or -SOLE_Y * s
	local to = foot - hip
	local d = math.clamp(to.Magnitude, math.abs(a - b) + 0.02 * s, (a + b) * 0.998)
	local dir = if to.Magnitude > 1e-3 then to.Unit else -Vector3.yAxis
	local pole = forward - dir * forward:Dot(dir)
	pole = if pole.Magnitude > 1e-3 then pole.Unit else hips.LookVector
	local cos = math.clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
	local at = hip + dir * (a * cos) + pole * (a * math.sqrt(1 - cos * cos))
	local right = dir:Cross(pole)
	local thigh = CFrame.fromMatrix(ZERO, right, (hip - at).Unit)
	local shin = CFrame.fromMatrix(ZERO, right, (at - (hip + dir * d)).Unit)
	return hips.Rotation:ToObjectSpace(thigh), thigh:ToObjectSpace(shin)
end
RobotMotion.Solve = solve

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

local function turnTo(from: number, to: number, much: number): number
	return from + ((to - from + math.pi) % (2 * math.pi) - math.pi) * much
end

-- Where the ankle is over a planted sole whose heel (-) or toe (+) has come up by `roll`; also what it stands on.
local function ankleOver(sole: Vector3, ahead: Vector3, roll: number, boot: number, s: number): Vector3
	local pivot = (if roll < 0 then 0.66 else -0.46) * s
	local a = math.abs(roll)
	local away = math.abs(pivot)
	local along, up = away * math.cos(a) - boot * math.sin(a), away * math.sin(a) + boot * math.cos(a)
	return sole + ahead * (pivot - math.sign(pivot) * along) + Vector3.new(0, up, 0)
end

-- The least roll that lets a leg reach its foot.
local function rollFor(hip: Vector3, sole: Vector3, ahead: Vector3, boot: number, reach: number, s: number, most: number): number
	if (sole + Vector3.new(0, boot, 0) - hip).Magnitude <= reach then
		return 0
	end
	local way = if (sole - hip):Dot(ahead) < 0 then -1 else 1
	local low, high = 0, if way < 0 then most else math.min(most, 0.38)
	for _ = 1, 11 do -- to a thousandth, or the boot trembles
		local try = (low + high) / 2
		if (ankleOver(sole, ahead, way * try, boot, s) - hip).Magnitude > reach then
			low = try
		else
			high = try
		end
	end
	return way * high
end

-- Keeps up with where the robot is. Called once a frame, before Gait and Feet.
function Motion:Track(base: CFrame, dt: number)
	local before = self._base
	self._base = base
	local moved = if before then flat(base.Position - before.Position) else ZERO
	self._jump = before == nil or moved.Magnitude > SNAP or dt > 0.3
	if self._jump then
		self._feet, self._gait, self._velocity = nil, nil, ZERO
	elseif dt > 0 then
		self._velocity = self._velocity:Lerp(limit(moved / dt, 40), 1 - math.exp(-14 * dt))
	end
end

--[[
	The heavy walk and run, once the robot is moving: the feet, and what the body does over them. One count of `Phase` is one
	step: the left foot comes down at 0, the right one at 1. `D` = how long a foot stays down, in steps: over 1 there are
	moments on both feet (a walk), under 1 moments on none (a run). Feet() bends the legs to match.
]]
local STANCE = 2.5 -- how far the body travels over one planted foot, at most
function Motion:Gait(pose: Pose, base: CFrame, s: number, dt: number, allowed: boolean)
	local v: Vector3 = self._velocity
	local u = v.Magnitude / s
	local feet, g = self._feet, self._gait
	self.Landed = nil
	self._impact *= math.exp(-8 * dt)
	if g and (u < 0.55 or not allowed) then -- comes to a halt: a foot in the air is put down
		for _, f in feet do
			if f.Air then
				f.S, f.From, f.FromYaw, f.Up0, f.Pitch0 = 0, f.P, f.Yaw, f.Up, f.Pitch or 0
				f.For, f.Lift, f.Far, f.Air = 0.24, 0, 0.7, false
			end
		end
		self._gait, g = nil, nil
	elseif g == nil and feet and allowed and u > 0.95 then
		local ahead = v.Unit
		local leftLast = feet.L.P:Dot(ahead) < feet.R.P:Dot(ahead)
		g = { Phase = if leftLast then 1.2 else 0.2, D = 1.2 }
		for _, f in feet do
			f.S, f.Air = nil, false
		end
		self._gait = g
	end
	self._gaitW += ((if g then 1 else 0) - self._gaitW) * (1 - math.exp(-(if g then 9 else 6) * dt))
	if g then
		local often = math.clamp(1.4 + 0.14 * u, 1.5, 3.3) * (1.05 - 0.12 * self.Mass)
		local length = u / often
		g.D += (math.clamp(STANCE / math.max(length, 0.1), 0.36, 1.2) - g.D) * (1 - math.exp(-10 * dt))
		local D = g.D
		g.Phase = (g.Phase + dt * often) % 2
		g.Often = often
		local ahead = if v.Magnitude > 1e-3 then v.Unit else base.LookVector
		local run = math.clamp((1.05 - D) / 0.4, 0, 1)
		self._run += (run - self._run) * (1 - math.exp(-6 * dt))
		local travel = math.min(D * length, STANCE) * s
		for side, f in feet do
			local at = if side == "L" then g.Phase else (g.Phase + 1) % 2
			if at < D then
				if f.Air then
					local strength = math.clamp(0.5 + 0.035 * u, 0.5, 1)
					f.Air, f.Up, f.Pitch = false, 0, 0
					self.Landed = { Position = Vector3.new(f.P.X, base.Position.Y, f.P.Z), Strength = strength, Side = side }
					self._impact = strength
					if not self.Calm then
						self._rattle = math.max(self._rattle, 0.55 * strength)
						self._react.Torso.V += Vector3.new(-1.5, 0, 0) * strength
						self._react.Head.V += Vector3.new(-1.9, 0, 0) * strength
					end
				end
				f.P = Vector3.new(f.P.X, base.Position.Y, f.P.Z)
			else
				local a = (at - D) / (2 - D)
				if not f.Air then
					f.Air, f.From, f.FromYaw, f.A0 = true, f.P, f.Yaw, a
					f.Roll0 = f.Rolled or 0
				end
				a = math.clamp((a - f.A0) / math.max(1 - f.A0, 0.05), 0, 1)
				local left = (2 - at) / often
				local wide = base.RightVector * ((if side == "L" then -0.44 else 0.44) * s)
				local to = flat(base.Position) + v * left + ahead * (travel * 0.42) + flat(wide)
				local e = a * a * (3 - 2 * a)
				local p = flat(f.From):Lerp(to, e)
				f.P = Vector3.new(p.X, base.Position.Y, p.Z)
				f.Yaw = turnTo(f.FromYaw, yawOf(base.LookVector), e)
				-- A machine this heavy never hangs in the air: the toe leaves late, the boot is held up while the other one
				-- carries, and it has come down to the floor again by the time that one lets go. A stomp.
				local gap = math.clamp((1 - D) / (2 - D), 0.08, 0.36) -- the part of a swing with no foot on the floor
				local top, near = 0.5, 1 - gap
				local up
				if a < gap * 0.8 then
					up = 0.14 * (a / (gap * 0.8)) ^ 1.5
				elseif a < top then
					local x = (a - gap * 0.8) / (top - gap * 0.8)
					up = 0.14 + 0.86 * x * x * (3 - 2 * x)
				elseif a < near then
					up = 1 - 0.86 * ((a - top) / (near - top)) ^ 2.2
				else
					up = 0.14 * (1 - (a - near) / gap)
				end
				f.Up = (0.3 + 0.32 * run) * (0.8 + 0.2 * self.LiftStyle) * s * up
				f.Pitch = f.Roll0 * (1 - a) ^ 1.6 + 0.3 * math.sin(math.pi * a) * a
			end
		end
	end
	local w = self._gaitW
	if w < 0.02 then
		return
	end
	-- The body: rides over the foot that carries, sinks into it, leans the way it goes, turns against the hips.
	local phase, D, often = 0, 1.2, 2
	if g then
		phase, D, often = g.Phase, g.D, g.Often
		self._phase = phase
	else
		phase = self._phase or 0
	end
	local run = self._run
	local q = phase % 1
	local down = math.min(D, 1)
	local y = -0.1 - 0.07 * run
	if q < down then
		y -= (0.1 + 0.1 * run + 0.05 * self.Mass) * math.sin(math.pi * (q / down) ^ 0.7)
	else
		local x = (q - down) / (1 - down)
		local off = (1 - down) / often
		y += math.min(0.08, 20 / s * off * off / 8) * 4 * x * (1 - x)
	end
	local over = math.sin(math.pi * phase) -- +1: on the left foot
	local swing = math.cos(math.pi * phase) -- +1: the left leg is in front
	local arms = math.cos(math.pi * phase + 0.2 + 0.35 * run) -- ahead of the legs by as much as the springs hold them back
	pose.Root = pose.Root:Lerp(Vector3.new(-0.13 * (1 - 0.45 * run) * over, y, 0), w)
	local rot = pose.Rot
	local lean = 0.05 + 0.016 * math.min(u, 22)
	local hit = self._impact
	local function to(joint: string, x: number, y2: number, z: number)
		rot[joint] = rot[joint]:Lerp(CFrame.Angles(x, y2, z), w)
	end
	to("Hips", -0.35 * lean, -0.15 * swing, -0.045 * over)
	to("Torso", -0.65 * lean - 0.09 * hit, 0.27 * swing, 0.075 * over)
	to("Head", 0.75 * lean - 0.05 * hit, -0.12 * swing, -0.03 * over)
	local far = 0.34 + 0.26 * run
	local bend = 0.5 + 0.65 * run
	to("UpperArmL", -0.02 - far * arms, 0, -0.2 - 0.05 * hit)
	to("UpperArmR", -0.02 + far * arms, 0, 0.2 + 0.05 * hit)
	to("ForearmL", bend - 0.22 * arms - 0.12 * hit, 0, 0.12)
	to("ForearmR", bend + 0.22 * arms - 0.12 * hit, 0, -0.12)
end

--[[
	Plants the feet. `rig` gives the joints (thigh and shin offsets, scaled), `base` the robot's place in the world.
	`want` 0..1: whether this move leaves the feet to us. `neutral`: stand on the stance's own spots instead of the clip's
	(the walk, whose legs swing by themselves). `dance`: "step" = small lifts are the clip's own and its feet are followed
	closely, in quick steps; "slide" = the feet glide where the clip has them, only never through or above the floor.
	`settle`: the clip is only fading in, so a foot that is up is just on its way down.
	Fills pose.Foot: { [side] = { how the boot is turned (the robot's space), weight } }.
]]
function Motion:Feet(pose: Pose, joints: any, base: CFrame, s: number, dt: number, want: number, neutral: any?, dance: string?, settle: boolean?)
	local walking = self._gait ~= nil
	if not walking then
		self.Landed = nil
	end
	local boots: { [string]: any } = (pose :: any).Foot or {}
	;(pose :: any).Foot = boots
	boots.L, boots.R = nil, nil
	local jump = self._jump
	self._feetWeight += (want - self._feetWeight) * (if jump then 1 else 1 - math.exp(-16 * dt))
	local w = self._feetWeight
	if w < 0.02 then
		self._feet, self._gait = nil, nil
		return
	end
	local ankles = self.Ankles
	local bone, boot = (if ankles then -self.Ankle else -SOLE_Y) * s, (if ankles then self.Boot else 0) * s
	local rot = pose.Rot
	local hipsAt = joints.Hips.Joint + pose.Root * s
	local hips = CFrame.new(hipsAt) * rot.Hips

	-- Where the clip (or the stance) has its soles.
	local source = if neutral then neutral.Rot else rot
	local pelvis = if neutral then CFrame.new(joints.Hips.Joint + neutral.Root * s) * neutral.Rot.Hips else hips
	local spots = {}
	for _, side in { "L", "R" } do
		local shin = pelvis * CFrame.new(joints["Thigh" .. side].Joint) * source["Thigh" .. side] * CFrame.new(joints["Shin" .. side].Joint) * source["Shin" .. side]
		local p = shin * Vector3.new(0, -bone, 0) - Vector3.new(0, boot, 0)
		local free = if neutral or walking then 0 elseif dance then math.clamp((p.Y / s - 0.09) / 0.2, 0, 1) else math.clamp((p.Y / s - 0.34) / 0.3, 0, 1)
		if dance then
			free = math.max(free, math.clamp((0.62 - shin.UpVector.Y) / 0.25, 0, 1)) -- lying, kneeling, upside down
		end
		if settle then
			free = 0
		end
		-- Neither let go nor taken over in one frame.
		local known = if self._feet and not jump then self._feet[side] else nil
		if known then
			free = known.Free + math.clamp(free - known.Free, -FREE_DOWN * dt, FREE_UP * dt)
			known.Free = free
		end
		spots[side] = { At = p, Yaw = yawOf(shin.LookVector), Free = free * free * (3 - 2 * free) }
	end

	local feet = self._feet
	if feet == nil then
		feet = {}
		for side, spot in spots do
			local p = base * spot.At
			feet[side] = { P = Vector3.new(p.X, base.Position.Y, p.Z), Yaw = yawOf(base:VectorToWorldSpace(CFrame.Angles(0, spot.Yaw, 0).LookVector)), Up = 0, S = nil, Free = if spot.Free > 0.5 then 1 else 0 }
		end
		self._feet = feet
	end
	local velocity = self._velocity
	local pace = velocity.Magnitude / s
	local slow = 0.88 + 0.4 * self.Mass
	local function goal(side: string): (Vector3, number)
		local p = base * spots[side].At
		return Vector3.new(p.X, base.Position.Y, p.Z), yawOf(base:VectorToWorldSpace(CFrame.Angles(0, spots[side].Yaw, 0).LookVector))
	end

	-- Who has to step?
	local swinging, late = nil, 0
	for side, f in feet do
		if f.S then
			swinging = side
			late = f.S / f.For
		end
	end
	if not walking and dance ~= "slide" and (swinging == nil or (late > 0.7 and pace > 2.2) or (dance and late > 0.55)) then
		local worst, far = nil, 0
		for side, f in feet do
			if f.S == nil and spots[side].Free < 0.5 then
				local p, yaw = goal(side)
				local turned = math.abs((yaw - f.Yaw + math.pi) % (2 * math.pi) - math.pi)
				local off = (p + velocity * 0.1 - f.P).Magnitude / s + math.max(0, turned - 0.5) * 0.6
				if off > far then
					worst, far = side, off
				end
			end
		end
		local limitNow = if dance then 0.17 elseif pace > 0.5 then 0.2 else 0.32
		if worst and far > limitNow then
			local f = feet[worst]
			f.S, f.From, f.FromYaw, f.Up0, f.Pitch0 = 0, f.P, f.Yaw, 0, 0
			f.For = math.clamp(0.3 - 0.022 * pace - 0.06 * math.max(0, far - 0.8), 0.14, 0.3) * slow
			f.Lift = (0.13 + 0.12 * math.min(far, 1.4)) * self.LiftStyle
			f.Far = far
			if dance then
				f.For, f.Lift = 0.15, 0.08 + 0.12 * math.min(far, 1)
			end
		end
	end

	local footAt, pitch = {}, {}
	local stand, standing = ZERO, 0
	for side, f in feet do
		local p, yaw = goal(side)
		pitch[side] = 0
		if dance ~= "slide" then
			f.Slip = nil
		end
		if walking then
			pitch[side] = if f.Air then f.Pitch or 0 else 0
			if not f.Air then
				f.Yaw = turnTo(f.Yaw, yawOf(base.LookVector), 1 - math.exp(-2.5 * dt))
			end
		elseif dance == "slide" then
			-- From wherever it was, not in one jump.
			local slip = f.Slip or { P = f.P - p, Yaw = turnTo(0, f.Yaw - yaw, 1), Up = f.Up or 0 }
			local left = math.exp(-14 * dt)
			slip.P *= left
			slip.Yaw *= left
			slip.Up *= left
			f.Slip = slip
			f.P, f.Yaw, f.Up, f.S = p + slip.P, yaw + slip.Yaw, slip.Up, nil
			stand += f.P
			standing += 1
		elseif f.S then
			f.S += dt
			local a = math.clamp(f.S / f.For, 0, 1)
			local remaining = math.max(0, f.For - f.S)
			local to = p + limit(velocity * (remaining + f.For * 0.55), 1.1 * s)
			local e = a * a * (3 - 2 * a)
			f.P = f.From:Lerp(to, e)
			f.Yaw = turnTo(f.FromYaw, yaw, e)
			f.Up = f.Lift * s * math.sin(math.pi * a ^ 0.85) + (f.Up0 or 0) * (1 - a * a)
			pitch[side] = (f.Pitch0 or 0) * (1 - e) - 0.3 * math.min(f.Far, 1) * math.sin(math.pi * a) * (1 - a)
			if a >= 1 then
				f.S, f.Up = nil, 0
				local strength = math.clamp(0.25 + 0.35 * f.Far + 0.12 * pace, 0.2, 1)
				self.Landed = { Position = f.P, Strength = strength, Side = side }
				if not self.Calm then
					self._root.V -= Vector3.new(0, (0.35 + 0.5 * self.Mass) * strength, 0)
					self._rattle = math.max(self._rattle, 0.3 * strength * (0.4 + self.Mass))
				end
			end
		else
			f.Yaw = turnTo(f.Yaw, yaw, 1 - math.exp(-(if dance then 14 else 3.5) * dt)) -- turning on the ball of the foot
			stand += f.P
			standing += 1
		end
		local free = spots[side].Free
		if free > 0 then -- the clip has lifted this foot itself: a kick, a jump
			f.P = f.P:Lerp(p, free)
			local up = math.max(0, (base * spots[side].At).Y - base.Position.Y)
			f.Up = if f.S then f.Up + (up - f.Up) * free else up * free -- in the middle of a step it goes over into the clip
			if free > 0.95 then
				f.S = nil
			end
		end
		footAt[side] = base:PointToObjectSpace(Vector3.new(f.P.X, base.Position.Y, f.P.Z) + Vector3.new(0, f.Up, 0))
	end

	-- The weight goes over the foot that stays down; the knees give when a foot is far off.
	local toward = ZERO
	if standing == 1 and not walking then
		toward = limit(flat(base:PointToObjectSpace(stand)) * 0.2, 0.16 * s)
	end
	self._shift = self._shift:Lerp(toward, 1 - math.exp(-9 * dt))
	local shift = Vector3.new(self._shift.X, 0, self._shift.Z * 0.5) * w
	local most = if walking then 0.95 elseif self._gaitW > 0.3 then 0.7 else 0.4
	local ahead = {}
	for side, f in feet do
		ahead[side] = flat(base:VectorToObjectSpace(CFrame.Angles(0, f.Yaw, 0).LookVector)).Unit
	end
	local drop, rise = 0, 0
	for side, f in feet do
		if spots[side].Free < 1 and not (walking and f.Air) then
			local hip = (hips + shift) * joints["Thigh" .. side].Joint
			local reach = (joints["Shin" .. side].Joint.Magnitude + bone) * 0.985
			local target = footAt[side]
			if ankles then
				target = ankleOver(target, ahead[side], rollFor(hip, target, ahead[side], boot, reach, s, most), boot, s)
			end
			local to = target - hip
			local across = math.min(flat(to).Magnitude, reach * 0.95)
			-- Begins gently a little before the leg is straight: no knee snaps through.
			local short, soft = -to.Y - math.sqrt(reach * reach - across * across), DROP_SOFT * s
			short = if short > soft then short else math.max(0, short + soft) ^ 2 / (4 * soft)
			drop = math.max(drop, short * (1 - spots[side].Free))
			-- And no knee folds until the shin lies in the floor. (A dance may kneel.)
			if dance == nil then
				local near = self.Crouch * s - to.Magnitude + soft
				rise = math.max(rise, math.min(math.max(0, near), near * near / (4 * soft)) * (1 - spots[side].Free))
			end
		end
	end
	shift -= Vector3.new(0, (math.min(drop, 0.7 * s) - rise) * w, 0)
	pose.Root += shift / s
	hips += shift

	for side, f in feet do
		local forward = (ahead[side] + hips.LookVector * 0.5).Unit
		local hip = hips * joints["Thigh" .. side].Joint
		local foot = footAt[side]
		local thigh, shin
		local use = w * (1 - spots[side].Free)
		if ankles then
			local roll = pitch[side]
			local reach = (joints["Shin" .. side].Joint.Magnitude + bone) * 0.985
			local least = rollFor(hip, foot, ahead[side], boot, reach, s, most)
			if math.abs(least) > math.abs(roll) then
				roll = least
			end
			if f.Rolled and not (walking or jump) then
				roll = f.Rolled + math.clamp(roll - f.Rolled, -ROLL_SPEED * dt, ROLL_SPEED * dt)
			end
			f.Rolled = roll
			thigh, shin = solve(hips, hip, joints["Shin" .. side].Joint, ankleOver(foot, ahead[side], roll, boot, s), forward, s, bone)
			boots[side] = { CFrame.lookAlong(ZERO, ahead[side]) * CFrame.Angles(roll, 0, 0), use }
		else
			thigh, shin = solve(hips, hip, joints["Shin" .. side].Joint, foot, forward, s)
			-- The boot is stiff: whichever end of it points down has to stay above the floor.
			local leg = hips.Rotation * thigh * shin
			local low = math.min(0, leg:VectorToWorldSpace(Vector3.new(0, 0, TOE * s)).Y, leg:VectorToWorldSpace(Vector3.new(0, 0, HEEL * s)).Y)
			if low < -0.01 and spots[side].Free < 0.5 then
				thigh, shin = solve(hips, hip, joints["Shin" .. side].Joint, foot - Vector3.new(0, low, 0), forward, s)
			end
		end
		rot["Thigh" .. side] = rot["Thigh" .. side]:Lerp(thigh, use)
		rot["Shin" .. side] = rot["Shin" .. side]:Lerp(shin, use)
	end
end

-- Forgets everything that was still swinging (a jump in time).
function Motion:Reset()
	self._blend = nil
	self._feet, self._base, self._gait = nil, nil, nil
	self._gaitW, self._impact = 0, 0
	table.clear(self._last)
	table.clear(self._speed)
	self._rootSpeed = ZERO
	for _, list in { self._sway, self._react } do
		for _, s in list do
			s.X, s.V = ZERO, ZERO
		end
	end
	self._root.X, self._root.V = ZERO, ZERO
	self._rattle, self._shift = 0, ZERO
end

return RobotMotion
