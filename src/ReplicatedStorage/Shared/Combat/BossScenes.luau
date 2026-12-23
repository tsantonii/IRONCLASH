--!strict
--[[
	BossScenes
	Owner: Person 2 (Combat). Client-only. Only for show.

	What surrounds the twelve bosses when they go down (<Id>_KO) and when they win (<Id>_Win): lights, particles, sounds and
	the camera. It adds them to CutsceneFx; requiring this once is enough. The motions are in FightAnimations, made in
	Blender (tools/blender/combat/finishes.py), and the times here are the times of those clips.
]]

local CutsceneFx = require(script.Parent.CutsceneFx) :: any

local S, CAMERA = CutsceneFx.Ids, CutsceneFx.Cameras
local rgb = Color3.fromRGB
local SMOKE, FIRE = "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/fire_main.dds"
local GOLD, RED, ICE, JADE, VIOLET, WHITE = rgb(255, 200, 70), rgb(255, 50, 40), rgb(130, 210, 255), rgb(70, 255, 160), rgb(170, 90, 255), rgb(255, 250, 235)
local FLOOR = Vector3.new(0, 0.1, 0)

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- A fist or a body on the floor: a ring, dust, the picture jumps.
local function slam(s: any, t: number, where: Vector3, color: Color3, hard: number)
	s:Ring(where, color, t, 0.5, 10 * hard)
	s:At(t, function()
		s:Shake(0.7 * hard)
		s:Sound("BodyFall", hard)
		s:Burst(CFrame.new(where), math.floor(16 * hard), { Texture = SMOKE, Color = rgb(190, 184, 172), Life = 0.9, Speed = 9, Size = 0.7, End = 2.4, Clear = 0.55, Drag = 3, Spread = 85 })
	end)
end

local function sparks(s: any, t: number, where: CFrame, count: number, color: Color3)
	s:At(t, function()
		s:Sound("Zap", 0.5)
		s:Burst(where, count, { Color = WHITE, Color2 = color, Glow = 1, Life = 0.6, Speed = 13, Size = 0.3, Lift = -22 })
	end)
end

local function stream(s: any, joint: string, from: number, seconds: number, rate: number, color: Color3, more: any?)
	local o: any = { Color = WHITE, Color2 = color, Glow = 1, Life = 0.7, Speed = 3, Size = 0.35, Follow = joint }
	for k, v in more or {} do
		o[k] = v
	end
	s:Stream(at(0, 2.5, 0), from, seconds, rate, o)
end

-- A light that swells and dies: at t it is full.
local function glow(s: any, t: number, seconds: number, color: Color3, bright: number)
	local light = s:Light(Vector3.new(0, 3.2, -1.5), color, 0, 20)
	s:During(math.max(0, t - 0.15), seconds + 0.15, function(a: number)
		light.Brightness = bright * (if s.Calm then 0.2 else 0.4) * math.min(a * 8, 1) * (1 - a)
	end)
end

---------------------------------------------------------------- Drill Sergeant: the last parade

function S.DrillSergeant_KO(s: any)
	s:Grade(rgb(255, 225, 190), 1.6)
	sparks(s, 0.15, at(0, 3.4, -0.8), 14, GOLD)
	for i = 0, 2 do
		s:At(1.1 + i * 0.28, function()
			s:Sound("Servo", 0.4)
		end)
	end
	slam(s, 2.96, FLOOR, rgb(210, 190, 140), 0.8)
end
CAMERA.DrillSergeant_KO = { { 0, 40, 12, -0.5 }, { 1.4, 12, 9.5, -0.6 }, { 3.6, -14, 12, 1.5 } }

function S.DrillSergeant_Win(s: any)
	for i, t in { 0.98, 1.97, 2.65, 3.02 } do
		s:At(t, function()
			s:Sound("Step", 1.2)
			s:Shake(0.12)
		end)
		s:Ring(FLOOR, GOLD, t, 0.35, 3 + i)
	end
	s:Spot(Vector3.zero, rgb(255, 235, 190), Vector3.new(0, 18, -5), 6)
	glow(s, 1.0, 1, GOLD, 3)
end
CAMERA.DrillSergeant_Win = { { 0, 38, 14, 1 }, { 1.3, 10, 9.5, 0 }, { 4, -10, 12, -0.8 } }

---------------------------------------------------------------- Block Boss: goes down like a building

