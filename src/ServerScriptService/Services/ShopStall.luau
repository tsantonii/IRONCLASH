--!strict
--[[
	ShopStall
	Owner: Person 3 (World, UI and Events). Stock and sales: Core.PartShopService.

	Builds the parts shop between two of the hub's stations: a counter with six display stands under a striped
	roof, and a prompt that opens the Shop screen. World/ShopStall (client) puts the parts for sale on the
	stands (parts named Stand with an Offer number), the dealer behind the counter, and the countdown on "Clock".

	  ShopStall.Build() -> Model     unparented, standing at Config; the front (-Z) looks at the hub's middle
	  ShopStall.Start()
]]

local CollectionService = game:GetService("CollectionService")

local ShopStall = {}

ShopStall.Angle = 110 -- degrees round the hub: the gap between two of the big stations
ShopStall.Radius = 55
ShopStall.Ground = 0.4

local rgb = Color3.fromRGB
local M = Enum.Material
local TEAL, NAVY, CREAM, STEEL, GOLD = rgb(38, 190, 160), rgb(26, 34, 52), rgb(240, 236, 222), rgb(70, 78, 94), rgb(255, 200, 70)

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
	model.Parent = world
end

return ShopStall
