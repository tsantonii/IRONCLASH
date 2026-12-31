--!strict
--[[
	StationLooks
	Owner: Person 3 (World, UI and Events)

	Makes every welding station level look different. WorldBuilder has four basic stations (Config.Weld.tier); this
	paints one in the level's own colours and adds what the levels up to it have earned:
	  2 bolted corner plates   3 a glowing hot seam and a fire pot   4 light lines in the floor   5 a gauge board
	  6 fume ducts and work lamps   7 light pillars at the front   8 a plasma tube   9 a crucible and a molten channel
	  10 the golden crest   11 a floating reactor   12 a star with a halo
	Models named "Spinner" are turned slowly by World/WeldFx.

	  StationLooks.Apply(model, level)   once, on a fresh copy of the basic station
]]

local Looks = {}

local rgb = Color3.fromRGB
local M = Enum.Material

type Paint = { Frame: Color3, Bench: Color3, Trim: Color3, Glow: Color3, Curtain: Color3, Material: Enum.Material, Shine: number? }

local PAINT: { Paint } = {
	{ Frame = rgb(92, 70, 56), Bench = rgb(112, 84, 64), Trim = rgb(122, 92, 68), Glow = rgb(255, 130, 50), Curtain = rgb(116, 62, 46), Material = M.CorrodedMetal },
	{ Frame = rgb(96, 102, 112), Bench = rgb(120, 126, 136), Trim = rgb(160, 168, 180), Glow = rgb(255, 150, 60), Curtain = rgb(160, 44, 36), Material = M.DiamondPlate },
	{ Frame = rgb(66, 62, 64), Bench = rgb(92, 84, 82), Trim = rgb(255, 104, 36), Glow = rgb(255, 104, 36), Curtain = rgb(178, 58, 24), Material = M.Metal },
	{ Frame = rgb(58, 68, 86), Bench = rgb(88, 100, 122), Trim = rgb(60, 150, 255), Glow = rgb(70, 165, 255), Curtain = rgb(34, 72, 150), Material = M.Metal },
	{ Frame = rgb(48, 70, 66), Bench = rgb(84, 112, 104), Trim = rgb(50, 214, 152), Glow = rgb(60, 235, 165), Curtain = rgb(20, 104, 82), Material = M.Metal },
	{ Frame = rgb(64, 60, 50), Bench = rgb(116, 108, 88), Trim = rgb(255, 200, 50), Glow = rgb(255, 210, 80), Curtain = rgb(150, 108, 16), Material = M.DiamondPlate },
	{ Frame = rgb(176, 184, 194), Bench = rgb(206, 212, 220), Trim = rgb(40, 200, 226), Glow = rgb(70, 226, 255), Curtain = rgb(22, 118, 140), Material = M.Metal, Shine = 0.08 },
	{ Frame = rgb(48, 40, 74), Bench = rgb(82, 72, 116), Trim = rgb(168, 90, 255), Glow = rgb(188, 110, 255), Curtain = rgb(84, 36, 150), Material = M.Metal, Shine = 0.08 },
	{ Frame = rgb(34, 30, 32), Bench = rgb(56, 48, 48), Trim = rgb(255, 72, 20), Glow = rgb(255, 92, 24), Curtain = rgb(112, 22, 10), Material = M.Slate },
	{ Frame = rgb(58, 48, 38), Bench = rgb(204, 160, 66), Trim = rgb(255, 202, 64), Glow = rgb(255, 214, 110), Curtain = rgb(122, 14, 30), Material = M.Metal, Shine = 0.15 },
	{ Frame = rgb(22, 32, 52), Bench = rgb(48, 66, 98), Trim = rgb(40, 236, 255), Glow = rgb(60, 240, 255), Curtain = rgb(10, 48, 92), Material = M.Metal, Shine = 0.2 },
	{ Frame = rgb(232, 235, 244), Bench = rgb(246, 246, 250), Trim = rgb(255, 212, 84), Glow = rgb(255, 238, 180), Curtain = rgb(66, 30, 126), Material = M.SmoothPlastic, Shine = 0.25 },
}
Looks.Paint = PAINT

local FRAME = { CurtainPost = true, CurtainRail = true, Leg = true, PanelPost = true, ExtractorPost = true, Shelf = true }

