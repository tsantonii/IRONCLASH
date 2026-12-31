--[[
	WorldBuilder
	Owner: Person 3 (World, UI and Events)

	Builds the IRONCLASH world from code so it is version-controlled and
	reviewable: one connected floor with an open plaza in the middle (the emblem,
	the spawn and the ten welding places), ten fight rings around it (one per
	player in a 10-player server) and the city outside the fence, plus the
	seasonal decoration sets. Rerunnable: it replaces
	Workspace.IRONCLASH_World, ServerStorage.IRONCLASH_SeasonDecor and
	ServerStorage.IRONCLASH_WeldStations each time.

	Run it in EDIT mode (never during a playtest), in your own dev place first:
	  1. Put this file in the place as a ModuleScript, e.g. ServerStorage.WorldBuilder
	     (the local dev build does this; see documentation/INTEGRATION.md).
	  2. Command bar:  require(game.ServerStorage.WorldBuilder).Build()

	Safe by default: it only replaces its OWN three folders (and removes the parts shop and
	statue spot of older versions). It never changes anything else in the place unless you ask:
	  Build({ RemoveDefaults = true })   also deletes the template Baseplate and
	                                     the default "SpawnLocation"
	  Build({ SetLighting = true })      also sets place-wide Lighting and adds Bloom
	Use those only in your own dev place, or in the shared place with the team's OK.

	Hooks for other owners:
	  - Rings: Models tagged "CombatRing" with a RingId (1-10) and WatchRadius, each with
	    ArenaMarker parts (RedCorner, BlueCorner, RedEntrance, BlueEntrance). Person 2's
	    BattleService gives every battle a free ring; walking up to a ring spectates it.
	    Invisible walls above the ropes keep players out: rings are for watching only.
	  - Fight screens: parts tagged "FightScreen". A ring's own screen has a RingId;
	    the four big flying screens have Billboard = true. World/FightScreens draws them from
	    Person 2's BattleFeed and World/FlyingScreens makes them hover (parts with a Spin attribute turn).
	  - Spectator robots: Models tagged "Spectator" with a RingId; World/Crowd animates them.
	  - A welding station's prompt carries an "OpensScreen" attribute; the client UI opens that screen.
	  - Parts tagged "WeatherAccent" are recoloured by the weather presenter (dimmed by their Glow attribute).
	  - WeldSlots: ten places for the players' welding stations; Services/WeldStations fills them.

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
local WALKWAY_RADIUS = 90 -- the walkway round the plaza
local HUB_RADIUS = 70 -- the plaza in the middle
local INNER_RADIUS = 47 -- the plaza's inner floor, with the welding stations
local EMBLEM_RADIUS = 12.4 -- the round emblem in the very middle
local LAMP_RADIUS = 64
local BENCH_RADIUS = 57
local RING_RADIUS = 120 -- ring centres
local RING_COUNT = 10
local RING_HALF = 18 -- half of the ring platform
local BLOCKER_HALF = 19.5 -- invisible walls, just outside the ropes
local BLOCKER_HEIGHT = 26 -- well above any jump
local WATCH_RADIUS = 32 -- studs from a ring's centre where its fight is spectated

-- Everything flat lies in its own layer, 0.08 studs apart, so no two surfaces ever share a height and flicker.
-- These are the heights of the tops, from the floor (0) up.
local LAYER = 0.08
local SNOW_TOP = LAYER -- the Winter set's snow on the floor
local WALKWAY_TOP = LAYER * 2
local EDGE_TOP = LAYER * 3 -- the walkway's edge
local PATH_TOP = LAYER * 4 -- the paths to the rings
local PLAZA_TOP = LAYER * 5
local RIM_TOP = LAYER * 6 -- the plaza's edge
local GROUND = LAYER * 7 -- the inner floor: the emblem, the spawn and the welding stations stand on it

local SPAWN_Z = 28
local TREE_BED = Vector3.new(0, PLAZA_TOP, -59) -- the round bed at the far side, seen straight ahead from the spawn
local TREE_BED_RADIUS = 7
local TREE_POS = TREE_BED + Vector3.new(0, 1.2, 0) -- the giant Christmas tree stands in it (Winter set)

-- Welding stations (one per player, placed by Services/WeldStations when they join): two mirrored arcs of
-- five round the middle, open towards the spawn (90 degrees) and the tree (270). Slots fill in this order,
-- left and right in turn, starting with the two a new player looks straight at from the spawn.
local WELD_RADIUS = 38
local WELD_ANGLES = { -24, 204, 0, 180, -48, 228, 24, 156, 48, 132 }

-- Lamps stand half-way between two rings' paths; the tree's side has none, so nothing stands in front of it.
local LAMP_ANGLES = { 306, 342, 18, 54, 90, 126, 162, 198, 234 }
local LIT = { [306] = true, [18] = true, [90] = true, [162] = true, [234] = true } -- every other one, to keep lights cheap
local BENCH_ANGLES = { 342, 54, 126, 198 }

-- A point on the floor at `angle` degrees (0 = +X, 90 = +Z) and distance `r` from the centre.
local function hubPoint(angle: number, r: number, y: number?): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.cos(a) * r, y or 0, math.sin(a) * r)
end

-- The same point as a frame that looks at the centre (local -Z).
local function hubFrame(angle: number, r: number, y: number?): CFrame
	local h = y or 0
	return CFrame.lookAt(hubPoint(angle, r, h), Vector3.new(0, h, 0))
end

-- Ring i (1-10) sits at angle (i - 1) * 36. Its frame looks at the hub: local -Z faces the middle.
local function ringFrame(i: number): CFrame
	return hubFrame((i - 1) * 36, RING_RADIUS)
end

local function weldFrame(slot: number): CFrame
	return hubFrame(WELD_ANGLES[slot], WELD_RADIUS, GROUND + LAYER * 2) -- on its pad
end

-- Things that sit between two rings use the angle half-way between them.
local function betweenRings(i: number): number
	return (i - 1) * 36 + 18
end

----------------------------------------------------------------------
-- Sections
----------------------------------------------------------------------

local function cylinder(parent: Instance, name: string, cf: CFrame, height: number, across: number, color: Color3, props: { [string]: any }?): BasePart
	local all: { [string]: any } = { Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, across, across), CFrame = cf * CFrame.Angles(0, 0, math.rad(90)), Color = color }
	for k, v in props or {} do
		all[k] = v
	end
	return part(parent, all)
