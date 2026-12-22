--!strict
--[[
	MeshRobots
	Owner: Person 2 (Combat). Client-only visuals.

	Modelled bodies for campaign characters (prototype: Practice Dummy, Neon Viper, Block Boss). Each child module is
	one robot, written by tools/blender/robots/build.py: a few meshes per joint of the ordinary combat rig, so every
	animation, move and effect works unchanged. RobotRig asks for a body by character id and falls back to the
	block-built robot when there is none, or when this game can't make meshes.

	Meshes are built once per client from packed data (EditableMesh) and then cloned. A published game needs
	"Allow Mesh / Image APIs" switched on in Game Settings; without it Ready() stays false and nothing changes.

	  MeshRobots.Enabled = false          every robot back to its original look
	  MeshRobots.Has(id)                  is there a body for this character?
	  MeshRobots.Load(id) -> body?        yields the first time; { Joints, Glow, Glow2, Pieces }
	  MeshRobots.Get(id) -> body?         only when already loaded
	  MeshRobots.Decode(data, at)         one mesh's numbers (pure, for tests)
]]

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local RunService = game:GetService("RunService")

export type Piece = { Joint: string, Group: string, Centre: Vector3, Size: Vector3, Part: MeshPart }
export type Body = { Joints: { [string]: Vector3 }, Glow: Color3, Glow2: Color3?, Pieces: { Piece }, Triangles: number }

local MeshRobots = { Enabled = true }

local LOOKS: { [string]: { Material: Enum.Material, Reflectance: number, Shadow: boolean } } = {
	armour = { Material = Enum.Material.SmoothPlastic, Reflectance = 0.04, Shadow = true },
	metal = { Material = Enum.Material.Metal, Reflectance = 0.06, Shadow = true },
	glow = { Material = Enum.Material.Neon, Reflectance = 0, Shadow = false },
	glow2 = { Material = Enum.Material.Neon, Reflectance = 0, Shadow = false },
}

local supported: boolean? = nil
local bodies: { [string]: Body } = {}
local waiting: { [string]: { thread } } = {}
local failed: { [string]: boolean } = {}

function MeshRobots.Has(id: any): boolean
	return MeshRobots.Enabled and supported ~= false and type(id) == "string" and not failed[id] and script:FindFirstChild(id) ~= nil
end

function MeshRobots.Get(id: string): Body?
	return if MeshRobots.Enabled then bodies[id] else nil
end

-- Layout: see pack() in build.py. Positions are -1..1 of half the piece's size.
function MeshRobots.Decode(data: buffer, at: number)
	local nv, nn, nc, nt = buffer.readu16(data, at), buffer.readu16(data, at + 2), buffer.readu16(data, at + 4), buffer.readu16(data, at + 6)
	at += 8
	local verts, normals, colors, faces = table.create(nv), table.create(nn), table.create(nc), table.create(nt)
	for i = 1, nv do
		verts[i] = Vector3.new(buffer.readi16(data, at), buffer.readi16(data, at + 2), buffer.readi16(data, at + 4)) / 2047
		at += 6
	end
	for i = 1, nn do
		normals[i] = Vector3.new(buffer.readi8(data, at), buffer.readi8(data, at + 1), buffer.readi8(data, at + 2)).Unit
		at += 3
	end
	for i = 1, nc do
		colors[i] = Color3.fromRGB(buffer.readu8(data, at), buffer.readu8(data, at + 1), buffer.readu8(data, at + 2))
		at += 3
	end
	for i = 1, nt do
		faces[i] = table.create(9)
	end
	for list = 0, 2 do -- each number says how many back from the newest one
		local newest = 1
		for i = 1, nt do
			for k = 1, 3 do
				local index = newest - buffer.readu16(data, at)
				at += 2
				faces[i][list * 3 + k] = index
				newest = math.max(newest, index + 1)
			end
		end
	end
	return verts, normals, colors, faces
end

