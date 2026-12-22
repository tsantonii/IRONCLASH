--!strict
--[[
	MeshRobots
	Owner: Person 2 (Combat). Client-only visuals.

	Modelled bodies for the campaign characters (Index lists them), made by tools/blender/robots/build.py: a few meshes
	per joint of the ordinary combat rig, so every animation, move and effect works unchanged. RobotRig asks for a body
	by character id; the block-built robot shows until it arrives, and stays when there is none or when this game can't
	make meshes.

	Bodies live on the server (ServerScriptService.Combat.BodyLibrary). A client fetches one when it first shows that
	robot, builds its meshes (EditableMesh) a little per frame, and keeps the last few that nobody is wearing.
	A published game needs "Allow Mesh / Image APIs" switched on in its settings; without it nothing changes.

	Players' robot parts (PartIndex; put together by Shared.PartMeshes) load the same way, by part id: "Shell_Mk1", or a
	section of one: "_Lite" (plain edges), "_Crack" and "_Patch" (laid over it by finishes), "_Prism" and "_PrismLite"
	(the same model in rainbow colours).

	  MeshRobots.Enabled = false          every robot back to its original look
	  MeshRobots.Has(id)                  is there a body for this character?
	  MeshRobots.Load(id, wanted?) -> body?   yields until built; wanted() false = no longer needed, may be skipped
	  MeshRobots.Get(id) -> body?         only when already loaded
	  MeshRobots.Preload({ id })          gets bodies ready in the background, after anything that is waited for
	  MeshRobots.Hold(id, instance)       this body is in use until `instance` is destroyed
	  MeshRobots.IsPart(id), Looks(id), Anchors(id)   about a robot part, without loading it
	  MeshRobots.Triangles() -> number    in all the bodies that are loaded
	  MeshRobots.Decode(data, at)         one chunk's numbers (pure, for tests)
]]

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local RunService = game:GetService("RunService")

local Index = require(script.Index)
local PartIndex = require(script.PartIndex)

export type Piece = { Joint: string, Group: string, Centre: Vector3, Size: Vector3, Part: MeshPart, Mesh: any }
export type Body = { Joints: { [string]: Vector3 }, Looks: any, Glow: Color3, Pieces: { Piece }, Triangles: number, Height: number, Users: number, Used: number }

local MeshRobots = {
	Enabled = true,
	Keep = 6, -- unused bodies kept ready (a campaign page has five); the longest unused goes first
	Budget = 90000, -- triangles: unused robot parts stay ready while everything together is below this
}

local SMOOTH, METAL = Enum.Material.SmoothPlastic, Enum.Material.Metal
-- What a finish named in a robot's Looks is made of. The colours, wear and shading are in the mesh.
local FINISHES: { [string]: { Material: Enum.Material, Reflectance: number } } = {
	Painted = { Material = SMOOTH, Reflectance = 0.03 },
	Brushed = { Material = METAL, Reflectance = 0.06 },
	Matte = { Material = SMOOTH, Reflectance = 0 },
	Polished = { Material = SMOOTH, Reflectance = 0.05 },
	Titanium = { Material = METAL, Reflectance = 0.08 },
	Weathered = { Material = METAL, Reflectance = 0 },
	Carbon = { Material = SMOOTH, Reflectance = 0.07 },
	Rubber = { Material = Enum.Material.Rubber, Reflectance = 0 },
	Gold = { Material = METAL, Reflectance = 0.2 },
	Stone = { Material = Enum.Material.Slate, Reflectance = 0 },
	Scratched = { Material = METAL, Reflectance = 0.02 },
}
MeshRobots.Finishes = FINISHES

local supported: boolean? = nil
local bodies: { [string]: Body } = {}
local waiting: { [string]: { { Thread: thread, Wanted: (() -> boolean)? } } } = {}
local queue: { string } = {} -- newest last, and first served
local working = false
local failed: { [string]: boolean } = {}
local ahead: { [string]: boolean } = {} -- only being made ready: nobody is looking at a gap yet
local building: string? = nil