function S.BlockBoss_KO(s: any)
	slam(s, 1.18, Vector3.new(0, 0.1, -2), rgb(255, 150, 60), 1)
	for _, t in { 1.9, 2.05, 2.24 } do
		sparks(s, t, at(0, 2.6, -1), 6, GOLD)
	end
	slam(s, 2.8, Vector3.new(0, 0.1, -1.5), rgb(200, 190, 175), 1)
end
CAMERA.BlockBoss_KO = { { 0, 48, 13, 0 }, { 1.2, 28, 10, -1 }, { 3.6, 0, 12.5, 2 } }

function S.BlockBoss_Win(s: any)
	for _, t in { 1.27, 1.84 } do
		sparks(s, t, at(0, 3.6, -1.9), 16, GOLD)
		s:At(t, function()
			s:Sound("Heavy", 0.7)
			s:Shake(0.2)
		end)
	end
	slam(s, 2.58, Vector3.new(0, 0.1, -2), rgb(255, 150, 60), 1.3)
	glow(s, 2.58, 0.9, rgb(255, 140, 50), 5)
end
CAMERA.BlockBoss_Win = { { 0, 32, 14, 1 }, { 1.8, 14, 11, 0 }, { 2.7, 6, 13, 1.5 }, { 4, -14, 12, -1 } }

---------------------------------------------------------------- Arena Warden: the shield gives way

function S.ArenaWarden_KO(s: any)
	for _, t in { 0.72, 1.1 } do
		s:Ring(Vector3.new(0, 3, -1.8), ICE, t, 0.35, 4)
		sparks(s, t, at(0, 3.4, -1.6), 12, ICE)
	end
	slam(s, 2.9, FLOOR, ICE, 0.7)
	glow(s, 1.1, 1.6, ICE, 3)
end
CAMERA.ArenaWarden_KO = { { 0, -40, 12, 0 }, { 1.4, -18, 10, -0.8 }, { 3.6, 10, 12, 1 } }

function S.ArenaWarden_Win(s: any)
	s:Ring(Vector3.new(0, 0.2, 0), ICE, 0.9, 0.8, 9)
	s:Ring(Vector3.new(0, 0.2, 0), ICE, 1.62, 0.8, 14)
	stream(s, "ForearmR", 1.5, 2.4, 16, ICE)
	glow(s, 1.6, 2.2, ICE, 4)
	s:At(0.9, function()
		s:Sound("BlockHeavy", 0.6)
	end)
end
CAMERA.ArenaWarden_Win = { { 0, -34, 14, 1 }, { 1.7, -8, 10.5, -0.6 }, { 4, 20, 13, -1 } }

---------------------------------------------------------------- Iron Regent: the crown flickers out

function S.IronRegent_KO(s: any)
	local crown = s:Light(Vector3.new(0, 5.6, 0), GOLD, 4, 12)
	s:During(0, 2.6, function(a: number)
		local flicker = if s.Calm then 1 else (if math.noise(a * 30, 7.1) > a - 0.4 then 1 else 0.1)
		crown.Brightness = 4 * (1 - a) * flicker
	end)
	stream(s, "Head", 0.6, 1.9, 12, GOLD, { Offset = CFrame.new(0, 1.3, 0), Lift = -8, Speed = 2 })
	s:Grade(rgb(255, 230, 185), 2.4)
	slam(s, 3.02, FLOOR, GOLD, 0.9)
end
CAMERA.IronRegent_KO = { { 0, 30, 11, 1.5 }, { 1.6, 8, 8.5, 1.8 }, { 3.6, -20, 12.5, 1.5 } }

function S.IronRegent_Win(s: any)
	s:Spot(Vector3.zero, GOLD, Vector3.new(0, 20, 0), 6)
	stream(s, "Head", 0.8, 3, 14, GOLD, { Offset = CFrame.new(0, 1.3, 0), Lift = 3 })
	s:Ring(FLOOR, GOLD, 2.05, 1, 12)
	glow(s, 2.05, 1.8, GOLD, 4)
end
CAMERA.IronRegent_Win = { { 0, 26, 15, -1 }, { 2, 6, 11.5, -1.8 }, { 4, -8, 10.5, -1.5 } }

---------------------------------------------------------------- Omega Breaker: the core bursts

