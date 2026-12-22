--!strict
--[[
	ShopStall
	Owner: Person 3 (World, UI and Events). Stock and sales: Core.PartShopService.

	Builds the parts shop in its own place among the hub's stations: a counter with six display stands under a
	striped roof, a yard of spare parts on each side, and a prompt that opens the Shop screen. World/ShopStall (client) puts the parts for sale on the
	stands (parts named Stand with an Offer number), the dealer behind the counter, and the countdown on "Clock".

	  ShopStall.Build() -> Model     unparented, standing at Config; the front (-Z) looks at the hub's middle
	  ShopStall.Start()
]]

local CollectionService = game:GetService("CollectionService")

local ShopStall = {}

ShopStall.Angle = 130 -- degrees round the hub: the place tools/WorldBuilder leaves free between its stations
ShopStall.Radius = 54
ShopStall.Ground = 0.4

local rgb = Color3.fromRGB
local M = Enum.Material
local TEAL, NAVY, CREAM, STEEL, GOLD = rgb(38, 190, 160), rgb(26, 34, 52), rgb(240, 236, 222), rgb(70, 78, 94), rgb(255, 200, 70)

-- What fills the space on both sides: left a repair yard, right a stock yard. Everything stays within 14 studs of
-- the middle and behind the counter's front, so the way to the counter is free.
local function yards(add: any)
	local UP = CFrame.Angles(0, 0, math.rad(90))
	local WOOD, DARK, RED, BLUE = rgb(150, 104, 62), rgb(38, 42, 52), rgb(196, 70, 54), rgb(84, 118, 200)
	local function box(name: string, x: number, y: number, z: number, w: number, h: number, d: number, color: Color3, material: Enum.Material?, turn: number?): Part
		return add(name, Vector3.new(w, h, d), CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn or 0), 0), color, material)
	end
	local function drum(name: string, x: number, y: number, z: number, h: number, w: number, color: Color3, material: Enum.Material?): Part
		return add(name, Vector3.new(h, w, w), CFrame.new(x, y, z) * UP, color, material, Enum.PartType.Cylinder)
	end
	-- A cog standing up, facing the hub.
	local function cog(x: number, y: number, z: number, size: number, color: Color3)
		local at = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(90), 0)
		add("Cog", Vector3.new(0.5, size, size), at, color, M.Metal, Enum.PartType.Cylinder)
		for i = 0, 3 do
			add("CogTeeth", Vector3.new(0.44, size * 1.24, size * 0.2), at * CFrame.Angles(math.rad(i * 45), 0, 0), color, M.Metal)
		end
		add("CogHub", Vector3.new(0.62, size * 0.42, size * 0.42), at, DARK, M.Metal, Enum.PartType.Cylinder)
	end
	local function crate(x: number, y: number, z: number, size: number, color: Color3, turn: number)
		box("Crate", x, y + size / 2, z, size, size, size, color, M.WoodPlanks, turn)
		box("CrateBand", x, y + size / 2, z, size + 0.08, size * 0.14, size + 0.08, DARK, M.Metal, turn)
	end

	for _, side in { -1, 1 } do
		-- The yard's floor, with a lit edge, and a fence of posts and panels at the back.
		box("YardFloor", side * 10.4, 0.12, 0.3, 7.2, 0.24, 7.4, rgb(58, 62, 72), M.DiamondPlate)
		box("YardEdge", side * 10.4, 0.17, -3.42, 7.2, 0.12, 0.1, if side < 0 then GOLD else TEAL, M.Neon)
		for i = 0, 4 do
			box("FencePanel", side * (7.7 + i * 1.36), 2, 3.7, 1.3, 3.6, 0.16, if i % 2 == 0 then TEAL else CREAM, M.CorrodedMetal)
		end
		box("FenceRail", side * 10.4, 3.9, 3.7, 7.1, 0.24, 0.36, NAVY)
		-- A tall banner on the outer corner, and small lights from there to the roof.
		drum("BannerPole", side * 13.6, 4.3, -2.9, 8.2, 0.3, NAVY)
		box("BannerArm", side * 12.8, 8.1, -2.9, 1.7, 0.16, 0.16, NAVY)
		box("Banner", side * 12.75, 6.1, -2.9, 1.4, 3.8, 0.1, if side < 0 then TEAL else rgb(226, 98, 60), M.Fabric)
		add("BannerMark", Vector3.new(0.16, 0.9, 0.9), CFrame.new(side * 12.75, 6.4, -2.92) * CFrame.Angles(0, math.rad(90), 0), CREAM, M.Metal, Enum.PartType.Cylinder)
		for i = 1, 6 do
			local a = i / 7
			local sag = math.sin(a * math.pi) * 0.9
			add("Light", Vector3.one * 0.32, CFrame.new(side * (13.4 - a * 6.4), 8.1 - a * 0.6 - sag, -2.9 - a * 0.8), if i % 2 == 0 then rgb(255, 214, 140) else rgb(120, 236, 206), M.Neon, Enum.PartType.Ball)
		end
		-- A planter by the counter.
		box("Planter", side * 8, 0.75, -2.5, 1.5, 1.1, 1.2, WOOD, M.WoodPlanks)
		for i = -1, 1 do
			add("Bush", Vector3.one * (0.95 + 0.15 * (1 - math.abs(i))), CFrame.new(side * 8 + i * 0.42, 1.55 + 0.2 * (1 - math.abs(i)), -2.5), if i == 0 then rgb(86, 160, 84) else rgb(66, 134, 74), M.Grass, Enum.PartType.Ball)
		end
	end

	-- Left, the repair yard: a robot torso on a hoist, a tool chest, oil drums, a big cog.
	for _, x in { -12.3, -9.1 } do
		box("HoistLeg", x, 3, 1.2, 0.35, 5.6, 0.35, GOLD)
		box("HoistFoot", x, 0.36, 1.2, 0.5, 0.24, 2.2, DARK)
	end
	box("HoistBeam", -10.7, 5.9, 1.2, 3.8, 0.4, 0.45, GOLD)
	drum("Chain", -10.7, 5.1, 1.2, 1.3, 0.12, DARK)
	box("Torso", -10.7, 3.5, 1.2, 1.9, 1.9, 1.2, RED)
	box("TorsoWaist", -10.7, 2.3, 1.2, 1.2, 0.6, 0.9, DARK)
	add("TorsoCore", Vector3.new(0.14, 0.7, 0.7), CFrame.new(-10.7, 3.6, 0.56) * CFrame.Angles(0, math.rad(90), 0), rgb(120, 226, 255), M.Neon, Enum.PartType.Cylinder)
	for _, x in { -11.95, -9.45 } do
		add("Shoulder", Vector3.one * 0.95, CFrame.new(x, 4, 1.2), STEEL, M.Metal, Enum.PartType.Ball)
	end
	box("ToolChest", -8.1, 1.15, 2.4, 1.6, 1.8, 1.1, RED)
	for i = 0, 2 do
		box("Drawer", -8.1, 0.65 + i * 0.52, 1.82, 1.4, 0.4, 0.08, rgb(224, 226, 232), M.Metal)
	end
	drum("OilDrum", -12.9, 1.15, -0.9, 1.8, 1.3, BLUE)
	drum("OilDrum", -11.5, 1.15, -1.6, 1.8, 1.3, rgb(214, 160, 50))
	for _, at in { Vector3.new(-12.9, 1.15, -0.9), Vector3.new(-11.5, 1.15, -1.6) } do
		drum("DrumBand", at.X, at.Y, at.Z, 0.16, 1.38, DARK)
	end
	cog(-12.6, 1.62, 2.8, 2.1, rgb(170, 122, 70))

	-- Right, the stock yard: crates, a rack of coloured boxes, cogs, tyres and a price board.
	crate(12.6, 0.24, 1.9, 2, WOOD, 8)
	crate(12.5, 2.24, 2, 1.4, rgb(180, 120, 66), -14)
	crate(12.9, 0.24, -0.5, 1.4, rgb(120, 130, 150), 22)
	for _, x in { 7.6, 10.7 } do
		box("RackPost", x, 2, 2.6, 0.22, 3.6, 1.3, NAVY)
	end
	for row = 0, 2 do
		box("RackShelf", 9.15, 0.6 + row * 1.25, 2.6, 3.1, 0.14, 1.3, STEEL)
		for i = 0, 2 do
			local colours = { TEAL, GOLD, RED, BLUE, CREAM }
			box("RackBox", 8.2 + i * 0.95, 1.02 + row * 1.25, 2.55, 0.75, 0.68 + (i + row) % 2 * 0.12, 0.9, colours[(i * 2 + row) % 5 + 1], M.SmoothPlastic)
		end
	end
	for i = 0, 2 do
		drum("Tyre", 10.7, 0.5 + i * 0.5, -0.4, 0.46, 1.7, rgb(32, 32, 36), M.Rubber)
		drum("TyreRim", 10.7, 0.5 + i * 0.5, -0.4, 0.48, 0.8, STEEL)
	end
	cog(10.7, 2.75, -0.4, 1.3, GOLD)
	local board = box("Board", 10.5, 1.35, -2.7, 2.1, 1.9, 0.16, NAVY, M.Wood)
	box("BoardTrim", 10.5, 2.36, -2.7, 2.3, 0.14, 0.26, GOLD, M.Metal)
	for _, x in { 9.6, 11.4 } do
		box("BoardLeg", x, 0.9, -2.45, 0.14, 1.5, 0.14, WOOD, M.Wood)
	end
	local face = Instance.new("SurfaceGui")
	face.Face = Enum.NormalId.Front
	face.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	face.PixelsPerStud = 50
	face.LightInfluence = 0.4
	face.Parent = board
	local words = Instance.new("TextLabel")
	words.BackgroundTransparency = 1
	words.Position = UDim2.fromScale(0.06, 0.08)
	words.Size = UDim2.fromScale(0.88, 0.84)
	words.Font = Enum.Font.GothamBlack
	words.TextScaled = true
	words.TextColor3 = CREAM
	words.Text = "NEW\nPARTS\nIN STOCK"
	words.Parent = face
