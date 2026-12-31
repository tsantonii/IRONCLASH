--!strict
--[[
	CosmeticAnimations
	Owner: Person 2 (Combat) for the rig, Person 3 for the moves. Only for show.

	The motions of Config.Cosmetics: emotes, knock-out finishers and victory scenes, for RobotRig (and, through
	World/Emotes, for players' own characters). Named after their cosmetic id.

	A move is a list of keys { seconds, pose, "flow"? }. A pose turns joints, in degrees { x, y, z }:
	    H hips  T torso  N head  UL UR upper arms  FL FR forearms  TL TR thighs  SL SR shins
	    X+ swings a limb forward and up, a thigh forward; knees bend with X-. Left arm out = Z-, right arm out = Z+.
	    At = { x, up, z }  moves the whole robot; `up` is height above the ground, because every key is put down on
	    the ground by itself (the lowest corner of the body), so nobody ever floats or sinks.
	Joints a pose leaves out are in STAND. "flow" passes through the key without stopping (spins, somersaults).

	  Build(Data) -> { [id] = RobotRig animation }      Data = RobotAnimations
	  Compile(Data, moves) -> the same for any list of moves; Mirror, With, Stand: what they are written with
	  (Shared.Combat.CharacterAnimations)
	  Ground(Data) -> fn(rotations) -> how much to raise a pose so that it touches the ground
]]

local RobotMotion = require(script.Parent.RobotMotion)

local CosmeticAnimations = {}

type Pose = { [string]: any }
type Key = { any }

local JOINTS = {
	H = "Hips", T = "Torso", N = "Head", UL = "UpperArmL", UR = "UpperArmR", FL = "ForearmL", FR = "ForearmR",
	TL = "ThighL", TR = "ThighR", SL = "ShinL", SR = "ShinR",
}
local SWAP = { UL = "UR", UR = "UL", FL = "FR", FR = "FL", TL = "TR", TR = "TL", SL = "SR", SR = "SL" }

local STAND: Pose = {
	H = { 0, 0, 0 }, T = { -2, 0, 0 }, N = { 0, 0, 0 },
	UL = { 10, 0, -12 }, UR = { 10, 0, 12 }, FL = { 25, 0, 0 }, FR = { 25, 0, 0 },
	TL = { 6, 0, -5 }, TR = { 6, 0, 5 }, SL = { -9, 0, 3 }, SR = { -9, 0, -3 },
}

-- The same pose the other way round.
local function mirror(pose: Pose): Pose
	local out: Pose = {}
	for joint, a in pose do
		if joint == "At" then
			out.At = { -a[1], a[2], a[3] }
		else
			out[SWAP[joint] or joint] = { a[1], -a[2], -a[3] }
		end
	end
	return out
end

local function with(base: Pose, more: Pose): Pose
	local out = table.clone(base)
	for k, v in more do
		out[k] = v
	end
	return out
end

-- Lying or tumbling: turned `yaw` about the vertical, then tipped (x- = on its front, x+ = on its back).
local function tip(yaw: number, x: number, z: number?): CFrame
	return CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(x), 0, math.rad(z or 0))
end

local MOVES: { [string]: { Loop: boolean?, Down: boolean?, Keys: { Key } } } = {}