function S.OmegaBreaker_KO(s: any)
	stream(s, "Torso", 0.4, 0.7, 45, RED, { Speed = 7, Size = 0.4 })
	s:Grade(rgb(255, 170, 160), 1.9)
	s:At(1.12, function()
		s:Shake(1)
		s:Sound("Titan", 0.8)
		s:Burst(at(0, 3.3, -0.6), 60, { Color = WHITE, Color2 = RED, Glow = 1, Life = 0.9, Speed = 24, Size = 0.6, Drag = 2 })
		s:Burst(at(0, 3.3, 0), 14, { Texture = FIRE, Color = rgb(255, 140, 90), Color2 = RED, Glow = 0.8, Life = 0.7, Speed = 9, Size = 1.6 })
	end)
	s:Ring(Vector3.new(0, 0.3, 0), RED, 1.12, 0.7, 18)
	glow(s, 1.12, 0.75, RED, 9)
	slam(s, 2.86, FLOOR, rgb(200, 90, 80), 1)
end
CAMERA.OmegaBreaker_KO = { { 0, 24, 11, 0 }, { 1, 8, 9, 0.2 }, { 1.4, 0, 13, 1 }, { 3.6, -24, 12.5, 1 } }

function S.OmegaBreaker_Win(s: any)
	s:At(1.6, function()
		s:Shake(0.35)
		s:Sound("Heavy", 0.7)
	end)
	slam(s, 2.35, Vector3.new(0, 0.1, -2), RED, 1.4)
	stream(s, "Torso", 2.7, 1.3, 40, RED, { Speed = 9, Lift = 5 })
	glow(s, 3.15, 0.85, RED, 7)
	s:Grade(rgb(255, 185, 175), 3.8)
end
CAMERA.OmegaBreaker_Win = { { 0, -30, 14, 1 }, { 2.2, -6, 11, -0.8 }, { 2.5, -4, 13, 0.5 }, { 4, 14, 11, -1.2 } }

---------------------------------------------------------------- The Champion: gives it everything

function S.TheChampion_KO(s: any)
	s:Spot(Vector3.zero, WHITE, Vector3.new(2, 18, -3), 6)
	sparks(s, 0.1, at(0, 4.6, -0.8), 18, GOLD)
	s:At(1.94, function()
		s:Sound("Servo", 0.8)
	end)
	slam(s, 3, FLOOR, GOLD, 1)
end
CAMERA.TheChampion_KO = { { 0, 36, 12, 0 }, { 1.9, 12, 9, -0.4 }, { 3.6, -16, 12.5, 2 } }

function S.TheChampion_Win(s: any)
	s:Spot(Vector3.zero, WHITE, Vector3.new(-3, 18, -3), 6)
	s:Spot(Vector3.zero, GOLD, Vector3.new(4, 18, -2), 6)
	slam(s, 1.24, FLOOR, GOLD, 0.7)
	stream(s, "Hips", 2.2, 0.9, 30, GOLD, { Offset = CFrame.new(0, 0.3, -0.8), Speed = 5 })
	glow(s, 2.3, 1.2, GOLD, 5)
	for _, side in { -1, 1 } do
		s:At(1.24, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 30, 16, 4)
		end)
		s:At(3.3, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 24, 16, 4)
		end)
	end
end
CAMERA.TheChampion_Win = { { 0, 34, 15, 0.5 }, { 1.3, 14, 12.5, -0.8 }, { 2.6, 4, 9.5, 0.4 }, { 4, -18, 12, -0.8 } }

---------------------------------------------------------------- Lady Lodestone: everything loose obeys her

local function scrap(s: any, count: number, rise: number, fall: number, till: number, inward: boolean)
	for i = 1, count do
		local a = i / count * 2 * math.pi
		local r = 2.6 + (i % 3) * 0.8
		local size = 0.2 + (i % 4) * 0.09
		local p = s:Part(Enum.PartType.Block, Vector3.new(size, size * 0.5, size * 1.5), at(math.cos(a) * r, 0.1, math.sin(a) * r), if i % 2 == 0 then rgb(150, 152, 160) else rgb(95, 98, 108), Enum.Material.Metal)
		local top = 1.8 + (i % 5) * 0.75
		s:During(rise, fall - rise, function(k: number)
			local e = k * k * (3 - 2 * k)
			local turn = a + 2.4 * k
			p.CFrame = s:World(CFrame.new(math.cos(turn) * r, 0.1 + top * e, math.sin(turn) * r) * CFrame.Angles(k * 5 + i, k * 7, i))
		end)
		s:During(fall, till - fall, function(k: number)
			local turn = a + 2.4
			local e = k * k
			local out = if inward then r * (1 - 0.72 * e) else r
			local y = if inward then 0.1 + top + (3.2 - top) * e else math.max(0.1, 0.1 + top * (1 - e * 1.3))
			p.CFrame = s:World(CFrame.new(math.cos(turn) * out, y, math.sin(turn) * out) * CFrame.Angles(5 + i + k * 3, 7, i))
		end)
		if inward then
			s:At(till, function()
				p.Transparency = 1
			end)
		end
	end
