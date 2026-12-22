--!strict
--[[
	RobotGear
	Owner: Person 2 (Combat). Client-side looks only.

	Things a robot wears on top of its parts: horns, wings, hats, capes. Campaign characters
	(Shared.Combat.Characters) are built out of these, each in its own colours.

	One line per piece:   joint shape  width height depth  x y z  tiltX tiltY tiltZ  role  [m] [o]
	  joint   H head, T torso, P hips, A upper arm, F forearm, G thigh, S shin; position is from its middle, in
	          rig units; the robot faces -Z. Arms and legs are written for the left (-X) and worn on both sides,
	          or on one side with a trailing l or r (Fl, Ar).
	  shape   b block, w wedge, o ball, v upright cylinder, x cylinder across, z cylinder front to back
	  role    a accent, t second colour, d dark, w bone, g glow, c cloth in accent, k cloth in second colour
	  m       also mirrored to the other side (head, torso, hips)
	  o       circles its body part all the time (halos, orbs)
]]

local RobotGear = {}

export type Piece = { Joint: string, Shape: string, Size: Vector3, Offset: CFrame, Role: string, Orbit: boolean }

local KITS: { [string]: string } = {
	-- Heads
	BullHorns = [[
H x .5 .28 .28 -.75 .34 0 0 0 -17 w m
H x .5 .2 .2 -1.12 .62 -.06 0 0 -62 w m
H x .12 .32 .32 -.6 .3 0 0 0 -17 t m]],
	DemonHorns = [[
H b .2 .5 .2 -.36 .7 .02 0 0 14 a m
H b .14 .46 .14 -.42 1.1 .1 22 0 -8 a m
H b .08 .3 .08 -.36 1.42 .26 34 0 -20 g m]],
	Antlers = [[
H b .12 .8 .12 -.42 .85 0 0 0 28 w m
H b .1 .55 .1 -.78 1.35 0 0 0 -6 w m
H b .1 .42 .1 -.82 1 -.14 -36 0 40 w m
H b .08 .34 .08 -.98 1.42 -.06 -10 0 44 w m]],
	Mohawk = [[
H b .16 .42 .3 0 .72 -.34 -24 0 0 a
H b .16 .58 .3 0 .84 -.06 -6 0 0 a
H b .16 .52 .3 0 .78 .24 16 0 0 a
H b .16 .38 .3 0 .58 .5 40 0 0 a]],
	Crown = [[
H v 1.24 .22 1.24 0 .58 0 0 0 0 a
H b .2 .46 .1 0 .86 -.56 0 0 0 a
H b .18 .36 .1 -.42 .82 -.38 0 48 0 a m
H b .18 .36 .1 -.42 .82 .38 0 -48 0 a m
H b .18 .4 .1 0 .84 .56 0 0 0 a
H o .16 .16 .16 0 1.12 -.56 0 0 0 g
H o .13 .13 .13 -.42 1.04 -.38 0 0 0 g m]],
	Halo = [[
H b .5 .08 .12 0 1.15 -.72 0 0 0 g o
H b .5 .08 .12 -.51 1.15 -.51 0 45 0 g o
H b .5 .08 .12 -.72 1.15 0 0 90 0 g o
H b .5 .08 .12 -.51 1.15 .51 0 -45 0 g o
H b .5 .08 .12 0 1.15 .72 0 0 0 g o
H b .5 .08 .12 .51 1.15 .51 0 45 0 g o
H b .5 .08 .12 .72 1.15 0 0 90 0 g o
H b .5 .08 .12 .51 1.15 -.51 0 -45 0 g o]],
	StrawHat = [[
H v 2.5 .1 2.5 0 .5 0 0 0 0 c
H v 1.9 .16 1.9 0 .62 0 0 0 0 c
H v 1.3 .18 1.3 0 .78 0 0 0 0 c
H v .7 .18 .7 0 .94 0 0 0 0 c
H v 1.36 .06 1.36 0 .68 0 0 0 0 k]],
	TopHat = [[
H v 1.7 .1 1.7 0 .56 0 0 0 0 d
H v 1.1 .95 1.1 0 1.06 0 0 0 0 d
H v 1.14 .2 1.14 0 .72 0 0 0 0 a
H b .3 .3 .06 .3 .72 -.56 0 -28 0 g]],
	JesterHat = [[
H b .5 .34 1 -.4 .62 0 0 0 26 a
H b .5 .34 1 .4 .62 0 0 0 -26 t
H b .55 .24 .4 -.86 .68 0 0 0 -20 a
H b .55 .24 .4 .86 .68 0 0 0 20 t
H o .26 .26 .26 -1.18 .5 0 0 0 0 g m
H b .3 .6 .3 0 .95 .2 28 0 0 t
H o .26 .26 .26 0 1.24 .42 0 0 0 g]],
	Hood = [[
H b 1.5 .2 1.3 0 .7 .1 -8 0 0 c
H b .2 1.2 1.3 -.74 .12 .1 0 0 -6 c m
H b 1.5 1.3 .2 0 .1 .74 -8 0 0 c
H w .9 .4 .5 0 .88 .3 0 0 0 c
T b 2 .3 1.4 0 1.02 .1 0 0 0 c]],
	HardHat = [[
H v 1.36 .3 1.36 0 .56 0 0 0 0 a
H v 1 .2 1 0 .78 0 0 0 0 a
H b 1.1 .08 .5 0 .46 -.74 0 0 0 a
H b .2 .16 1.3 0 .84 0 0 0 0 t
H z .3 .3 .16 0 .66 -.66 0 0 0 g]],
	Beret = [[
H v 1.5 .22 1.5 -.16 .62 0 0 0 10 c
H v 1.16 .14 1.16 0 .48 0 0 0 0 k
H o .16 .16 .16 -.18 .78 0 0 0 0 k
H b .22 .22 .06 .3 .52 -.58 0 0 45 g]],
	Kabuto = [[
H v 1.36 .3 1.36 0 .56 0 0 0 0 a
H v 1 .24 1 0 .78 0 0 0 0 a
H b .14 .8 .08 -.42 1 -.6 0 0 34 g m
H b .14 .6 .08 -.7 1.42 -.6 0 0 4 g m
H b .5 .5 .14 -.82 .3 .2 0 34 18 a m
H b 1.4 .5 .14 0 .06 .76 -16 0 0 a
H o .26 .26 .26 0 .74 -.64 0 0 0 t]],
	WingedHelm = [[
H v 1.3 .24 1.3 0 .54 0 0 0 0 a
H b .1 .5 .34 -.7 .62 .1 -18 0 14 w m
H b .1 .72 .28 -.82 .92 .34 -30 0 20 w m
H b .1 .6 .22 -.86 .98 .64 -44 0 24 w m
H b .18 .5 .12 0 .74 -.62 0 0 0 g]],
	CatEars = [[
H w .36 .46 .2 -.36 .72 0 0 0 10 a m
H w .2 .28 .1 -.36 .68 -.1 0 0 10 g m]],
	WolfHead = [[
H w .34 .62 .24 -.38 .8 .08 0 0 8 a m
H b .62 .34 .62 0 -.12 -.78 0 0 0 a
H b .5 .16 .56 0 -.4 -.72 10 0 0 d
H o .2 .2 .2 0 .02 -1.12 0 0 0 d
H b .07 .2 .07 -.2 -.32 -1.02 0 0 0 w m
H b .3 .4 .5 -.62 -.06 .1 0 -14 16 a m]],
	BearEars = [[
H z .46 .46 .2 -.44 .66 .04 0 0 0 a m
H z .26 .26 .06 -.44 .66 -.1 0 0 0 t m
H o .56 .56 .56 0 -.14 -.62 0 0 0 t
H o .2 .2 .2 0 -.02 -.92 0 0 0 d]],
	BugFace = [[
H o .56 .56 .56 -.42 .26 -.36 0 0 0 g m
H b .05 .95 .05 -.26 .96 -.3 -34 0 16 a m
H b .05 .6 .05 -.44 1.4 -.78 -72 0 20 a m
H b .1 .4 .12 -.2 -.44 -.62 -30 0 -20 a m]],
	Beak = [[
H b .5 .22 .5 0 .08 -.74 8 0 0 t
H b .3 .2 .5 0 .02 -1.14 16 0 0 t
H b .14 .16 .26 0 -.1 -1.44 34 0 0 t
H b .1 .5 .2 0 .74 .1 -30 0 0 a
H b .1 .4 .2 -.18 .7 .26 -44 0 12 a m]],
	RexJaw = [[
H b .92 .4 1.05 0 .12 -.86 4 0 0 a
H b .8 .2 .95 0 -.42 -.76 16 0 0 a
H b .09 .22 .09 -.36 -.14 -1.28 0 0 0 w m
H b .09 .22 .09 -.36 -.14 -1 0 0 0 w m
H b .09 .22 .09 -.12 -.14 -1.34 0 0 0 w m
H b .24 .2 .4 -.34 .42 -.4 -14 0 0 a m
H o .18 .18 .18 -.42 .3 -.6 0 0 0 g m]],
	Dome = [[
H o 1.95 1.95 1.95 0 .1 0 0 0 0 l
H v 1.5 .2 1.5 0 -.62 0 0 0 0 w
H z .3 .3 .3 -.92 .1 0 0 90 0 a m
H b .05 .5 .05 .9 .5 0 0 0 0 a
H o .14 .14 .14 .9 .8 0 0 0 0 g]],
	Turban = [[
H v 1.4 .3 1.4 0 .52 0 0 0 0 c
H v 1.24 .26 1.24 0 .74 0 0 0 6 c
H v .9 .24 .9 0 .92 0 0 0 -6 c
H o .3 .3 .3 0 .66 -.7 0 0 0 g
H b .1 .8 .2 0 1.14 -.56 10 0 0 k]],
	Moustache = [[
H b .44 .14 .12 -.24 -.18 -.6 0 0 -12 d m
H b .3 .12 .12 -.54 -.08 -.6 0 0 -48 d m]],
	Whiskers = [[
H b .06 .06 .9 -.4 -.2 -.86 20 26 0 g m
H b .06 .5 .06 -.62 -.5 -1.2 14 0 8 g m
H b .3 .6 .12 0 -.72 -.46 12 0 0 w]],
	Eyepatch = [[
H b .42 .34 .08 -.26 .12 -.62 0 0 0 d
H b 1.24 .08 1.14 0 .3 0 0 0 -14 d
H b .06 .5 .06 .3 .06 -.64 0 0 -12 g]],
	BigEye = [[
H z .8 .8 .24 0 .08 -.6 0 0 0 d
H z .56 .56 .12 0 .08 -.74 0 0 0 g
H z .22 .22 .06 0 .08 -.82 0 0 0 d]],
	Bandana = [[
H b 1.24 .2 1.16 0 .32 0 0 0 0 c
H b .16 .7 .06 -.12 .02 .72 24 0 12 c
H b .16 .55 .06 .14 .1 .74 34 0 -14 c]],
	SkullMask = [[
H b 1.02 .62 .1 0 .24 -.6 0 0 0 w
H b .62 .3 .1 0 -.24 -.6 0 0 0 w
H z .3 .3 .06 -.24 .2 -.67 0 0 0 g m
H b .05 .2 .04 -.12 -.26 -.66 0 0 0 d m]],
	GasMask = [[
H z .36 .36 .3 -.3 -.24 -.62 0 -20 0 d m
H z .22 .22 .06 -.36 -.24 -.8 0 -20 0 g m
H b .3 .3 .3 0 -.12 -.62 0 0 0 a]],
	Fin = [[
H b .14 .5 .7 0 .68 .1 -28 0 0 a
H b .12 .36 .4 0 .84 .4 -40 0 0 a
T b .16 .9 .7 0 .3 1.2 -30 0 0 a
A b .08 .6 .5 -.5 .1 .24 -24 0 10 a]],
	HammerHead = [[
H b 2.3 .3 .5 0 .3 -.2 0 0 0 a
H o .32 .32 .32 -1.12 .3 -.2 0 0 0 g m
T b .16 .9 .7 0 .3 1.2 -30 0 0 a]],
	FlameCrown = [[
H b .24 .6 .24 0 .84 0 0 45 0 g
H b .18 .5 .18 -.32 .74 0 0 20 14 g m
H b .16 .44 .16 0 .72 .34 26 0 0 g
H b .14 .4 .14 0 .7 -.34 -20 0 0 a]],
	Sunburst = [[
H b .1 .7 .08 0 1.05 .42 0 0 0 g
H b .1 .6 .08 -.48 .92 .42 0 0 32 g m
H b .1 .6 .08 -.84 .5 .42 0 0 62 g m
H b .1 .5 .08 -.95 0 .42 0 0 92 g m
H z 1.5 1.5 .08 0 .1 .46 0 0 0 a]],

	-- Backs
	FeatherWings = [[
T b .3 .3 .5 -.5 .5 1.05 0 0 0 d m
T b .14 1.7 .4 -1.25 1.15 1.2 0 0 52 a m
T b .12 1.5 .38 -1.6 .65 1.24 0 0 80 a m
T b .12 1.2 .36 -1.45 .2 1.26 0 0 104 t m
T b .1 .9 .3 -1.2 -.14 1.28 0 0 124 t m]],
	BladeWings = [[
T b .3 .4 .4 -.4 .6 1.05 0 0 0 d m
T b .1 2 .3 -1.05 1.5 1.15 0 0 30 a m
T b .06 1.9 .12 -1.14 1.5 1.02 0 0 30 g m
T b .1 1.5 .28 -1.4 .85 1.15 0 0 62 a m
T b .1 1.2 .26 -1.25 .2 1.15 0 0 96 a m]],
	BatWings = [[
T b .12 1.5 .12 -.95 1.05 1.12 0 0 42 d m
T b .12 1.3 .12 -1.95 1.1 1.12 0 0 108 d m
T b 1 .9 .05 -1.1 .7 1.14 0 0 -20 c m
T b .8 .6 .05 -1.8 .66 1.14 0 0 -34 c m]],
	JetPack = [[
T v .55 1.3 .55 -.38 .15 1.1 0 0 0 w m
T o .54 .54 .54 -.38 .8 1.1 0 0 0 a m
T v .4 .22 .4 -.38 -.6 1.1 0 0 0 d m
T v .3 .4 .3 -.38 -.86 1.1 0 0 0 g m]],
	Cape = [[
T b 2.4 .16 .4 0 .98 .8 0 0 0 a
T b 2.3 1.1 .1 0 .4 1.18 -8 0 0 c
T b 2.5 1.1 .1 0 -.62 1.4 -14 0 0 c
T b 2.7 1 .1 0 -1.58 1.7 -20 0 0 c]],
	RaggedCape = [[
T b 2 1 .08 0 .45 1.12 -8 0 0 c
T b .55 1.5 .08 -.8 -.8 1.36 -12 0 6 c m
T b .5 1.1 .08 0 -.6 1.34 -14 0 0 c
T b .5 .8 .08 -.3 -1.3 1.5 -18 0 -8 k]],
	BackSpikes = [[
T b .24 .9 .24 0 .85 1.1 40 0 0 a
T b .22 .8 .22 0 .25 1.2 58 0 0 a
T b .2 .7 .2 0 -.35 1.16 76 0 0 a
T b .18 .7 .18 -.55 .7 1.05 44 0 26 a m
T b .16 .6 .16 -.5 0 1.12 66 0 24 a m]],
	Banners = [[
T v .1 2.6 .1 -.7 1.35 1.05 0 0 6 d m
T b .7 1.4 .05 -1.2 1.85 1.05 0 0 6 c m
T b .5 .16 .06 -1.2 1.85 1.02 0 0 6 g m]],
	GearBack = [[
T z 2.1 2.1 .2 0 .3 1.15 0 0 0 a
T z 1 1 .28 0 .3 1.18 0 0 0 d
T b .34 2.7 .18 0 .3 1.15 0 0 0 a
T b .34 2.7 .18 0 .3 1.15 0 0 45 a
T b .34 2.7 .18 0 .3 1.15 0 0 90 a
T b .34 2.7 .18 0 .3 1.15 0 0 -45 a
T z .5 .5 .34 0 .3 1.18 0 0 0 g]],
	ClockBack = [[
T z 3 3 .16 0 .55 1.2 0 0 0 a
T z 2.6 2.6 .2 0 .55 1.2 0 0 0 w
T b .12 1.1 .08 0 1 1.06 0 0 0 d
T b .12 .8 .08 .3 .7 1.06 0 0 -62 d
T b .16 .24 .1 0 1.66 1.08 0 0 0 g
T b .24 .16 .1 -1.12 .55 1.08 0 0 0 g m]],
	Tanks = [[
T v .6 1.5 .6 -.42 .1 1.12 0 0 0 a m
T o .6 .6 .6 -.42 .85 1.12 0 0 0 a m
T v .64 .16 .64 -.42 .1 1.12 0 0 0 g m
T b .7 .2 .3 0 .4 1.1 0 0 0 d]],
	Smokestacks = [[
T v .34 1.6 .34 -.55 1.1 1.05 0 0 0 d m
T v .46 .24 .46 -.55 1.9 1.05 0 0 0 a m
T v .26 .1 .26 -.55 2.04 1.05 0 0 0 g m]],
	Strings = [[
H v .05 3 .05 0 2 0 0 0 0 w
F v .05 3.4 .05 0 2 .3 0 0 0 w
T b 2.6 .12 .12 0 3.8 0 0 24 0 t
T b 2.6 .12 .12 0 3.8 0 0 -66 0 t]],
	Totems = [[
T v .9 .3 .9 -.95 1.15 .3 0 0 0 a m
T b .5 .7 .5 0 1.3 .95 0 0 0 t
T b .3 .1 .06 0 1.36 .68 0 0 0 g]],
	HydraHeads = [[
T b .34 1.1 .34 -.75 1.35 .55 -8 0 30 a m
T b .3 .8 .3 -1.18 2.1 .4 -20 0 12 a m
T b .5 .42 .8 -1.26 2.55 .05 0 -8 0 a m
T b .4 .12 .7 -1.26 2.26 0 14 -8 0 d m
T o .16 .16 .16 -1.46 2.64 -.26 0 0 0 g m
T o .16 .16 .16 -1.08 2.64 -.3 0 0 0 g m]],
	Scythe = [[
T v .12 3.8 .12 .3 .5 1.2 0 0 -34 d
T b .12 .4 1.2 -1 2.3 1.2 0 90 -10 a
T b .1 .26 .9 -1.75 2.05 1.2 0 90 -34 g]],
	Magnet = [[
T b .5 1.2 .5 -.9 1.5 .95 0 0 0 a m
T b 2.3 .5 .5 0 .85 .95 0 0 0 a
T b .52 .4 .52 -.9 2.25 .95 0 0 0 w m]],
	Comet = [[
T o 1 1 1 0 .4 1.1 0 0 0 g
T b .5 .5 1.1 -.3 .75 1.7 24 0 0 a m
T b .3 .3 1.1 0 1 2.4 28 0 0 g
T b .2 .2 .8 -.34 1.2 2.6 32 0 0 a m]],

	-- Shoulders and arms
	ShoulderSpikes = [[
A b .2 .7 .2 -.35 .85 0 0 0 26 a
A b .16 .5 .16 -.6 .5 0 0 0 58 a
A b .16 .5 .16 -.2 .8 .34 34 0 10 a]],
	Pauldrons = [[
A o 1.35 1.35 1.35 -.12 .5 0 0 0 0 a
A v 1.4 .14 1.4 -.12 .28 0 0 0 8 t
A o .3 .3 .3 -.7 .6 0 0 0 0 g]],
	Cannons = [[
A b .5 .5 .8 -.1 1 .1 0 0 0 d
A z .42 .42 1.5 -.1 1.05 -.4 0 0 0 a
A z .5 .5 .2 -.1 1.05 -1.1 0 0 0 t
A z .28 .28 .06 -.1 1.05 -1.22 0 0 0 g]],
	Crystals = [[
A b .3 1 .3 -.2 1 0 0 45 14 g
A b .22 .7 .22 -.52 .8 .14 14 30 34 g
A b .2 .6 .2 .1 .86 .24 24 20 -10 a]],
	Lanterns = [[
A b .08 .08 .9 -.3 .75 -.4 0 0 0 d
A v .5 .6 .5 -.3 .35 -.8 0 0 0 g
A v .56 .1 .56 -.3 .68 -.8 0 0 0 a
A v .56 .1 .56 -.3 .04 -.8 0 0 0 a]],
	Snowcaps = [[
A o 1.2 1.2 1.2 -.1 .44 0 0 0 0 w
H o 1 1 1 0 .4 .1 0 0 0 w
A b .12 .5 .12 -.55 -.05 0 0 0 0 g]],
	BigFists = [[
F b 1.3 .8 1.3 0 -.55 0 0 0 0 a
F b 1.36 .16 1.36 0 -.2 0 0 0 0 t
F b .26 .3 .16 -.4 -.66 -.7 0 0 0 g
F b .26 .3 .16 0 -.66 -.7 0 0 0 g
F b .26 .3 .16 .4 -.66 -.7 0 0 0 g]],
	Claws = [[
F b .1 .8 .16 -.28 -.95 -.24 -10 0 0 w
F b .1 .9 .16 0 -1 -.28 -12 0 0 w
F b .1 .8 .16 .28 -.95 -.24 -10 0 0 w]],
	ArmBlades = [[
F b .1 1.7 .5 -.5 .2 .4 14 0 0 a
F b .06 1.7 .1 -.5 .2 .68 14 0 0 g
F b .1 .7 .3 -.5 1.2 .7 30 0 0 a]],
	Saws = [[
F x .1 1.3 1.3 -.62 -.1 0 0 0 0 w
F b .08 1.5 .3 -.62 -.1 0 0 0 0 w
F b .08 1.5 .3 -.62 -.1 0 60 0 0 w
F b .08 1.5 .3 -.62 -.1 0 120 0 0 w
F x .2 .4 .4 -.62 -.1 0 0 0 0 g]],
	Drills = [[
F v 1 .4 1 0 -.6 0 0 0 0 a
F v .74 .36 .74 0 -.95 0 0 0 0 w
F v .5 .34 .5 0 -1.26 0 0 0 0 w
F v .24 .34 .24 0 -1.56 0 0 0 0 g]],
	Shield = [[
Fl b .16 2.1 1.6 -.68 0 0 0 0 0 a
Fl b .2 1.7 .2 -.7 0 0 0 0 0 t
Fl b .2 .2 1.3 -.7 .1 0 0 0 0 t
Fl x .3 .5 .5 -.72 .1 0 0 0 0 g]],
	Fans = [[
F b .06 1 .3 -.5 .1 .5 30 0 0 c
F b .06 1.1 .3 -.5 .2 .3 4 0 0 k
F b .06 1 .3 -.5 .1 .06 -22 0 0 c]],
	Barbell = [[
T x 3.6 .16 .16 0 1.2 .75 0 0 0 w
T x .3 1.3 1.3 -1.75 1.2 .75 0 0 0 d m
T x .2 .9 .9 -1.98 1.2 .75 0 0 0 a m]],
	Pincers = [[
F b .24 .9 .4 -.32 -.95 0 0 0 -12 a
F b .24 .9 .4 .32 -.95 0 0 0 12 a
F b .14 .4 .3 -.2 -1.4 0 0 0 24 w
F b .14 .4 .3 .2 -1.4 0 0 0 -24 w]],
	Bracers = [[
F v 1.1 .5 1.1 0 .1 0 0 0 0 a
F v 1.16 .1 1.16 0 .36 0 0 0 0 g
F v 1.16 .1 1.16 0 -.16 0 0 0 0 g]],

	-- Chests, hips, legs
	Belt = [[
P b 2.1 .34 1.24 0 .12 0 0 0 0 a
P z .8 .8 .2 0 .14 -.64 0 0 0 t
P z .44 .44 .26 0 .14 -.66 0 0 0 g]],
	Skirt = [[
P b .8 .9 .1 -.44 -.52 -.62 14 0 0 a m
P b .1 .9 .9 -1.05 -.5 0 0 0 16 a m
P b 1.6 .9 .1 0 -.52 .62 -14 0 0 a
P b 2.06 .16 1.2 0 .06 0 0 0 0 t]],
	Loincloth = [[
P b .7 1.5 .08 0 -.8 -.62 6 0 0 c
P b .7 1.5 .08 0 -.8 .62 -6 0 0 c
P b 2.06 .24 1.16 0 .1 0 0 0 0 k]],
	CoatTails = [[
P b .8 1.7 .08 -.5 -.8 .72 -14 0 6 c m
T b .5 1.6 .1 -.5 .1 -.98 0 0 0 c m
T b .3 .3 .1 0 .72 -1 0 0 45 g]],
	Tail = [[
P b .7 .6 .9 0 -.05 .85 -14 0 0 a
P b .54 .46 .9 0 -.3 1.55 -22 0 0 a
P b .38 .34 .9 0 -.6 2.25 -20 0 0 a
P b .22 .22 .8 0 -.76 2.95 -4 0 0 a]],
	FoxTail = [[
P b .3 .3 .8 0 .1 .85 30 0 0 a
P b .56 .56 .9 0 .6 1.4 46 0 0 a
P b .36 .36 .5 0 1.1 1.8 50 0 0 w]],
	ScorpionTail = [[
P b .5 .5 .8 0 0 .85 10 0 0 a
P b .46 .46 .9 0 .5 1.5 52 0 0 a
P b .42 .42 .9 0 1.35 1.9 82 0 0 a
P b .38 .38 .9 0 2.2 1.75 112 0 0 a
P b .34 .34 .7 0 2.75 1.2 150 0 0 a
P b .16 .16 .6 0 2.6 .7 -140 0 0 g]],
	TailFeathers = [[
P b .4 .06 1.4 0 0 1.2 -10 0 0 a
P b .36 .06 1.3 -.4 0 1.1 -10 -20 0 t m]],
	Beads = [[
T o .34 .34 .34 0 .3 -1.05 0 0 0 a
T o .3 .3 .3 -.34 .46 -1 0 0 0 t m
T o .3 .3 .3 -.62 .7 -.9 0 0 0 a m
T o .3 .3 .3 -.82 .96 -.66 0 0 0 t m]],
	Scarf = [[
T v 1.5 .36 1.5 0 1.04 0 0 0 0 c
T b .4 1.3 .08 -.3 .4 1.04 -20 0 10 c
T b .36 1 .08 .2 .5 1.1 -34 0 -12 c]],
	Chains = [[
T b 2.7 .16 .1 0 .1 -.92 0 0 32 t
T b 2.7 .16 .1 0 .1 -.92 0 0 -32 t
T o .5 .5 .5 0 .1 -.94 0 0 0 a]],
	Plates = [[
T b .9 1.2 .16 -.52 .2 -.96 0 0 -4 a m
T b .5 .2 .2 -.5 -.55 -.96 0 0 0 t m
G b .9 .8 .16 0 .1 -.5 0 0 0 a]],
	Heart = [[
T o .5 .5 .5 -.19 .36 -.9 0 0 0 g m
T b .5 .5 .3 0 .14 -.92 0 0 45 g]],
	Stilts = [[
S b .5 .16 1.5 0 -.6 -.15 0 0 0 a
S b .2 1 .3 -.5 .1 0 0 0 0 a
S b .1 .8 .1 -.62 .1 0 0 0 0 g]],
	Boosters = [[
S v .4 .8 .4 -.55 .1 .2 0 0 0 a
S v .3 .16 .3 -.55 -.36 .2 0 0 0 g
S b .06 .8 .5 -.8 .3 .3 0 0 0 t]],
	KneeSpikes = [[
S b .5 .4 .3 0 .5 -.55 0 0 0 a
S b .18 .6 .18 0 .66 -.8 -60 0 0 w]],

	-- Circling
	Orbs = [[
T o .5 .5 .5 0 .2 -2 0 0 0 g o
T o .5 .5 .5 -1.73 .5 1 0 0 0 g o
T o .5 .5 .5 1.73 -.1 1 0 0 0 g o]],
	Scraps = [[
T b .5 .2 .4 0 .5 -2 20 30 0 d o
T b .3 .5 .2 -1.9 -.2 -.5 40 0 30 a o
T b .4 .3 .3 -1.2 .8 1.6 0 50 10 d o
T b .2 .6 .2 1.2 .1 1.6 30 0 50 t o
T b .4 .2 .5 1.9 .7 -.5 10 20 30 a o]],
	Ring = [[
T b 1.7 .12 .2 0 0 -2 0 0 0 g o
T b 1.7 .12 .2 -1.41 0 -1.41 0 45 0 a o
T b 1.7 .12 .2 -2 0 0 0 90 0 g o
T b 1.7 .12 .2 -1.41 0 1.41 0 -45 0 a o
T b 1.7 .12 .2 0 0 2 0 0 0 g o
T b 1.7 .12 .2 1.41 0 1.41 0 45 0 a o
T b 1.7 .12 .2 2 0 0 0 90 0 g o
T b 1.7 .12 .2 1.41 0 -1.41 0 -45 0 a o]],
	Cards = [[
T b .5 .75 .05 0 .4 -2 0 0 0 w o
T b .5 .75 .05 -2 .4 0 0 90 0 a o
T b .5 .75 .05 0 .4 2 0 0 0 w o
T b .5 .75 .05 2 .4 0 0 90 0 a o]],
	Swords = [[
T b .14 2 .3 0 .6 -2.2 0 0 0 w o
T b .14 2 .3 -1.9 .6 1.1 0 -60 0 w o
T b .14 2 .3 1.9 .6 1.1 0 60 0 w o
T b .5 .12 .4 0 -.45 -2.2 0 0 0 a o
T b .5 .12 .4 -1.9 -.45 1.1 0 -60 0 a o
T b .5 .12 .4 1.9 -.45 1.1 0 60 0 a o]],
}