-- left, right, left, right ... `beat` seconds apart, for a dance.
local function sway(id: string, beat: number, poses: { Pose })
	local keys: { Key } = {}
	for i, pose in poses do
		table.insert(keys, { (i - 1) * beat, pose })
	end
	for i, pose in poses do
		table.insert(keys, { (#poses + i - 1) * beat, mirror(pose) })
	end
	table.insert(keys, { #poses * 2 * beat, poses[1] })
	MOVES[id] = { Loop = true, Keys = keys }
end

---------------------------------------------------------------- Emotes

do
	local up = { UR = { 0, 0, 150 }, UL = { 8, 0, -14 }, N = { 4, -8, 5 }, T = { 0, 0, -4 } }
	MOVES.Emote_Wave = { Loop = true, Keys = {
		{ 0, with(up, { FR = { 0, 0, 35 } }) }, { 0.3, with(up, { FR = { 0, 0, -30 }, T = { 0, 0, -7 } }) },
		{ 0.6, with(up, { FR = { 0, 0, 35 } }) }, { 0.9, with(up, { FR = { 0, 0, -30 }, T = { 0, 0, -7 } }) }, { 1.2, with(up, { FR = { 0, 0, 35 } }) },
	} }
	local wind = { UR = { 60, 0, 25 }, FR = { 115, 0, 0 }, UL = { -10, 0, -25 }, FL = { 70, 0, 0 }, TL = { 24, 0, -8 }, TR = { 24, 0, 8 }, SL = { -44, 0, 4 }, SR = { -44, 0, -4 }, T = { -10, 14, 0 } }
	local punch = { UR = { 168, 0, 8 }, FR = { 8, 0, 0 }, UL = { 0, 0, -30 }, FL = { 95, 0, 0 }, T = { 6, -10, 0 }, N = { 18, 0, 0 }, At = { 0, 0.5, 0 }, TL = { 4, 0, -10 }, TR = { 30, 0, 6 }, SR = { -60, 0, 0 } }
	MOVES.Emote_Cheer = { Loop = true, Keys = { { 0, wind }, { 0.28, punch }, { 0.56, wind }, { 0.84, punch }, { 1.1, mirror(wind) }, { 1.38, mirror(punch) }, { 1.75, wind } } }
end

do
	-- Both arms on one line, up to the left: the straight one out, the other forearm beside it, across the face. The head
	-- goes down into that elbow, the chest leans away from the raised hand and the weight sits on the bent leg.
	local dab = {
		UL = { 8, 0, -122 }, FL = { 2, 0, 0 }, UR = { 138, 19, -58 }, FR = { 31, 0, 0 },
		N = { -36, -26, -34 }, T = { -9, -10, -7 }, H = { 0, -6, 3 }, TL = { 12, 0, -19 }, TR = { 34, 0, 13 }, SL = { -16, 0, 9 }, SR = { -56, 0, -6 },
	}
	local ready = { UL = { 40, 0, -20 }, UR = { 40, 0, 20 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, TL = { 22, 0, -8 }, TR = { 22, 0, 8 }, SL = { -40, 0, 4 }, SR = { -40, 0, -4 }, T = { -8, 0, 0 } }
	MOVES.Emote_Dab = { Loop = true, Keys = {
		{ 0, ready }, { 0.26, dab }, { 0.95, dab }, { 1.2, ready }, { 1.46, mirror(dab) }, { 2.15, mirror(dab) }, { 2.4, ready },
		{ 2.62, dab }, { 3.02, mirror(dab) }, { 3.42, dab }, { 4.0, dab }, { 4.3, ready },
	} }
end

do
	-- Straight lines, hard stops.
	local a = { UL = { 90, 0, 0 }, FL = { 0, 0, 0 }, UR = { 0, 0, 90 }, FR = { 0, 0, 90 }, N = { 0, 40, 0 }, T = { 0, 20, 0 } }
	local b = { UL = { 90, 0, 0 }, FL = { 90, 0, 0 }, UR = { 0, 0, 90 }, FR = { 0, 0, -90 }, N = { 0, -40, 0 }, T = { 0, 20, 0 } }
	local c = { UL = { 0, 0, -90 }, FL = { 0, 0, 90 }, UR = { 0, 0, 90 }, FR = { 0, 0, 90 }, N = { 0, 0, 0 }, T = { 0, -20, 0 }, H = { 0, -10, 0 } }
	local d = { UL = { -30, 0, -10 }, FL = { 90, 0, 0 }, UR = { 60, 0, 10 }, FR = { 90, 0, 0 }, T = { -35, 0, 0 }, N = { 20, 0, 0 } }
	MOVES.Emote_Robot = { Loop = true, Keys = {
		{ 0, a }, { 0.4, a }, { 0.55, b }, { 0.95, b }, { 1.1, c }, { 1.5, c }, { 1.65, mirror(c) }, { 2.05, mirror(c) }, { 2.2, mirror(a) }, { 2.6, mirror(b) },
		{ 3, mirror(b) }, { 3.2, d }, { 3.6, d }, { 3.75, mirror(d) }, { 4.15, mirror(d) }, { 4.4, a },
	} }
end

sway("Emote_Twist", 0.24, {
	{ H = { 0, 20, 0 }, T = { -6, -46, 0 }, UL = { 55, 0, -28 }, UR = { 20, 0, 30 }, FL = { 85, 0, 0 }, FR = { 85, 0, 0 }, TL = { 32, 0, -21 }, TR = { 32, 0, 21 }, SL = { -58, 0, 9 }, SR = { -58, 0, -9 }, N = { 0, 18, 0 } },
	{ H = { 0, 0, 0 }, T = { -4, 0, 0 }, UL = { 38, 0, -28 }, UR = { 38, 0, 28 }, FL = { 85, 0, 0 }, FR = { 85, 0, 0 }, TL = { 22, 0, -16 }, TR = { 22, 0, 16 }, SL = { -40, 0, 7 }, SR = { -40, 0, -7 } },
	{ H = { 0, -20, 0 }, T = { -8, 46, 0 }, UL = { 20, 0, -30 }, UR = { 55, 0, 28 }, FL = { 85, 0, 0 }, FR = { 85, 0, 0 }, TL = { 40, 0, -25 }, TR = { 40, 0, 25 }, SL = { -72, 0, 10 }, SR = { -72, 0, -10 }, N = { 0, -18, 0 } },
	{ H = { 0, 0, 0 }, T = { -4, 0, 0 }, UL = { 38, 0, -28 }, UR = { 38, 0, 28 }, FL = { 85, 0, 0 }, FR = { 85, 0, 0 }, TL = { 36, 0, -16 }, TR = { 36, 0, 16 }, SL = { -64, 0, 7 }, SR = { -64, 0, -7 } },
})

do
	local legs = { TL = { 26, 0, -14 }, TR = { 14, 0, 12 }, SL = { -36, 0, 8 }, SR = { -20, 0, -6 }, UL = { 48, 0, -14 }, UR = { 48, 0, 14 }, FL = { 95, 0, 20 }, FR = { 95, 0, -20 } }
	local down = with(legs, { T = { -40, 0, 0 }, N = { -38, 0, 0 } })
	local high = with(legs, { T = { 8, 0, 0 }, N = { 30, 0, 0 } })
	MOVES.Emote_Headbang = { Loop = true, Keys = {
		{ 0, high }, { 0.19, down }, { 0.38, high }, { 0.57, down }, { 0.76, high }, { 0.95, with(down, { T = { -36, 22, 0 } }) }, { 1.14, high }, { 1.33, with(down, { T = { -36, -22, 0 } }) }, { 1.52, high },
	} }
end

do
	local sky = { UR = { 12, 0, 148 }, FR = { 0, 0, 0 }, UL = { 0, 0, -38 }, FL = { 60, 0, 60 }, H = { 0, 0, -9 }, T = { 0, -14, 10 }, N = { 14, -24, 0 }, TL = { 4, 0, -8 }, TR = { 26, 0, 14 }, SL = { -6, 0, 8 }, SR = { -44, 0, -6 } }
	local floor = { UR = { 46, 0, -36 }, FR = { 0, 0, 0 }, UL = { 0, 0, -38 }, FL = { 60, 0, 60 }, H = { 0, 0, 9 }, T = { -14, 22, -10 }, N = { -16, 20, 0 }, TL = { 26, 0, -14 }, TR = { 4, 0, 8 }, SL = { -44, 0, 6 }, SR = { -6, 0, -8 } }
	-- Between the two the straight arm comes round in front of the chest, not through it.
	local pass = { UR = { 82, 0, 38 }, FR = { 6, 0, 0 }, UL = { 0, 0, -38 }, FL = { 60, 0, 60 }, T = { -7, 4, 0 }, N = { -1, -2, 0 }, TL = { 15, 0, -11 }, TR = { 15, 0, 11 }, SL = { -25, 0, 7 }, SR = { -25, 0, -7 } }
	local roll = { UL = { 80, 0, -10 }, UR = { 80, 0, 10 }, FL = { 95, 0, 30 }, FR = { 65, 0, -30 }, TL = { 26, 0, -10 }, TR = { 26, 0, 10 }, SL = { -48, 0, 4 }, SR = { -48, 0, -4 } }
	MOVES.Emote_Disco = { Loop = true, Keys = {
		{ 0, sky }, { 0.2, pass, "flow" }, { 0.4, floor }, { 0.6, pass, "flow" }, { 0.8, sky }, { 1, pass, "flow" }, { 1.2, floor }, { 1.4, pass, "flow" }, { 1.6, sky }, { 1.9, roll }, { 2.1, mirror(roll) }, { 2.3, roll }, { 2.5, mirror(roll) },
		{ 2.8, mirror(sky) }, { 3, mirror(pass), "flow" }, { 3.2, mirror(floor) }, { 3.4, mirror(pass), "flow" }, { 3.6, mirror(sky) }, { 3.8, mirror(pass), "flow" }, { 4, mirror(floor) }, { 4.4, sky },
	} }
end

do
	-- Whip: a low bounce, then the arm goes out over the wheel. Nae Nae: a hand up, rocking side to side.
	local bounce = { TL = { 40, 0, -16 }, TR = { 40, 0, 16 }, SL = { -66, 0, 8 }, SR = { -66, 0, -8 }, UL = { 20, 0, -20 }, UR = { 70, 0, 20 }, FL = { 80, 0, 0 }, FR = { 110, 0, 0 }, T = { -14, 0, 0 } }
	local whip = { TL = { 26, 0, -20 }, TR = { 34, 0, 18 }, SL = { -44, 0, 12 }, SR = { -58, 0, -10 }, UL = { -14, 0, -22 }, UR = { 92, 0, 4 }, FL = { 85, 0, 0 }, FR = { 4, 0, 0 }, T = { -10, 24, 6 }, H = { 0, 10, 4 }, N = { -6, -16, 0 } }
	local nae = { TL = { 34, 0, -22 }, TR = { 34, 0, 22 }, SL = { -56, 0, 12 }, SR = { -56, 0, -12 }, UL = { 24, 0, -34 }, UR = { 14, 0, 158 }, FL = { 95, 0, 30 }, FR = { 10, 0, -14 }, H = { 0, 0, 11 }, T = { -4, 0, -22 }, N = { 0, 0, 10 }, At = { 0.4, 0, 0 } }
	local back = with(nae, { H = { 0, 0, -11 }, T = { -4, 0, 20 }, N = { 0, 0, -10 }, UR = { 14, 0, 176 }, At = { -0.4, 0, 0 } })
	MOVES.Emote_WhipNaeNae = { Loop = true, Keys = {
		{ 0, bounce }, { 0.3, whip }, { 0.75, whip }, { 0.98, bounce }, { 1.28, whip }, { 1.73, whip }, { 2, nae }, { 2.35, back }, { 2.7, nae }, { 3.05, back }, { 3.4, nae }, { 3.75, back }, { 4.05, bounce },
	} }
end

do
	-- Straight arms swing from one side to the other, both in front, then one behind; hips go the other way.
	local front = { UL = { 34, 0, 34 }, UR = { 28, 0, 46 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, H = { 0, 0, 13 }, T = { -4, 0, -15 }, TL = { 12, 0, -16 }, TR = { 12, 0, 0 }, SL = { -18, 0, 0 }, SR = { -18, 0, -10 }, At = { -0.22, 0, 0 } }
	local wrap = { UL = { -30, 0, 26 }, UR = { 30, 0, 46 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, H = { 0, 0, 13 }, T = { -4, 0, -15 }, TL = { 12, 0, -16 }, TR = { 12, 0, 0 }, SL = { -18, 0, 0 }, SR = { -18, 0, -10 }, At = { -0.22, 0, 0 } }
	MOVES.Emote_Floss = { Loop = true, Keys = {
		{ 0, front }, { 0.2, mirror(front) }, { 0.4, wrap }, { 0.6, mirror(front) }, { 0.8, front }, { 1, mirror(wrap) }, { 1.2, front },
	} }
end

sway("Emote_RunningMan", 0.2, {
	{ TL = { 74, 0, -4 }, SL = { -84, 0, 0 }, TR = { -8, 0, 4 }, SR = { -10, 0, 0 }, UL = { 80, 0, -10 }, UR = { 80, 0, 10 }, FL = { 85, 0, 0 }, FR = { 85, 0, 0 }, T = { -12, 0, 0 }, At = { 0, 0.12, 0 } },
	{ TL = { 30, 0, -4 }, SL = { -28, 0, 0 }, TR = { -34, 0, 4 }, SR = { -24, 0, 0 }, UL = { 34, 0, -14 }, UR = { 34, 0, 14 }, FL = { 95, 0, 0 }, FR = { 95, 0, 0 }, T = { -18, 0, 0 }, N = { 8, 0, 0 } },
})

do
	local hip = { TL = { 14, 0, -8 }, TR = { 14, 0, 8 }, SL = { -24, 0, 4 }, SR = { -24, 0, -4 } }
	local function p(ul: any, fl: any, ur: any, fr: any, sideways: number): Pose
		return with(hip, { UL = ul, FL = fl, UR = ur, FR = fr, H = { 0, 0, sideways }, T = { -4, 0, -sideways * 1.2 } })
	end
	local rest = { 18, 0, 0 }
	local down, bent = { 10, 0, 0 }, { 25, 0, 0 }
	local out = { 88, 0, 0 }
	local headL, headR = { 128, 0, -18 }, { 128, 0, 18 }
	local hipL, hipR = { -12, 0, -30 }, { -12, 0, 30 }
	MOVES.Emote_Macarena = { Loop = true, Keys = {
		{ 0, p(down, bent, out, rest, 5) }, { 0.35, p(out, rest, out, rest, -5) },
		{ 0.7, p(out, rest, { 88, 0, 0 }, { 0, 0, 0 }, 5) }, { 1.05, p({ 88, 0, 0 }, { 0, 0, 0 }, { 88, 0, 0 }, { 0, 0, 0 }, -5) },
		{ 1.4, p(out, rest, { 80, 0, -36 }, { 70, 0, -30 }, 5) }, { 1.75, p({ 80, 0, 36 }, { 70, 0, 30 }, { 80, 0, -36 }, { 70, 0, -30 }, -5) },
		{ 2.1, p({ 80, 0, 36 }, { 70, 0, 30 }, headR, { 105, 0, -20 }, 5) }, { 2.45, p(headL, { 105, 0, 20 }, headR, { 105, 0, -20 }, -5) },
		{ 2.8, p(headL, { 105, 0, 20 }, hipR, { 80, 0, -50 }, 5) }, { 3.15, p(hipL, { 80, 0, 50 }, hipR, { 80, 0, -50 }, -5) },
		{ 3.45, p(hipL, { 80, 0, 50 }, hipR, { 80, 0, -50 }, 16) }, { 3.75, p(hipL, { 80, 0, 50 }, hipR, { 80, 0, -50 }, -16) }, { 4.05, p(hipL, { 80, 0, 50 }, hipR, { 80, 0, -50 }, 16) },
		{ 4.4, with(p(down, bent, down, bent, 0), { At = { 0, 0.6, 0 } }) }, { 4.75, p(down, bent, out, rest, 5) },
	} }
end

do
	local stepL = { TL = { 64, 0, -6 }, SL = { -76, 0, 0 }, TR = { 2, 0, 6 }, SR = { -20, 0, 0 }, UL = { -46, 0, -24 }, UR = { -46, 0, 24 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { -14, 8, 0 }, N = { 6, 0, 0 } }
	local heelL = { TL = { 46, 0, -4 }, SL = { -4, 0, 0 }, TR = { 14, 0, 4 }, SR = { -40, 0, 0 }, UL = { 62, 0, -22 }, UR = { 62, 0, 22 }, FL = { 55, 0, 0 }, FR = { 55, 0, 0 }, T = { -8, -6, 0 }, N = { 0, 0, 0 } }
	local goggles = { UL = { 92, 0, -26 }, UR = { 92, 0, 26 }, FL = { 122, 0, 30 }, FR = { 122, 0, -30 }, T = { 6, 0, 0 }, N = { 6, 0, 0 }, TL = { 20, 0, -8 }, TR = { 20, 0, 8 }, SL = { -34, 0, 4 }, SR = { -34, 0, -4 } }
	MOVES.Emote_Griddy = { Loop = true, Keys = {
		{ 0, stepL }, { 0.2, heelL }, { 0.4, mirror(stepL) }, { 0.6, mirror(heelL) }, { 0.8, stepL }, { 1, heelL }, { 1.2, mirror(stepL) }, { 1.4, mirror(heelL) },
		{ 1.65, goggles }, { 2.0, with(goggles, { T = { 6, 26, 0 }, N = { 6, 14, 0 } }) }, { 2.35, with(goggles, { T = { 6, -26, 0 }, N = { 6, -14, 0 } }) }, { 2.6, goggles }, { 2.85, stepL },
	} }
end

do
	local hold = { UL = { 38, 0, -58 }, FL = { 60, 0, -20 }, TL = { 22, 0, -18 }, TR = { 14, 0, 16 }, SL = { -30, 0, 10 }, SR = { -20, 0, -8 }, H = { 0, -14, 0 } }
	local strumA = with(hold, { UR = { 12, 0, 12 }, FR = { 74, 0, -48 }, T = { 6, -10, 0 }, N = { 14, 0, 0 } })
	local strumB = with(hold, { UR = { 2, 0, 18 }, FR = { 46, 0, -24 }, T = { -4, -10, 0 }, N = { -14, 0, 0 } })
	local mill = with(hold, { UR = { 172, 0, 10 }, FR = { 0, 0, 0 }, T = { 12, -10, 0 }, N = { 20, 0, 0 } })
	local knees = with(hold, { UR = { 12, 0, 12 }, FR = { 74, 0, -48 }, T = { 30, 0, 0 }, N = { 26, 0, 0 }, TL = { 0, 0, -16 }, TR = { 0, 0, 16 }, SL = { -113, 0, 0 }, SR = { -113, 0, 0 }, At = { 0, -0.12, 0 } })
	local kneesB = with(knees, { UR = { 2, 0, 18 }, FR = { 46, 0, -24 }, T = { 38, 0, 0 } })
	MOVES.Emote_AirGuitar = { Loop = true, Keys = {
		{ 0, strumA }, { 0.18, strumB }, { 0.36, strumA }, { 0.54, strumB }, { 0.72, strumA }, { 0.95, mill, "flow" }, { 1.15, strumB }, { 1.4, mill, "flow" }, { 1.6, strumB },
		{ 1.95, knees }, { 2.1, kneesB }, { 2.25, knees }, { 2.4, kneesB }, { 2.55, knees }, { 2.7, kneesB }, { 2.85, knees }, { 3.2, strumA },
	} }
end

do
	-- One foot flat and sliding back, the other up on its toe; then they swap. Away four steps, then a turn.
	local keys: { Key } = {}
	local glide = { TL = { 34, 0, -3 }, SL = { -62, 0, 0 }, TR = { -10, 0, 3 }, SR = { -2, 0, 0 }, UL = { -22, 0, -10 }, UR = { 30, 0, 10 }, FL = { 30, 0, 0 }, FR = { 40, 0, 0 }, T = { -10, 0, 0 }, N = { -14, 0, 0 } }
	for i = 0, 7 do
		local z = if i < 4 then i * 0.75 else (7 - i) * 0.75
		local base = if i % 2 == 0 then glide else mirror(glide)
		local turned = if i < 4 then 0 else 180
		table.insert(keys, { i * 0.42 + (if i < 4 then 0 else 0.35), with(base, { H = { 0, turned, 0 }, At = { 0, 0, z - 1.1 } }) })
	end
	table.insert(keys, { 8 * 0.42 + 0.7, with(glide, { H = { 0, 360, 0 }, At = { 0, 0, -1.1 } }) })
	MOVES.Emote_Moonwalk = { Loop = true, Keys = keys }
end

do
	local guard = { UL = { 58, 0, -8 }, UR = { 50, 0, 8 }, FL = { 108, 0, 18 }, FR = { 112, 0, -18 }, TL = { 26, 0, -8 }, TR = { 4, 0, 10 }, SL = { -36, 0, 4 }, SR = { -30, 0, -4 }, H = { 0, -18, 0 }, T = { -10, 0, 0 } }
	local jab = with(guard, { UL = { 92, 0, 4 }, FL = { 4, 0, 0 }, T = { -14, -18, 0 } })
	local cross = with(guard, { UR = { 92, 0, -6 }, FR = { 4, 0, 0 }, T = { -14, 34, 0 }, H = { 0, 4, 0 } })
	local hook = with(guard, { UL = { 84, 0, -58 }, FL = { 90, 0, 60 }, T = { -8, -40, 0 } })
	local upper = with(guard, { UR = { 120, 0, 0 }, FR = { 70, 0, 0 }, T = { 6, 26, 0 }, At = { 0, 0.3, 0 }, N = { 10, 0, 0 } })
	local duck = with(guard, { TL = { 62, 0, -14 }, TR = { 42, 0, 14 }, SL = { -96, 0, 4 }, SR = { -98, 0, -4 }, T = { -24, 0, 18 } })
	MOVES.Emote_Shadowbox = { Loop = true, Keys = {
		{ 0, guard }, { 0.14, jab }, { 0.3, guard }, { 0.44, jab }, { 0.6, cross }, { 0.8, guard }, { 1.05, duck }, { 1.3, with(duck, { T = { -24, 0, -18 } }) }, { 1.5, hook }, { 1.72, upper }, { 2, guard },
		{ 2.2, with(guard, { At = { 0, 0.25, 0 } }) }, { 2.4, guard }, { 2.6, with(guard, { At = { 0, 0.25, 0 } }) }, { 2.8, guard },
	} }
	local proud = { UL = { 4, 0, -10 }, UR = { 4, 0, 10 }, N = { 8, 0, 0 }, T = { 4, 0, 0 } }
	local open = { UL = { 10, 0, -96 }, UR = { 10, 0, 96 }, FL = { 10, 0, -8 }, FR = { 10, 0, 8 }, N = { 10, 0, 0 }, T = { 6, 0, 0 } }
	local bow = { UR = { 40, 0, -34 }, FR = { 70, 0, -30 }, UL = { -34, 0, -40 }, FL = { 6, 0, 0 }, T = { -58, 0, 0 }, N = { -16, 0, 0 }, H = { -14, 0, 0 }, TL = { 40, 0, -4 }, SL = { -14, 0, 0 }, TR = { 4, 0, 6 }, SR = { -34, 0, 0 } }
	MOVES.Emote_Bow = { Loop = true, Keys = { { 0, proud }, { 0.5, open }, { 0.8, open }, { 1.4, bow }, { 2.3, bow }, { 2.8, proud }, { 3.2, proud } } }
end

do
	local crouch = { TL = { 62, 0, -8 }, TR = { 62, 0, 8 }, SL = { -104, 0, 0 }, SR = { -104, 0, 0 }, T = { -26, 0, 0 }, UL = { -40, 0, -10 }, UR = { -40, 0, 10 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 } }
	local reach = { UL = { 170, 0, -8 }, UR = { 170, 0, 8 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, T = { 10, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 1.1, 0 }, TL = { 0, 0, -4 }, TR = { 0, 0, 4 }, SL = { 0, 0, 0 }, SR = { 0, 0, 0 } }
	local tuck = { TL = { 104, 0, -6 }, TR = { 104, 0, 6 }, SL = { -112, 0, 0 }, SR = { -112, 0, 0 }, UL = { 70, 0, -10 }, UR = { 70, 0, 10 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { -20, 0, 0 } }
	local stuck = { UL = { 0, 0, -150 }, UR = { 0, 0, 150 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, N = { 14, 0, 0 }, T = { 8, 0, 0 } }
	MOVES.Emote_Backflip = { Loop = true, Keys = {
		{ 0, STAND }, { 0.4, crouch }, { 0.55, reach, "flow" }, { 0.7, with(tuck, { H = { 100, 0, 0 }, At = { 0, 3.4, 0.2 } }), "flow" }, { 0.85, with(tuck, { H = { 200, 0, 0 }, At = { 0, 3.6, 0.4 } }), "flow" },
		{ 1, with(tuck, { H = { 300, 0, 0 }, At = { 0, 2, 0.5 } }), "flow" }, { 1.15, with(crouch, { H = { 360, 0, 0 }, At = { 0, 0, 0.5 } }) }, { 1.5, with(stuck, { At = { 0, 0, 0.5 } }) }, { 2.1, with(stuck, { At = { 0, 0, 0.3 } }) }, { 2.6, STAND },
	} }
end

do
	-- Flat on its front; the wave goes through chest, hips and legs.
	local arms = { UL = { 128, 0, -26 }, UR = { 128, 0, 26 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 } }
	local function worm(tilt: number, torso: number, head: number, thigh: number, shin: number, up: number, z: number): Pose
		return with(arms, { H = tip(0, -90 + tilt), T = { torso, 0, 0 }, N = { head, 0, 0 }, TL = { thigh, 0, -4 }, TR = { thigh, 0, 4 }, SL = { shin, 0, 0 }, SR = { shin, 0, 0 }, At = { 0, up, z } })
	end
	MOVES.Emote_Worm = { Loop = true, Keys = {
		{ 0, worm(20, 26, 30, -10, -20, 0, -0.6) }, { 0.22, worm(0, 0, 20, 10, -8, 0.35, -0.35), "flow" }, { 0.44, worm(-24, -26, 24, 24, -4, 0.15, -0.1) }, { 0.66, worm(-8, 14, 40, -26, -40, 0, 0.15), "flow" },
		{ 0.88, worm(20, 26, 30, -10, -20, 0, 0.4) }, { 1.1, worm(0, 0, 20, 10, -8, 0.35, 0.15), "flow" }, { 1.32, worm(-24, -26, 24, 24, -4, 0.15, -0.1) }, { 1.54, worm(-8, 14, 40, -26, -40, 0, -0.35), "flow" }, { 1.76, worm(20, 26, 30, -10, -20, 0, -0.6) },
	} }
	-- On its back, legs in a wide V, round and round; then a freeze.
	local keys: { Key } = {}
	local v = { UL = { 40, 0, -40 }, UR = { 40, 0, 40 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, T = { -24, 0, 0 }, N = { -30, 0, 0 } }
	for i = 0, 12 do
		local swing = if i % 2 == 0 then 1 else -1
		table.insert(keys, { i * 0.12, with(v, { H = tip(i * 90, 84, 14 * swing), TL = { 74 + 20 * swing, 0, -46 }, TR = { 74 - 20 * swing, 0, 46 }, SL = { -8, 0, 0 }, SR = { -8, 0, 0 } }), "flow" })
	end
	local freeze = { H = tip(1080, -150, 24), T = { 0, 0, 14 }, UL = { 172, 0, -24 }, UR = { 160, 0, 30 }, FL = { 10, 0, 0 }, FR = { 50, 0, 0 }, TL = { 60, 0, -30 }, SL = { -90, 0, 0 }, TR = { -10, 0, 34 }, SR = { -50, 0, 0 } }
	table.insert(keys, { 1.75, freeze })
	table.insert(keys, { 2.45, freeze })
	table.insert(keys, { 2.75, with(v, { H = tip(1080, 84, 14), TL = { 94, 0, -46 }, TR = { 54, 0, 46 }, SL = { -8, 0, 0 }, SR = { -8, 0, 0 } }) })
	MOVES.Emote_Breakdance = { Loop = true, Keys = keys }
end

---------------------------------------------------------------- KO finishers (played by the one who goes down)

local HURT = { UL = { 30, 0, -40 }, UR = { 30, 0, 40 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 14, 0, 0 }, N = { 26, 10, 0 }, TL = { 18, 0, -8 }, TR = { 4, 0, 8 }, SL = { -28, 0, 0 }, SR = { -20, 0, 0 } }
local FLAT = { UL = { 8, 0, -70 }, UR = { 8, 0, 70 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { 0, 0, 0 }, N = { 6, 24, 0 }, TL = { 6, 0, -14 }, TR = { 2, 0, 16 }, SL = { -6, 0, 0 }, SR = { -10, 0, 0 } }

do
	local stiff = { UL = { 0, 0, -6 }, UR = { 0, 0, 6 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, T = { 0, 0, 0 }, N = { 0, 0, 0 }, TL = { 0, 0, -3 }, TR = { 0, 0, 3 }, SL = { 0, 0, 0 }, SR = { 0, 0, 0 } }
	MOVES.KO_Timber = { Down = true, Keys = {
		{ 0, HURT }, { 0.25, with(stiff, { H = { 4, 0, 0 } }) }, { 0.45, with(stiff, { H = { -3, 0, 0 } }) }, { 0.62, with(stiff, { H = { 8, 0, 0 }, At = { 0, 0, 0.2 } }), "flow" }, { 0.85, with(stiff, { H = { 32, 0, 0 }, At = { 0, 0, 0.9 } }), "flow" },
		{ 1.05, with(stiff, { H = { 86, 0, 0 }, At = { 0, 0, 2.2 } }) }, { 1.18, with(stiff, { H = { 80, 0, 0 }, At = { 0, 0.25, 2.2 } }) }, { 1.32, with(stiff, { H = { 88, 0, 0 }, At = { 0, 0, 2.2 }, UL = { 0, 0, -30 }, UR = { 0, 0, 30 } }) },
	} }
	local limp = { UL = { -10, 0, -14 }, UR = { -14, 0, 14 }, FL = { 10, 0, 0 }, FR = { 6, 0, 0 }, N = { -30, 0, 0 } }
	MOVES.KO_FaceFirst = { Down = true, Keys = {
		{ 0, HURT }, { 0.35, with(limp, { TL = { 20, 0, -6 }, TR = { 20, 0, 6 }, SL = { -40, 0, 0 }, SR = { -40, 0, 0 }, T = { -16, 0, 8 } }) }, { 0.6, with(limp, { TL = { 14, 0, -6 }, TR = { 14, 0, 6 }, SL = { -30, 0, 0 }, SR = { -30, 0, 0 }, T = { -10, 0, -8 } }) },
		{ 0.85, with(limp, { TL = { 0, 0, -8 }, TR = { 0, 0, 8 }, SL = { -88, 0, 0 }, SR = { -88, 0, 0 }, T = { -14, 0, 0 } }) },
		{ 1.2, with(limp, { H = { -88, 0, 0 }, TL = { 0, 0, -8 }, TR = { 0, 0, 8 }, SL = { -4, 0, 0 }, SR = { -4, 0, 0 }, UL = { -8, 0, -20 }, UR = { -8, 0, 20 }, N = { 24, 0, 0 }, At = { 0, 0, -1.6 } }) },
		{ 1.32, with(limp, { H = { -84, 0, 0 }, TL = { 0, 0, -8 }, TR = { 0, 0, 8 }, SL = { -40, 0, 0 }, SR = { -52, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0.2, -1.6 } }) },
		{ 1.55, with(limp, { H = { -90, 0, 0 }, TL = { 0, 0, -12 }, TR = { 0, 0, 12 }, SL = { 0, 0, 0 }, SR = { 0, 0, 0 }, UL = { 0, 0, -26 }, UR = { 0, 0, 26 }, N = { 14, 34, 0 }, At = { 0, 0, -1.6 } }) },
	} }
end

do
	local keys: { Key } = { { 0, HURT, "flow" } }
	for i = 1, 9 do
		local fall = math.max(0, i - 5) / 4
		table.insert(keys, { 0.12 + i * 0.11, {
			H = tip(i * 110, 6 + 78 * fall), UL = { 0, 0, -84 }, UR = { 0, 0, 84 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, N = { 14, 0, 12 },
			TL = { 4, 0, -16 * fall }, TR = { 20 * (1 - fall), 0, 16 * fall }, SL = { -6, 0, 0 }, SR = { -44 * (1 - fall), 0, 0 }, At = { 0, 0.5 * math.sin(math.pi * i / 9), 1.2 * i / 9 },
		}, "flow" })
	end
	table.insert(keys, { 1.35, with(FLAT, { H = tip(1080, 88), At = { 0, 0, 1.4 } }) })
	MOVES.KO_Corkscrew = { Down = true, Keys = keys }
end

do
	local a = { UL = { 90, 0, -30 }, UR = { -20, 0, 80 }, FL = { 20, 0, -60 }, FR = { 90, 0, 0 }, N = { 20, 40, 10 }, T = { 6, 16, 10 }, TL = { 24, 0, -10 }, TR = { 10, 0, 10 }, SL = { -46, 0, 0 }, SR = { -20, 0, 0 } }
	local b = { UL = { 10, 0, -100 }, UR = { 110, 0, 10 }, FL = { 80, 0, 0 }, FR = { 10, 0, 50 }, N = { -20, -44, -14 }, T = { -14, -18, -8 }, TL = { 8, 0, -12 }, TR = { 34, 0, 12 }, SL = { -14, 0, 0 }, SR = { -66, 0, 0 } }
	local off = { UL = { 26, 0, -10 }, UR = { 26, 0, 10 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, N = { -44, 0, 0 }, T = { -52, 0, 0 }, TL = { 14, 0, -4 }, TR = { 14, 0, 4 }, SL = { -26, 0, 0 }, SR = { -26, 0, 0 } }
	MOVES.KO_ShortCircuit = { Down = true, Keys = {
		{ 0, HURT }, { 0.12, a }, { 0.24, b }, { 0.36, a }, { 0.45, mirror(b) }, { 0.54, mirror(a) }, { 0.64, b }, { 0.74, a }, { 0.84, mirror(a) }, { 0.95, with(b, { At = { 0, 0.3, 0 } }) },
		{ 1.15, off }, { 1.45, with(off, { UL = { 40, 0, -6 }, UR = { 40, 0, 6 } }) }, { 1.6, with(off, { UL = { 14, 0, -8 }, UR = { 14, 0, 8 }, T = { -56, 0, 0 } }) },
		{ 1.95, with(off, { T = { -50, 0, 0 }, TL = { 96, 0, -8 }, TR = { 96, 0, 8 }, SL = { -150, 0, 0 }, SR = { -150, 0, 0 }, UL = { 60, 0, -10 }, UR = { 60, 0, 10 } }) },
	} }
end

do
	local fly = { UL = { -20, 0, -20 }, UR = { -20, 0, 20 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, N = { 20, 0, 0 }, T = { 10, 0, 0 }, TL = { -8, 0, -6 }, TR = { 6, 0, 6 }, SL = { -10, 0, 0 }, SR = { -24, 0, 0 } }
	local flail = { UL = { 150, 0, -40 }, UR = { 60, 0, 60 }, FL = { 30, 0, 0 }, FR = { 60, 0, 0 }, TL = { 60, 0, -10 }, TR = { -10, 0, 14 }, SL = { -70, 0, 0 }, SR = { -40, 0, 0 }, N = { -10, 0, 0 } }
	MOVES.KO_BlastOff = { Down = true, Keys = {
		{ 0, HURT }, { 0.15, with(fly, { TL = { 40, 0, -6 }, TR = { 40, 0, 6 }, SL = { -76, 0, 0 }, SR = { -76, 0, 0 } }) }, { 0.32, with(fly, { At = { 0, 2.5, 0.2 } }), "flow" }, { 0.6, with(fly, { H = { 10, 90, 0 }, At = { 0, 6.4, 0.6 } }), "flow" },
		{ 0.85, with(flail, { H = { 20, 180, 0 }, At = { 0, 7.4, 0.9 } }), "flow" }, { 1.05, with(mirror(flail), { H = { 60, 250, 0 }, At = { 0, 5.4, 1.2 } }), "flow" }, { 1.25, with(FLAT, { H = tip(360, 88), At = { 0, 0, 1.6 } }) },
		{ 1.4, with(FLAT, { H = tip(360, 82), TL = { 40, 0, -14 }, TR = { 34, 0, 16 }, At = { 0, 0.55, 1.6 } }) }, { 1.6, with(FLAT, { H = tip(360, 88), At = { 0, 0, 1.6 } }) },
	} }
	local sag = { UL = { 16, 0, -14 }, UR = { 16, 0, 14 }, FL = { 8, 0, 0 }, FR = { 8, 0, 0 }, N = { -30, 0, 8 }, T = { -30, 0, 6 }, TL = { 44, 0, -14 }, TR = { 44, 0, 14 }, SL = { -78, 0, 0 }, SR = { -78, 0, 0 } }
	MOVES.KO_Meltdown = { Down = true, Keys = {
		{ 0, HURT }, { 0.2, { UL = { 70, 0, -50 }, UR = { 70, 0, 50 }, FL = { 90, 0, 0 }, FR = { 90, 0, 0 }, T = { 18, 0, 0 }, N = { 24, 0, 0 } } }, { 0.32, { UL = { 74, 0, -44 }, UR = { 66, 0, 56 }, FL = { 80, 0, 0 }, FR = { 98, 0, 0 }, T = { 16, 8, 0 }, N = { 20, 14, 0 } } },
		{ 0.44, { UL = { 66, 0, -56 }, UR = { 74, 0, 44 }, FL = { 98, 0, 0 }, FR = { 80, 0, 0 }, T = { 18, -8, 0 }, N = { 24, -14, 0 } } }, { 0.75, sag, "flow" }, { 1.15, with(sag, { TL = { 84, 0, -22 }, TR = { 84, 0, 22 }, SL = { -136, 0, 0 }, SR = { -136, 0, 0 }, T = { -50, 0, 10 } }), "flow" },
		{ 1.75, with(sag, { H = { -24, 0, 0 }, TL = { 116, 0, -34 }, TR = { 116, 0, 34 }, SL = { -150, 0, 0 }, SR = { -150, 0, 0 }, T = { -64, 0, 14 }, N = { -40, 0, 20 }, UL = { 70, 0, -40 }, UR = { 64, 0, 44 }, FL = { 20, 0, 0 }, FR = { 26, 0, 0 } }) },
	} }
	local kneel = { TL = { 0, 0, -8 }, TR = { 0, 0, 8 }, SL = { -90, 0, 0 }, SR = { -90, 0, 0 } }
	MOVES.KO_LastBow = { Down = true, Keys = {
		{ 0, HURT }, { 0.45, with(kneel, { UL = { 14, 0, -20 }, UR = { 14, 0, 20 }, T = { -20, 0, 0 }, N = { -30, 0, 0 } }) }, { 0.95, with(kneel, { UL = { 24, 0, -74 }, UR = { 24, 0, 74 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, T = { 18, 0, 0 }, N = { 40, 0, 0 } }) },
		{ 1.25, with(kneel, { UL = { 24, 0, -78 }, UR = { 24, 0, 78 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, T = { 22, 0, 0 }, N = { 42, 0, 0 } }) },
		{ 1.75, with(FLAT, { H = tip(0, 8, 84), TL = { 50, 0, 0 }, TR = { 34, 0, 0 }, SL = { -70, 0, 0 }, SR = { -50, 0, 0 }, UL = { 50, 0, -10 }, UR = { 70, 0, 6 }, FL = { 30, 0, 0 }, FR = { 40, 0, 0 }, N = { -10, 0, 0 }, At = { -0.8, 0, 0 } }) },
	} }
	MOVES.KO_Confetti = { Down = true, Keys = {
		{ 0, HURT }, { 0.2, { TL = { 50, 0, -10 }, TR = { 50, 0, 10 }, SL = { -90, 0, 0 }, SR = { -90, 0, 0 }, UL = { 40, 0, 20 }, UR = { 40, 0, -20 }, FL = { 90, 0, 0 }, FR = { 90, 0, 0 }, T = { -24, 0, 0 } } },
		{ 0.45, { UL = { 0, 0, -130 }, UR = { 0, 0, 130 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, TL = { 10, 0, -44 }, TR = { 10, 0, 44 }, SL = { -6, 0, 0 }, SR = { -6, 0, 0 }, T = { 16, 0, 0 }, N = { 24, 0, 0 }, H = { 20, 0, 0 }, At = { 0, 2.6, 0.6 } }, "flow" },
		{ 0.7, { UL = { 0, 0, -140 }, UR = { 0, 0, 140 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 }, TL = { 20, 0, -50 }, TR = { 20, 0, 50 }, H = { 60, 0, 0 }, At = { 0, 2.2, 1.2 } }, "flow" },
		{ 0.95, with(FLAT, { H = tip(0, 88), UL = { 0, 0, -130 }, UR = { 0, 0, 130 }, TL = { 4, 0, -34 }, TR = { 4, 0, 34 }, At = { 0, 0, 1.7 } }) },
		{ 1.1, with(FLAT, { H = tip(0, 84), UL = { 0, 0, -130 }, UR = { 0, 0, 130 }, TL = { 20, 0, -34 }, TR = { 20, 0, 34 }, At = { 0, 0.3, 1.7 } }) }, { 1.3, with(FLAT, { H = tip(0, 88), UL = { 0, 0, -120 }, UR = { 0, 0, 120 }, TL = { 4, 0, -34 }, TR = { 4, 0, 34 }, At = { 0, 0, 1.7 } }) },
	} }
end

do
	local keys: { Key } = { { 0, HURT }, { 0.3, { UL = { 160, 0, -20 }, UR = { 150, 0, 24 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, N = { 34, 0, 0 }, T = { 10, 0, 0 }, At = { 0, 0.6, 0 } }, "flow" } }
	for i = 1, 8 do
		local k = i / 8
		table.insert(keys, { 0.3 + i * 0.11, {
			H = tip(i * i * 14, -20 - 130 * k), UL = { 170, 0, -10 }, UR = { 170, 0, 10 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, TL = { 10 + 80 * k, 0, -8 }, TR = { 10 + 80 * k, 0, 8 }, SL = { -10 - 110 * k, 0, 0 }, SR = { -10 - 110 * k, 0, 0 },
			N = { 20, 0, 0 }, T = { -10 - 20 * k, 0, 0 }, At = { 0, 0.6 + 3.4 * k, 0 },
		}, "flow" })
	end
	table.insert(keys, { 1.45, with(FLAT, { H = tip(1080, 88), At = { 0, 0, 1.8 } }) })
	table.insert(keys, { 1.58, with(FLAT, { H = tip(1080, 82), TL = { 30, 0, -14 }, TR = { 24, 0, 16 }, At = { 0, 0.4, 1.8 } }) })
	table.insert(keys, { 1.78, with(FLAT, { H = tip(1080, 88), At = { 0, 0, 1.8 } }) })
	MOVES.KO_BlackHole = { Down = true, Keys = keys }

	local look = { UL = { 40, 0, -30 }, UR = { 150, 0, 6 }, FL = { 20, 0, 0 }, FR = { 60, 0, -20 }, N = { 40, 0, 0 }, T = { 10, 0, 0 } }
	local star = with(FLAT, { UL = { 0, 0, -110 }, UR = { 0, 0, 110 }, TL = { 0, 0, -34 }, TR = { 0, 0, 34 } })
	MOVES.KO_Meteor = { Down = true, Keys = {
		{ 0, HURT }, { 0.3, look }, { 0.62, look, "flow" }, { 0.76, with(star, { H = tip(0, 70), At = { 0, 0.2, 1.2 } }), "flow" }, { 0.84, with(star, { H = tip(0, 88), At = { 0, 0, 1.6 } }) },
		{ 1.0, with(star, { H = tip(0, 88), At = { 0, 0.5, 1.6 } }) }, { 1.18, with(star, { H = tip(0, 88), At = { 0, 0, 1.6 } }) }, { 1.5, with(star, { H = tip(0, 88), UR = { 60, 0, 90 }, At = { 0, 0, 1.6 } }) }, { 1.75, with(star, { H = tip(0, 88), At = { 0, 0, 1.6 } }) },
	} }
	MOVES.KO_GoldRush = { Down = true, Keys = {
		{ 0, HURT }, { 0.22, { H = { -8, 50, 0 }, UL = { 80, 0, -60 }, UR = { 60, 0, 70 }, FL = { 40, 0, 0 }, FR = { 60, 0, 0 }, T = { -10, 24, 0 }, N = { 0, 40, 0 } }, "flow" }, { 0.44, { H = { -4, -40, 0 }, UL = { 60, 0, -70 }, UR = { 80, 0, 60 }, FL = { 60, 0, 0 }, FR = { 40, 0, 0 }, T = { 8, -24, 0 }, N = { 0, -40, 0 } }, "flow" },
		{ 0.75, { TL = { 20, 0, -10 }, TR = { 20, 0, 10 }, SL = { -44, 0, 0 }, SR = { -44, 0, 0 }, T = { 20, 0, 0 }, N = { 30, 0, 0 }, UL = { 0, 0, -60 }, UR = { 0, 0, 60 } } },
		{ 1.1, with(FLAT, { H = tip(0, 60), TL = { 86, 0, -12 }, TR = { 86, 0, 12 }, SL = { -20, 0, 0 }, SR = { -20, 0, 0 }, At = { 0, 0, 1 } }), "flow" }, { 1.3, with(FLAT, { H = tip(0, 88), At = { 0, 0, 1.4 } }) },
	} }
end

---------------------------------------------------------------- Victory scenes (the winner; about five seconds)

do
	local arms = { UL = { 0, 0, -152 }, UR = { 0, 0, 152 }, FL = { 0, 0, -16 }, FR = { 0, 0, 16 }, N = { 16, 0, 0 }, T = { 8, 0, 0 } }
	local jump = with(arms, { At = { 0, 1.1, 0 }, TL = { 20, 0, -14 }, TR = { 20, 0, 14 }, SL = { -50, 0, 0 }, SR = { -50, 0, 0 } })
	local low = { TL = { 44, 0, -10 }, TR = { 44, 0, 10 }, SL = { -78, 0, 0 }, SR = { -78, 0, 0 }, UL = { 40, 0, -20 }, UR = { 40, 0, 20 }, FL = { 100, 0, 0 }, FR = { 100, 0, 0 }, T = { -14, 0, 0 } }
	local flex = { UL = { 0, 0, -92 }, UR = { 0, 0, 92 }, FL = { 0, 0, -116 }, FR = { 0, 0, 116 }, TL = { 20, 0, -18 }, TR = { 8, 0, 16 }, SL = { -28, 0, 10 }, SR = { -14, 0, -8 }, T = { 4, 0, 0 }, N = { 6, 24, 0 } }
	local pump = with(flex, { FL = { 0, 0, -134 }, FR = { 0, 0, 134 }, T = { 8, 0, 0 } })
	MOVES.Win_Champion = { Keys = {
		{ 0, low }, { 0.3, jump }, { 0.6, low }, { 0.9, jump }, { 1.25, arms }, { 1.9, with(arms, { T = { 10, 18, 0 } }) }, { 2.5, with(arms, { T = { 10, -18, 0 } }) }, { 2.9, low }, { 3.2, flex }, { 3.5, pump }, { 3.8, flex }, { 4.1, pump }, { 4.4, flex }, { 5, arms },
	} }
	local side = { H = { 0, 62, 0 }, UL = { 34, 0, -20 }, FL = { 96, 0, 0 }, UR = { 48, 0, -30 }, FR = { 96, 0, 0 }, T = { 6, 0, 0 }, N = { 0, -56, 0 }, TL = { 30, 0, -4 }, SL = { -44, 0, 0 }, TR = { 0, 0, 4 }, SR = { -6, 0, 0 } }
	local crab = { UL = { 40, 0, -30 }, UR = { 40, 0, 30 }, FL = { 70, 0, 40 }, FR = { 70, 0, -40 }, T = { -24, 0, 0 }, N = { 8, 0, 0 }, TL = { 34, 0, -18 }, TR = { 20, 0, 16 }, SL = { -48, 0, 8 }, SR = { -34, 0, -8 } }
	local kiss = with(flex, { FL = { 0, 0, -128 }, UL = { 0, 0, -96 }, UR = { 60, 0, 40 }, FR = { 60, 0, 0 }, N = { 4, 54, 0 }, T = { 0, 10, 0 } })
	MOVES.Win_FlexShow = { Keys = {
		{ 0, STAND }, { 0.35, flex }, { 0.6, pump }, { 0.85, flex }, { 1.1, pump }, { 1.4, side }, { 1.7, with(side, { T = { 12, 0, 0 } }) }, { 2, side }, { 2.35, mirror(side) }, { 2.65, with(mirror(side), { T = { 12, 0, 0 } }) }, { 2.95, mirror(side) },
		{ 3.3, crab }, { 3.5, with(crab, { T = { -30, 0, 0 } }) }, { 3.7, crab }, { 4.05, kiss }, { 4.4, kiss }, { 4.7, flex }, { 5, pump },
	} }
	local gaze = { UL = { -8, 0, -16 }, UR = { 170, 0, 14 }, FR = { 4, 0, 0 }, FL = { 80, 0, 50 }, N = { 34, -12, 0 }, T = { 10, 0, 0 } }
	local gazeB = with(gaze, { N = { 34, 22, 0 }, UR = { 160, 0, 34 } })
	MOVES.Win_Fireworks = { Keys = { { 0, low }, { 0.35, gaze }, { 1.2, gaze }, { 1.5, gazeB }, { 2.2, gazeB }, { 2.5, gaze }, { 3.1, with(arms, { N = { 30, 0, 0 } }) }, { 3.5, low }, { 3.8, jump }, { 4.1, low }, { 4.4, jump }, { 4.8, arms } } }
	local lift = { UL = { 168, 0, -16 }, UR = { 168, 0, 16 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, N = { 26, 0, 0 }, T = { 8, 0, 0 } }
	local take = { UL = { 128, 0, -14 }, UR = { 128, 0, 14 }, FL = { 24, 0, 0 }, FR = { 24, 0, 0 }, N = { 30, 0, 0 }, T = { 6, 0, 0 }, TL = { 26, 0, -8 }, TR = { 26, 0, 8 }, SL = { -48, 0, 0 }, SR = { -48, 0, 0 } }
	MOVES.Win_TitleBelt = { Keys = {
		{ 0, STAND }, { 0.5, with(STAND, { N = { 36, 0, 0 } }) }, { 1.1, take }, { 1.7, take }, { 2.1, lift }, { 2.9, with(lift, { T = { 8, 20, 0 } }) }, { 3.5, with(lift, { T = { 8, -20, 0 } }) }, { 3.8, with(lift, { At = { 0, 0.7, 0 } }) }, { 4, lift }, { 4.2, with(lift, { At = { 0, 0.7, 0 } }) }, { 4.5, lift }, { 5, with(lift, { N = { 34, 0, 0 } }) },
	} }
	local gather = { UL = { 30, 0, -50 }, UR = { 30, 0, 50 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { -30, 0, 0 }, N = { -30, 0, 0 }, TL = { 54, 0, -16 }, TR = { 54, 0, 16 }, SL = { -92, 0, 0 }, SR = { -92, 0, 0 } }
	local roar = { UL = { -10, 0, -118 }, UR = { -10, 0, 118 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 20, 0, 0 }, N = { 38, 0, 0 }, TL = { 16, 0, -20 }, TR = { 16, 0, 20 }, SL = { -26, 0, 10 }, SR = { -26, 0, -10 } }
	local call = { UR = { 172, 0, 4 }, FR = { 0, 0, 0 }, UL = { -14, 0, -30 }, FL = { 70, 0, 0 }, N = { 30, 0, 0 }, T = { 8, 14, 0 }, TL = { 22, 0, -14 }, SL = { -32, 0, 0 } }
	MOVES.Win_Thunder = { Keys = {
		{ 0, gather }, { 0.7, gather }, { 0.95, call }, { 1.6, call }, { 1.85, gather }, { 2.1, mirror(call) }, { 2.7, mirror(call) }, { 3.05, gather }, { 3.35, roar }, { 3.5, with(roar, { T = { 24, 4, 0 } }) }, { 3.65, roar }, { 3.8, with(roar, { T = { 24, -4, 0 } }) }, { 3.95, roar }, { 4.3, roar }, { 5, { UL = { 30, 0, 30 }, UR = { 34, 0, -30 }, FL = { 90, 0, 20 }, FR = { 90, 0, -20 }, N = { -8, 0, 0 } } },
	} }
	local relax = { UL = { 150, 0, -34 }, UR = { 150, 0, 34 }, FL = { 110, 0, 20 }, FR = { 110, 0, -20 }, TL = { 40, 0, -6 }, TR = { 16, 0, 8 }, SL = { -60, 0, 0 }, SR = { -20, 0, 0 }, N = { -8, 0, 0 }, T = { -6, 0, 0 } }
	local swim = { UL = { 100, 0, -70 }, UR = { 60, 0, 80 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, TL = { 30, 0, -14 }, TR = { -14, 0, 14 }, SL = { -40, 0, 0 }, SR = { -30, 0, 0 }, N = { 20, 0, 0 } }
	MOVES.Win_ZeroG = { Keys = {
		{ 0, low }, { 0.4, with(swim, { At = { 0, 1.2, 0 } }), "flow" }, { 1.0, with(mirror(swim), { H = { -20, 60, 8 }, At = { 0.4, 2.8, 0 } }), "flow" }, { 1.5, with(swim, { H = { -120, 60, 0 }, At = { 0.2, 3.6, 0 } }), "flow" }, { 2, with(swim, { H = { -240, 40, 0 }, At = { 0, 3.8, 0 } }), "flow" },
		{ 2.5, with(relax, { H = { -340, 0, 0 }, At = { 0, 3.4, 0 } }), "flow" }, { 3, with(relax, { H = { -330, 0, 6 }, At = { -0.2, 3.7, 0 } }), "flow" }, { 3.6, with(relax, { H = { -332, 0, -6 }, At = { 0.2, 3.3, 0 } }), "flow" }, { 4.2, with(relax, { H = { -350, 0, 0 }, At = { 0, 2, 0 } }), "flow" }, { 4.65, with(low, { H = { -360, 0, 0 } }) }, { 5, with(arms, { H = { -360, 0, 0 } }) },
	} }
	local kissHand = { UR = { 84, 0, -16 }, FR = { 130, 0, -10 }, UL = { 0, 0, -20 }, N = { -6, 0, 0 } }
	local blow = { UR = { 60, 0, 80 }, FR = { 10, 0, 10 }, UL = { 0, 0, -20 }, N = { 8, -20, 0 }, T = { 4, -14, 0 } }
	local bow = { UR = { 40, 0, -34 }, FR = { 70, 0, -30 }, UL = { -34, 0, -40 }, FL = { 6, 0, 0 }, T = { -58, 0, 0 }, N = { -16, 0, 0 }, H = { -14, 0, 0 }, TL = { 40, 0, -4 }, SL = { -14, 0, 0 }, TR = { 4, 0, 6 }, SR = { -34, 0, 0 } }
	local open = { UL = { 10, 0, -96 }, UR = { 10, 0, 96 }, FL = { 10, 0, -8 }, FR = { 10, 0, 8 }, N = { 10, 0, 0 }, T = { 6, 0, 0 } }
	MOVES.Win_Encore = { Keys = { { 0, STAND }, { 0.4, open }, { 0.8, open }, { 1.2, bow }, { 1.9, bow }, { 2.3, open }, { 2.6, kissHand }, { 2.95, blow }, { 3.2, mirror(kissHand) }, { 3.5, mirror(blow) }, { 3.9, bow }, { 4.6, bow }, { 5, open } } }
	local arm = { UL = { -24, 0, -28 }, UR = { -24, 0, 28 }, FL = { 4, 0, 0 }, FR = { 4, 0, 0 }, N = { 30, 0, 0 }, T = { 8, 0, 0 }, TL = { 0, 0, -6 }, TR = { 0, 0, 6 }, SL = { -4, 0, 0 }, SR = { -4, 0, 0 } }
	local hero = { UR = { 60, 0, 4 }, FR = { 4, 0, 0 }, UL = { -20, 0, -50 }, FL = { 10, 0, 0 }, TL = { 84, 0, -8 }, SL = { -92, 0, 0 }, TR = { 0, 0, 10 }, SR = { -96, 0, 0 }, T = { -28, 0, 0 }, N = { -14, 0, 0 } }
	MOVES.Win_Rocket = { Keys = {
		{ 0, low }, { 0.35, { UR = { 172, 0, 4 }, FR = { 0, 0, 0 }, UL = { 0, 0, -20 }, N = { 30, 0, 0 } } }, { 0.8, low }, { 1, with(arm, { At = { 0, 0.4, 0 } }), "flow" }, { 1.5, with(arm, { At = { 0, 4, 0 } }), "flow" }, { 2, with(arm, { H = { 0, 180, 0 }, At = { 0, 11, 0 } }), "flow" }, { 2.35, with(arm, { H = { 0, 360, 0 }, At = { 0, 13, 0 } }), "flow" },
		{ 2.7, with(hero, { H = { 0, 360, 0 }, At = { 0, 9, 0 } }), "flow" }, { 2.95, with(hero, { H = { 0, 360, 0 } }) }, { 3.8, with(hero, { H = { 0, 360, 0 } }) }, { 4.3, with(flex, { H = { 0, 360, 0 } }) }, { 4.65, with(pump, { H = { 0, 360, 0 } }) }, { 5, with(flex, { H = { 0, 360, 0 } }) },
	} }
	local sit = { TL = { 84, 0, -10 }, TR = { 84, 0, 10 }, SL = { -84, 0, 0 }, SR = { -84, 0, 0 }, UL = { 34, 0, -20 }, UR = { 34, 0, 20 }, FL = { 56, 0, 0 }, FR = { 56, 0, 0 }, T = { 4, 0, 0 }, N = { 4, 0, 0 }, At = { 0, 0, 1.1 } }
	local chin = with(sit, { UR = { 54, 0, -6 }, FR = { 118, 0, -14 }, N = { -6, -10, 6 }, T = { -8, -6, -5 }, TL = { 96, 0, -4 }, SL = { -60, 0, -20 } })
	MOVES.Win_Throne = { Keys = {
		{ 0, STAND }, { 0.6, with(STAND, { N = { 0, 40, 0 }, T = { 0, 20, 0 } }) }, { 1.1, STAND }, { 1.5, with(sit, { TL = { 50, 0, -10 }, TR = { 50, 0, 10 }, SL = { -74, 0, 0 }, SR = { -74, 0, 0 }, T = { -20, 0, 0 }, At = { 0, 0, 0.6 } }) }, { 1.9, sit }, { 2.5, sit }, { 3, chin }, { 4.2, chin }, { 4.6, with(sit, { UR = { 60, 0, 60 }, FR = { 70, 0, 60 } }) }, { 5, sit },
	} }
	local stride = { TL = { 28, 0, -4 }, SL = { -8, 0, 0 }, TR = { -22, 0, 4 }, SR = { -20, 0, 0 }, UL = { -18, 0, -14 }, UR = { 24, 0, 14 }, FL = { 30, 0, 0 }, FR = { 40, 0, 0 }, T = { -4, 6, 0 }, N = { -4, 0, 0 } }
	local calm = { UL = { 6, 0, -14 }, UR = { 6, 0, 14 }, N = { 6, 0, 0 } }
	MOVES.Win_Inferno = { Keys = {
		{ 0, with(gather, { At = { 0, 0, 0.8 } }) }, { 0.8, with(gather, { At = { 0, 0, 0.8 } }) }, { 1.1, with(roar, { At = { 0, 0, 0.8 } }) }, { 1.7, with(roar, { At = { 0, 0, 0.8 } }) }, { 2.1, with(calm, { At = { 0, 0, 0.8 } }) }, { 2.45, with(stride, { At = { 0, 0, 0.4 } }), "flow" }, { 2.85, with(mirror(stride), { At = { 0, 0, -0.1 } }), "flow" }, { 3.25, with(stride, { At = { 0, 0, -0.6 } }), "flow" },
		{ 3.65, with(calm, { At = { 0, 0, -1 } }) }, { 4, with(calm, { UL = { 30, 0, 30 }, UR = { 34, 0, -30 }, FL = { 90, 0, 20 }, FR = { 90, 0, -20 }, N = { -4, 0, 0 }, At = { 0, 0, -1 } }) }, { 5, with(calm, { UL = { 30, 0, 30 }, UR = { 34, 0, -30 }, FL = { 90, 0, 20 }, FR = { 90, 0, -20 }, N = { 8, 24, 0 }, At = { 0, 0, -1 } }) },
	} }
	-- A dance for the disco night: the emote's steps, five seconds of them.
	local disco = MOVES.Emote_Disco.Keys
	MOVES.Win_Disco = { Loop = true, Keys = disco }
end

---------------------------------------------------------------- Ready for the rig

local function frame(a: any): CFrame
	if typeof(a) == "CFrame" then
		return a
	end
	local turned = CFrame.Angles(math.rad(a[1]), math.rad(a[2]), math.rad(a[3]))
	return if a[4] then CFrame.Angles(0, math.rad(a[4]), 0) * turned else turned -- a fourth number: about the vertical first
end

CosmeticAnimations.Mirror, CosmeticAnimations.With, CosmeticAnimations.Stand = mirror, with, STAND

---------------------------------------------------------------- The body behind the moves

-- Dances and victories get what the poses leave out, always at the same times and in the same poses, so every dance stays
-- itself and on its beat: the hips answer the shoulders, the weight goes over the leg that carries it, the head looks
-- where it was looking, and a held pose locks with a small recoil and then lives on, instead of standing still.
local LOCKS = { Emote_Robot = true } -- a hard stop is the whole joke: recoil, but no pulse
local HOLD = 0.24 -- seconds; the same pose for longer than this is a hold

local function dressed(pose: Pose): Pose
	local full = with(STAND, pose)
	for _, v in full do
		if type(v) ~= "table" then
			return full -- tumbling: turned as one piece, leave it
		end
	end
	local t = full.T
	if pose.H == nil then
		full.H = { 0, -0.3 * t[2], -0.4 * t[3] }
	end
	if pose.N == nil then
		full.N = { -0.35 * t[1], -0.55 * t[2], -0.5 * t[3] }
	end
	-- The straighter leg carries. (Thighs: X+ is up; left is -x.)
	local at = full.At or { 0, 0, 0 }
	if at[1] == 0 and at[2] < 0.05 then
		local over = math.clamp((full.TL[1] - full.TR[1]) / 40, -1, 1) * 0.22
		full.At = { over, at[2], at[3] }
	end
	return full
end

-- From `a` through `b` and `much` beyond.
local function beyond(a: Pose, b: Pose, much: number): Pose
	local out = table.clone(b)
	for joint, to in b do
		local from = a[joint]
		if joint ~= "At" and type(to) == "table" and type(from) == "table" then
			local v = {}
			for i = 1, 3 do
				v[i] = to[i] + math.clamp((to[i] - from[i]) * much, -9, 9)
			end
			out[joint] = v
		end
	end
	return out
end

local function sunk(pose: Pose, much: number): Pose
	local out = table.clone(pose)
	for _, side in { "L", "R" } do
		local thigh, shin = pose["T" .. side], pose["S" .. side]
		if type(thigh) == "table" and type(shin) == "table" then
			out["T" .. side] = { thigh[1] + 7 * much, thigh[2], thigh[3] }
			out["S" .. side] = { shin[1] - 13 * much, shin[2], shin[3] }
		end
	end
	if type(pose.T) == "table" and type(pose.N) == "table" then
		out.T = { pose.T[1] - 3 * much, pose.T[2] * 1.05, pose.T[3] }
		out.N = { pose.N[1] + 4 * much, pose.N[2], pose.N[3] }
	end
	return out
end

local function alive(id: string, move: any): any
	local keys: { Key } = {}
	local before: Pose? = nil
	local old = move.Keys
	for i, key in old do
		local pose = dressed(key[2])
		table.insert(keys, { key[1], pose, key[3] })
		local nextKey = old[i + 1]
		local long = nextKey and nextKey[1] - key[1] or 0
		if nextKey and nextKey[2] == key[2] and long > HOLD and type(pose.H) == "table" and type(pose.T) == "table" then
			if before then
				keys[#keys][2] = beyond(before, pose, 0.07)
				table.insert(keys, { key[1] + math.min(0.13, long * 0.35), beyond(before, pose, -0.03) })
			end
			if not LOCKS[id] then
				table.insert(keys, { key[1] + long * 0.62, sunk(pose, 0.7) })
			end
		else
			before = pose
		end
	end
	local out = table.clone(move)
	out.Keys = keys
	return out
end

function CosmeticAnimations.Build(data: any): { [string]: any }
	local moves = {}
	for id, move in MOVES do
		local kind = string.sub(id, 1, 4)
		moves[id] = if kind == "Emot" or kind == "Win_" then alive(id, move) else move
	end
	return CosmeticAnimations.Compile(data, moves)
end

-- fn(rotations) -> how far a pose has to be raised to stand (or lie) on the ground, with the hips where they are when
-- standing.
function CosmeticAnimations.Ground(data: any): ({ [string]: CFrame }) -> number
	local parts = {}
	for i, part in data.Parts do
		local o, s = part.Offset, part.Size
		parts[i] = { Name = part.Name, Boot = string.sub(part.Name, 1, 4) == "Shin", Parent = part.Parent, Joint = CFrame.new(part.Joint[1], part.Joint[2], part.Joint[3]), Middle = Vector3.new(o[1], o[2], o[3]), Half = Vector3.new(s[1], s[2], s[3]) / 2 }
	end
	local world: { [string]: CFrame } = {}
	local function lowest(rot: { [string]: CFrame }): number
		local low = math.huge
		for _, part in parts do
			local at = part.Joint * rot[part.Name]
			if part.Parent then
				at = world[part.Parent] * at
			end
			world[part.Name] = at
			local half = part.Half
			local reach = math.abs(at.RightVector.Y) * half.X + math.abs(at.UpVector.Y) * half.Y + math.abs(at.LookVector.Y) * half.Z
			local bottom = (at * part.Middle).Y - reach
			if part.Boot then -- under an upright shin the boot lies flat, whatever the knee does (RobotRig)
				local flat = RobotMotion.Flat(at.UpVector.Y, 0)
				bottom += ((at * Vector3.new(0, RobotMotion.AnkleY, 0)).Y - RobotMotion.Boot - bottom) * flat
			end
			low = math.min(low, bottom)
		end
		return low
	end
	local still: { [string]: CFrame } = {}
	for _, part in data.Parts do
		still[part.Name] = CFrame.identity
	end
	local ground = lowest(still)
	return function(rot)
		return ground - lowest(rot)
	end
end

function CosmeticAnimations.Compile(data: any, moves: any): { [string]: any }
	local lift = CosmeticAnimations.Ground(data)

	local anims = {}
	for id, move in moves do
		local times, root, flow, up = {}, {}, {}, {}
		local tracks: { [string]: { CFrame } } = {}
		for _, joint in JOINTS do
			tracks[joint] = {}
		end
		for i, key in move.Keys do
			local pose = key[2]
			times[i] = key[1]
			flow[i] = key[3] == "flow"
			local rot = {}
			for short, joint in JOINTS do
				rot[joint] = frame(pose[short] or STAND[short])
				tracks[joint][i] = rot[joint]
			end
			local at = pose.At or { 0, 0, 0 }
			-- Fit: put on the ground in every frame, not just in the keys (RobotRig does it).
			up[i] = at[2]
			root[i] = Vector3.new(at[1], at[2] + (if move.Fit then 0 else lift(rot)), at[3])
		end
		anims[id] = {
			Name = id, Loop = move.Loop == true, Times = times, Length = times[#times], Tracks = tracks, Root = root, Flow = flow, Up = up,
			Hold = move.Loop ~= true, FullBody = true, Down = move.Down == true, Cosmetic = true,
		}
	end
	return anims
end

return CosmeticAnimations