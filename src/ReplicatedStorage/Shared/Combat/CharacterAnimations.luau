--!strict
--[[
	CharacterAnimations
	Owner: Person 2 (Combat). Only for show: nothing here changes a fight.

	Every campaign character's own way of standing, taunting, throwing its big punch and winning, after who it is
	(Shared.Combat.Characters: Tumbler juggles, Hammerhead circles, Chronos ticks). RobotRig plays these instead of the
	shared versions; walks, quick punches and knock-outs stay the ones Characters gives it.

	To change one: edit its poses below. To drop one: delete that line, and the shared version plays again.

	Poses are written as in Shared.Combat.CosmeticAnimations (degrees; X+ swings a limb forward and up, a torso back;
	left arm out = Z-, right arm out = Z+; torso and hips Y+ = turned to its left; At = moved, up = above the ground).
	  loop(beat, { pose, ... })    round and round; swing: the same poses, then all of them mirrored
	  act({ { seconds, pose } })   once, then back to standing. A taunt: the point of it before 0.8 s, done by 1.5 s
	  hit(wind up, strike)         the big punch. It lands at 0.4 s, when the fight says so
	  a pose's For = seconds until the next one, instead of the beat

	  CharacterAnimations.Build(Data) -> { ["Tumbler_Idle"] = RobotRig animation }
	  CharacterAnimations.Moves[id] -> { Idle = "Tumbler_Idle", ... }
]]

local Cosmetic = require(script.Parent.CosmeticAnimations) :: any
local mirror = Cosmetic.Mirror

local CharacterAnimations = {}

type Pose = { [string]: any }

-- All of these in one pose; later ones win.
local function p(...: Pose): Pose
	local out: Pose = {}
	for _, pose in { ... } do
		for joint, value in pose do
			out[joint] = value
		end
	end
	return out
end

local function loop(beat: number, poses: { Pose }): any
	local keys, t = {}, 0
	for _, pose in poses do
		table.insert(keys, { t, pose })
		t += pose.For or beat
	end
	table.insert(keys, { t, poses[1] })
	return { Loop = true, Keys = keys }
end

local function swing(beat: number, poses: { Pose }): any
	local all = table.clone(poses)
	for _, pose in poses do
		local other = mirror(p(pose, { For = { 0, 0, 0 } }))
		other.For = pose.For
		table.insert(all, other)
	end
	return loop(beat, all)
end

local function act(keys: { any }): any
	return { Keys = keys }
end

local function up(height: number): Pose
	return { At = { 0, height, 0 } }
end

---------------------------------------------------------------- Pieces of poses

local EASY = { TL = { 18, 0, -8 }, TR = { 18, 0, 8 }, SL = { -32, 0, 4 }, SR = { -32, 0, -4 } }
local LOW = { TL = { 42, 0, -13 }, TR = { 42, 0, 13 }, SL = { -72, 0, 6 }, SR = { -72, 0, -6 } }
local WIDE = { TL = { 14, 0, -22 }, TR = { 14, 0, 22 }, SL = { -24, 0, 14 }, SR = { -24, 0, -14 } }
local TALL = { TL = { 2, 0, -5 }, TR = { 2, 0, 5 }, SL = { -4, 0, 3 }, SR = { -4, 0, -3 } }
local STEP_L = { TL = { 48, 0, -7 }, SL = { -52, 0, 3 }, TR = { -20, 0, 8 }, SR = { -22, 0, -3 } }
local STEP_R = mirror(STEP_L)
local KNEEL = { TL = { 84, 0, -8 }, SL = { -86, 0, 0 }, TR = { -4, 0, 8 }, SR = { -90, 0, 0 } }
local KNEE_R = { TR = { 82, 0, 6 }, SR = { -92, 0, 0 }, TL = { 5, 0, -3 }, SL = { -10, 0, 2 } }
local KNEE_L = mirror(KNEE_R)
local HANG = { TL = { 12, 0, -5 }, TR = { -6, 0, 5 }, SL = { -34, 0, 0 }, SR = { -46, 0, 0 } }

local GUARD = p(EASY, { UL = { 55, 0, 16 }, UR = { 55, 0, -16 }, FL = { 95, 0, -6 }, FR = { 95, 0, 6 }, T = { -8, 0, 0 }, N = { 4, 0, 0 } })
local AKIMBO = { UL = { -12, 0, -48 }, UR = { -12, 0, 48 }, FL = { 24, 0, 92 }, FR = { 24, 0, -92 } }
local FOLDED = { UL = { 34, 0, 26 }, UR = { 38, 0, -26 }, FL = { 92, 0, 22 }, FR = { 92, 0, -22 } }
local BEHIND = { UL = { -36, 0, -14 }, UR = { -36, 0, 14 }, FL = { 24, 0, 40 }, FR = { 24, 0, -40 } }
local OPEN = { UL = { 10, 0, -88 }, UR = { 10, 0, 88 }, FL = { 12, 0, -8 }, FR = { 12, 0, 8 } }
local UP = { UL = { 168, 0, -16 }, UR = { 168, 0, 16 }, FL = { 14, 0, 0 }, FR = { 14, 0, 0 } }
local FLEX = { UL = { 0, 0, -92 }, UR = { 0, 0, 92 }, FL = { 0, 0, -105 }, FR = { 0, 0, 105 } }
local PRAY = { UL = { 44, 0, 24 }, UR = { 44, 0, -24 }, FL = { 98, 0, 8 }, FR = { 98, 0, -8 } }
local LIMP = { UL = { 4, 0, -10 }, UR = { 4, 0, 10 }, FL = { 8, 0, 0 }, FR = { 8, 0, 0 } }
local CLAWS = { UL = { 58, 0, -34 }, UR = { 58, 0, 34 }, FL = { 78, 0, 0 }, FR = { 78, 0, 0 } }
local HUNCH = { T = { -30, 0, 0 }, N = { 26, 0, 0 } }

-- From the guard, back, and through. The strike is held for a moment.
local function hit(wind: Pose, strike: Pose): any
	local through = p(strike)
	if strike.T then
		local t = strike.T
		through.T = { t[1] * 1.1, t[2] * 1.15, t[3] }
	end
	return act({ { 0, GUARD }, { 0.23, wind }, { 0.4, strike }, { 0.54, through }, { 0.8, GUARD } })
end

local WIND_R = p(EASY, { UR = { -30, 0, 34 }, FR = { 100, 0, 0 }, UL = { 60, 0, 10 }, FL = { 80, 0, 0 }, T = { 4, -36, 0 }, N = { 0, 26, 0 }, At = { 0, 0, 0.25 } })
local THROW_R = p(STEP_L, { UR = { 92, 0, -10 }, FR = { 6, 0, 0 }, UL = { -20, 0, -30 }, FL = { 90, 0, 0 }, T = { -14, 38, 0 }, N = { 4, -28, 0 }, At = { 0, 0, -0.55 } })
local LIFT_BOTH = p(TALL, { UL = { 176, 0, -10 }, UR = { 176, 0, 10 }, FL = { 34, 0, 0 }, FR = { 34, 0, 0 }, T = { 16, 0, 0 }, N = { 12, 0, 0 }, At = { 0, 0.1, 0.2 } })
local SLAM_BOTH = p(LOW, { UL = { 72, 0, 8 }, UR = { 72, 0, -8 }, FL = { 8, 0, 0 }, FR = { 8, 0, 0 }, T = { -36, 0, 0 }, N = { 22, 0, 0 }, At = { 0, 0, -0.55 } })

local MOVES: { [string]: { [string]: any } } = {}

---------------------------------------------------------------- Training Bots

do -- A dummy on a spring: arms out, wobbling. "Please hit me gently."
	local post = p(TALL, { UL = { 0, 0, -84 }, UR = { 0, 0, 84 }, FL = { 6, 0, 10 }, FR = { 6, 0, -10 }, H = { 0, 0, 7 }, T = { 0, 6, 7 }, N = { 0, 0, -16 } })
	local cower = p(LOW, { UL = { 96, 0, 24 }, UR = { 96, 0, -24 }, FL = { 110, 0, 10 }, FR = { 110, 0, -10 }, T = { -16, 0, 0 }, N = { -20, 0, 0 } })
	MOVES.PracticeDummy = {
		Idle = swing(0.55, { post, p(post, { H = { 0, 0, 3 }, T = { -5, 0, 2 }, N = { -6, 0, 4 } }) }),
		Taunt = act({ { 0, GUARD }, { 0.25, cower }, { 0.4, p(cower, { T = { -16, 7, 0 } }) }, { 0.55, p(cower, { T = { -16, -7, 0 } }) }, { 0.7, p(cower, { T = { -16, 7, 0 } }) }, { 1, p(cower, { N = { 14, 20, 0 } }) }, { 1.3, GUARD } }),
		Heavy = hit(p(post, { H = { 0, -50, 0 }, T = { 0, -40, 0 } }), p(post, { H = { 0, 40, 0 }, T = { -10, 46, 0 }, UR = { 40, 0, 80 }, At = { 0, 0, -0.4 } })),
		Victory = loop(0.32, { p(post, { UL = { 0, 0, -50 }, UR = { 0, 0, 50 }, FL = { 80, 0, -30 }, FR = { 80, 0, 30 }, N = { 0, 0, 14 }, For = 0.7 }), p(EASY, UP), p(TALL, UP, up(0.45)), p(EASY, UP), p(TALL, UP, up(0.45)) }),
	}
end

do -- The sparring partner: light on its feet, by the book. "Hands up. Let's work."
	local shift = p(GUARD, { T = { -8, 9, 3 }, H = { 0, 6, 0 }, N = { 4, -8, 0 }, At = { -0.12, 0.12, 0 } })
	MOVES.SparringUnit = {
		Idle = swing(0.22, { shift, p(GUARD, { At = { -0.05, 0, 0 } }) }),
		Taunt = act({ { 0, GUARD }, { 0.2, p(EASY, { UL = { 70, 0, -20 }, UR = { 70, 0, 20 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 } }) }, { 0.35, p(EASY, { UL = { 70, 0, 26 }, UR = { 70, 0, -26 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 } }) }, { 0.5, p(EASY, { UL = { 70, 0, -20 }, UR = { 70, 0, 20 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 } }) }, { 0.65, p(EASY, { UL = { 70, 0, 26 }, UR = { 70, 0, -26 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 } }) }, { 1, p(GUARD, { N = { -14, 0, 0 } }) }, { 1.2, GUARD } }),
		Heavy = act({ { 0, GUARD }, { 0.13, p(STEP_L, { UL = { 92, 0, 8 }, FL = { 4, 0, 0 }, UR = { 40, 0, -10 }, FR = { 110, 0, 0 }, T = { -12, -30, 0 }, N = { 4, 24, 0 }, At = { 0, 0, -0.35 } }) }, { 0.25, p(EASY, { UR = { 50, 0, 60 }, FR = { 80, 0, 0 }, UL = { 50, 0, 14 }, FL = { 110, 0, 0 }, T = { -6, -44, -6 }, N = { 0, 34, 0 } }) }, { 0.4, p(STEP_L, { UR = { 78, 0, 26 }, FR = { 70, 0, -50 }, UL = { 50, 0, 14 }, FL = { 110, 0, 0 }, T = { -10, 50, 6 }, N = { 4, -36, 0 }, At = { 0, 0, -0.5 } }) }, { 0.8, GUARD } }),
		Victory = swing(0.17, { p(GUARD, { UR = { 90, 0, -6 }, FR = { 6, 0, 0 }, T = { -10, 26, 0 } }), GUARD, p(GUARD, { UR = { 118, 0, 0 }, FR = { 60, 0, 0 }, T = { 4, 24, 0 }, At = { 0, 0.15, 0 } }), GUARD }),
	}
end

do -- Seized-up joints that catch and let go, and a cough. "Cough... just a little rust."
	local stiff = p(EASY, { T = { -20, 6, 4 }, N = { 6, -10, -8 }, UL = { 20, 0, -18 }, UR = { 34, 0, 12 }, FL = { 60, 0, 0 }, FR = { 84, 0, 0 } })
	local cough = p(LOW, { UR = { 82, 0, -22 }, FR = { 118, 0, -8 }, UL = { 0, 0, -20 }, FL = { 40, 0, 0 }, T = { -34, 0, 0 }, N = { -22, 0, 0 } })
	local breath = p(EASY, cough, { T = { -14, 0, 0 }, N = { 6, 0, 0 } })
	MOVES.RustJabber = {
		Idle = loop(0.5, { stiff, p(stiff, { For = 0.12 }), p(stiff, { T = { -14, -4, -3 }, N = { 0, 14, 4 }, For = 0.6 }), p(stiff, { T = { -14, -4, -3 }, N = { 0, 18, 10 }, UR = { 44, 0, 12 }, For = 0.12 }), p(stiff, { T = { -24, 2, 2 }, UL = { 32, 0, -18 }, FL = { 80, 0, 0 } }) }),
		Taunt = act({ { 0, breath }, { 0.2, cough }, { 0.36, breath }, { 0.5, cough }, { 0.64, breath }, { 0.78, cough }, { 1.1, p(stiff, { N = { 10, 0, 0 } }) }, { 1.3, stiff } }),
		Heavy = hit(p(EASY, { UR = { 80, 0, -50 }, FR = { 60, 0, -40 }, UL = { 0, 0, -30 }, FL = { 50, 0, 0 }, T = { -20, 46, 8 }, N = { 6, -30, -10 } }), p(STEP_R, { UR = { 80, 0, 56 }, FR = { 10, 0, 10 }, UL = { -20, 0, -40 }, FL = { 60, 0, 0 }, T = { -16, -34, -8 }, N = { 8, 26, 10 }, At = { 0, 0, -0.6 } })),
		Victory = loop(0.2, { p(EASY, { UR = { 160, 0, 14 }, FR = { 20, 0, 0 }, UL = { 0, 0, -20 }, T = { 0, 0, 5 }, For = 0.9 }), breath, cough, breath, p(cough, { For = 0.4 }) }),
	}
end

do -- Tightens its own bolts. "You bent my favourite bolt."
	local palm = p(EASY, { UL = { 50, 0, 20 }, FL = { 70, 0, 10 }, UR = { 50, 0, 24 }, FR = { 92, 0, 0 }, T = { -10, -10, 0 } })
	local smack = p(palm, { UR = { 50, 0, -22 }, FR = { 80, 0, -14 }, T = { -14, 8, 0 }, N = { 0, -6, 0 } })
	local bolt = p(WIDE, { UL = { 60, 0, 8 }, FL = { 64, 0, 30 }, UR = { 66, 0, -26 }, FR = { 86, 0, -20 }, T = { -14, 14, 0 }, N = { -18, 14, 0 } })
	MOVES.BoltBruiser = {
		Idle = loop(0.3, { palm, p(smack, { For = 0.7 }), p(palm, { For = 0.18 }), p(smack, { For = 0.9 }) }),
		Taunt = act({ { 0, GUARD }, { 0.25, bolt }, { 0.45, p(bolt, { FR = { 86, 0, 26 } }) }, { 0.6, bolt }, { 0.8, p(bolt, { FR = { 86, 0, 26 } }) }, { 1.1, p(FLEX, WIDE) }, { 1.35, GUARD } }),
		Heavy = hit(p(LOW, { UL = { -10, 0, -20 }, FL = { 60, 0, 0 }, UR = { -10, 0, 20 }, FR = { 60, 0, 0 }, T = { -30, -20, 0 }, N = { 26, 10, 0 } }), p(WIDE, { UL = { 124, 0, 6 }, FL = { 50, 0, 0 }, UR = { 124, 0, -6 }, FR = { 50, 0, 0 }, T = { 8, 10, 0 }, N = { 14, 0, 0 }, At = { 0, 0.2, -0.65 } })),
		Victory = loop(0.35, { p(WIDE, FLEX, { T = { 0, 16, 0 } }), p(WIDE, FLEX, { T = { 0, 16, 0 }, FR = { 0, 0, 130 } }), p(WIDE, FLEX, { T = { 0, -16, 0 } }), p(WIDE, FLEX, { T = { 0, -16, 0 }, FL = { 0, 0, -130 } }) }),
	}
end

do -- Hands behind its back, chin up; salutes. "Drop and give me twenty rounds!"
	local rest = p(TALL, BEHIND, { T = { 6, 0, 0 }, N = { 8, 0, 0 } })
	local salute = p(TALL, { UR = { 70, 0, 66 }, FR = { 60, 0, 112 }, UL = { 0, 0, -6 }, FL = { 4, 0, 0 }, T = { 5, 0, 0 }, N = { 4, 0, 0 } })
	local order = p(STEP_L, { UR = { 92, 0, 2 }, FR = { 4, 0, 0 }, UL = { -12, 0, -40 }, FL = { 20, 0, 80 }, T = { -10, 14, 0 } })
	local march = p(KNEE_R, { UL = { 70, 0, 0 }, FL = { 20, 0, 0 }, UR = { -34, 0, 6 }, FR = { 10, 0, 0 }, T = { 4, 0, 0 }, N = { 6, 0, 0 } })
	MOVES.DrillSergeant = {
		Idle = loop(0.7, { rest, p(rest, { N = { 6, 30, 0 }, T = { 6, 8, 0 } }), p(rest, { At = { 0, 0.08, 0 }, T = { 8, 0, 0 } }), p(rest, { N = { 6, -30, 0 }, T = { 6, -8, 0 } }) }),
		Taunt = act({ { 0, rest }, { 0.2, salute }, { 0.65, salute }, { 0.85, order }, { 1.25, order }, { 1.45, rest } }),
		Heavy = hit(p(TALL, { UR = { 170, 0, 30 }, FR = { 60, 0, 0 }, UL = { 40, 0, 0 }, FL = { 90, 0, 0 }, T = { 10, -24, 0 } }), p(THROW_R, { UR = { 66, 0, -14 }, FR = { 6, 0, 0 }, T = { -28, 30, 0 } })),
		Victory = swing(0.3, { march, p(TALL, { T = { 4, 0, 0 }, N = { 6, 0, 0 }, For = 0.14 }) }),
	}
end

---------------------------------------------------------------- Street Fighters