end

function S.LadyLodestone_KO(s: any)
	scrap(s, 12, 0.7, 1.84, 2.2, false)
	stream(s, "Torso", 0.5, 1.3, 26, VIOLET, { Speed = 5 })
	glow(s, 1.2, 0.75, VIOLET, 5)
	s:At(1.84, function()
		s:Sound("PowerDown", 0.8)
	end)
	slam(s, 2.04, FLOOR, VIOLET, 0.8)
	s:At(2.2, function()
		s:Sound("Debris", 1)
	end)
	slam(s, 2.8, FLOOR, rgb(170, 160, 190), 0.8)
end
CAMERA.LadyLodestone_KO = { { 0, -30, 12, -0.5 }, { 1.7, -8, 11, -1.2 }, { 2.2, -4, 12, 1 }, { 3.6, 18, 12.5, 2 } }

function S.LadyLodestone_Win(s: any)
	scrap(s, 14, 0.9, 2.5, 2.88, true)
	stream(s, "ForearmL", 0.9, 2, 14, VIOLET)
	stream(s, "ForearmR", 0.9, 2, 14, VIOLET)
	s:At(2.88, function()
		s:Sound("ArmorChip", 1)
		s:Shake(0.3)
	end)
	s:Ring(Vector3.new(0, 3, 0), VIOLET, 2.88, 0.6, 9)
	glow(s, 2.88, 1, VIOLET, 6)
end
CAMERA.LadyLodestone_Win = { { 0, 30, 15, 0 }, { 1.9, 8, 12.5, -1 }, { 4, -14, 11, -0.6 } }

---------------------------------------------------------------- The Ringmaster: the show is over / goes on

function S.TheRingmaster_KO(s: any)
	s:Spot(Vector3.zero, rgb(255, 225, 180), Vector3.new(0, 18, -4), 6)
	for _, t in { 1.64, 1.76, 1.9 } do
		sparks(s, t, at(0, 4.4, -1), 7, rgb(255, 90, 160))
	end
	s:At(2.1, function()
		s:Sound("PowerDown", 0.8)
	end)
	slam(s, 2.6, Vector3.new(0, 0.1, -2), rgb(210, 190, 180), 0.9)
end
CAMERA.TheRingmaster_KO = { { 0, 20, 13, 0.5 }, { 1.4, 2, 10.5, 0 }, { 3.6, -26, 12.5, 2 } }

function S.TheRingmaster_Win(s: any)
	for i, side in { -1, 1 } do
		s:Spot(Vector3.new(side * 1.5, 0, 0), if i == 1 then rgb(255, 90, 90) else rgb(255, 210, 90), Vector3.new(side * 7, 18, -3), 5)
		s:At(0.85, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 30, 16, 4)
		end)
		s:At(2.85, function()
			s:Confetti(Vector3.new(side * 5, 0.5, -1), 24, 15, 5)
		end)
	end
	glow(s, 2.85, 1.1, rgb(255, 160, 120), 4)
end
CAMERA.TheRingmaster_Win = { { 0, 24, 15, 0.5 }, { 1.7, 4, 11.5, 0.4 }, { 4, -20, 13, -0.6 } }

---------------------------------------------------------------- Jade Emperor: bows

function S.JadeEmperor_KO(s: any)
	s:Grade(rgb(200, 255, 225), 3)
	stream(s, "Torso", 0.8, 2.3, 16, JADE, { Lift = 5, Life = 1.4, Speed = 2 })
	glow(s, 1.0, 2.2, JADE, 4)
	s:Ring(FLOOR, JADE, 1.3, 1.2, 10)
	slam(s, 2.75, FLOOR, JADE, 0.6)
end
CAMERA.JadeEmperor_KO = { { 0, 32, 12, 0.5 }, { 1.8, 6, 9.5, 0 }, { 3.6, -8, 11.5, 0.8 } }

