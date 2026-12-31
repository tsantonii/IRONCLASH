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
	  MeshRobots.Works()                  false: switched off, or this game can't make meshes
	  MeshRobots.Triangles() -> number    in all the bodies that are loaded
	  MeshRobots.Decode(data, at)         one chunk's numbers (pure, for tests)
]]

local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local RunService = game:GetService("RunService")

local Index = require(script.Index)
local PartIndex = require(script.PartIndex)
local RobotClearance = require(script.Parent.RobotClearance)

export type Piece = { Joint: string, Group: string, Centre: Vector3, Size: Vector3, Part: MeshPart, Mesh: any }
export type Body = { Joints: { [string]: Vector3 }, Looks: any, Glow: Color3, Pieces: { Piece }, Triangles: number, Height: number, Users: number, Used: number, Shape: RobotClearance.Shape? }

local MeshRobots = {
	Enabled = true,
	Keep = 6, -- unused bodies kept ready (a campaign page has five); the longest unused goes first
	Limit = 140000, -- triangles in all bodies together. A client allows 60,000 to 140,000, by its free memory: learned
	Comfort = 60000, -- unused bodies only stay ready while everything together is below this
	OnShort = {} :: { () -> boolean }, -- asked in turn when a body that matters doesn't fit: give one up? (Companions)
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

-- Can robots wear models here at all (as far as anybody knows yet)?
function MeshRobots.Works(): boolean
	return MeshRobots.Enabled and supported ~= false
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

-- A boot is modelled onto its shin, but as shells of its own. Finds the triangles of those, so that the boot becomes a
-- piece that turns at the ankle ("FootL", "FootR"; its places stay measured from the knee, like the shin's).
-- verts in studs from the knee. Returns which triangles, and how many. Pure, for tests.
local BOOT_LOW, BOOT_HIGH = -0.83, -0.7 -- a shell that reaches below the one and stays below the other
function MeshRobots.Boot(verts: { Vector3 }, faces: { { number } }): ({ boolean }, number)
	local group = table.create(#verts)
	local at: { [Vector3]: number } = {}
	local function find(a: number): number
		while group[a] ~= a do
			group[a] = group[group[a]]
			a = group[a]
		end
		return a
	end
	for i, v in verts do
		local same = at[v]
		group[i] = if same then find(same) else i
		at[v] = at[v] or i
	end
	for _, f in faces do
		local a = find(f[1])
		group[find(f[2])] = a
		group[find(f[3])] = a
	end
	local low, high = {}, {}
	for i, v in verts do
		local g = find(i)
		low[g] = math.min(low[g] or math.huge, v.Y)
		high[g] = math.max(high[g] or -math.huge, v.Y)
	end
	local list, count = table.create(#faces, false), 0
	for i, f in faces do
		local g = find(f[1])
		if low[g] < BOOT_LOW and high[g] < BOOT_HIGH then
			list[i] = true
			count += 1
		end
	end
	return list, count
end

type Cut = { Boot: boolean, Of: { [number]: { boolean } } } -- take only the boot, or everything but

-- A shin's mesh as one or two pieces: { { Joint, Centre, Size, Cut? } }.
local function cut(data: buffer, chunks: { any }, spec: any): { any }
	local side = string.match(spec.Joint, "^Shin([LR])$")
	if side == nil then
		return { { Joint = spec.Joint, Centre = spec.Centre, Size = spec.Size } }
	end
	local of: { [number]: { boolean } } = {}
	local boot, all = 0, 0
	local box: { [boolean]: { Vector3 } } = { [true] = { Vector3.one * 99, Vector3.one * -99 }, [false] = { Vector3.one * 99, Vector3.one * -99 } }
	for _, use in spec.Use do
		local chunk = chunks[math.abs(use)]
		local verts, _, _, faces = MeshRobots.Decode(data, chunk.At)
		local half = chunk.Size / 2
		local flip = Vector3.new(if use < 0 then -1 else 1, 1, 1)
		for i, v in verts do
			verts[i] = (chunk.Centre + v * half) * flip
		end
		local list, count = MeshRobots.Boot(verts, faces)
		of[math.abs(use)] = list
		boot += count
		all += #faces
		for i, f in faces do
			local b = box[list[i]]
			for k = 1, 3 do
				b[1], b[2] = b[1]:Min(verts[f[k]]), b[2]:Max(verts[f[k]])
			end
		end
		breathe()
	end
	if boot == 0 or boot == all then
		return { { Joint = if boot == 0 then spec.Joint else "Foot" .. side, Centre = spec.Centre, Size = spec.Size } }
	end
	local out = {}
	for _, foot in { false, true } do
		local b = box[foot]
		table.insert(out, { Joint = if foot then "Foot" .. side else spec.Joint, Centre = (b[1] + b[2]) / 2, Size = b[2] - b[1], Cut = { Boot = foot, Of = of } })
	end
	return out
end

-- Adds one chunk to a mesh; mirrored: the same thing for the other side of the body. `shape`, `joint`: what the body fills
-- there (RobotClearance) grows with it.
local function addChunk(mesh: EditableMesh, data: buffer, chunk: any, mirrored: boolean, centre: Vector3, prism: boolean, only: { boolean }?, boot: boolean?, shape: RobotClearance.Shape?, joint: string)
	local verts, normals, colors, faces = MeshRobots.Decode(data, chunk.At)
	local used: { boolean }? = nil
	if only then -- the vertices of the other half would count towards this one's size
		local mine, kept = table.create(#verts, false), {}
		for i, f in faces do
			if only[i] == boot then
				table.insert(kept, f)
				mine[f[1]], mine[f[2]], mine[f[3]] = true, true, true
			end
		end
		faces, used = kept, mine
	end
	local flip = Vector3.new(if mirrored then -1 else 1, 1, 1)
	local half = chunk.Size / 2
	local v, n, c = table.create(#verts), table.create(#normals), table.create(#colors)
	local places = table.create(#verts, Vector3.zero)
	local hues = if prism then table.create(#verts, 0) else nil
	for i, p in verts do
		if used and not used[i] then
			v[i] = 0
			continue
		end
		local at = (chunk.Centre + p * half) * flip
		places[i] = at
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
	if shape then
		RobotClearance.Add(shape, joint, places, faces, mirrored, breathe)
	end
end

-- Devices give editable meshes a fixed amount of memory (a desktop: about a dozen whole robots, measured 2026-12-22).
local NO_MEMORY = "no memory left for meshes"

-- This device has less than we thought: what is loaded, and as much of the next one as was made. Other programs may
-- have taken the memory only for a while, so later it tries for a little more again.
local HOPE_SECONDS = 90
local made = 0
local most, learned = MeshRobots.Limit, nil :: { Limit: number, At: number }?
local function learn()
	MeshRobots.Limit = math.min(MeshRobots.Limit, math.max(MeshRobots.Triangles() + made, 12000))
	learned = { Limit = MeshRobots.Limit, At = os.clock() }
end

local function hope()
	if learned and learned.Limit == MeshRobots.Limit and os.clock() - learned.At > HOPE_SECONDS then
		MeshRobots.Limit = math.min(MeshRobots.Limit * 1.2, most)
		learned = if MeshRobots.Limit < most then { Limit = MeshRobots.Limit, At = os.clock() } else nil
	end
end

local function buildPart(data: buffer, chunks: { any }, spec: any, half: any, prism: boolean, shape: RobotClearance.Shape?): (MeshPart, any)
	local mesh = AssetService:CreateEditableMesh()
	if mesh == nil then
		learn()
		error(NO_MEMORY, 0)
	end
	-- A device allows only a handful of meshes that can still grow, but hundreds of fixed ones.
	local fixed: any = nil
	local ok, result = pcall(function()
		for _, use in spec.Use do
			local by: Cut? = half.Cut
			addChunk(mesh, data, chunks[math.abs(use)], use < 0, half.Centre, prism, if by then by.Of[math.abs(use)] else nil, if by then by.Boot else nil, shape, half.Joint)
		end
		fixed = AssetService:CreateEditableMeshAsync(Content.fromObject(mesh), { FixedSize = true })
		if fixed == nil then
			learn()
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

local makeRoom: (number) -> boolean -- below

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
	if not makeRoom(source.Triangles) then
		error(NO_MEMORY, 0)
	end
	local own = part(id)
	local prismatic = own ~= nil and string.find(id, "_Prism") ~= nil
	local data = EncodingService:DecompressBuffer(source.Data, Enum.CompressionAlgorithm.Zstd)
	local pieces: { Piece } = {}
	-- (cracks and blotches lie on a part, and what grows on one is small)
	local shape: RobotClearance.Shape? = if string.match(id, "_Crack$") or string.match(id, "_Patch$") or string.match(id, "^Extra_") then nil else {}
	sliceStart = os.clock()
	made = 0
	local ok, err = pcall(function()
		for _, m in source.Meshes do
			local look = if own then nil else source.Looks[m.Group] -- PartMeshes paints the parts
			local glows = typeof(look) == "Color3"
			local finish = if own then FINISHES.Painted elseif glows then nil else FINISHES[look]
			for _, use in m.Use do
				made += source.Chunks[math.abs(use)].Triangles
			end
			for _, half in cut(data, source.Chunks, m) do
				local part, mesh = buildPart(data, source.Chunks, m, half, prismatic and (m.Group == "paint" or m.Group == "base" or m.Group == "accent"), shape)
				breathe()
				table.insert(pieces, { Joint = half.Joint, Group = m.Group, Centre = half.Centre, Size = half.Size, Part = part, Mesh = mesh })
				part.Name = half.Joint .. "_" .. m.Group
				part.Size = half.Size
				part.Material = if finish then finish.Material else Enum.Material.Neon
				part.Reflectance = if finish then finish.Reflectance else 0
				part.CastShadow = not glows
				part.Color = if glows then look else Color3.new(1, 1, 1)
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
	end)
	if not ok then
		scrap(pieces)
		error(err, 0)
	end
	return {
		Joints = source.Joints, Height = if own then 0 else height(source.Joints, pieces), Glow = if own then nil else source.Looks.glow,
		Looks = if own then PartIndex[own] else source.Looks, Pieces = pieces, Triangles = source.Triangles, Users = 0, Used = os.clock(), Shape = shape,
	} :: any
end

-- Lets go of the longest unused bodies beyond `keep` (0: of unused parts too, which otherwise stay while there is room).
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
	if keep <= 0 then
		for _, id in loose do
			drop(id)
		end
	end
	return gone
end

local function inUse(): number
	local total = 0
	for _, body in bodies do
		total += if body.Users > 0 then body.Triangles else 0
	end
	return total
end

-- Lets go of the longest unused bodies until this many triangles fit; false (and nothing changed) when they can't.
function makeRoom(need: number): boolean
	hope()
	if inUse() + need > MeshRobots.Limit then
		return false
	end
	local idle, total = {}, need
	for id, body in bodies do
		total += body.Triangles
		if body.Users <= 0 then
			table.insert(idle, id)
		end
	end
	table.sort(idle, function(a, b)
		return bodies[a].Used < bodies[b].Used
	end)
	for _, id in idle do
		if total <= math.min(MeshRobots.Limit, MeshRobots.Comfort) then
			break
		end
		total -= bodies[id].Triangles
		scrap(bodies[id].Pieces)
		bodies[id] = nil
	end
	return true
end

-- Is there room for this many triangles without taking anything from a robot in sight?
function MeshRobots.Room(need: number): boolean
	hope()
	return MeshRobots.Enabled and inUse() + need < MeshRobots.Limit
end

-- Everything that nobody uses leaves at once (tests).
function MeshRobots.Clear(): number
	return tidy(0)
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
		local wanted, matters = ahead[id] == true, false
		for _, w in waiting[id] do
			if w.Wanted == nil or w.Wanted() then
				wanted = true
				matters = matters or not w.Humble
			end
		end
		building = id
		if wanted and MeshRobots.Supported() then
			tidy(MeshRobots.Keep)
			local ok, result = pcall(build, id)
			while not ok and result == NO_MEMORY and matters do -- worn ones stay, unless a less important robot gives way
				local gone = tidy(0) > 0
				if not gone then
					for _, giveUp in MeshRobots.OnShort do
						gone = gone or giveUp()
					end
				end
				if not gone then
					break
				end
				task.wait()
				ok, result = pcall(build, id)
			end
			if ok then
				bodies[id] = result
				tidy(MeshRobots.Keep, id)
			elseif matters or result ~= NO_MEMORY then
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

-- humble: background robots; they never push another one out.
function MeshRobots.Load(id: string, wanted: (() -> boolean)?, humble: boolean?): Body?
	if bodies[id] or not MeshRobots.Has(id) then
		return MeshRobots.Get(id)
	end
	ahead[id] = nil
	local entry = { Thread = coroutine.running(), Wanted = wanted, Humble = humble == true }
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