do -- Paws up, head tilting; washes its face. "Curiosity broke the last robot."
	local paws = p(LOW, { UL = { 40, 0, 10 }, UR = { 46, 0, -10 }, FL = { 100, 0, 0 }, FR = { 108, 0, 0 }, T = { -26, 6, 0 }, N = { 18, 0, 18 } })
	local lick = p(LOW, { UR = { 88, 0, -18 }, FR = { 122, 0, -12 }, UL = { 30, 0, 6 }, FL = { 60, 0, 0 }, T = { -14, 0, 0 }, N = { -8, -14, -10 } })
	local stretch = p({ TL = { 60, 0, -14 }, TR = { 60, 0, 14 }, SL = { -46, 0, 0 }, SR = { -46, 0, 0 } }, { UL = { 158, 0, -8 }, UR = { 158, 0, 8 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -56, 0, 0 }, N = { 34, 0, 0 } })
	MOVES.AlleyCat = {
		Idle = swing(0.6, { paws, p(paws, { T = { -30, 10, 0 }, N = { 20, 12, 22 }, FL = { 84, 0, 0 } }) }),
		Taunt = act({ { 0, paws }, { 0.25, lick }, { 0.42, p(lick, { N = { 10, -14, 6 }, UR = { 104, 0, -18 } }) }, { 0.6, lick }, { 0.78, p(lick, { N = { 10, -14, 6 }, UR = { 104, 0, -18 } }) }, { 1.05, p(paws, { N = { 14, 0, -20 } }) }, { 1.25, paws } }),
		Heavy = hit(p(LOW, { UL = { 20, 0, -40 }, UR = { 20, 0, 40 }, FL = { 110, 0, 0 }, FR = { 110, 0, 0 }, T = { -40, 0, 0 }, N = { 34, 0, 0 }, At = { 0, 0, 0.4 } }), p(STEP_L, { UL = { 112, 0, 6 }, UR = { 112, 0, -6 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { -24, 0, 0 }, N = { 20, 0, 0 }, At = { 0, 0.35, -0.7 } })),
		Victory = loop(0.5, { p(stretch, { For = 0.8 }), p(stretch, { T = { -50, 0, 6 }, N = { 34, 0, 10 } }), p(paws, { T = { -8, 0, 0 }, N = { 10, 0, -16 } }), p(paws, { T = { -8, 0, 0 }, N = { 10, 0, 16 } }) }),
	}
end

do -- A bar brawler, swaying, waving you over. "Everything here used to be someone."
	local sway = p(WIDE, { UL = { 26, 0, -26 }, UR = { 40, 0, 20 }, FL = { 62, 0, 0 }, FR = { 84, 0, 0 }, T = { -14, 12, 8 }, H = { 0, 6, 0 }, N = { 6, -10, -10 }, At = { -0.16, 0, 0 } })
	local come = p(WIDE, { UR = { 80, 0, 6 }, FR = { 10, 0, 0 }, UL = { -10, 0, -44 }, FL = { 30, 0, 80 }, T = { 4, -10, 0 }, N = { 12, 6, 8 } })
	MOVES.ScrapBrawler = {
		Idle = swing(0.62, { sway, p(sway, { T = { -20, 4, 2 }, At = { -0.05, 0, 0 } }) }),
		Taunt = act({ { 0, sway }, { 0.22, come }, { 0.38, p(come, { FR = { 80, 0, 0 } }) }, { 0.54, come }, { 0.7, p(come, { FR = { 80, 0, 0 } }) }, { 0.86, come }, { 1.02, p(come, { FR = { 80, 0, 0 } }) }, { 1.25, sway } }),
		Heavy = hit(p(WIND_R, { UR = { -20, 0, 86 }, FR = { 40, 0, 0 }, T = { 0, -54, 8 } }), p(THROW_R, { UR = { 84, 0, 34 }, FR = { 44, 0, -40 }, T = { -12, 50, -8 } })),
		Victory = loop(0.24, { p(WIDE, { UR = { 150, 0, 14 }, FR = { 70, 0, 0 }, UL = { 10, 0, -30 }, FL = { 80, 0, 0 } }), p(WIDE, { UR = { 176, 0, 8 }, FR = { 10, 0, 0 }, UL = { 10, 0, -30 }, FL = { 80, 0, 0 }, T = { 6, 10, 0 } }), p(WIDE, { UL = { 150, 0, -14 }, FL = { 70, 0, 0 }, UR = { 10, 0, 30 }, FR = { 80, 0, 0 } }), p(WIDE, { UL = { 176, 0, -8 }, FL = { 10, 0, 0 }, UR = { 10, 0, 30 }, FR = { 80, 0, 0 }, T = { 6, -10, 0 } }) }),
	}
end

do -- The plumber: a job to look at, wipes its brow, heaves on a wrench. "I fix leaks. You're leaking."
	local look = p(EASY, AKIMBO, { T = { -12, 0, 0 }, N = { -8, 16, 6 } })
	local turn = p(LOW, { UL = { 66, 0, 14 }, UR = { 66, 0, -14 }, FL = { 44, 0, 0 }, FR = { 44, 0, 0 }, T = { -22, 26, 0 }, N = { 4, -14, 0 } })
	local brow = p(EASY, { UR = { 96, 0, 20 }, FR = { 126, 0, -30 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, 0, 0 }, N = { 8, 0, 0 } })
	MOVES.PipeWrench = {
		Idle = loop(0.8, { look, p(look, { N = { -2, -18, -6 }, T = { -8, -8, 0 } }), p(brow, { For = 0.35 }), p(brow, { UR = { 96, 0, 46 }, For = 0.5 }) }),
		Taunt = act({ { 0, GUARD }, { 0.22, turn }, { 0.42, p(turn, { T = { -22, -28, 0 }, N = { 4, 16, 0 } }) }, { 0.6, turn }, { 0.8, p(turn, { T = { -22, -28, 0 }, N = { 4, 16, 0 } }) }, { 1.05, brow }, { 1.35, GUARD } }),
		Heavy = hit(p(WIDE, { UL = { 50, 0, 40 }, FL = { 40, 0, 20 }, UR = { 20, 0, 40 }, FR = { 60, 0, 0 }, H = { 0, -14, 0 }, T = { -8, -50, 0 }, N = { 0, 50, 0 } }), p(STEP_L, { UL = { 70, 0, -20 }, FL = { 30, 0, 0 }, UR = { 84, 0, -30 }, FR = { 14, 0, 0 }, H = { 0, 14, 0 }, T = { -14, 48, 0 }, N = { 4, -44, 0 }, At = { 0, 0, -0.6 } })),
		Victory = loop(0.4, { p(look, { N = { 6, 0, 0 } }), p(TALL, { UR = { 80, 0, 10 }, FR = { 60, 0, 0 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, 8, 0 }, For = 0.9 }), p(TALL, { UR = { 80, 0, 10 }, FR = { 74, 0, 0 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, 8, 0 }, N = { -14, 0, 0 } }) }),
	}
end

do -- Weaves like a snake, hands like heads. "Blink and it bites."
	local coil = p(LOW, { UR = { 84, 0, 8 }, FR = { 74, 0, 0 }, UL = { 40, 0, -8 }, FL = { 100, 0, 0 }, H = { 0, 10, -6 }, T = { -12, 14, 12 }, N = { 6, -20, -14 }, At = { -0.16, 0, 0 } })
	local bite = p(STEP_L, { UR = { 98, 0, 0 }, FR = { 0, 0, 0 }, UL = { 20, 0, -12 }, FL = { 110, 0, 0 }, T = { -22, 28, 0 }, N = { 14, -20, 0 }, At = { 0, 0, -0.5 } })
	MOVES.NeonViper = {
		Idle = swing(0.55, { coil, p(LOW, { UR = { 70, 0, 0 }, FR = { 92, 0, 0 }, UL = { 70, 0, 0 }, FL = { 92, 0, 0 }, T = { -4, 0, 0 }, N = { 4, 0, 0 } }) }),
		Taunt = act({ { 0, coil }, { 0.3, p(coil, { T = { 6, -10, 0 }, UR = { 110, 0, 10 }, FR = { 110, 0, 0 } }) }, { 0.42, bite }, { 0.56, p(coil, { T = { 6, -10, 0 } }) }, { 0.8, p(coil, { T = { 6, -10, 0 }, UR = { 110, 0, 10 }, FR = { 110, 0, 0 } }) }, { 0.92, bite }, { 1.2, coil } }),
		Heavy = hit(p(LOW, { UR = { 20, 0, 70 }, FR = { 60, 0, 60 }, UL = { 50, 0, 0 }, FL = { 100, 0, 0 }, T = { -4, -50, -10 }, H = { 0, -16, 0 } }), p(bite, { UR = { 88, 0, 24 }, T = { -20, 54, 8 }, H = { 0, 12, 0 } })),
		Victory = swing(0.36, { p(EASY, { UL = { 170, 0, 10 }, UR = { 170, 0, -10 }, FL = { 24, 0, 0 }, FR = { 24, 0, 0 }, H = { 0, 14, -10 }, T = { 0, 10, 14 }, N = { 0, 0, -16 }, At = { -0.2, 0, 0 } }), p(LOW, { UL = { 150, 0, 10 }, UR = { 150, 0, -10 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 } }) }),
	}
end

do -- The foreman: arms folded, tapping a foot. "This is my block. My rules."
	local boss = p(WIDE, FOLDED, { T = { 5, 0, 0 }, N = { -4, 0, 0 } })
	local tap = p(boss, { TR = { 24, 0, 20 }, SR = { -30, 0, -14 } })
	local out = p(WIDE, { UR = { 40, 0, 40 }, FR = { 130, 0, 20 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, -12, 0 }, N = { 4, 10, 6 } })
	MOVES.BlockBoss = {
		Idle = loop(0.2, { p(boss, { For = 0.6 }), tap, boss, tap, p(boss, { N = { -4, 18, 0 }, For = 0.9 }), p(boss, { N = { -10, 0, 0 }, For = 0.4 }) }),
		Taunt = act({ { 0, boss }, { 0.25, out }, { 0.42, p(out, { FR = { 130, 0, 50 } }) }, { 0.58, out }, { 0.74, p(out, { FR = { 130, 0, 50 } }) }, { 1.1, boss }, { 1.3, boss } }),
		Heavy = hit(p(EASY, { UL = { -30, 0, -34 }, UR = { -30, 0, 34 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 22, 0, 0 }, N = { 26, 0, 0 }, At = { 0, 0, 0.35 } }), p(STEP_L, { UL = { -46, 0, -30 }, UR = { -46, 0, 30 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { -56, 0, 0 }, N = { -14, 0, 0 }, At = { 0, 0, -0.8 } })),
		Victory = loop(0.5, { p(boss, { N = { 8, 0, 0 } }), p(boss, { N = { -14, 0, 0 } }), p(boss, { N = { 8, 0, 0 } }), p(boss, { N = { -14, 0, 0 } }), p(WIDE, OPEN, { UL = { 20, 0, -70 }, UR = { 20, 0, 70 }, T = { 8, 0, 0 }, N = { 8, 0, 0 }, For = 0.9 }) }),
	}
end

---------------------------------------------------------------- Arena Challengers

do -- Moves in switches: one pose, click, the next. "I'll have you off in a second."
	local a = p(EASY, { UR = { 90, 0, 0 }, FR = { 90, 0, 0 }, UL = { 0, 0, -8 }, FL = { 90, 0, 0 }, N = { 0, 20, 0 }, T = { -4, 10, 0 } })
	local chop = p(WIDE, { UR = { 150, 0, 40 }, FR = { 70, 0, 0 }, UL = { 80, 0, 0 }, FL = { 10, 0, 0 }, T = { 0, -30, 0 } })
	MOVES.CircuitBreaker = {
		Idle = loop(0.12, { p(a, { For = 0.55 }), p(mirror(a), { For = 0.55 }), p(a, { UR = { 90, 0, 0 }, FR = { 0, 0, 0 }, N = { 0, 0, 0 }, For = 0.5 }), p(mirror(a), { UL = { 90, 0, 0 }, FL = { 0, 0, 0 }, N = { 0, 0, 0 }, For = 0.5 }) }),
		Taunt = act({ { 0, a }, { 0.18, p(TALL, { UR = { 160, 0, 6 }, FR = { 10, 0, 0 }, UL = { 0, 0, -8 } }) }, { 0.5, p(TALL, { UR = { 160, 0, 6 }, FR = { 10, 0, 0 }, UL = { 0, 0, -8 } }) }, { 0.62, p(EASY, { UR = { 60, 0, 6 }, FR = { 10, 0, 0 }, UL = { 0, 0, -8 }, T = { -8, 0, 0 } }) }, { 0.72, p(EASY, LIMP, { T = { -34, 0, 0 }, N = { -34, 0, 0 } }) }, { 1.05, p(EASY, LIMP, { T = { -34, 0, 0 }, N = { -34, 0, 0 } }) }, { 1.2, a } }),
		Heavy = hit(chop, p(STEP_L, { UR = { 74, 0, -20 }, FR = { 0, 0, 0 }, UL = { -30, 0, -20 }, FL = { 90, 0, 0 }, T = { -20, 40, 0 }, At = { 0, 0, -0.5 } })),
		Victory = loop(0.1, { p(TALL, { UL = { 90, 0, 0 }, FL = { 90, 0, 0 }, UR = { 0, 0, 90 }, FR = { 0, 0, 90 }, For = 0.4 }), p(TALL, { UR = { 90, 0, 0 }, FR = { 90, 0, 0 }, UL = { 0, 0, -90 }, FL = { 0, 0, -90 }, For = 0.4 }), p(LOW, { UL = { 0, 0, -90 }, FL = { 0, 0, 90 }, UR = { 0, 0, 90 }, FR = { 0, 0, -90 }, For = 0.4 }), p(TALL, UP, { For = 0.4 }) }),
	}
end

do -- Flickers like a flame, blows on its fists. "Warm welcome!"
	local flame = p(EASY, { UL = { 40, 0, -16 }, UR = { 60, 0, 14 }, FL = { 96, 0, 0 }, FR = { 80, 0, 0 }, T = { -6, 8, 5 }, H = { 0, 6, 0 }, N = { 8, -8, 0 }, At = { -0.1, 0.06, 0 } })
	local blow = p(WIDE, { UL = { 84, 0, 20 }, UR = { 84, 0, -20 }, FL = { 104, 0, 0 }, FR = { 104, 0, 0 }, T = { 14, 0, 0 }, N = { 18, 0, 0 } })
	MOVES.Firebrand = {
		Idle = swing(0.17, { flame, p(flame, { UL = { 56, 0, -12 }, FL = { 80, 0, 0 }, At = { -0.02, 0.14, 0 } }), p(flame, { T = { -10, 2, -3 }, UR = { 46, 0, 18 }, At = { -0.06, 0, 0 } }) }),
		Taunt = act({ { 0, flame }, { 0.35, blow }, { 0.5, p(STEP_L, { UL = { 70, 0, -46 }, UR = { 70, 0, 46 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { -26, 0, 0 }, N = { 20, 0, 0 } }) }, { 0.7, p(STEP_L, { UL = { 74, 0, -56 }, UR = { 74, 0, 56 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { -28, 12, 0 }, N = { 20, 0, 0 } }) }, { 0.95, p(STEP_L, { UL = { 74, 0, -56 }, UR = { 74, 0, 56 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { -28, -12, 0 }, N = { 20, 0, 0 } }) }, { 1.25, flame } }),
		Heavy = hit(p(LOW, { UR = { -20, 0, 14 }, FR = { 110, 0, 0 }, UL = { 60, 0, 0 }, FL = { 90, 0, 0 }, T = { -24, -36, 0 } }), p(TALL, { UR = { 146, 0, -4 }, FR = { 34, 0, 0 }, UL = { 0, 0, -30 }, FL = { 90, 0, 0 }, T = { 12, 34, 0 }, N = { 16, -20, 0 }, At = { 0, 0.55, -0.5 } })),
		Victory = swing(0.18, { p(EASY, { UL = { 150, 0, -26 }, UR = { 130, 0, 26 }, FL = { 30, 0, 0 }, FR = { 60, 0, 0 }, T = { 6, 8, 6 } }), p(TALL, UP, { At = { 0, 0.2, 0 } }), p(EASY, { UL = { 130, 0, -34 }, UR = { 158, 0, 20 }, FL = { 50, 0, 0 }, FR = { 20, 0, 0 }, T = { 2, -6, -4 } }) }),
	}
end

do -- A shark on patrol: the head leads, the body follows. "I smell oil in the water."
	local cruise = p(WIDE, { UL = { 10, 0, -40 }, UR = { 10, 0, 40 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, H = { 0, -10, 0 }, T = { -30, 16, 0 }, N = { 22, 38, 0 }, At = { -0.2, 0, 0 } })
	local lock = p(WIDE, { UL = { -10, 0, -46 }, UR = { -10, 0, 46 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { -40, 0, 0 }, N = { 36, 0, 0 } })
	MOVES.Hammerhead = {
		Idle = swing(0.75, { cruise, p(cruise, { H = { 0, 0, 0 }, T = { -34, 0, 0 }, N = { 26, 0, 0 }, At = { 0, 0, 0 }, For = 0.5 }) }),
		Taunt = act({ { 0, cruise }, { 0.2, p(lock, { N = { 36, 24, 0 } }) }, { 0.35, p(lock, { N = { 36, -24, 0 } }) }, { 0.5, lock }, { 0.65, p(lock, { T = { -52, 0, 0 }, N = { 40, 0, 0 }, At = { 0, 0, -0.45 } }) }, { 0.8, lock }, { 0.95, p(lock, { T = { -52, 0, 0 }, N = { 40, 0, 0 }, At = { 0, 0, -0.45 } }) }, { 1.25, cruise } }),
		Heavy = hit(p(EASY, { UL = { -40, 0, -40 }, UR = { -40, 0, 40 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { 10, -44, 0 }, N = { 8, -30, 0 }, At = { 0, 0, 0.35 } }), p(STEP_L, { UL = { -60, 0, -24 }, UR = { -60, 0, 24 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -50, 26, 0 }, N = { 4, 30, 0 }, At = { 0, 0, -0.8 } })),
		Victory = swing(0.45, { p(cruise, { T = { -10, 20, 8 }, N = { 14, 30, 0 }, UR = { 150, 0, 20 }, FR = { 20, 0, 0 } }), p(WIDE, { UL = { -10, 0, -50 }, UR = { -10, 0, 50 }, T = { -46, 0, 0 }, N = { 38, 0, 0 } }) }),
	}
end

do -- Two cannons and very little else: braced, taking aim. "One shot."
	local aim = p(STEP_L, { UL = { 86, 0, -6 }, UR = { 86, 0, 6 }, FL = { 8, 0, 0 }, FR = { 8, 0, 0 }, T = { -4, 0, 0 }, N = { 2, 0, 0 } })
	local carry = p(EASY, { UL = { 40, 0, -20 }, UR = { 40, 0, 20 }, FL = { 58, 0, 0 }, FR = { 58, 0, 0 }, T = { 6, 0, 0 } })
	local kick = p(STEP_L, { UL = { 112, 0, -14 }, UR = { 112, 0, 14 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 22, 0, 0 }, N = { -10, 0, 0 }, At = { 0, 0, 0.4 } })
	MOVES.GlassCannon = {
		Idle = loop(0.6, { p(carry, { For = 0.9 }), p(carry, { T = { 6, 14, 0 }, UR = { 74, 0, 6 }, FR = { 20, 0, 0 } }), carry, p(carry, { T = { 6, -14, 0 }, UL = { 74, 0, -6 }, FL = { 20, 0, 0 } }) }),
		Taunt = act({ { 0, carry }, { 0.25, aim }, { 0.4, p(aim, { T = { -4, 10, 0 } }) }, { 0.6, p(aim, { T = { -4, -6, 0 } }) }, { 0.75, aim }, { 0.82, kick }, { 1.05, aim }, { 1.3, carry } }),
		Heavy = act({ { 0, GUARD }, { 0.24, p(aim, { UL = { 70, 0, -6 }, UR = { 70, 0, 6 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, At = { 0, 0, 0.1 } }) }, { 0.4, p(aim, { T = { -14, 0, 0 }, At = { 0, 0, -0.6 } }) }, { 0.5, kick }, { 0.8, GUARD } }),
		Victory = loop(0.3, { p(carry, { UR = { 100, 0, -14 }, FR = { 104, 0, 0 }, N = { -4, -12, 0 }, For = 0.6 }), p(carry, { UR = { 100, 0, -14 }, FR = { 104, 0, 0 }, N = { 8, -6, 0 } }), p(carry, { UL = { 100, 0, 14 }, FL = { 104, 0, 0 }, N = { -4, 12, 0 }, For = 0.6 }), p(carry, { UL = { 100, 0, 14 }, FL = { 104, 0, 0 }, N = { 8, 6, 0 } }) }),
	}
end

do -- The gatekeeper: shield arm across, one flat hand out. "None leave without a pass."
	local watch = p(WIDE, { UL = { 64, 0, 18 }, FL = { 76, 0, 26 }, UR = { -8, 0, 14 }, FR = { 20, 0, 0 }, T = { 0, -10, 0 }, N = { 0, 10, 0 } })
	local halt = p(STEP_R, { UR = { 92, 0, 0 }, FR = { 0, 0, 0 }, UL = { 64, 0, 18 }, FL = { 76, 0, 26 }, T = { -4, 24, 0 }, N = { 0, -20, 0 } })
	MOVES.ArenaWarden = {
		Idle = loop(1, { watch, p(watch, { N = { 0, 40, 0 }, For = 0.7 }), p(watch, { N = { -4, 10, 0 }, T = { -3, -10, 0 } }), p(watch, { N = { 0, -30, 0 }, For = 0.7 }) }),
		Taunt = act({ { 0, watch }, { 0.22, halt }, { 0.7, halt }, { 0.85, p(halt, { UR = { 92, 0, 30 }, FR = { 0, 0, 0 } }) }, { 1, p(halt, { UR = { 92, 0, -16 } }) }, { 1.3, watch } }),
		Heavy = hit(p(EASY, { UL = { 40, 0, 34 }, FL = { 100, 0, 20 }, UR = { 0, 0, 20 }, T = { -4, 40, 0 }, At = { 0, 0, 0.3 } }), p(STEP_L, { UL = { 82, 0, 4 }, FL = { 70, 0, 40 }, UR = { -30, 0, 24 }, T = { -22, -34, 0 }, N = { 8, 26, 0 }, At = { 0, 0, -0.8 } })),
		Victory = loop(0.35, { p(watch, { UR = { 60, 0, 10 }, FR = { 90, 0, 0 } }), p(watch, { UR = { 66, 0, -16 }, FR = { 66, 0, 0 }, T = { -4, 0, 0 } }), p(watch, { UR = { 60, 0, 10 }, FR = { 90, 0, 0 } }), p(watch, { UR = { 66, 0, -16 }, FR = { 66, 0, 0 }, T = { -4, 0, 0 } }), p(watch, { T = { 6, 0, 0 }, N = { 8, 0, 0 }, For = 0.9 }) }),
	}
end

---------------------------------------------------------------- Elite Machines

do -- A ghost: hands hanging, drifting up out of nowhere. "You were already beaten here once."
	local haunt = p(HANG, { UL = { 70, 0, -14 }, UR = { 78, 0, 14 }, FL = { 34, 0, 0 }, FR = { 24, 0, 0 }, T = { -12, 6, 4 }, N = { 4, -8, -10 }, At = { -0.15, 0.6, 0 } })
	local boo = p(HANG, { UL = { 146, 0, -44 }, UR = { 146, 0, 44 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { -16, 0, 0 }, N = { 22, 0, 0 }, At = { 0, 0.5, -0.4 } })
	local hide = p(HANG, { UL = { 80, 0, 24 }, UR = { 80, 0, -24 }, FL = { 110, 0, 0 }, FR = { 110, 0, 0 }, T = { -24, 0, 0 }, N = { -20, 0, 0 } })
	MOVES.Specter = {
		Idle = swing(0.9, { haunt, p(haunt, { At = { 0, 0.85, 0 }, UL = { 80, 0, -10 }, FL = { 16, 0, 0 }, N = { 8, 0, 0 } }) }),
		Taunt = act({ { 0, hide }, { 0.45, hide }, { 0.6, boo }, { 0.75, p(boo, { T = { -16, 8, 0 } }) }, { 0.9, p(boo, { T = { -16, -8, 0 } }) }, { 1.05, boo }, { 1.4, p(haunt, up(0)) } }),
		Heavy = hit(p(hide, { UR = { 150, 0, 40 }, FR = { 50, 0, 0 }, At = { 0, 0.2, 0.3 } }), p(HANG, { UR = { 78, 0, -16 }, UL = { 78, 0, 16 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -40, 0, 0 }, N = { 30, 0, 0 }, At = { 0, 0.1, -0.8 } })),
		Victory = loop(0.7, { p(haunt, { H = { 0, 0, 0 }, At = { 0, 0.9, 0 } }), p(boo, { H = { 0, 0, 0 }, At = { 0, 1.5, 0 } }), p(boo, { N = { 30, 0, 0 }, At = { 0, 1.7, 0 } }), p(hide, { At = { 0, 1, 0 } }) }),
	}
end

do -- Can't keep still: twitches, then a jolt goes through it. "Mind your fingers."
	local buzz = p(EASY, { UL = { 50, 0, -22 }, UR = { 34, 0, 26 }, FL = { 86, 0, 0 }, FR = { 100, 0, 0 }, T = { -8, 4, 0 }, N = { 4, 12, -8 } })
	local jolt = p(WIDE, { UL = { 20, 0, -100 }, UR = { 20, 0, 100 }, FL = { 30, 0, -30 }, FR = { 30, 0, 30 }, T = { 12, 6, 0 }, N = { 20, 0, 12 } })
	MOVES.StaticStorm = {
		Idle = loop(0.07, { p(buzz, { For = 0.4 }), p(buzz, { N = { 4, -10, 10 }, UL = { 62, 0, -18 } }), p(buzz, { N = { 2, 8, -12 } }), p(buzz, { N = { 4, -14, 6 }, T = { -8, -6, 0 }, For = 0.5 }), p(buzz, { UR = { 58, 0, 20 }, T = { -10, 2, 3 } }), p(buzz, { UR = { 30, 0, 30 }, T = { -6, -4, -3 }, For = 0.35 }), p(buzz, { T = { -4, 8, 0 }, At = { 0, 0.12, 0 } }) }),
		Taunt = act({ { 0, buzz }, { 0.2, jolt }, { 0.27, p(jolt, { T = { 12, -8, 3 }, N = { 20, 0, -12 } }) }, { 0.34, jolt }, { 0.41, p(jolt, { T = { 12, -8, -3 }, N = { 20, 0, -12 } }) }, { 0.48, jolt }, { 0.55, p(jolt, { T = { 12, -8, 3 }, N = { 20, 0, -12 } }) }, { 0.62, jolt }, { 0.9, p(LOW, LIMP, HUNCH) }, { 1.2, buzz } }),
		Heavy = hit(p(WIND_R, { UR = { 0, 0, 90 }, FR = { 90, 0, 0 } }), p(THROW_R, { UR = { 94, 0, 0 }, UL = { -10, 0, -80 }, FL = { 20, 0, -40 } })),
		Victory = loop(0.09, { p(jolt, UP), p(jolt, UP, { T = { 10, -10, 4 }, N = { 20, 0, -14 } }), p(jolt, UP, { T = { 10, 8, -4 } }), p(jolt, UP, { T = { 8, -8, 0 }, For = 0.3 }), p(EASY, UP, { FL = { 60, 0, 0 }, FR = { 60, 0, 0 } }), p(TALL, UP, up(0.3)) }),
	}
end

do -- A bull: head down, one foot scraping. "Stand there. Exactly there."
	local bull = p(WIDE, { UL = { 26, 0, -34 }, UR = { 26, 0, 34 }, FL = { 56, 0, 0 }, FR = { 56, 0, 0 }, T = { -44, 0, 0 }, N = { 18, 0, 0 } })
	local paw = p(bull, { TR = { 44, 0, 12 }, SR = { -66, 0, 0 } })
	local drag = p(bull, { TR = { -26, 0, 12 }, SR = { -30, 0, 0 }, T = { -48, 0, 0 } })
	MOVES.Juggernaut = {
		Idle = loop(0.55, { bull, p(bull, { T = { -38, 5, 0 }, N = { 26, 10, 0 } }), p(paw, { For = 0.3 }), p(drag, { For = 0.4 }), bull, p(bull, { T = { -38, -5, 0 }, N = { 26, -10, 0 } }) }),
		Taunt = act({ { 0, bull }, { 0.18, paw }, { 0.34, drag }, { 0.5, paw }, { 0.66, drag }, { 0.95, p(WIDE, { UL = { 0, 0, -70 }, UR = { 0, 0, 70 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 }, T = { 12, 0, 0 }, N = { 30, 0, 0 } }) }, { 1.3, bull } }),
		Heavy = hit(p(LOW, { UL = { -30, 0, -40 }, UR = { -30, 0, 40 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, T = { -50, 0, 0 }, N = { 6, 0, 0 }, At = { 0, 0, 0.45 } }), p(STEP_R, { UL = { 40, 0, -50 }, UR = { 40, 0, 50 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { -30, 0, 0 }, N = { 34, 0, 0 }, At = { 0, 0, -0.9 } })),
		Victory = loop(0.32, { p(bull, { N = { 10, 0, 0 } }), p(WIDE, { UL = { 0, 0, -80 }, UR = { 0, 0, 80 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 8, 0, 0 }, N = { 34, 0, 0 }, For = 0.7 }), p(bull, { N = { 10, 0, 0 } }), p(WIDE, { UL = { 0, 0, -80 }, UR = { 0, 0, 80 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 8, 14, 0 }, N = { 34, 0, 0 }, For = 0.7 }) }),
	}
end

do -- The cape over the face, then the reveal. "Old iron. Older thirst."
	local cape = p(TALL, { UR = { 84, 0, -34 }, FR = { 70, 0, -40 }, UL = { -10, 0, -22 }, FL = { 30, 0, 0 }, T = { 0, 18, 0 }, N = { -6, -14, 0 } })
	local reveal = p(STEP_R, { UR = { 30, 0, 100 }, FR = { 20, 0, 20 }, UL = { 0, 0, -80 }, FL = { 30, 0, -10 }, T = { 8, -14, 0 }, N = { 10, 8, 0 } })
	MOVES.Bloodline = {
		Idle = loop(1.1, { cape, p(cape, { N = { -2, -26, 0 }, T = { 2, 22, 0 } }), p(cape, { UR = { 76, 0, -26 }, N = { 4, -6, 0 } }), p(cape, { N = { -8, 4, 0 }, T = { 0, 14, 0 } }) }),
		Taunt = act({ { 0, cape }, { 0.35, p(cape, LOW, { T = { -12, 24, 0 } }) }, { 0.55, reveal }, { 1.1, p(reveal, { N = { 16, 8, 0 } }) }, { 1.4, cape } }),
		Heavy = hit(p(cape, EASY, { T = { -8, 50, 0 } }), p(STEP_R, { UR = { 80, 0, 50 }, FR = { 20, 0, 20 }, UL = { 0, 0, -60 }, FL = { 30, 0, 0 }, T = { -16, -30, 0 }, N = { 8, 24, 0 }, At = { 0, 0, -0.7 } })),
		Victory = loop(0.8, { p(cape, { For = 0.6 }), p(TALL, OPEN, { UL = { 0, 0, -110 }, UR = { 0, 0, 110 }, T = { 10, 0, 0 }, N = { 20, 0, 0 } }), p(TALL, OPEN, { UL = { 0, 0, -120 }, UR = { 0, 0, 120 }, T = { 14, 0, 0 }, N = { 26, 0, 0 } }) }),
	}
end

do -- Royalty: a small wave, a finger at the floor. "Kneel, or be knelt."
	local court = p(TALL, { UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, UR = { 46, 0, 20 }, FR = { 110, 0, 0 }, T = { 8, -6, 0 }, N = { 10, 10, 0 } })
	local kneel = p(TALL, { UR = { 64, 0, 4 }, FR = { 4, 0, 0 }, UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, T = { 6, 10, 0 }, N = { -10, -6, 0 } })
	MOVES.IronRegent = {
		Idle = loop(0.45, { p(court, { For = 1.2 }), p(court, { FR = { 110, 0, 26 } }), p(court, { FR = { 110, 0, -10 } }), p(court, { FR = { 110, 0, 26 } }), p(court, { N = { 12, -20, 0 }, For = 1.1 }) }),
		Taunt = act({ { 0, court }, { 0.25, p(court, { UR = { 110, 0, 4 }, FR = { 20, 0, 0 } }) }, { 0.45, kneel }, { 0.65, p(kneel, { UR = { 78, 0, 4 } }) }, { 0.8, kneel }, { 1.15, kneel }, { 1.4, court } }),
		Heavy = hit(p(TALL, { UR = { 130, 0, 60 }, FR = { 60, 0, 0 }, UL = { 130, 0, -60 }, FL = { 60, 0, 0 }, T = { 12, 0, 0 } }), p(STEP_L, { UR = { 74, 0, -34 }, FR = { 6, 0, 0 }, UL = { 74, 0, 34 }, FL = { 6, 0, 0 }, T = { -20, 0, 0 }, N = { 12, 0, 0 }, At = { 0, 0, -0.65 } })),
		Victory = loop(0.6, { p(court, { UR = { 150, 0, 24 }, FR = { 30, 0, 10 } }), p(court, { UR = { 150, 0, 24 }, FR = { 30, 0, -24 } }), p(court, { UR = { 150, 0, 24 }, FR = { 30, 0, 10 } }), p(TALL, { UR = { 36, 0, -28 }, FR = { 84, 0, -20 }, UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, T = { -8, 0, 0 }, N = { -8, 0, 0 }, For = 0.9 }) }),
	}
end

---------------------------------------------------------------- Boss Robots

do -- Conducts the current with her fingertips. "Bow. The voltage does the rest."
	local lead = p(HANG, { UR = { 96, 0, 40 }, FR = { 40, 0, 0 }, UL = { 30, 0, -56 }, FL = { 60, 0, 0 }, T = { 4, 8, 4 }, N = { 10, -8, 0 }, At = { 0, 0.65, 0 } })
	local gather = p(HANG, { UL = { 150, 0, 14 }, UR = { 150, 0, -14 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { 10, 0, 0 }, N = { 18, 0, 0 } })
	local bolt = p(HANG, { UL = { 84, 0, -18 }, UR = { 84, 0, 18 }, FL = { 4, 0, 0 }, FR = { 4, 0, 0 }, T = { -18, 0, 0 }, N = { 12, 0, 0 }, At = { 0, 0, -0.3 } })
	MOVES.VoltageQueen = {
		Idle = swing(0.7, { lead, p(lead, { UR = { 70, 0, 20 }, FR = { 70, 0, 0 }, UL = { 50, 0, -40 }, T = { 2, 0, 0 }, At = { 0, 0.85, 0 } }) }),
		Taunt = act({ { 0, p(lead, up(0)) }, { 0.35, gather }, { 0.5, bolt }, { 0.62, p(bolt, { T = { -14, 6, 0 } }) }, { 0.72, p(bolt, { T = { -20, -6, 0 } }) }, { 0.95, bolt }, { 1.3, p(lead, up(0)) } }),
		Heavy = hit(p(HANG, { UR = { 150, 0, 50 }, FR = { 60, 0, 0 }, UL = { 80, 0, -10 }, FL = { 10, 0, 0 }, T = { 14, -36, 0 }, N = { 6, 30, 0 }, At = { 0, 0.3, 0.2 } }), p(HANG, { UR = { 88, 0, -4 }, FR = { 0, 0, 0 }, UL = { -30, 0, -60 }, FL = { 30, 0, 0 }, T = { -20, 38, 0 }, N = { 14, -30, 0 }, At = { 0, 0.1, -0.7 } })),
		Victory = swing(0.4, { p(HANG, { UR = { 170, 0, 20 }, FR = { 10, 0, 0 }, UL = { 20, 0, -80 }, FL = { 20, 0, 0 }, T = { 8, 10, 4 }, N = { 20, 0, 0 }, At = { 0, 1.1, 0 } }), p(gather, up(1.35)) }),
	}
end

do -- Slow as a furnace, breathing; the ground gets it. "THE FLOOR FEARS ME."
	local heave = p(WIDE, { UL = { 30, 0, -14 }, UR = { 30, 0, 14 }, FL = { 50, 0, 30 }, FR = { 50, 0, -30 }, T = { -24, 0, 0 }, N = { 14, 0, 0 } })
	local full = p(heave, { UL = { 14, 0, -40 }, UR = { 14, 0, 40 }, FL = { 60, 0, 20 }, FR = { 60, 0, -20 }, T = { -6, 0, 0 }, N = { 12, 0, 0 } })
	MOVES.FoundryColossus = {
		Idle = loop(1.3, { heave, full }),
		Taunt = act({ { 0, heave }, { 0.35, p(LIFT_BOTH, WIDE) }, { 0.55, p(LOW, { UL = { 50, 0, -10 }, UR = { 50, 0, 10 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -62, 0, 0 }, N = { 44, 0, 0 } }) }, { 0.95, p(LOW, { UL = { 50, 0, -10 }, UR = { 50, 0, 10 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -62, 0, 0 }, N = { 50, 0, 0 } }) }, { 1.4, heave } }),
		Heavy = hit(p(WIDE, { UR = { 178, 0, 20 }, FR = { 40, 0, 0 }, UL = { 20, 0, -40 }, FL = { 40, 0, 0 }, T = { 20, -26, 0 }, N = { 6, 14, 0 } }), p(LOW, { UR = { 60, 0, -8 }, FR = { 4, 0, 0 }, UL = { -30, 0, -44 }, FL = { 30, 0, 0 }, T = { -46, 28, 0 }, N = { 34, -14, 0 }, At = { 0, 0, -0.5 } })),
		Victory = swing(0.55, { p(KNEE_R, { UL = { 20, 0, -66 }, UR = { 20, 0, 66 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { -8, 0, -10 }, N = { 10, 0, 0 } }), p(heave, LOW, { T = { -30, 0, 0 }, N = { 26, 0, 0 }, For = 0.6 }) }),
	}
end

do -- Its arms are pistons and they are running. "All pressure. No release valve."
	local run = p(EASY, { UR = { 60, 0, 6 }, FR = { 70, 0, 0 }, UL = { -30, 0, -8 }, FL = { 96, 0, 0 }, T = { -16, 14, 0 }, N = { 10, -12, 0 }, At = { 0, 0.05, 0 } })
	local strain = p(LOW, { UL = { 20, 0, -40 }, UR = { 20, 0, 40 }, FL = { 110, 0, 0 }, FR = { 110, 0, 0 }, T = { -30, 0, 0 }, N = { -10, 0, 0 } })
	MOVES.InfernoEngine = {
		Idle = swing(0.24, { run, p(run, { UR = { 14, 0, 7 }, FR = { 84, 0, 0 }, UL = { 14, 0, -7 }, FL = { 84, 0, 0 }, T = { -18, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0, 0 } }) }),
		Taunt = act({ { 0, run }, { 0.2, strain }, { 0.3, p(strain, { T = { -30, 5, 0 } }) }, { 0.4, p(strain, { T = { -30, -5, 0 } }) }, { 0.5, p(strain, { T = { -30, 5, 0 } }) }, { 0.65, p(WIDE, { UL = { -10, 0, -86 }, UR = { -10, 0, 86 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 22, 0, 0 }, N = { 34, 0, 0 } }) }, { 1.1, p(WIDE, { UL = { -10, 0, -92 }, UR = { -10, 0, 92 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 24, 0, 0 }, N = { 38, 0, 0 } }) }, { 1.4, run } }),
		Heavy = hit(p(LOW, { UR = { -60, 0, 14 }, FR = { 120, 0, 0 }, UL = { 70, 0, 0 }, FL = { 60, 0, 0 }, T = { -16, -40, 0 } }), p(THROW_R, { UR = { 90, 0, -4 }, FR = { 0, 0, 0 }, UL = { -56, 0, -12 }, FL = { 116, 0, 0 } })),
		Victory = swing(0.2, { p(run, { UR = { 160, 0, 10 }, FR = { 10, 0, 0 }, UL = { 60, 0, -10 }, FL = { 116, 0, 0 }, T = { 4, 10, 0 } }), p(run, { UR = { 110, 0, 10 }, FR = { 80, 0, 0 }, UL = { 110, 0, -10 }, FL = { 80, 0, 0 }, T = { 0, 0, 0 } }) }),
	}
end

do -- Barely moves. That is the point. "Go around. Oh wait."
	local wall = p(WIDE, { UL = { 40, 0, -20 }, UR = { 40, 0, 20 }, FL = { 96, 0, -14 }, FR = { 96, 0, 14 }, T = { 0, 0, 0 }, N = { 0, 0, 0 } })
	local block = p(wall, { UL = { 20, 0, -84 }, FL = { 10, 0, 0 }, UR = { 40, 0, 20 }, At = { -0.5, 0, 0 }, N = { 0, 16, 0 }, T = { 0, 0, 5 } })
	MOVES.TheWall = {
		Idle = loop(1.4, { wall, p(wall, { T = { -3, 0, 0 }, UL = { 44, 0, -22 }, UR = { 44, 0, 22 } }), wall, p(wall, { N = { 0, 14, 0 } }) }),
		Taunt = act({ { 0, wall }, { 0.25, block }, { 0.5, block }, { 0.75, mirror(block) }, { 1, mirror(block) }, { 1.25, p(wall, { N = { 0, 14, 8 } }) }, { 1.45, wall } }),
		Heavy = hit(p(wall, LOW, { T = { 6, 0, 0 }, At = { 0, 0, 0.4 } }), p(STEP_L, { UL = { 78, 0, -10 }, UR = { 78, 0, 10 }, FL = { 80, 0, -10 }, FR = { 80, 0, 10 }, T = { -24, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 0, -0.9 } })),
		Victory = loop(0.9, { p(WIDE, FOLDED), p(WIDE, FOLDED, { N = { -8, 0, 0 } }), p(WIDE, FOLDED, { N = { 0, 22, 0 } }), p(WIDE, FOLDED, { N = { 0, -22, 0 } }) }),
	}
end

do -- Cracks its knuckles, then its neck. "Last letter. Last fight."
	local fists = p(WIDE, { UL = { 56, 0, 22 }, UR = { 56, 0, -22 }, FL = { 78, 0, 14 }, FR = { 78, 0, -14 }, T = { -14, 0, 0 }, N = { 6, 0, 0 } })
	local ready = p(WIDE, { UL = { 30, 0, -34 }, UR = { 30, 0, 34 }, FL = { 84, 0, 0 }, FR = { 84, 0, 0 }, T = { -22, 0, 0 }, N = { 18, 0, 0 } })
	MOVES.OmegaBreaker = {
		Idle = loop(0.5, { p(fists, { For = 0.6 }), p(fists, { T = { -18, 12, 0 }, UL = { 48, 0, 26 } }), p(fists, { T = { -18, -12, 0 }, UR = { 48, 0, -26 } }), p(ready, { For = 0.9 }) }),
		Taunt = act({ { 0, ready }, { 0.2, p(ready, { N = { 6, 0, 30 } }) }, { 0.4, p(ready, { N = { 6, 0, 30 } }) }, { 0.52, p(ready, { N = { 6, 0, -30 } }) }, { 0.75, p(ready, { N = { 6, 0, -30 } }) }, { 0.95, p(fists, { UL = { 70, 0, 26 }, UR = { 70, 0, -26 } }) }, { 1.3, ready } }),
		Heavy = hit(p(LOW, { UL = { -40, 0, -50 }, UR = { -40, 0, 50 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, T = { 6, 0, 0 } }), p(STEP_L, { UL = { 84, 0, 20 }, UR = { 84, 0, -20 }, FL = { 40, 0, 20 }, FR = { 40, 0, -20 }, T = { -24, 0, 0 }, N = { 16, 0, 0 }, At = { 0, 0, -0.7 } })),
		Victory = loop(0.28, { p(ready, { UR = { 150, 0, 20 }, FR = { 60, 0, 0 }, T = { 4, 0, 0 } }), p(LOW, { UR = { 60, 0, 0 }, FR = { 20, 0, 0 }, UL = { 10, 0, -40 }, FL = { 70, 0, 0 }, T = { -30, 16, 0 }, N = { 20, 0, 0 }, For = 0.5 }), p(ready, { UL = { 150, 0, -20 }, FL = { 60, 0, 0 }, T = { 4, 0, 0 } }), p(LOW, { UL = { 60, 0, 0 }, FL = { 20, 0, 0 }, UR = { 10, 0, 40 }, FR = { 70, 0, 0 }, T = { -30, -16, 0 }, N = { 20, 0, 0 }, For = 0.5 }) }),
	}
end

---------------------------------------------------------------- Champion Robots

do -- Prowls, nose to the wind, and howls. "I hunted the ones before you."
	local prowl = p(LOW, { UL = { 34, 0, -20 }, UR = { 58, 0, 18 }, FL = { 40, 0, 0 }, FR = { 56, 0, 0 }, H = { 0, 8, 0 }, T = { -40, 8, 0 }, N = { 34, 10, 0 }, At = { -0.14, 0, 0 } })
	local howl = p(WIDE, { UL = { -20, 0, -36 }, UR = { -20, 0, 36 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 16, 0, 0 }, N = { 52, 0, 0 } })
	MOVES.SilverFang = {
		Idle = swing(0.65, { prowl, p(prowl, { N = { 40, -6, 6 }, T = { -36, 0, 0 }, UR = { 44, 0, 18 }, At = { 0, 0, 0 } }) }),
		Taunt = act({ { 0, prowl }, { 0.25, p(LOW, HUNCH, { UL = { 20, 0, -24 }, UR = { 20, 0, 24 }, N = { -10, 0, 0 } }) }, { 0.5, howl }, { 0.8, p(howl, { N = { 56, 6, 0 } }) }, { 1.05, p(howl, { N = { 54, -6, 0 } }) }, { 1.35, prowl } }),
		Heavy = hit(p(LOW, CLAWS, { UR = { 150, 0, 40 }, FR = { 60, 0, 0 }, T = { -20, -40, 0 }, N = { 20, 20, 0 }, At = { 0, 0, 0.3 } }), p(STEP_R, { UR = { 60, 0, -24 }, FR = { 14, 0, 0 }, UL = { -20, 0, -34 }, FL = { 50, 0, 0 }, T = { -36, 44, 0 }, N = { 28, -30, 0 }, At = { 0, 0, -0.8 } })),
		Victory = loop(0.6, { p(prowl, { For = 0.4 }), howl, p(howl, { N = { 58, 8, 0 } }), p(howl, { N = { 58, -8, 0 } }) }),
	}
end

do -- The hero statue: fists on hips, chest out. "Built first. Built biggest."
	local hero = p(WIDE, AKIMBO, { T = { 8, 0, 0 }, N = { 6, 0, 0 } })
	local chest = p(WIDE, { UR = { 58, 0, -18 }, FR = { 112, 0, -30 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 6, 6, 0 }, N = { 4, 0, 0 } })
	local sky = p(WIDE, { UR = { 172, 0, 8 }, FR = { 4, 0, 0 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 8, 8, 0 }, N = { 20, 0, 0 } })
	MOVES.TitanPrime = {
		Idle = loop(1.1, { hero, p(hero, { T = { 12, 0, 0 }, N = { 8, 0, 0 } }), p(hero, { N = { 6, 26, 0 }, T = { 8, 8, 0 } }), p(hero, { T = { 12, 0, 0 } }), p(hero, { N = { 6, -26, 0 }, T = { 8, -8, 0 } }) }),
		Taunt = act({ { 0, hero }, { 0.18, chest }, { 0.3, p(chest, { UR = { 70, 0, 4 }, FR = { 90, 0, 0 } }) }, { 0.42, chest }, { 0.65, sky }, { 1.15, sky }, { 1.4, hero } }),
		Heavy = hit(p(LOW, { UR = { -30, 0, 26 }, FR = { 100, 0, 0 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { -6, -42, 0 }, N = { 0, 30, 0 } }), p(THROW_R, { UL = { -12, 0, -48 }, FL = { 24, 0, 92 } })),
		Victory = loop(0.7, { p(sky, { For = 1 }), p(WIDE, FLEX, { T = { 4, 14, 0 } }), p(mirror(sky), { For = 1 }), p(WIDE, FLEX, { T = { 4, -14, 0 } }) }),
	}
end

do -- Stillness, palms together. "I have never been opened."
	local still = p(TALL, PRAY, { T = { 0, 0, 0 }, N = { -6, 0, 0 } })
	local lotus = p(TALL, { UL = { 40, 0, -56 }, UR = { 40, 0, 56 }, FL = { 70, 0, -20 }, FR = { 70, 0, 20 }, T = { 6, 0, 0 }, N = { 8, 0, 0 } })
	local halo = p(TALL, { UL = { 150, 0, -44 }, UR = { 150, 0, 44 }, FL = { 40, 0, 30 }, FR = { 40, 0, -30 }, T = { 6, 0, 0 }, N = { 10, 0, 0 } })
	MOVES.AegisEternal = {
		Idle = loop(1.5, { still, p(still, { N = { 0, 0, 0 }, T = { 4, 0, 0 }, UL = { 48, 0, 24 }, UR = { 48, 0, -24 } }) }),
		Taunt = act({ { 0, still }, { 0.35, lotus }, { 0.7, halo }, { 1, halo }, { 1.4, still } }),
		Heavy = hit(p(EASY, PRAY, { T = { 8, 0, 0 }, At = { 0, 0, 0.3 } }), p(STEP_L, { UL = { 88, 0, 6 }, UR = { 88, 0, -6 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -12, 0, 0 }, N = { 8, 0, 0 }, At = { 0, 0, -0.7 } })),
		Victory = loop(1.1, { still, lotus, halo, lotus }),
	}
end

do -- Shaking with rage. "Finally. Something to break!"
	local rage = p(LOW, { UL = { 26, 0, -44 }, UR = { 26, 0, 44 }, FL = { 90, 0, 0 }, FR = { 90, 0, 0 }, T = { -32, 6, 0 }, N = { 26, -6, 0 } })
	local shake = p(WIDE, { UL = { 90, 0, -20 }, UR = { 90, 0, 20 }, FL = { 90, 0, 0 }, FR = { 90, 0, 0 }, T = { -20, 0, 0 }, N = { 20, 0, 0 } })
	MOVES.CrimsonFury = {
		Idle = loop(0.16, { rage, p(rage, { T = { -24, -4, 0 }, N = { 28, 6, 0 } }), p(rage, { T = { -32, -6, 0 }, N = { 26, 8, 0 } }), p(rage, { T = { -22, 4, 0 }, UL = { 20, 0, -52 }, UR = { 20, 0, 52 } }) }),
		Taunt = act({ { 0, rage }, { 0.15, shake }, { 0.25, p(shake, { UL = { 70, 0, -20 }, UR = { 70, 0, 20 } }) }, { 0.35, shake }, { 0.45, p(shake, { UL = { 70, 0, -20 }, UR = { 70, 0, 20 } }) }, { 0.6, p(WIDE, { UL = { -10, 0, -76 }, UR = { -10, 0, 76 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 16, 0, 0 }, N = { 38, 0, 0 } }) }, { 1.05, p(WIDE, { UL = { -14, 0, -84 }, UR = { -14, 0, 84 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 20, 0, 0 }, N = { 42, 0, 0 } }) }, { 1.3, rage } }),
		Heavy = act({ { 0, GUARD }, { 0.12, p(mirror(WIND_R), { At = { 0, 0, 0 } }) }, { 0.22, p(mirror(THROW_R), { At = { 0, 0, -0.3 } }) }, { 0.3, WIND_R }, { 0.4, THROW_R }, { 0.54, p(THROW_R, { T = { -18, 46, 0 } }) }, { 0.8, GUARD } }),
		Victory = loop(0.15, { p(rage, { UL = { 80, 0, -10 }, FL = { 30, 0, 0 } }), p(rage, { UR = { 80, 0, 10 }, FR = { 30, 0, 0 } }), p(rage, { UL = { 80, 0, -10 }, FL = { 30, 0, 0 } }), p(rage, { UR = { 80, 0, 10 }, FR = { 30, 0, 0 } }), p(WIDE, UP, { T = { 14, 0, 0 }, N = { 34, 0, 0 }, For = 0.8 }) }),
	}
end

do -- The champ: quick feet, then the belt. "Thirty tried this belt on. It fits me."
	local shuffle = p(GUARD, { TL = { 34, 0, -5 }, SL = { -34, 0, 0 }, TR = { -16, 0, 5 }, SR = { -20, 0, 0 }, UL = { 24, 0, -14 }, FL = { 70, 0, 0 }, At = { 0, 0.14, 0 } })
	local belt = p(WIDE, { UL = { 8, 0, -40 }, UR = { 8, 0, 40 }, FL = { 60, 0, 60 }, FR = { 60, 0, -60 }, T = { 12, 0, 0 }, N = { -12, 0, 0 } })
	MOVES.TheChampion = {
		Idle = loop(0.15, { shuffle, p(GUARD, { UL = { 24, 0, -14 }, FL = { 70, 0, 0 } }), p(shuffle, { TL = shuffle.TR, SL = shuffle.SR, TR = shuffle.TL, SR = shuffle.SL }), p(GUARD, { UL = { 24, 0, -14 }, FL = { 70, 0, 0 } }), shuffle, p(GUARD, { UL = { 24, 0, -14 }, FL = { 70, 0, 0 }, N = { 6, 14, 0 }, For = 0.6 }) }),
		Taunt = act({ { 0, GUARD }, { 0.2, belt }, { 0.35, p(belt, { UL = { 16, 0, -40 }, UR = { 16, 0, 40 }, N = { 6, 0, 0 } }) }, { 0.5, belt }, { 0.75, p(TALL, { UR = { 176, 0, 6 }, FR = { 0, 0, 0 }, UL = { 8, 0, -40 }, FL = { 60, 0, 60 }, T = { 6, 8, 0 }, N = { 14, 0, 0 } }) }, { 1.15, p(TALL, { UR = { 176, 0, 6 }, FR = { 0, 0, 0 }, UL = { 8, 0, -40 }, FL = { 60, 0, 60 }, T = { 6, 8, 0 }, N = { 14, 0, 0 } }) }, { 1.35, GUARD } }),
		Heavy = hit(p(LOW, { UR = { -10, 0, 40 }, FR = { 90, 0, 0 }, UL = { 60, 0, 0 }, FL = { 90, 0, 0 }, H = { 0, -20, 0 }, T = { -6, -40, 0 }, N = { 0, 40, 0 } }), p(STEP_L, { UR = { 100, 0, 6 }, FR = { 20, 0, -10 }, UL = { 0, 0, -30 }, FL = { 100, 0, 0 }, H = { 0, 14, 0 }, T = { -6, 44, 0 }, N = { 4, -40, 0 }, At = { 0, 0.1, -0.65 } })),
		Victory = loop(0.45, { p(TALL, UP, { For = 0.7 }), p(belt, { For = 0.7 }), p(WIDE, FLEX), p(WIDE, FLEX, { T = { 0, 18, 0 } }), p(WIDE, FLEX, { T = { 0, -18, 0 } }) }),
	}
end

---------------------------------------------------------------- Scrapyard Legends

do -- A bird: head in quick little moves, hops, flaps. "Ooh. Shiny. Mine."
	local perch = p(EASY, { UL = { -20, 0, -22 }, UR = { -20, 0, 22 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { -22, 0, 0 }, N = { 16, 26, 0 } })
	local wings = p(EASY, { UL = { -10, 0, -110 }, UR = { -10, 0, 110 }, FL = { 10, 0, -10 }, FR = { 10, 0, 10 }, T = { -16, 0, 0 }, N = { 18, 0, 0 }, At = { 0, 0.25, 0 } })
	local fold = p(EASY, { UL = { -10, 0, -44 }, UR = { -10, 0, 44 }, FL = { 10, 0, 10 }, FR = { 10, 0, -10 }, T = { -18, 0, 0 }, N = { 18, 0, 0 } })
	local grab = p(LOW, { UR = { 60, 0, -4 }, FR = { 10, 0, 0 }, UL = { -30, 0, -20 }, T = { -46, 12, 0 }, N = { 10, 0, 0 } })
	MOVES.Magpie = {
		Idle = loop(0.1, { p(perch, { For = 0.5 }), p(perch, { N = { 16, 26, 26 }, For = 0.45 }), p(perch, { N = { 16, -28, 0 }, For = 0.4 }), p(perch, { N = { -14, -20, 0 }, T = { -30, 0, 0 }, For = 0.3 }), p(perch, { N = { 20, 0, 0 }, At = { 0, 0.25, 0 } }), p(perch, { N = { 16, 6, -20 }, For = 0.4 }) }),
		Taunt = act({ { 0, perch }, { 0.15, wings }, { 0.27, fold }, { 0.39, wings }, { 0.51, fold }, { 0.7, grab }, { 0.85, p(perch, { UR = { 60, 0, -20 }, FR = { 120, 0, 0 }, N = { -6, -10, 14 } }) }, { 1.2, p(perch, { UR = { 60, 0, -20 }, FR = { 120, 0, 0 }, N = { -6, -10, -10 } }) }, { 1.35, perch } }),
		Heavy = hit(p(wings, { At = { 0, 0.5, 0.2 } }), p(STEP_L, { UL = { -30, 0, -70 }, UR = { -30, 0, 70 }, T = { -48, 0, 0 }, N = { 16, 0, 0 }, At = { 0, 0, -0.8 } })),
		Victory = loop(0.13, { wings, fold, wings, fold, wings, fold, p(perch, { N = { 10, 24, 20 }, For = 0.4 }), p(perch, { N = { 10, -24, -20 }, For = 0.4 }) }),
	}
end

do -- Clockwork: winds the crank at its side, runs, slows down. "Wound up all night for this."
	local tick = p(TALL, { UL = { 40, 0, -8 }, FL = { 80, 0, 0 }, UR = { 40, 0, 8 }, FR = { 80, 0, 0 }, T = { 0, 14, 0 }, N = { 0, -12, 0 } })
	local function crank(x: number, z: number): Pose
		return p(EASY, { UR = { 30 + x, 0, 24 + z }, FR = { 76 - x, 0, -14 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { -8, 8, 4 }, N = { -6, -20, 0 } })
	end
	MOVES.Crankshaft = {
		Idle = swing(0.07, { p(tick, { For = 0.28 }), p(tick, { T = { 0, 7, 0 }, UR = { 52, 0, 8 }, N = { 0, -6, 0 }, For = 0.28 }), p(tick, { T = { 0, 0, 0 }, UL = { 52, 0, -8 }, N = { 0, 0, 0 }, For = 0.28 }) }),
		Taunt = act({ { 0, crank(20, 0), "flow" }, { 0.12, crank(0, 14), "flow" }, { 0.24, crank(-20, 0), "flow" }, { 0.36, crank(0, -14), "flow" }, { 0.48, crank(20, 0), "flow" }, { 0.6, crank(0, 14), "flow" }, { 0.72, crank(-20, 0), "flow" }, { 0.84, crank(0, -14) }, { 1, p(WIDE, FLEX, { T = { 0, 10, 0 } }) }, { 1.12, p(WIDE, FLEX, { T = { 0, -10, 0 } }) }, { 1.3, tick } }),
		Heavy = act({ { 0, GUARD }, { 0.09, p(WIND_R, { T = { 0, -12, 0 }, UR = { 20, 0, 20 } }) }, { 0.13, p(WIND_R, { T = { 0, -12, 0 }, UR = { 20, 0, 20 } }) }, { 0.2, p(WIND_R, { T = { 0, -30, 0 } }) }, { 0.27, p(WIND_R, { T = { 0, -48, 0 }, UR = { -44, 0, 40 } }) }, { 0.4, THROW_R }, { 0.56, p(THROW_R, { T = { -14, 48, 0 } }) }, { 0.8, GUARD } }),
		Victory = swing(0.16, { p(TALL, { UL = { 168, 0, -10 }, FL = { 10, 0, 0 }, UR = { 0, 0, 10 }, FR = { 10, 0, 0 }, T = { 0, 0, 5 } }), p(TALL, { UL = { 90, 0, -10 }, FL = { 10, 0, 0 }, UR = { 90, 0, 10 }, FR = { 10, 0, 0 } }) }),
	}
end

do -- Slow sweeps of a long blade; a crooked finger. "Everything rusts."
	local scythe = p(HANG, { UL = { 50, 0, 16 }, UR = { 34, 0, 20 }, FL = { 60, 0, 10 }, FR = { 74, 0, -20 }, H = { 0, 6, 0 }, T = { -20, 18, 4 }, N = { 4, -16, -8 }, At = { 0, 0.6, 0 } })
	local beckon = p(HANG, { UR = { 84, 0, 6 }, FR = { 14, 0, 0 }, UL = { 10, 0, -12 }, FL = { 50, 0, 0 }, T = { -14, 10, 0 }, N = { -8, -6, -12 } })
	MOVES.RustReaper = {
		Idle = loop(1.1, { scythe, p(scythe, { T = { -20, -22, -4 }, N = { 4, 20, 8 }, At = { 0, 0.8, 0 } }), p(scythe, { T = { -14, -8, 0 }, N = { -8, 6, 0 }, At = { 0, 0.65, 0 }, For = 0.8 }) }),
		Taunt = act({ { 0, p(scythe, up(0)) }, { 0.3, beckon }, { 0.5, p(beckon, { FR = { 70, 0, 0 } }) }, { 0.7, beckon }, { 0.9, p(beckon, { FR = { 70, 0, 0 } }) }, { 1.35, p(scythe, up(0)) } }),
		Heavy = hit(p(HANG, { UL = { 80, 0, 30 }, UR = { 40, 0, 80 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, H = { 0, -24, 0 }, T = { -6, -50, 0 }, N = { 0, 50, 0 } }), p(HANG, { UL = { 60, 0, -50 }, UR = { 84, 0, -10 }, FL = { 30, 0, 0 }, FR = { 10, 0, 0 }, H = { 0, 20, 0 }, T = { -24, 48, 0 }, N = { 10, -50, 0 }, At = { 0, 0, -0.7 } })),
		Victory = loop(0.9, { p(scythe, { UL = { 150, 0, 10 }, UR = { 140, 0, -4 }, FL = { 30, 0, 0 }, FR = { 40, 0, 0 }, T = { 4, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 1.1, 0 } }), p(scythe, { T = { -26, 20, 0 }, At = { 0, 0.8, 0 } }), p(scythe, { T = { -26, -24, 0 }, At = { 0, 0.9, 0 } }) }),
	}
end

do -- A gunslinger: hands by the holsters, a quick draw. "Left one's called Please."
	local holster = p(WIDE, { UL = { -6, 0, -34 }, UR = { -6, 0, 34 }, FL = { 48, 0, 0 }, FR = { 48, 0, 0 }, T = { 4, 0, 0 }, N = { -8, 0, 0 } })
	local draw = p(WIDE, { UL = { 34, 0, -8 }, UR = { 34, 0, 8 }, FL = { 58, 0, 0 }, FR = { 58, 0, 0 }, T = { -4, 0, 0 }, N = { 2, 0, 0 } })
	local smoke = p(WIDE, { UR = { 80, 0, -14 }, FR = { 110, 0, 0 }, UL = { -6, 0, -34 }, FL = { 48, 0, 0 }, T = { 4, 8, 0 }, N = { -4, -10, 0 } })
	MOVES.TwinBarrel = {
		Idle = loop(0.16, { p(holster, { For = 0.9 }), p(holster, { FR = { 62, 0, 0 } }), p(holster, { FR = { 44, 0, 0 } }), p(holster, { FR = { 62, 0, 0 } }), p(holster, { N = { -8, 0, 12 }, For = 0.9 }), p(holster, { FL = { 62, 0, 0 } }), p(holster, { FL = { 44, 0, 0 }, For = 0.5 }) }),
		Taunt = act({ { 0, holster }, { 0.3, holster }, { 0.38, draw }, { 0.44, p(draw, { FL = { 74, 0, 0 }, FR = { 74, 0, 0 }, T = { 4, 0, 0 } }) }, { 0.55, draw }, { 0.85, smoke }, { 1.2, smoke }, { 1.4, holster } }),
		Heavy = act({ { 0, GUARD }, { 0.22, p(holster, LOW) }, { 0.32, p(STEP_L, { UL = { 86, 0, 0 }, FL = { 6, 0, 0 }, UR = { 20, 0, 14 }, FR = { 80, 0, 0 }, T = { -8, -20, 0 }, At = { 0, 0, -0.4 } }) }, { 0.4, p(STEP_L, { UR = { 88, 0, 0 }, FR = { 4, 0, 0 }, UL = { 70, 0, 0 }, FL = { 40, 0, 0 }, T = { -10, 24, 0 }, N = { 0, -16, 0 }, At = { 0, 0, -0.6 } }) }, { 0.52, p(STEP_L, { UR = { 112, 0, 4 }, FR = { 20, 0, 0 }, UL = { 90, 0, 0 }, FL = { 40, 0, 0 }, T = { 10, 16, 0 }, At = { 0, 0, -0.3 } }) }, { 0.8, GUARD } }),
		Victory = loop(0.12, { p(smoke, { For = 0.7 }), p(smoke, { N = { 8, -6, 0 }, For = 0.4 }), p(mirror(smoke), { For = 0.7 }), p(mirror(smoke), { N = { 8, 6, 0 }, For = 0.4 }), p(draw, { UR = { 150, 0, 14 }, FR = { 10, 0, 0 } }), p(draw, { UL = { 150, 0, -14 }, FL = { 10, 0, 0 }, UR = { 130, 0, 14 } }), p(draw, UP, { For = 0.5 }) }),
	}
end

do -- Pulls the air toward her. "Come closer. You haven't a choice."
	local reach = p(HANG, { UL = { 78, 0, -24 }, UR = { 78, 0, 24 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, T = { -8, 0, 0 }, N = { 8, 0, 0 }, At = { 0, 0.65, 0 } })
	local pull = p(HANG, { UL = { 20, 0, -34 }, UR = { 20, 0, 34 }, FL = { 104, 0, 0 }, FR = { 104, 0, 0 }, T = { 12, 0, 0 }, N = { -4, 0, 0 }, At = { 0, 0.8, 0 } })
	MOVES.LadyLodestone = {
		Idle = loop(1, { reach, pull, p(reach, { UL = { 40, 0, -60 }, UR = { 40, 0, 60 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, At = { 0, 0.7, 0 }, For = 0.6 }) }),
		Taunt = act({ { 0, p(pull, up(0)) }, { 0.3, p(reach, up(0)) }, { 0.45, p(reach, up(0), { T = { -12, 0, 0 } }) }, { 0.7, p(pull, up(0)) }, { 0.85, p(reach, up(0)) }, { 1.1, p(pull, up(0), { T = { 18, 0, 0 } }) }, { 1.4, p(pull, up(0)) } }),
		Heavy = hit(p(pull, { UL = { 0, 0, -70 }, UR = { 0, 0, 70 }, At = { 0, 0, 0.3 } }), p(HANG, { UL = { 84, 0, 26 }, UR = { 84, 0, -26 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { -18, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0, -0.6 } })),
		Victory = swing(0.6, { p(HANG, { UR = { 150, 0, 40 }, FR = { 20, 0, 0 }, UL = { -10, 0, -50 }, FL = { 30, 0, 0 }, T = { 8, 10, 6 }, N = { 14, 0, 0 }, At = { 0, 1.1, 0 } }), p(pull, { At = { 0, 1.4, 0 } }) }),
	}
end

---------------------------------------------------------------- Midnight Carnival

do -- The clown: juggles, trips over nothing, throws the pie. "Watch the bells. Not the feet."
	local juggle = p(EASY, { UR = { 44, 0, 20 }, FR = { 104, 0, 0 }, UL = { 30, 0, -16 }, FL = { 70, 0, 0 }, T = { 4, 0, -6 }, H = { 0, 0, 4 }, N = { 16, -10, 12 }, At = { 0.1, 0, 0 } })
	local trip = p(STEP_L, { UL = { 80, 0, -60 }, UR = { -40, 0, 60 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { -46, 0, 10 }, N = { 30, 0, 0 }, At = { 0, 0, -0.3 } })
	local flail = p(KNEE_R, { UL = { 100, 0, -80 }, UR = { 20, 0, 100 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { 18, 0, -12 }, N = { 10, 0, 12 } })
	local tada = p(WIDE, { UL = { 30, 0, -100 }, UR = { 30, 0, 100 }, FL = { 10, 0, -30 }, FR = { 10, 0, 30 }, T = { 8, 0, 0 }, N = { 10, 0, -14 } })
	MOVES.Tumbler = {
		Idle = swing(0.17, { juggle, p(juggle, { UR = { 62, 0, 14 }, FR = { 90, 0, 0 }, UL = { 22, 0, -20 }, T = { 4, 0, 0 }, H = { 0, 0, 0 }, N = { 22, 0, 0 }, At = { 0, 0.05, 0 } }) }),
		Taunt = act({ { 0, juggle }, { 0.18, trip }, { 0.34, flail }, { 0.48, p(mirror(flail), { T = { 10, 0, 12 } }) }, { 0.66, tada }, { 0.8, p(tada, { N = { 10, 0, 14 }, FL = { 10, 0, -50 }, FR = { 10, 0, 50 } }) }, { 0.94, p(tada, { N = { 10, 0, -14 } }) }, { 1.2, juggle } }),
		Heavy = hit(p(KNEE_L, { UR = { -20, 0, 60 }, FR = { 120, 0, 30 }, UL = { 80, 0, -10 }, FL = { 20, 0, 0 }, T = { 14, -44, 0 }, N = { 4, 30, 14 } }), p(STEP_L, { UR = { 98, 0, -4 }, FR = { 14, 0, 0 }, UL = { -30, 0, -60 }, FL = { 30, 0, 0 }, T = { -18, 40, 0 }, N = { 10, -30, -14 }, At = { 0, 0.1, -0.7 } })),
		Victory = loop(0.2, { p({ TL = { 6, 0, -30 }, TR = { 6, 0, 30 }, SL = { -10, 0, 4 }, SR = { -10, 0, -4 } }, { UL = { 0, 0, -150 }, UR = { 0, 0, 150 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, N = { 12, 0, 12 }, At = { 0, 0.4, 0 } }), p(EASY, LIMP), p({ TL = { 6, 0, -30 }, TR = { 6, 0, 30 }, SL = { -10, 0, 4 }, SR = { -10, 0, -4 } }, { UL = { 0, 0, -150 }, UR = { 0, 0, 150 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, N = { 12, 0, -12 }, At = { 0, 0.4, 0 } }), p(EASY, LIMP), p(tada, { For = 0.5 }) }),
	}
end

do -- The strongman lifts something very heavy, for the crowd. "Lift with the hydraulics."
	local bear = p(WIDE, { UL = { 14, 0, -46 }, UR = { 14, 0, 46 }, FL = { 60, 0, 20 }, FR = { 60, 0, -20 }, T = { 8, 0, 0 }, N = { 4, 0, 0 } })
	local grip = p(LOW, { UL = { 50, 0, -24 }, UR = { 50, 0, 24 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -44, 0, 0 }, N = { 34, 0, 0 } })
	local rack = p(LOW, { UL = { 50, 0, -24 }, UR = { 50, 0, 24 }, FL = { 128, 0, 0 }, FR = { 128, 0, 0 }, T = { 4, 0, 0 }, N = { 6, 0, 0 } })
	local press = p(WIDE, { UL = { 164, 0, -24 }, UR = { 164, 0, 24 }, FL = { 8, 0, 0 }, FR = { 8, 0, 0 }, T = { 4, 0, 0 }, N = { 8, 0, 0 } })
	MOVES.Strongbot = {
		Idle = loop(0.8, { bear, p(bear, { T = { 13, 0, 0 }, UL = { 10, 0, -54 }, UR = { 10, 0, 54 } }), p(WIDE, { UR = { 0, 0, 92 }, FR = { 0, 0, 105 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, 12, 0 }, N = { 0, -40, 0 } }), p(WIDE, { UR = { 0, 0, 92 }, FR = { 0, 0, 125 }, UL = { -12, 0, -48 }, FL = { 24, 0, 92 }, T = { 4, 12, 0 }, N = { 0, -40, 0 }, For = 0.5 }) }),
		Taunt = act({ { 0, bear }, { 0.22, grip }, { 0.5, rack }, { 0.6, p(rack, { T = { 4, 4, 0 } }) }, { 0.7, p(rack, { T = { 4, -4, 0 } }) }, { 0.9, press }, { 1.2, press }, { 1.45, bear } }),
		Heavy = hit(p(WIDE, { UL = { 176, 0, -20 }, UR = { 176, 0, 20 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, T = { 14, 0, 0 } }), SLAM_BOTH),
		Victory = loop(0.45, { p(press, { For = 0.7 }), rack, p(press, { For = 0.7 }), p(WIDE, FLEX), p(WIDE, FLEX, { T = { 0, 16, 0 }, N = { 0, 20, 0 } }) }),
	}
end

do -- On strings: lifted by a wrist, let go, lifted by a knee. "Someone else is moving my hands."
	local slack = p(EASY, LIMP, { T = { -18, 0, 4 }, N = { -22, 0, 12 } })
	local wrist = p(slack, { UR = { 60, 0, 60 }, FR = { 70, 0, 0 }, T = { -8, 0, 10 }, N = { -10, 0, -12 } })
	local knee = p(slack, { TL = { 60, 0, -6 }, SL = { -76, 0, 0 }, UL = { 90, 0, -30 }, FL = { 60, 0, 0 }, T = { -6, 0, -6 }, N = { 0, 0, 14 } })
	local dance = p(KNEE_R, { UR = { 110, 0, 50 }, FR = { 70, 0, 0 }, UL = { 30, 0, -50 }, FL = { 90, 0, 0 }, N = { 6, 0, 16 }, T = { 0, 0, -8 }, At = { 0, 0.3, 0 } })
	MOVES.Marionette = {
		Idle = loop(0.35, { p(slack, { For = 0.5 }), p(wrist, { For = 0.6 }), p(wrist, { FR = { 30, 0, 0 } }), p(slack, { For = 0.4 }), p(knee, { For = 0.5 }), p(slack, { N = { -22, 0, -12 } }) }),
		Taunt = act({ { 0, slack }, { 0.25, p(TALL, { UL = { 60, 0, -90 }, UR = { 60, 0, 90 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 0.3, 0 } }) }, { 0.6, p(TALL, { UL = { 60, 0, -90 }, UR = { 60, 0, 90 }, FL = { 90, 0, 0 }, FR = { 90, 0, 0 }, N = { 6, 0, 16 }, At = { 0, 0.3, 0 } }) }, { 0.75, p(LOW, LIMP, { T = { -50, 0, 0 }, N = { -30, 0, 0 } }) }, { 1.1, p(LOW, LIMP, { T = { -50, 0, 0 }, N = { -30, 0, 10 } }) }, { 1.35, slack } }),
		Heavy = hit(p(slack, { UR = { 30, 0, 110 }, FR = { 60, 0, 0 }, T = { 0, -30, 14 }, At = { 0, 0.2, 0.2 } }), p(STEP_L, LIMP, { UR = { 100, 0, 10 }, FR = { 24, 0, 0 }, T = { -22, 40, -10 }, N = { -10, -20, 16 }, At = { 0, 0.1, -0.6 } })),
		Victory = swing(0.26, { dance, p(slack, { For = 0.2 }) }),
	}
end

do -- Hands circling a crystal ball that isn't there. "I see a floor in your future."
	local ball = p(HANG, { UL = { 52, 0, 4 }, UR = { 52, 0, -4 }, FL = { 72, 0, 6 }, FR = { 60, 0, -6 }, T = { -14, 5, 0 }, N = { -14, 0, 0 }, At = { 0, 0.6, 0 } })
	local vision = p(HANG, { UL = { 120, 0, -50 }, UR = { 120, 0, 50 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { 12, 0, 0 }, N = { 24, 0, 0 } })
	local floor = p(HANG, { UR = { 54, 0, 0 }, FR = { 0, 0, 0 }, UL = { 40, 0, 10 }, FL = { 100, 0, 0 }, T = { -18, 14, 0 }, N = { -20, -8, 0 } })
	MOVES.MadameFortune = {
		Idle = swing(0.5, { ball, p(ball, { UL = { 66, 0, -10 }, FL = { 60, 0, 0 }, UR = { 40, 0, 8 }, FR = { 84, 0, 0 }, T = { -14, 0, 4 }, N = { -10, 0, 10 }, At = { 0, 0.75, 0 } }) }),
		Taunt = act({ { 0, p(ball, up(0)) }, { 0.35, vision }, { 0.6, p(vision, { N = { 28, 0, 8 } }) }, { 0.8, floor }, { 0.95, p(floor, { UR = { 66, 0, 0 } }) }, { 1.1, floor }, { 1.4, p(ball, up(0)) } }),
		Heavy = hit(p(HANG, { UR = { 172, 0, 10 }, FR = { 40, 0, 0 }, UL = { 52, 0, 10 }, FL = { 80, 0, 10 }, T = { 12, -16, 0 }, N = { 14, 10, 0 }, At = { 0, 0.4, 0.1 } }), p(HANG, { UR = { 60, 0, -8 }, FR = { 4, 0, 0 }, UL = { 52, 0, 10 }, FL = { 80, 0, 10 }, T = { -34, 20, 0 }, N = { 16, -10, 0 }, At = { 0, -0.1, -0.65 } })),
		Victory = loop(0.55, { p(vision, up(1)), p(ball, up(0.8)), p(HANG, { UR = { 110, 0, -20 }, FR = { 60, 0, 60 }, UL = { 30, 0, -50 }, FL = { 60, 0, 0 }, T = { 4, 12, 0 }, At = { 0, 0.9, 0 } }), p(HANG, { UL = { 110, 0, 20 }, FL = { 60, 0, -60 }, UR = { 30, 0, 50 }, FR = { 60, 0, 0 }, T = { 4, -12, 0 }, At = { 0, 0.9, 0 } }) }),
	}
end

do -- The showman: presents the left, presents the right, lifts his hat. "Ladies, gentlemen, wreckage!"
	local show = p(TALL, { UR = { 40, 0, 84 }, FR = { 14, 0, 10 }, UL = { 30, 0, 20 }, FL = { 92, 0, 16 }, T = { 6, -16, 0 }, N = { 8, -20, 0 } })
	local host = p(TALL, { UR = { 24, 0, 16 }, FR = { 80, 0, 0 }, UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, T = { 6, 0, 0 }, N = { 6, 0, 0 } })
	local tip = p(TALL, { UR = { 110, 0, 34 }, FR = { 112, 0, -20 }, UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, T = { 4, 0, 0 }, N = { -4, 0, 0 } })
	local lift = p(tip, { UR = { 156, 0, 40 }, FR = { 40, 0, 0 }, T = { -18, 0, 0 }, N = { -10, 0, 0 } })
	MOVES.TheRingmaster = {
		Idle = loop(0.6, { p(host, { For = 0.5 }), show, p(show, { FR = { 14, 0, 26 }, For = 0.4 }), host, mirror(show), p(mirror(show), { FL = { 14, 0, -26 }, For = 0.4 }) }),
		Taunt = act({ { 0, host }, { 0.22, tip }, { 0.45, lift }, { 0.8, lift }, { 1, p(TALL, OPEN, { UL = { 20, 0, -110 }, UR = { 20, 0, 110 }, T = { 10, 0, 0 }, N = { 14, 0, 0 } }) }, { 1.3, host } }),
		Heavy = hit(p(EASY, { UR = { 150, 0, 60 }, FR = { 70, 0, 0 }, UL = { 40, 0, 0 }, FL = { 90, 0, 0 }, T = { 10, -36, 0 }, N = { 0, 26, 0 } }), p(STEP_L, { UR = { 82, 0, -6 }, FR = { 0, 0, 0 }, UL = { -36, 0, -34 }, FL = { 24, 0, 0 }, T = { -16, 36, 0 }, N = { 6, -30, 0 }, At = { 0, 0, -0.75 } })),
		Victory = loop(0.55, { p(TALL, OPEN, { UL = { 20, 0, -120 }, UR = { 20, 0, 120 }, T = { 10, 0, 0 }, N = { 14, 0, 0 } }), p(lift, { T = { -46, 0, 0 }, For = 0.9 }), show, mirror(show) }),
	}
end

---------------------------------------------------------------- Iron Dynasty

do -- One hand on the hilt; one cut. "One road. One duel. One of us."
	local hilt = p(STEP_R, { UR = { 34, 0, -26 }, FR = { 70, 0, -20 }, UL = { -6, 0, -20 }, FL = { 60, 0, 20 }, H = { 0, 14, 0 }, T = { -14, 10, 0 }, N = { -2, -22, 0 } })
	local cut = p(STEP_R, { UR = { 86, 0, 70 }, FR = { 6, 0, 0 }, UL = { -30, 0, -26 }, FL = { 40, 0, 0 }, T = { -14, -36, 0 }, N = { 6, 34, 0 } })
	local sheath = p(TALL, { UR = { 60, 0, -10 }, FR = { 60, 0, -40 }, UL = { -6, 0, -20 }, FL = { 60, 0, 20 }, T = { 0, 6, 0 }, N = { -12, -6, 0 } })
	MOVES.Ronin = {
		Idle = loop(1.3, { hilt, p(hilt, { T = { -18, 12, 0 }, N = { 4, -24, 0 } }) }),
		Taunt = act({ { 0, hilt }, { 0.35, p(hilt, LOW, { T = { -20, 26, 0 } }) }, { 0.45, cut }, { 0.8, cut }, { 1.05, sheath }, { 1.25, p(hilt, TALL) }, { 1.45, hilt } }),
		Heavy = hit(p(hilt, LOW, { T = { -18, 40, 0 }, N = { 0, -40, 0 } }), p(cut, { UR = { 88, 0, 40 }, At = { 0, 0, -0.85 } })),
		Victory = loop(0.8, { p(sheath, { UR = { 100, 0, 30 }, FR = { 10, 0, 0 } }), sheath, p(sheath, { UR = { 34, 0, -26 }, FR = { 70, 0, -20 } }), p(TALL, LIMP, { T = { -34, 0, 0 }, N = { -14, 0, 0 }, For = 1.1 }), p(TALL, LIMP) }),
	}
end

do -- On one leg, wings folding like paper. "A thousand folds. Not one crease."
	local crane = p(KNEE_R, { UL = { 10, 0, -104 }, UR = { 10, 0, 104 }, FL = { 0, 0, 50 }, FR = { 0, 0, -50 }, T = { 4, 0, 0 }, N = { 4, 10, 0 }, At = { 0, 0.55, 0 } })
	local fold = p(KNEE_R, { UL = { 10, 0, -70 }, UR = { 10, 0, 70 }, FL = { 0, 0, -30 }, FR = { 0, 0, 30 }, T = { -4, 0, 0 }, N = { 0, -10, 0 }, At = { 0, 0.75, 0 } })
	local snap = p(TALL, { UL = { 30, 0, 20 }, UR = { 30, 0, -20 }, FL = { 120, 0, 0 }, FR = { 120, 0, 0 }, T = { -10, 0, 0 }, N = { -14, 0, 0 } })
	MOVES.PaperCrane = {
		Idle = loop(0.9, { crane, fold, p(crane, { N = { 4, -10, 0 } }), p(fold, { N = { 0, 10, 0 } }) }),
		Taunt = act({ { 0, snap }, { 0.25, p(snap, LOW) }, { 0.45, p(crane, up(0.3), { UL = { 10, 0, -130 }, UR = { 10, 0, 130 }, FL = { 0, 0, 0 }, FR = { 0, 0, 0 } }) }, { 0.7, p(crane, up(0.1)) }, { 1.1, p(crane, up(0), { N = { 8, 0, 10 } }) }, { 1.35, p(fold, up(0)) } }),
		Heavy = hit(p(crane, up(0.4)), p({ TR = { 100, 0, 0 }, SR = { -6, 0, 0 }, TL = { -8, 0, -4 }, SL = { -10, 0, 0 } }, { UL = { -20, 0, -80 }, UR = { -20, 0, 80 }, T = { 18, 12, 0 }, N = { -12, 0, 0 }, At = { 0, 0.3, -0.7 } })),
		Victory = loop(0.42, { p(crane, up(1.1)), p(HANG, { UL = { 0, 0, -140 }, UR = { 0, 0, 140 }, FL = { 0, 0, 10 }, FR = { 0, 0, -10 }, N = { 14, 0, 0 }, At = { 0, 1.3, 0 } }), p(HANG, { UL = { 0, 0, -50 }, UR = { 0, 0, 50 }, FL = { 0, 0, -10 }, FR = { 0, 0, 10 }, T = { -6, 0, 0 }, At = { 0, 1.55, 0 } }) }),
	}
end

do -- Slow as a mountain: one long form, over and over. "The mountain does not hurry."
	local push = p(LOW, { UR = { 74, 0, 0 }, FR = { 30, 0, 0 }, UL = { 10, 0, -14 }, FL = { 80, 0, 0 }, T = { -2, 14, 0 }, N = { 0, -10, 0 }, At = { -0.14, 0, 0 } })
	local round = p(LOW, { UR = { 40, 0, 40 }, FR = { 70, 0, 0 }, UL = { 60, 0, 10 }, FL = { 60, 0, 0 }, T = { 0, 0, 0 }, N = { 0, 0, 0 } })
	local palms = p(TALL, PRAY)
	MOVES.StoneMonk = {
		Idle = swing(1.1, { push, round }),
		Taunt = act({ { 0, round }, { 0.35, palms }, { 0.6, p(palms, { T = { -34, 0, 0 }, N = { -10, 0, 0 } }) }, { 0.95, p(palms, { T = { -34, 0, 0 }, N = { -10, 0, 0 } }) }, { 1.2, palms }, { 1.45, round } }),
		Heavy = hit(p(LOW, { UR = { 0, 0, 20 }, FR = { 110, 0, 0 }, UL = { 70, 0, 0 }, FL = { 30, 0, 0 }, T = { 4, -26, 0 }, At = { 0, 0, 0.2 } }), p(STEP_R, { UR = { 88, 0, -4 }, FR = { 0, 0, 0 }, UL = { 0, 0, -14 }, FL = { 110, 0, 0 }, T = { -4, 28, 0 }, N = { 0, -24, 0 }, At = { 0, 0, -0.6 } })),
		Victory = loop(1.2, { palms, p(palms, { T = { -30, 0, 0 } }), palms, p(TALL, { UL = { 160, 0, -20 }, UR = { 160, 0, 20 }, FL = { 30, 0, 30 }, FR = { 30, 0, -30 }, T = { 4, 0, 0 }, N = { 12, 0, 0 } }) }),
	}
end

do -- Commands an army behind him: forward, all of you. "My army is behind me. Look closer."
	local staff = p(WIDE, { UL = { 60, 0, -40 }, FL = { 84, 0, 0 }, UR = { -12, 0, 48 }, FR = { 24, 0, -92 }, T = { 6, 8, 0 }, N = { 6, -6, 0 } })
	local raise = p(WIDE, { UR = { 172, 0, 6 }, FR = { 4, 0, 0 }, UL = { 60, 0, -40 }, FL = { 84, 0, 0 }, T = { 8, -8, 0 }, N = { 12, 0, 0 } })
	local charge = p(STEP_L, { UR = { 94, 0, 0 }, FR = { 2, 0, 0 }, UL = { 20, 0, -40 }, FL = { 84, 0, 0 }, T = { -18, 20, 0 }, N = { 14, -16, 0 } })
	MOVES.LanternGeneral = {
		Idle = loop(0.8, { staff, p(staff, { T = { 8, -4, 3 }, UL = { 64, 0, -46 } }), p(staff, { N = { 6, 40, 0 }, T = { 6, 14, 0 } }), p(staff, { T = { 8, 0, -3 } }) }),
		Taunt = act({ { 0, staff }, { 0.28, raise }, { 0.6, raise }, { 0.76, charge }, { 1.15, charge }, { 1.4, staff } }),
		Heavy = hit(p(EASY, { UL = { 60, 0, 20 }, FL = { 70, 0, 20 }, UR = { -40, 0, 26 }, FR = { 90, 0, 0 }, T = { 0, -40, 0 }, N = { 0, 38, 0 }, At = { 0, 0, 0.3 } }), p(STEP_L, { UL = { 78, 0, -6 }, FL = { 10, 0, 0 }, UR = { 70, 0, -30 }, FR = { 40, 0, 0 }, T = { -24, 14, 0 }, N = { 18, -10, 0 }, At = { 0, 0, -0.9 } })),
		Victory = loop(0.24, { raise, p(raise, { UR = { 150, 0, 6 }, FR = { 50, 0, 0 } }), raise, p(raise, { UR = { 150, 0, 6 }, FR = { 50, 0, 0 } }), p(raise, { For = 0.8 }) }),
	}
end

do -- Hands in his sleeves; one flick sends you away. "Ten thousand years undefeated."
	local sleeves = p(HANG, { UL = { 40, 0, 26 }, UR = { 40, 0, -26 }, FL = { 80, 0, 24 }, FR = { 80, 0, -24 }, T = { 6, 0, 0 }, N = { 8, 0, 0 }, At = { 0, 0.6, 0 } })
	local away = p(HANG, { UR = { 60, 0, -20 }, FR = { 100, 0, -20 }, UL = { 40, 0, 26 }, FL = { 80, 0, 24 }, T = { 6, 10, 0 }, N = { 10, 24, 0 } })
	MOVES.JadeEmperor = {
		Idle = loop(1.4, { sleeves, p(sleeves, { T = { 9, 0, 0 }, N = { 12, 0, 0 }, At = { 0, 0.85, 0 } }) }),
		Taunt = act({ { 0, p(sleeves, up(0)) }, { 0.3, away }, { 0.44, p(away, { UR = { 74, 0, 40 }, FR = { 20, 0, 10 } }) }, { 0.65, away }, { 0.79, p(away, { UR = { 74, 0, 40 }, FR = { 20, 0, 10 } }) }, { 1.1, p(away, { UR = { 74, 0, 40 }, FR = { 20, 0, 10 }, N = { 14, 30, 0 } }) }, { 1.4, p(sleeves, up(0)) } }),
		Heavy = hit(p(HANG, { UL = { 60, 0, -30 }, UR = { 0, 0, 30 }, FL = { 60, 0, 0 }, FR = { 110, 0, 0 }, T = { 10, -36, 0 } }), p(HANG, { UR = { 90, 0, -6 }, FR = { 0, 0, 0 }, UL = { -30, 0, -40 }, FL = { 30, 0, 0 }, T = { -8, 38, 0 }, N = { 6, -34, 0 }, At = { 0, 0.1, -0.7 } })),
		Victory = loop(1, { p(sleeves, up(1)), p(HANG, { UL = { 50, 0, -80 }, UR = { 50, 0, 80 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { 10, 0, 0 }, N = { 16, 0, 0 }, At = { 0, 1.4, 0 } }), p(HANG, { UL = { 150, 0, -40 }, UR = { 150, 0, 40 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { 12, 0, 0 }, N = { 20, 0, 0 }, At = { 0, 1.5, 0 } }) }),
	}
end

---------------------------------------------------------------- Beast Kennel

do -- Half on all fours, snapping, ready to chase. "Run. It's better when you run."
	local crouch = p({ TL = { 74, 0, -16 }, TR = { 60, 0, 16 }, SL = { -96, 0, 0 }, SR = { -92, 0, 0 } }, { UL = { 66, 0, -12 }, UR = { 74, 0, 12 }, FL = { 22, 0, 0 }, FR = { 20, 0, 0 }, T = { -46, 0, 0 }, N = { 44, 0, 0 } })
	local snap = p(crouch, { T = { -54, 10, 0 }, N = { 34, 10, 14 }, At = { 0, 0, -0.35 } })
	MOVES.DireWolf = {
		Idle = loop(0.3, { p(crouch, { For = 0.5 }), p(crouch, { T = { -42, 0, 0 }, N = { 46, 14, 0 } }), p(crouch, { N = { 44, 0, 0 }, For = 0.5 }), p(crouch, { T = { -42, 0, 0 }, N = { 46, -14, 8 } }) }),
		Taunt = act({ { 0, crouch }, { 0.16, snap }, { 0.3, crouch }, { 0.44, mirror(snap) }, { 0.58, crouch }, { 0.72, snap }, { 1, p(crouch, { T = { -60, 0, 0 }, N = { 56, 0, 0 }, At = { 0, 0, 0.35 } }) }, { 1.25, crouch } }),
		Heavy = hit(p(crouch, { T = { -58, 0, 0 }, At = { 0, 0, 0.5 } }), p({ TL = { -30, 0, -8 }, TR = { -10, 0, 8 }, SL = { -30, 0, 0 }, SR = { -40, 0, 0 } }, { UL = { 130, 0, -8 }, UR = { 130, 0, 8 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, T = { -36, 0, 0 }, N = { 34, 0, 0 }, At = { 0, 0.35, -0.9 } })),
		Victory = loop(0.55, { p(crouch, { T = { -30, 0, 0 } }), p(WIDE, { UL = { 10, 0, -30 }, UR = { 10, 0, 30 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 6, 0, 0 }, N = { 56, 0, 0 }, For = 0.8 }), p(WIDE, { UL = { 10, 0, -34 }, UR = { 10, 0, 34 }, FL = { 70, 0, 0 }, FR = { 70, 0, 0 }, T = { 8, 6, 0 }, N = { 58, 8, 0 }, For = 0.7 }) }),
	}
end

do -- Folded claws, rocking like a leaf in the wind. "I pray before every meal."
	local pray = p(EASY, { UL = { 84, 0, 4 }, UR = { 84, 0, -4 }, FL = { 116, 0, 6 }, FR = { 116, 0, -6 }, H = { 0, 0, 5 }, T = { -10, 0, 7 }, N = { 6, 10, -16 }, At = { -0.14, 0, 0 } })
	local snatch = p(STEP_L, { UL = { 98, 0, -4 }, UR = { 98, 0, 4 }, FL = { 4, 0, 0 }, FR = { 4, 0, 0 }, T = { -22, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 0, -0.45 } })
	MOVES.Mantis = {
		Idle = swing(0.6, { pray, p(pray, { H = { 0, 0, 0 }, T = { -14, 0, 0 }, N = { 6, 0, 0 }, At = { 0, 0, 0.1 } }) }),
		Taunt = act({ { 0, pray }, { 0.3, p(pray, { N = { 6, 0, 30 }, T = { -4, 0, 0 } }) }, { 0.55, p(pray, { N = { 6, 0, -30 }, T = { -4, 0, 0 } }) }, { 0.66, snatch }, { 0.8, p(pray, { T = { 4, 0, 0 } }) }, { 1.1, p(pray, { N = { -14, 0, 0 } }) }, { 1.3, pray } }),
		Heavy = hit(p(LOW, { UL = { 120, 0, -30 }, UR = { 120, 0, 30 }, FL = { 124, 0, 0 }, FR = { 124, 0, 0 }, T = { 10, 0, 0 } }), p(snatch, { UL = { 72, 0, 16 }, UR = { 72, 0, -16 }, T = { -30, 0, 0 }, At = { 0, 0, -0.7 } })),
		Victory = swing(0.3, { p(pray, { UL = { 140, 0, -20 }, FL = { 80, 0, 0 }, T = { 2, 0, 10 } }), p(pray, { UR = { 140, 0, 20 }, FR = { 80, 0, 0 }, UL = { 140, 0, -20 }, FL = { 80, 0, 0 }, T = { 4, 0, 0 }, N = { 14, 0, 0 } }) }),
	}
end

do -- A bear just woken up: scratches, sways, rears. "Woke me early. Bad idea."
	local lumber = p(WIDE, { UL = { 24, 0, -30 }, UR = { 24, 0, 30 }, FL = { 30, 0, 0 }, FR = { 30, 0, 0 }, H = { 0, 0, 5 }, T = { -26, 0, 9 }, N = { 14, 0, -10 }, At = { -0.22, 0, 0 } })
	local scratch = p(WIDE, { UR = { 104, 0, 50 }, FR = { 128, 0, -10 }, UL = { 10, 0, -20 }, FL = { 30, 0, 0 }, T = { -10, 0, -8 }, N = { -4, 0, -18 } })
	local rear = p(WIDE, { UL = { 130, 0, -46 }, UR = { 130, 0, 46 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { 14, 0, 0 }, N = { 24, 0, 0 } })
	MOVES.Kodiak = {
		Idle = swing(0.95, { lumber, p(lumber, { H = { 0, 0, 0 }, T = { -30, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0, 0 }, For = 0.6 }) }),
		Taunt = act({ { 0, lumber }, { 0.2, scratch }, { 0.3, p(scratch, { FR = { 112, 0, -10 } }) }, { 0.4, scratch }, { 0.5, p(scratch, { FR = { 112, 0, -10 } }) }, { 0.75, rear }, { 1.1, p(rear, { N = { 32, 0, 0 } }) }, { 1.4, lumber } }),
		Heavy = hit(p(rear, { UR = { 150, 0, 60 }, T = { 12, -34, 0 } }), p(STEP_L, { UR = { 66, 0, -26 }, FR = { 24, 0, 0 }, UL = { 20, 0, -50 }, FL = { 40, 0, 0 }, T = { -28, 42, 0 }, N = { 18, -26, 0 }, At = { 0, 0, -0.65 } })),
		Victory = swing(0.4, { p(rear, { T = { 8, 10, 10 }, N = { 20, 0, -8 }, At = { -0.2, 0, 0 } }), p(LOW, { UL = { 90, 0, -40 }, UR = { 90, 0, 40 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, T = { -8, 0, 0 } }) }),
	}
end

do -- Three heads, two of them on its arms, none of them agreeing. "Go on. Knock one off."
	local heads = p(EASY, { UL = { 110, 0, -36 }, FL = { 50, 0, 20 }, UR = { 76, 0, 30 }, FR = { 90, 0, -10 }, T = { -8, 6, 0 }, N = { 10, 20, 8 } })
	local other = p(EASY, { UL = { 70, 0, -20 }, FL = { 100, 0, 10 }, UR = { 122, 0, 34 }, FR = { 36, 0, -20 }, T = { -6, -6, 3 }, N = { 4, -20, -8 } })
	local bite = p(heads, STEP_L, { UL = { 96, 0, 0 }, FL = { 6, 0, 0 }, T = { -18, -24, 0 }, At = { 0, 0, -0.3 } })
	MOVES.Hydra = {
		Idle = loop(0.5, { heads, p(heads, { UL = { 96, 0, -20 }, FL = { 80, 0, 20 }, UR = { 96, 0, 40 }, N = { 14, 0, 0 } }), other, p(other, { UL = { 90, 0, -40 }, UR = { 104, 0, 16 }, FR = { 70, 0, 0 }, N = { 0, 6, 10 } }) }),
		Taunt = act({ { 0, heads }, { 0.18, bite }, { 0.32, other }, { 0.48, p(mirror(bite), { UL = { 70, 0, -20 }, FL = { 100, 0, 0 } }) }, { 0.62, heads }, { 0.8, p(WIDE, { UL = { 150, 0, -40 }, UR = { 150, 0, 40 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 10, 0, 0 }, N = { 28, 0, 0 } }) }, { 1.15, p(WIDE, { UL = { 156, 0, -30 }, UR = { 140, 0, 46 }, FL = { 30, 0, 0 }, FR = { 50, 0, 0 }, T = { 10, 0, 0 }, N = { 30, 0, 10 } }) }, { 1.4, heads } }),
		Heavy = act({ { 0, GUARD }, { 0.2, p(LOW, { UL = { 140, 0, -30 }, UR = { 140, 0, 30 }, FL = { 80, 0, 0 }, FR = { 80, 0, 0 }, T = { 12, 0, 0 } }) }, { 0.32, bite }, { 0.4, p(STEP_L, { UL = { 92, 0, 0 }, UR = { 98, 0, 0 }, FL = { 6, 0, 0 }, FR = { 4, 0, 0 }, T = { -30, 8, 0 }, N = { 24, 0, 0 }, At = { 0, 0, -0.75 } }) }, { 0.54, p(STEP_L, { UL = { 80, 0, 10 }, UR = { 84, 0, -10 }, FL = { 6, 0, 0 }, FR = { 4, 0, 0 }, T = { -34, 8, 0 }, N = { 26, 0, 0 }, At = { 0, 0, -0.75 } }) }, { 0.8, GUARD } }),
		Victory = swing(0.34, { p(heads, { UL = { 160, 0, -30 }, FL = { 30, 0, 0 }, UR = { 110, 0, 40 }, FR = { 70, 0, 0 }, T = { 4, 8, 8 }, N = { 20, 0, -12 } }), p(heads, { UL = { 130, 0, -40 }, UR = { 130, 0, 40 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 }, T = { 4, 0, 0 }, N = { 10, 0, 0 } }) }),
	}
end

do -- Tiny arms, enormous bow of the head. "Extinct? Ask the last one."
	local rex = p(LOW, { UL = { 20, 0, 4 }, UR = { 20, 0, -4 }, FL = { 116, 0, 0 }, FR = { 116, 0, 0 }, T = { -44, 6, 0 }, N = { 40, 14, 0 } })
	local roar = p(LOW, { UL = { 10, 0, -14 }, UR = { 10, 0, 14 }, FL = { 110, 0, 0 }, FR = { 110, 0, 0 }, T = { -34, 0, 0 }, N = { 54, 0, 0 } })
	local stomp = p(rex, { TR = { 84, 0, 14 }, SR = { -70, 0, 0 }, T = { -40, 0, -8 }, N = { 40, 0, 0 } })
	MOVES.TyrantRex = {
		Idle = loop(0.7, { rex, p(rex, { T = { -40, 0, 0 }, N = { 36, 0, 0 }, FL = { 100, 0, 0 } }), p(rex, { T = { -44, -6, 0 }, N = { 40, -14, 0 } }), p(rex, { T = { -48, 0, 0 }, N = { 34, 0, 12 }, FR = { 100, 0, 0 }, For = 0.4 }) }),
		Taunt = act({ { 0, rex }, { 0.2, stomp }, { 0.34, p(rex, { T = { -50, 0, 0 }, N = { 30, 0, 0 } }) }, { 0.55, roar }, { 0.7, p(roar, { N = { 54, 12, 0 } }) }, { 0.85, p(roar, { N = { 54, -12, 0 } }) }, { 1.05, roar }, { 1.35, rex } }),
		Heavy = hit(p(rex, { T = { -6, -20, 0 }, N = { 34, 0, 0 }, At = { 0, 0, 0.4 } }), p(STEP_L, { UL = { 20, 0, 4 }, UR = { 20, 0, -4 }, FL = { 116, 0, 0 }, FR = { 116, 0, 0 }, T = { -60, 14, 0 }, N = { 36, 0, 10 }, At = { 0, 0, -0.9 } })),
		Victory = swing(0.38, { stomp, p(rex, { T = { -48, 0, 0 }, N = { 44, 0, 0 } }), p(roar, { For = 0.7 }) }),
	}
end

---------------------------------------------------------------- Deep Space

do -- Low gravity: everything takes a moment longer to come down. "Small step. Big punch."
	local float = p(HANG, { UL = { 40, 0, -50 }, UR = { 20, 0, 50 }, FL = { 30, 0, 0 }, FR = { 40, 0, 0 }, H = { 6, 0, 5 }, T = { -4, 0, 4 }, N = { 6, 0, -6 }, At = { -0.1, 0.5, 0 } })
	local step = { TL = { 50, 0, -5 }, SL = { -60, 0, 0 }, TR = { -14, 0, 5 }, SR = { -20, 0, 0 } }
	local flag = p(TALL, { UR = { 70, 0, 66 }, FR = { 60, 0, 112 }, UL = { 60, 0, -4 }, FL = { 60, 0, 0 }, T = { 4, 0, 0 }, N = { 8, 0, 0 } })
	MOVES.Moonwalker = {
		Idle = swing(0.85, { float, p(float, step, { UL = { 60, 0, -36 }, UR = { 4, 0, 36 }, H = { 0, 0, 0 }, At = { 0, 1, 0 } }) }),
		Taunt = act({ { 0, p(float, up(0)) }, { 0.3, p(step, { UL = { 70, 0, -20 }, UR = { -20, 0, 20 }, At = { 0, 0.5, 0 } }) }, { 0.6, flag }, { 1.15, flag }, { 1.4, p(float, up(0)) } }),
		Heavy = hit(p(HANG, { UL = { 60, 0, -50 }, UR = { 60, 0, 50 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, TL = { 96, 0, -6 }, TR = { 96, 0, 6 }, SL = { -100, 0, 0 }, SR = { -100, 0, 0 }, T = { -10, 0, 0 }, At = { 0, 0.8, 0.2 } }), { TL = { 88, 0, -5 }, TR = { 88, 0, 5 }, SL = { -4, 0, 0 }, SR = { -4, 0, 0 }, UL = { -20, 0, -70 }, UR = { -20, 0, 70 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { 34, 0, 0 }, N = { -26, 0, 0 }, At = { 0, 1.1, -0.6 } }),
		Victory = loop(0.55, { p(EASY, UP, up(0.3)), p(HANG, UP, up(1.6)), p(HANG, OPEN, { H = { 8, 0, 0 }, At = { 0, 1.9, 0 } }), p(HANG, OPEN, up(1.2)) }),
	}
end

do -- Beats like a pulsar: in, flash, in, flash. "716 spins a second. Dizzy yet?"
	local tight = p(HANG, { UL = { 40, 0, 26 }, UR = { 40, 0, -26 }, FL = { 116, 0, 0 }, FR = { 116, 0, 0 }, T = { -14, 0, 0 }, N = { -12, 0, 0 }, At = { 0, 0.6, 0 } })
	local burst = p(HANG, { UL = { 0, 0, -100 }, UR = { 0, 0, 100 }, FL = { 10, 0, 0 }, FR = { 10, 0, 0 }, T = { 6, 0, 0 }, N = { 12, 0, 0 }, At = { 0, 0.8, 0 } })
	local function spin(turn: number, height: number): Pose
		return p(burst, { H = { 0, turn, 0 }, At = { 0, height, 0 } })
	end
	MOVES.Pulsar = {
		Idle = loop(0.16, { p(tight, { For = 0.5 }), p(burst, { For = 0.32 }), p(tight, { For = 0.5 }), p(burst, { T = { 6, 14, 0 }, For = 0.32 }) }),
		Taunt = act({ { 0, p(tight, up(0)) }, { 0.25, spin(0, 0.1), "flow" }, { 0.4, spin(120, 0.3), "flow" }, { 0.55, spin(240, 0.4), "flow" }, { 0.7, spin(360, 0.4), "flow" }, { 0.85, spin(480, 0.3), "flow" }, { 1, spin(600, 0.2), "flow" }, { 1.2, p(tight, { H = { 0, 720, 0 }, At = { 0, 0, 0 } }) }, { 1.4, p(tight, { H = { 0, 720, 0 }, N = { 0, 0, 14 }, At = { 0, 0, 0 } }) } }),
		Heavy = act({ { 0, GUARD }, { 0.1, p(tight, up(0)) }, { 0.2, spin(-120, 0.1), "flow" }, { 0.3, spin(-240, 0.1), "flow" }, { 0.4, p(THROW_R, { H = { 0, -360, 0 }, UL = { 0, 0, -90 }, FL = { 10, 0, 0 } }) }, { 0.55, p(THROW_R, { H = { 0, -360, 0 }, UL = { 0, 0, -90 }, FL = { 10, 0, 0 }, T = { -14, 44, 0 } }) }, { 0.8, p(GUARD, { H = { 0, -360, 0 } }) } }),
		Victory = act({ { 0, spin(0, 1.1), "flow" }, { 0.3, spin(120, 1.2), "flow" }, { 0.6, spin(240, 1.3), "flow" }, { 0.9, spin(360, 1.2), "flow" }, { 1.2, p(burst, UP, { H = { 0, 360, 0 }, At = { 0, 1.1, 0 } }) }, { 1.6, p(tight, { H = { 0, 360, 0 }, At = { 0, 0.9, 0 } }) }, { 1.8, spin(360, 1.1) } }),
	}
	MOVES.Pulsar.Victory.Loop = true
end

do -- A scorpion: pincers up, snapping, tail behind them. "Nine worlds. Nine stings."
	local pinch = p(LOW, { UL = { 70, 0, -46 }, UR = { 70, 0, 46 }, FL = { 70, 0, 40 }, FR = { 70, 0, -40 }, T = { -36, 0, 0 }, N = { 32, 0, 0 } })
	local snap = p(pinch, { UL = { 84, 0, -20 }, FL = { 40, 0, 40 }, T = { -38, -10, 0 } })
	local sting = p(LOW, { UL = { 40, 0, -60 }, UR = { 40, 0, 60 }, FL = { 70, 0, 30 }, FR = { 70, 0, -30 }, T = { -64, 0, 0 }, N = { 54, 0, 0 }, At = { 0, 0, -0.3 } })
	MOVES.StingerNine = {
		Idle = loop(0.14, { p(pinch, { For = 0.6 }), snap, p(pinch, { For = 0.25 }), p(snap, { For = 0.2 }), p(pinch, { T = { -32, 8, 0 }, For = 0.6 }), mirror(snap), p(pinch, { For = 0.3 }) }),
		Taunt = act({ { 0, pinch }, { 0.14, snap }, { 0.26, pinch }, { 0.38, mirror(snap) }, { 0.5, pinch }, { 0.75, p(WIDE, { UL = { 80, 0, -70 }, UR = { 80, 0, 70 }, FL = { 60, 0, 40 }, FR = { 60, 0, -40 }, T = { 10, 0, 0 }, N = { 14, 0, 0 } }) }, { 0.88, sting }, { 1.1, sting }, { 1.35, pinch } }),
		Heavy = hit(p(WIDE, { UL = { 60, 0, -80 }, UR = { 60, 0, 80 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 10, 0, 0 }, At = { 0, 0, 0.3 } }), p(STEP_L, { UL = { 88, 0, 14 }, UR = { 88, 0, -14 }, FL = { 30, 0, 26 }, FR = { 30, 0, -26 }, T = { -34, 0, 0 }, N = { 26, 0, 0 }, At = { 0, 0, -0.75 } })),
		Victory = swing(0.16, { p(pinch, WIDE, { UL = { 130, 0, -40 }, UR = { 130, 0, 40 }, T = { -6, 0, 6 } }), p(pinch, WIDE, { UL = { 130, 0, -20 }, UR = { 130, 0, 20 }, FL = { 40, 0, 40 }, FR = { 40, 0, -40 }, T = { -6, 0, 0 } }) }),
	}
end

do -- On the starting blocks, running on the spot. "I only stop by hitting things."
	local run = p(KNEE_R, { TR = { 62, 0, 5 }, SR = { -80, 0, 0 }, UL = { 50, 0, -8 }, FL = { 90, 0, 0 }, UR = { -34, 0, 8 }, FR = { 90, 0, 0 }, T = { -14, -8, 0 }, N = { 10, 8, 0 }, At = { 0, 0.1, 0 } })
	local blocks = p({ TL = { 96, 0, -8 }, SL = { -96, 0, 0 }, TR = { 20, 0, 8 }, SR = { -70, 0, 0 } }, { UL = { 78, 0, -12 }, UR = { 78, 0, 12 }, FL = { 4, 0, 0 }, FR = { 4, 0, 0 }, T = { -60, 0, 0 }, N = { 46, 0, 0 } })
	local launch = p({ TL = { -26, 0, -6 }, SL = { -14, 0, 0 }, TR = { 60, 0, 6 }, SR = { -80, 0, 0 } }, { UR = { 96, 0, 0 }, FR = { 0, 0, 0 }, UL = { -40, 0, -14 }, FL = { 30, 0, 0 }, T = { -36, 14, 0 }, N = { 30, -10, 0 }, At = { 0, 0.3, -0.9 } })
	MOVES.Comet = {
		Idle = swing(0.17, { run, p(EASY, { UL = { 8, 0, -8 }, FL = { 90, 0, 0 }, UR = { 8, 0, 8 }, FR = { 90, 0, 0 }, T = { -14, 0, 0 }, N = { 10, 0, 0 } }) }),
		Taunt = act({ { 0, run }, { 0.25, blocks }, { 0.55, p(blocks, { TL = { 70, 0, -8 }, SL = { -60, 0, 0 }, T = { -64, 0, 0 } }) }, { 0.7, p(launch, { At = { 0, 0.3, -0.5 } }) }, { 1, p(WIDE, { UL = { 20, 0, -60 }, UR = { 20, 0, 60 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 14, 0, 0 } }) }, { 1.25, run } }),
		Heavy = hit(p(blocks, { At = { 0, 0, 0.5 } }), launch),
		Victory = swing(0.17, { p(run, { UL = { 160, 0, -10 }, FL = { 14, 0, 0 }, UR = { 160, 0, 10 }, FR = { 14, 0, 0 }, T = { 4, -10, 0 } }), p(EASY, UP, { T = { 4, 0, 0 } }) }),
	}
end

do -- An eclipse: the arms close over the light, and it goes out. "Your light is late. I ate it."
	local dusk = p(HANG, { UL = { 30, 0, -96 }, UR = { 30, 0, 96 }, FL = { 24, 0, 0 }, FR = { 24, 0, 0 }, T = { 6, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0.7, 0 } })
	local dark = p(HANG, { UL = { 86, 0, 24 }, UR = { 94, 0, -24 }, FL = { 80, 0, 26 }, FR = { 80, 0, -26 }, T = { -16, 0, 0 }, N = { -18, 0, 0 }, At = { 0, 0.6, 0 } })
	local eat = p(HANG, { UR = { 80, 0, 0 }, FR = { 10, 0, 0 }, UL = { 0, 0, -40 }, FL = { 40, 0, 0 }, T = { -6, 14, 0 }, N = { 6, -10, 0 } })
	MOVES.BlackSun = {
		Idle = loop(1.3, { dusk, dark, p(dark, { N = { 4, 0, 0 }, For = 0.6 }) }),
		Taunt = act({ { 0, p(dusk, up(0)) }, { 0.28, eat }, { 0.5, p(eat, { FR = { 60, 0, 0 } }) }, { 0.7, p(eat, { UR = { 80, 0, -20 }, FR = { 120, 0, 0 }, N = { -8, -10, 0 } }) }, { 1.05, p(dusk, up(0.1), { T = { 14, 0, 0 }, N = { 26, 0, 0 } }) }, { 1.4, p(dusk, up(0)) } }),
		Heavy = hit(p(HANG, { UL = { 160, 0, -20 }, UR = { 160, 0, 20 }, FL = { 40, 0, 0 }, FR = { 40, 0, 0 }, T = { 16, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 0.4, 0.2 } }), p(HANG, { UL = { 64, 0, 14 }, UR = { 64, 0, -14 }, FL = { 6, 0, 0 }, FR = { 6, 0, 0 }, T = { -34, 0, 0 }, N = { 24, 0, 0 }, At = { 0, -0.1, -0.7 } })),
		Victory = loop(1, { p(dark, up(1)), p(dusk, up(1.5), { UL = { 20, 0, -120 }, UR = { 20, 0, 120 }, N = { 22, 0, 0 } }), p(dusk, up(1.7), { UL = { 20, 0, -130 }, UR = { 20, 0, 130 }, N = { 28, 0, 0 } }) }),
	}
end

---------------------------------------------------------------- The Pantheon

do -- Spear at her side, sword to the sky. "I choose who gets back up."
	local post = p(TALL, { UR = { 56, 0, 34 }, FR = { 74, 0, 0 }, UL = { 30, 0, 10 }, FL = { 90, 0, 10 }, T = { 6, -8, 0 }, N = { 6, 8, 0 } })
	local sky = p(STEP_R, { UR = { 170, 0, 10 }, FR = { 4, 0, 0 }, UL = { 30, 0, 10 }, FL = { 90, 0, 10 }, T = { 10, 0, 0 }, N = { 22, 0, 0 } })
	local choose = p(STEP_R, { UR = { 90, 0, 2 }, FR = { 2, 0, 0 }, UL = { 30, 0, 10 }, FL = { 90, 0, 10 }, T = { -6, 18, 0 }, N = { 2, -14, 0 } })
	MOVES.Valkyrie = {
		Idle = loop(1.1, { post, p(post, { T = { 9, -8, 0 }, N = { 8, -14, 0 } }), p(post, { UR = { 62, 0, 34 }, T = { 6, 0, 0 }, N = { 4, 0, 0 } }) }),
		Taunt = act({ { 0, post }, { 0.3, sky }, { 0.62, sky }, { 0.8, choose }, { 1.15, choose }, { 1.4, post } }),
		Heavy = hit(p(EASY, { UR = { 20, 0, 40 }, FR = { 100, 0, 0 }, UL = { 80, 0, 0 }, FL = { 20, 0, 0 }, H = { 0, -20, 0 }, T = { 6, -40, 0 }, N = { 0, 50, 0 } }), p(STEP_L, { UR = { 96, 0, 0 }, FR = { 0, 0, 0 }, UL = { -30, 0, -40 }, FL = { 40, 0, 0 }, H = { 0, 14, 0 }, T = { -18, 30, 0 }, N = { 12, -40, 0 }, At = { 0, 0.15, -0.85 } })),
		Victory = loop(0.8, { p(sky, { For = 1 }), p(KNEEL, { UR = { 70, 0, 0 }, FR = { 60, 0, 0 }, UL = { 40, 0, 0 }, FL = { 60, 0, 0 }, T = { -10, 0, 0 }, N = { -24, 0, 0 }, At = { 0, 0.16, 0 }, For = 1.1 }), p(TALL, OPEN, { T = { 8, 0, 0 }, N = { 16, 0, 0 } }) }),
	}
end

do -- The hands of a clock, one tick at a time. "We've done this before. You lost."
	local function clock(long: number, short: number): Pose
		return p(TALL, { UR = { 0, 0, long }, FR = { 0, 0, 0 }, UL = { 0, 0, -short }, FL = { 0, 0, 0 }, T = { 2, 0, 0 }, N = { 2, 0, 0 } })
	end
	local function tick(poses: { Pose }): { Pose } -- moves in 0.09 s, then stands
		local out = {}
		for _, pose in poses do
			table.insert(out, p(pose, { For = 0.41 }))
			table.insert(out, p(pose, { For = 0.09 }))
		end
		return out
	end
	local shake = p(TALL, { UR = { 76, 0, 10 }, FR = { 70, 0, -16 }, UL = { -36, 0, -14 }, FL = { 24, 0, 40 }, T = { 2, 6, 0 }, N = { -4, 14, 0 } })
	MOVES.Chronos = {
		Idle = loop(0.5, tick({ clock(150, 30), clock(120, 30), clock(90, 45), clock(60, 45), clock(90, 60), clock(120, 45) })),
		Taunt = act({ { 0, clock(60, 30) }, { 0.22, shake }, { 0.38, p(shake, { FR = { 70, 0, 20 }, N = { -4, -14, 0 } }) }, { 0.54, shake }, { 0.7, p(shake, { FR = { 70, 0, 20 }, N = { -4, -14, 0 } }) }, { 0.95, p(TALL, FOLDED, { N = { -8, 0, 0 } }) }, { 1.3, clock(60, 30) } }),
		Heavy = act({ { 0, GUARD }, { 0.1, p(clock(60, 30), EASY) }, { 0.18, p(clock(120, 30), EASY) }, { 0.26, p(clock(170, 30), EASY, { T = { 10, -16, 0 } }) }, { 0.4, p(STEP_L, { UR = { 70, 0, -6 }, FR = { 0, 0, 0 }, UL = { -20, 0, -30 }, T = { -26, 26, 0 }, N = { 18, -16, 0 }, At = { 0, 0, -0.65 } }) }, { 0.56, p(STEP_L, { UR = { 64, 0, -8 }, FR = { 0, 0, 0 }, UL = { -20, 0, -30 }, T = { -30, 28, 0 }, N = { 20, -16, 0 }, At = { 0, 0, -0.65 } }) }, { 0.8, GUARD } }),
		Victory = loop(0.5, tick({ clock(170, 170), clock(140, 170), clock(110, 150), clock(80, 150), clock(110, 150), clock(140, 170) })),
	}
end

do -- Strains against chains, and they give. "I stole fire once. Come take it."
	local bound = p(LOW, { UL = { -24, 0, -30 }, UR = { -24, 0, 30 }, FL = { 30, 0, 30 }, FR = { 30, 0, -30 }, T = { -24, 6, 0 }, N = { 8, 0, 0 } })
	local strain = p(WIDE, { UL = { 10, 0, -40 }, UR = { 10, 0, 40 }, FL = { 96, 0, 10 }, FR = { 96, 0, -10 }, T = { -20, 0, 0 }, N = { -8, 0, 0 } })
	local free = p(WIDE, { UL = { 0, 0, -104 }, UR = { 0, 0, 104 }, FL = { 30, 0, -20 }, FR = { 30, 0, 20 }, T = { 16, 0, 0 }, N = { 30, 0, 0 } })
	local torch = p(WIDE, { UR = { 160, 0, 14 }, FR = { 24, 0, 0 }, UL = { 10, 0, -30 }, FL = { 70, 0, 0 }, T = { 6, 8, 0 }, N = { 26, -10, 0 } })
	MOVES.Prometheus = {
		Idle = loop(0.6, { bound, p(bound, { T = { -14, -6, 0 }, UL = { -10, 0, -44 }, UR = { -10, 0, 44 }, N = { 16, 0, 0 } }), p(bound, { T = { -28, 0, 0 }, N = { 0, 14, 0 } }), p(bound, { T = { -12, 8, 0 }, UL = { -14, 0, -48 }, UR = { -14, 0, 48 }, N = { 18, 0, 0 } }) }),
		Taunt = act({ { 0, bound }, { 0.2, strain }, { 0.3, p(strain, { T = { -20, 5, 0 } }) }, { 0.4, p(strain, { T = { -20, -5, 0 } }) }, { 0.5, strain }, { 0.62, free }, { 0.9, free }, { 1.1, torch }, { 1.45, bound } }),
		Heavy = hit(p(LOW, { UL = { -40, 0, -60 }, UR = { -40, 0, 60 }, FL = { 50, 0, 0 }, FR = { 50, 0, 0 }, T = { 12, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0, 0.3 } }), p(STEP_R, { UL = { 90, 0, -4 }, UR = { 90, 0, 4 }, FL = { 4, 0, 0 }, FR = { 4, 0, 0 }, T = { -26, 0, 0 }, N = { 18, 0, 0 }, At = { 0, 0, -0.75 } })),
		Victory = loop(0.5, { p(torch, { For = 0.9 }), p(torch, { UR = { 168, 0, 4 }, T = { 8, 12, 0 } }), p(free, { For = 0.7 }), p(free, { T = { 20, 0, 0 }, N = { 36, 0, 0 } }) }),
	}
end

do -- Hushes you. Then nothing. "Shh. It's nearly quiet."
	local quiet = p(HANG, LIMP, { UL = { 14, 0, -20 }, UR = { 14, 0, 20 }, FL = { 24, 0, 0 }, FR = { 24, 0, 0 }, T = { -8, 0, 0 }, N = { -20, 0, 0 }, At = { 0, 0.65, 0 } })
	local shh = p(HANG, { UR = { 86, 0, -20 }, FR = { 118, 0, -6 }, UL = { 14, 0, -20 }, FL = { 24, 0, 0 }, T = { -6, 6, 0 }, N = { -2, 0, 10 } })
	local close = p(HANG, { UR = { 86, 0, 16 }, FR = { 14, 0, 0 }, UL = { 14, 0, -20 }, FL = { 24, 0, 0 }, T = { -8, 14, 0 }, N = { -6, -6, 0 } })
	MOVES.Oblivion = {
		Idle = loop(1.6, { quiet, p(quiet, { N = { -14, 0, 12 }, T = { -4, 0, 0 }, UL = { 10, 0, -28 }, UR = { 10, 0, 28 }, At = { 0, 0.9, 0 } }), p(quiet, { N = { 6, 0, 0 }, For = 0.9 }) }),
		Taunt = act({ { 0, p(quiet, up(0)) }, { 0.35, shh }, { 0.8, p(shh, { N = { -4, 0, -8 } }) }, { 1.4, p(quiet, up(0)) } }),
		Heavy = hit(p(HANG, { UL = { 40, 0, -80 }, UR = { 40, 0, 80 }, FL = { 60, 0, 0 }, FR = { 60, 0, 0 }, T = { 10, 0, 0 }, N = { -10, 0, 0 }, At = { 0, 0.3, 0.3 } }), p(HANG, { UL = { 86, 0, 30 }, UR = { 86, 0, -30 }, FL = { 24, 0, 0 }, FR = { 24, 0, 0 }, T = { -26, 0, 0 }, N = { 6, 0, 0 }, At = { 0, 0, -0.75 } })),
		Victory = loop(0.9, { p(close, up(0.9)), p(close, up(1), { FR = { 90, 0, 0 } }), p(quiet, up(1.2), { For = 1.2 }), p(HANG, OPEN, { UL = { 0, 0, -120 }, UR = { 0, 0, 120 }, T = { 10, 0, 0 }, N = { -10, 0, 0 }, At = { 0, 1.5, 0 } }) }),
	}
end

do -- The first of them all, wings wide, in no hurry. "I am the first. You will be the last."
	local serene = p(HANG, { UL = { 24, 0, -48 }, UR = { 24, 0, 48 }, FL = { 30, 0, -20 }, FR = { 30, 0, 20 }, T = { 8, 0, 0 }, N = { 10, 0, 0 }, At = { 0, 0.7, 0 } })
	local first = p(HANG, { UR = { 172, 0, 4 }, FR = { 0, 0, 0 }, UL = { 24, 0, -48 }, FL = { 30, 0, -20 }, T = { 10, 0, 0 }, N = { 16, 0, 0 } })
	local last = p(HANG, { UR = { 90, 0, 0 }, FR = { 0, 0, 0 }, UL = { -20, 0, -40 }, FL = { 30, 0, 0 }, T = { 0, 18, 0 }, N = { 0, -14, 0 } })
	MOVES.IroncladZero = {
		Idle = loop(1.5, { serene, p(serene, { UL = { 24, 0, -62 }, UR = { 24, 0, 62 }, T = { 12, 0, 0 }, N = { 14, 0, 0 }, At = { 0, 0.95, 0 } }) }),
		Taunt = act({ { 0, p(serene, up(0)) }, { 0.3, first }, { 0.65, first }, { 0.85, last }, { 1.15, last }, { 1.45, p(serene, up(0)) } }),
		Heavy = hit(p(HANG, { UR = { 0, 0, 100 }, UL = { 0, 0, -100 }, FL = { 20, 0, 0 }, FR = { 20, 0, 0 }, T = { 14, -20, 0 }, N = { 6, 16, 0 }, At = { 0, 0.5, 0.3 } }), p(HANG, { UR = { 86, 0, -6 }, FR = { 0, 0, 0 }, UL = { -40, 0, -50 }, FL = { 10, 0, 0 }, TL = { -20, 0, -5 }, TR = { -30, 0, 5 }, T = { -22, 34, 0 }, N = { 14, -30, 0 }, At = { 0, 0.2, -0.9 } })),
		Victory = loop(1.2, { p(serene, up(1.2)), p(HANG, { UL = { 10, 0, -112 }, UR = { 10, 0, 112 }, FL = { 10, 0, -10 }, FR = { 10, 0, 10 }, T = { 12, 0, 0 }, N = { 22, 0, 0 }, At = { 0, 1.7, 0 } }), p(HANG, UP, { UL = { 150, 0, -40 }, UR = { 150, 0, 40 }, T = { 12, 0, 0 }, N = { 26, 0, 0 }, At = { 0, 1.9, 0 } }) }),
	}
end

---------------------------------------------------------------- Ready for the rig

CharacterAnimations.Moves = {} :: { [string]: { [string]: string } }
for id, moves in MOVES do
	local names = {}
	for move in moves do
		names[move] = id .. "_" .. move
	end
	CharacterAnimations.Moves[id] = names
end

function CharacterAnimations.Build(data: any): { [string]: any }
	local all = {}
	for id, moves in MOVES do
		for move, animation in moves do
			all[id .. "_" .. move] = animation
		end
	end
	local anims = Cosmetic.Compile(data, all)
	for name, anim in anims do
		-- In a fight: back to standing afterwards, and the walk may use the legs (not during a big hit).
		anim.Hold, anim.Cosmetic = false, false
		anim.FullBody = string.sub(name, -6) == "_Heavy"
	end
	return anims
end

return CharacterAnimations