function S.JadeEmperor_Win(s: any)
	s:Ring(FLOOR, JADE, 1.0, 0.7, 9)
	stream(s, "ForearmR", 1.0, 1.2, 40, JADE, { Speed = 6 })
	s:At(1.45, function()
		s:Sound("SwingTitan", 0.7)
		s:Shake(0.25)
		s:Burst(at(0, 3.5, -3.4), 30, { Color = WHITE, Color2 = JADE, Glow = 1, Life = 0.8, Speed = 16, Size = 0.5, Drag = 2 })
	end)
	s:Ring(Vector3.new(0, 0.2, 0), JADE, 2.35, 1.1, 14)
	glow(s, 2.35, 1.6, JADE, 5)
end
CAMERA.JadeEmperor_Win = { { 0, -36, 14, 0 }, { 1.5, -16, 11.5, -0.8 }, { 4, 6, 11, 0 } }

---------------------------------------------------------------- Tyrant Rex: one last roar

function S.TyrantRex_KO(s: any)
	s:At(0.78, function()
		s:Sound("Enrage", 0.9)
		s:Shake(0.4)
	end)
	stream(s, "Head", 0.7, 0.75, 35, rgb(255, 130, 50), { Texture = FIRE, Offset = CFrame.new(0, 0.5, -1), Speed = 8, Size = 0.8 })
	s:At(1.42, function()
		s:Sound("PowerDown", 0.9)
	end)
	slam(s, 2.46, Vector3.new(0, 0.1, -2), rgb(200, 180, 150), 1.4)
	s:At(3.2, function()
		s:Burst(at(0, 0.8, -3.4), 6, { Texture = SMOKE, Color = rgb(150, 150, 150), Life = 1.2, Speed = 3, Size = 0.7, End = 2, Clear = 0.6, Lift = 2 })
	end)
end
CAMERA.TyrantRex_KO = { { 0, 30, 12.5, -1 }, { 1.2, 12, 9.5, -1.4 }, { 2.6, 4, 13, 1 }, { 3.6, -10, 11.5, 0.5 } }

function S.TyrantRex_Win(s: any)
	for _, t in { 0.72, 1.24 } do
		slam(s, t, FLOOR, rgb(220, 160, 90), 0.8)
	end
	s:At(2.2, function()
		s:Sound("Enrage", 1)
	end)
	for i = 0, 3 do
		s:Ring(Vector3.new(0, 0.3 + i * 0.1, 0), rgb(255, 140, 60), 2.2 + i * 0.16, 0.6, 14)
		s:At(2.2 + i * 0.16, function()
			s:Shake(0.3)
		end)
	end
	stream(s, "Head", 2.15, 0.7, 40, rgb(255, 130, 50), { Texture = FIRE, Offset = CFrame.new(0, 0.5, -1), Speed = 9, Size = 0.9 })
	glow(s, 2.3, 1, rgb(255, 120, 50), 6)
end
CAMERA.TyrantRex_Win = { { 0, 40, 15, 0.5 }, { 2, 12, 11, -1.4 }, { 2.9, 6, 12, -1.6 }, { 4, -20, 12.5, -0.8 } }

---------------------------------------------------------------- Black Sun: takes the light along

local function eclipse(s: any, from: number, till: number, size: number, y: number, z: number)
	local disc = s:Part(Enum.PartType.Ball, Vector3.one * 0.2, at(0, y, z), rgb(8, 6, 12), Enum.Material.SmoothPlastic, 1)
	local rim = s:Part(Enum.PartType.Ball, Vector3.one * 0.2, at(0, y, z), rgb(255, 170, 90), Enum.Material.Neon, 1)
	s:During(from, till - from, function(a: number)
		local k = math.sin(math.min(a * 2.2, 1) * math.pi / 2) * (1 - math.max(0, (a - 0.8) / 0.2))
		disc.Size = Vector3.one * math.max(size * k, 0.05) * s.K
		rim.Size = Vector3.one * math.max(size * 1.14 * k, 0.05) * s.K
		disc.Transparency = 0
		rim.Transparency = 0.72
	end)
	s:At(till, function()
		disc.Transparency, rim.Transparency = 1, 1
	end)
end

function S.BlackSun_KO(s: any)
	s:Grade(rgb(120, 100, 150), 3)
	eclipse(s, 0.6, 1.94, 2, 3.6, -2.2)
	stream(s, "Torso", 0.5, 1.4, 34, VIOLET, { Speed = 4, Life = 0.6 })
	s:At(1.94, function()
		s:Sound("PowerDown", 1)
		s:Shake(0.5)
	end)
	s:Ring(Vector3.new(0, 3, 0), VIOLET, 1.94, 0.4, 12)
	slam(s, 2.2, FLOOR, VIOLET, 1)
