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
	Snow = Color3.fromRGB(226, 234, 246),
	SnowShade = Color3.fromRGB(202, 214, 232),
	Paving = Color3.fromRGB(92, 98, 112),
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

-- Nine stations, evenly spaced, leaving the gap at 270 degrees for the giant tree.
type Station = { Name: string, Angle: number, Accent: Color3, Title: string, Sub: string, Screen: string?, Action: string }

local STATIONS: { Station } = {
	{ Name = "FightClub", Angle = 290, Accent = C.Red, Title = "Fights", Sub = "Campaign · PvP · Watch", Screen = "Fight", Action = "Fight" },
	{ Name = "UpgradeStation", Angle = 330, Accent = C.Green, Title = "Upgrades", Sub = "Upgrade · salvage · sell", Screen = "Robots", Action = "Upgrade" },
	{ Name = "CollectionHall", Angle = 10, Accent = C.Gold, Title = "Collection", Sub = "Every part ever found", Screen = "Collection", Action = "View" },
	{ Name = "EventBoard", Angle = 50, Accent = C.Purple, Title = "Events", Sub = "Weather · events · seasons", Screen = "Events", Action = "View" },
	{ Name = "TradingPlaza", Angle = 90, Accent = C.Cyan, Title = "Trading", Sub = "Buy · sell · trade", Screen = "Market", Action = "Open" },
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
		Color = C.Steel700,
		Material = Enum.Material.Concrete,
	})
	-- Hub plaza (cylinder disc) with neon ring inlay.
	part(g, {
		Name = "HubPlaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, HUB_RADIUS * 2, HUB_RADIUS * 2),
		CFrame = CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = C.Paving,
		Material = Enum.Material.Concrete,
	})
	for i = 0, 35 do
		local a = math.rad(i * 10)
		neon(g, Vector3.new(0.3, 0.2, 7), CFrame.new(math.cos(a) * (HUB_RADIUS - 2), 0.35, math.sin(a) * (HUB_RADIUS - 2)) * CFrame.Angles(0, -a, 0), nil, nil, 0.35)
	end
	-- A lit walkway ring between the plaza and the fight rings, with hazard edges.
	for i = 0, 47 do
		local a = math.rad(i * 7.5)
		local cf = CFrame.new(math.cos(a) * 86, 0.06, math.sin(a) * 86) * CFrame.Angles(0, -a, 0)
		part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 11.4), CFrame = cf, Color = C.Steel500, Material = Enum.Material.Concrete, CastShadow = false })
		for _, side in { -1, 1 } do
			part(g, { Name = "Hazard", Size = Vector3.new(0.3, 0.14, 11.4), CFrame = cf * CFrame.new(4.2 * side, 0.01, 0), Color = dim(C.Gold, 0.7), Material = Enum.Material.SmoothPlastic, CastShadow = false })
		end
	end
	-- Walkway from the spawn to the centre display.
	part(g, { Name = "Walkway", Size = Vector3.new(8, 0.12, 14), CFrame = CFrame.new(0, 0.46, 16), Color = C.Steel500, Material = Enum.Material.Concrete })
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
	local screen = neon(m, Vector3.new(4, 1.6, 0.2), cf * CFrame.new(0, 4.1, -0.3) * CFrame.Angles(math.rad(-25), 0, 0), st.Accent, nil, 0.4)
	screen.Transparency = 0.2
	light(console, "PointLight", st.Accent, 12, 0.5)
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
	part(low, { Name = "Step1", Size = Vector3.new(30, 1.2, 4), CFrame = base * CFrame.new(0, 0.6, 24), Color = C.Steel700 })
	neon(low, Vector3.new(30, 0.12, 0.2), base * CFrame.new(0, 0.9, 21.95), C.Purple, nil, 0.35)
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
			band.Transparency = 0.5
		end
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
	cap(CFrame.new(0, 19.55, 0), Vector3.new(17.6, 0.3, 1.5)) -- the centre arch
	for _, angle in { 18, 198 } do
		cap(CFrame.lookAt(hubPoint(angle, 80, 26.6), Vector3.new(0, 26.6, 0)), Vector3.new(22.4, 0.35, 1.3))
	end
	for i = 1, RING_COUNT do
		local base = ringFrame(i)
		cap(base * CFrame.new(0, 44.7, 0), Vector3.new(12.2, 0.4, 12.2))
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
		Lighting.EnvironmentDiffuseScale = 0.35
		Lighting.EnvironmentSpecularScale = 0.5
		Lighting.GlobalShadows = true
		Lighting.ClockTime = 17.2
		-- A light touch of bloom: enough for a soft halo, never enough to wash out what is behind it.
		local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
		bloom.Intensity = 0.25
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