function Looks.Apply(model: Model, level: number)
	local paint = PAINT[math.clamp(level, 1, #PAINT)]
	local origin = model:GetPivot()

	for _, d in model:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		if FRAME[d.Name] then
			d.Color, d.Material, d.Reflectance = paint.Frame, paint.Material, (paint.Shine or 0) * 0.5
		elseif d.Name == "BenchTop" then
			d.Color, d.Material, d.Reflectance = paint.Bench, paint.Material, paint.Shine or 0
		elseif d.Name == "BenchTrim" or d.Name == "BaseTrim" or d.Name == "GoldEdge" or d.Name == "GoldCap" then
			d.Color = paint.Trim
			if level >= 3 then
				d.Material = M.Neon
				d.Color = Color3.new(paint.Trim.R * 0.75, paint.Trim.G * 0.75, paint.Trim.B * 0.75)
			end
		elseif d.Name == "Curtain" then
			d.Color = paint.Curtain
		elseif d.Name == "Machine" then
			d.Color, d.Reflectance = paint.Curtain:Lerp(paint.Trim, 0.25), paint.Shine or 0
		elseif d.Name == "Base" then
			d.Color = paint.Frame:Lerp(Color3.new(0, 0, 0), 0.15)
		elseif d.Name == "Lower" or d.Name == "Upper" then
			d.Color = paint.Trim
		end
	end

	local function add(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = origin * cf
		p.Color = color
		p.Material = material
		if shape then
			p.Shape = shape
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CastShadow = material ~= M.Neon
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = parent
		return p
	end
	local function glow(name: string, size: Vector3, cf: CFrame, strength: number?, parent: Instance?): Part
		local k = strength or 0.8
		return add(parent or model, name, size, cf, Color3.new(paint.Glow.R * k, paint.Glow.G * k, paint.Glow.B * k), M.Neon)
	end
	-- An upright cylinder.
	local function tube(name: string, height: number, wide: number, at: Vector3, color: Color3, material: Enum.Material, parent: Instance?): Part
		return add(parent or model, name, Vector3.new(height, wide, wide), CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)), color, material, Enum.PartType.Cylinder)
	end
	local function lamp(parent: BasePart, range: number, brightness: number)
		local l = Instance.new("PointLight")
		l.Color = paint.Glow
		l.Range = range
		l.Brightness = brightness
		l.Shadows = false
		l.Parent = parent
	end

	if level >= 2 then
		for _, x in { -4.1, 4.1 } do
			for _, z in { -4.1, 4.1 } do
				add(model, "CornerPlate", Vector3.new(0.75, 0.08, 0.75), CFrame.new(x, 0.35, z), paint.Trim:Lerp(paint.Frame, 0.4), M.DiamondPlate)
			end
			if level < 7 then -- (the posts stand on the back plates, and later the pillars on the front ones)
				tube("CornerBolt", 0.14, 0.32, Vector3.new(x, 0.44, -4.1), rgb(206, 212, 220), M.Metal)
			end
		end
	end
	if level >= 3 then
		glow("HotSeam", Vector3.new(5.2, 0.08, 0.06), CFrame.new(0, 2.58, 0.7), 0.9)
		tube("FirePot", 0.5, 0.66, Vector3.new(2.02, 1.33, 1.42), rgb(40, 38, 40), M.Metal)
		local fire = tube("FireGlow", 0.06, 0.5, Vector3.new(2.02, 1.6, 1.42), paint.Glow, M.Neon)
		lamp(fire, 7, 0.7)
	end
	if level >= 4 then
		for _, x in { -3.55, 3.55 } do
			glow("FloorLight", Vector3.new(0.12, 0.05, if x > 0 then 2.6 else 3.4), CFrame.new(x, 0.33, -0.1), 0.7)
		end
		glow("FloorLight", Vector3.new(7.2, 0.05, 0.12), CFrame.new(0, 0.33, -3.75), 0.7)
	end
	if level >= 5 then
		add(model, "GaugeBoard", Vector3.new(2.6, 0.95, 0.12), CFrame.new(-2.4, 6.79, 4.1), paint.Frame, paint.Material)
		for i = -1, 1 do
			local face = CFrame.new(-2.4 + i * 0.8, 6.79, 4.02) * CFrame.Angles(0, math.rad(90), 0)
			add(model, "Gauge", Vector3.new(0.08, 0.66, 0.66), face, rgb(236, 240, 244), M.SmoothPlastic, Enum.PartType.Cylinder)
			add(model, "Needle", Vector3.new(0.05, 0.3, 0.04), CFrame.new(-2.4 + i * 0.8, 6.79, 3.96) * CFrame.Angles(0, 0, math.rad(35 * i + 20)) * CFrame.new(0, 0.11, 0), paint.Trim, M.SmoothPlastic)
		end
	end
	if level >= 6 then
		for _, x in { -3.4, 3.4 } do
			tube("Duct", 5.3, 0.45, Vector3.new(x, 3.35, 4.5), paint.Bench, M.Metal)
			for y = 1.4, 5.4, 2 do
				tube("DuctRing", 0.18, 0.58, Vector3.new(x, y, 4.5), paint.Trim, M.Metal)
			end
			local shade = add(model, "WorkLamp", Vector3.new(0.7, 0.22, 0.45), CFrame.new(x * 1.12, 5.7, 3.75) * CFrame.Angles(math.rad(-30), 0, 0), paint.Frame, M.Metal)
			lamp(shade, 9, 0.5)
			glow("WorkLampGlass", Vector3.new(0.58, 0.05, 0.34), CFrame.new(x * 1.12, 5.7, 3.75) * CFrame.Angles(math.rad(-30), 0, 0) * CFrame.new(0, -0.12, 0), 0.9)
		end
	end
	if level >= 7 then
		for _, x in { -4.15, 4.15 } do
			add(model, "Pillar", Vector3.new(0.5, 1.55, 0.5), CFrame.new(x, 1.07, -4.15), paint.Frame, paint.Material)
			glow("PillarLight", Vector3.new(0.58, 0.16, 0.58), CFrame.new(x, 1.45, -4.15), 0.85)
			add(model, "PillarCap", Vector3.new(0.68, 0.14, 0.68), CFrame.new(x, 1.9, -4.15), paint.Trim, M.Metal)
		end
	end
	if level >= 8 then
		local glass = add(model, "PlasmaTube", Vector3.new(4.1, 0.62, 0.62), CFrame.new(1.3, 6.75, 4.5), paint.Glow, M.Glass, Enum.PartType.Cylinder)
		glass.Transparency = 0.6
		add(model, "PlasmaCore", Vector3.new(3.95, 0.24, 0.24), CFrame.new(1.3, 6.75, 4.5), paint.Glow, M.Neon, Enum.PartType.Cylinder)
		for _, x in { -0.7, 1.3, 3.3 } do -- each on a bracket on the rail
			add(model, "PlasmaBracket", Vector3.new(0.16, 0.3, 0.6), CFrame.new(x, 6.36, 4.4), paint.Frame, M.Metal)
			add(model, "PlasmaCollar", Vector3.new(0.26, 0.78, 0.78), CFrame.new(x, 6.75, 4.5), paint.Trim, M.Metal, Enum.PartType.Cylinder)
		end
		lamp(glass, 12, 0.6)
	end
	if level >= 9 then
		tube("Crucible", 0.85, 1.25, Vector3.new(3.7, 2.73, 2.7), rgb(38, 34, 36), M.Slate)
		tube("CrucibleRim", 0.14, 1.38, Vector3.new(3.7, 3.15, 2.7), paint.Trim, M.Metal)
		local molten = tube("Molten", 0.06, 1.05, Vector3.new(3.7, 3.25, 2.7), rgb(255, 128, 36), M.Neon)
		lamp(molten, 9, 0.9)
		add(model, "Channel", Vector3.new(5.6, 0.06, 0.3), CFrame.new(0, 0.33, 0.62), rgb(255, 110, 30), M.Neon)
	end
	if level == 10 then
		for i, w in { 1.5, 1.05, 0.55 } do
			add(model, "Crest", Vector3.new(w, w, 0.2), CFrame.new(0, 7.35, 4 - i * 0.08) * CFrame.Angles(0, 0, math.rad(45)), if i == 2 then rgb(122, 14, 30) else rgb(255, 202, 64), if i == 3 then M.Neon else M.Metal)
		end
		for _, side in { -1, 1 } do
			for i = 1, 3 do
				add(model, "CrestWing", Vector3.new(1.25 - i * 0.22, 0.16, 0.12), CFrame.new(side * (1.35 - i * 0.2), 7.05 + i * 0.3, 4.02) * CFrame.Angles(0, 0, math.rad(side * 22)), rgb(255, 202, 64), M.Metal)
			end
		end
	end
	if level >= 11 then
		local at = CFrame.new(0, 7.95, 3.7)
		local star = level >= 12
		local core = add(model, "ReactorCore", Vector3.one * (if star then 1.05 else 0.9), at, paint.Glow, M.Neon, Enum.PartType.Ball)
		lamp(core, 16, 1.1)
		local shell = add(model, "ReactorShell", Vector3.one * (if star then 1.45 else 1.3), at, paint.Trim, M.ForceField, Enum.PartType.Ball)
		shell.Transparency = 0.2
		for ring = 1, if star then 2 else 1 do
			local spinner = Instance.new("Model")
			spinner.Name = "Spinner"
			spinner.Parent = model
			local radius = if not star then 1.2 elseif ring == 1 then 0.98 else 0.84
			local tilt = CFrame.Angles(math.rad(if ring == 1 then 18 else -62), 0, math.rad(if ring == 1 then 8 else 30))
			local n = 12
			for i = 1, n do
				local a = i / n * math.pi * 2
				add(spinner, "Ring", Vector3.new(2 * radius * math.sin(math.pi / n) + 0.06, 0.14, 0.16), at * tilt * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, radius), if i % 3 == 0 then paint.Glow else paint.Trim, if i % 3 == 0 then M.Neon else M.Metal)
			end
			spinner.WorldPivot = origin * at * tilt
		end
		if star then
			for i = 1, 8 do
				local long = if i % 2 == 0 then 0.62 else 0.36 -- they start outside the turning rings
				local spike = add(model, "StarRay", Vector3.new(0.12, long, 0.2), at * CFrame.new(0, 0, 0.3) * CFrame.Angles(0, 0, math.rad(i * 45)) * CFrame.new(0, 1.09 + long / 2, 0), paint.Trim, M.Neon)
				spike.Transparency = 0.1
			end
			for i = 1, 4 do -- a star in the floor
				glow("FloorStar", Vector3.new(0.14, 0.05, 3), CFrame.new(0, 0.4, -1.5) * CFrame.Angles(0, math.rad(i * 45), 0), 0.75)
			end
		end
	end
end

return Looks
