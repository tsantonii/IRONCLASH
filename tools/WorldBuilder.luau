--[[
	WorldBuilder
	Owner: Person 3 (World, UI and Events)

	Builds the IRONCLASH world from code so it is version-controlled and
	reviewable: the Workshop hub, the bridge, the Arena, and the seasonal
	decoration sets. Rerunnable: it replaces Workspace.IRONCLASH_World and
	ServerStorage.IRONCLASH_SeasonDecor each time.

	Run it in EDIT mode (never during a playtest), in your own dev place first:
	  1. Put this file in the place as a ModuleScript, e.g. ServerStorage.WorldBuilder
	     (the local dev build does this; see documentation/INTEGRATION.md).
	  2. Command bar:  require(game.ServerStorage.WorldBuilder).Build()

	Safe by default: it only replaces its OWN two folders. It never deletes or
	changes anything else in the place unless you ask:
	  Build({ RemoveDefaults = true })   also deletes the template Baseplate and
	                                     the default "SpawnLocation"
	  Build({ SetLighting = true })      also sets place-wide Lighting and adds Bloom
	Use those only in your own dev place, or in the shared place with the team's OK.

	Interaction: station prompts carry an "OpensScreen" attribute; the client UI
	opens that screen when the player triggers the prompt.
	Parts tagged "WeatherAccent" are recoloured by the weather presenter.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

local WorldBuilder = {}

local C = {
	Steel900 = Color3.fromRGB(22, 24, 29),
	Steel800 = Color3.fromRGB(34, 38, 46),
	Steel700 = Color3.fromRGB(52, 58, 70),
	Steel500 = Color3.fromRGB(95, 104, 120),
	Blue = Color3.fromRGB(40, 170, 255),
	Orange = Color3.fromRGB(255, 128, 32),
	Purple = Color3.fromRGB(150, 80, 255),
	Red = Color3.fromRGB(235, 50, 60),
	Gold = Color3.fromRGB(255, 200, 40),
	Green = Color3.fromRGB(60, 220, 120),
	White = Color3.fromRGB(240, 244, 250),
	Pink = Color3.fromRGB(255, 90, 200),
	Cyan = Color3.fromRGB(0, 220, 220),
	Warm = Color3.fromRGB(255, 225, 170),
	Snow = Color3.fromRGB(240, 248, 255),
	Pine = Color3.fromRGB(28, 104, 62),
	Bark = Color3.fromRGB(92, 62, 40),
}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function part(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new(props.Shape and "Part" or (props.Class or "Part")) :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Metal
	p.Color = C.Steel800
	for k, v in props do
		if k ~= "Class" and k ~= "Tags" and k ~= "Parent" then
			p[k] = v
		end
	end
	if props.Tags then
		for _, t in props.Tags do
			CollectionService:AddTag(p, t)
		end
	end
	p.Parent = parent
	return p
end

-- Glowing strip that follows weather/season colour.
local function neon(parent: Instance, size: Vector3, cf: CFrame, color: Color3?, accent: boolean?): BasePart
	return part(parent, {
		Size = size,
		CFrame = cf,
		Material = Enum.Material.Neon,
		Color = color or C.Blue,
		CanCollide = false,
		CastShadow = false,
		Tags = if accent ~= false then { "WeatherAccent" } else nil,
	})
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- A sign: dark panel with a SurfaceGui title.
local function sign(parent: Instance, cf: CFrame, width: number, text: string, accent: Color3, sub: string?): BasePart
	local board = part(parent, { Name = "Sign", Size = Vector3.new(width, 4, 0.6), CFrame = cf, Color = C.Steel900, CanCollide = false })
	neon(parent, Vector3.new(width, 0.25, 0.7), cf * CFrame.new(0, -2.1, 0), accent, false)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, if sub then 0.62 else 1)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.Text = string.upper(text)
	title.TextColor3 = accent
	title.Parent = gui
	if sub then
		local s = Instance.new("TextLabel")
		s.BackgroundTransparency = 1
		s.Position = UDim2.fromScale(0, 0.6)
		s.Size = UDim2.fromScale(1, 0.32)
		s.Font = Enum.Font.GothamMedium
		s.TextScaled = true
		s.Text = sub
		s.TextColor3 = C.White
		s.Parent = gui
	end
	return board
end

local function prompt(parent: BasePart, action: string, objectText: string, screen: string?)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.F
	if screen then
		p:SetAttribute("OpensScreen", screen)
	end
	p.Parent = parent
end

local function light(parent: BasePart, kind: string, color: Color3, range: number, brightness: number, face: Enum.NormalId?)
	local l = Instance.new(kind) :: any
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	if face then
		l.Face = face
		l.Angle = 70
	end
	l.Parent = parent
	CollectionService:AddTag(l, "WeatherAccent")
	return l
end

-- An original boxing robot made of primitives, for displays. Faces -Z.
local function robot(parent: Instance, cf: CFrame, accent: Color3, scale: number?): Model
	local s = scale or 1
	local m = model(parent, "DisplayRobot")
	local function p(size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?)
		part(m, {
			Size = size * s,
			CFrame = cf * CFrame.new(offset.Position * s) * offset.Rotation,
			Color = color,
			Material = mat or Enum.Material.Metal,
			Shape = shape,
			CanCollide = false,
		})
	end
	-- legs
	p(Vector3.new(1.4, 3, 1.6), CFrame.new(-1.1, 1.5, 0), C.Steel700)
	p(Vector3.new(1.4, 3, 1.6), CFrame.new(1.1, 1.5, 0), C.Steel700)
	p(Vector3.new(1.8, 0.6, 2.4), CFrame.new(-1.1, 0.3, -0.3), C.Steel900)
	p(Vector3.new(1.8, 0.6, 2.4), CFrame.new(1.1, 0.3, -0.3), C.Steel900)
	-- hips + torso
	p(Vector3.new(3.4, 1, 2), CFrame.new(0, 3.3, 0), C.Steel900)
	p(Vector3.new(4.2, 3.4, 2.6), CFrame.new(0, 5.4, 0), C.Steel700)
	p(Vector3.new(1.6, 1.6, 0.4), CFrame.new(0, 5.6, -1.35), accent, Enum.Material.Neon) -- core
	-- shoulders, arms, fists (raised guard)
	for _, side in { -1, 1 } do
		p(Vector3.new(1.6, 1.6, 1.6), CFrame.new(2.9 * side, 6.6, 0), C.Steel900, nil, Enum.PartType.Ball)
		p(Vector3.new(1.1, 2.6, 1.1), CFrame.new(3.2 * side, 5.2, -0.6) * CFrame.Angles(math.rad(-35), 0, 0), C.Steel700)
		p(Vector3.new(1.9, 1.9, 1.9), CFrame.new(2.6 * side, 6.4, -2.1), accent, Enum.Material.SmoothPlastic)
	end
	-- head + visor
	p(Vector3.new(2, 1.6, 1.8), CFrame.new(0, 7.9, 0), C.Steel800)
	p(Vector3.new(1.6, 0.35, 0.2), CFrame.new(0, 8, -0.95), accent, Enum.Material.Neon)
	return m
end

----------------------------------------------------------------------
-- Sections
----------------------------------------------------------------------

local HUB_RADIUS = 70
local STATION_RADIUS = HUB_RADIUS - 16
local POST_RADIUS = HUB_RADIUS - 4
local GATE_ANGLE = 270 -- the bridge to the arena leaves the hub here (toward -Z)

-- A point on the hub at `angle` degrees (0 = +X, 90 = +Z) and distance `r` from the centre.
local function hubPoint(angle: number, r: number, y: number?): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

-- Nine stations, evenly spaced, leaving the gate angle free for the bridge.
type Station = { Name: string, Angle: number, Accent: Color3, Title: string, Sub: string, Screen: string?, Action: string }

local STATIONS: { Station } = {
	{ Name = "FightClub", Angle = 306, Accent = C.Red, Title = "Fights", Sub = "Campaign · PvP · Watch", Screen = "Fight", Action = "Fight" },
	{ Name = "UpgradeStation", Angle = 342, Accent = C.Green, Title = "Upgrades", Sub = "Coming soon", Screen = nil, Action = "Upgrade" },
	{ Name = "CollectionHall", Angle = 18, Accent = C.Gold, Title = "Collection", Sub = "Every part ever found", Screen = "Collection", Action = "View" },
	{ Name = "EventBoard", Angle = 54, Accent = C.Purple, Title = "Events", Sub = "Weather · events · seasons", Screen = "Events", Action = "View" },
	{ Name = "TradingPlaza", Angle = 90, Accent = C.Cyan, Title = "Trading", Sub = "Coming soon", Screen = nil, Action = "Trade" },
	{ Name = "InspectionBay", Angle = 126, Accent = C.Pink, Title = "Showcase", Sub = "Show off your robot", Screen = nil, Action = "Inspect" },
	{ Name = "AssemblyStation", Angle = 162, Accent = C.Blue, Title = "Assembly", Sub = "Build your robots", Screen = "Assembly", Action = "Build" },
	{ Name = "ComponentStorage", Angle = 198, Accent = C.Steel500, Title = "Storage", Sub = "Your components", Screen = "Inventory", Action = "Open" },
	{ Name = "CapsuleMachines", Angle = 234, Accent = C.Orange, Title = "Capsules", Sub = "Find new parts", Screen = "Machines", Action = "Use" },
}

-- Lamp posts sit half-way between stations; the two around the gate flank the bridge.
local function postAngles(): { number }
	local list = {}
	for i = 0, 9 do
		table.insert(list, (GATE_ANGLE + 18 + i * 36) % 360)
	end
	return list
end

-- Lamp-post head height (garlands hang from here).
local POST_TOP = 13.2

local function lampPost(parent: Instance, pos: Vector3, withLight: boolean)
	local m = model(parent, "LampPost")
	part(m, { Name = "Foot", Size = Vector3.new(1.8, 1, 1.8), CFrame = CFrame.new(pos + Vector3.new(0, 0.5, 0)), Color = C.Steel900 })
	part(m, { Name = "Pole", Size = Vector3.new(0.7, 13, 0.7), CFrame = CFrame.new(pos + Vector3.new(0, 7, 0)), Color = C.Steel700 })
	local head = part(m, { Name = "Head", Size = Vector3.new(2.2, 0.8, 2.2), CFrame = CFrame.new(pos + Vector3.new(0, 13.8, 0)), Color = C.Steel900 })
	local glow = neon(m, Vector3.new(1.8, 0.2, 1.8), CFrame.new(pos + Vector3.new(0, 13.3, 0)), C.Warm, false)
	glow.Name = "Lamp"
	if withLight then
		local l = Instance.new("PointLight")
		l.Color = C.Warm
		l.Range = 22
		l.Brightness = 0.9
		l.Shadows = false
		l.Parent = head
	end
end

local function buildGround(world: Instance)
	local g = folder(world, "Ground")
	part(g, { Name = "Floor", Size = Vector3.new(580, 2, 580), CFrame = CFrame.new(0, -1, -100), Color = C.Steel900, Material = Enum.Material.Concrete })
	-- Hub plaza (cylinder disc) with neon ring inlay.
	part(g, {
		Name = "HubPlaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, HUB_RADIUS * 2, HUB_RADIUS * 2),
		CFrame = CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = C.Steel800,
		Material = Enum.Material.DiamondPlate,
	})
	for i = 0, 35 do
		local a = math.rad(i * 10)
		neon(g, Vector3.new(0.6, 0.2, 11.5), CFrame.new(math.cos(a) * (HUB_RADIUS - 3), 0.45, math.sin(a) * (HUB_RADIUS - 3)) * CFrame.Angles(0, -a, 0))
	end
	-- Walkways: spawn to the centre display, and the centre to the arena gate, with hazard edges.
	for _, w in { { 19.5, 21 }, { -38.5, 59 } } do
		part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, w[2]), CFrame = CFrame.new(0, 0.46, w[1]), Color = C.Steel700, Material = Enum.Material.Metal })
		for _, side in { -1, 1 } do
			part(g, { Name = "Hazard", Size = Vector3.new(0.4, 0.14, w[2]), CFrame = CFrame.new(4.2 * side, 0.47, w[1]), Color = C.Gold, Material = Enum.Material.SmoothPlastic, CastShadow = false })
		end
	end
	-- Lamp posts around the plaza edge (every other one lit, to keep lights cheap).
	for i, angle in postAngles() do
		lampPost(g, hubPoint(angle, POST_RADIUS, 0.4), i % 2 == 1)
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.6, 30)
	spawn.Material = Enum.Material.DiamondPlate
	spawn.Color = C.Steel700
	spawn.Duration = 0
	spawn.Parent = g
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
end

