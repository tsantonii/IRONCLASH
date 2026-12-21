--[[
	WorldBuilder
	Owner: Person 3 (World, UI and Events)

	Builds the IRONCLASH world from code so it is version-controlled and
	reviewable: one compact, connected floor with the Workshop hub in the
	middle and ten fight rings around the edge (one per player in a 10-player
	server), plus the seasonal decoration sets. Rerunnable: it replaces
	Workspace.IRONCLASH_World and ServerStorage.IRONCLASH_SeasonDecor each time.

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

	Hooks for other owners:
	  - Rings: Models tagged "CombatRing" with a RingId (1-10) and WatchRadius, each with
	    ArenaMarker parts (RedCorner, BlueCorner, RedEntrance, BlueEntrance). Person 2's
	    BattleService gives every battle a free ring; walking up to a ring spectates it.
	    Invisible walls above the ropes keep players out: rings are for watching only.
	  - Fight screens: parts tagged "FightScreen". A ring's scoreboard has a RingId;
	    the two big billboards have Billboard = true. World/FightScreens draws them from
	    Person 2's BattleFeed.
	  - Spectator robots: Models tagged "Spectator" with a RingId; World/Crowd animates them.
	  - Station prompts carry an "OpensScreen" attribute; the client UI opens that screen.
	  - Parts tagged "WeatherAccent" are recoloured by the weather presenter.

	WorldBuilder.FindOverlaps(roots) lists objects that sit inside each other (see below).
	Build() runs it on the world with each season's decorations and reports the result.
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
	Oil = Color3.fromRGB(12, 12, 14),
	Rust = Color3.fromRGB(120, 70, 40),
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

local function prompt(parent: BasePart, action: string, objectText: string, screen: string?, distance: number?)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.MaxActivationDistance = distance or 12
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

-- A small spectator robot (about 5.5 studs tall), standing with its feet at `cf`, facing -Z.
-- Parts are named so World/Crowd can animate them: Body (the root), Head, Visor, ArmL, ArmR, Legs.
local function spectator(parent: Instance, cf: CFrame, accent: Color3, ringId: number): Model
	local m = model(parent, "Spectator")
	part(m, { Name = "Legs", Size = Vector3.new(1.8, 2.2, 1.1), CFrame = cf * CFrame.new(0, 1.1, 0), Color = C.Steel900, CanCollide = false })
	local body = part(m, { Name = "Body", Size = Vector3.new(2.4, 2, 1.5), CFrame = cf * CFrame.new(0, 3.2, 0), Color = accent, CanCollide = false })
	part(m, { Name = "Head", Size = Vector3.new(1.5, 1.1, 1.3), CFrame = cf * CFrame.new(0, 4.8, 0), Color = C.Steel700, CanCollide = false })
	neon(m, Vector3.new(1.2, 0.25, 0.1), cf * CFrame.new(0, 4.85, -0.68), C.Cyan, false).Name = "Visor"
	part(m, { Name = "ArmL", Size = Vector3.new(0.6, 1.9, 0.6), CFrame = cf * CFrame.new(-1.55, 3.05, 0), Color = C.Steel700, CanCollide = false })
	part(m, { Name = "ArmR", Size = Vector3.new(0.6, 1.9, 0.6), CFrame = cf * CFrame.new(1.55, 3.05, 0), Color = C.Steel700, CanCollide = false })
	m.PrimaryPart = body
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- arrives whole, so World/Crowd sees every part
	m:SetAttribute("RingId", ringId)
	CollectionService:AddTag(m, "Spectator")
	return m
end

----------------------------------------------------------------------
-- Layout
----------------------------------------------------------------------

local FLOOR_RADIUS = 176 -- the one connected floor
local FENCE_RADIUS = 172 -- perimeter fence (keeps players on the floor)
local HUB_RADIUS = 70 -- the plaza in the middle
local STATION_RADIUS = 54
local POST_RADIUS = 66
local RING_RADIUS = 120 -- ring centres
local RING_COUNT = 10
local RING_HALF = 18 -- half of the ring platform
local BLOCKER_HALF = 19.5 -- invisible walls, just outside the ropes
local BLOCKER_HEIGHT = 26 -- well above any jump
local WATCH_RADIUS = 32 -- studs from a ring's centre where its fight is spectated
local TREE_POS = Vector3.new(0, 0.4, -30) -- the giant Christmas tree (Winter set)

-- A point on the floor at `angle` degrees (0 = +X, 90 = +Z) and distance `r` from the centre.
local function hubPoint(angle: number, r: number, y: number?): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

-- Nine stations, evenly spaced, leaving the gap at 270 degrees for the giant tree.
type Station = { Name: string, Angle: number, Accent: Color3, Title: string, Sub: string, Screen: string?, Action: string }

local STATIONS: { Station } = {
	{ Name = "FightClub", Angle = 290, Accent = C.Red, Title = "Fights", Sub = "Campaign · PvP · Watch", Screen = "Fight", Action = "Fight" },
	{ Name = "UpgradeStation", Angle = 330, Accent = C.Green, Title = "Upgrades", Sub = "Upgrade · salvage · sell", Screen = "Robots", Action = "Upgrade" },
	{ Name = "CollectionHall", Angle = 10, Accent = C.Gold, Title = "Collection", Sub = "Every part ever found", Screen = "Collection", Action = "View" },
	{ Name = "EventBoard", Angle = 50, Accent = C.Purple, Title = "Events", Sub = "Weather · events · seasons", Screen = "Events", Action = "View" },
	{ Name = "TradingPlaza", Angle = 90, Accent = C.Cyan, Title = "Trading", Sub = "Coming soon", Screen = nil, Action = "Trade" },
	{ Name = "InspectionBay", Angle = 130, Accent = C.Pink, Title = "Showcase", Sub = "Show off your robot", Screen = nil, Action = "Inspect" },
	{ Name = "AssemblyStation", Angle = 170, Accent = C.Blue, Title = "Robots", Sub = "Build your robots", Screen = "Robots", Action = "Build" },
	{ Name = "ComponentStorage", Angle = 210, Accent = C.Steel500, Title = "Storage", Sub = "Your parts", Screen = "Robots", Action = "Open" },
	{ Name = "CraftStation", Angle = 250, Accent = C.Orange, Title = "Craft", Sub = "Make new parts", Screen = "Craft", Action = "Craft" },
}

-- Lamp posts sit half-way between stations.
local function postAngles(): { number }
	local list = {}
	for i = 0, 8 do
		table.insert(list, (30 + i * 40) % 360)
	end
	return list
end

-- Ring i (1-10) sits at angle (i - 1) * 36. Its frame looks at the hub: local -Z faces the middle.
local function ringFrame(i: number): CFrame
	local pos = hubPoint((i - 1) * 36, RING_RADIUS)
	return CFrame.lookAt(pos, Vector3.new(0, 0, 0))
end

-- Things that sit between two rings use the angle half-way between them.
local function betweenRings(i: number): number
	return (i - 1) * 36 + 18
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

----------------------------------------------------------------------
-- Sections
----------------------------------------------------------------------

local function buildGround(world: Instance)
	local g = folder(world, "Ground")
	-- One round floor: everything is on it, nothing to cross.
	part(g, {
		Name = "Floor",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, FLOOR_RADIUS * 2, FLOOR_RADIUS * 2),
		CFrame = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = C.Steel900,
		Material = Enum.Material.Concrete,
	})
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
	-- A lit walkway ring between the plaza and the fight rings, with hazard edges.
	for i = 0, 47 do
		local a = math.rad(i * 7.5)
		local cf = CFrame.new(math.cos(a) * 86, 0.06, math.sin(a) * 86) * CFrame.Angles(0, -a, 0)
		part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 11.4), CFrame = cf, Color = C.Steel700, CastShadow = false })
		for _, side in { -1, 1 } do
			part(g, { Name = "Hazard", Size = Vector3.new(0.4, 0.14, 11.4), CFrame = cf * CFrame.new(4.2 * side, 0.01, 0), Color = C.Gold, Material = Enum.Material.SmoothPlastic, CastShadow = false })
		end
	end
	-- Walkway from the spawn to the centre display.
	part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 14), CFrame = CFrame.new(0, 0.46, 16), Color = C.Steel700 })
	for _, side in { -1, 1 } do
		part(g, { Name = "Hazard", Size = Vector3.new(0.4, 0.14, 14), CFrame = CFrame.new(4.2 * side, 0.47, 16), Color = C.Gold, Material = Enum.Material.SmoothPlastic, CastShadow = false })
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(0, 0.6, 28)
	spawn.Material = Enum.Material.DiamondPlate
	spawn.Color = C.Steel700
	spawn.Duration = 0
	spawn.Parent = g
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
end