local function buildPart(data: buffer, at: number, size: Vector3): MeshPart
	local verts, normals, colors, faces = MeshRobots.Decode(data, at)
	local mesh = AssetService:CreateEditableMesh()
	if mesh == nil then
		error("no memory left for editable meshes")
	end
	local v, n, c = table.create(#verts), table.create(#normals), table.create(#colors)
	local half = size / 2
	for i, p in verts do
		v[i] = mesh:AddVertex(p * half)
	end
	for i, d in normals do
		n[i] = mesh:AddNormal(d)
	end
	for i, color in colors do
		c[i] = mesh:AddColor(color, 1)
	end
	for _, f in faces do
		local id = mesh:AddTriangle(v[f[1]], v[f[2]], v[f[3]])
		mesh:SetFaceNormals(id, { n[f[4]], n[f[5]], n[f[6]] })
		mesh:SetFaceColors(id, { c[f[7]], c[f[8]], c[f[9]] })
	end
	-- A device allows only a handful of meshes that can still grow, but hundreds of fixed ones.
	local ok, fixed = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
	end)
	mesh:Destroy()
	if not ok or fixed == nil then
		error(fixed or "no memory left for fixed meshes")
	end
	return AssetService:CreateMeshPartAsync(Content.fromObject(fixed), { CollisionFidelity = Enum.CollisionFidelity.Box })
end

local function build(module: ModuleScript): Body
	local source = (require :: any)(module)
	local data = EncodingService:DecompressBuffer(EncodingService:Base64Decode(buffer.fromstring(source.Data)), Enum.CompressionAlgorithm.Zstd)
	local pieces = {}
	for i, m in source.Meshes do
		local look = LOOKS[m.Group]
		local part = buildPart(data, m.At, m.Size)
		part.Name = m.Joint .. "_" .. m.Group
		part.Size = m.Size
		part.Material = look.Material
		part.Reflectance = look.Reflectance
		part.CastShadow = look.Shadow
		part.Color = if m.Group == "glow" then source.Glow elseif m.Group == "glow2" then source.Glow2 else Color3.new(1, 1, 1)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		pieces[i] = { Joint = m.Joint, Group = m.Group, Centre = m.Centre, Size = m.Size, Part = part }
		if i % 4 == 0 then
			task.wait() -- a few a frame, so nothing hitches
		end
	end
	return { Joints = source.Joints, Glow = source.Glow, Glow2 = source.Glow2, Pieces = pieces, Triangles = source.Triangles }
end

function MeshRobots.Load(id: string): Body?
	if bodies[id] or not MeshRobots.Has(id) then
		return MeshRobots.Get(id)
	end
	if waiting[id] then
		table.insert(waiting[id], coroutine.running())
		return coroutine.yield()
	end
	waiting[id] = {}
	local ok, result = pcall(build, script:FindFirstChild(id) :: ModuleScript)
	if ok then
		bodies[id] = result
	else
		failed[id] = true
		warn(`[MeshRobots] {id} keeps its original look: {result}`)
	end
	local list = waiting[id]
	waiting[id] = nil :: any
	for _, thread in list do
		task.spawn(thread, bodies[id])
	end
	return bodies[id]
end

-- One tiny mesh tells whether this game may make them at all.
function MeshRobots.Supported(): boolean
	if supported == nil then
		supported = pcall(function()
			local mesh = AssetService:CreateEditableMesh()
			mesh:AddTriangle(mesh:AddVertex(Vector3.zero), mesh:AddVertex(Vector3.yAxis), mesh:AddVertex(Vector3.xAxis))
			AssetService:CreateMeshPartAsync(Content.fromObject(mesh)):Destroy()
			mesh:Destroy()
		end)
	end
	return supported == true
end

-- Ready before the first fight. The list is short while this is a prototype; with many robots, load per opponent.
if RunService:IsClient() and RunService:IsRunning() then
	task.spawn(function()
		if MeshRobots.Supported() then
			for _, module in script:GetChildren() do
				MeshRobots.Load(module.Name)
			end
		end
	end)
end

return MeshRobots