end
CAMERA.BlackSun_KO = { { 0, -24, 12, -0.5 }, { 1.9, -4, 9.5, -0.4 }, { 2.3, 0, 12.5, 1 }, { 3.6, 20, 12, 1.5 } }

function S.BlackSun_Win(s: any)
	s:Grade(rgb(135, 115, 165), 3.8)
	eclipse(s, 1.0, 4, 5, 6.2, 3)
	stream(s, "Torso", 0.6, 1.1, 34, VIOLET, { Speed = 5 })
	s:Ring(Vector3.new(0, 0.3, 0), VIOLET, 1.98, 0.9, 16)
	s:At(1.9, function()
		s:Shake(0.45)
		s:Sound("Titan", 0.6)
		s:Burst(at(0, 4, 0), 44, { Color = rgb(255, 190, 110), Color2 = VIOLET, Glow = 1, Life = 1.2, Speed = 15, Size = 0.5, Drag = 2 })
	end)
	glow(s, 1.98, 2, VIOLET, 5)
end
CAMERA.BlackSun_Win = { { 0, 22, 15, -0.5 }, { 1.9, 4, 13, -1.8 }, { 4, -10, 12.5, -2 } }

---------------------------------------------------------------- Ironclad Zero: gold and white, and then dark, one piece at a time

function S.IroncladZero_KO(s: any)
	s:Grade(rgb(255, 240, 205), 1.4)
	stream(s, "Torso", 0.3, 2.6, 22, GOLD, { Lift = 4, Life = 1.2 })
	for i, stage in { { 1.24, -2, 3 }, { 1.76, 2, 3 }, { 2.4, 0, 1.4 }, { 3.38, 0, 4.8 } } do
		local light = s:Light(Vector3.new(stage[2], stage[3], -1.4), if i % 2 == 0 then WHITE else GOLD, 3, 9)
		s:During(stage[1] - 0.1, 0.22, function(a: number)
			light.Brightness = 3 * (1 - a) * (if a < 0.5 and not s.Calm then 1.6 else 1)
		end)
		sparks(s, stage[1], at(stage[2], stage[3], -1.2), 12, GOLD)
		s:At(stage[1], function()
			s:Sound("PowerDown", 0.5 + 0.12 * i)
		end)
	end
	slam(s, 2.6, FLOOR, GOLD, 1)
end
CAMERA.IroncladZero_KO = { { 0, 34, 12.5, 0 }, { 1.5, 14, 10, -0.6 }, { 2.8, 2, 9, -0.4 }, { 3.6, -4, 8, 0 } }

function S.IroncladZero_Win(s: any)
	s:Grade(rgb(255, 244, 215), 3.8)
	slam(s, 0.92, Vector3.new(0.6, 0.1, -1.6), GOLD, 1.5)
	s:Ring(Vector3.new(0.6, 0.2, -1.6), WHITE, 1.0, 0.8, 22)
	for i = 0, 5 do
		local a = i / 6 * 2 * math.pi
		s:Bolt(Vector3.new(math.cos(a) * 7, 12, math.sin(a) * 7), Vector3.new(math.cos(a) * 4.5, 0.1, math.sin(a) * 4.5), if i % 2 == 0 then GOLD else WHITE, 0.14, 1.0 + i * 0.09, 0.3)
	end
	for _, shin in { "ShinL", "ShinR" } do -- jets
		stream(s, shin, 1.62, 2.4, 40, GOLD, { Texture = FIRE, Offset = CFrame.new(0, -1.2, 0), Speed = 7, Life = 0.5, Size = 0.8, Direction = Enum.NormalId.Bottom, Spread = 10 })
	end
	s:At(1.62, function()
		s:Sound("SwingTitan", 1)
		s:Shake(0.4)
	end)
	s:Spot(Vector3.zero, WHITE, Vector3.new(0, 22, 0), 8)
	s:Ring(Vector3.new(0, 0.2, 0), GOLD, 3.2, 0.9, 18)
	glow(s, 1.65, 2.3, WHITE, 3)
end
CAMERA.IroncladZero_Win = { { 0, 32, 15, 0 }, { 0.95, 14, 10.5, -0.8 }, { 1.7, 8, 12, -1.5 }, { 2.4, 2, 14.5, -2 }, { 4, -16, 13, -2.2 } }

return S