end

local STONE = Enum.Material.Concrete

-- A flat ring of short straight pieces. It also covers the edge of the slab inside it: a big round part shows its corners.
local function hoop(parent: Instance, name: string, middle: Vector3, radius: number, wide: number, thick: number, pieces: number, color: Color3)
	local long = 2 * (radius + wide / 2) * math.tan(math.pi / pieces) + 0.02
	for k = 0, pieces - 1 do
		local cf = CFrame.new(middle - Vector3.new(0, thick / 2, 0)) * CFrame.Angles(0, k / pieces * 2 * math.pi, 0) * CFrame.new(0, 0, radius)
		part(parent, { Name = name, Size = Vector3.new(long, thick, wide), CFrame = cf, Color = color, Material = STONE, Reflectance = 0, CastShadow = false })
	end
end

-- The floor is a stack of flat round slabs, each a layer higher than the one round it, and flat strips that lead
-- the eye: from the emblem to every welding station, and across the walkway to every ring.
local function buildGround(world: Instance)
	local g = folder(world, "Ground")
	local function slab(name: string, top: number, radius: number, color: Color3, at: Vector3?): BasePart
		local thick = 0.4
		return cylinder(g, name, CFrame.new((at or Vector3.zero) * Vector3.new(1, 0, 1) + Vector3.new(0, top - thick / 2, 0)), thick, radius * 2, color, { Material = STONE, Reflectance = 0, CastShadow = false })
	end
	local function strip(name: string, top: number, wide: number, long: number, at: CFrame, color: Color3, material: Enum.Material?): BasePart
		return part(g, { Name = name, Size = Vector3.new(wide, 0.2, long), CFrame = at + Vector3.new(0, top - 0.1 - at.Position.Y, 0), Color = color, Material = material or STONE, Reflectance = 0, CanQuery = false, CastShadow = false })
	end

	local pale = Color3.fromRGB(150, 164, 198)
	cylinder(g, "Floor", CFrame.new(0, -0.3, 0), 0.6, FLOOR_RADIUS * 2, Color3.fromRGB(50, 60, 92), { Material = STONE, Reflectance = 0 })
	slab("Walkway", WALKWAY_TOP, WALKWAY_RADIUS, Color3.fromRGB(62, 74, 110))
	hoop(g, "WalkwayEdge", Vector3.new(0, EDGE_TOP, 0), WALKWAY_RADIUS - 0.7, 1.4, 0.2, 48, Color3.fromRGB(88, 102, 142))
	slab("HubPlaza", PLAZA_TOP, HUB_RADIUS, C.Paving)
	hoop(g, "PlazaEdge", Vector3.new(0, RIM_TOP, 0), HUB_RADIUS - 0.5, 1.2, 0.45, 44, pale)
	slab("InnerPlaza", GROUND, INNER_RADIUS, Color3.fromRGB(70, 84, 122))
	hoop(g, "InnerEdge", Vector3.new(0, GROUND + LAYER, 0), INNER_RADIUS - 0.4, 1, 0.3, 36, pale)

	-- A path to every ring, edged in the ring's colour.
	local from, to = HUB_RADIUS - 0.5, RING_RADIUS - RING_HALF - 0.1
	for i = 1, RING_COUNT do
		local at = hubFrame((i - 1) * 36, (from + to) / 2)
		strip("RingPath", PATH_TOP, 9, to - from, at, Color3.fromRGB(104, 118, 156))
		for _, side in { -1, 1 } do
			local edge = strip("PathEdge", PATH_TOP + LAYER / 2, 0.35, to - from - 2.4, at * CFrame.new(4.2 * side, 0, -0.9), dim(if i % 2 == 0 then C.Blue else C.Red, GLOW), Enum.Material.Neon)
			edge.CanCollide = false
		end
	end
	-- A line from the emblem to every welding station, and the pad the station stands on: an empty pad is a free place.
	for slot in WELD_ANGLES do
		local angle = WELD_ANGLES[slot]
		local first, last = EMBLEM_RADIUS + 1.6, WELD_RADIUS - 5
		strip("StationLine", GROUND + LAYER, 0.9, last - first, hubFrame(angle, (first + last) / 2), pale)
		strip("StationPad", GROUND + LAYER, 10, 10, hubFrame(angle, WELD_RADIUS), pale)
		strip("StationPadInner", GROUND + LAYER * 2, 9.5, 9.5, hubFrame(angle, WELD_RADIUS), C.Steel800)
	end

	-- The spawn: a round pad, flat enough to walk over, on the line to the emblem.
	strip("SpawnLine", GROUND + LAYER, 0.9, SPAWN_Z - 5.6 - EMBLEM_RADIUS - 1.6, CFrame.new(0, 0, (SPAWN_Z - 5.6 + EMBLEM_RADIUS + 1.6) / 2), pale)
	local spot = Vector3.new(0, 0, SPAWN_Z)
	slab("SpawnPad", GROUND + LAYER, 5, C.Steel800, spot)
	hoop(g, "SpawnRing", spot + Vector3.new(0, GROUND + LAYER * 2, 0), 4.8, 0.55, 0.2, 28, dim(C.Orange, 0.75))
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.CFrame = CFrame.new(0, GROUND + LAYER * 2 - 0.2, SPAWN_Z)
	spawn.Transparency = 1
	spawn.CastShadow = false
	spawn.Duration = 0
	spawn.Parent = g
	local decal = spawn:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
