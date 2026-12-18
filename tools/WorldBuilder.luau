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

local function buildGround(world: Instance)
	local g = folder(world, "Ground")
	part(g, { Name = "Floor", Size = Vector3.new(520, 2, 520), CFrame = CFrame.new(0, -1, -100), Color = C.Steel900, Material = Enum.Material.Concrete })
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

-- Central collection display: tower with rotating-ring look and display robot.
local function buildCentre(world: Instance)
	local m = model(world, "CollectionDisplay")
	part(m, { Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 18, 18), CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel700 })
	part(m, { Name = "Pillar", Shape = Enum.PartType.Cylinder, Size = Vector3.new(22, 5, 5), CFrame = CFrame.new(0, 13, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = C.Steel800 })
	for i, h in { 6, 13, 20 } do
		local ring = part(m, {
			Name = "Ring" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 12 - i * 2, 12 - i * 2),
			CFrame = CFrame.new(0, h, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Material = Enum.Material.Neon,
			Color = C.Blue,
			Transparency = 0.35,
			CanCollide = false,
			CastShadow = false,
		})
		CollectionService:AddTag(ring, "WeatherAccent")
	end
	local top = part(m, { Name = "Top", Size = Vector3.new(8, 1, 8), CFrame = CFrame.new(0, 24.5, 0), Color = C.Steel700 })
	light(top, "PointLight", C.Blue, 40, 2)
	robot(m, CFrame.new(0, 2, 0) * CFrame.Angles(0, math.rad(180), 0), C.Gold, 1.3)
	local board = sign(m, CFrame.new(0, 28, 0) * CFrame.Angles(0, math.rad(180), 0), 18, "IRONCLASH", C.Orange, "Collect · Build · Fight")
	board.Name = "TitleSign"
end

type Station = { Name: string, Angle: number, Accent: Color3, Title: string, Sub: string, Screen: string?, Action: string }

local STATIONS: { Station } = {
	{ Name = "AssemblyStation", Angle = 200, Accent = C.Blue, Title = "Assembly", Sub = "Build your robots", Screen = "Assembly", Action = "Build" },
	{ Name = "ComponentStorage", Angle = 240, Accent = C.Steel500, Title = "Storage", Sub = "Your components", Screen = "Inventory", Action = "Open" },
	{ Name = "CapsuleMachines", Angle = 280, Accent = C.Orange, Title = "Capsules", Sub = "Find new parts", Screen = "Machines", Action = "Use" },
	{ Name = "UpgradeStation", Angle = 320, Accent = C.Green, Title = "Upgrades", Sub = "Coming soon", Screen = nil, Action = "Upgrade" },
	{ Name = "CollectionHall", Angle = 20, Accent = C.Gold, Title = "Collection", Sub = "Every part ever found", Screen = "Collection", Action = "View" },
	{ Name = "EventBoard", Angle = 60, Accent = C.Purple, Title = "Events", Sub = "Weather · events · seasons", Screen = "Events", Action = "View" },
	{ Name = "TournamentBoard", Angle = 100, Accent = C.Red, Title = "Tournaments", Sub = "Coming soon", Screen = nil, Action = "View" },
	{ Name = "TradingPlaza", Angle = 140, Accent = C.Green, Title = "Trading", Sub = "Coming soon", Screen = nil, Action = "Trade" },
	{ Name = "InspectionBay", Angle = 170, Accent = C.Purple, Title = "Showcase", Sub = "Show off your robot", Screen = nil, Action = "Inspect" },
}

local function buildStation(world: Instance, st: Station)
	local m = model(world, st.Name)
	local a = math.rad(st.Angle)
	local r = HUB_RADIUS - 16
	local pos = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	-- Face the centre.
	local cf = CFrame.lookAt(pos, Vector3.new(0, 0, 0))
	part(m, { Name = "Platform", Size = Vector3.new(16, 1, 12), CFrame = cf * CFrame.new(0, 0.5, 0), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
	part(m, { Name = "BackWall", Size = Vector3.new(16, 12, 1), CFrame = cf * CFrame.new(0, 6.5, 6), Color = C.Steel800 })
	for _, side in { -1, 1 } do
		part(m, { Name = "Pillar", Size = Vector3.new(1.2, 13, 1.2), CFrame = cf * CFrame.new(7.6 * side, 6.5, 5.4), Color = C.Steel900 })
		neon(m, Vector3.new(0.3, 11, 0.3), cf * CFrame.new(7.6 * side, 6.5, 4.75), st.Accent)
	end
	sign(m, cf * CFrame.new(0, 10, 5.4), 13, st.Title, st.Accent, st.Sub)

	-- The interactive console in front of the wall.
	local console = part(m, { Name = "Console", Size = Vector3.new(5, 3.5, 2.5), CFrame = cf * CFrame.new(0, 2.75, 1), Color = C.Steel900 })
	local screen = neon(m, Vector3.new(4, 1.6, 0.2), cf * CFrame.new(0, 4.1, -0.3) * CFrame.Angles(math.rad(-25), 0, 0), st.Accent)
	screen.Transparency = 0.2
	light(console, "PointLight", st.Accent, 14, 1.2)
	prompt(console, st.Action, st.Title, st.Screen)

	-- Station-specific dressing.
	if st.Name == "AssemblyStation" or st.Name == "InspectionBay" then
		robot(m, cf * CFrame.new(-4.5, 1, 3) * CFrame.Angles(0, math.rad(180), 0), st.Accent, 0.6)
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
	local AISLE, SIDE_WIDTH = 18, 70
	local segment = (SIDE_WIDTH - AISLE) / 2
	for side = 0, 3 do
		local rot = CFrame.Angles(0, math.rad(side * 90), 0)
		for _, half in { -1, 1 } do
			local x = half * (AISLE / 2 + segment / 2)
			for tier = 0, 4 do
				local dist = 40 + tier * 5
				part(stands, {
					Name = "Tier",
					Size = Vector3.new(segment, 2 + tier * 2.2, 5),
					CFrame = centre * rot * CFrame.new(x, 1 + tier * 1.1, dist),
					Color = if tier % 2 == 0 then C.Steel700 else C.Steel800,
				})
			end
			neon(stands, Vector3.new(segment, 0.4, 0.4), centre * rot * CFrame.new(x, 2.2, 37.4), if side % 2 == 0 then C.Blue else C.Purple)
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
		local glow = neon(tunnel, Vector3.new(0.4, 10, 12), base * CFrame.new(-dir * 7, 6, 0), data[2], false)
		light(glow, "PointLight", data[2], 20, 2)
		local marker = part(tunnel, { Name = "EntranceMarker", Size = Vector3.new(4, 0.2, 4), CFrame = base * CFrame.new(0, 0.9, 0), Transparency = 1, CanCollide = false })
		marker:SetAttribute("ArenaMarker", name)
	end

	-- Ramp from the bridge into the arena.
	part(m, { Name = "EntryDeck", Size = Vector3.new(18, 1, 24), CFrame = CFrame.new(0, 0.2, -HUB_RADIUS - 70 - 10), Color = C.Steel700, Material = Enum.Material.DiamondPlate })
end

----------------------------------------------------------------------
-- Seasonal decoration sets (stored in ServerStorage, swapped in by DecorationService)
----------------------------------------------------------------------

local function buildWinterDecor(lib: Instance)
	local m = model(lib, "Winter")
	-- Frost tree at the centre-front.
	for i = 0, 3 do
		part(m, {
			Name = "TreeTier",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 12 - i * 2.6, 12 - i * 2.6),
			CFrame = CFrame.new(0, 3 + i * 3, 30 + 12) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(150, 220, 255),
			Material = Enum.Material.Ice,
		})
	end
	part(m, { Name = "Star", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = CFrame.new(0, 15, 42), Material = Enum.Material.Neon, Color = C.Gold, CanCollide = false })
	-- Gift pile.
	local giftColors = { C.Red, C.Green, C.Gold, C.Blue }
	for i = 1, 8 do
		local a = math.rad(i * 45)
		part(m, {
			Name = "Gift",
			Size = Vector3.new(2, 1.6 + (i % 3) * 0.5, 2),
			CFrame = CFrame.new(math.cos(a) * 7, 1.2, 42 + math.sin(a) * 7) * CFrame.Angles(0, a, 0),
			Color = giftColors[(i % #giftColors) + 1],
			Material = Enum.Material.SmoothPlastic,
		})
	end
	-- String lights around the hub edge.
	for i = 0, 71 do
		local a = math.rad(i * 5)
		part(m, {
			Name = "Bulb",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.7, 0.7, 0.7),
			CFrame = CFrame.new(math.cos(a) * (HUB_RADIUS - 1), 5 + math.sin(i) * 0.4, math.sin(a) * (HUB_RADIUS - 1)),
			Material = Enum.Material.Neon,
			Color = ({ C.Red, C.Green, C.Gold })[(i % 3) + 1],
			CanCollide = false,
			CastShadow = false,
		})
	end
	-- Snow drifts.
	for i = 1, 14 do
		local a = math.rad(i * 25.7)
		part(m, {
			Name = "Snow",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(8, 3, 8),
			CFrame = CFrame.new(math.cos(a) * (HUB_RADIUS + 6), 0, math.sin(a) * (HUB_RADIUS + 6)),
			Color = Color3.fromRGB(240, 248, 255),
			Material = Enum.Material.Snow,
			CanCollide = false,
		})
	end
end

local function buildHalloweenDecor(lib: Instance)
	local m = model(lib, "Halloween")
	for i = 1, 12 do
		local a = math.rad(i * 30)
		local pos = Vector3.new(math.cos(a) * (HUB_RADIUS - 6), 1.4, math.sin(a) * (HUB_RADIUS - 6))
		part(m, { Name = "Pumpkin", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 2.6, 3), CFrame = CFrame.new(pos), Color = C.Orange, Material = Enum.Material.SmoothPlastic })
		local glow = part(m, { Name = "Glow", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 180, 60), CanCollide = false })
		if i % 3 == 0 then
			light(glow, "PointLight", C.Orange, 10, 1)
		end
	end
	for i = 1, 6 do
		local a = math.rad(i * 60 + 15)
		part(m, { Name = "Tombstone", Size = Vector3.new(3, 4, 0.8), CFrame = CFrame.new(math.cos(a) * (HUB_RADIUS + 8), 2, math.sin(a) * (HUB_RADIUS + 8)) * CFrame.Angles(0, -a, math.rad(5)), Color = C.Steel500, Material = Enum.Material.Slate })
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

	local steps = { buildGround, buildCentre, buildBridge, buildArena }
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
