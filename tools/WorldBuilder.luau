--[[
	WorldBuilder
	Owner: Person 3 (World, UI and Events)

	Builds the IRONCLASH world from code so it is version-controlled and
	reviewable: one compact, connected floor with the Workshop hub in the
	middle and ten fight rings around the edge (one per player in a 10-player
	server), plus the seasonal decoration sets. Rerunnable: it replaces
	Workspace.IRONCLASH_World, ServerStorage.IRONCLASH_SeasonDecor and
	ServerStorage.IRONCLASH_WeldStations each time.

	Run it in EDIT mode (never during a playtest), in your own dev place first:
	  1. Put this file in the place as a ModuleScript, e.g. ServerStorage.WorldBuilder
	     (the local dev build does this; see documentation/INTEGRATION.md).
	  2. Command bar:  require(game.ServerStorage.WorldBuilder).Build()

	Safe by default: it only replaces its OWN three folders. It never deletes or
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
	    the six big flying screens have Billboard = true. World/FightScreens draws them from
	    Person 2's BattleFeed and World/FlyingScreens makes them hover (parts with a Spin attribute turn).
	  - Spectator robots: Models tagged "Spectator" with a RingId; World/Crowd animates them.
	  - Station prompts carry an "OpensScreen" attribute; the client UI opens that screen.
	  - Parts tagged "WeatherAccent" are recoloured by the weather presenter (dimmed by their Glow attribute).
	  - WeldSlots: ten places for the players' welding stations; Services/WeldStations fills them.
	  - The part tagged "ChampionStatue" is where World/ChampionStatue draws the shadow-boxing robot.

	WorldBuilder.FindOverlaps(roots) lists objects that sit inside each other (see below).
	Build() runs it on the world with each season's decorations and reports the result.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")

local WorldBuilder = {}

local C = {
	-- Steel leans blue, so the big plain surfaces have a color of their own.
	Steel900 = Color3.fromRGB(23, 27, 42),
	Steel800 = Color3.fromRGB(36, 44, 68),
	Steel700 = Color3.fromRGB(54, 66, 98),
	Steel600 = Color3.fromRGB(74, 88, 124),
	Steel500 = Color3.fromRGB(98, 116, 154),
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
	Snow = Color3.fromRGB(226, 234, 246),
	SnowShade = Color3.fromRGB(202, 214, 232),
	Paving = Color3.fromRGB(84, 98, 136),
	Iron = Color3.fromRGB(46, 48, 54),
	WeldRed = Color3.fromRGB(206, 74, 40),
	Copper = Color3.fromRGB(184, 115, 64),
	Rubber = Color3.fromRGB(24, 25, 28),
	Bronze = Color3.fromRGB(150, 108, 58),
	Pine = Color3.fromRGB(28, 104, 62),
	Bark = Color3.fromRGB(92, 62, 40),
	Oil = Color3.fromRGB(12, 12, 14),
	Rust = Color3.fromRGB(120, 70, 40),
}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

-- Bare metal catches a little of the sky.
local SHINE = { [Enum.Material.Metal] = 0.1, [Enum.Material.DiamondPlate] = 0.08 }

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
	if props.Reflectance == nil and p.Transparency < 0.5 then
		p.Reflectance = SHINE[p.Material] or 0
	end
	if props.Tags then
		for _, t in props.Tags do
			CollectionService:AddTag(p, t)
		end
	end
	p.Parent = parent
	return p
end

-- Neon at full colour burns through everything once Bloom is on. Every glowing part is built at this
-- share of its colour; the weather presenter reads the same number (attribute Glow) when it recolours.
local GLOW = 0.5

local function dim(color: Color3, k: number): Color3
	return Color3.new(color.R * k, color.G * k, color.B * k)
end

-- Glowing strip that follows weather/season colour.
local function neon(parent: Instance, size: Vector3, cf: CFrame, color: Color3?, accent: boolean?, glow: number?): BasePart
	local k = glow or GLOW
	local p = part(parent, {
		Size = size,
		CFrame = cf,
		Material = Enum.Material.Neon,
		Color = dim(color or C.Blue, k),
		CanCollide = false,
		CastShadow = false,
		Tags = if accent ~= false then { "WeatherAccent" } else nil,
	})
	p:SetAttribute("Glow", k)
	return p
end

-- A soft, uneven mound: a squashed ball (snow drifts, clumps). Never solid, never casts a shadow.
local function mound(parent: Instance, cf: CFrame, size: Vector3, color: Color3?, name: string?): BasePart
	local p = part(parent, { Name = name or "Snow", Size = size, CFrame = cf, Color = color or C.Snow, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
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
	p(Vector3.new(1.6, 1.6, 0.4), CFrame.new(0, 5.6, -1.35), dim(accent, GLOW), Enum.Material.Neon) -- core
	-- shoulders, arms, fists (raised guard)
	for _, side in { -1, 1 } do
		p(Vector3.new(1.6, 1.6, 1.6), CFrame.new(2.9 * side, 6.6, 0), C.Steel900, nil, Enum.PartType.Ball)
		p(Vector3.new(1.1, 2.6, 1.1), CFrame.new(3.2 * side, 5.2, -0.6) * CFrame.Angles(math.rad(-35), 0, 0), C.Steel700)
		p(Vector3.new(1.9, 1.9, 1.9), CFrame.new(2.6 * side, 6.4, -2.1), accent, Enum.Material.SmoothPlastic)
	end
	-- head + visor
	p(Vector3.new(2, 1.6, 1.8), CFrame.new(0, 7.9, 0), C.Steel800)
	p(Vector3.new(1.6, 0.35, 0.2), CFrame.new(0, 8, -0.95), dim(accent, GLOW), Enum.Material.Neon)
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
-- Welding stations (one per player, placed by Services/WeldStations when they join): two mirrored arcs of
-- five round the middle, open towards the spawn (90 degrees) and the giant tree (270). Slots fill in this
-- order, left and right in turn, nearest the spawn first, so it looks even with any number of players.
local WELD_RADIUS = 34
local WELD_ANGLES = { 48, 132, 24, 156, 0, 180, -24, 204, -48, 228 }

-- A point on the floor at `angle` degrees (0 = +X, 90 = +Z) and distance `r` from the centre.
local function hubPoint(angle: number, r: number, y: number?): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

-- Eight stations, 40 degrees apart. The gap at 270 degrees is for the giant tree, and the place at 130 is the parts
-- shop's (Services/ShopStall builds it when the game starts).
type Station = { Name: string, Angle: number, Accent: Color3, Title: string, Sub: string, Screen: string?, Action: string }

local STATIONS: { Station } = {
	{ Name = "FightClub", Angle = 290, Accent = C.Red, Title = "Fights", Sub = "Campaign · PvP · Watch", Screen = "Fight", Action = "Fight" },
	{ Name = "UpgradeStation", Angle = 330, Accent = C.Green, Title = "Upgrades", Sub = "Upgrade · salvage · sell", Screen = "Robots", Action = "Upgrade" },
	{ Name = "CollectionHall", Angle = 10, Accent = C.Gold, Title = "Collection", Sub = "Every part ever found", Screen = "Collection", Action = "View" },
	{ Name = "EventBoard", Angle = 50, Accent = C.Purple, Title = "Events", Sub = "Weather · events · seasons", Screen = "Events", Action = "View" },
	{ Name = "TradingPlaza", Angle = 90, Accent = C.Cyan, Title = "Trading", Sub = "Buy · sell · trade", Screen = "Market", Action = "Open" },
	{ Name = "AssemblyStation", Angle = 170, Accent = C.Blue, Title = "Robots", Sub = "Build your robots", Screen = "Robots", Action = "Build" },
	{ Name = "ComponentStorage", Angle = 210, Accent = Color3.fromRGB(150, 188, 226), Title = "Storage", Sub = "Your parts", Screen = "Robots", Action = "Open" },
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

local function weldFrame(slot: number): CFrame
	local pos = hubPoint(WELD_ANGLES[slot], WELD_RADIUS, 0.4)
	return CFrame.lookAt(pos, Vector3.new(0, 0.4, 0))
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
	local glow = neon(m, Vector3.new(1.6, 0.2, 1.6), CFrame.new(pos + Vector3.new(0, 13.3, 0)), C.Warm, false, 0.8)
	glow.Name = "Lamp"
	if withLight then
		local l = Instance.new("PointLight")
		l.Color = C.Warm
		l.Range = 22
		l.Brightness = 0.7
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
		Color = Color3.fromRGB(50, 60, 92),
		Material = Enum.Material.Concrete,
		Reflectance = 0.04,
	})
	-- Hub plaza (cylinder disc) with neon ring inlay.
	part(g, {
		Name = "HubPlaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, HUB_RADIUS * 2, HUB_RADIUS * 2),
		CFrame = CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = C.Paving,
		Material = Enum.Material.Marble, -- polished stone
		Reflectance = 0.1,
	})
	-- A slim painted path from the middle to every station, in the station's own color.
	for _, st in STATIONS do
		local inner, outer = 13, STATION_RADIUS - 7.5
		local cf = CFrame.lookAt(hubPoint(st.Angle, (inner + outer) / 2, 0.41), Vector3.new(0, 0.41, 0))
		part(g, { Name = "StationPath", Size = Vector3.new(1.6, 0.06, outer - inner), CFrame = cf, Color = st.Accent:Lerp(C.Paving, 0.35), Material = Enum.Material.SmoothPlastic, Reflectance = 0.12, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	for i = 0, 35 do
		local a = math.rad(i * 10)
		neon(g, Vector3.new(0.3, 0.2, 7), CFrame.new(math.cos(a) * (HUB_RADIUS - 2), 0.35, math.sin(a) * (HUB_RADIUS - 2)) * CFrame.Angles(0, -a, 0), nil, nil, 0.35)
	end
	-- A lit walkway ring between the plaza and the fight rings, with hazard edges.
	for i = 0, 47 do
		local a = math.rad(i * 7.5)
		local cf = CFrame.new(math.cos(a) * 86, 0.06, math.sin(a) * 86) * CFrame.Angles(0, -a, 0)
		part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 11.4), CFrame = cf, Color = if i % 2 == 0 then Color3.fromRGB(84, 112, 172) else Color3.fromRGB(104, 100, 172), Material = Enum.Material.Marble, Reflectance = 0.1, CastShadow = false })
		for _, side in { -1, 1 } do
			part(g, { Name = "Hazard", Size = Vector3.new(0.3, 0.14, 11.4), CFrame = cf * CFrame.new(4.2 * side, 0.01, 0), Color = dim(C.Gold, 0.7), Material = Enum.Material.SmoothPlastic, CastShadow = false })
		end
	end
	-- Walkway from the spawn to the centre display.
	part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 14), CFrame = CFrame.new(0, 0.46, 16), Color = C.Steel500, Material = Enum.Material.Marble, Reflectance = 0.1 })
	for _, side in { -1, 1 } do
		part(g, { Name = "Hazard", Size = Vector3.new(0.3, 0.14, 14), CFrame = CFrame.new(4.2 * side, 0.47, 16), Color = dim(C.Gold, 0.7), Material = Enum.Material.SmoothPlastic, CastShadow = false })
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
	part(m, { Name = "Crate", Size = Vector3.new(2.2, 2.2, 2.2), CFrame = base * CFrame.new(-1.4, 4.1, 0.2) * CFrame.Angles(0, math.rad(-20), 0), Color = dim(if seed % 4 == 0 then C.Cyan else C.Purple, 0.7), Material = Enum.Material.Metal })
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
		if i % 2 == 0 then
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