-- Workshop clutter between some stations: crates, barrels and a tool cart.
local function buildProps(world: Instance)
	local m = folder(world, "Props")
	for i, angle in { 0, 108, 144, 216 } do
		local base = CFrame.lookAt(hubPoint(angle, 60, 0.4), Vector3.new(0, 0.4, 0))
		part(m, { Name = "Crate", Size = Vector3.new(3, 3, 3), CFrame = base * CFrame.new(-1.6, 1.5, 0) * CFrame.Angles(0, math.rad(8 * i), 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
		part(m, { Name = "Crate", Size = Vector3.new(2.2, 2.2, 2.2), CFrame = base * CFrame.new(-1.4, 4.1, 0.2) * CFrame.Angles(0, math.rad(-20), 0), Color = C.Steel500, Material = Enum.Material.Metal })
		for j, x in { 1.6, 3.4 } do
			part(m, {
				Name = "Barrel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(3, 1.8, 1.8),
				CFrame = base * CFrame.new(x, 1.5, if j == 1 then -0.8 else 0.9) * CFrame.Angles(0, 0, math.rad(90)),
				Color = if (i + j) % 2 == 0 then C.Orange else C.Red,
				Material = Enum.Material.Metal,
			})
		end
	end
end

-- Central collection display: the champion robot on a pedestal under a canopy.
local function buildCentre(world: Instance)
	local m = model(world, "CollectionDisplay")
	part(m, { Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 18, 18), CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700 })
	neon(m, Vector3.new(0.3, 18.4, 18.4), CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(90)), C.Blue).Shape = Enum.PartType.Cylinder
	part(m, { Name = "Pedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 8, 8), CFrame = CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel900 })
	robot(m, CFrame.new(0, 4, 0) * CFrame.Angles(0, math.rad(180), 0), C.Gold, 1.3)
	-- Halo rings around the robot.
	for i, h in { 6.5, 10.5, 14.5 } do
		local ring = part(m, {
			Name = "Ring" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 13 - i, 13 - i),
			CFrame = CFrame.new(0, h, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon,
			Color = C.Blue,
			Transparency = 0.45,
			CanCollide = false,
			CastShadow = false,
		})
		CollectionService:AddTag(ring, "WeatherAccent")
	end
	-- Four posts carrying a canopy with the title sign.
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local x, z = math.cos(a) * 7.6, math.sin(a) * 7.6
		part(m, { Name = "Post", Size = Vector3.new(1, 19, 1), CFrame = CFrame.new(x, 11.5, z), Color = C.Steel900 })
		neon(m, Vector3.new(0.25, 17, 0.25), CFrame.new(x, 11.5, z) * CFrame.Angles(0, -a, 0) * CFrame.new(-0.55, 0, 0), C.Blue)
	end
	local canopy = part(m, { Name = "Canopy", Size = Vector3.new(13, 1, 13), CFrame = CFrame.new(0, 21.5, 0), Color = C.Steel800 })
	for _, side in { -1, 1 } do
		neon(m, Vector3.new(13.2, 0.3, 0.3), CFrame.new(0, 21, 6.55 * side), C.Orange, false)
		neon(m, Vector3.new(0.3, 0.3, 13.2), CFrame.new(6.55 * side, 21, 0), C.Orange, false)
	end
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 60
	spot.Range = 24
	spot.Brightness = 2
	spot.Color = C.Warm
	spot.Parent = canopy
	-- Title sign on top, readable from the spawn and from the arena gate.
	for _, yaw in { 180, 0 } do
		local board = sign(m, CFrame.new(0, 24.5, 0) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.new(0, 0, -0.35), 16, "IRONCLASH", C.Orange, "Collect · Build · Fight")
		board.Name = "TitleSign"
	end
end

local function buildStation(world: Instance, st: Station)
	local m = model(world, st.Name)
	local pos = hubPoint(st.Angle, STATION_RADIUS)
	-- Face the centre.
	local cf = CFrame.lookAt(pos, Vector3.new(0, 0, 0))
	part(m, { Name = "Platform", Size = Vector3.new(16, 1, 12), CFrame = cf * CFrame.new(0, 0.5, 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	neon(m, Vector3.new(15.6, 0.15, 0.35), cf * CFrame.new(0, 1.05, -5.85), st.Accent) -- lit front edge
	part(m, { Name = "BackWall", Size = Vector3.new(16, 12, 1), CFrame = cf * CFrame.new(0, 6.5, 6), Color = C.Steel800 })
	-- Roof canopy over the back of the stand.
	part(m, { Name = "Roof", Size = Vector3.new(17, 0.8, 5), CFrame = cf * CFrame.new(0, 12.9, 4.2), Color = C.Steel900 })
	neon(m, Vector3.new(17, 0.3, 0.3), cf * CFrame.new(0, 12.5, 1.75), st.Accent)
	for _, side in { -1, 1 } do
		part(m, { Name = "Pillar", Size = Vector3.new(1.2, 13, 1.2), CFrame = cf * CFrame.new(7.6 * side, 6.5, 5.4), Color = C.Steel900 })
		neon(m, Vector3.new(0.3, 11, 0.3), cf * CFrame.new(7.6 * side, 6.5, 4.75), st.Accent)
	end
	sign(m, cf * CFrame.new(0, 9.6, 5.4), 13, st.Title, st.Accent, st.Sub)

	-- The interactive console in front of the wall.
	local console = part(m, { Name = "Console", Size = Vector3.new(5, 3.5, 2.5), CFrame = cf * CFrame.new(0, 2.75, 1), Color = C.Steel900 })
	local screen = neon(m, Vector3.new(4, 1.6, 0.2), cf * CFrame.new(0, 4.1, -0.3) * CFrame.Angles(math.rad(-25), 0, 0), st.Accent)
	screen.Transparency = 0.2
	light(console, "PointLight", st.Accent, 14, 1.2)
	prompt(console, st.Action, st.Title, st.Screen)

	-- Station-specific dressing.
	if st.Name == "AssemblyStation" or st.Name == "InspectionBay" then
		robot(m, cf * CFrame.new(-4.5, 1, 3) * CFrame.Angles(0, math.rad(180), 0), st.Accent, 0.6)
	elseif st.Name == "FightClub" then
		-- A sparring robot and a heavy bag.
		robot(m, cf * CFrame.new(-4.2, 1, 2.6) * CFrame.Angles(0, math.rad(130), 0), st.Accent, 0.6)
		part(m, { Name = "BagStand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 2.6, 2.6), CFrame = cf * CFrame.new(4.6, 1.3, 2.6) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel900 })
		part(m, { Name = "PunchBag", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4.5, 2.2, 2.2), CFrame = cf * CFrame.new(4.6, 3.85, 2.6) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Red, Material = Enum.Material.Fabric })
	elseif st.Name == "UpgradeStation" then
		part(m, { Name = "Workbench", Size = Vector3.new(4.5, 0.5, 2.4), CFrame = cf * CFrame.new(-5, 3.2, 3.4), Color = C.Steel500 })
		part(m, { Name = "BenchLegs", Size = Vector3.new(4.1, 2.2, 2), CFrame = cf * CFrame.new(-5, 1.95, 3.4), Color = C.Steel900 })
		neon(m, Vector3.new(1.2, 0.8, 1.2), cf * CFrame.new(-5, 3.85, 3.4), st.Accent)
	elseif st.Name == "TradingPlaza" then
		for i, x in { -4.8, 4.8 } do
			part(m, { Name = "Plinth" .. i, Size = Vector3.new(2.4, 3, 2.4), CFrame = cf * CFrame.new(x, 2.5, 3.6), Color = C.Steel900 })
			neon(m, Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(x, 4.8, 3.6) * CFrame.Angles(math.rad(45), math.rad(45), 0), st.Accent)
		end
	elseif st.Name == "EventBoard" then
		part(m, { Name = "Mast", Size = Vector3.new(0.4, 8, 0.4), CFrame = cf * CFrame.new(5.6, 17.3, 4.2), Color = C.Steel500 })
		neon(m, Vector3.new(0.8, 0.8, 0.8), cf * CFrame.new(5.6, 21.5, 4.2), C.Red, false).Shape = Enum.PartType.Ball
	elseif st.Name == "CapsuleMachines" then
		for i, x in { -5, 5 } do
			local body = part(m, { Name = "Capsule" .. i, Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 3.4, 3.4), CFrame = cf * CFrame.new(x, 4, 2.5) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700 })
			local glass = part(m, { Name = "Glass", Shape = Enum.PartType.Ball, Size = Vector3.new(3.2, 3.2, 3.2), CFrame = cf * CFrame.new(x, 8, 2.5), Material = Enum.Material.Glass, Color = st.Accent, Transparency = 0.45, CanCollide = false })
			CollectionService:AddTag(glass, "WeatherAccent")
			prompt(body, "Use", "Capsule Machine", "Machines")
		end
	elseif st.Name == "ComponentStorage" then
		for row = 0, 2 do
			for col = -2, 2 do
				part(m, { Name = "Crate", Size = Vector3.new(2.2, 2, 2), CFrame = cf * CFrame.new(col * 2.6, 1.0 + 2.1 * row + 1, 4.5), Color = if (row + col) % 2 == 0 then C.Steel700 else C.Steel500 })
			end
		end
	elseif st.Name == "CollectionHall" then
		for i, x in { -5, 0, 5 } do
			part(m, { Name = "Case" .. i, Size = Vector3.new(3, 4, 3), CFrame = cf * CFrame.new(x, 3, 3.5), Material = Enum.Material.Glass, Transparency = 0.6, Color = C.Gold, CanCollide = false })
		end
	end
end

local function buildBridge(world: Instance)
	local m = model(world, "ArenaBridge")
	-- North gate of the hub (toward -Z) leading to the arena.
	local length = 70
	local startZ = -HUB_RADIUS + 2
	part(m, { Name = "Deck", Size = Vector3.new(18, 1, length), CFrame = CFrame.new(0, 0.2, startZ - length / 2), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	for _, side in { -1, 1 } do
		part(m, { Name = "Rail", Size = Vector3.new(0.6, 3, length), CFrame = CFrame.new(9 * side, 2, startZ - length / 2), Color = C.Steel900 })
		neon(m, Vector3.new(0.3, 0.3, length), CFrame.new(9 * side, 3.6, startZ - length / 2), C.Orange)
		-- Lamp posts along the rails, staggered.
		for i = 0, 1 do
			lampPost(m, Vector3.new(10.4 * side, 0, startZ - 18 - i * 34 - (if side > 0 then 17 else 0)), i == 0)
		end
	end
	-- Gate arch.
	part(m, { Name = "GateL", Size = Vector3.new(2, 16, 2), CFrame = CFrame.new(-10, 8, startZ), Color = C.Steel900 })
	part(m, { Name = "GateR", Size = Vector3.new(2, 16, 2), CFrame = CFrame.new(10, 8, startZ), Color = C.Steel900 })
	part(m, { Name = "GateTop", Size = Vector3.new(22, 3, 2), CFrame = CFrame.new(0, 17, startZ), Color = C.Steel900 })
	sign(m, CFrame.new(0, 17, startZ + 1.1) * CFrame.Angles(0, math.rad(180), 0), 20, "Arena", C.Red, "Robot boxing this way")
end

local ARENA_Z = -200

local function buildArena(world: Instance)
	local m = model(world, "Arena")
	local centre = CFrame.new(0, 0, ARENA_Z)

	-- Bowl floor.
	part(m, { Name = "ArenaFloor", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 150, 150), CFrame = centre * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel800, Material = Enum.Material.Concrete })

	-- The ring: raised platform, corner posts, ropes.
	local ring = model(m, "Ring")
	part(ring, { Name = "Platform", Size = Vector3.new(44, 4, 44), CFrame = centre * CFrame.new(0, 2.5, 0), Color = C.Steel700 })
	part(ring, { Name = "Apron", Size = Vector3.new(46, 0.6, 46), CFrame = centre * CFrame.new(0, 0.9, 0), Color = C.Steel900 })
	part(ring, { Name = "Canvas", Size = Vector3.new(40, 0.3, 40), CFrame = centre * CFrame.new(0, 4.6, 0), Color = Color3.fromRGB(28, 34, 52), Material = Enum.Material.Fabric })
	neon(ring, Vector3.new(40, 0.35, 0.4), centre * CFrame.new(0, 4.7, 0), C.Orange, false) -- centre line
	local corners = { { -20, -20, C.Blue }, { 20, -20, C.Red }, { 20, 20, C.Blue }, { -20, 20, C.Red } }
	for i, c in corners do
		local post = part(ring, { Name = "Post" .. i, Size = Vector3.new(1.5, 8, 1.5), CFrame = centre * CFrame.new(c[1], 8.5, c[2]), Color = C.Steel900 })
		neon(ring, Vector3.new(1.7, 1, 1.7), centre * CFrame.new(c[1], 12.6, c[2]), c[3], false)
		light(post, "PointLight", c[3], 12, 1)
	end
	for _, h in { 6.5, 8.5, 10.5 } do
		neon(ring, Vector3.new(40, 0.3, 0.3), centre * CFrame.new(0, h, -20), C.White, false)
		neon(ring, Vector3.new(40, 0.3, 0.3), centre * CFrame.new(0, h, 20), C.White, false)
		neon(ring, Vector3.new(0.3, 0.3, 40), centre * CFrame.new(-20, h, 0), C.White, false)
		neon(ring, Vector3.new(0.3, 0.3, 40), centre * CFrame.new(20, h, 0), C.White, false)
	end
	-- Fighter spawn markers (Person 2 places robots here).
	for name, x in { RedCorner = -12, BlueCorner = 12 } do
		local marker = part(ring, { Name = name, Size = Vector3.new(4, 0.2, 4), CFrame = centre * CFrame.new(x, 4.8, 0), Transparency = 1, CanCollide = false })
		marker:SetAttribute("ArenaMarker", name)
	end

	-- Spectator stands: 4 sides x 5 tiers, each side split by an 18-stud centre aisle
	-- (the bridge entry and the two robot tunnels come through the aisles).
	local stands = model(m, "Stands")
	local crowd = model(m, "Crowd")
	local rng = Random.new(42) -- fixed seed: the same crowd every build
	local crowdColors = { C.Steel500, C.Steel700, C.Blue, C.Orange, C.Purple, C.Red, C.Green }
	local AISLE, SIDE_WIDTH = 18, 70
	local segment = (SIDE_WIDTH - AISLE) / 2
	for side = 0, 3 do
		local rot = CFrame.Angles(0, math.rad(side * 90), 0)
		for _, half in { -1, 1 } do
			local x = half * (AISLE / 2 + segment / 2)
			for tier = 0, 4 do
				local dist = 40 + tier * 5
				local height = 2 + tier * 2.2
				part(stands, {
					Name = "Tier",
					Size = Vector3.new(segment, height, 5),
					CFrame = centre * rot * CFrame.new(x, height / 2, dist),
					Color = if tier % 2 == 0 then C.Steel700 else C.Steel800,
				})
				-- Seat lip along the front edge of each tier.
				part(stands, { Name = "SeatLip", Size = Vector3.new(segment, 0.3, 0.8), CFrame = centre * rot * CFrame.new(x, height + 0.15, dist - 2.1), Color = C.Steel500, CanCollide = false })
				-- A few robot spectators per tier.
				for _ = 1, 2 do
					local cx = x + rng:NextNumber(-segment / 2 + 1.5, segment / 2 - 1.5)
					local col = crowdColors[rng:NextInteger(1, #crowdColors)]
					local base = centre * rot * CFrame.new(cx, height, dist + 0.6)
					part(crowd, { Name = "Fan", Size = Vector3.new(1.4, 1.8, 1), CFrame = base * CFrame.new(0, 0.9, 0), Color = col, CanCollide = false })
					part(crowd, { Name = "FanHead", Size = Vector3.new(1, 0.9, 0.9), CFrame = base * CFrame.new(0, 2.25, 0), Color = C.Steel900, CanCollide = false })
					neon(crowd, Vector3.new(0.8, 0.2, 0.1), base * CFrame.new(0, 2.3, -0.46), C.Cyan, false)
				end
			end
			neon(stands, Vector3.new(segment, 0.4, 0.4), centre * rot * CFrame.new(x, 2.2, 37.4), if side % 2 == 0 then C.Blue else C.Purple)
		end
	end

	-- Outer wall around the bowl, open at the four aisles.
	local wall = model(m, "OuterWall")
	local WALL_R = 77
	for i = 0, 35 do
		local deg = i * 10
		local fromAisle = deg % 90
		if fromAisle > 10 and fromAisle < 80 then
			local a = math.rad(deg)
			local cf = centre * CFrame.new(math.cos(a) * WALL_R, 6, math.sin(a) * WALL_R) * CFrame.Angles(0, -a + math.rad(90), 0)
			part(wall, { Name = "Wall", Size = Vector3.new(13.6, 12, 2), CFrame = cf, Color = C.Steel800, Material = Enum.Material.Metal })
			neon(wall, Vector3.new(13.6, 0.35, 2.1), cf * CFrame.new(0, 5.2, 0), if i % 2 == 0 then C.Blue else C.Purple)
		end
	end

	-- Giant screens on the four sides, facing the ring.
	for side = 0, 3 do
		local rot = CFrame.Angles(0, math.rad(side * 90 + 180), 0)
		local cf = centre * rot * CFrame.new(0, 28, -68)
		local scr = part(m, { Name = "GiantScreen", Size = Vector3.new(34, 18, 1), CFrame = cf * CFrame.Angles(0, math.rad(180), 0), Color = C.Steel900 })
		scr:SetAttribute("ArenaScreen", side + 1) -- Person 2/3: match broadcast target
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.LightInfluence = 0
		gui.Parent = scr
		local t = Instance.new("TextLabel")
		t.BackgroundColor3 = C.Steel900
		t.Size = UDim2.fromScale(1, 1)
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.Text = "IRONCLASH\nNEXT BOUT SOON"
		t.TextColor3 = C.Orange
		t.Parent = gui
		-- Two struts at the screen's edges, outside the 18-stud aisle.
		for _, sx in { -15, 15 } do
			part(m, { Name = "ScreenStrut", Size = Vector3.new(2, 20, 2), CFrame = cf * CFrame.new(sx, -18, 0), Color = C.Steel900 })
		end
	end

	-- Overhead lighting truss with a few spotlights (kept low for performance).
	local truss = model(m, "LightingRig")
	for _, side in { -1, 1 } do
		part(truss, { Name = "Truss", Size = Vector3.new(60, 1.5, 1.5), CFrame = centre * CFrame.new(0, 38, 24 * side), Color = C.Steel900 })
		part(truss, { Name = "Truss", Size = Vector3.new(1.5, 1.5, 60), CFrame = centre * CFrame.new(24 * side, 38, 0), Color = C.Steel900 })
	end
	for _, x in { -20, 20 } do
		for _, z in { -20, 20 } do
			local lamp = part(truss, { Name = "Spot", Size = Vector3.new(2.5, 2, 2.5), CFrame = centre * CFrame.new(x * 0.9, 36.5, z * 0.9), Color = C.Steel700 })
			local l = Instance.new("SpotLight")
			l.Face = Enum.NormalId.Bottom
			l.Angle = 55
			l.Range = 45
			l.Brightness = 3
			l.Color = C.White
			l.Shadows = true
			l.Parent = lamp
		end
	end

	-- Robot entrance tunnels at the ring's red and blue sides.
	for name, data in { RedEntrance = { -1, C.Red }, BlueEntrance = { 1, C.Blue } } do
		local dir = data[1]
		local tunnel = model(m, name)
		local base = centre * CFrame.new(dir * 62, 0, 0)
		part(tunnel, { Name = "Roof", Size = Vector3.new(14, 1.5, 14), CFrame = base * CFrame.new(0, 12, 0), Color = C.Steel900 })
		part(tunnel, { Name = "WallA", Size = Vector3.new(14, 12, 1.5), CFrame = base * CFrame.new(0, 6, -7), Color = C.Steel800 })
		part(tunnel, { Name = "WallB", Size = Vector3.new(14, 12, 1.5), CFrame = base * CFrame.new(0, 6, 7), Color = C.Steel800 })
		-- Lit frame around the tunnel mouth (facing the ring).
		local mouth = base * CFrame.new(-dir * 7.2, 0, 0)
		for _, z in { -6.2, 6.2 } do
			neon(tunnel, Vector3.new(0.4, 11, 0.5), mouth * CFrame.new(0, 5.5, z), data[2], false)
		end
		local glow = neon(tunnel, Vector3.new(0.4, 0.5, 12.9), mouth * CFrame.new(0, 11, 0), data[2], false)
		light(glow, "PointLight", data[2], 20, 2)
		local marker = part(tunnel, { Name = "EntranceMarker", Size = Vector3.new(4, 0.2, 4), CFrame = base * CFrame.new(0, 0.9, 0), Transparency = 1, CanCollide = false })
		marker:SetAttribute("ArenaMarker", name)
	end

	-- Ramp from the bridge into the arena, with a fight terminal beside it.
	local deckZ = -HUB_RADIUS - 70 - 10
	part(m, { Name = "EntryDeck", Size = Vector3.new(18, 1, 24), CFrame = CFrame.new(0, 0.2, deckZ), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	local tpos = Vector3.new(12.5, 0, deckZ + 8)
	local tcf = CFrame.lookAt(tpos, tpos + Vector3.new(-1, 0, 0))
	local terminal = part(m, { Name = "FightTerminal", Size = Vector3.new(4.5, 4, 2.4), CFrame = tcf * CFrame.new(0, 2, 0), Color = C.Steel900 })
	local tscreen = neon(m, Vector3.new(3.6, 1.6, 0.2), tcf * CFrame.new(0, 3.6, -1.1) * CFrame.Angles(math.rad(-25), 0, 0), C.Red)
	tscreen.Transparency = 0.2
	light(terminal, "PointLight", C.Red, 12, 1)
	sign(m, tcf * CFrame.new(0, 7.5, 0.6), 6, "Fights", C.Red)
	prompt(terminal, "Fight", "Fight Terminal", "Fight")
end

-- Factory skyline around the edge of the map, so the world doesn't end in empty floor.
local BUILDINGS = {
	{ -215, 110, 50, 60, 36 }, { 215, 110, 46, 75, 36 }, { -90, 140, 60, 45, 30 }, { 90, 140, 50, 55, 30 },
	{ -235, -40, 50, 90, 36 }, { 235, -60, 60, 70, 36 }, { -235, -200, 70, 80, 40 }, { 235, -220, 60, 95, 40 },
	{ -170, -335, 70, 60, 36 }, { 170, -335, 60, 85, 36 }, { 0, -350, 80, 50, 24 },
}

local function buildBackdrop(world: Instance)
	local m = folder(world, "Backdrop")
	for i, b in BUILDINGS do
		local x, z, w, h, d = b[1], b[2], b[3], b[4], b[5]
		local cf = CFrame.lookAt(Vector3.new(x, h / 2, z), Vector3.new(0, h / 2, -100))
		part(m, { Name = "Factory", Size = Vector3.new(w, h, d), CFrame = cf, Color = if i % 2 == 0 then C.Steel800 else C.Steel900, Material = Enum.Material.Concrete, CastShadow = false })
		part(m, { Name = "RoofUnit", Size = Vector3.new(w * 0.35, 5, d * 0.4), CFrame = cf * CFrame.new(-w * 0.2, h / 2 + 2.5, 0), Color = C.Steel700, CastShadow = false })
		part(m, { Name = "Chimney", Shape = Enum.PartType.Cylinder, Size = Vector3.new(22, 5, 5), CFrame = cf * CFrame.new(w * 0.28, h / 2 + 11, d * 0.15) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700, CastShadow = false })
		neon(m, Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(w * 0.28, h / 2 + 22.6, d * 0.15), C.Red, false).Shape = Enum.PartType.Ball
		-- Lit window bands on the side facing the arena and hub.
		local floors = math.floor((h - 8) / 14)
		for f = 1, floors do
			local band = neon(m, Vector3.new(w * 0.8, 1.4, 0.3), cf * CFrame.new(0, -h / 2 + f * 14, -d / 2 - 0.2), if (i + f) % 3 == 0 then C.Blue else C.Warm, false)
			band.Transparency = 0.35
		end
	end
end

----------------------------------------------------------------------
-- Seasonal decoration sets (stored in ServerStorage, swapped in by DecorationService)
----------------------------------------------------------------------

-- A stylised pine tree: stacked tapering discs, baubles and a star. Height is about 22 * scale.
local function pineTree(parent: Instance, pos: Vector3, scale: number)
	local m = model(parent, "Tree")
	local s = scale
	part(m, { Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4 * s, 2.2 * s, 2.2 * s), CFrame = CFrame.new(pos + Vector3.new(0, 2 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Bark, Material = Enum.Material.Wood })
	local baubleColors = { C.Red, C.Gold, C.Blue, C.White }
	local y = 3.5 * s
	for tier = 0, 2 do
		local bottom = (14 - tier * 3.6) * s
		for slice = 0, 4 do
			local d = bottom * (1 - slice * 0.19)
			part(m, {
				Name = "Needles",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.3 * s, d, d),
				CFrame = CFrame.new(pos + Vector3.new(0, y + slice * 1.1 * s, 0)) * CFrame.Angles(0, math.rad(slice * 17), math.rad(90)),
				Color = if slice == 4 then C.Snow else C.Pine,
				Material = if slice == 4 then Enum.Material.Snow else Enum.Material.Grass,
			})
		end
		for k = 0, 5 do
			local a = math.rad(k * 60 + tier * 30)
			local r = bottom * 0.5 - 0.3 * s
			part(m, {
				Name = "Bauble",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(1, 1, 1) * 0.9 * s,
				CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * r, y - 0.4 * s, math.sin(a) * r)),
				Color = baubleColors[(k + tier) % #baubleColors + 1],
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
			})
		end
		y += 5.2 * s
	end
	-- Star: two crossed eight-point plates.
	local top = pos + Vector3.new(0, y + 0.6 * s, 0)
	for _, yaw in { 0, 90 } do
		for _, roll in { 0, 45 } do
			local star = neon(m, Vector3.new(2.2, 2.2, 0.3) * s, CFrame.new(top) * CFrame.Angles(0, math.rad(yaw), math.rad(roll)), C.Gold, false)
			star.Name = "Star"
		end
	end
	local glow = part(m, { Name = "StarGlow", Size = Vector3.new(0.5, 0.5, 0.5), CFrame = CFrame.new(top), Transparency = 1, CanCollide = false })
	local l = Instance.new("PointLight") -- not tagged WeatherAccent: the star stays gold whatever the weather
	l.Color = C.Gold
	l.Range = 18 * s
	l.Brightness = 1.2
	l.Shadows = false
	l.Parent = glow
	return m
end

local function gift(parent: Instance, cf: CFrame, size: Vector3, color: Color3, ribbon: Color3)
	part(parent, { Name = "Gift", Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic })
	part(parent, { Name = "Ribbon", Size = Vector3.new(size.X + 0.05, size.Y + 0.05, size.Z * 0.18), CFrame = cf, Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(parent, { Name = "Ribbon", Size = Vector3.new(size.X * 0.18, size.Y + 0.05, size.Z + 0.05), CFrame = cf, Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(parent, { Name = "Bow", Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.5, 0.7) * math.min(size.X, 2.4), CFrame = cf * CFrame.new(0, size.Y / 2 + 0.1, 0), Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
end

-- A snowman in robot style: snow body, glowing visor eyes, a bucket hat.
local function snowBot(parent: Instance, pos: Vector3, facing: Vector3)
	local m = model(parent, "SnowBot")
	local cf = CFrame.lookAt(pos, Vector3.new(facing.X, pos.Y, facing.Z))
	for _, b in { { 5, 2.2 }, { 3.8, 5.8 }, { 2.8, 8.7 } } do
		part(m, { Name = "Snow", Shape = Enum.PartType.Ball, Size = Vector3.new(b[1], b[1], b[1]), CFrame = cf * CFrame.new(0, b[2], 0), Color = C.Snow, Material = Enum.Material.Snow })
	end
	neon(m, Vector3.new(1.8, 0.35, 0.3), cf * CFrame.new(0, 9, -1.3), C.Cyan, false) -- visor
	part(m, { Name = "Nose", Size = Vector3.new(0.4, 0.4, 1.4), CFrame = cf * CFrame.new(0, 8.4, -1.8), Color = C.Orange, Material = Enum.Material.SmoothPlastic })
	part(m, { Name = "Hat", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 2.2, 2.2), CFrame = cf * CFrame.new(0, 10.6, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700 })
	part(m, { Name = "Scarf", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.7, 3.6, 3.6), CFrame = cf * CFrame.new(0, 7.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Red, Material = Enum.Material.Fabric })
	for _, side in { -1, 1 } do
		part(m, { Name = "Arm", Size = Vector3.new(3, 0.3, 0.3), CFrame = cf * CFrame.new(2.6 * side, 6.6, 0) * CFrame.Angles(0, 0, math.rad(25 * side)), Color = C.Steel500 })
	end
end

-- Red and white striped candy cane, about 6 studs tall, hook toward `hookDir`.
local function candyCane(parent: Instance, pos: Vector3, hookDir: number)
	local m = model(parent, "CandyCane")
	for i = 0, 5 do
		part(m, { Name = "Stripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.6, 0.6), CFrame = CFrame.new(pos + Vector3.new(0, 0.5 + i, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = if i % 2 == 0 then C.Red else C.White, Material = Enum.Material.SmoothPlastic })
	end
	for i, a in { 30, 90, 150 } do
		local r = math.rad(a)
		part(m, {
			Name = "Hook",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 0.6, 0.6),
			CFrame = CFrame.new(pos + Vector3.new(hookDir * (0.8 - math.cos(r) * 0.8), 6 + math.sin(r) * 0.8, 0)) * CFrame.Angles(0, 0, (math.rad(90) - r) * hookDir),
			Color = if i % 2 == 0 then C.Red else C.White,
			Material = Enum.Material.SmoothPlastic,
		})
	end
end

local function buildWinterDecor(lib: Instance)
	local m = model(lib, "Winter")

	-- The festival tree beside the spawn, with gifts underneath, and a smaller one opposite.
	local treePos = Vector3.new(-24, 0.4, 20)
	pineTree(m, treePos, 1)
	pineTree(m, Vector3.new(24, 0.4, 20), 0.6)
	local giftColors = { C.Red, C.Green, C.Gold, C.Blue, C.Purple }
	local ribbons = { C.Gold, C.Red, C.White, C.Gold, C.Gold }
	local rng = Random.new(25)
	for i = 1, 9 do
		local a = math.rad(i * 40 + 10)
		local r = 6.5 + (i % 2) * 1.6
		local size = Vector3.new(rng:NextNumber(1.6, 2.6), rng:NextNumber(1.2, 2.2), rng:NextNumber(1.6, 2.6))
		local cf = CFrame.new(treePos + Vector3.new(math.cos(a) * r, size.Y / 2, math.sin(a) * r)) * CFrame.Angles(0, a, 0)
		gift(m, cf, size, giftColors[(i % #giftColors) + 1], ribbons[(i % #ribbons) + 1])
	end

	-- Two snow robots greeting players at the spawn.
	snowBot(m, Vector3.new(-15, 0.4, 28), Vector3.new(0, 0, 34))
	snowBot(m, Vector3.new(15, 0.4, 28), Vector3.new(0, 0, 34))

	-- Candy canes lining the walkway to the arena gate.
	for i = 0, 3 do
		local z = -16 - i * 13
		candyCane(m, Vector3.new(-6, 0.4, z), -1)
		candyCane(m, Vector3.new(6, 0.4, z), 1)
	end

	-- Garlands of lights strung between the lamp posts (none across the gate).
	local bulbColors = { C.Red, C.Green, C.Gold, C.Blue }
	local angles = postAngles()
	for i = 1, #angles - 1 do
		local a = hubPoint(angles[i], POST_RADIUS, 0.4 + POST_TOP)
		local b = hubPoint(angles[i + 1], POST_RADIUS, 0.4 + POST_TOP)
		for k = 1, 9 do
			local t = k / 10
			local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 3, 0)
			part(m, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.65, 0.65, 0.65), CFrame = CFrame.new(p), Material = Enum.Material.Neon, Color = bulbColors[(i + k) % #bulbColors + 1], CanCollide = false, CastShadow = false })
		end
	end
	-- Lights spiralling up the centre display's posts.
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local x, z = math.cos(a) * 7.6, math.sin(a) * 7.6
		for j = 0, 7 do
			local s = math.rad(j * 90)
			part(m, {
				Name = "Bulb",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.5, 0.5, 0.5),
				CFrame = CFrame.new(x + math.cos(s) * 0.7, 4 + j * 2.1, z + math.sin(s) * 0.7),
				Material = Enum.Material.Neon,
				Color = bulbColors[(j + k) % #bulbColors + 1],
				CanCollide = false,
				CastShadow = false,
			})
		end
	end

	-- Snow on the roofs: every station, the lamp posts, the centre canopy and the arena gate.
	for _, st in STATIONS do
		local cf = CFrame.lookAt(hubPoint(st.Angle, STATION_RADIUS), Vector3.new(0, 0, 0))
		part(m, { Name = "SnowCap", Size = Vector3.new(17.2, 0.7, 5.2), CFrame = cf * CFrame.new(0, 13.6, 4.2), Color = C.Snow, Material = Enum.Material.Snow })
		-- A little drift at each platform corner.
		for _, side in { -1, 1 } do
			part(m, { Name = "Drift", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 2, 4), CFrame = cf * CFrame.new(8.4 * side, 0.6, 5), Color = C.Snow, Material = Enum.Material.Snow, CanCollide = false })
		end
	end
	for _, angle in angles do
		local p = hubPoint(angle, POST_RADIUS, 0.4)
		part(m, { Name = "SnowCap", Size = Vector3.new(2.4, 0.4, 2.4), CFrame = CFrame.new(p + Vector3.new(0, 14.4, 0)), Color = C.Snow, Material = Enum.Material.Snow })
		part(m, { Name = "Drift", Shape = Enum.PartType.Ball, Size = Vector3.new(4.5, 1.8, 4.5), CFrame = CFrame.new(p + Vector3.new(0, 0.1, 0)), Color = C.Snow, Material = Enum.Material.Snow, CanCollide = false })
	end
	part(m, { Name = "SnowCap", Size = Vector3.new(13.4, 0.7, 13.4), CFrame = CFrame.new(0, 22.3, 0), Color = C.Snow, Material = Enum.Material.Snow })
	part(m, { Name = "SnowCap", Size = Vector3.new(22.4, 0.7, 2.4), CFrame = CFrame.new(0, 18.8, -HUB_RADIUS + 2), Color = C.Snow, Material = Enum.Material.Snow })
	-- Garland over the arena gate.
	for k = 1, 11 do
		local t = k / 12
		local p = Vector3.new(-10 + 20 * t, 14.6 - math.sin(t * math.pi) * 2.2, -HUB_RADIUS + 3.9)
		part(m, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.7, 0.7), CFrame = CFrame.new(p), Material = Enum.Material.Neon, Color = bulbColors[k % #bulbColors + 1], CanCollide = false, CastShadow = false })
	end
	-- A Christmas tree at the arena entrance.
	pineTree(m, Vector3.new(-15, 0.8, -HUB_RADIUS - 70 - 4), 0.55)
end

local function buildHalloweenDecor(lib: Instance)
	local m = model(lib, "Halloween")
	-- A carved pumpkin at the foot of every lamp post.
	for i, angle in postAngles() do
		local pos = hubPoint(angle, POST_RADIUS - 2.6, 1.8)
		part(m, { Name = "Pumpkin", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 2.6, 3), CFrame = CFrame.new(pos), Color = C.Orange, Material = Enum.Material.SmoothPlastic })
		local glow = part(m, { Name = "Glow", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 180, 60), CanCollide = false })
		if i % 3 == 0 then
			light(glow, "PointLight", C.Orange, 10, 1)
		end
	end
	-- Tombstones between the stations.
	for i, angle in { 36, 72, 180, 324 } do
		local pos = hubPoint(angle, 61, 2.4)
		part(m, { Name = "Tombstone", Size = Vector3.new(3, 4, 0.8), CFrame = CFrame.lookAt(pos, Vector3.new(0, 2.4, 0)) * CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 5 else -6)), Color = C.Steel500, Material = Enum.Material.Slate })
	end
end

----------------------------------------------------------------------

export type Options = { RemoveDefaults: boolean?, SetLighting: boolean? }

function WorldBuilder.Build(options: Options?)
	local opts: Options = options or {}
	local old = workspace:FindFirstChild("IRONCLASH_World")
	if old then
		old:Destroy()
	end
	local oldLib = ServerStorage:FindFirstChild("IRONCLASH_SeasonDecor")
	if oldLib then
		oldLib:Destroy()
	end
	local removed = {}
	if opts.RemoveDefaults then
		for _, child in workspace:GetChildren() do
			if child.Name == "Baseplate" or (child:IsA("SpawnLocation") and child.Name == "SpawnLocation") then
				table.insert(removed, child:GetFullName())
				child:Destroy()
			end
		end
	end

	-- Build each section outside the DataModel, then parent it (keeps Studio responsive).
	local world = Instance.new("Folder")
	world.Name = "IRONCLASH_World"
	world.Parent = workspace

	local steps = { buildGround, buildProps, buildCentre, buildBridge, buildArena, buildBackdrop }
	for _, step in steps do
		local holder = Instance.new("Folder")
		step(holder)
		for _, c in holder:GetChildren() do
			c.Parent = world
		end
		holder:Destroy()
		task.wait()
	end
	for _, st in STATIONS do
		local holder = Instance.new("Folder")
		buildStation(holder, st)
		for _, c in holder:GetChildren() do
			c.Parent = world
		end
		holder:Destroy()
	end
	folder(world, "SeasonDecor")
	task.wait()

	local lib = Instance.new("Folder")
	lib.Name = "IRONCLASH_SeasonDecor"
	buildWinterDecor(lib)
	buildHalloweenDecor(lib)
	lib.Parent = ServerStorage

	-- Base lighting (the weather presenter blends from here). Place-wide, so only when asked.
	-- Lighting.Technology can't be set by scripts: set it to Future by hand in Studio (Lighting > Technology).
	if opts.SetLighting then
		Lighting.EnvironmentDiffuseScale = 0.5
		Lighting.EnvironmentSpecularScale = 0.6
		Lighting.GlobalShadows = true
		Lighting.ClockTime = 17.2
		if not Lighting:FindFirstChildOfClass("Bloom") then
			local bloom = Instance.new("BloomEffect")
			bloom.Intensity = 0.6
			bloom.Size = 28
			bloom.Threshold = 1.6
			bloom.Parent = Lighting
		end
	end

	local count = 0
	for _, d in world:GetDescendants() do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	return { parts = count, stations = #STATIONS, removed = removed, lighting = opts.SetLighting == true }
end

return WorldBuilder