local JOINTS = { H = "Head", T = "Torso", P = "Hips", A = "UpperArm", F = "Forearm", G = "Thigh", S = "Shin" }
local LIMB = { A = true, F = true, G = true, S = true }

local function mirror(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local parsed: { [string]: { Piece } } = {}

function RobotGear.has(name: string): boolean
	return KITS[name] ~= nil
end

-- The pieces of one kit, both sides included.
function RobotGear.pieces(name: string): { Piece }
	if parsed[name] then
		return parsed[name]
	end
	local text = KITS[name]
	assert(text, "unknown gear " .. name)
	local list: { Piece } = {}
	for row in string.gmatch(text, "[^\n]+") do
		local w = string.split(row, " ")
		local n = table.create(9)
		for i = 1, 9 do
			local value = tonumber(w[i + 2])
			assert(value, name .. ": bad number in '" .. row .. "'")
			n[i] = value
		end
		local key, side = string.sub(w[1], 1, 1), string.sub(w[1], 2, 2)
		local joint = JOINTS[key]
		assert(joint, name .. ": bad joint in '" .. row .. "'")
		local offset = CFrame.new(n[4], n[5], n[6]) * CFrame.Angles(math.rad(n[7]), math.rad(n[8]), math.rad(n[9]))
		local both, orbit = false, false
		for i = 13, #w do
			both = both or w[i] == "m"
			orbit = orbit or w[i] == "o"
		end
		local function add(suffix: string, cf: CFrame)
			table.insert(list, { Joint = joint .. suffix, Shape = w[2], Size = Vector3.new(n[1], n[2], n[3]), Offset = cf, Role = w[12], Orbit = orbit })
		end
		if LIMB[key] then
			if side ~= "r" then
				add("L", offset)
			end
			if side ~= "l" then
				add("R", mirror(offset))
			end
		else
			add("", offset)
			if both then
				add("", mirror(offset))
			end
		end
	end
	parsed[name] = list
	return list
end

return table.freeze(RobotGear)