local SECTIONS = { Lite = true, Crack = true, Patch = true, Prism = true, PrismLite = true }
local partOf: { [string]: string } = {} -- "Shell_Mk1_Lite" = "Shell_Mk1"
local function part(id: string): string?
	local known = partOf[id]
	if known == nil then
		local base, section = string.match(id, "^(.+)_(%a+)$")
		known = if PartIndex[id] then id elseif base and SECTIONS[section] and PartIndex[base] then base else ""
		partOf[id] = known
	end
	return if known ~= "" then known else nil
end

function MeshRobots.IsPart(id: string): boolean
	return PartIndex[id] ~= nil
end

function MeshRobots.Looks(id: string): any
	local base = part(id)
	return if base then PartIndex[base] else nil
end

function MeshRobots.Anchors(id: string): { any }
	local base = part(id)
	return if base then PartIndex[base].Anchors else {}
end

function MeshRobots.Triangles(): number
	local total = 0
	for _, body in bodies do
		total += body.Triangles
	end
	return total
end

function MeshRobots.Has(id: any): boolean
	return MeshRobots.Enabled and supported ~= false and type(id) == "string" and not failed[id] and (Index[id] ~= nil or part(id) ~= nil)
end

function MeshRobots.Get(id: string): Body?
	return if MeshRobots.Enabled then bodies[id] else nil
end

-- Layout: see pack() in build.py. Positions are -1..1 of half the chunk's size.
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

-- Building is spread over frames: after this much work it waits for the next one.
local SLICE, SLICE_AHEAD = 0.0025, 0.001
local sliceStart = 0
local function breathe()
	if os.clock() - sliceStart > (if building and ahead[building] then SLICE_AHEAD else SLICE) then
		task.wait()
		sliceStart = os.clock()
	end
end

-- Rainbow: the colour changes along the robot, its shading stays.
local function hue(p: Vector3): number
	return (p.X * 0.34 + p.Y * 0.42 + p.Z * 0.3 + 0.12 * math.sin(p.Y * 4 + p.X * 2)) % 1
end