local function buildLamps(world: Instance)
	local f = folder(world, "Lamps")
	-- Around the plaza edge (every other one lit, to keep lights cheap).
	for i, angle in postAngles() do
		lampPost(f, hubPoint(angle, POST_RADIUS, 0.4), i % 2 == 1)
	end
end

-- Workshop clutter: crate stacks and barrels between the rings, on the inner walkway edge.
local function crateStack(parent: Instance, base: CFrame, seed: number)
	local m = model(parent, "CrateStack")
	part(m, { Name = "Crate", Size = Vector3.new(3, 3, 3), CFrame = base * CFrame.new(-1.6, 1.5, 0) * CFrame.Angles(0, math.rad(8 * seed), 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	part(m, { Name = "Crate", Size = Vector3.new(2.2, 2.2, 2.2), CFrame = base * CFrame.new(-1.4, 4.1, 0.2) * CFrame.Angles(0, math.rad(-20), 0), Color = C.Steel500, Material = Enum.Material.Metal })
	for j, x in { 1.6, 3.4 } do
		part(m, {
			Name = "Barrel",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 1.8, 1.8),
			CFrame = base * CFrame.new(x, 1.5, if j == 1 then -0.8 else 0.9) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if (seed + j) % 2 == 0 then C.Orange else C.Red,
			Material = Enum.Material.Metal,
		})
	end
	m.WorldPivot = base
	return m
end

local function buildProps(world: Instance)
	local f = folder(world, "Props")
	for i = 1, RING_COUNT do
		local angle = betweenRings(i)
		if angle ~= 18 and angle ~= 198 then -- the two billboards stand there
			crateStack(f, CFrame.lookAt(hubPoint(angle, 100, 0), Vector3.new(0, 0, 0)), i)
		end
	end
	-- Floor vents with steam, near the fence between the rings.
	for i = 1, RING_COUNT do
		local cf = CFrame.lookAt(hubPoint(betweenRings(i), 152, 0), Vector3.new(0, 0, 0))
		local m = model(f, "Vent")
		part(m, { Name = "Frame", Size = Vector3.new(5, 0.6, 5), CFrame = cf * CFrame.new(0, 0.3, 0), Color = C.Steel700 })
		local grate = part(m, { Name = "Grate", Size = Vector3.new(4, 0.2, 4), CFrame = cf * CFrame.new(0, 0.62, 0), Color = C.Steel900, Material = Enum.Material.DiamondPlate })
		local steam = Instance.new("ParticleEmitter")
		steam.Name = "Steam"
		steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		steam.Color = ColorSequence.new(Color3.fromRGB(210, 215, 225))
		steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
		steam.Lifetime = NumberRange.new(2.5, 4)
		steam.Rate = 6
		steam.Speed = NumberRange.new(4, 7)
		steam.SpreadAngle = Vector2.new(12, 12)
		steam.EmissionDirection = Enum.NormalId.Top
		steam.Parent = grate
		m.WorldPivot = cf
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
	elseif st.Name == "CraftStation" then
		for i, x in { -5, 5 } do
			local body = part(m, { Name = "Capsule" .. i, Shape = Enum.PartType.Cylinder, Size = Vector3.new(6, 3.4, 3.4), CFrame = cf * CFrame.new(x, 4, 2.5) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700 })
			local glass = part(m, { Name = "Glass", Shape = Enum.PartType.Ball, Size = Vector3.new(3.2, 3.2, 3.2), CFrame = cf * CFrame.new(x, 8, 2.5), Material = Enum.Material.Glass, Color = st.Accent, Transparency = 0.45, CanCollide = false })
			CollectionService:AddTag(glass, "WeatherAccent")
			prompt(body, "Craft", "Craft Machine", "Craft")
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
	m.WorldPivot = cf
end

-- One fight ring: raised canvas, corner posts, ropes, invisible walls (watch only), two floodlight
-- towers, a hanging four-sided scoreboard, a name sign, and Person 2's arena markers.
local function buildRing(parent: Instance, i: number)
	local base = ringFrame(i)
	local accent = if i % 2 == 0 then C.Blue else C.Red
	local m = model(parent, "Ring" .. i)

	part(m, { Name = "Platform", Size = Vector3.new(RING_HALF * 2, 3, RING_HALF * 2), CFrame = base * CFrame.new(0, 1.5, 0), Color = C.Steel700 })
	neon(m, Vector3.new(RING_HALF * 2 + 0.2, 0.3, RING_HALF * 2 + 0.2), base * CFrame.new(0, 0.4, 0), accent)
	local canvasHalf = RING_HALF - 1
	part(m, { Name = "Canvas", Size = Vector3.new(canvasHalf * 2, 0.3, canvasHalf * 2), CFrame = base * CFrame.new(0, 3.15, 0), Color = Color3.fromRGB(28, 34, 52), Material = Enum.Material.Fabric })
	neon(m, Vector3.new(0.4, 0.05, canvasHalf * 2), base * CFrame.new(0, 3.32, 0), C.Orange, false) -- centre line
	-- Corner posts (red / blue) and three ropes per side.
	local c = canvasHalf - 0.5
	for k, corner in { { -c, -c, C.Red }, { c, -c, C.Blue }, { c, c, C.Red }, { -c, c, C.Blue } } do
		part(m, { Name = "Post" .. k, Size = Vector3.new(1.4, 8, 1.4), CFrame = base * CFrame.new(corner[1], 7, corner[2]), Color = C.Steel900 })
		neon(m, Vector3.new(1.6, 0.9, 1.6), base * CFrame.new(corner[1], 11.2, corner[2]), corner[3], false)
	end
	for _, h in { 5.6, 7.6, 9.6 } do
		neon(m, Vector3.new(c * 2, 0.3, 0.3), base * CFrame.new(0, h, -c), C.White, false)
		neon(m, Vector3.new(c * 2, 0.3, 0.3), base * CFrame.new(0, h, c), C.White, false)
		neon(m, Vector3.new(0.3, 0.3, c * 2), base * CFrame.new(-c, h, 0), C.White, false)
		neon(m, Vector3.new(0.3, 0.3, c * 2), base * CFrame.new(c, h, 0), C.White, false)
	end
	-- Arena markers (Person 2): fighters start at the corners of the red-blue axis.
	for name, x in { RedCorner = -10, BlueCorner = 10, RedEntrance = -14, BlueEntrance = 14 } do
		local marker = part(m, { Name = name, Size = Vector3.new(4, 0.2, 4), CFrame = base * CFrame.new(x, 3.4, 0), Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
		marker:SetAttribute("ArenaMarker", name)
	end
	-- Invisible walls just outside the ropes: walk up and watch, but no jumping in.
	for _, wall in {
		{ Vector3.new(BLOCKER_HALF * 2 + 1, BLOCKER_HEIGHT, 1), CFrame.new(0, BLOCKER_HEIGHT / 2, -BLOCKER_HALF) },
		{ Vector3.new(BLOCKER_HALF * 2 + 1, BLOCKER_HEIGHT, 1), CFrame.new(0, BLOCKER_HEIGHT / 2, BLOCKER_HALF) },
		{ Vector3.new(1, BLOCKER_HEIGHT, BLOCKER_HALF * 2 + 1), CFrame.new(-BLOCKER_HALF, BLOCKER_HEIGHT / 2, 0) },
		{ Vector3.new(1, BLOCKER_HEIGHT, BLOCKER_HALF * 2 + 1), CFrame.new(BLOCKER_HALF, BLOCKER_HEIGHT / 2, 0) },
	} do
		part(m, { Name = "Blocker", Size = wall[1], CFrame = base * wall[2], Transparency = 1, CanCollide = true, CastShadow = false })
	end
	-- Floodlight towers on the hub side, aimed at the canvas.
	for _, side in { -1, 1 } do
		local foot = base * CFrame.new(23 * side, 0, -23)
		part(m, { Name = "TowerFoot", Size = Vector3.new(3, 1, 3), CFrame = foot * CFrame.new(0, 0.5, 0), Color = C.Steel900 })
		part(m, { Name = "Tower", Size = Vector3.new(1.2, 26, 1.2), CFrame = foot * CFrame.new(0, 14, 0), Color = C.Steel700 })
		local head = part(m, {
			Name = "Floodlight",
			Size = Vector3.new(4, 2.4, 1.6),
			CFrame = CFrame.lookAt((foot * CFrame.new(0, 27.5, 0)).Position, (base * CFrame.new(0, 3, 0)).Position),
			Color = C.Steel900,
		})
		neon(m, Vector3.new(3.4, 1.8, 0.2), head.CFrame * CFrame.new(0, 0, -0.85), C.Warm, false)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Angle = 50
		spot.Range = 60
		spot.Brightness = 2.5
		spot.Color = C.White
		spot.Shadows = false
		spot.Parent = head
	end
	-- Four-sided scoreboard hanging high over the canvas (World/FightScreens draws it).
	local board = part(m, { Name = "Scoreboard", Size = Vector3.new(12, 7, 12), CFrame = base * CFrame.new(0, 41, 0), Color = C.Steel900, CanCollide = false, CanQuery = false })
	board:SetAttribute("RingId", i)
	CollectionService:AddTag(board, "FightScreen")
	neon(m, Vector3.new(12.2, 0.3, 12.2), base * CFrame.new(0, 37.4, 0), accent)
	for _, side in { -1, 1 } do
		part(m, { Name = "Cable", Size = Vector3.new(0.2, 10, 0.2), CFrame = base * CFrame.new(5 * side, 49.5, 0), Color = C.Steel900, CanCollide = false, CanQuery = false })
	end
	-- Name sign on the hub side, above the walls.
	sign(m, base * CFrame.new(0, 16, -BLOCKER_HALF - 1.5), 12, "Ring " .. i, accent, "Walk up to watch")

	m.WorldPivot = base
	m:SetAttribute("RingId", i)
	m:SetAttribute("WatchRadius", WATCH_RADIUS)
	CollectionService:AddTag(m, "CombatRing")
	return m
end

-- A two-step bleacher behind each ring (away from the hub) with a row of robot spectators.
local SPECTATOR_COLOURS = { C.Steel500, C.Blue, C.Orange, C.Purple, C.Red, C.Green, C.Cyan }

local function buildCrowd(parent: Instance, i: number)
	local base = ringFrame(i)
	-- Each step is its own object, so robots standing on the low step aren't counted as inside the high one.
	local low = model(parent, "BleacherStep")
	part(low, { Name = "Step1", Size = Vector3.new(30, 1.2, 4), CFrame = base * CFrame.new(0, 0.6, 24), Color = C.Steel700 })
	neon(low, Vector3.new(30, 0.25, 0.3), base * CFrame.new(0, 0.9, 21.95), C.Purple)
	low.WorldPivot = base * CFrame.new(0, 0, 24)
	local high = model(parent, "BleacherStep")
	part(high, { Name = "Step2", Size = Vector3.new(30, 2.6, 4), CFrame = base * CFrame.new(0, 1.3, 28), Color = C.Steel800 })
	high.WorldPivot = base * CFrame.new(0, 0, 28)
	-- Spectators face the ring (local -Z). Fixed positions, at least 7 studs apart: they never overlap.
	local facing = CFrame.Angles(0, 0, 0)
	local n = 0
	for _, spot in { { -8, 1.2, 24 }, { 0, 1.2, 24 }, { 8, 1.2, 24 }, { -10.5, 2.6, 28 }, { -3.5, 2.6, 28 }, { 3.5, 2.6, 28 }, { 10.5, 2.6, 28 } } do
		n += 1
		spectator(parent, base * CFrame.new(spot[1], spot[2], spot[3]) * facing, SPECTATOR_COLOURS[(i + n) % #SPECTATOR_COLOURS + 1], i)
	end
end

local function buildRings(world: Instance)
	local rings = folder(world, "Rings")
	local crowd = folder(world, "Crowd")
	for i = 1, RING_COUNT do
		buildRing(rings, i)
		buildCrowd(crowd, i)
	end
end

-- Two big billboards between the hub and the rings, showing every fight in the server.
local function buildBillboards(world: Instance)
	local f = folder(world, "Billboards")
	for _, angle in { 18, 198 } do
		local cf = CFrame.lookAt(hubPoint(angle, 80), Vector3.new(0, 0, 0))
		local m = model(f, "FightBillboard")
		for _, side in { -1, 1 } do
			part(m, { Name = "Leg", Size = Vector3.new(1.4, 14, 1.4), CFrame = cf * CFrame.new(10 * side, 7, 0), Color = C.Steel900 })
		end
		local screen = part(m, { Name = "BillboardScreen", Size = Vector3.new(22, 12, 1), CFrame = cf * CFrame.new(0, 20, 0), Color = C.Steel900 })
		screen:SetAttribute("Billboard", true)
		CollectionService:AddTag(screen, "FightScreen")
		neon(m, Vector3.new(22.4, 0.4, 1.2), cf * CFrame.new(0, 26.2, 0), C.Orange)
		neon(m, Vector3.new(22.4, 0.4, 1.2), cf * CFrame.new(0, 13.8, 0), C.Orange)
		m.WorldPivot = cf
	end
end

-- Overhead cables between the rings' floodlight towers, cables on the floor, and oil stains.
local function buildDetail(world: Instance)
	local f = folder(world, "Detail")
	local function cable(a: Vector3, b: Vector3, sag: number, segments: number)
		local prev = a
		for k = 1, segments do
			local t = k / segments
			local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
			local length = (p - prev).Magnitude
			part(f, { Name = "Cable", Size = Vector3.new(0.25, 0.25, length), CFrame = CFrame.lookAt((prev + p) / 2, p), Color = C.Steel900, CanCollide = false, CanQuery = false, CastShadow = false })
			prev = p
		end
	end
	for i = 1, RING_COUNT do
		local nextRing = i % RING_COUNT + 1
		local from = (ringFrame(i) * CFrame.new(-23, 26, -23)).Position
		local to = (ringFrame(nextRing) * CFrame.new(23, 26, -23)).Position
		cable(from, to, 6, 10)
		-- A power cable on the floor from each ring to the fence.
		local start = (ringFrame(i) * CFrame.new(-12, 0.12, 30)).Position
		local finish = hubPoint((i - 1) * 36 - 6, FENCE_RADIUS - 2, 0.12)
		cable(start, finish, 0, 1)
	end
	-- Oil stains on the walkway and around the rings (flat, never in the way).
	local rng = Random.new(7)
	for _ = 1, 26 do
		local angle = rng:NextNumber(0, 360)
		local r = rng:NextNumber(74, 160)
		local size = rng:NextNumber(3, 7)
		part(f, {
			Name = "OilStain",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.05, size, size * rng:NextNumber(0.6, 1)),
			CFrame = CFrame.new(hubPoint(angle, r, 0.03)) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 180)), math.rad(90)),
			Color = C.Oil,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.35,
			Reflectance = 0.15,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
end

-- Chain fence around the floor, so players can't walk off it.
local function buildFence(world: Instance)
	local f = folder(world, "Fence")
	local segments = 72
	local width = 2 * math.pi * FENCE_RADIUS / segments + 0.4
	for i = 0, segments - 1 do
		local a = math.rad(i * 360 / segments)
		local cf = CFrame.new(math.cos(a) * FENCE_RADIUS, 0, math.sin(a) * FENCE_RADIUS) * CFrame.Angles(0, -a + math.rad(90), 0)
		part(f, { Name = "Fence", Size = Vector3.new(width, 12, 0.6), CFrame = cf * CFrame.new(0, 6, 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate, Transparency = 0.15 })
		part(f, { Name = "FencePost", Size = Vector3.new(1, 13, 1), CFrame = cf * CFrame.new(width / 2, 6.5, 0), Color = C.Steel900 })
		if i % 2 == 0 then
			neon(f, Vector3.new(width, 0.3, 0.7), cf * CFrame.new(0, 12.1, 0), if i % 4 == 0 then C.Blue else C.Purple)
		end
	end
	-- Invisible top so nobody climbs over on something tall.
	for i = 0, segments - 1 do
		local a = math.rad(i * 360 / segments)
		local cf = CFrame.new(math.cos(a) * FENCE_RADIUS, 0, math.sin(a) * FENCE_RADIUS) * CFrame.Angles(0, -a + math.rad(90), 0)
		part(f, { Name = "FenceBlocker", Size = Vector3.new(width, 40, 0.6), CFrame = cf * CFrame.new(0, 32, 0), Transparency = 1, CastShadow = false })
	end
end

-- Factory skyline outside the fence, so the world doesn't end in empty floor.
local function buildBackdrop(world: Instance)
	local m = folder(world, "Backdrop")
	local rng = Random.new(11)
	for i = 0, 13 do
		local angle = i * (360 / 14) + 6
		local w, h, d = rng:NextNumber(50, 75), rng:NextNumber(45, 95), rng:NextNumber(28, 40)
		local pos = hubPoint(angle, FENCE_RADIUS + 30 + d / 2 + rng:NextNumber(0, 20), h / 2)
		local cf = CFrame.lookAt(pos, Vector3.new(0, h / 2, 0))
		part(m, { Name = "Factory", Size = Vector3.new(w, h, d), CFrame = cf, Color = if i % 2 == 0 then C.Steel800 else C.Steel900, Material = Enum.Material.Concrete, CastShadow = false })
		part(m, { Name = "RoofUnit", Size = Vector3.new(w * 0.35, 5, d * 0.4), CFrame = cf * CFrame.new(-w * 0.2, h / 2 + 2.5, 0), Color = C.Steel700, CastShadow = false })
		part(m, { Name = "Chimney", Shape = Enum.PartType.Cylinder, Size = Vector3.new(22, 5, 5), CFrame = cf * CFrame.new(w * 0.28, h / 2 + 11, d * 0.15) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700, CastShadow = false })
		neon(m, Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(w * 0.28, h / 2 + 22.6, d * 0.15), C.Red, false).Shape = Enum.PartType.Ball
		local floors = math.floor((h - 8) / 14)
		for fl = 1, floors do
			local band = neon(m, Vector3.new(w * 0.8, 1.4, 0.3), cf * CFrame.new(0, -h / 2 + fl * 14, -d / 2 - 0.2), if (i + fl) % 3 == 0 then C.Blue else C.Warm, false)
			band.Transparency = 0.35
		end
	end
end

----------------------------------------------------------------------
-- Seasonal decoration sets (stored in ServerStorage, swapped in by DecorationService)
----------------------------------------------------------------------

-- A stylised pine tree: stacked tapering discs, baubles and a star. Height is about 22 * scale;
-- the bottom disc is 14 * scale across.
local function pineTree(parent: Instance, pos: Vector3, scale: number, name: string?)
	local m = model(parent, name or "Tree")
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
				CFrame = CFrame.new(pos + Vector3.new(0, y + slice * 1.1 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)),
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
	m.WorldPivot = CFrame.new(pos) -- upright, so its box is as small as the tree
	return m
end

local function gift(parent: Instance, cf: CFrame, size: Vector3, color: Color3, ribbon: Color3)
	local m = model(parent, "Gift")
	part(m, { Name = "Box", Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X + 0.05, size.Y + 0.05, size.Z * 0.18), CFrame = cf, Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X * 0.18, size.Y + 0.05, size.Z + 0.05), CFrame = cf, Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "Bow", Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.5, 0.7) * math.min(size.X, 2.4), CFrame = cf * CFrame.new(0, size.Y / 2 + 0.1, 0), Color = ribbon, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	m.WorldPivot = cf
	return m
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

-- Red and white striped candy cane, about 6 studs tall, hook toward local +X (`hookDir` 1) or -X.
local function candyCane(parent: Instance, cf: CFrame, hookDir: number)
	local m = model(parent, "CandyCane")
	for i = 0, 5 do
		part(m, { Name = "Stripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.6, 0.6), CFrame = cf * CFrame.new(0, 0.5 + i, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = if i % 2 == 0 then C.Red else C.White, Material = Enum.Material.SmoothPlastic })
	end
	for i, a in { 30, 90, 150 } do
		local r = math.rad(a)
		part(m, {
			Name = "Hook",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.9, 0.6, 0.6),
			CFrame = cf * CFrame.new(hookDir * (0.8 - math.cos(r) * 0.8), 6 + math.sin(r) * 0.8, 0) * CFrame.Angles(0, 0, (math.rad(90) - r) * hookDir),
			Color = if i % 2 == 0 then C.Red else C.White,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	m.WorldPivot = cf
end

-- The giant tree near the middle, where players collect the daily reward (Person 4's DailyRewardService;
-- the prompt opens the Daily screen).
local function giantTree(parent: Instance)
	local tree = pineTree(parent, TREE_POS, 1.8, "GiantTree")
	-- Fairy lights spiralling down the tree.
	local colors = { C.Red, C.Gold, C.Blue, C.Green, C.White }
	for k = 0, 47 do
		local t = k / 48
		local a = math.rad(k * 47)
		local r = (12.2 * (1 - t) + 2) * 0.95
		part(tree, {
			Name = "FairyLight",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.7, 0.7, 0.7),
			CFrame = CFrame.new(TREE_POS + Vector3.new(math.cos(a) * r, 7 + t * 30, math.sin(a) * r)),
			Material = Enum.Material.Neon,
			Color = colors[k % #colors + 1],
			CanCollide = false,
			CastShadow = false,
		})
	end
	-- The daily-gift stand in front of the tree, facing the centre.
	local standPos = TREE_POS + Vector3.new(0, 0, 16.8)
	local cf = CFrame.lookAt(standPos, Vector3.new(0, standPos.Y, 0))
	local stand = model(parent, "DailyGiftStand")
	local box = part(stand, { Name = "GiftBox", Size = Vector3.new(4, 3, 3), CFrame = cf * CFrame.new(0, 1.5, 0), Color = C.Red, Material = Enum.Material.SmoothPlastic })
	part(stand, { Name = "Ribbon", Size = Vector3.new(0.6, 3.05, 3.05), CFrame = cf * CFrame.new(0, 1.5, 0), Color = C.Gold, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(stand, { Name = "Ribbon", Size = Vector3.new(4.05, 3.05, 0.6), CFrame = cf * CFrame.new(0, 1.5, 0), Color = C.Gold, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	sign(stand, cf * CFrame.new(0, 5.6, 0.2), 9, "Daily Gift", C.Gold, "A present every day")
	light(box, "PointLight", C.Gold, 12, 1)
	prompt(box, "Open", "Daily Gift", "Daily", 14)
	stand.WorldPivot = cf
	-- Gifts around the front of the tree.
	local giftColors = { C.Red, C.Green, C.Gold, C.Blue, C.Purple, C.Pink }
	local ribbons = { C.Gold, C.Red, C.White, C.Gold, C.Gold, C.White }
	local rng = Random.new(25)
	local n = 0
	for _, spot in { { 20, 21 }, { 35, 21 }, { 55, 21 }, { 125, 21 }, { 145, 21 }, { 160, 21 } } do
		n += 1
		local a = math.rad(spot[1])
		local size = Vector3.new(rng:NextNumber(1.6, 2.4), rng:NextNumber(1.2, 2.2), rng:NextNumber(1.6, 2.4))
		local p = TREE_POS + Vector3.new(math.cos(a) * spot[2], size.Y / 2, math.sin(a) * spot[2])
		gift(parent, CFrame.new(p) * CFrame.Angles(0, a, 0), size, giftColors[n % #giftColors + 1], ribbons[n % #ribbons + 1])
	end
end

local function buildWinterDecor(lib: Instance)
	local m = model(lib, "Winter")
	local bulbColors = { C.Red, C.Green, C.Gold, C.Blue }

	giantTree(m)
	-- Two smaller trees beside the spawn, and two snow robots greeting players.
	pineTree(m, Vector3.new(-24, 0.4, 20), 1)
	pineTree(m, Vector3.new(24, 0.4, 20), 0.6)
	snowBot(m, Vector3.new(-12, 0.4, 30), Vector3.new(0, 0, 40))
	snowBot(m, Vector3.new(12, 0.4, 30), Vector3.new(0, 0, 40))
	-- Candy canes along the spawn walkway.
	for _, z in { 11, 19 } do
		candyCane(m, CFrame.new(-6.2, 0.4, z), -1)
		candyCane(m, CFrame.new(6.2, 0.4, z), 1)
	end

	-- Garlands of lights strung between all the lamp posts.
	local angles = postAngles()
	for i = 1, #angles do
		local a = hubPoint(angles[i], POST_RADIUS, 0.4 + POST_TOP)
		local b = hubPoint(angles[i % #angles + 1], POST_RADIUS, 0.4 + POST_TOP)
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
			part(m, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = CFrame.new(x + math.cos(s) * 0.7, 4 + j * 2.1, z + math.sin(s) * 0.7), Material = Enum.Material.Neon, Color = bulbColors[(j + k) % #bulbColors + 1], CanCollide = false, CastShadow = false })
		end
	end

	-- Snow on the roofs: every station, the lamp posts and the centre canopy.
	for _, st in STATIONS do
		local cf = CFrame.lookAt(hubPoint(st.Angle, STATION_RADIUS), Vector3.new(0, 0, 0))
		part(m, { Name = "SnowCap", Size = Vector3.new(17.2, 0.7, 5.2), CFrame = cf * CFrame.new(0, 13.65, 4.2), Color = C.Snow, Material = Enum.Material.Snow })
	end
	for _, angle in angles do
		local p = hubPoint(angle, POST_RADIUS, 0.4)
		part(m, { Name = "SnowCap", Size = Vector3.new(2.4, 0.4, 2.4), CFrame = CFrame.new(p + Vector3.new(0, 14.4, 0)), Color = C.Snow, Material = Enum.Material.Snow })
	end
	part(m, { Name = "SnowCap", Size = Vector3.new(13.4, 0.7, 13.4), CFrame = CFrame.new(0, 22.35, 0), Color = C.Snow, Material = Enum.Material.Snow })

	-- Every ring: lights along the top rope, snow on the scoreboard, candy canes by the walls.
	for i = 1, RING_COUNT do
		local base = ringFrame(i)
		local c = RING_HALF - 1.5
		for side = 0, 3 do
			local rot = CFrame.Angles(0, math.rad(side * 90), 0)
			for k = 1, 7 do
				local x = -c + (k / 8) * c * 2
				part(m, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.55, 0.55, 0.55), CFrame = base * rot * CFrame.new(x, 10.1, -c), Material = Enum.Material.Neon, Color = bulbColors[(k + side + i) % #bulbColors + 1], CanCollide = false, CastShadow = false })
			end
		end
		part(m, { Name = "SnowCap", Size = Vector3.new(12.4, 0.6, 12.4), CFrame = base * CFrame.new(0, 44.8, 0), Color = C.Snow, Material = Enum.Material.Snow })
		candyCane(m, base * CFrame.new(-11, 0, -28), -1)
		candyCane(m, base * CFrame.new(11, 0, -28), 1)
		-- A small tree between this ring and the next, near the fence.
		pineTree(m, hubPoint(betweenRings(i), 130, 0), 0.55)
	end
	-- Snow drifts along the fence.
	for i = 0, 35 do
		local p = hubPoint(i * 10 + 5, FENCE_RADIUS - 3, -0.2)
		part(m, { Name = "Drift", Shape = Enum.PartType.Ball, Size = Vector3.new(7, 2.6, 7), CFrame = CFrame.new(p), Color = C.Snow, Material = Enum.Material.Snow, CanCollide = false })
	end
end

local function buildHalloweenDecor(lib: Instance)
	local m = model(lib, "Halloween")
	-- A carved pumpkin beside every lamp post.
	for i, angle in postAngles() do
		local pos = hubPoint(angle, POST_RADIUS - 2.6, 1.8)
		part(m, { Name = "Pumpkin", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 2.6, 3), CFrame = CFrame.new(pos), Color = C.Orange, Material = Enum.Material.SmoothPlastic })
		local glow = part(m, { Name = "Glow", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 180, 60), CanCollide = false })
		if i % 3 == 0 then
			light(glow, "PointLight", C.Orange, 10, 1)
		end
	end
	-- Tombstones between the rings, near the fence.
	for i = 1, RING_COUNT do
		local pos = hubPoint(betweenRings(i), 130, 2.4)
		part(m, { Name = "Tombstone", Size = Vector3.new(3, 4, 0.8), CFrame = CFrame.lookAt(pos, Vector3.new(0, 2.4, 0)) * CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 5 else -6)), Color = C.Steel500, Material = Enum.Material.Slate })
	end
end

----------------------------------------------------------------------
-- Overlap check
----------------------------------------------------------------------

-- The "objects" under these roots: every Model directly in them or in their sub-folders. A model
-- counts as one object (its own parts may touch each other). Loose parts (floor, fence, cables,
-- stains, snow caps, bulbs) are dressing laid on or around objects and are not checked.
local SKIP_FOLDERS = { Ground = true, Detail = true, Fence = true, Backdrop = true, SeasonDecor = true }

local function collectObjects(root: Instance, out: { Model })
	for _, child in root:GetChildren() do
		if child:IsA("Model") then
			table.insert(out, child)
		elseif child:IsA("Folder") and not SKIP_FOLDERS[child.Name] then
			collectObjects(child, out)
		end
	end
end

-- Separating-axis test for two oriented boxes. True if they overlap by more than `tolerance` studs.
local function boxesOverlap(cfA: CFrame, sizeA: Vector3, cfB: CFrame, sizeB: Vector3, tolerance: number): boolean
	local axesA = { cfA.RightVector, cfA.UpVector, cfA.LookVector }
	local axesB = { cfB.RightVector, cfB.UpVector, cfB.LookVector }
	local ha = { sizeA.X / 2, sizeA.Y / 2, sizeA.Z / 2 }
	local hb = { sizeB.X / 2, sizeB.Y / 2, sizeB.Z / 2 }
	local t = cfB.Position - cfA.Position
	local axes = {}
	for _, a in axesA do
		table.insert(axes, a)
	end
	for _, b in axesB do
		table.insert(axes, b)
	end
	for _, a in axesA do
		for _, b in axesB do
			local cross = a:Cross(b)
			if cross.Magnitude > 1e-4 then
				table.insert(axes, cross.Unit)
			end
		end
	end
	for _, axis in axes do
		local ra = 0
		for k = 1, 3 do
			ra += math.abs(axesA[k]:Dot(axis)) * ha[k]
		end
		local rb = 0
		for k = 1, 3 do
			rb += math.abs(axesB[k]:Dot(axis)) * hb[k]
		end
		if math.abs(t:Dot(axis)) >= ra + rb - tolerance then
			return false -- separated (or only touching) along this axis
		end
	end
	return true
end

-- Every pair of objects under `roots` whose bounding boxes overlap by more than `tolerance`
-- (default 0.2 studs). Returns a list of "A <-> B" strings (full names); empty means nothing sits
-- inside anything else.
function WorldBuilder.FindOverlaps(roots: { Instance }, tolerance: number?): { string }
	local tol = tolerance or 0.2
	local objects: { Model } = {}
	for _, root in roots do
		collectObjects(root, objects)
	end
	local boxes = {}
	for i, m in objects do
		local cf, size = m:GetBoundingBox()
		boxes[i] = { cf, size }
	end
	local found = {}
	for i = 1, #objects do
		for j = i + 1, #objects do
			local a, b = boxes[i], boxes[j]
			-- Cheap distance cut first: boxes this far apart can't touch.
			if (a[1].Position - b[1].Position).Magnitude <= (a[2].Magnitude + b[2].Magnitude) / 2 then
				if boxesOverlap(a[1], a[2], b[1], b[2], tol) then
					table.insert(found, objects[i]:GetFullName() .. " <-> " .. objects[j]:GetFullName())
				end
			end
		end
	end
	return found
end

----------------------------------------------------------------------

export type Options = { RemoveDefaults: boolean?, SetLighting: boolean? }

-- Builds the world into `world` and the seasonal sets into `lib` (both unparented or anywhere).
function WorldBuilder.BuildInto(world: Instance, lib: Instance)
	local steps = { buildGround, buildLamps, buildProps, buildCentre, buildRings, buildBillboards, buildDetail, buildFence, buildBackdrop }
	for _, step in steps do
		step(world)
	end
	local stations = folder(world, "Stations")
	for _, st in STATIONS do
		buildStation(stations, st)
	end
	folder(world, "SeasonDecor")
	buildWinterDecor(lib)
	buildHalloweenDecor(lib)
end

WorldBuilder.Layout = table.freeze({
	RingCount = RING_COUNT,
	RingRadius = RING_RADIUS,
	BlockerHalf = BLOCKER_HALF,
	BlockerHeight = BLOCKER_HEIGHT,
	WatchRadius = WATCH_RADIUS,
	FenceRadius = FENCE_RADIUS,
	TreePosition = TREE_POS,
})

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

	-- Build outside the DataModel, then parent it (keeps Studio responsive).
	local world = Instance.new("Folder")
	world.Name = "IRONCLASH_World"
	local lib = Instance.new("Folder")
	lib.Name = "IRONCLASH_SeasonDecor"
	WorldBuilder.BuildInto(world, lib)
	world.Parent = workspace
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
	local overlaps = WorldBuilder.FindOverlaps({ world })
	for _, set in lib:GetChildren() do
		for _, o in WorldBuilder.FindOverlaps({ world, set }) do
			if not table.find(overlaps, o) then
				table.insert(overlaps, o)
			end
		end
	end
	for _, o in overlaps do
		warn("[WorldBuilder] overlap: " .. o)
	end
	return { parts = count, stations = #STATIONS, rings = RING_COUNT, overlaps = overlaps, removed = removed, lighting = opts.SetLighting == true }
end

return WorldBuilder