end

function ShopStall.Build(): Model
	local a = math.rad(ShopStall.Angle)
	local at = Vector3.new(math.cos(a) * ShopStall.Radius, ShopStall.Ground, math.sin(a) * ShopStall.Radius)
	local origin = CFrame.lookAt(at, Vector3.new(0, ShopStall.Ground, 0))
	local model = Instance.new("Model")
	model.Name = "PartsShop"

	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = origin * cf
		p.Color = color
		p.Material = material or M.Metal
		if shape then
			p.Shape = shape
		end
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CastShadow = material ~= M.Neon
		p.Parent = model
		return p
	end
	local function box(name: string, x: number, y: number, z: number, w: number, h: number, d: number, color: Color3, material: Enum.Material?): Part
		return add(name, Vector3.new(w, h, d), CFrame.new(x, y, z), color, material)
	end
	local UP = CFrame.Angles(0, 0, math.rad(90))

	model.PrimaryPart = box("Floor", 0, 0.15, 0, 13.4, 0.3, 8, NAVY, M.DiamondPlate)
	box("FloorTrim", 0, 0.2, -4.02, 13.4, 0.14, 0.1, TEAL, M.Neon)

	-- The counter, with a lit front.
	box("Counter", 0, 1.55, -2.2, 12.4, 2.5, 1.9, STEEL)
	box("CounterTop", 0, 2.88, -2.2, 12.8, 0.22, 2.3, NAVY, M.SmoothPlastic)
	box("CounterEdge", 0, 2.88, -3.38, 12.8, 0.12, 0.08, TEAL, M.Neon)
	for i = 1, 6 do
		local x = -6.35 + i * 1.814
		box("Panel", x, 1.55, -3.18, 1.55, 1.9, 0.08, if i % 2 == 0 then TEAL else CREAM, M.SmoothPlastic)
		-- A stand for each part: the last two (the premium and the special place) are gold.
		local special = i >= 5
		add("StandFoot", Vector3.new(0.24, 1.35, 1.35), CFrame.new(x, 3.1, -2.2) * UP, if special then GOLD else STEEL, M.Metal, Enum.PartType.Cylinder)
		local stand = add("Stand", Vector3.new(0.08, 1.15, 1.15), CFrame.new(x, 3.25, -2.2) * UP, if special then rgb(214, 160, 50) else rgb(30, 150, 128), M.Neon, Enum.PartType.Cylinder)
		stand:SetAttribute("Offer", i)
	end

	-- Back wall with shelves of crates and spare metal.
	box("Wall", 0, 4, 3.7, 12.8, 7.4, 0.35, rgb(44, 52, 70))
	for _, y in { 2.7, 4.7 } do
		box("Shelf", 0, y, 3.05, 12, 0.18, 1, STEEL)
	end
	local colours = { rgb(180, 120, 66), TEAL, rgb(200, 72, 56), rgb(120, 130, 150), GOLD, rgb(90, 110, 190) }
	for i = 1, 12 do
		local row = if i > 6 then 1 else 0
		local n = (i - 1) % 6
		local size = 0.75 + (i * 7 % 5) * 0.1
		if (i + row) % 3 == 0 then
			add("Can", Vector3.new(size, 0.7, 0.7), CFrame.new(-5 + n * 2, 2.79 + row * 2 + size / 2, 3.05) * UP, colours[(i * 5) % 6 + 1], M.Metal, Enum.PartType.Cylinder)
		else
			box("Crate", -5 + n * 2, 2.79 + row * 2 + size / 2, 3.05, size, size, size, colours[(i * 5) % 6 + 1], M.WoodPlanks)
		end
	end

	-- Posts and the striped roof.
	for _, x in { -6.4, 6.4 } do
		for _, z in { -3.5, 3.4 } do
			box("Post", x, 4.05, z, 0.4, 7.5, 0.4, NAVY)
		end
	end
	for i = 0, 7 do
		local x = -6.0 + i * 1.714
		local colour = if i % 2 == 0 then TEAL else CREAM
		add("Awning", Vector3.new(1.714, 0.2, 8.1), CFrame.new(x, 7.95, -0.25) * CFrame.Angles(math.rad(-7), 0, 0), colour, M.Fabric)
		add("Fringe", Vector3.new(1.714, 0.7, 0.14), CFrame.new(x, 7.1, -4.28), colour, M.Fabric)
	end
	for _, x in { -4, 0, 4 } do
		local bulb = add("Bulb", Vector3.one * 0.45, CFrame.new(x, 6.85, -1.8), rgb(255, 226, 170), M.Neon, Enum.PartType.Ball)
		local light = Instance.new("PointLight")
		light.Color = rgb(255, 224, 176)
		light.Range = 11
		light.Brightness = 0.8
		light.Shadows = false
		light.Parent = bulb
	end

	-- The sign, with the time until the next restock.
	local sign = box("Sign", 0, 9.35, -3.3, 9.6, 1.9, 0.4, NAVY)
	box("SignTrim", 0, 8.36, -3.3, 9.8, 0.12, 0.5, TEAL, M.Neon)
	box("SignTrim", 0, 10.34, -3.3, 9.8, 0.12, 0.5, GOLD, M.Neon)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.Parent = sign
	local function text(name: string, value: string, y: number, h: number, colour: Color3)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.03, y)
		label.Size = UDim2.fromScale(0.94, h)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = colour
		label.Text = value
		label.Parent = gui
	end
	text("Title", "PARTS SHOP", 0.06, 0.56, CREAM)
	text("Clock", "New parts every 5 minutes", 0.65, 0.27, GOLD)

	yards(add)

	local promptAt = Instance.new("Attachment")
	promptAt.Name = "PromptPoint"
	promptAt.Position = Vector3.new(0, 0.8, -1.2)
	promptAt.Parent = model:FindFirstChild("Counter")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Parts Shop"
	prompt.ActionText = "Browse parts"
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpensScreen", "Shop")
	prompt.Parent = promptAt
	return model
end

function ShopStall.Start()
	local world = workspace:FindFirstChild("IRONCLASH_World") or workspace
	local model = ShopStall.Build()
	CollectionService:AddTag(model, "PartsShop")
	-- A map built before the shop moved here still has the old showcase standing in its place.
	local showcase = world:FindFirstChild("InspectionBay", true)
	if showcase then
		showcase:Destroy()
	end
	model.Parent = world
end

return ShopStall