end

-- The middle of the hub: the IRONCLASH emblem, a gear lying in the floor. Flat, so everyone walks over it.
local function buildCentre(world: Instance)
	local m = model(world, "Emblem")
	local flat = { Material = Enum.Material.SmoothPlastic, Reflectance = 0, CastShadow = false }
	local function disc(name: string, layer: number, radius: number, color: Color3)
		cylinder(m, name, CFrame.new(0, GROUND + LAYER * layer - 0.08, 0), 0.16, radius * 2, color, flat)
	end
	local gold = Color3.fromRGB(196, 150, 70)
	disc("GearRim", 1, EMBLEM_RADIUS - 1.2, gold)
	for i = 0, 11 do
		part(m, { Name = "GearTooth", Size = Vector3.new(2.6, 0.16, 2.6), CFrame = hubFrame(i * 30 + 15, EMBLEM_RADIUS - 1.3, GROUND + LAYER - 0.08), Color = gold, Material = Enum.Material.SmoothPlastic, Reflectance = 0, CastShadow = false })
	end
	disc("Face", 2, EMBLEM_RADIUS - 2, Color3.fromRGB(30, 36, 56))
	disc("FaceLine", 3, EMBLEM_RADIUS - 2.7, gold)
	disc("FaceInner", 4, EMBLEM_RADIUS - 2.95, Color3.fromRGB(30, 36, 56))

	-- The name, stretched like road writing so it reads well from the spawn.
	local top = GROUND + LAYER * 5
	local board = part(m, { Name = "TitleFloor", Size = Vector3.new(7, 0.2, 18), CFrame = CFrame.new(0, top - 0.1, 0) * CFrame.Angles(0, math.rad(-90), 0), Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(700, 104) -- (text is at most 100 high)
	gui.LightInfluence = 0.6
	gui.MaxDistance = 260
	gui.Parent = board
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 1)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.Text = "IRONCLASH"
	title.TextColor3 = C.Orange
	title.Parent = gui
	-- A bar and a hexagon nut above and below it.
	for _, z in { -1, 1 } do
		part(m, { Name = "Bar", Size = Vector3.new(12, 0.2, 0.3), CFrame = CFrame.new(0, top - 0.1, 4.1 * z), Color = gold, Material = Enum.Material.SmoothPlastic, Reflectance = 0, CastShadow = false })
		for k = 0, 2 do
			part(m, { Name = "Nut", Size = Vector3.new(1.3, 0.2, 2.25), CFrame = CFrame.new(0, top - 0.1, 6.4 * z) * CFrame.Angles(0, math.rad(k * 60), 0), Color = gold, Material = Enum.Material.SmoothPlastic, Reflectance = 0, CastShadow = false })
		end
		cylinder(m, "NutHole", CFrame.new(0, top + LAYER - 0.1, 6.4 * z), 0.2, 1.1, Color3.fromRGB(30, 36, 56), flat)
	end
end

local LAMP_TOP = 12.6 -- the lamps' glass; garlands hang from here

local function lampPost(parent: Instance, pos: Vector3, lit: boolean)
	local m = model(parent, "LampPost")
	local at = CFrame.new(pos)
	cylinder(m, "Foot", at * CFrame.new(0, 0.4, 0), 0.8, 2, C.Steel900)
	cylinder(m, "Pole", at * CFrame.new(0, 6.6, 0), 11.6, 0.55, C.Steel700)
	cylinder(m, "Collar", at * CFrame.new(0, 12.25, 0), 0.3, 1.3, C.Steel900)
	local glow = cylinder(m, "Lamp", at * CFrame.new(0, 13, 0), 1.2, 1, dim(C.Warm, 0.8), { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	cylinder(m, "Cap", at * CFrame.new(0, 13.75, 0), 0.3, 1.9, C.Steel900)
	if lit then
		local l = Instance.new("PointLight")
		l.Color = C.Warm
		l.Range = 26
		l.Brightness = 0.8
		l.Shadows = false
		l.Parent = glow
	end
end

-- A steel tub with a clipped round bush.
local function planter(parent: Instance, cf: CFrame)
	local m = model(parent, "Planter")
	part(m, { Name = "Tub", Size = Vector3.new(3, 1.5, 3), CFrame = cf * CFrame.new(0, 0.75, 0), Color = C.Steel600 })
	part(m, { Name = "Lip", Size = Vector3.new(3.3, 0.25, 3.3), CFrame = cf * CFrame.new(0, 1.6, 0), Color = C.Steel900 })
	part(m, { Name = "Soil", Size = Vector3.new(2.8, 0.1, 2.8), CFrame = cf * CFrame.new(0, 1.76, 0), Color = Color3.fromRGB(60, 46, 38), Material = Enum.Material.Ground, CastShadow = false })
	part(m, { Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.7, CFrame = cf * CFrame.new(0, 2.7, 0), Color = C.Pine, Material = Enum.Material.LeafyGrass })
end

-- A bench with its back to the lamps, looking at the middle.
local function bench(parent: Instance, cf: CFrame)
	local m = model(parent, "Bench")
	local wood = Color3.fromRGB(150, 104, 66)
	for _, x in { -2.6, 2.6 } do
		part(m, { Name = "Leg", Size = Vector3.new(0.4, 1.4, 1.9), CFrame = cf * CFrame.new(x, 0.7, 0), Color = C.Steel900 })
		part(m, { Name = "BackPost", Size = Vector3.new(0.4, 1.9, 0.3), CFrame = cf * CFrame.new(x, 2.35, 0.8), Color = C.Steel900 })
	end
	part(m, { Name = "Seat", Size = Vector3.new(7, 0.3, 2), CFrame = cf * CFrame.new(0, 1.55, -0.1), Color = wood, Material = Enum.Material.WoodPlanks })
	part(m, { Name = "Backrest", Size = Vector3.new(7, 1.1, 0.25), CFrame = cf * CFrame.new(0, 2.65, 0.53), Color = wood, Material = Enum.Material.WoodPlanks })
end

local function buildFurniture(world: Instance)
	local f = folder(world, "Furniture")
	for _, angle in LAMP_ANGLES do
		lampPost(f, hubPoint(angle, LAMP_RADIUS, PLAZA_TOP), LIT[angle] == true)
	end
	for _, angle in BENCH_ANGLES do
		local cf = hubFrame(angle, BENCH_RADIUS, PLAZA_TOP)
		bench(f, cf)
		for _, side in { -1, 1 } do
			planter(f, cf * CFrame.new(6.6 * side, 0, 0))
		end
	end
	-- The round bed at the far side: clipped bushes all year, and the giant tree in winter.
	local bed = folder(world, "TreeBed")
	local at = CFrame.new(TREE_BED)
	cylinder(bed, "Wall", at * CFrame.new(0, 0.5, 0), 1, TREE_BED_RADIUS * 2 - 0.4, C.Steel600)
	cylinder(bed, "Lip", at * CFrame.new(0, 0.95, 0), 0.3, TREE_BED_RADIUS * 2, C.Steel900)
	cylinder(bed, "Soil", at * CFrame.new(0, 1, 0), 0.4, TREE_BED_RADIUS * 2 - 0.9, Color3.fromRGB(60, 46, 38), { Material = Enum.Material.Ground, Reflectance = 0, CastShadow = false })
	for i = 0, 7 do
		part(bed, { Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.1, CFrame = at * CFrame.Angles(0, math.rad(i * 45 + 22.5), 0) * CFrame.new(0, 1.75, 5.1), Color = C.Pine, Material = Enum.Material.LeafyGrass })
	end
end

-- One fight ring: raised canvas, corner posts, ropes, invisible walls (watch only), a gate with floodlights and
-- the ring's screen on the hub side, and Person 2's arena markers.
local function buildRing(parent: Instance, i: number)
	local base = ringFrame(i)
	local accent = if i % 2 == 0 then C.Blue else C.Red
	local m = model(parent, "Ring" .. i)

	part(m, { Name = "Platform", Size = Vector3.new(RING_HALF * 2, 3, RING_HALF * 2), CFrame = base * CFrame.new(0, 1.5, 0), Color = C.Steel700:Lerp(accent, 0.35) })
	neon(m, Vector3.new(RING_HALF * 2 + 0.2, 0.15, RING_HALF * 2 + 0.2), base * CFrame.new(0, 0.5, 0), accent, nil, 0.4)
	local canvasHalf = RING_HALF - 1
	part(m, { Name = "Canvas", Size = Vector3.new(canvasHalf * 2, 0.3, canvasHalf * 2), CFrame = base * CFrame.new(0, 3.15, 0), Color = Color3.fromRGB(28, 34, 52), Material = Enum.Material.Fabric })
	part(m, { Name = "CentreLine", Size = Vector3.new(0.3, 0.1, canvasHalf * 2), CFrame = base * CFrame.new(0, 3.3, 0), Color = Color3.fromRGB(86, 92, 112), Material = Enum.Material.Fabric, CanCollide = false, CastShadow = false })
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
	-- A gate over the hub side: two towers with floodlights aimed at the canvas, a beam between them, and the
	-- ring's screen hanging from it (World/FightScreens draws both sides). It frames the fight without hiding it.
	for _, side in { -1, 1 } do
		local foot = base * CFrame.new(23 * side, 0, -23)
		part(m, { Name = "TowerFoot", Size = Vector3.new(3, 1, 3), CFrame = foot * CFrame.new(0, 0.5, 0), Color = C.Steel900 })
		part(m, { Name = "Tower", Size = Vector3.new(1.2, 25.4, 1.2), CFrame = foot * CFrame.new(0, 13.7, 0), Color = C.Steel700 })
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
	part(m, { Name = "Beam", Size = Vector3.new(44.8, 0.9, 0.9), CFrame = base * CFrame.new(0, 25, -23), Color = C.Steel700 })
	local board = part(m, { Name = "Scoreboard", Size = Vector3.new(14, 7, 0.8), CFrame = base * CFrame.new(0, 21.05, -23), Color = C.Steel900, CanCollide = false })
	board:SetAttribute("RingId", i)
	CollectionService:AddTag(board, "FightScreen")
	for _, side in { -1, 1 } do
		part(m, { Name = "BoardFrame", Size = Vector3.new(0.4, 7, 1.1), CFrame = base * CFrame.new(7.2 * side, 21.05, -23), Color = C.Steel700, CanCollide = false })
	end
	neon(m, Vector3.new(14.8, 0.3, 1.1), base * CFrame.new(0, 17.4, -23), accent, false, 0.6).Name = "BoardTrim"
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
	neon(low, Vector3.new(30, 0.12, 0.2), base * CFrame.new(0, 0.9, 21.95), if i % 2 == 0 then C.Blue else C.Red, false, 0.45)
	low.WorldPivot = base * CFrame.new(0, 0, 24)
	local high = model(parent, "BleacherStep")
	part(high, { Name = "Step2", Size = Vector3.new(30, 2.6, 4), CFrame = base * CFrame.new(0, 1.3, 28), Color = C.Steel800 })
	high.WorldPivot = base * CFrame.new(0, 0, 28)
	-- Spectators face the ring (local -Z). Fixed positions, at least 7 studs apart: they never overlap.
	local n = 0
	for _, spot in { { -8, 1.2, 24 }, { 0, 1.2, 24 }, { 8, 1.2, 24 }, { -10.5, 2.6, 28 }, { -3.5, 2.6, 28 }, { 3.5, 2.6, 28 }, { 10.5, 2.6, 28 } } do
		n += 1
		spectator(parent, base * CFrame.new(spot[1], spot[2], spot[3]), SPECTATOR_COLOURS[(i + n) % #SPECTATOR_COLOURS + 1], i)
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

-- Four big screens in the air between the hub and the rings, showing every fight in the server. Each hangs under
-- four propellers, facing the middle; both sides show the picture. They stand on the diagonals, high enough that
-- from the plaza none of them covers a ring or its screen.
local SCREEN_COUNT, SCREEN_RADIUS, SCREEN_HEIGHT = 4, 80, 31
local function buildBillboards(world: Instance)
	local f = folder(world, "Billboards")
	local up = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder's long side is its X
	for i = 0, SCREEN_COUNT - 1 do
		local cf = CFrame.lookAt(hubPoint(45 + i * 360 / SCREEN_COUNT, SCREEN_RADIUS), Vector3.new(0, 0, 0)) * CFrame.new(0, SCREEN_HEIGHT, 0)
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
		add("Eye", Vector3.new(1.6, 0.5, 0.2), CFrame.new(0, 7.5, -1.65), C.Cyan, { Material = Enum.Material.Neon })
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
					local blade = add("Blade", Vector3.new(5.7, 0.2, 0.55), CFrame.new(tip + Vector3.new(0, 1.0, 0)) * CFrame.Angles(0, b * math.pi / 2, 0), C.Steel500, { CastShadow = false })
					blade:SetAttribute("Spin", x * z)
				end
				add("Blur", Vector3.new(0.05, 5.8, 5.8), CFrame.new(tip + Vector3.new(0, 1.0, 0)) * up, Color3.fromRGB(200, 215, 230), { Shape = Enum.PartType.Cylinder, Transparency = 0.86, CastShadow = false, Material = Enum.Material.SmoothPlastic })
			end
		end
		m.WorldPivot = cf
	end
end

-- Chain fence around the floor, so players can't walk off it.
local function buildFence(world: Instance)
	local f = folder(world, "Fence")
	local segments = 48
	local width = 2 * math.pi * FENCE_RADIUS / segments + 0.4
	for i = 0, segments - 1 do
		local a = math.rad(i * 360 / segments)
		local cf = CFrame.new(math.cos(a) * FENCE_RADIUS, 0, math.sin(a) * FENCE_RADIUS) * CFrame.Angles(0, -a + math.rad(90), 0)
		part(f, { Name = "Fence", Size = Vector3.new(width, 12, 0.6), CFrame = cf * CFrame.new(0, 6, 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate, Transparency = 0.15 })
		part(f, { Name = "FencePost", Size = Vector3.new(1, 13, 1), CFrame = cf * CFrame.new(width / 2, 6.5, 0), Color = C.Steel900 })
		if i % 4 == 0 then
			neon(f, Vector3.new(width - 1.2, 0.15, 0.4), cf * CFrame.new(0, 12.075, 0), C.Blue, nil, 0.4)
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
			cityGlow(m, Vector3.new(wide, 2, 0.3), cf * CFrame.new(rng:NextNumber(-slack, slack), y, -d / 2 - 0.1), color, rng:NextNumber(0.42, 0.68))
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
		cityPart(m, "SignLeg", Vector3.new(0.8, 4, 0.8), cf * CFrame.new(width * x, -height / 2 - 2, 0), C.Steel600, Enum.Material.Metal)
	end
	cityGlow(m, Vector3.new(width - 0.4, 0.5, 1.2), cf * CFrame.new(0, -height / 2 + 0.2, 0), accent, 0.2)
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
local WORKS: { (m: Instance, cf: CFrame, wall: Color3, accent: Color3, rng: Random) -> CFrame? } = {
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
		cityPart(m, "Gantry", Vector3.new(60, 1.4, 4), cf * CFrame.new(0, 11, -8.6), C.Steel500, Enum.Material.DiamondPlate)
		cityGlow(m, Vector3.new(59, 0.4, 0.3), cf * CFrame.new(0, 11, -10.7), C.Warm)
	end,
	function(m, cf, _, accent, rng)
		local paints = { C.WeldRed, Color3.fromRGB(46, 96, 150), Color3.fromRGB(190, 140, 50), Color3.fromRGB(56, 116, 92), C.Steel500 }
		for col = 0, 3 do
			for level = 0, rng:NextInteger(1, 2) do
				cityPart(m, "Container", Vector3.new(13, 6.4, 7), cf * CFrame.new(-22 + col * 14.5, 3.2 + level * 6.5, rng:NextNumber(-3, 3)), paints[rng:NextInteger(1, #paints)]:Lerp(C.Steel800, 0.3), Enum.Material.Metal)
			end
		end
		for _, x in { -30, 30 } do
			for _, z in { -8, 8 } do
				cityPart(m, "CraneLeg", Vector3.new(2, 42, 2), cf * CFrame.new(x, 21, z), accent:Lerp(C.Steel700, 0.3), Enum.Material.Metal)
			end
			cityPart(m, "CraneTie", Vector3.new(1.6, 1.6, 16), cf * CFrame.new(x, 40.2, 0), accent:Lerp(C.Steel700, 0.3), Enum.Material.Metal)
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
			cityPart(m, "RoofUnit", Vector3.new(9, 3 + i, 8), top * CFrame.new(x, 1.7 + i / 2, 5), C.Steel600, Enum.Material.Metal)
		end
		return top
	end,
}

-- The second row: stepped, twin, round, finned and slanted towers.
local TOWERS: { (m: Instance, cf: CFrame, wall: Color3, accent: Color3, rng: Random) -> () } = {
	function(m, cf, wall, accent, rng)
		local w, h, d = rng:NextNumber(46, 56), rng:NextNumber(96, 128), 34
		windows(m, cf, w, h * 0.5, d, rng, C.Warm, 13)
		local a = block(m, cf, w, h * 0.5, d, wall)
		windows(m, a, w * 0.72, h * 0.32, d * 0.72, rng, C.Warm, 13)
		local b = block(m, a, w * 0.72, h * 0.32, d * 0.72, wall:Lerp(C.Steel600, 0.15))
		local c = block(m, b, w * 0.44, h * 0.18, d * 0.44, wall:Lerp(C.Steel600, 0.3))
		cityGlow(m, Vector3.new(w * 0.42, 0.8, 0.3), b * CFrame.new(0, h * 0.15, -d * 0.22 - 0.1), accent, 0.2)
		beacon(m, c, 20)
	end,
	function(m, cf, wall, accent, rng)
		local h = rng:NextNumber(92, 116)
		for side = -1, 1, 2 do
			local tall = if side < 0 then h else h * 0.82
			local foot = cf * CFrame.new(side * 16.5, 0, 0)
			windows(m, foot, 20, tall, 26, rng, if side < 0 then C.Warm else C.Blue, 14)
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
		windows(m, cf, w, h, d, rng, C.Warm, 13)
		block(m, cf, w, h, d, wall, false)
		cityPart(m, "SlantRoof", Vector3.new(d, w * 0.5, w), cf * CFrame.new(0, h + w * 0.25, 0) * CFrame.Angles(0, math.rad(90), 0), wall:Lerp(C.Steel600, 0.35), Enum.Material.Metal, { Class = "WedgePart" })
		cityGlow(m, Vector3.new(w * 1.12, 0.9, 0.4), cf * CFrame.new(0, h + w * 0.25, -d / 2 - 0.2) * CFrame.Angles(0, 0, math.atan(0.5)), accent, 0.2)
	end,
}

-- On the roofs of the workshops, one each.
local SIGNS: { { any } } = { { "ROBO GYM", C.Red }, { "GEAR ROW", C.Green }, { "VOLT WORKS", C.Blue }, { "IRON CITY", C.Orange } }

local function buildBackdrop(world: Instance)
	local m = folder(world, "Backdrop")
	table.clear(roofs)
	local rng = Random.new(11)
	local accents = { C.Blue, C.Orange, C.Purple, C.Cyan, C.Red, C.Gold }
	local function foot(angle: number, r: number): CFrame
		return CFrame.lookAt(hubPoint(angle, r, CITY_GROUND), Vector3.new(0, CITY_GROUND, 0))
	end
	cityRod(m, "CityGround", 1, 920, CFrame.new(0, CITY_GROUND - 0.5, 0), Color3.fromRGB(34, 40, 60), Enum.Material.Asphalt)

	local names = table.clone(SIGNS)
	for i = 0, 17 do
		local wall = WALLS[i * 5 % #WALLS + 1]
		local roof = WORKS[i % #WORKS + 1](m, foot(i * 20 + 10, 224 + rng:NextNumber(0, 8)), wall, accents[i % #accents + 1], rng)
		local s = roof and table.remove(names)
		if roof and s then
			citySign(m, roof * CFrame.new(0, 9, -9), 40, 10, s[1], s[2])
		end
	end
	local n = 0
	for i = 0, 23 do
		local angle = i * 15 + 7.5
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
		cityPart(train, "Bogie", Vector3.new(11, 1.2, 2.2), cf * CFrame.new(0, -2.88, 0), C.Steel900, Enum.Material.Metal)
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
	base.PivotOffset = CFrame.new(0, -0.15, 0) -- it is placed by the bottom of this plate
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
	hose(m, CFrame.identity, { Vector3.new(-3.75, 3.95, 3.2), Vector3.new(-3.2, 4.1, 2.9), Vector3.new(-2.95, 3.6, 2.2), Vector3.new(-2.55, 3.02, 1.5), Vector3.new(-1.3, 2.98, 1.4) }, 0.14, C.Rubber)

	-- The welder machine on the right: a box on feet with dials and a small display.
	local machine = part(m, { Name = "Machine", Size = Vector3.new(1.4, 1.9, 2), CFrame = CFrame.new(3.7, 1.35, 2.6), Color = C.WeldRed, Material = Enum.Material.Metal })
	part(m, { Name = "MachinePanel", Size = Vector3.new(1.2, 1.2, 0.08), CFrame = CFrame.new(3.7, 1.55, 1.57), Color = C.Iron, CanCollide = false })
	for i, x in { 3.4, 4 } do
		cylinder(m, "Dial", CFrame.new(x, 1.3, 1.5) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90)), 0.12, 0.3, if i == 1 then C.Steel500 else C.Copper, { CanCollide = false })
	end
	neon(m, Vector3.new(0.8, 0.25, 0.05), CFrame.new(3.7, 1.85, 1.51), C.Cyan, false, 0.6)
	part(m, { Name = "Handle", Size = Vector3.new(1, 0.12, 0.12), CFrame = CFrame.new(3.7, 2.36, 2.6), Color = C.Steel500, CanCollide = false })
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
		part(m, { Name = "ExtractorPost", Size = Vector3.new(0.3, 7.1, 0.3), CFrame = CFrame.new(2.4, 3.8, 3.7), Color = C.Iron })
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
		part(m, { Name = "GoldEdge", Size = Vector3.new(9.1, 0.12, 0.12), CFrame = CFrame.new(0, 0.18, 4.5), Color = C.Gold, CanCollide = false })
	end
	-- The tier trim along the sides of the base.
	for _, x in { -4.5, 4.5 } do
		part(m, { Name = "BaseTrim", Size = Vector3.new(0.12, 0.16, 8.9), CFrame = CFrame.new(x, 0.15, 0), Color = trim, CanCollide = false, CastShadow = false })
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
-- A Plain tree has fewer, broader and steeper boughs, without separate tips.
type TreeStyle = { Tiers: number, Branches: number, Tall: number?, Decorated: boolean?, Plain: boolean? }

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
			local droop = math.rad(if st.Plain then rng:NextNumber(34, 40) else rng:NextNumber(17, 27))
			local wide = math.max(long * (if st.Plain then 0.95 else 0.5), 0.9 * s)
			local stem = CFrame.new(pos + Vector3.new(0, y + rng:NextNumber(-0.35, 0.35) * s, 0)) * CFrame.Angles(0, a, 0) * CFrame.Angles(-droop, 0, 0)
			local green = dim(C.Pine, rng:NextNumber(0.72, 0.95))
			part(m, { Name = "Bough", Size = Vector3.new(wide, 0.55 * s, long * 0.72), CFrame = stem * CFrame.new(0, 0, -long * 0.38), Color = green, Material = Enum.Material.LeafyGrass, CanCollide = false })
			local tip = stem * CFrame.new(0, 0, -long * 0.7) * CFrame.Angles(math.rad(-9), 0, 0)
			if not st.Plain then
				part(m, { Name = "Tip", Size = Vector3.new(wide * 0.55, 0.38 * s, long * 0.4), CFrame = tip * CFrame.new(0, 0, -long * 0.14), Color = green:Lerp(C.Green, 0.12), Material = Enum.Material.LeafyGrass, CanCollide = false, CastShadow = false })
			end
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
		local centre = CFrame.new(peak + Vector3.new(0, 2.1 * s, 0))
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
	part(m, { Name = "Lid", Size = Vector3.new(size.X + 0.16, 0.3, size.Z + 0.16), CFrame = cf * CFrame.new(0, size.Y / 2 - 0.08, 0), Color = dim(color, 0.85), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X + 0.28, size.Y + 0.28, size.Z * 0.16), CFrame = cf, Color = ribbon, Material = Enum.Material.Fabric, CanCollide = false })
	part(m, { Name = "Ribbon", Size = Vector3.new(size.X * 0.16, size.Y + 0.28, size.Z + 0.28), CFrame = cf, Color = ribbon, Material = Enum.Material.Fabric, CanCollide = false })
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

-- The giant tree in its bed at the far side of the plaza, with a few gifts in front.
local function giantTree(parent: Instance)
	pineTree(parent, TREE_POS, 1.18, "GiantTree", { Tiers = 8, Branches = 11, Tall = 1.45, Decorated = true })
	for _, g in {
		{ 2.4, 10.8, Vector3.new(2, 1.8, 1.8), Color3.fromRGB(44, 110, 74), C.Gold, 12 },
		{ -2.4, 10.8, Vector3.new(1.8, 1.4, 2), Color3.fromRGB(52, 84, 140), C.Snow, -16 },
		{ 5.8, 11, Vector3.new(2.2, 2, 2), Color3.fromRGB(160, 44, 50), C.Snow, -10 },
		{ -5.8, 11, Vector3.new(2, 2.2, 2), Color3.fromRGB(120, 78, 150), C.Gold, 20 },
	} do
		local size = g[3] :: Vector3
		gift(parent, CFrame.new(TREE_BED + Vector3.new(g[1], size.Y / 2 + 0.14, g[2])) * CFrame.Angles(0, math.rad(g[6]), 0), size, g[4], g[5])
	end
end

-- Snow lying on the ground: a thin even cover outside the walkway with a few low swells, and drifts against the
-- fence. The plaza, the walkway and the paths are swept clear, so they lead the eye. All of it belongs to the
-- Winter set, so it melts away with the season.
local function buildSnow(m: Instance)
	local f = folder(m, "SnowGround")
	local rng = Random.new(2026)
	local thick = 0.05
	cylinder(f, "SnowField", CFrame.new(0, SNOW_TOP - thick / 2, 0), thick, FENCE_RADIUS * 2, C.SnowShade, { Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	local function tone(): Color3
		return C.SnowShade:Lerp(C.Snow, rng:NextNumber(0.2, 1))
	end
	for i = 1, RING_COUNT do
		mound(f, hubFrame(betweenRings(i) + rng:NextNumber(-3, 3), rng:NextNumber(143, 152)), Vector3.new(rng:NextNumber(16, 24), rng:NextNumber(0.8, 1.4), rng:NextNumber(9, 14)), tone())
	end
	for i = 0, 39 do
		mound(f, hubFrame(i * 9 + rng:NextNumber(-1.5, 1.5), FENCE_RADIUS - rng:NextNumber(1.4, 2.6)), Vector3.new(rng:NextNumber(20, 30), rng:NextNumber(2, 4.4), rng:NextNumber(6, 9)), tone())
	end
end

local function buildWinterDecor(lib: Instance)
	local m = model(lib, "Winter")
	giantTree(m)
	buildSnow(m)
	-- Two snow robots beside the tree, looking at the spawn.
	snowBot(m, Vector3.new(-10.8, PLAZA_TOP, -50.6), Vector3.new(0, 0, SPAWN_Z), Color3.fromRGB(176, 42, 48))
	snowBot(m, Vector3.new(10.8, PLAZA_TOP, -50.6), Vector3.new(0, 0, SPAWN_Z), Color3.fromRGB(44, 110, 74))

	-- Strings of small warm lights from lamp to lamp, on a visible wire. (Not across the tree's side.)
	local lights = folder(m, "Garlands")
	local bulbs = { C.Warm, C.WeldRed, C.Warm, Color3.fromRGB(70, 170, 100) }
	local steps = 7
	for i = 1, #LAMP_ANGLES - 1 do
		local a = hubPoint(LAMP_ANGLES[i], LAMP_RADIUS, PLAZA_TOP + LAMP_TOP - 0.35)
		local b = hubPoint(LAMP_ANGLES[i + 1], LAMP_RADIUS, PLAZA_TOP + LAMP_TOP - 0.35)
		local rim = (b - a).Unit * 0.66 -- they are tied to the lamps' collars
		a, b = a + rim, b - rim
		local last = a
		for k = 1, steps do
			local t = k / steps
			local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 2.6, 0)
			part(lights, { Name = "Wire", Size = Vector3.new(0.08, 0.08, (p - last).Magnitude), CFrame = CFrame.lookAt((p + last) / 2, p), Color = C.Rubber, CanCollide = false, CanQuery = false, CastShadow = false })
			if k < steps then
				part(lights, { Name = "Bulb", Shape = Enum.PartType.Ball, Size = Vector3.new(0.42, 0.42, 0.42), CFrame = CFrame.new(p - Vector3.new(0, 0.22, 0)), Material = Enum.Material.Neon, Color = dim(bulbs[(i + k) % #bulbs + 1], 0.75), CanCollide = false, CanQuery = false, CastShadow = false })
			end
			last = p
		end
	end

	-- A cap of snow on the lamps and on the planters' bushes.
	local caps = folder(m, "SnowCaps")
	for _, angle in LAMP_ANGLES do
		mound(caps, CFrame.new(hubPoint(angle, LAMP_RADIUS, PLAZA_TOP + 13.9)), Vector3.new(1.9, 0.7, 1.9), nil, "SnowCap")
	end
	for _, angle in BENCH_ANGLES do
		for _, side in { -1, 1 } do
			mound(caps, hubFrame(angle, BENCH_RADIUS, PLAZA_TOP) * CFrame.new(6.6 * side, 3.75, 0), Vector3.new(2.1, 0.8, 2.1), nil, "SnowCap")
		end
	end
	-- The city: white streets and roofs (plain slabs, it is far away).
	part(m, { Name = "SnowField", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 916, 916), CFrame = CFrame.new(0, CITY_GROUND, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.SnowShade, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	for _, roof in roofs do
		local top, w, d = roof[1] :: CFrame, roof[2] :: number, roof[3] :: number
		part(m, { Name = "SnowRoof", Size = Vector3.new(w, 1.2, d), CFrame = top * CFrame.new(0, 0.8, 0), Color = C.SnowShade, Material = Enum.Material.Snow, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	for i = 1, RING_COUNT do
		-- One tree between this ring and the next. Sizes differ, so it reads as a wood edge.
		pineTree(m, hubPoint(betweenRings(i), 130, 0), 0.6 + (i % 3) * 0.08, nil, { Tiers = 6, Branches = 7, Plain = true })
	end
end

local function buildHalloweenDecor(lib: Instance)
	local m = model(lib, "Halloween")
	-- A carved pumpkin beside every lamp, looking at the middle.
	local flame = Color3.fromRGB(255, 180, 60)
	for i, angle in LAMP_ANGLES do
		local p = model(m, "Pumpkin")
		local cf = hubFrame(angle, LAMP_RADIUS - 3, PLAZA_TOP + 1.3)
		local body = part(p, { Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.7, CFrame = cf, Color = C.Orange, Material = Enum.Material.SmoothPlastic })
		cylinder(p, "Stem", cf * CFrame.new(0, 1.45, 0), 0.5, 0.35, C.Bark, { Material = Enum.Material.Wood, CanCollide = false })
		for _, x in { -0.45, 0.45 } do
			neon(p, Vector3.new(0.42, 0.42, 0.3), cf * CFrame.new(x, 0.35, -1.18) * CFrame.Angles(0, 0, math.rad(45)), flame, false, 0.8)
		end
		neon(p, Vector3.new(1.1, 0.22, 0.3), cf * CFrame.new(0, -0.35, -1.2), flame, false, 0.8)
		if i % 3 == 0 then
			light(body, "PointLight", C.Orange, 10, 1)
		end
		p.WorldPivot = cf
	end
	-- Tombstones between the rings, near the fence.
	for i = 1, RING_COUNT do
		part(m, { Name = "Tombstone", Size = Vector3.new(3, 4, 0.8), CFrame = hubFrame(betweenRings(i), 130, 2.06) * CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 5 else -6)), Color = C.Steel500, Material = Enum.Material.Slate })
	end
end

----------------------------------------------------------------------
-- Overlap check
----------------------------------------------------------------------

-- The "objects" under these roots: every Model directly in them or in their sub-folders. A model
-- counts as one object (its own parts may touch each other). Loose parts (floor, tree bed, fence, bulbs) are
-- dressing laid on or around objects; tests/WorldAudit looks at those, part by part.
local SKIP_FOLDERS = { Ground = true, TreeBed = true, Fence = true, Backdrop = true, SeasonDecor = true }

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
	local steps = { buildGround, buildCentre, buildFurniture, buildWeldSlots, buildRings, buildBillboards, buildFence, buildBackdrop }
	for _, step in steps do
		step(world)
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
	Ground = GROUND,
	Spawn = Vector3.new(0, GROUND, SPAWN_Z),
	EmblemRadius = EMBLEM_RADIUS,
	TrainRadius = TRAIN_RADIUS,
	TrainHeight = TRAIN_HEIGHT,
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
	-- What older versions of this map (and the parts shop that once stood on it) may have left elsewhere.
	for _, tag in { "PartsShop", "ChampionStatue" } do
		for _, left in CollectionService:GetTagged(tag) do
			if left:IsDescendantOf(workspace) then
				left:Destroy()
			end
		end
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
	return { parts = count, rings = RING_COUNT, overlaps = overlaps, removed = removed, lighting = opts.SetLighting == true }
end

return WorldBuilder