-- Adds one chunk to a mesh; mirrored: the same thing for the other side of the body.
local function addChunk(mesh: EditableMesh, data: buffer, chunk: any, mirrored: boolean, centre: Vector3, prism: boolean)
	local verts, normals, colors, faces = MeshRobots.Decode(data, chunk.At)
	local flip = Vector3.new(if mirrored then -1 else 1, 1, 1)
	local half = chunk.Size / 2
	local v, n, c = table.create(#verts), table.create(#normals), table.create(#colors)
	local hues = if prism then table.create(#verts) else nil
	for i, p in verts do
		local at = (chunk.Centre + p * half) * flip
		v[i] = mesh:AddVertex(at - centre)
		if hues then
			hues[i] = hue(at)
		end
	end
	for i, d in normals do
		n[i] = mesh:AddNormal(d * flip)
	end
	for i, color in colors do
		c[i] = mesh:AddColor(color, 1)
	end
	local tinted: { [number]: number } = {}
	local function rainbow(vertex: number, color: number): number
		local key = vertex * 4096 + color
		if tinted[key] == nil then
			local shade = colors[color]
			tinted[key] = mesh:AddColor(Color3.fromHSV((hues :: any)[vertex], 0.5, math.min(1, math.max(shade.R, shade.G, shade.B) * 1.25)), 1)
		end
		return tinted[key]
	end
	local second, third = if mirrored then 3 else 2, if mirrored then 2 else 3
	for i, f in faces do
		local id = mesh:AddTriangle(v[f[1]], v[f[second]], v[f[third]])
		mesh:SetFaceNormals(id, { n[f[4]], n[f[3 + second]], n[f[3 + third]] })
		if prism then
			mesh:SetFaceColors(id, { rainbow(f[1], f[7]), rainbow(f[second], f[6 + second]), rainbow(f[third], f[6 + third]) })
		else
			mesh:SetFaceColors(id, { c[f[7]], c[f[6 + second]], c[f[6 + third]] })
		end
		if i % 40 == 0 then
			breathe()
		end
	end
	breathe()
end

-- Devices give editable meshes a fixed amount of memory (a desktop: about a dozen whole robots, measured 2026-12-22).
local NO_MEMORY = "no memory left for meshes"

local function buildPart(data: buffer, chunks: { any }, spec: any, prism: boolean): (MeshPart, any)
	local mesh = AssetService:CreateEditableMesh()
	if mesh == nil then
		error(NO_MEMORY, 0)
	end
	-- A device allows only a handful of meshes that can still grow, but hundreds of fixed ones.
	local fixed: any = nil
	local ok, result = pcall(function()
		for _, use in spec.Use do
			addChunk(mesh, data, chunks[math.abs(use)], use < 0, spec.Centre, prism)
		end
		fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
		if fixed == nil then
			error(NO_MEMORY, 0)
		end
		return AssetService:CreateMeshPartAsync(Content.fromObject(fixed), { CollisionFidelity = Enum.CollisionFidelity.Box })
	end)
	mesh:Destroy()
	if not ok then
		if fixed then
			fixed:Destroy()
		end
		error(result, 0)
	end
	return result, fixed
end

local function scrap(pieces: { Piece })
	for _, piece in pieces do
		piece.Part:Destroy()
		piece.Mesh:Destroy()
	end
end

-- From the server when playing; straight from the library in Edit mode and on the server (tests).
local function fetch(id: string): any
	if RunService:IsClient() and RunService:IsRunning() then
		for attempt = 1, 3 do
			local body, err = require(script.Parent.CombatNet).GetBody(id)
			if body then
				return body
			elseif attempt == 3 or err == "NotFound" then
				error(`could not fetch the body ({err})`, 0)
			end
			task.wait(attempt)
		end
	end
	return (require :: any)((game:GetService("ServerScriptService") :: any).Combat.BodyLibrary).Get(id)
end

-- Robot parts are small and wanted many at a time: their data (still packed) is kept, and the next few in line are
-- fetched together.
local sources: { [string]: any } = {}
local fetching: { [string]: boolean } = {}
local AT_ONCE = 5

local function sourceOf(id: string): any
	if part(id) == nil then
		return fetch(id)
	end
	local name = (string.gsub(string.gsub(id, "_PrismLite$", "_Lite"), "_Prism$", ""))
	while fetching[name] do
		task.wait()
	end
	if sources[name] == nil then
		fetching[name] = true
		local ok, result = pcall(fetch, name)
		fetching[name] = nil
		if not ok or result == nil then
			error(result or "not found", 0)
		end
		sources[name] = result
	end
	return sources[name]
end

local function fetchAhead()
	for i = #queue, math.max(1, #queue - AT_ONCE + 1), -1 do
		local id = queue[i]
		if part(id) then
			task.spawn(pcall, sourceOf, id) -- if this fails, building it tries again and says so
		end
	end
end

-- Standing up straight, in studs at scale 1.
local function height(joints: { [string]: Vector3 }, pieces: { Piece }): number
	local top = 0
	for _, piece in pieces do
		if piece.Joint == "Head" then
			top = math.max(top, piece.Centre.Y + piece.Size.Y / 2)
		end
	end
	return joints.Hips.Y + joints.Torso.Y + joints.Head.Y + top
end

local function build(id: string): Body
	local source = sourceOf(id)
	local own = part(id)
	local prismatic = own ~= nil and string.find(id, "_Prism") ~= nil
	local data = EncodingService:DecompressBuffer(source.Data, Enum.CompressionAlgorithm.Zstd)
	local pieces: { Piece } = {}
	sliceStart = os.clock()
	local ok, err = pcall(function()
		for _, m in source.Meshes do
			local look = if own then nil else source.Looks[m.Group] -- PartMeshes paints the parts
			local glows = typeof(look) == "Color3"
			local finish = if own then FINISHES.Painted elseif glows then nil else FINISHES[look]
			local part, mesh = buildPart(data, source.Chunks, m, prismatic and (m.Group == "paint" or m.Group == "base" or m.Group == "accent"))
			breathe()
			table.insert(pieces, { Joint = m.Joint, Group = m.Group, Centre = m.Centre, Size = m.Size, Part = part, Mesh = mesh })
			part.Name = m.Joint .. "_" .. m.Group
			part.Size = m.Size
			part.Material = if finish then finish.Material else Enum.Material.Neon
			part.Reflectance = if finish then finish.Reflectance else 0
			part.CastShadow = not glows
			part.Color = if glows then look else Color3.new(1, 1, 1)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end)
	if not ok then
		scrap(pieces)
		error(err, 0)
	end
	return {
		Joints = source.Joints, Height = if own then 0 else height(source.Joints, pieces), Glow = if own then nil else source.Looks.glow,
		Looks = if own then PartIndex[own] else source.Looks, Pieces = pieces, Triangles = source.Triangles, Users = 0, Used = os.clock(),
	} :: any
end

-- Lets go of the longest unused bodies beyond `keep`, and of unused parts beyond the budget (all of them for keep 0).
-- Returns how many went.
local function tidy(keep: number, spare: string?): number
	local idle, loose = {}, {}
	for id, body in bodies do
		if body.Users <= 0 and id ~= spare then
			table.insert(if part(id) then loose else idle, id)
		end
	end
	table.sort(idle, function(a, b)
		return bodies[a].Used > bodies[b].Used
	end)
	local gone = 0
	local function drop(id: string)
		local body = bodies[id]
		bodies[id] = nil
		scrap(body.Pieces)
		gone += 1
	end
	for i = #idle, math.max(keep, 0) + 1, -1 do
		drop(idle[i])
	end
	local total = MeshRobots.Triangles()
	if #loose > 0 and (keep <= 0 or total > MeshRobots.Budget) then
		table.sort(loose, function(a, b)
			return bodies[a].Used < bodies[b].Used
		end)
		for _, id in loose do
			if keep > 0 and total <= MeshRobots.Budget then
				break
			end
			total -= bodies[id].Triangles
			drop(id)
		end
	end
	return gone
end

function MeshRobots.Hold(id: string, holder: Instance)
	local body = bodies[id]
	if body == nil then
		return
	end
	body.Users += 1
	body.Used = os.clock()
	holder.Destroying:Once(function()
		body.Users -= 1
		body.Used = os.clock()
	end)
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

-- One body at a time, the latest wish first (scrolling through a menu asks for many).
local function work()
	working = true
	while #queue > 0 do
		fetchAhead()
		local id = table.remove(queue) :: string
		local wanted = ahead[id] == true
		for _, w in waiting[id] do
			wanted = wanted or w.Wanted == nil or w.Wanted()
		end
		building = id
		if wanted and MeshRobots.Supported() then
			tidy(MeshRobots.Keep)
			local ok, result = pcall(build, id)
			while not ok and result == NO_MEMORY and tidy(0) > 0 do -- worn ones stay; a retry needs the room at once
				task.wait()
				ok, result = pcall(build, id)
			end
			if ok then
				bodies[id] = result
				tidy(MeshRobots.Keep, id)
			else
				failed[id] = true
				warn(`[MeshRobots] {id} keeps its original look: {result}`)
				task.delay(if result == NO_MEMORY then 10 else 60, function()
					failed[id] = nil -- it may have been the connection, or memory
				end)
			end
		end
		building = nil
		ahead[id] = nil
		local list = waiting[id]
		waiting[id] = nil :: any
		for _, w in list do
			task.spawn(w.Thread, bodies[id])
		end
	end
	working = false
end

function MeshRobots.Load(id: string, wanted: (() -> boolean)?): Body?
	if bodies[id] or not MeshRobots.Has(id) then
		return MeshRobots.Get(id)
	end
	ahead[id] = nil
	local entry = { Thread = coroutine.running(), Wanted = wanted }
	if waiting[id] then
		table.insert(waiting[id], entry)
		local at = table.find(queue, id)
		if at then
			table.insert(queue, table.remove(queue, at) :: string)
		end
	else
		waiting[id] = { entry }
		table.insert(queue, id)
	end
	if not working then
		task.defer(work)
		working = true
	end
	return coroutine.yield()
end

function MeshRobots.Preload(ids: { string })
	for _, id in ids do
		if bodies[id] == nil and waiting[id] == nil and MeshRobots.Has(id) then
			waiting[id] = {}
			ahead[id] = true
			table.insert(queue, 1, id)
		end
	end
	if #queue > 0 and not working then
		working = true
		task.defer(work)
	end
end

return MeshRobots