-- The middle of the hub: a round boxing podium for the champion. The robot itself is drawn by the client
-- (World/ChampionStatue), shadow-boxing on the mat; the map only holds its spot. The title hangs from a
-- slim arch behind and above it, so nothing hides the robot.
local function buildCentre(world: Instance)
	local m = model(world, "CollectionDisplay")
	local function disc(name: string, y: number, height: number, across: number, color: Color3, material: Enum.Material?): BasePart
		return part(m, { Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, across, across), CFrame = CFrame.new(0, y + height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Material = material or Enum.Material.Metal })
	end
	disc("Base", 0.4, 1.1, 17.6, C.Steel700, Enum.Material.DiamondPlate)
	disc("Step", 1.5, 1.1, 14, C.Steel900)
	disc("Trim", 2.42, 0.12, 14.12, C.Bronze)
	disc("Mat", 2.6, 0.25, 12.6, Color3.fromRGB(34, 40, 60), Enum.Material.Fabric)
	-- Eight short bronze studs round the mat.
	for k = 0, 7 do
		local a = math.rad(22.5 + k * 45)
		part(m, { Name = "Stud", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.7, 0.6, 0.6), CFrame = CFrame.new(math.cos(a) * 6.6, 2.95, math.sin(a) * 6.6) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Bronze, CanCollide = false })
	end
	-- Where the statue stands, facing the spawn.
	local spot = part(m, { Name = "ChampionSpot", Size = Vector3.new(4, 0.2, 4), CFrame = CFrame.lookAt(Vector3.new(0, 2.85, 0), Vector3.new(0, 2.85, 10)), Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	spot:SetAttribute("Scale", 1.85)
	CollectionService:AddTag(spot, "ChampionStatue")
	-- The arch with the title.
	for _, side in { -1, 1 } do
		part(m, { Name = "Pillar", Size = Vector3.new(1.1, 18, 1.1), CFrame = CFrame.new(8.2 * side, 9.4, 0), Color = C.Steel900 })
		part(m, { Name = "PillarFoot", Size = Vector3.new(1.7, 1.4, 1.7), CFrame = CFrame.new(8.2 * side, 1.1, 0), Color = C.Bronze })
	end
	local beam = part(m, { Name = "Beam", Size = Vector3.new(17.8, 1, 1.4), CFrame = CFrame.new(0, 18.9, 0), Color = C.Steel900 })
	for _, z in { -0.75, 0.75 } do
		neon(m, Vector3.new(15, 0.15, 0.1), CFrame.new(0, 18.6, z), C.Warm, false, 0.8)
	end
	local down = Instance.new("SpotLight")
	down.Face = Enum.NormalId.Bottom
	down.Angle = 70
	down.Range = 22
	down.Brightness = 1.1
	down.Color = C.Warm
	down.Parent = beam
	for _, yaw in { 180, 0 } do
		local board = sign(m, CFrame.new(0, 21.6, 0) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.new(0, 0, -0.35), 15, "IRONCLASH", C.Orange, "Collect · Build · Fight")
		board.Name = "TitleSign"
	end
end

-- What each shop looks like: its own floor and wall, props that belong to what it does, and something big on the
-- roof that tells it apart from across the plaza. Everything is measured from the platform's middle: X along the
-- wall, Z from the open front (-6) to the wall (+5.5), the floor at Y = 1. The console stands at X -2.5..2.5.
local STATION_LOOKS: { [string]: { Floor: { any }, Wall: { any } } } = {
	FightClub = { Floor = { Color3.fromRGB(150, 104, 62), Enum.Material.WoodPlanks }, Wall = { Color3.fromRGB(104, 44, 38), Enum.Material.Brick } },
	UpgradeStation = { Floor = { Color3.fromRGB(92, 94, 98), Enum.Material.Concrete }, Wall = { Color3.fromRGB(58, 72, 92), Enum.Material.CorrodedMetal } },
	CollectionHall = { Floor = { Color3.fromRGB(214, 208, 196), Enum.Material.Marble }, Wall = { Color3.fromRGB(96, 26, 40), Enum.Material.Fabric } },
	EventBoard = { Floor = { Color3.fromRGB(40, 36, 60), Enum.Material.SmoothPlastic }, Wall = { Color3.fromRGB(30, 44, 86), Enum.Material.SmoothPlastic } },
	TradingPlaza = { Floor = { Color3.fromRGB(128, 92, 58), Enum.Material.WoodPlanks }, Wall = { Color3.fromRGB(112, 82, 54), Enum.Material.WoodPlanks } },
	AssemblyStation = { Floor = { Color3.fromRGB(70, 76, 84), Enum.Material.DiamondPlate }, Wall = { Color3.fromRGB(168, 174, 182), Enum.Material.Metal } },
	ComponentStorage = { Floor = { Color3.fromRGB(104, 104, 104), Enum.Material.Concrete }, Wall = { Color3.fromRGB(126, 132, 136), Enum.Material.CorrodedMetal } },
	CraftStation = { Floor = { Color3.fromRGB(58, 52, 50), Enum.Material.Cobblestone }, Wall = { Color3.fromRGB(78, 58, 50), Enum.Material.Brick } },
}

-- Small builders in a station's own space.
local function dresser(m: Model, cf: CFrame)
	local k = {}
	local function make(props: any, solid: boolean?): BasePart
		if not solid then
			props.CanCollide = false
			props.CastShadow = false
		end
		return part(m, props)
	end
	-- turn = extra rotation in degrees (X, Y, Z)
	local function at(x: number, y: number, z: number, turn: Vector3?): CFrame
		local r = turn or Vector3.zero
		return cf * CFrame.new(x, y, z) * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
	end
	k.at = at
	function k.box(name: string, size: { number }, pos: { number }, color: Color3, material: Enum.Material?, turn: Vector3?, solid: boolean?): BasePart
		return make({ Name = name, Size = Vector3.new(size[1], size[2], size[3]), CFrame = at(pos[1], pos[2], pos[3], turn), Color = color, Material = material or Enum.Material.SmoothPlastic }, solid)
	end
	function k.wedge(name: string, size: { number }, pos: { number }, color: Color3, material: Enum.Material?, turn: Vector3?): BasePart
		return make({ Class = "WedgePart", Name = name, Size = Vector3.new(size[1], size[2], size[3]), CFrame = at(pos[1], pos[2], pos[3], turn), Color = color, Material = material or Enum.Material.SmoothPlastic })
	end
	-- Round things: axis = which way it is long.
	function k.rod(name: string, axis: string, length: number, width: number, pos: { number }, color: Color3, material: Enum.Material?, solid: boolean?): BasePart
		local turn = if axis == "Y" then CFrame.Angles(0, 0, math.rad(90)) elseif axis == "Z" then CFrame.Angles(0, math.rad(90), 0) else CFrame.identity
		return make({ Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(length, width, width), CFrame = at(pos[1], pos[2], pos[3]) * turn, Color = color, Material = material or Enum.Material.Metal }, solid)
	end
	function k.ball(name: string, width: number, pos: { number }, color: Color3, material: Enum.Material?): BasePart
		return make({ Name = name, Shape = Enum.PartType.Ball, Size = Vector3.one * width, CFrame = at(pos[1], pos[2], pos[3]), Color = color, Material = material or Enum.Material.SmoothPlastic })
	end
	function k.glow(size: { number }, pos: { number }, color: Color3, turn: Vector3?, share: number?): BasePart
		return neon(m, Vector3.new(size[1], size[2], size[3]), at(pos[1], pos[2], pos[3], turn), color, false, share or 0.75)
	end
	-- Words or an emoji on a part's front.
	function k.text(board: BasePart, words: string, color: Color3, face: Enum.NormalId?)
		local gui = Instance.new("SurfaceGui")
		gui.Face = face or Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0.3
		gui.MaxDistance = 90
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.92, 0.92)
		label.Position = UDim2.fromScale(0.04, 0.04)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = words
		label.TextColor3 = color
		label.Parent = gui
	end
	return k
end

-- A gear standing upright, its flat side to the front.
local function gear(k: any, x: number, y: number, z: number, size: number, color: Color3)
	k.rod("Gear", "Z", 0.5, size, { x, y, z }, color)
	for i = 0, 3 do
		k.box("Teeth", { size * 1.28, size * 0.2, 0.5 }, { x, y, z }, color, Enum.Material.Metal, Vector3.new(0, 0, i * 45 + 11))
	end
	k.rod("Hub", "Z", 0.56, size * 0.36, { x, y, z }, C.Steel900)
end

-- A boxing glove, knuckles up.
local function glove(k: any, x: number, y: number, z: number, s: number, color: Color3, tilt: number)
	local leather = Enum.Material.Leather
	k.rod("Cuff", "Y", 1.1 * s, 1.35 * s, { x, y, z }, C.White, leather)
	k.box("Lace", { 0.5 * s, 0.9 * s, 0.1 * s }, { x, y, z - 0.68 * s }, C.Steel500, Enum.Material.Fabric)
	k.ball("Fist", 2.2 * s, { x - tilt * 0.2 * s, y + 1.35 * s, z }, color, leather)
	k.ball("Knuckles", 1.9 * s, { x - tilt * 0.3 * s, y + 2.05 * s, z - 0.15 * s }, color, leather)
	k.ball("Thumb", 1.05 * s, { x + tilt * 1.05 * s, y + 1.5 * s, z - 0.35 * s }, color, leather)
end

local function crate(k: any, x: number, y: number, z: number, s: number, turn: number?)
	local wood = Color3.fromRGB(166, 122, 74)
	local r = Vector3.new(0, turn or 0, 0)
	k.box("Crate", { s, s, s }, { x, y + s / 2, z }, wood, Enum.Material.WoodPlanks, r, true)
	k.box("Band", { s + 0.08, s * 0.14, s + 0.08 }, { x, y + s * 0.88, z }, dim(wood, 0.65), Enum.Material.Wood, r)
	k.box("Band", { s + 0.08, s * 0.14, s + 0.08 }, { x, y + s * 0.12, z }, dim(wood, 0.65), Enum.Material.Wood, r)
end

local DRESS: { [string]: (any, Model, CFrame, any) -> () } = {}

function DRESS.FightClub(k, m, cf, st)
	-- The red corner of a ring: post, pads, ropes, stool, bucket and towel.
	k.box("Mat", { 5, 0.3, 5.4 }, { -5, 1.15, 1.6 }, Color3.fromRGB(38, 52, 92), Enum.Material.Fabric)
	k.rod("CornerPost", "Y", 6, 0.6, { -7, 4, 3.9 }, C.Steel900, nil, true)
	for i, y in { 3, 4.5, 6 } do
		local color = if i == 2 then C.White else C.Red
		k.rod("Rope", "X", 4.2, 0.2, { -4.9, y, 3.9 }, color, Enum.Material.Fabric)
		k.rod("Rope", "Z", 5, 0.2, { -7, y, 1.4 }, color, Enum.Material.Fabric)
		k.box("Turnbuckle", { 0.9, 0.7, 0.9 }, { -6.7, y, 3.6 }, C.Red, Enum.Material.Leather, Vector3.new(0, 45, 0))
	end
	robot(m, cf * CFrame.new(-4.6, 1.3, 1.6), C.Red, 0.55)
	k.rod("Stool", "Y", 0.3, 1.5, { -6.2, 2.5, -2.6 }, C.Red, Enum.Material.Leather)
	k.rod("StoolLeg", "Y", 1.4, 0.35, { -6.2, 1.7, -2.6 }, C.Steel500)
	k.rod("Bucket", "Y", 1.1, 1.1, { -4.7, 1.55, -3.3 }, C.Steel500)
	k.box("Towel", { 1, 0.12, 0.7 }, { -4.7, 2.14, -3.3 }, C.White, Enum.Material.Fabric, Vector3.new(0, 20, 6))
	-- Heavy bag on its frame.
	for _, x in { 3.6, 7.2 } do
		k.box("BagFrame", { 0.3, 6.4, 0.3 }, { x, 4.2, 2.4 }, C.Steel900, Enum.Material.Metal, nil, true)
	end
	k.box("BagFrame", { 3.9, 0.3, 0.3 }, { 5.4, 7.3, 2.4 }, C.Steel900, Enum.Material.Metal)
	k.rod("Chain", "Y", 1.1, 0.14, { 5.4, 6.7, 2.4 }, C.Steel500)
	k.rod("PunchBag", "Y", 4, 1.8, { 5.4, 4.2, 2.4 }, C.Red, Enum.Material.Leather, true)
	k.rod("Tape", "Y", 0.5, 1.86, { 5.4, 4.3, 2.4 }, C.White, Enum.Material.Fabric)
	-- Dumbbells and the bell.
	for i, z in { -1.6, -2.5, -3.4 } do
		local w = 0.8 + i * 0.12
		k.rod("Dumbbell", "X", 1.9, 0.2, { 6.2, 1.5, z }, C.Steel500)
		for _, side in { -1, 1 } do
			k.rod("Weight", "X", 0.45, w, { 6.2 + side * 0.8, 1.5, z }, C.Rubber)
		end
	end
	k.rod("RoundBell", "Z", 0.35, 1.5, { 3.6, 6.4, 5.2 }, C.Gold)
	k.ball("BellKnob", 0.45, { 3.6, 6.4, 4.9 }, C.Steel900, Enum.Material.Metal)
	-- Gloves hung up on the wall, and a fight poster.
	for i, x in { -3.4, -1.6 } do
		glove(k, x, 4.6, 5, 0.5, if i == 1 then C.Blue else C.Red, if i == 1 then 1 else -1)
	end
	local poster = k.box("Poster", { 2.2, 3, 0.1 }, { 1.2, 5.3, 5.42 }, Color3.fromRGB(236, 214, 160), Enum.Material.Fabric)
	k.text(poster, "TONIGHT\nIRON\nVS\nRUST", C.WeldRed)
	-- Roof: a pair of giant gloves.
	glove(k, -2.6, 13.9, 4.3, 1.9, C.Red, 1)
	glove(k, 2.6, 13.9, 4.3, 1.9, C.Red, -1)
end

function DRESS.UpgradeStation(k, _m, _cf, st)
	-- Workbench: vice, a motor under repair, a lamp.
	k.box("Workbench", { 4.8, 0.4, 2.4 }, { -5.2, 3.5, 3.6 }, Color3.fromRGB(150, 108, 64), Enum.Material.Wood, nil, true)
	for _, x in { -7.3, -3.1 } do
		k.box("BenchLeg", { 0.35, 2.3, 2 }, { x, 2.15, 3.6 }, C.Steel900, Enum.Material.Metal)
	end
	k.box("Vice", { 0.9, 0.7, 0.8 }, { -7, 4.05, 2.8 }, C.Blue, Enum.Material.Metal)
	k.rod("ViceScrew", "Z", 1.3, 0.2, { -7, 4.1, 2.1 }, C.Steel500)
	k.rod("Motor", "X", 1.6, 1.2, { -4.9, 4.3, 3.6 }, C.Copper)
	k.rod("MotorShaft", "X", 2.4, 0.3, { -4.9, 4.3, 3.6 }, C.Steel500)
	k.rod("LampArm", "Y", 1.7, 0.14, { -3.4, 4.5, 4.2 }, C.Steel500)
	k.glow({ 0.9, 0.25, 0.6 }, { -3.5, 5.35, 3.9 }, C.Warm, Vector3.new(-15, 0, 0))
	-- Pegboard with tools.
	k.box("Pegboard", { 6.6, 3.2, 0.15 }, { -4.2, 5.9, 5.42 }, Color3.fromRGB(196, 158, 104), Enum.Material.Wood)
	for i = 0, 3 do -- spanners, small to large
		local h = 1.1 + i * 0.3
		k.box("Spanner", { 0.24, h, 0.12 }, { -7 + i * 0.75, 6, 5.3 }, C.Steel500, Enum.Material.Metal)
		k.rod("SpannerHead", "Z", 0.14, 0.55, { -7 + i * 0.75, 6 + h / 2, 5.29 }, C.Steel500)
	end
	k.box("HammerHandle", { 0.22, 1.7, 0.16 }, { -3.7, 5.8, 5.3 }, C.Bark, Enum.Material.Wood)
	k.box("HammerHead", { 1.1, 0.45, 0.4 }, { -3.7, 6.7, 5.25 }, C.Steel500, Enum.Material.Metal)
	k.box("Saw", { 1.6, 0.6, 0.08 }, { -2, 6.4, 5.3 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 0, 12))
	k.box("SawGrip", { 0.6, 0.8, 0.16 }, { -1.1, 6.6, 5.28 }, C.Orange, nil, Vector3.new(0, 0, 12))
	-- Red tool chest on wheels with its drawers.
	k.box("ToolChest", { 3.4, 4, 2 }, { 5.4, 3.3, 3.9 }, C.Red, Enum.Material.Metal, nil, true)
	for i = 0, 4 do
		k.box("Drawer", { 3.1, 0.6, 0.1 }, { 5.4, 1.85 + i * 0.72, 2.87 }, dim(C.Red, 0.8), Enum.Material.Metal)
		k.box("Handle", { 1.6, 0.12, 0.12 }, { 5.4, 2 + i * 0.72, 2.78 }, C.Steel500, Enum.Material.Metal)
	end
	k.box("ToolBox", { 1.8, 0.8, 1 }, { 5, 5.7, 3.9 }, C.Gold, Enum.Material.Metal)
	k.rod("ToolBoxGrip", "X", 1, 0.14, { 5, 6.3, 3.9 }, C.Steel900)
	-- A robot arm on a stand with its price tag: better every time.
	k.rod("Stand", "Y", 0.4, 2.2, { -5.6, 1.2, -1.6 }, C.Steel900)
	k.rod("StandPole", "Y", 2, 0.25, { -5.6, 2.3, -1.6 }, C.Steel500)
	k.box("Forearm", { 0.9, 1.8, 0.9 }, { -5.6, 4, -1.6 }, st.Accent, Enum.Material.Metal, Vector3.new(0, 25, 0))
	k.box("Hand", { 1.2, 1, 1.2 }, { -5.6, 5.4, -1.6 }, C.Steel900, Enum.Material.Metal, Vector3.new(0, 25, 0))
	-- LEVEL UP lights, one step higher each.
	for i = 0, 3 do
		k.box("Step", { 0.9, 0.8 + i * 0.8, 0.9 }, { 4 + i * 1.02, 1.4 + i * 0.4, -2.4 }, C.Steel900, Enum.Material.Metal)
		k.glow({ 0.92, 0.18, 0.92 }, { 4 + i * 1.02, 1.85 + i * 0.8, -2.4 }, C.Green)
	end
	k.box("TyreMark", { 5, 0.03, 0.5 }, { 0, 1.02, -4 }, C.Gold, nil)
	-- Roof: gears and a giant spanner.
	gear(k, -3.6, 16, 4.4, 4.2, C.Copper)
	gear(k, -0.2, 14.9, 4.6, 2.4, C.Steel500)
	k.box("BigSpanner", { 1.1, 5.4, 0.7 }, { 4.2, 16.3, 4.4 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 0, -24))
	k.rod("BigSpannerEye", "Z", 0.8, 2.2, { 5.4, 19, 4.4 }, C.Steel500)
	k.rod("BigSpannerHole", "Z", 0.84, 1.1, { 5.4, 19, 4.4 }, C.Steel900)
end

function DRESS.CollectionHall(k, m, _cf, _st)
	local marble = Color3.fromRGB(232, 226, 214)
	-- Columns.
	for _, x in { -6.9, 6.9 } do
		k.rod("Column", "Y", 9.6, 1.2, { x, 6.3, 2.4 }, marble, Enum.Material.Marble, true)
		k.box("Foot", { 1.7, 0.6, 1.7 }, { x, 1.3, 2.4 }, marble, Enum.Material.Marble)
		k.box("Capital", { 1.7, 0.6, 1.7 }, { x, 11.2, 2.4 }, C.Gold, Enum.Material.Metal)
	end
	-- Glass cases with finds on cushions.
	local finds = { { -4.6, C.Cyan }, { 4.6, C.Pink } }
	for i, f in finds do
		k.box("Plinth", { 2.2, 2, 2.2 }, { f[1], 2, 3.4 }, marble, Enum.Material.Marble, nil, true)
		k.box("Cushion", { 1.6, 0.3, 1.6 }, { f[1], 3.15, 3.4 }, Color3.fromRGB(120, 20, 40), Enum.Material.Fabric)
		local glass = k.box("Case", { 2, 2.4, 2 }, { f[1], 4.2, 3.4 }, C.White, Enum.Material.Glass)
		glass.Transparency = 0.7
		local plate = k.box("Plaque", { 1.4, 0.5, 0.1 }, { f[1], 2.2, 2.26 }, C.Gold, Enum.Material.Metal)
		k.text(plate, if i == 1 then "FIRST CORE" else "OLD FIST", C.Steel900)
		if i == 1 then
			k.rod("Relic", "Y", 1.2, 0.9, { f[1], 4, 3.4 }, C.Steel500)
			k.glow({ 0.5, 0.9, 0.98 }, { f[1], 4, 3.4 }, f[2])
		else
			k.box("Relic", { 1, 1, 1 }, { f[1], 3.9, 3.4 }, C.Bronze, Enum.Material.CorrodedMetal, Vector3.new(0, 30, 0))
			k.box("RelicThumb", { 0.4, 0.7, 0.5 }, { f[1] - 0.65, 3.9, 3.2 }, C.Bronze, Enum.Material.CorrodedMetal, Vector3.new(0, 30, 0))
		end
	end
	-- Paintings.
	for i, x in { -3.2, 0, 3.2 } do
		local frame = k.box("Frame", { 2.4, 2, 0.2 }, { x, 6.2, 5.4 }, C.Gold, Enum.Material.Wood)
		local canvas = k.box("Painting", { 2, 1.6, 0.1 }, { x, 6.2, 5.27 }, ({ Color3.fromRGB(70, 110, 150), Color3.fromRGB(180, 120, 60), Color3.fromRGB(60, 120, 90) })[i], Enum.Material.Fabric)
		k.text(canvas, ({ "🤖", "🥊", "⚙️" })[i], C.White)
		frame.Reflectance = 0.1
	end
	-- Velvet ropes by the entrance.
	for _, side in { -1, 1 } do
		for i = 0, 1 do
			k.rod("RopePost", "Y", 2, 0.18, { side * (3.6 + i * 3), 2, -3.6 }, C.Gold)
			k.ball("RopeKnob", 0.42, { side * (3.6 + i * 3), 3.1, -3.6 }, C.Gold, Enum.Material.Metal)
		end
		k.box("VelvetRope", { 2.9, 0.22, 0.22 }, { side * 5.1, 2.6, -3.6 }, Color3.fromRGB(150, 20, 45), Enum.Material.Fabric)
	end
	-- The Achievement Book on its stand.
	k.box("LecternFoot", { 1.8, 0.3, 1.6 }, { 5.6, 1.15, -0.8 }, C.Bark, Enum.Material.Wood)
	local stand = k.box("Lectern", { 1, 2.6, 0.9 }, { 5.6, 2.5, -0.8 }, C.Bark, Enum.Material.Wood, nil, true)
	k.box("LecternTop", { 2.8, 0.2, 2 }, { 5.6, 4, -0.8 }, C.Bark, Enum.Material.Wood, Vector3.new(-25, 0, 0))
	k.box("BookCover", { 2.6, 0.16, 1.8 }, { 5.6, 4.2, -0.86 }, Color3.fromRGB(110, 36, 28), Enum.Material.Leather, Vector3.new(-25, 0, 0))
	for _, side in { -1, 1 } do
		k.box("Pages", { 1.18, 0.2, 1.6 }, { 5.6 + side * 0.62, 4.34, -0.9 }, Color3.fromRGB(246, 236, 210), Enum.Material.Fabric, Vector3.new(-25, 0, side * 5))
	end
	k.glow({ 0.16, 0.06, 1.7 }, { 5.6, 4.45, -0.95 }, C.Gold, Vector3.new(-25, 0, 0))
	prompt(stand, "Read", "Achievement Book", "Achievements", 7)
	-- Roof: a museum gable with a golden robot head on top.
	for _, side in { -1, 1 } do
		k.wedge("Gable", { 1.4, 3.2, 8.2 }, { side * 4.1, 14.9, 4 }, marble, Enum.Material.Marble, Vector3.new(0, -90 * side, 0))
	end
	k.box("Ledge", { 16.8, 0.4, 2 }, { 0, 13.45, 4 }, marble, Enum.Material.Marble)
	k.box("GoldHead", { 2.2, 1.9, 1.9 }, { 0, 17.5, 4 }, C.Gold, Enum.Material.Metal)
	k.glow({ 1.5, 0.35, 0.1 }, { 0, 17.7, 3.02 }, C.Cyan)
	k.box("GoldJaw", { 1.5, 0.5, 1.6 }, { 0, 16.5, 3.9 }, C.Bronze, Enum.Material.Metal)
	local _ = m
end

function DRESS.EventBoard(k, _m, _cf, _st)
	-- The calendar: today is lit.
	k.box("Calendar", { 6, 4.6, 0.2 }, { -4.4, 5, 5.4 }, C.White, nil)
	local month = k.box("Month", { 6, 0.9, 0.24 }, { -4.4, 6.95, 5.38 }, C.Red, nil)
	k.text(month, "WHAT'S ON", C.White)
	for row = 0, 3 do
		for col = 0, 6 do
			local today = row == 1 and col == 4
			local at = { -6.8 + col * 0.8, 6 - row * 0.85, 5.26 }
			if today then
				k.glow({ 0.66, 0.68, 0.1 }, at, C.Gold)
			else
				k.box("Day", { 0.66, 0.68, 0.08 }, at, if (row * 7 + col) % 5 == 0 then Color3.fromRGB(150, 200, 255) else Color3.fromRGB(220, 226, 236))
			end
		end
	end
	-- The forecast: sun, cloud, bolt.
	k.box("Forecast", { 5, 2.8, 0.2 }, { 4.6, 5.6, 5.4 }, Color3.fromRGB(20, 26, 44))
	k.rod("Sun", "Z", 0.2, 1.2, { 3, 5.8, 5.25 }, C.Gold, Enum.Material.Neon)
	for i, x in { 4.2, 4.7, 5.2 } do
		k.rod("Cloud", "Z", 0.2, if i == 2 then 1.1 else 0.8, { x, if i == 2 then 5.9 else 5.7, 5.24 }, C.White)
	end
	k.glow({ 0.25, 0.9, 0.12 }, { 6.6, 6.1, 5.25 }, C.Gold, Vector3.new(0, 0, -25))
	k.glow({ 0.25, 0.9, 0.12 }, { 6.45, 5.4, 5.25 }, C.Gold, Vector3.new(0, 0, -25))
	-- A small stage with a microphone and speakers.
	k.rod("Stage", "Y", 0.5, 4.6, { 5.2, 1.25, 1 }, C.Steel900, nil, true)
	k.rod("StageRim", "Y", 0.14, 4.7, { 5.2, 1.4, 1 }, C.Pink, Enum.Material.Neon)
	k.rod("MicStand", "Y", 3.2, 0.14, { 5.2, 3.1, 0.6 }, C.Steel500)
	k.ball("Mic", 0.5, { 5.2, 4.9, 0.5 }, C.Steel900, Enum.Material.Metal)
	for _, x in { 3.6, 6.9 } do
		k.box("Speaker", { 1.4, 2.8, 1.2 }, { x, 2.9, 3.6 }, C.Rubber, nil, nil, true)
		k.rod("Cone", "Z", 0.1, 1, { x, 2.4, 2.98 }, C.Steel500)
		k.rod("Cone", "Z", 0.1, 0.6, { x, 3.6, 2.98 }, C.Steel500)
	end
	-- Balloons and presents.
	for i, b in { { -6.4, 6.6, C.Red }, { -5.4, 7.2, C.Gold }, { -4.6, 6.4, C.Cyan }, { -5.7, 5.6, C.Pink }, { -4.7, 7.9, C.Green } } do
		k.ball("Balloon", 1.25, { b[1], b[2] - 0.4, -1.4 + (i % 3) * 0.5 }, b[3])
		k.box("String", { 0.05, b[2] - 3, 0.05 }, { (b[1] - 5.4) / 2, (b[2] - 1) / 2 + 1, -1.1 }, C.White)
	end
	k.box("Present", { 1.6, 1.3, 1.6 }, { -5.4, 1.65, -1.1 }, C.Purple, nil, Vector3.new(0, 15, 0), true)
	k.box("Ribbon", { 0.3, 1.34, 1.64 }, { -5.4, 1.66, -1.1 }, C.Gold, nil, Vector3.new(0, 15, 0))
	k.box("Present", { 1, 0.9, 1 }, { -3.9, 1.45, -2.2 }, C.Green, nil, Vector3.new(0, -20, 0))
	k.box("Ribbon", { 0.2, 0.94, 1.04 }, { -3.9, 1.46, -2.2 }, C.White, nil, Vector3.new(0, -20, 0))
	-- Roof: a big clock, a weather dish and the siren mast.
	k.rod("Clock", "Z", 0.7, 5, { -2.6, 16, 4.2 }, C.Steel900)
	k.rod("ClockFace", "Z", 0.74, 4.4, { -2.6, 16, 4.2 }, C.White)
	k.box("HourHand", { 0.35, 1.3, 0.1 }, { -2.2, 16.5, 3.78 }, C.Steel900, nil, Vector3.new(0, 0, -40))
	k.box("MinuteHand", { 0.22, 1.9, 0.1 }, { -2.6, 16.9, 3.76 }, C.Red)
	k.rod("Mast", "Y", 5, 0.4, { 4.6, 15.8, 4.4 }, C.Steel500)
	k.rod("Dish", "Z", 0.4, 3.2, { 4.6, 17.4, 3.9 }, C.White, Enum.Material.Metal)
	k.rod("DishHorn", "Z", 1.6, 0.2, { 4.6, 17.4, 3 }, C.Steel500)
	k.glow({ 0.8, 0.8, 0.8 }, { 4.6, 18.7, 4.4 }, C.Red).Shape = Enum.PartType.Ball
end

function DRESS.TradingPlaza(k, _m, _cf, st)
	-- A striped awning over each counter.
	for _, side in { -1, 1 } do
		local x0 = side * 5.3
		for i = 0, 5 do
			k.box("Awning", { 0.82, 0.14, 3.4 }, { x0 - 2.05 + i * 0.82, 6.6, 1.6 }, if i % 2 == 0 then st.Accent else C.White, Enum.Material.Fabric, Vector3.new(-18, 0, 0))
		end
		for _, x in { x0 - 2.2, x0 + 2.2 } do
			k.box("AwningPole", { 0.25, 5.2, 0.25 }, { x, 3.6, 0.2 }, C.Bark, Enum.Material.Wood)
		end
		k.box("Counter", { 4.6, 2.2, 1.6 }, { x0, 2.1, 1.6 }, Color3.fromRGB(150, 106, 62), Enum.Material.WoodPlanks, nil, true)
		k.box("CounterTop", { 4.9, 0.25, 1.9 }, { x0, 3.3, 1.6 }, C.Bark, Enum.Material.Wood)
	end
	-- Left counter: a balance scale, one part against a pile of coins.
	k.rod("ScaleFoot", "Y", 0.25, 1.1, { -5.3, 3.55, 1.6 }, C.Gold)
	k.rod("ScalePost", "Y", 2, 0.18, { -5.3, 4.6, 1.6 }, C.Gold)
	k.box("ScaleBeam", { 3, 0.16, 0.16 }, { -5.3, 5.5, 1.6 }, C.Gold, Enum.Material.Metal, Vector3.new(0, 0, 8))
	for _, side in { -1, 1 } do
		local y = 4.3 + side * 0.2
		k.rod("Pan", "Y", 0.12, 1.1, { -5.3 + side * 1.4, y, 1.6 }, C.Gold)
		k.box("PanWire", { 0.05, 1, 0.05 }, { -5.3 + side * 1.4, y + 0.6, 1.6 }, C.Steel500)
	end
	k.box("PartOnScale", { 0.6, 0.6, 0.6 }, { -6.7, 4.45, 1.6 }, st.Accent, Enum.Material.Metal, Vector3.new(0, 30, 0))
	for i = 0, 3 do
		k.rod("Coin", "Y", 0.12, 0.55, { -3.9, 4.62 + i * 0.13, 1.6 }, C.Gold)
	end
	-- Right counter: goods with price tags.
	for i, g in { { 4, C.Red }, { 5.3, C.Cyan }, { 6.6, C.Purple } } do
		k.box("Goods", { 0.8, 0.5 + i * 0.2, 0.8 }, { g[1], 3.7 + i * 0.1, 1.7 }, g[2], Enum.Material.Metal, Vector3.new(0, i * 20, 0))
		local tag = k.box("PriceTag", { 0.7, 0.4, 0.06 }, { g[1], 2.9, 0.75 }, C.White)
		k.text(tag, tostring(i * 25), C.Steel900)
	end
	-- Crates, a barrel, sacks and hanging lanterns.
	crate(k, -6.6, 1, 4.2, 1.8, 8)
	crate(k, -4.6, 1, 4.4, 1.5, -10)
	crate(k, -6.4, 2.8, 4.3, 1.3, 20)
	k.rod("Barrel", "Y", 2.4, 1.8, { 6.6, 2.2, 4.3 }, C.Bark, Enum.Material.Wood, true)
	for _, y in { 1.6, 2.9 } do
		k.rod("Hoop", "Y", 0.2, 1.88, { 6.6, y, 4.3 }, C.Steel500)
	end
	k.ball("Sack", 1.7, { 4.4, 1.75, 4.3 }, Color3.fromRGB(190, 164, 118), Enum.Material.Fabric)
	k.ball("SackTie", 0.6, { 4.4, 2.75, 4.3 }, Color3.fromRGB(190, 164, 118), Enum.Material.Fabric)
	local board = k.box("Chalkboard", { 4, 2.4, 0.2 }, { 0, 6, 5.38 }, Color3.fromRGB(34, 48, 42))
	k.text(board, "BUY LOW\nSELL HIGH\nSHAKE HANDS", C.White)
	for _, x in { -2.7, 2.7 } do
		k.glow({ 0.6, 0.8, 0.6 }, { x, 5.6, 0.2 }, C.Warm)
		k.box("LanternCap", { 0.8, 0.2, 0.8 }, { x, 6.1, 0.2 }, C.Steel900, Enum.Material.Metal)
	end
	-- Roof: a giant coin between two swap arrows.
	k.rod("BigCoin", "Z", 0.8, 5, { 0, 16.1, 4.3 }, C.Gold)
	k.rod("BigCoinRim", "Z", 0.86, 4, { 0, 16.1, 4.3 }, C.Bronze)
	k.rod("BigCoinFace", "Z", 0.9, 3.5, { 0, 16.1, 4.3 }, C.Gold)
	k.box("CoinMark", { 0.7, 2.2, 0.96 }, { 0, 16.1, 4.3 }, C.Bronze, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		k.box("Arrow", { 2.6, 0.7, 0.5 }, { side * 4.7, 16.1 + side * 0.9, 4.3 }, st.Accent, Enum.Material.Metal)
		k.wedge("ArrowTip", { 0.5, 1, 1.2 }, { side * 6.5, 16.6 + side * 0.9, 4.3 }, st.Accent, Enum.Material.Metal, Vector3.new(0, -90 * side, 0))
		k.wedge("ArrowTip", { 0.5, 1, 1.2 }, { side * 6.5, 15.6 + side * 0.9, 4.3 }, st.Accent, Enum.Material.Metal, Vector3.new(0, -90 * side, 180))
	end
end

function DRESS.AssemblyStation(k, m, cf, st)
	-- A robot on the stand with a gantry crane bringing its next arm.
	k.rod("BuildStand", "Y", 0.5, 4.2, { -5, 1.25, 2 }, C.Steel900, nil, true)
	k.box("Hazard", { 4.6, 0.04, 0.4 }, { -5, 1.03, -0.5 }, C.Gold)
	robot(m, cf * CFrame.new(-5, 1.5, 2), st.Accent, 0.64)
	for _, x in { -7.4, -2.8 } do
		k.box("GantryLeg", { 0.4, 6.3, 0.4 }, { x, 4.15, 0.4 }, C.Gold, Enum.Material.Metal, nil, true)
	end
	k.box("GantryBeam", { 5, 0.5, 0.6 }, { -5.1, 7.45, 0.4 }, C.Gold, Enum.Material.Metal)
	k.box("Trolley", { 1, 0.5, 0.9 }, { -3.7, 7, 0.4 }, C.Steel900, Enum.Material.Metal)
	k.rod("CraneCable", "Y", 0.7, 0.1, { -3.7, 6.5, 0.4 }, C.Steel500)
	k.box("HangingArm", { 0.6, 1.6, 0.6 }, { -3.7, 5.4, 0.4 }, st.Accent, Enum.Material.Metal)
	k.box("HangingFist", { 0.8, 0.7, 0.8 }, { -3.7, 4.3, 0.4 }, C.Steel900, Enum.Material.Metal)
	-- An orange welding arm.
	k.rod("ArmBase", "Y", 1, 1.6, { 4.4, 1.5, 3.2 }, C.Steel900, nil, true)
	k.box("ArmLower", { 0.8, 3, 0.8 }, { 4.6, 3.3, 3.2 }, C.Orange, Enum.Material.Metal, Vector3.new(0, 0, -14))
	k.rod("ArmElbow", "Z", 1.1, 1.1, { 5, 4.8, 3.2 }, C.Steel900)
	k.box("ArmUpper", { 0.6, 2.6, 0.6 }, { 5.9, 5.3, 2.7 }, C.Orange, Enum.Material.Metal, Vector3.new(-25, 0, -72))
	k.rod("ArmTool", "Y", 1, 0.3, { 7, 5, 2.2 }, C.Steel500)
	k.glow({ 0.4, 0.4, 0.4 }, { 7, 4.4, 2.2 }, C.Cyan)
	-- The belt with parts on their way.
	k.box("Conveyor", { 3.8, 1.4, 6 }, { 5.8, 1.7, -1.4 }, C.Steel700, Enum.Material.Metal, nil, true)
	k.box("Belt", { 3, 0.12, 6.1 }, { 5.8, 2.44, -1.4 }, C.Rubber, Enum.Material.DiamondPlate)
	k.box("PartHead", { 1.1, 0.9, 0.9 }, { 5.6, 2.95, -3.4 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 25, 0))
	k.glow({ 0.8, 0.2, 0.06 }, { 5.38, 3, -3.86 }, C.Cyan, Vector3.new(0, 25, 0))
	k.box("PartChest", { 1.6, 1.2, 1 }, { 5.9, 3.1, -1.4 }, st.Accent, Enum.Material.Metal, Vector3.new(0, -10, 0))
	k.box("PartLeg", { 0.7, 0.7, 1.7 }, { 5.6, 2.85, 0.7 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 15, 0))
	-- Blueprints.
	for i, x in { -2, 1.6 } do
		local print = k.box("Blueprint", { 2.9, 2, 0.1 }, { x, 6.2, 5.42 }, Color3.fromRGB(30, 84, 170), Enum.Material.Fabric)
		k.text(print, if i == 1 then "MODEL A\n🤖" else "ARM x2\n🦾", C.White)
	end
	-- Roof: a giant robot head.
	k.box("BigHead", { 4.6, 3.6, 3 }, { 0, 15.4, 4.2 }, Color3.fromRGB(196, 202, 212), Enum.Material.Metal)
	k.box("BigVisor", { 3.8, 1.3, 0.3 }, { 0, 15.8, 2.66 }, C.Steel900, Enum.Material.Glass)
	for _, side in { -1, 1 } do
		k.glow({ 0.9, 0.5, 0.2 }, { side * 0.95, 15.8, 2.5 }, st.Accent)
		k.rod("BigEar", "X", 0.7, 1.7, { side * 2.6, 15.6, 4.2 }, st.Accent)
	end
	for i = -2, 2 do
		k.box("BigGrille", { 0.3, 0.7, 0.2 }, { i * 0.55, 14.4, 2.66 }, C.Steel900, Enum.Material.Metal)
	end
	k.rod("Antenna", "Y", 1.8, 0.2, { 1.4, 18, 4.2 }, C.Steel500)
	k.glow({ 0.6, 0.6, 0.6 }, { 1.4, 19, 4.2 }, C.Red).Shape = Enum.PartType.Ball
end

function DRESS.ComponentStorage(k, _m, _cf, st)
	-- Pallet racks, two bays, three levels.
	local blue, beam = Color3.fromRGB(40, 78, 140), C.Orange
	local wares = { Color3.fromRGB(176, 132, 84), C.Steel500, Color3.fromRGB(150, 108, 66), st.Accent, Color3.fromRGB(120, 126, 134) }
	for _, side in { -1, 1 } do
		local x0 = side * 5.2
		for _, x in { x0 - 2.2, x0 + 2.2 } do
			for _, z in { 3, 5 } do
				k.box("RackPost", { 0.25, 6.2, 0.25 }, { x, 4.1, z }, blue, Enum.Material.Metal)
			end
		end
		for level = 0, 2 do
			local y = 1.4 + level * 2.05
			k.box("Shelf", { 4.6, 0.2, 2.2 }, { x0, y, 4 }, beam, Enum.Material.Metal, nil, level == 0)
			for i = 0, 2 do
				if (i + level + side) % 4 ~= 0 then
					local h = 1 + ((i * 7 + level * 3) % 4) * 0.16
					k.box("Box", { 1.25, h, 1.5 }, { x0 - 1.45 + i * 1.45, y + 0.1 + h / 2, 4 }, wares[(i + level * 2 + (if side > 0 then 1 else 3)) % #wares + 1], if (i + level) % 2 == 0 then Enum.Material.Cardboard else Enum.Material.Metal, Vector3.new(0, (i * 5 + level * 4) % 9 - 4, 0))
				end
			end
		end
	end
	-- The forklift, a crate on its forks.
	local yellow = Color3.fromRGB(236, 180, 30)
	k.box("ForkliftBody", { 2.2, 1.5, 2.6 }, { 5.4, 2.4, -1.2 }, yellow, Enum.Material.Metal, nil, true)
	k.box("ForkliftBack", { 2.2, 1, 0.8 }, { 5.4, 3.4, -0.3 }, C.Steel900, Enum.Material.Metal)
	k.box("ForkliftSeat", { 1.2, 0.9, 0.9 }, { 5.4, 3.5, -1.2 }, C.Rubber, Enum.Material.Leather)
	for _, x in { 4.45, 6.35 } do
		k.box("RollBar", { 0.16, 2.6, 0.16 }, { x, 4.8, -0.2 }, C.Steel900, Enum.Material.Metal)
		k.box("RollBar", { 0.16, 2.6, 0.16 }, { x, 4.8, -2.2 }, C.Steel900, Enum.Material.Metal)
		k.box("Mast", { 0.25, 4.6, 0.3 }, { x + (5.4 - x) * 0.3, 3.7, -2.75 }, C.Steel500, Enum.Material.Metal)
		k.box("Fork", { 0.3, 0.14, 2 }, { x + (5.4 - x) * 0.4, 1.7, -3.8 }, C.Steel500, Enum.Material.Metal)
		for _, z in { -0.4, -2.2 } do
			k.rod("Wheel", "X", 0.5, 1.2, { x + (if x < 5.4 then -0.2 else 0.2), 1.7, z }, C.Rubber)
		end
	end
	k.box("ForkliftRoof", { 2.3, 0.16, 2.4 }, { 5.4, 6.1, -1.2 }, C.Steel900, Enum.Material.Metal)
	crate(k, 5.4, 1.8, -3.9, 1.6)
	-- A pallet of oil drums and boxes to be sorted.
	k.box("Pallet", { 3.2, 0.35, 3 }, { -5.4, 1.2, -1.2 }, C.Bark, Enum.Material.WoodPlanks, nil, true)
	for i, d in { { -6.2, -1.9, C.Red }, { -4.7, -1.9, st.Accent }, { -6.2, -0.5, C.Steel500 } } do
		k.rod("Drum", "Y", 1.9, 1.3, { d[1], 2.35, d[2] }, d[3], nil, true)
		k.rod("DrumRim", "Y", 0.12, 1.38, { d[1], 2.9, d[2] }, C.Steel900)
		local _ = i
	end
	k.box("Box", { 1.2, 1, 1.1 }, { -4.6, 1.9, -0.5 }, wares[1], Enum.Material.Cardboard, Vector3.new(0, 12, 0))
	-- The roller door and the yellow lines.
	for i = 0, 7 do
		k.box("Shutter", { 5, 0.7, 0.12 }, { 0, 1.5 + i * 0.74, 5.4 }, if i % 2 == 0 then C.Steel500 else C.Steel700, Enum.Material.Metal)
	end
	for _, x in { -2.9, 2.9 } do
		k.box("Line", { 0.25, 0.04, 9.5 }, { x, 1.03, -1 }, C.Gold)
	end
	-- Roof: stacked shipping containers.
	for _, c in { { -3.4, 14.6, C.WeldRed, "PARTS" }, { 3.6, 14.6, Color3.fromRGB(40, 90, 150), "BOLTS" }, { 0.4, 17.1, Color3.fromRGB(60, 130, 80), "KEEP DRY" } } do
		local box = k.box("Container", { 6.4, 2.5, 2.8 }, { c[1], c[2], 4.2 }, c[3], Enum.Material.CorrodedMetal)
		k.text(box, c[4], C.White)
		for _, x in { -3.1, 3.1 } do
			k.box("ContainerEdge", { 0.25, 2.52, 2.9 }, { c[1] + x, c[2], 4.2 }, dim(c[3], 0.65), Enum.Material.Metal)
		end
	end
end

function DRESS.CraftStation(k, m, cf, st)
	-- Two capsule machines full of parts; each opens the Craft screen.
	for i, x in { -5.4, 5.4 } do
		local body = part(m, { Name = "Capsule" .. i, Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 3.2, 3.2), CFrame = cf * CFrame.new(x, 2.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = if i == 1 then C.WeldRed else st.Accent })
		k.rod("Collar", "Y", 0.4, 3.5, { x, 4.1, 0 }, C.Gold)
		local glass = part(m, { Name = "Glass", Shape = Enum.PartType.Ball, Size = Vector3.one * 3.6, CFrame = cf * CFrame.new(x, 5.6, 0), Material = Enum.Material.Glass, Color = C.White, Transparency = 0.72, CanCollide = false, CastShadow = false })
		glass.Reflectance = 0.05
		for n = 0, 8 do
			local a = n * 2.4
			local r = if n < 5 then 0.95 else 0.5
			k.ball("Prize", 0.85, { x + math.cos(a) * r, 4.75 + (if n < 5 then 0 else 0.7) + (n % 2) * 0.12, math.sin(a) * r }, ({ C.Red, C.Gold, C.Green, C.Blue, C.Purple })[n % 5 + 1])
		end
		k.rod("Cap", "Y", 0.5, 1.6, { x, 7.4, 0 }, C.Gold)
		k.rod("Crank", "Z", 0.4, 1, { x, 3, -1.65 }, C.Gold)
		k.box("CrankBar", { 1.2, 0.25, 0.2 }, { x, 3, -1.9 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 0, 30))
		k.box("Chute", { 1.2, 0.9, 0.5 }, { x, 1.6, -1.55 }, C.Steel900, Enum.Material.Metal)
		prompt(body, "Craft", "Craft Machine", "Craft")
	end
	-- The furnace, its pipes, and an anvil with a hammer on it.
	k.box("Furnace", { 4, 4.4, 2.2 }, { -5, 3.2, 4.3 }, Color3.fromRGB(70, 62, 60), Enum.Material.Cobblestone, nil, true)
	k.glow({ 2, 1.7, 0.15 }, { -5, 2.6, 3.18 }, C.Orange, nil, 0.95)
	for i = -1, 1 do
		k.box("Grate", { 0.16, 1.8, 0.16 }, { -5 + i * 0.6, 2.6, 3.06 }, C.Steel900, Enum.Material.Metal)
	end
	k.box("FurnaceLip", { 2.6, 0.3, 0.6 }, { -5, 3.6, 3 }, C.Steel900, Enum.Material.Metal)
	k.rod("Flue", "Y", 2, 1.1, { -5, 6.4, 4.4 }, C.Copper)
	k.box("Stump", { 1.5, 1.1, 1.3 }, { 4.2, 1.55, 3.6 }, C.Bark, Enum.Material.Wood)
	k.box("Anvil", { 1.1, 0.6, 0.7 }, { 4.2, 2.4, 3.6 }, C.Steel900, Enum.Material.Metal)
	k.box("AnvilTop", { 2.1, 0.5, 0.9 }, { 4.2, 2.95, 3.6 }, C.Steel900, Enum.Material.Metal)
	k.glow({ 0.9, 0.14, 0.3 }, { 3.9, 3.27, 3.6 }, C.Orange, nil, 0.95)
	k.box("HammerShaft", { 1.3, 0.16, 0.16 }, { 5, 3.35, 3.5 }, C.Bark, Enum.Material.Wood, Vector3.new(0, 25, 0))
	k.box("HammerHead", { 0.5, 0.5, 0.9 }, { 4.5, 3.4, 3.3 }, C.Steel500, Enum.Material.Metal, Vector3.new(0, 25, 0))
	-- A star-shaped costume rail: the cosmetics crates.
	k.rod("Mirror", "Z", 0.2, 2.6, { 6.6, 5.4, 5.3 }, C.Gold)
	local mirror = k.rod("MirrorGlass", "Z", 0.24, 2.2, { 6.6, 5.4, 5.28 }, Color3.fromRGB(190, 220, 240), Enum.Material.Glass)
	mirror.Reflectance = 0.4
	local ad = k.box("Poster", { 2.4, 2.4, 0.1 }, { 2.4, 6, 5.42 }, C.Purple, Enum.Material.Fabric)
	k.text(ad, "NEW!\n🕺 DANCES", C.White)
	local ad2 = k.box("Poster", { 2.4, 2.4, 0.1 }, { -1.4, 6, 5.42 }, Color3.fromRGB(40, 44, 58), Enum.Material.Fabric)
	k.text(ad2, "WHAT WILL\nYOU GET?", C.Gold)
	-- Roof: two smoking chimneys and a gear.
	for i, x in { -4.8, -2.4 } do
		local h = 5 - i
		k.rod("Chimney", "Y", h, 1.7, { x, 13.3 + h / 2, 4.4 }, Color3.fromRGB(128, 62, 48), Enum.Material.Brick)
		local top = k.rod("ChimneyTop", "Y", 0.5, 2.1, { x, 13.5 + h, 4.4 }, C.Steel900)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Color = ColorSequence.new(Color3.fromRGB(150, 150, 158))
		smoke.Rate = 3
		smoke.Lifetime = NumberRange.new(3, 4.5)
		smoke.Speed = NumberRange.new(2, 3)
		smoke.EmissionDirection = Enum.NormalId.Right
		smoke.Size = NumberSequence.new(1, 3.4)
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		smoke.Parent = top
	end
	gear(k, 3.4, 15.9, 4.4, 3.8, st.Accent)
end

local function buildStation(world: Instance, st: Station)
	local m = model(world, st.Name)
	local pos = hubPoint(st.Angle, STATION_RADIUS)
	-- Face the centre.
	local cf = CFrame.lookAt(pos, Vector3.new(0, 0, 0))
	local look = STATION_LOOKS[st.Name] or { Floor = { C.Steel700, Enum.Material.DiamondPlate }, Wall = { C.Steel800, Enum.Material.Metal } }
	part(m, { Name = "Platform", Size = Vector3.new(16, 1, 12), CFrame = cf * CFrame.new(0, 0.5, 0), Color = look.Floor[1], Material = look.Floor[2] })
	neon(m, Vector3.new(15.6, 0.15, 0.35), cf * CFrame.new(0, 1.05, -5.85), st.Accent) -- lit front edge
	part(m, { Name = "BackWall", Size = Vector3.new(16, 12, 1), CFrame = cf * CFrame.new(0, 6.5, 6), Color = look.Wall[1], Material = look.Wall[2] })
	part(m, { Name = "Roof", Size = Vector3.new(17, 0.8, 5), CFrame = cf * CFrame.new(0, 12.9, 4.2), Color = C.Steel900 })
	neon(m, Vector3.new(17, 0.3, 0.3), cf * CFrame.new(0, 12.5, 1.75), st.Accent)
	for _, side in { -1, 1 } do
		part(m, { Name = "Pillar", Size = Vector3.new(1.2, 13, 1.2), CFrame = cf * CFrame.new(7.6 * side, 6.5, 5.4), Color = C.Steel900 })
		neon(m, Vector3.new(0.3, 11, 0.3), cf * CFrame.new(7.6 * side, 6.5, 4.75), st.Accent)
	end
	sign(m, cf * CFrame.new(0, 9.6, 5.4), 13, st.Title, st.Accent, st.Sub)

	-- The interactive console in front of the wall.
	local console = part(m, { Name = "Console", Size = Vector3.new(5, 3.5, 2.5), CFrame = cf * CFrame.new(0, 2.75, 1), Color = C.Steel900 })
	local screen = neon(m, Vector3.new(4, 1.6, 0.2), cf * CFrame.new(0, 4.1, -0.3) * CFrame.Angles(math.rad(-25), 0, 0), st.Accent, nil, 0.4)
	screen.Transparency = 0.2
	light(console, "PointLight", st.Accent, 12, 0.5)
	prompt(console, st.Action, st.Title, st.Screen)

	local dress = DRESS[st.Name]
	if dress then
		dress(dresser(m, cf), m, cf, st)
	end
	m.WorldPivot = cf
end

-- One fight ring: raised canvas, corner posts, ropes, invisible walls (watch only), two floodlight
-- towers, a hanging four-sided scoreboard, a name sign, and Person 2's arena markers.
local function buildRing(parent: Instance, i: number)
	local base = ringFrame(i)
	local accent = if i % 2 == 0 then C.Blue else C.Red
	local m = model(parent, "Ring" .. i)

	part(m, { Name = "Platform", Size = Vector3.new(RING_HALF * 2, 3, RING_HALF * 2), CFrame = base * CFrame.new(0, 1.5, 0), Color = C.Steel700:Lerp(accent, 0.35) })
	neon(m, Vector3.new(RING_HALF * 2 + 0.2, 0.15, RING_HALF * 2 + 0.2), base * CFrame.new(0, 0.5, 0), accent, nil, 0.4)
	local canvasHalf = RING_HALF - 1
	part(m, { Name = "Canvas", Size = Vector3.new(canvasHalf * 2, 0.3, canvasHalf * 2), CFrame = base * CFrame.new(0, 3.15, 0), Color = Color3.fromRGB(28, 34, 52), Material = Enum.Material.Fabric })
	part(m, { Name = "CentreLine", Size = Vector3.new(0.3, 0.05, canvasHalf * 2), CFrame = base * CFrame.new(0, 3.3, 0), Color = Color3.fromRGB(86, 92, 112), Material = Enum.Material.Fabric, CanCollide = false, CastShadow = false })
	-- Corner posts (red / blue) and three ropes per side.
	local c = canvasHalf - 0.5
	for k, corner in { { -c, -c, C.Red }, { c, -c, C.Blue }, { c, c, C.Red }, { -c, c, C.Blue } } do
		part(m, { Name = "Post" .. k, Size = Vector3.new(1.4, 8, 1.4), CFrame = base * CFrame.new(corner[1], 7, corner[2]), Color = C.Steel900 })
		-- A padded turnbuckle on the inside of each post, in the corner's colour.
		part(m, { Name = "Pad" .. k, Size = Vector3.new(1.7, 5.2, 1.7), CFrame = base * CFrame.new(corner[1], 7.6, corner[2]), Color = dim(corner[3], 0.6), Material = Enum.Material.Leather, CanCollide = false })
	end
	-- Slim cloth ropes in muted colours: they frame the fight without covering it.
	-- (Named "Rope" with the ring's id below: the fight camera fades them further while a fight is on.)
	for r, h in { 5.6, 7.6, 9.6 } do
		local color = if r == 1 then dim(C.Red, 0.55) elseif r == 2 then Color3.fromRGB(150, 156, 168) else dim(C.Blue, 0.55)
		for _, rope in {
			{ Vector3.new(c * 2, 0.16, 0.16), Vector3.new(0, h, -c) },
			{ Vector3.new(c * 2, 0.16, 0.16), Vector3.new(0, h, c) },
			{ Vector3.new(0.16, 0.16, c * 2), Vector3.new(-c, h, 0) },
			{ Vector3.new(0.16, 0.16, c * 2), Vector3.new(c, h, 0) },
		} do
			part(m, { Name = "Rope", Size = rope[1], CFrame = base * CFrame.new(rope[2]), Color = color, Material = Enum.Material.Fabric, CastShadow = false })
		end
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
		neon(m, Vector3.new(3.2, 1.6, 0.2), head.CFrame * CFrame.new(0, 0, -0.85), C.Warm, false, 0.75)
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Angle = 50
		spot.Range = 60
		spot.Brightness = 1.4
		spot.Color = C.White
		spot.Shadows = false
		spot.Parent = head
	end
	-- Four-sided scoreboard hanging high over the canvas (World/FightScreens draws it).
	local board = part(m, { Name = "Scoreboard", Size = Vector3.new(12, 7, 12), CFrame = base * CFrame.new(0, 41, 0), Color = C.Steel900, CanCollide = false, CanQuery = false })
	board:SetAttribute("RingId", i)
	CollectionService:AddTag(board, "FightScreen")
	neon(m, Vector3.new(12.2, 0.2, 12.2), base * CFrame.new(0, 37.4, 0), accent, nil, 0.4)
	for _, side in { -1, 1 } do
		part(m, { Name = "Cable", Size = Vector3.new(0.2, 10, 0.2), CFrame = base * CFrame.new(5 * side, 49.5, 0), Color = C.Steel900, CanCollide = false, CanQuery = false })
	end
	-- Name sign on the hub side, above the walls.
	local nameSign = sign(m, base * CFrame.new(0, 16, -BLOCKER_HALF - 1.5), 12, "Ring " .. i, accent, "Walk up to watch")
	-- Its back is in every fight's picture, so that side names the game instead of staying blank.
	local back = (nameSign:FindFirstChildOfClass("SurfaceGui") :: SurfaceGui):Clone()
	back.Name = "Back"
	back.Face = Enum.NormalId.Back
	for _, label in back:GetChildren() do
		if label:IsA("TextLabel") then
			label.Text = if label.Font == Enum.Font.GothamBlack then "IRONCLASH" else "Ring " .. i
		end
	end
	back.Parent = nameSign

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
	part(low, { Name = "Step1", Size = Vector3.new(30, 1.2, 4), CFrame = base * CFrame.new(0, 0.6, 24), Color = C.Steel700:Lerp(SPECTATOR_COLOURS[i % 6 + 2], 0.4) })
	neon(low, Vector3.new(30, 0.12, 0.2), base * CFrame.new(0, 0.9, 21.95), C.Purple, nil, 0.35)
	low.WorldPivot = base * CFrame.new(0, 0, 24)
	local high = model(parent, "BleacherStep")
	part(high, { Name = "Step2", Size = Vector3.new(30, 2.6, 4), CFrame = base * CFrame.new(0, 1.3, 28), Color = C.Steel800:Lerp(SPECTATOR_COLOURS[i % 6 + 2], 0.3) })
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

-- Six big screens in the air between the hub and the rings, showing every fight in the server. Each hangs under
-- four propellers, facing the middle; both sides show the picture.
local SCREEN_COUNT, SCREEN_RADIUS, SCREEN_HEIGHT = 6, 80, 27
local function buildBillboards(world: Instance)
	local f = folder(world, "Billboards")
	local up = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's long side is its X
	for i = 0, SCREEN_COUNT - 1 do
		local cf = CFrame.lookAt(hubPoint(18 + i * 360 / SCREEN_COUNT, SCREEN_RADIUS), Vector3.new(0, 0, 0)) * CFrame.new(0, SCREEN_HEIGHT, 0)
		local m = model(f, "FightBillboard")
		m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		local function add(name: string, size: Vector3, at: CFrame, color: Color3, more: { [string]: any }?): BasePart
			local props: { [string]: any } = { Name = name, Size = size, CFrame = cf * at, Color = color, CanCollide = false }
			for k, v in more or {} do
				props[k] = v
			end
			return part(m, props)
		end
		local screen = add("BillboardScreen", Vector3.new(22, 12.4, 1), CFrame.new(), C.Steel900)
		screen:SetAttribute("Billboard", true)
		CollectionService:AddTag(screen, "FightScreen")
		for _, side in { -1, 1 } do
			add("Frame", Vector3.new(23, 0.5, 1.3), CFrame.new(0, 6.4 * side, 0), C.Steel700)
			add("Frame", Vector3.new(0.5, 13.3, 1.3), CFrame.new(11.25 * side, 0, 0), C.Steel700)
		end
		-- The drone: a body on top, four arms, a propeller in a ring on each.
		add("Body", Vector3.new(7, 1.3, 3.2), CFrame.new(0, 7.5, 0), C.Steel800)
		add("Body", Vector3.new(4, 0.6, 2.2), CFrame.new(0, 8.4, 0), C.Steel600)
		add("Eye", Vector3.new(1.6, 0.5, 0.2), CFrame.new(0, 7.5, -1.65), C.Cyan or Color3.fromRGB(90, 220, 255), { Material = Enum.Material.Neon })
		for _, x in { -1, 1 } do
			for _, z in { -1, 1 } do
				local tip = Vector3.new(11.6 * x, 8.6, 4 * z)
				local root = Vector3.new(3 * x, 7.6, 1.2 * z)
				add("Arm", Vector3.new(0.5, 0.5, (tip - root).Magnitude), CFrame.lookAt((tip + root) / 2, tip), C.Steel700)
				add("Motor", Vector3.new(1.7, 1.1, 1.1), CFrame.new(tip) * up, C.Steel900, { Shape = Enum.PartType.Cylinder })
				add("Light", Vector3.new(0.5, 0.5, 0.5), CFrame.new(tip - Vector3.new(0, 1.05, 0)), if x < 0 then Color3.fromRGB(255, 60, 60) else Color3.fromRGB(60, 255, 120), { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
				for k = 0, 7 do -- the guard ring
					local a = k * math.pi / 4
					add("Guard", Vector3.new(2.7, 0.35, 0.25), CFrame.new(tip + Vector3.new(0, 0.95, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 3.2), C.Steel600)
				end
				for b = 0, 1 do
					local blade = add("Blade", Vector3.new(5.7, 0.1, 0.55), CFrame.new(tip + Vector3.new(0, 1.0, 0)) * CFrame.Angles(0, b * math.pi / 2, 0), C.Steel500, { CastShadow = false })
					blade:SetAttribute("Spin", x * z)
				end
				add("Blur", Vector3.new(0.05, 5.8, 5.8), CFrame.new(tip + Vector3.new(0, 1.0, 0)) * up, Color3.fromRGB(200, 215, 230), { Shape = Enum.PartType.Cylinder, Transparency = 0.86, CastShadow = false, Material = Enum.Material.SmoothPlastic })
			end
		end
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
		if i % 4 == 0 then
			neon(f, Vector3.new(width, 0.15, 0.65), cf * CFrame.new(0, 12.05, 0), C.Blue, nil, 0.4)
		end
	end
	-- Invisible top so nobody climbs over on something tall.
	for i = 0, segments - 1 do
		local a = math.rad(i * 360 / segments)
		local cf = CFrame.new(math.cos(a) * FENCE_RADIUS, 0, math.sin(a) * FENCE_RADIUS) * CFrame.Angles(0, -a + math.rad(90), 0)
		part(f, { Name = "FenceBlocker", Size = Vector3.new(width, 40, 0.6), CFrame = cf * CFrame.new(0, 32, 0), Transparency = 1, CastShadow = false })
	end
end

----------------------------------------------------------------------
-- The city outside the fence
----------------------------------------------------------------------

-- Three rows, so the city has depth and no gap shows the end of the world: works close by, towers behind them,
-- and plain high-rises at the back. Only scenery: nothing collides, casts a shadow or is found by a ray.
local CITY_GROUND = -0.6
local TRAIN_RADIUS = 188
local TRAIN_HEIGHT = 27
-- Dark, but each in a color of its own.
local WALLS = { Color3.fromRGB(38, 52, 92), Color3.fromRGB(62, 42, 92), Color3.fromRGB(30, 66, 82), Color3.fromRGB(78, 42, 62), Color3.fromRGB(44, 60, 78), Color3.fromRGB(84, 58, 50) }
local HAZE = Color3.fromRGB(88, 104, 150) -- far away buildings fade towards this

local roofs: { { any } } = {} -- { CFrame, width, depth } of the flat roofs, for the Winter set's snow

local function cityPart(m: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, extra: { [string]: any }?): BasePart
	local props: { [string]: any } = { Name = name, Size = size, CFrame = cf, Color = color, Material = mat or Enum.Material.Concrete, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	for k, v in extra or {} do
		props[k] = v
	end
	return part(m, props)
end

local function cityGlow(m: Instance, size: Vector3, cf: CFrame, color: Color3, transparency: number?): BasePart
	local p = neon(m, size, cf, color, false)
	p.Name = "Light"
	p.CanQuery, p.CanTouch = false, false
	p.Transparency = transparency or 0.45
	return p
end

local function cityRod(m: Instance, name: string, height: number, across: number, cf: CFrame, color: Color3, mat: Enum.Material?): BasePart
	return cityPart(m, name, Vector3.new(height, across, across), cf * CFrame.Angles(0, 0, math.rad(90)), color, mat, { Shape = Enum.PartType.Cylinder })
end

-- A block with its foot at `cf`, facing the arena (-Z).
local function block(m: Instance, cf: CFrame, w: number, h: number, d: number, color: Color3, roof: boolean?): CFrame
	cityPart(m, "Building", Vector3.new(w, h, d), cf * CFrame.new(0, h / 2, 0), color)
	local top = cf * CFrame.new(0, h, 0)
	if roof ~= false then
		cityPart(m, "Parapet", Vector3.new(w + 1.2, 1.4, d + 1.2), top * CFrame.new(0, -0.4, 0), color:Lerp(C.Steel900, 0.45))
		table.insert(roofs, { top, w, d })
	end
	return top
end

-- Rows of lit offices on the front: each floor is lit over a different stretch, a few not at all.
local function windows(m: Instance, cf: CFrame, w: number, h: number, d: number, rng: Random, color: Color3, step: number)
	local y = step
	while y < h - step * 0.5 do
		local wide = w * rng:NextNumber(0.3, 0.84)
		if rng:NextNumber() > 0.16 then
			local slack = (w * 0.88 - wide) / 2
			cityGlow(m, Vector3.new(wide, 1.5, 0.3), cf * CFrame.new(rng:NextNumber(-slack, slack), y, -d / 2 - 0.1), color, rng:NextNumber(0.42, 0.68))
		end
		y += step
	end
end

local function beacon(m: Instance, top: CFrame, height: number)
	cityRod(m, "Antenna", height, 0.7, top * CFrame.new(0, height / 2, 0), C.Steel500, Enum.Material.Metal)
	cityGlow(m, Vector3.new(1.6, 1.6, 1.6), top * CFrame.new(0, height, 0), C.Red, 0.1).Shape = Enum.PartType.Ball
end

local function citySign(m: Instance, cf: CFrame, width: number, height: number, text: string, accent: Color3)
	local board = cityPart(m, "CitySign", Vector3.new(width, height, 1), cf, C.Steel900, Enum.Material.Metal)
	for _, x in { -0.32, 0.32 } do
		cityPart(m, "SignLeg", Vector3.new(0.8, 5, 0.8), cf * CFrame.new(width * x, -height / 2 - 2.5, 0.8), C.Steel600, Enum.Material.Metal)
	end
	cityGlow(m, Vector3.new(width, 0.5, 1.1), cf * CFrame.new(0, -height / 2, 0), accent, 0.2)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 14
	gui.LightInfluence = 0
	gui.MaxDistance = 1000
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.fromScale(0.9, 0.72)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.Text = text
	title.TextColor3 = accent
	title.Parent = gui
end

-- The front row: a saw-tooth factory, a tank farm, a container yard with its crane, a workshop under a big gear.
local WORKS: { (m: Instance, cf: CFrame, wall: Color3, accent: Color3, rng: Random) -> () } = {
	function(m, cf, wall, accent, rng)
		local w, h, d = 60, rng:NextNumber(22, 28), 32
		block(m, cf, w, h, d, wall, false)
		for i = 0, 3 do
			local x = -w / 2 + (i + 0.5) * w / 4
			cityPart(m, "SawRoof", Vector3.new(d, 8, w / 4), cf * CFrame.new(x, h + 4, 0) * CFrame.Angles(0, math.rad(90), 0), wall:Lerp(C.Steel600, 0.4), Enum.Material.Metal, { Class = "WedgePart" })
			cityGlow(m, Vector3.new(w / 4 - 4, 2.4, 0.3), cf * CFrame.new(x, h * 0.74, -d / 2 - 0.1), C.Warm)
		end
		cityPart(m, "Gate", Vector3.new(14, 14, 0.4), cf * CFrame.new(-14, 7, -d / 2 - 0.1), C.Steel600, Enum.Material.DiamondPlate)
		for i, x in { 14, 23 } do
			local tall = h + 22 + i * 7
			cityRod(m, "Chimney", tall, 5, cf * CFrame.new(x, tall / 2, d * 0.32), C.Steel700, Enum.Material.Metal)
			for k = 1, 2 do
				cityRod(m, "ChimneyBand", 1.4, 5.5, cf * CFrame.new(x, tall - k * 5, d * 0.32), accent:Lerp(wall, 0.35), Enum.Material.Metal)
			end
		end
	end,
	function(m, cf, wall, accent, rng)
		for i, x in { -21, 0, 21 } do
			local tall, across = rng:NextNumber(22, 36), rng:NextNumber(15, 18)
			cityRod(m, "Tank", tall, across, cf * CFrame.new(x, tall / 2, 0), wall:Lerp(C.Steel600, 0.45), Enum.Material.Metal)
			cityPart(m, "TankDome", Vector3.new(across, across * 0.45, across), cf * CFrame.new(x, tall, 0), wall:Lerp(C.Steel600, 0.6), Enum.Material.Metal, { Shape = Enum.PartType.Ball, Size = Vector3.new(across * 0.86, across * 0.86, across * 0.86) })
			for k = 1, 2 do
				cityRod(m, "TankBand", 0.9, across + 0.5, cf * CFrame.new(x, tall * k / 3, 0), if k == 2 then accent:Lerp(wall, 0.3) else C.Steel700, Enum.Material.Metal)
			end
			if i < 3 then
				cityPart(m, "Pipe", Vector3.new(21, 1.6, 1.6), cf * CFrame.new(x + 10.5, 16, -4), C.Copper, Enum.Material.Metal)
			end
		end
		cityPart(m, "Gantry", Vector3.new(60, 1, 3), cf * CFrame.new(0, 11, -11), C.Steel500, Enum.Material.DiamondPlate)
		cityGlow(m, Vector3.new(60, 0.4, 0.3), cf * CFrame.new(0, 11.8, -12.6), C.Warm)
	end,
	function(m, cf, _, accent, rng)
		local paints = { C.WeldRed, Color3.fromRGB(46, 96, 150), Color3.fromRGB(190, 140, 50), Color3.fromRGB(56, 116, 92), C.Steel500 }
		for col = 0, 3 do
			for level = 0, rng:NextInteger(1, 3) do
				cityPart(m, "Container", Vector3.new(13, 6.4, 7), cf * CFrame.new(-22 + col * 14.5, 3.2 + level * 6.5, rng:NextNumber(-3, 3)), paints[rng:NextInteger(1, #paints)]:Lerp(C.Steel800, 0.3), Enum.Material.Metal)
			end
		end
		for _, x in { -30, 30 } do
			for _, z in { -8, 8 } do
				cityPart(m, "CraneLeg", Vector3.new(2, 42, 2), cf * CFrame.new(x, 21, z), accent:Lerp(C.Steel700, 0.3), Enum.Material.Metal)
			end
			cityPart(m, "CraneTie", Vector3.new(1.6, 1.6, 16), cf * CFrame.new(x, 24, 0), accent:Lerp(C.Steel700, 0.3), Enum.Material.Metal)
		end
		cityPart(m, "CraneBeam", Vector3.new(74, 4, 6), cf * CFrame.new(0, 43, 0), accent:Lerp(C.Steel700, 0.2), Enum.Material.Metal)
		cityPart(m, "CraneCab", Vector3.new(7, 5, 7), cf * CFrame.new(9, 38.6, 0), C.Steel800, Enum.Material.Metal)
		cityGlow(m, Vector3.new(5.6, 2, 0.3), cf * CFrame.new(9, 39, -3.6), C.Warm)
		cityPart(m, "CraneCable", Vector3.new(0.5, 9, 0.5), cf * CFrame.new(-6, 36.6, 0), C.Rubber)
		cityPart(m, "Container", Vector3.new(13, 6.4, 7), cf * CFrame.new(-6, 29, 0), paints[2], Enum.Material.Metal)
	end,
	function(m, cf, wall, accent, rng)
		local w, h, d = 54, rng:NextNumber(30, 38), 30
		local top = block(m, cf, w, h, d, wall)
		-- The gear is its badge.
		local hub = cf * CFrame.new(-13, h * 0.58, -d / 2 - 0.6)
		local brass = accent:Lerp(C.Bronze, 0.5)
		cityRod(m, "Gear", 1.2, 15, hub * CFrame.Angles(math.rad(90), 0, 0), brass, Enum.Material.Metal)
		for i = 0, 3 do
			cityPart(m, "GearTeeth", Vector3.new(19, 3, 1.2), hub * CFrame.Angles(0, 0, math.rad(i * 45)), brass, Enum.Material.Metal)
		end
		cityRod(m, "GearHub", 1.6, 5.5, hub * CFrame.Angles(math.rad(90), 0, 0), C.Steel900, Enum.Material.Metal)
		for i = 0, 2 do
			cityGlow(m, Vector3.new(18, 2, 0.3), cf * CFrame.new(13, h * 0.3 + i * 7, -d / 2 - 0.1), C.Warm)
		end
		for i, x in { -16, 2, 16 } do
			cityPart(m, "RoofUnit", Vector3.new(9, 3 + i, 8), top * CFrame.new(x, 2 + i / 2, 5), C.Steel600, Enum.Material.Metal)
		end
	end,
}

-- The second row: stepped, twin, round, finned and slanted towers.
local TOWERS: { (m: Instance, cf: CFrame, wall: Color3, accent: Color3, rng: Random) -> () } = {
	function(m, cf, wall, accent, rng)
		local w, h, d = rng:NextNumber(46, 56), rng:NextNumber(96, 128), 34
		windows(m, cf, w, h * 0.5, d, rng, C.Warm, 9)
		local a = block(m, cf, w, h * 0.5, d, wall)
		windows(m, a, w * 0.72, h * 0.32, d * 0.72, rng, C.Warm, 9)
		local b = block(m, a, w * 0.72, h * 0.32, d * 0.72, wall:Lerp(C.Steel600, 0.15))
		local c = block(m, b, w * 0.44, h * 0.18, d * 0.44, wall:Lerp(C.Steel600, 0.3))
		cityGlow(m, Vector3.new(w * 0.44, 0.8, 0.3), b * CFrame.new(0, h * 0.16, -d * 0.22 - 0.8), accent, 0.2)
		beacon(m, c, 20)
	end,
	function(m, cf, wall, accent, rng)
		local h = rng:NextNumber(92, 116)
		for side = -1, 1, 2 do
			local tall = if side < 0 then h else h * 0.82
			local foot = cf * CFrame.new(side * 16.5, 0, 0)
			windows(m, foot, 20, tall, 26, rng, if side < 0 then C.Warm else C.Blue, 10)
			beacon(m, block(m, foot, 20, tall, 26, wall), 9)
		end
		cityPart(m, "SkyBridge", Vector3.new(14, 6, 12), cf * CFrame.new(0, h * 0.56, 0), C.Steel600, Enum.Material.Metal)
		cityGlow(m, Vector3.new(13, 2.4, 0.3), cf * CFrame.new(0, h * 0.56, -6.1), accent, 0.3)
	end,
	function(m, cf, wall, accent, rng)
		local h, across = rng:NextNumber(84, 112), rng:NextNumber(34, 40)
		cityRod(m, "RoundTower", h, across, cf * CFrame.new(0, h / 2, 0), wall, Enum.Material.Concrete)
		for y = 14, h - 12, 13 do
			cityRod(m, "Light", 1.6, across + 0.4, cf * CFrame.new(0, y, 0), dim(if y > h - 26 then accent else C.Warm, 0.4), Enum.Material.Neon).Transparency = 0.45
		end
		cityRod(m, "Crown", 5, across + 6, cf * CFrame.new(0, h + 1, 0), C.Steel600, Enum.Material.Metal)
		cityPart(m, "Dome", Vector3.one * across * 0.8, cf * CFrame.new(0, h + 2, 0), C.Steel500, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
		beacon(m, cf * CFrame.new(0, h + across * 0.4, 0), 12)
	end,
	function(m, cf, wall, accent, rng)
		local w, h, d = rng:NextNumber(42, 52), rng:NextNumber(100, 134), 30
		local top = block(m, cf, w, h, d, wall)
		for i = 0, 4 do
			local x = (i / 4 - 0.5) * w
			cityPart(m, "Fin", Vector3.new(1.8, h + 7, 3), cf * CFrame.new(x, (h + 7) / 2, -d / 2 - 1), wall:Lerp(C.Steel500, 0.5), Enum.Material.Metal)
			if i < 4 then
				local tall = h * rng:NextNumber(0.35, 0.8)
				cityGlow(m, Vector3.new(1.4, tall, 0.3), cf * CFrame.new(x + w / 8, h - 6 - tall / 2, -d / 2 - 0.1), if i % 2 == 0 then C.Warm else accent, 0.5)
			end
		end
		cityPart(m, "RoofUnit", Vector3.new(w * 0.4, 7, d * 0.5), top * CFrame.new(0, 3.5, 3), C.Steel600, Enum.Material.Metal)
	end,
	function(m, cf, wall, accent, rng)
		local w, h, d = rng:NextNumber(40, 50), rng:NextNumber(80, 104), 32
		windows(m, cf, w, h, d, rng, C.Warm, 9.5)
		block(m, cf, w, h, d, wall, false)
		cityPart(m, "SlantRoof", Vector3.new(d, w * 0.5, w), cf * CFrame.new(0, h + w * 0.25, 0) * CFrame.Angles(0, math.rad(90), 0), wall:Lerp(C.Steel600, 0.35), Enum.Material.Metal, { Class = "WedgePart" })
		cityGlow(m, Vector3.new(w * 1.12, 0.9, 0.4), cf * CFrame.new(0, h + w * 0.25, -d / 2 - 0.2) * CFrame.Angles(0, 0, math.atan(0.5)), accent, 0.2)
	end,
}

local SIGNS = { { "IRON CITY", C.Orange }, { "VOLT WORKS", C.Blue }, { "ROBO GYM", C.Red }, { "BOLT & SONS", C.Gold }, { "TITAN YARD", C.Cyan }, { "GEAR ROW", C.Green } }

local function buildBackdrop(world: Instance)
	local m = folder(world, "Backdrop")
	table.clear(roofs)
	local rng = Random.new(11)
	local accents = { C.Blue, C.Orange, C.Purple, C.Cyan, C.Red, C.Gold }
	local function foot(angle: number, r: number): CFrame
		return CFrame.lookAt(hubPoint(angle, r, CITY_GROUND), Vector3.new(0, CITY_GROUND, 0))
	end
	cityRod(m, "CityGround", 1, 920, CFrame.new(0, CITY_GROUND - 0.5, 0), Color3.fromRGB(34, 40, 60), Enum.Material.Asphalt)

	for i = 0, 17 do
		local wall = WALLS[i * 5 % #WALLS + 1]
		WORKS[i % #WORKS + 1](m, foot(i * 20 + 10, 224 + rng:NextNumber(0, 8)), wall, accents[i % #accents + 1], rng)
	end
	local n = 0
	for i = 0, 23 do
		local angle = i * 15 + 7.5
		if math.abs(angle - 270) < 20 then
			continue -- the giant's place
		end
		n += 1
		local cf = foot(angle, 284 + rng:NextNumber(0, 16))
		TOWERS[n % #TOWERS + 1](m, cf, WALLS[n % #WALLS + 1], accents[n * 2 % #accents + 1], rng)
	end
	for i = 0, 35 do
		local w, h, d = rng:NextNumber(48, 66), rng:NextNumber(110, 205), 40
		local cf = foot(i * 10 + rng:NextNumber(-1.5, 1.5), 384 + rng:NextNumber(0, 24))
		local wall = WALLS[rng:NextInteger(1, #WALLS)]:Lerp(HAZE, 0.32)
		local top = block(m, cf, w, h, d, wall)
		if i % 3 == 0 then
			beacon(m, block(m, top, w * 0.5, h * 0.14, d * 0.6, wall), 16)
		end
		for _ = 1, 4 do
			cityGlow(m, Vector3.new(w * rng:NextNumber(0.3, 0.8), 2, 0.3), cf * CFrame.new(0, h * rng:NextNumber(0.4, 0.94), -d / 2 - 0.2), C.Warm, 0.7)
		end
	end
	-- Named roofs, spread round the front row.
	for i, s in SIGNS do
		local cf = foot((i - 1) * 60 + 5, 236)
		citySign(m, cf * CFrame.new(0, 54, 0), 46, 10, s[1] :: any, s[2] :: any)
	end

	-- The giant under construction behind the tree, seen from the spawn: a boxer as tall as a tower, between two cranes.
	local yard = foot(270, 286)
	local giant = robot(m, yard, C.WeldRed, 13)
	giant.Name = "Titan"
	for _, p in giant:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow, p.CanQuery, p.CanTouch = false, false, false
			if p.Material == Enum.Material.SmoothPlastic then -- its gloves
				(p :: Part).Shape = Enum.PartType.Ball
				p.Size *= 1.4
				p.Material = Enum.Material.Leather
			elseif p.Material == Enum.Material.Neon then
				p.Color = dim(C.Cyan, GLOW)
			else
				p.Color = p.Color:Lerp(C.Steel500, 0.7) -- bare steel, so it stands out from the city
			end
		end
	end
	for side = -1, 1, 2 do
		local tall = if side < 0 then 138 else 122
		local mast = yard * CFrame.new(side * 64, 0, 4)
		cityPart(m, "TowerCrane", Vector3.new(4, tall, 4), mast * CFrame.new(0, tall / 2, 0), C.Gold:Lerp(C.Steel800, 0.35), Enum.Material.DiamondPlate)
		cityPart(m, "CraneJib", Vector3.new(78, 3, 3), mast * CFrame.new(-side * 20, tall + 1, 0), C.Gold:Lerp(C.Steel800, 0.35), Enum.Material.DiamondPlate)
		cityPart(m, "CraneWeight", Vector3.new(9, 8, 6), mast * CFrame.new(side * 15, tall - 3, 0), C.Steel700, Enum.Material.Concrete)
		cityPart(m, "CraneCable", Vector3.new(0.5, 24, 0.5), mast * CFrame.new(-side * 48, tall - 12, 0), C.Rubber)
		beacon(m, mast * CFrame.new(0, tall + 2, 0), 9)
		-- Work platforms along the giant's sides.
		for k = 1, 3 do
			cityPart(m, "Scaffold", Vector3.new(16, 1, 16), yard * CFrame.new(side * 56, k * 27, 0), C.Steel500, Enum.Material.DiamondPlate)
			cityGlow(m, Vector3.new(16, 0.5, 0.3), yard * CFrame.new(side * 56, k * 27 + 0.8, -8.1), C.Warm, 0.3)
		end
	end

	-- The elevated railway just outside the fence. World/SkyTrain drives the train round it.
	local segments = 48
	local long = 2 * math.pi * TRAIN_RADIUS / segments + 0.3
	for i = 0, segments - 1 do
		local cf = CFrame.lookAt(hubPoint(i * 360 / segments, TRAIN_RADIUS, TRAIN_HEIGHT), Vector3.new(0, TRAIN_HEIGHT, 0))
		cityPart(m, "Rail", Vector3.new(long, 1.8, 2.6), cf, C.Steel600, Enum.Material.Metal)
		if i % 3 == 0 then
			cityPart(m, "RailPost", Vector3.new(2.6, TRAIN_HEIGHT, 3.4), cf * CFrame.new(0, -TRAIN_HEIGHT / 2 - 0.9, 0), C.Steel700, Enum.Material.Concrete)
			cityGlow(m, Vector3.new(2.7, 0.5, 3.5), cf * CFrame.new(0, -3, 0), C.Blue, 0.3)
		end
	end
	local train = model(m, "SkyTrain")
	train.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- it is always somewhere in sight
	CollectionService:AddTag(train, "SkyTrain")
	for car = 0, 4 do
		local cf = CFrame.lookAt(hubPoint(60 + car * 5.6, TRAIN_RADIUS, TRAIN_HEIGHT + 4.4), Vector3.new(0, TRAIN_HEIGHT + 4.4, 0))
		cityPart(train, "Car", Vector3.new(17, 5.6, 5), cf, C.White:Lerp(C.Steel500, 0.35), Enum.Material.Metal)
		cityPart(train, "CarRoof", Vector3.new(16, 0.8, 4), cf * CFrame.new(0, 3.1, 0), C.Steel700, Enum.Material.Metal)
		cityPart(train, "Stripe", Vector3.new(17.1, 0.9, 5.1), cf * CFrame.new(0, -1.7, 0), C.Orange, Enum.Material.SmoothPlastic)
		cityPart(train, "Bogie", Vector3.new(11, 1.2, 3.2), cf * CFrame.new(0, -3.2, 0), C.Steel900, Enum.Material.Metal)
		cityGlow(train, Vector3.new(15, 1.7, 5.1), cf * CFrame.new(0, 0.7, 0), C.Warm, 0.2)
	end
end

----------------------------------------------------------------------
-- Welding stations
----------------------------------------------------------------------

-- The places the stations go: invisible, flat parts. Services/WeldStations puts a station there when a
-- player joins and removes it when they leave.
local function buildWeldSlots(world: Instance)
	local f = folder(world, "WeldSlots")
	for slot = 1, #WELD_ANGLES do
		local p = part(f, { Name = "Slot" .. slot, Size = Vector3.new(9, 0.1, 9), CFrame = weldFrame(slot), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
		p:SetAttribute("WeldSlot", slot)
	end
end

local function cylinder(parent: Instance, name: string, cf: CFrame, height: number, across: number, color: Color3, props: { [string]: any }?): BasePart
	local p = part(parent, { Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, across, across), CFrame = cf * CFrame.Angles(0, 0, math.rad(90)), Color = color })
	for k, v in props or {} do
		(p :: any)[k] = v
	end
	return p
end

-- A hose or cable through the given points (local to `cf`).
local function hose(parent: Instance, cf: CFrame, points: { Vector3 }, across: number, color: Color3)
	for i = 2, #points do
		local a, b = cf * points[i - 1], cf * points[i]
		part(parent, { Name = "Hose", Size = Vector3.new(across, across, (b - a).Magnitude + across * 0.6), CFrame = CFrame.lookAt((a + b) / 2, b), Color = color, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end
end

-- The robot helper of the better stations: a small arm that leans over the work (World/WeldFx sways it).
local function helperArm(parent: Instance, cf: CFrame, side: number, accent: Color3)
	local arm = model(parent, "HelperArm")
	local base = cylinder(arm, "Turntable", cf * CFrame.new(0, 0.25, 0), 0.5, 1.2, C.Iron)
	part(arm, { Name = "Lower", Size = Vector3.new(0.45, 1.9, 0.45), CFrame = cf * CFrame.new(0, 1.35, 0) * CFrame.Angles(0, 0, math.rad(12 * side)), Color = accent, CanCollide = false })
	cylinder(arm, "Elbow", cf * CFrame.new(-0.2 * side, 2.3, 0) * CFrame.Angles(math.rad(90), 0, 0), 0.6, 0.6, C.Iron, { CanCollide = false })
	part(arm, { Name = "Upper", Size = Vector3.new(0.35, 1.7, 0.35), CFrame = cf * CFrame.new(-0.75 * side, 2.45, 0) * CFrame.Angles(0, 0, math.rad(72 * side)), Color = accent, CanCollide = false })
	part(arm, { Name = "Tip", Size = Vector3.new(0.18, 0.7, 0.18), CFrame = cf * CFrame.new(-1.5 * side, 2.35, 0), Color = C.Copper, CanCollide = false })
	arm.PrimaryPart = base
	arm.WorldPivot = cf
end

-- One of the four looks (Config.Weld.tier), built round the origin: -Z faces the hub's middle, the player
-- stands on the mat in front of the bench (about z = -0.8) and looks at the work (+Z).
local function weldStation(parent: Instance, tier: number): Model
	local m = model(parent, "WeldStation_" .. tier)
	local metal = if tier >= 3 then C.Steel500 else C.Steel700
	local trim = if tier == 4 then C.Gold elseif tier == 3 then C.Blue elseif tier == 2 then C.WeldRed else C.Steel500
	local base = part(m, { Name = "Base", Size = Vector3.new(9, 0.3, 9), CFrame = CFrame.new(0, 0.15, 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	m.PrimaryPart = base
	for i = -4, 4 do -- hazard stripes along the front edge
		part(m, { Name = "Stripe", Size = Vector3.new(0.5, 0.04, 0.45), CFrame = CFrame.new(i * 0.95, 0.32, -4.2) * CFrame.Angles(0, math.rad(35), 0), Color = if i % 2 == 0 then C.Gold else C.Rubber, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false })
	end
	part(m, { Name = "Mat", Size = Vector3.new(5, 0.08, 3.6), CFrame = CFrame.new(0, 0.34, -1.5), Color = C.Rubber, Material = Enum.Material.Rubber, CanCollide = false, CastShadow = false })

	-- Bench: thick steel top, lower shelf, four legs, a trim that shows the tier.
	part(m, { Name = "BenchTop", Size = Vector3.new(5.6, 0.3, 2.5), CFrame = CFrame.new(0, 2.75, 2), Color = metal, Material = Enum.Material.CorrodedMetal })
	part(m, { Name = "BenchTrim", Size = Vector3.new(5.7, 0.18, 0.12), CFrame = CFrame.new(0, 2.75, 0.72), Color = trim, CanCollide = false })
	part(m, { Name = "Shelf", Size = Vector3.new(5, 0.15, 2), CFrame = CFrame.new(0, 1, 2), Color = C.Iron })
	for _, x in { -2.5, 2.5 } do
		for _, z in { 1, 3 } do
			part(m, { Name = "Leg", Size = Vector3.new(0.3, 2.4, 0.3), CFrame = CFrame.new(x, 1.45, z), Color = C.Iron })
		end
	end
	-- Scrap plates on the shelf.
	for i, x in { -1.7, -0.4, 1.1 } do
		part(m, { Name = "Plate", Size = Vector3.new(1.1, 0.25, 1.3), CFrame = CFrame.new(x, 1.2 + (i % 2) * 0.12, 2) * CFrame.Angles(0, math.rad(17 * i), math.rad(3)), Color = if i == 2 then C.Rust else C.Steel500, Material = Enum.Material.CorrodedMetal, CanCollide = false })
	end

	-- The work: a robot chest plate with a seam, held by two clamps.
	local work = part(m, { Name = "Work", Size = Vector3.new(2, 0.4, 1.4), CFrame = CFrame.new(0, 3.1, 1.75), Color = C.Iron, Material = Enum.Material.Metal })
	part(m, { Name = "WorkRib", Size = Vector3.new(1.4, 0.3, 0.5), CFrame = CFrame.new(0, 3.42, 2.05), Color = C.Steel500, CanCollide = false })
	cylinder(m, "WorkCore", CFrame.new(-0.55, 3.38, 1.55), 0.2, 0.55, C.Copper, { CanCollide = false })
	for _, x in { -1.25, 1.25 } do
		part(m, { Name = "Clamp", Size = Vector3.new(0.25, 0.75, 0.35), CFrame = CFrame.new(x, 3.2, 2), Color = C.WeldRed, CanCollide = false })
	end
	local function point(name: string, x: number, y: number, z: number)
		local a = Instance.new("Attachment")
		a.Name = name
		a.Position = Vector3.new(x, y, z) - work.Position
		a.Parent = work
		return a
	end
	point("WeldPoint", 0.15, 3.36, 1.35)
	-- The welder faces +Z, so their right is -X. GripR's Y runs up along the forearm.
	point("GripR", -0.6, 4.05, 0.72)
	point("GripL", 0.95, 3.5, 1.15)
	local grip = work:FindFirstChild("GripR") :: Attachment
	local along = Vector3.new(-0.25, 0.45, -0.85).Unit
	local side = (-Vector3.xAxis - along * along:Dot(-Vector3.xAxis)).Unit
	grip.CFrame = CFrame.fromMatrix(grip.Position, side, along)

	-- Behind the bench: a red welding curtain on a low frame, so sparks (and the arc) stay off the neighbours.
	for _, x in { -4, 4 } do
		part(m, { Name = "CurtainPost", Size = Vector3.new(0.25, 6, 0.25), CFrame = CFrame.new(x, 3.2, 4.1), Color = C.Iron })
	end
	part(m, { Name = "CurtainRail", Size = Vector3.new(8.25, 0.25, 0.25), CFrame = CFrame.new(0, 6.2, 4.1), Color = C.Iron })
	for i = 0, 6 do
		part(m, { Name = "Curtain", Size = Vector3.new(1.12, 4.7, 0.08), CFrame = CFrame.new(-3.4 + i * 1.133, 3.75, 4.1 + (if i % 2 == 0 then 0.06 else -0.06)) * CFrame.Angles(0, math.rad(if i % 2 == 0 then 7 else -7), 0), Color = C.WeldRed, Material = Enum.Material.SmoothPlastic, Transparency = 0.3, CastShadow = false })
	end

	-- Gas bottles on the left, chained to the post, with a hose to the bench.
	for i = 1, if tier >= 2 then 2 else 1 do
		local x, z = -3.75, 3.2 - (i - 1) * 1.25
		cylinder(m, "GasBottle", CFrame.new(x, 1.9, z), 3.2, 1, if i == 1 then Color3.fromRGB(70, 92, 84) else C.WeldRed)
		cylinder(m, "BottleNeck", CFrame.new(x, 3.65, z), 0.35, 0.6, C.Steel500, { CanCollide = false })
		cylinder(m, "Valve", CFrame.new(x, 3.95, z), 0.3, 0.3, C.Copper, { CanCollide = false })
	end
	hose(m, CFrame.identity, { Vector3.new(-3.75, 3.95, 3.2), Vector3.new(-3.2, 4.1, 3.2), Vector3.new(-2.7, 3.5, 2.9), Vector3.new(-2.1, 3, 2.8), Vector3.new(-1.3, 2.98, 2.7) }, 0.14, C.Rubber)

	-- The welder machine on the right: a box on feet with dials and a small display.
	local machine = part(m, { Name = "Machine", Size = Vector3.new(1.4, 1.9, 2), CFrame = CFrame.new(3.7, 1.35, 2.6), Color = C.WeldRed, Material = Enum.Material.Metal })
	part(m, { Name = "MachinePanel", Size = Vector3.new(1.2, 1.2, 0.08), CFrame = CFrame.new(3.7, 1.55, 1.57), Color = C.Iron, CanCollide = false })
	for i, x in { 3.4, 4 } do
		cylinder(m, "Dial", CFrame.new(x, 1.3, 1.5) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90)), 0.12, 0.3, if i == 1 then C.Steel500 else C.Copper, { CanCollide = false })
	end
	neon(m, Vector3.new(0.8, 0.25, 0.05), CFrame.new(3.7, 1.85, 1.51), C.Cyan, false, 0.6)
	part(m, { Name = "Handle", Size = Vector3.new(1, 0.12, 0.12), CFrame = CFrame.new(3.7, 2.5, 2.6), Color = C.Steel500, CanCollide = false })
	hose(m, CFrame.identity, { Vector3.new(3.7, 1, 1.6), Vector3.new(3.1, 0.5, 1.1), Vector3.new(2.4, 1.6, 0.9), Vector3.new(1.9, 2.95, 1.1), Vector3.new(1.1, 3.1, 1.2) }, 0.14, C.Rubber)

	-- A bin of finished scrap at the front right.
	for _, wall in { { 0, -0.55, 1.4, 0.1 }, { 0, 0.55, 1.4, 0.1 }, { -0.65, 0, 0.1, 1.1 }, { 0.65, 0, 0.1, 1.1 } } do
		part(m, { Name = "Bin", Size = Vector3.new(wall[3], 1.1, wall[4]), CFrame = CFrame.new(3.75 + wall[1], 0.85, -2.6 + wall[2]), Color = C.Steel500, Material = Enum.Material.DiamondPlate })
	end
	for i = 1, 2 + tier do
		part(m, { Name = "Scrap", Size = Vector3.new(0.55, 0.22, 0.4), CFrame = CFrame.new(3.75 + ((i * 7) % 5 - 2) * 0.17, 0.75 + i * 0.12, -2.6 + ((i * 3) % 5 - 2) * 0.13) * CFrame.Angles(math.rad(i * 31), math.rad(i * 67), 0), Color = if i % 3 == 0 then C.Copper elseif i % 2 == 0 then C.Rust else C.Steel500, Material = Enum.Material.CorrodedMetal, CanCollide = false })
	end

	-- The upgrade panel at the front left: a post with a tilted screen.
	part(m, { Name = "PanelPost", Size = Vector3.new(0.3, 2.6, 0.3), CFrame = CFrame.new(-3.8, 1.6, -2.7), Color = C.Iron })
	local panel = part(m, { Name = "UpgradePanel", Size = Vector3.new(1.3, 0.9, 0.15), CFrame = CFrame.new(-3.8, 3.05, -2.75) * CFrame.Angles(math.rad(25), 0, 0), Color = C.Steel900 })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.4
	gui.Parent = panel
	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Font = Enum.Font.GothamBlack
	arrow.TextScaled = true
	arrow.Text = "UPGRADE"
	arrow.TextColor3 = C.Green
	arrow.Parent = gui
	prompt(panel, "Upgrade", "Welding Station", "Station", 7)

	if tier >= 2 then -- a lamp and a fume extractor over the bench
		part(m, { Name = "ExtractorPost", Size = Vector3.new(0.3, 7.4, 0.3), CFrame = CFrame.new(2.4, 3.9, 3.7), Color = C.Iron })
		part(m, { Name = "ExtractorArm", Size = Vector3.new(0.4, 0.4, 2), CFrame = CFrame.new(2.4, 7.4, 2.8), Color = C.Steel500, CanCollide = false })
		part(m, { Name = "ExtractorArm", Size = Vector3.new(2, 0.4, 0.4), CFrame = CFrame.new(1.4, 7.4, 1.9), Color = C.Steel500, CanCollide = false })
		cylinder(m, "ExtractorHood", CFrame.new(0.3, 7, 1.9), 0.8, 1.6, C.Steel500, { CanCollide = false })
		local lamp = part(m, { Name = "Lamp", Size = Vector3.new(1.2, 0.12, 0.35), CFrame = CFrame.new(0.3, 6.56, 1.9), Color = dim(C.Warm, 0.8), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
		local l = Instance.new("SpotLight")
		l.Face = Enum.NormalId.Bottom
		l.Angle = 80
		l.Range = 10
		l.Brightness = 0.7
		l.Color = C.Warm
		l.Shadows = false
		l.Parent = lamp
	end
	if tier >= 3 then
		helperArm(m, CFrame.new(2.1, 2.9, 2.6), 1, trim)
		part(m, { Name = "ToolBoard", Size = Vector3.new(3.4, 1.4, 0.1), CFrame = CFrame.new(-1.4, 5.1, 3.85), Color = C.Steel900, CanCollide = false })
		for i, x in { -2.6, -1.9, -1.2, -0.5 } do
			part(m, { Name = "Tool", Size = Vector3.new(0.18, 0.7 + (i % 2) * 0.25, 0.1), CFrame = CFrame.new(x, 5.1, 3.76) * CFrame.Angles(0, 0, math.rad(4 * i)), Color = if i % 2 == 0 then C.Copper else C.Steel500, CanCollide = false })
		end
	end
	if tier >= 4 then
		helperArm(m, CFrame.new(-2.1, 2.9, 2.6), -1, trim)
		for _, x in { -4, 4 } do
			part(m, { Name = "GoldCap", Size = Vector3.new(0.5, 0.35, 0.5), CFrame = CFrame.new(x, 6.45, 4.1), Color = C.Gold, CanCollide = false })
		end
		part(m, { Name = "GoldEdge", Size = Vector3.new(9.1, 0.12, 0.12), CFrame = CFrame.new(0, 0.3, 4.5), Color = C.Gold, CanCollide = false })
	end
	-- The tier trim along the sides of the base.
	for _, x in { -4.5, 4.5 } do
		part(m, { Name = "BaseTrim", Size = Vector3.new(0.12, 0.2, 9), CFrame = CFrame.new(x, 0.2, 0), Color = trim, CanCollide = false, CastShadow = false })
	end
	machine.Locked = false
	m.WorldPivot = CFrame.new()
	return m
end

-- What a welding player wears: a hood with a dark glass visor, red neck leather and an air hose, and a torch.
-- Both are built round the body part they are fixed to (the head's centre, the right hand).
local function welderGear(parent: Instance)
	local gear = folder(parent, "WelderGear")
	local helmet = model(gear, "Helmet")
	local function h(name: string, size: Vector3, cf: CFrame, color: Color3, props: { [string]: any }?): BasePart
		local p = part(helmet, { Name = name, Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic, CanCollide = false })
		for k, v in props or {} do
			(p :: any)[k] = v
		end
		return p
	end
	local shell = h("Shell", Vector3.new(1.5, 1.05, 1.55), CFrame.new(0, 0.3, 0.02), C.Iron)
	helmet.PrimaryPart = shell
	h("Crown", Vector3.new(1.25, 0.3, 1.3), CFrame.new(0, 0.92, 0.02), C.Iron)
	h("CrownRidge", Vector3.new(0.3, 0.12, 1.35), CFrame.new(0, 1.1, 0.02), C.Steel700)
	h("Face", Vector3.new(1.35, 1.25, 0.3), CFrame.new(0, 0, -0.72) * CFrame.Angles(math.rad(-6), 0, 0), C.Iron)
	h("Chin", Vector3.new(1, 0.4, 0.45), CFrame.new(0, -0.62, -0.6) * CFrame.Angles(math.rad(-28), 0, 0), C.Iron)
	for _, x in { -0.68, 0.68 } do
		h("Cheek", Vector3.new(0.2, 1, 0.7), CFrame.new(x, -0.1, -0.42) * CFrame.Angles(0, math.rad(x * 14), 0), C.Iron)
		cylinder(helmet, "Knob", CFrame.new(x * 1.15, 0.35, 0.05), 0.16, 0.34, C.Steel500, { CanCollide = false })
	end
	-- Visor: a frame round a glossy, nearly black glass with a faint blue reflection.
	h("VisorFrame", Vector3.new(1.16, 0.66, 0.1), CFrame.new(0, 0.14, -0.89) * CFrame.Angles(math.rad(-6), 0, 0), C.Rubber)
	h("Visor", Vector3.new(1, 0.5, 0.1), CFrame.new(0, 0.14, -0.93) * CFrame.Angles(math.rad(-6), 0, 0), Color3.fromRGB(20, 30, 44), { Material = Enum.Material.Glass, Reflectance = 0.35 })
	-- Red leather over the neck, and the ribbed air hose over the right shoulder.
	h("NeckGuard", Vector3.new(1.35, 0.85, 0.16), CFrame.new(0, -0.4, 0.74) * CFrame.Angles(math.rad(14), 0, 0), C.WeldRed, { Material = Enum.Material.Leather })
	for i = 0, 6 do
		local a = math.rad(i * 17)
		h("AirHose", Vector3.new(0.3, 0.16, 0.3), CFrame.new(0.45 + math.sin(a) * 0.35, 0.05 - i * 0.2, 0.86 + math.sin(a) * 0.12) * CFrame.Angles(math.rad(8), 0, math.rad(-i * 5)), if i % 2 == 0 then C.Rubber else C.Iron)
	end
	helmet.WorldPivot = CFrame.new()

	local torch = model(gear, "Torch")
	local handle = part(torch, { Name = "Handle", Size = Vector3.new(0.22, 0.22, 1), CFrame = CFrame.new(0, 0, -0.15), Color = C.Rubber, Material = Enum.Material.SmoothPlastic, CanCollide = false })
	torch.PrimaryPart = handle
	part(torch, { Name = "Collar", Size = Vector3.new(0.28, 0.28, 0.2), CFrame = CFrame.new(0, 0, -0.62), Color = C.WeldRed, CanCollide = false })
	part(torch, { Name = "Neck", Size = Vector3.new(0.14, 0.14, 0.45), CFrame = CFrame.new(0, -0.08, -0.85) * CFrame.Angles(math.rad(-30), 0, 0), Color = C.Copper, CanCollide = false })
	part(torch, { Name = "Nozzle", Size = Vector3.new(0.2, 0.2, 0.28), CFrame = CFrame.new(0, -0.25, -1.08) * CFrame.Angles(math.rad(-45), 0, 0), Color = C.Copper, CanCollide = false })
	torch.WorldPivot = CFrame.new()
end

-- The four station looks and the welder's gear, for ServerStorage.IRONCLASH_WeldStations.
function WorldBuilder.BuildWeldLibrary(lib: Instance)
	for tier = 1, 4 do
		weldStation(lib, tier)
	end
	welderGear(lib)
end

----------------------------------------------------------------------
-- Seasonal decoration sets (stored in ServerStorage, swapped in by DecorationService)
----------------------------------------------------------------------

-- A conifer built from drooping branches in tiers, darker inside and lighter at the tips, with snow lying
-- on most of them. About 22 * scale * tall studs high; the lowest branches reach 8.4 * scale out.
type TreeStyle = { Tiers: number, Branches: number, Tall: number?, Decorated: boolean? }

local function pineTree(parent: Instance, pos: Vector3, scale: number, name: string?, style: TreeStyle?)
	local m = model(parent, name or "Tree")
	local s = scale
	local st: TreeStyle = style or { Tiers = 5, Branches = 7 }
	local tall = st.Tall or 1
	local rng = Random.new(math.floor(pos.X * 13 + pos.Z * 7 + 1000))
	local top = 20.5 * s * tall
	cylinder(m, "Trunk", CFrame.new(pos + Vector3.new(0, top * 0.45, 0)), top * 0.9, 1.3 * s, C.Bark, { Material = Enum.Material.Wood })
	cylinder(m, "TrunkFoot", CFrame.new(pos + Vector3.new(0, 0.6 * s, 0)), 1.2 * s, 2 * s, C.Bark, { Material = Enum.Material.Wood })
	local baubles = { C.WeldRed, C.Gold, Color3.fromRGB(70, 110, 190), Color3.fromRGB(205, 210, 220) }
	for i = 0, st.Tiers - 1 do
		local u = i / (st.Tiers - 1)
		local y = (3.4 + u * 16) * s * tall
		local reach = (6.2 * (1 - u) + 1.2) * s
		local count = math.max(5, st.Branches - math.floor(u * 5))
		cylinder(m, "Heart", CFrame.new(pos + Vector3.new(0, y, 0)), 3.2 * s * tall, reach * 0.75, dim(C.Pine, 0.55), { Material = Enum.Material.LeafyGrass, CanCollide = false })
		for k = 0, count - 1 do
			local a = (k + (i % 2) * 0.5) / count * math.pi * 2 + rng:NextNumber(-0.09, 0.09)
			local long = reach * rng:NextNumber(0.9, 1.06)
			local droop = math.rad(rng:NextNumber(17, 27))
			local wide = math.max(long * 0.5, 0.9 * s)
			local stem = CFrame.new(pos + Vector3.new(0, y + rng:NextNumber(-0.35, 0.35) * s, 0)) * CFrame.Angles(0, a, 0) * CFrame.Angles(-droop, 0, 0)
			local green = dim(C.Pine, rng:NextNumber(0.72, 0.95))
			part(m, { Name = "Bough", Size = Vector3.new(wide, 0.55 * s, long * 0.72), CFrame = stem * CFrame.new(0, 0, -long * 0.38), Color = green, Material = Enum.Material.LeafyGrass, CanCollide = false })
			local tip = stem * CFrame.new(0, 0, -long * 0.7) * CFrame.Angles(math.rad(-9), 0, 0)
			part(m, { Name = "Tip", Size = Vector3.new(wide * 0.55, 0.38 * s, long * 0.4), CFrame = tip * CFrame.new(0, 0, -long * 0.14), Color = green:Lerp(C.Green, 0.12), Material = Enum.Material.LeafyGrass, CanCollide = false, CastShadow = false })
			if rng:NextNumber() < 0.62 then
				mound(m, stem * CFrame.new(rng:NextNumber(-0.1, 0.1) * wide, 0.3 * s, -long * rng:NextNumber(0.45, 0.62)), Vector3.new(wide * 0.8, 0.5 * s, long * 0.55), nil, "SnowOnBough")
			end
			if st.Decorated then
				local hang = tip * Vector3.new(0, 0, -long * 0.3)
				if (k + i) % 3 == 0 then
					part(m, { Name = "Bauble", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1) * 0.85 * s, CFrame = CFrame.new(hang - Vector3.new(0, 0.55 * s, 0)), Color = baubles[(k + i) // 3 % #baubles + 1], Material = Enum.Material.Metal, Reflectance = 0.12, CanCollide = false, CastShadow = false })
				else
					part(m, { Name = "FairyLight", Shape = Enum.PartType.Ball, Size = Vector3.new(0.34, 0.34, 0.34) * s, CFrame = CFrame.new(hang + Vector3.new(0, 0.1 * s, 0)), Color = dim(C.Warm, 0.85), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
				end
			end
		end
	end
	local peak = pos + Vector3.new(0, top, 0)
	cylinder(m, "Peak", CFrame.new(peak), 2.4 * s, 0.7 * s, C.Pine, { Material = Enum.Material.LeafyGrass, CanCollide = false })
	if st.Decorated then
		-- A five-pointed star: five slim diamonds round a small heart.
		local centre = CFrame.new(peak + Vector3.new(0, 2.4 * s, 0))
		for k = 0, 4 do
			part(m, { Name = "Star", Size = Vector3.new(0.75, 0.75, 0.35) * s, CFrame = centre * CFrame.Angles(0, 0, math.rad(k * 72)) * CFrame.new(0, 0.75 * s, 0) * CFrame.Angles(0, 0, math.rad(45)), Color = dim(C.Gold, 0.9), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
		end
		local heart = part(m, { Name = "Star", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1) * s, CFrame = centre, Color = dim(C.Gold, 0.9), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
		local l = Instance.new("PointLight") -- not tagged WeatherAccent: the star stays gold whatever the weather
		l.Color = C.Gold
		l.Range = 16 * s
		l.Brightness = 0.7
		l.Shadows = false
		l.Parent = heart
	end
	m.WorldPivot = CFrame.new(pos) -- upright, so its box is as small as the tree
	return m
end

local function gift(parent: Instance, cf: CFrame, size: Vector3, color: Color3, ribbon: Color3)
	local m = model(parent, "Gift")
	part(m, { Name = "Box", Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic })
	part(m, { Name = "Lid", Size = Vector3.new(size.X + 0.16, 0.3, size.Z + 0.16), CFrame = cf * CFrame.new(0, size.Y / 2 - 0.12, 0), Color = dim(color, 0.85), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X + 0.2, size.Y + 0.08, size.Z * 0.16), CFrame = cf, Color = ribbon, Material = Enum.Material.Fabric, CanCollide = false })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X * 0.16, size.Y + 0.08, size.Z + 0.2), CFrame = cf, Color = ribbon, Material = Enum.Material.Fabric, CanCollide = false })
	for _, side in { -1, 1 } do -- the bow's two loops
		part(m, { Name = "Bow", Size = Vector3.new(0.7, 0.16, 0.4), CFrame = cf * CFrame.new(0.34 * side, size.Y / 2 + 0.2, 0) * CFrame.Angles(0, math.rad(18 * side), math.rad(28 * side)), Color = ribbon, Material = Enum.Material.Fabric, CanCollide = false })
	end
	m.WorldPivot = cf
	return m
end

-- A snowman in robot style: three rolled snowballs with clumps, coal buttons, a carrot, twig arms with
-- fingers, a wound scarf with loose ends, a welder's cap with goggles, and softly glowing eyes.
local function snowBot(parent: Instance, pos: Vector3, facing: Vector3, scarf: Color3)
	local m = model(parent, "SnowBot")
	local cf = CFrame.lookAt(pos, Vector3.new(facing.X, pos.Y, facing.Z))
	local function ball(name: string, across: number, at: Vector3, color: Color3, material: Enum.Material?)
		return part(m, { Name = name, Shape = Enum.PartType.Ball, Size = Vector3.new(across, across, across), CFrame = cf * CFrame.new(at), Color = color, Material = material or Enum.Material.Snow, CanCollide = across > 2 })
	end
	mound(m, cf * CFrame.new(0, 0.1, 0), Vector3.new(6.4, 1.5, 6), C.SnowShade)
	ball("Snow", 4.6, Vector3.new(0, 2.1, 0), C.Snow)
	ball("Snow", 3.5, Vector3.new(0.05, 5, -0.05), C.Snow)
	ball("Snow", 2.6, Vector3.new(0, 7.35, -0.05), C.Snow)
	-- Uneven clumps where the balls were pressed together.
	local rng = Random.new(5)
	for k = 0, 8 do
		local a = math.rad(k * 40)
		local low = k % 2 == 0
		local r = if low then 1.85 else 1.3
		mound(m, cf * CFrame.new(math.cos(a) * r, if low then 3.65 else 6.3, math.sin(a) * r) * CFrame.Angles(0, -a, 0), Vector3.new(rng:NextNumber(0.7, 1.1), rng:NextNumber(0.35, 0.6), rng:NextNumber(1, 1.5)), C.SnowShade)
	end
	for i, y in { 5.75, 5, 4.25 } do
		ball("Button", 0.34, Vector3.new(0.05, y, -1.62 - (if i == 2 then 0.16 else 0.02)), C.Rubber, Enum.Material.Slate)
	end
	-- Face.
	for _, x in { -0.45, 0.45 } do
		cylinder(m, "EyeSocket", cf * CFrame.new(x, 7.7, -1.2) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90)), 0.2, 0.52, C.Rubber, { CanCollide = false })
		part(m, { Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.3), CFrame = cf * CFrame.new(x, 7.7, -1.28), Color = dim(C.Cyan, 0.7), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	end
	for i = 0, 3 do -- the carrot gets thinner in steps
		cylinder(m, "Nose", cf * CFrame.new(0, 7.3 - i * 0.03, -1.35 - i * 0.3) * CFrame.Angles(math.rad(90), 0, 0), 0.34, 0.42 - i * 0.09, Color3.fromRGB(222, 118, 44), { Material = Enum.Material.SmoothPlastic, CanCollide = false })
	end
	for k = -2, 2 do
		ball("Mouth", 0.17, Vector3.new(k * 0.24, 6.78 + math.abs(k) * 0.07, -1.18 + math.abs(k) * 0.05), C.Rubber, Enum.Material.Slate)
	end
	-- Scarf: two wound rings and two hanging ends.
	for i, y in { 6.2, 6.45 } do
		cylinder(m, "Scarf", cf * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(i * 3 - 4), 0, math.rad(i * 4 - 6)), 0.34, 2.75 - i * 0.12, scarf, { Material = Enum.Material.Fabric, CanCollide = false })
	end
	for i, x in { 0.75, 1.15 } do
		part(m, { Name = "ScarfEnd", Size = Vector3.new(0.45, 1.7 - i * 0.25, 0.14), CFrame = cf * CFrame.new(x, 5.5 + i * 0.1, -1.45 + i * 0.12) * CFrame.Angles(math.rad(-6), 0, math.rad(6 * i)), Color = dim(scarf, 1 - i * 0.08), Material = Enum.Material.Fabric, CanCollide = false })
	end
	-- Cap with a peak and goggles pushed up.
	cylinder(m, "Cap", cf * CFrame.new(0, 8.65, 0) * CFrame.Angles(0, 0, math.rad(4)), 0.9, 2.1, C.Steel700, { Material = Enum.Material.Leather })
	cylinder(m, "CapBrim", cf * CFrame.new(0, 8.28, -0.1), 0.14, 2.6, C.Iron, { Material = Enum.Material.Leather })
	for _, x in { -0.38, 0.38 } do
		cylinder(m, "Goggle", cf * CFrame.new(x, 8.65, -1.05) * CFrame.Angles(math.rad(90), 0, 0), 0.24, 0.5, C.Iron, { CanCollide = false })
	end
	mound(m, cf * CFrame.new(0.2, 9.12, 0), Vector3.new(1.7, 0.4, 1.6))
	-- Twig arms with three fingers.
	for _, side in { -1, 1 } do
		local arm = cf * CFrame.new(1.5 * side, 5.5, -0.1) * CFrame.Angles(math.rad(-12), 0, math.rad((if side == 1 then 32 else 14) * side))
		part(m, { Name = "Arm", Size = Vector3.new(2.3, 0.2, 0.2), CFrame = arm * CFrame.new(1.05 * side, 0, 0), Color = C.Bark, Material = Enum.Material.Wood, CanCollide = false })
		for f = -1, 1 do
			part(m, { Name = "Twig", Size = Vector3.new(0.65, 0.12, 0.12), CFrame = arm * CFrame.new(2.35 * side, f * 0.17, 0) * CFrame.Angles(0, 0, math.rad(30 * f * side)), Color = C.Bark, Material = Enum.Material.Wood, CanCollide = false })
		end
	end
	m.WorldPivot = cf
end

-- Red and white striped candy cane, about 6 studs tall, hook toward local +X (`hookDir` 1) or -X.
local function candyCane(parent: Instance, cf: CFrame, hookDir: number)
	local m = model(parent, "CandyCane")
	for i = 0, 5 do
		part(m, { Name = "Stripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.6, 0.6), CFrame = cf * CFrame.new(0, 0.5 + i, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = if i % 2 == 0 then dim(C.Red, 0.8) else C.Snow, Material = Enum.Material.SmoothPlastic })
	end
	for i = 1, 7 do
		local r = math.rad(i * 28 - 14)
		part(m, {
			Name = "Hook",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.56, 0.6, 0.6),
			CFrame = cf * CFrame.new(hookDir * (0.95 - math.cos(r) * 0.95), 6 + math.sin(r) * 0.95, 0) * CFrame.Angles(0, 0, (math.rad(90) - r) * hookDir),
			Color = if i % 2 == 0 then C.Red else C.White,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	m.WorldPivot = cf
end

-- The giant tree near the middle, where players collect the daily reward (Person 4's DailyRewardService;
-- the prompt opens the Daily screen).
local function giantTree(parent: Instance)
	pineTree(parent, TREE_POS, 1.18, "GiantTree", { Tiers = 9, Branches = 13, Tall = 1.45, Decorated = true })
	-- The daily-gift stand in front of the tree, facing the centre.
	local standPos = TREE_POS + Vector3.new(0, 0, 16.8)
	local cf = CFrame.lookAt(standPos, Vector3.new(0, standPos.Y, 0))
	local stand = model(parent, "DailyGiftStand")
	local box = part(stand, { Name = "GiftBox", Size = Vector3.new(4, 3, 3), CFrame = cf * CFrame.new(0, 1.5, 0), Color = Color3.fromRGB(170, 40, 48), Material = Enum.Material.SmoothPlastic })
	part(stand, { Name = "Lid", Size = Vector3.new(4.2, 0.5, 3.2), CFrame = cf * CFrame.new(0, 2.85, 0), Color = Color3.fromRGB(140, 32, 40), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(stand, { Name = "Ribbon", Size = Vector3.new(0.6, 3.15, 3.25), CFrame = cf * CFrame.new(0, 1.55, 0), Color = C.Gold, Material = Enum.Material.Fabric, CanCollide = false })
	part(stand, { Name = "Ribbon", Size = Vector3.new(4.25, 3.15, 0.6), CFrame = cf * CFrame.new(0, 1.55, 0), Color = C.Gold, Material = Enum.Material.Fabric, CanCollide = false })
	for _, side in { -1, 1 } do
		part(stand, { Name = "Bow", Size = Vector3.new(1.5, 0.3, 0.8), CFrame = cf * CFrame.new(0.7 * side, 3.4, 0) * CFrame.Angles(0, math.rad(15 * side), math.rad(28 * side)), Color = C.Gold, Material = Enum.Material.Fabric, CanCollide = false })
	end
	sign(stand, cf * CFrame.new(0, 6, 0.2), 8, "Daily Gift", C.Gold, "A present every day")
	light(box, "PointLight", C.Gold, 10, 0.5)
	prompt(box, "Open", "Daily Gift", "Daily", 14)
	stand.WorldPivot = cf
	-- A few gifts at the foot of the tree.
	for _, g in {
		{ 7.3, -17.3, Vector3.new(2, 1.8, 1.8), Color3.fromRGB(44, 110, 74), C.Gold, 12 },
		{ -7.3, -17.3, Vector3.new(1.8, 1.4, 2), Color3.fromRGB(52, 84, 140), C.Snow, -16 },
		{ 13, -20.6, Vector3.new(2.2, 2, 2), Color3.fromRGB(160, 44, 50), C.Snow, -10 },
		{ -13, -20.6, Vector3.new(2, 2.2, 2), Color3.fromRGB(120, 78, 150), C.Gold, 20 },
	} do
		local size = g[3] :: Vector3
		gift(parent, CFrame.new(g[1], 0.4 + size.Y / 2, g[2]) * CFrame.Angles(0, math.rad(g[6]), 0), size, g[4], g[5])
	end
end

-- Snow lying on the ground: a thin even cover outside the plaza, deeper where wind and shovels would leave
-- it (against the rings, the fence and the lamps), thin patches on the plaza. The walkways stay clear.
-- All of it belongs to the Winter set, so it melts away with the season.
local function buildSnow(m: Instance)
	local f = folder(m, "SnowGround")
	local rng = Random.new(2026)
	part(f, { Name = "SnowField", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, FENCE_RADIUS * 2, FENCE_RADIUS * 2), CFrame = CFrame.new(0, 0.035, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.SnowShade, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	local function tone(): Color3
		return C.SnowShade:Lerp(C.Snow, rng:NextNumber(0.2, 1))
	end
	-- Wide, low swells between the walkway and the fence.
	for _ = 1, 46 do
		local p = hubPoint(rng:NextNumber(0, 360), rng:NextNumber(98, 160), 0)
		mound(f, CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), Vector3.new(rng:NextNumber(11, 22), rng:NextNumber(0.5, 1), rng:NextNumber(8, 14)), tone())
	end
	-- Banks against each ring's sides.
	for i = 1, RING_COUNT do
		local base = ringFrame(i)
		for side = 0, 3 do
			local along = base * CFrame.Angles(0, math.rad(side * 90), 0)
			local x = -15
			while x < 15 do
				local long = rng:NextNumber(5, 10)
				mound(f, along * CFrame.new(x + long / 2, 0, -18.6 - rng:NextNumber(0, 0.8)) * CFrame.Angles(0, rng:NextNumber(-0.12, 0.12), 0), Vector3.new(long * 1.25, rng:NextNumber(1, 2.4), rng:NextNumber(2.4, 4.4)), tone())
				x += long + rng:NextNumber(0, 2)
			end
		end
	end
	-- Drifts blown against the fence.
	for i = 0, 53 do
		local angle = i * 360 / 54 + rng:NextNumber(-2, 2)
		local p = hubPoint(angle, FENCE_RADIUS - rng:NextNumber(1, 3), 0)
		mound(f, CFrame.lookAt(p, Vector3.zero), Vector3.new(rng:NextNumber(14, 24), rng:NextNumber(2, 5), rng:NextNumber(5, 9)), tone())
	end
	-- Uneven patches blown over the plaza's rim: each is a cluster of overlapping mounds, so no outline
	-- repeats. They lie between the lamps and thin out towards the middle.
	for i = 0, 26 do
		local angle = i * 360 / 27 + rng:NextNumber(-4, 4)
		for k = 1, rng:NextInteger(4, 7) do
			local p = hubPoint(angle + rng:NextNumber(-5, 5), 69.5 - (k - 1) * rng:NextNumber(0.4, 1.3), 0.4)
			mound(f, CFrame.lookAt(p, Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, rng:NextNumber(-0.7, 0.7), 0), Vector3.new(rng:NextNumber(2.5, 8), rng:NextNumber(0.2, 0.7), rng:NextNumber(1.5, 4)), tone())
		end
	end
	for _, angle in postAngles() do
		for _ = 1, 4 do
			local off = Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.2, 1.2))
			mound(f, CFrame.new(hubPoint(angle, POST_RADIUS, 0.4) + off) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Vector3.new(rng:NextNumber(2.4, 4.2), rng:NextNumber(0.6, 1.3), rng:NextNumber(2, 3.4)), tone())
		end
	end
	-- Under the giant tree.
	for k = 0, 8 do
		local a = math.rad(k * 40)
		mound(f, CFrame.new(TREE_POS + Vector3.new(math.cos(a) * 5, 0, math.sin(a) * 5)) * CFrame.Angles(0, a, 0), Vector3.new(rng:NextNumber(6, 9), rng:NextNumber(0.6, 1.2), rng:NextNumber(5, 7)), tone())
	end
end

local function buildWinterDecor(lib: Instance)
	local m = model(lib, "Winter")
	giantTree(m)
	buildSnow(m)
	-- Two snow robots behind the spawn, beside the way out of the plaza.
	snowBot(m, Vector3.new(-13, 0.4, 41), Vector3.new(0, 0, 20), Color3.fromRGB(176, 42, 48))
	snowBot(m, Vector3.new(13, 0.4, 41), Vector3.new(0, 0, 20), Color3.fromRGB(44, 110, 74))
	-- Candy canes along the spawn walkway.
	for _, z in { 11, 19 } do
		candyCane(m, CFrame.new(-6.2, 0.4, z), -1)
		candyCane(m, CFrame.new(6.2, 0.4, z), 1)
	end

	-- Strings of small warm lights between the lamp posts, on a visible wire.
	local bulbs = { C.Warm, C.WeldRed, C.Warm, Color3.fromRGB(70, 170, 100) }
	local angles = postAngles()
	for i = 1, #angles do
		local a = hubPoint(angles[i], POST_RADIUS, 0.4 + POST_TOP)
		local b = hubPoint(angles[i % #angles + 1], POST_RADIUS, 0.4 + POST_TOP)
		local last = a
		for k = 1, 10 do
			local t = k / 10
			local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 3, 0)
			part(m, { Name = "Wire", Size = Vector3.new(0.08, 0.08, (p - last).Magnitude), CFrame = CFrame.lookAt((p + last) / 2, p), Color = C.Rubber, CanCollide = false, CanQuery = false, CastShadow = false })
			if k < 10 then
				part(m, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.42, 0.42, 0.42), CFrame = CFrame.new(p - Vector3.new(0, 0.25, 0)), Material = Enum.Material.Neon, Color = dim(bulbs[(i + k) % #bulbs + 1], 0.75), CanCollide = false, CanQuery = false, CastShadow = false })
			end
			last = p
		end
	end

	-- Snow on top of things: a flat layer with rounded lumps along the edge, so it doesn't look like a slab.
	-- Never on or beside a screen or a title sign: the lumps would stick through the picture.
	local rng = Random.new(77)
	local function cap(cf: CFrame, size: Vector3)
		part(m, { Name = "SnowCap", Size = size, CFrame = cf, Color = C.Snow, Material = Enum.Material.Snow, CanCollide = false })
		local n = math.max(2, math.floor(size.X / 3.4))
		for k = 1, n do
			local x = ((k - 0.5) / n - 0.5) * size.X
			mound(m, cf * CFrame.new(x, size.Y * 0.35, rng:NextNumber(-0.3, 0.1) * size.Z), Vector3.new(size.X / n * rng:NextNumber(1.6, 2.4), size.Y * rng:NextNumber(1.2, 1.9), size.Z * rng:NextNumber(0.85, 1.08)), nil, "SnowCap")
		end
	end
	for _, st in STATIONS do
		local cf = CFrame.lookAt(hubPoint(st.Angle, STATION_RADIUS), Vector3.new(0, 0, 0))
		cap(cf * CFrame.new(0, 13.5, 4.2), Vector3.new(17.2, 0.45, 5.2))
	end
	for _, angle in angles do
		mound(m, CFrame.new(hubPoint(angle, POST_RADIUS, 0.4) + Vector3.new(0, 14.25, 0)), Vector3.new(2.6, 0.9, 2.6), nil, "SnowCap")
	end
	-- The city: white streets and roofs (plain slabs, it is far away).
	part(m, { Name = "SnowField", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 916, 916), CFrame = CFrame.new(0, CITY_GROUND, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.SnowShade, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	for _, roof in roofs do
		local top, w, d = roof[1] :: CFrame, roof[2] :: number, roof[3] :: number
		part(m, { Name = "SnowRoof", Size = Vector3.new(w, 1.2, d), CFrame = top * CFrame.new(0, 0.8, 0), Color = C.SnowShade, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	for i = 1, RING_COUNT do
		-- One tree between this ring and the next, near the fence. Sizes differ, so it reads as a wood edge.
		pineTree(m, hubPoint(betweenRings(i), 130, 0), 0.56 + (i % 3) * 0.07)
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
	local steps = { buildGround, buildLamps, buildProps, buildCentre, buildWeldSlots, buildRings, buildBillboards, buildDetail, buildFence, buildBackdrop }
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
	WeldRadius = WELD_RADIUS,
	WeldAngles = table.freeze(WELD_ANGLES),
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
	local oldWeld = ServerStorage:FindFirstChild("IRONCLASH_WeldStations")
	if oldWeld then
		oldWeld:Destroy()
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
	local weld = Instance.new("Folder")
	weld.Name = "IRONCLASH_WeldStations"
	WorldBuilder.BuildWeldLibrary(weld)
	weld.Parent = ServerStorage

	-- Base lighting (the weather presenter blends from here). Place-wide, so only when asked.
	-- Lighting.Technology can't be set by scripts: set it to Future by hand in Studio (Lighting > Technology).
	if opts.SetLighting then
		Lighting.EnvironmentDiffuseScale = 0.45
		Lighting.EnvironmentSpecularScale = 0.9 -- what makes metal and polished stone shine
		Lighting.GlobalShadows = true
		Lighting.ClockTime = 17.2
		-- A light touch of bloom: enough for a soft halo, never enough to wash out what is behind it.
		local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
		bloom.Intensity = 0.3
		bloom.Size = 18
		bloom.Threshold = 2
		bloom.Parent = Lighting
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
