--!strict
--!native
--!optimize 2
-- ModelProbe: measures modelled robots, for tests and for looking for faults in the models and animations.
-- Edit mode or a playtest; needs EditableMesh.
--
--   local rig = Probe.dress(visual, options?)      a robot wearing its models, moved by hand, without life or springs
--   local body = Probe.solid(rig)                  what every joint of it fills: { [joint] = Solid }
--   Probe.sweep(rig, "Jab", fn, options?)          plays a move and calls fn(time, world) every sample
--   Probe.deepest(body, world, scale, "ForearmL", "Torso") -> depth, point    how far one limb goes into another, studs at
--                                                  scale 1 (0 = not at all). Exact to about a twelfth of a stud
--   Probe.lowest(body, world, joints?) -> y        the lowest point of the robot
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = ReplicatedStorage.Shared.Combat
local RobotRig = require(Combat.RobotRig) :: any
local MeshRobots = require(Combat.MeshRobots) :: any
local PartMeshes = require(ReplicatedStorage.Shared.PartMeshes) :: any
local PartIndex = require(Combat.MeshRobots.PartIndex) :: any

local Probe = {}

local CELL = 0.08
local SPACING = 0.13 -- between the points a limb is felt with

export type Solid = { Low: Vector3, X: number, Y: number, Z: number, Deep: buffer, Points: { Vector3 }, Middle: Vector3, Radius: number }

local CATEGORIES = { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" }
Probe.Joints = { "Hips", "Torso", "Head", "UpperArmL", "UpperArmR", "ForearmL", "ForearmR", "ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR" }

-- A robot made of one line of parts ("Apex"), or of five: { Skeleton = "Mk1", Shell = "Tide", ... }.
function Probe.looks(line: any, more: any?): any
	local looks = {}
	for _, category in CATEGORIES do
		local id = category .. "_" .. (if type(line) == "table" then line[category] or "Mk1" else line)
		looks[category] = { DefinitionId = if PartIndex[id] then id else category .. "_Mk1", Rarity = "Epic", Condition = 90, Seed = 5 }
		for key, value in more or {} do
			looks[category][key] = value
		end
	end
	return looks
end

function Probe.dress(visual: any, options: any?): any
	local o = options or {}
	if visual.Character then
		assert(MeshRobots.Load(visual.Character), visual.Character)
	else
		local set = PartMeshes.request(visual, o.Lite == true)
		assert(set and PartMeshes.load(set), "no models")
	end
	local rig = RobotRig.new(visual, { Scale = 1, Parent = o.Parent or Instance.new("Folder"), Direct = true, Detail = if o.Lite then 0.8 else 1, Heavy = o.Heavy, Name = o.Name })
	rig._motion.Calm = o.Calm ~= false
	return rig
end

----------------------------------------------------------------------

local function solidOf(skins: { any }): Solid?
	-- all its triangles, in the joint's space
	local low, high = Vector3.one * 1e6, Vector3.one * -1e6
	local pieces = {}
	for _, skin in skins do
		local mesh, offset: CFrame, grow = skin.Mesh, skin.Offset, skin.Grow or 1
		local at: { [number]: Vector3 } = {}
		for _, v in mesh:GetVertices() do
			local p = offset * (mesh:GetPosition(v) * grow)
			at[v] = p
			low, high = low:Min(p), high:Max(p)
		end
		local list = {}
		for _, face in mesh:GetFaces() do
			local v = mesh:GetFaceVertices(face)
			table.insert(list, at[v[1]])
			table.insert(list, at[v[2]])
			table.insert(list, at[v[3]])
		end
		table.insert(pieces, list)
	end
	if #pieces == 0 then
		return nil
	end
	low -= Vector3.one * (CELL * 1.5)
	local nx, ny, nz = math.ceil((high.X - low.X) / CELL) + 2, math.ceil((high.Y - low.Y) / CELL) + 2, math.ceil((high.Z - low.Z) / CELL) + 2
	local deep = buffer.create(nx * ny * nz)
	local ox, oy, oz = low.X + 0.0137, low.Y + 0.0091, low.Z
	for _, list in pieces do -- each piece: where lines along Z go in and come out
		local columns: { [number]: { number } } = {}
		for i = 1, #list, 3 do
			local a, b, c = list[i], list[i + 1], list[i + 2]
			local ax, ay, bx, by, cx, cy = a.X, a.Y, b.X, b.Y, c.X, c.Y
			local area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
			if math.abs(area) < 1e-9 then
				continue
			end
			local sign = if area > 0 then -1 else 1 -- facing +Z = the way out
			for ix = math.max(0, math.ceil((math.min(ax, bx, cx) - ox) / CELL)), math.min(nx - 1, math.floor((math.max(ax, bx, cx) - ox) / CELL)) do
				local x = ox + ix * CELL
				for iy = math.max(0, math.ceil((math.min(ay, by, cy) - oy) / CELL)), math.min(ny - 1, math.floor((math.max(ay, by, cy) - oy) / CELL)) do
					local y = oy + iy * CELL
					local u = ((bx - x) * (cy - y) - (cx - x) * (by - y)) / area
					local v = ((cx - x) * (ay - y) - (ax - x) * (cy - y)) / area
					local w = 1 - u - v
					if u >= 0 and v >= 0 and w >= 0 then
						local key = ix + iy * nx
						local column = columns[key]
						if column == nil then
							column = {}
							columns[key] = column
						end
						-- the sign rides along in the number: sorted by where, read by which way
						table.insert(column, math.round((u * a.Z + v * b.Z + w * c.Z - oz) * 4096) * 4 + (if sign > 0 then 1 else 0))
					end
				end
			end
		end
		for key, column in columns do
			table.sort(column)
			local sum = 0
			for _, c in column do
				sum += if c % 4 == 1 then 1 else -1
			end
			if sum ~= 0 then
				continue -- an open edge: nothing to be said here
			end
			local inside, from = 0, 0
			for _, c in column do
				local z = (c // 4) / 4096
				if c % 4 == 1 then
					inside += 1
					if inside == 1 then
						from = z
					end
				else
					inside -= 1
					if inside == 0 then
						for iz = math.max(0, math.ceil(from / CELL)), math.min(nz - 1, math.floor(z / CELL)) do
							buffer.writeu8(deep, key + iz * nx * ny, 255)
						end
					end
				end
			end
		end
	end
	-- How deep: the way to the nearest free cell, in thirds of a cell.
	local steps = {}
	for dz = -1, 0 do
		for dy = -1, 1 do
			for dx = -1, 1 do
				local back = dz < 0 or (dy < 0 or (dy == 0 and dx < 0))
				if back then
					local n = math.abs(dx) + math.abs(dy) + math.abs(dz)
					table.insert(steps, { dx + dy * nx + dz * nx * ny, if n == 1 then 3 elseif n == 2 then 4 else 5 })
				end
			end
		end
	end
	local count = nx * ny * nz
	for pass = 1, 2 do
		for n = if pass == 1 then 0 else count - 1, if pass == 1 then count - 1 else 0, if pass == 1 then 1 else -1 do
			local d = buffer.readu8(deep, n)
			if d > 0 then
				for _, s in steps do
					local at = if pass == 1 then n + s[1] else n - s[1]
					if at >= 0 and at < count then
						d = math.min(d, buffer.readu8(deep, at) + s[2])
					end
				end
				buffer.writeu8(deep, n, d)
			end
		end
	end
	local solid: Solid = { Low = low, X = nx, Y = ny, Z = nz, Deep = deep, Points = {}, Middle = Vector3.zero, Radius = 0 }
	-- Points on what can be seen of it.
	local taken: { [Vector3]: boolean } = {}
	local function feel(p: Vector3)
		local key = Vector3.new(math.round(p.X / SPACING), math.round(p.Y / SPACING), math.round(p.Z / SPACING))
		if not taken[key] and Probe.at(solid, p) < CELL * 1.7 then
			taken[key] = true
			table.insert(solid.Points, p)
		end
	end
	for _, list in pieces do
		for i = 1, #list, 3 do
			local a, b, c = list[i], list[i + 1], list[i + 2]
			local n = math.clamp(math.ceil(math.max((a - b).Magnitude, (b - c).Magnitude, (c - a).Magnitude) / SPACING), 1, 40)
			for u = 0, n do
				for v = 0, n - u do
					feel(a + (b - a) * (u / n) + (c - a) * (v / n))
				end
			end
		end
	end
	local least, most = Vector3.one * 1e6, Vector3.one * -1e6
	for _, p in solid.Points do
		least, most = least:Min(p), most:Max(p)
	end
	solid.Middle = (least + most) / 2
	for _, p in solid.Points do
		solid.Radius = math.max(solid.Radius, (p - solid.Middle).Magnitude)
	end
	return solid
end

-- How far a point is inside a solid, in studs; 0 outside.
function Probe.at(s: Solid, p: Vector3): number
	local x, y, z = math.round((p.X - s.Low.X) / CELL), math.round((p.Y - s.Low.Y) / CELL), math.round((p.Z - s.Low.Z) / CELL)
	if x < 0 or y < 0 or z < 0 or x >= s.X or y >= s.Y or z >= s.Z then
		return 0
	end
	return buffer.readu8(s.Deep, x + (y + z * s.Y) * s.X) * (CELL / 3)
end

function Probe.solid(rig: any, only: ((any) -> boolean)?): { [string]: Solid }
	local by: { [string]: { any } } = {}
	for _, skin in rig._skin do
		if only == nil or only(skin) then
			by[skin.Joint] = by[skin.Joint] or {}
			table.insert(by[skin.Joint], skin)
		end
	end
	local out: { [string]: Solid } = {}
	for joint, skins in by do
		out[joint] = solidOf(skins) :: Solid
	end
	return out
end

function Probe.deepest(body: { [string]: Solid }, world: { [string]: CFrame }, scale: number, a: string, b: string): (number, Vector3)
	local sa, sb = body[a], body[b]
	if sa == nil or sb == nil then
		return 0, Vector3.zero
	end
	local ca, cb = world[a], world[b]
	if (ca * (sa.Middle * scale) - cb * (sb.Middle * scale)).Magnitude > (sa.Radius + sb.Radius) * scale then
		return 0, Vector3.zero
	end
	local best, where = 0, Vector3.zero
	for turn = 1, 2 do
		local from, to = if turn == 1 then sa else sb, if turn == 1 then sb else sa
		local cf = (if turn == 1 then cb else ca):ToObjectSpace(if turn == 1 then ca else cb)
		cf = cf.Rotation + cf.Position / scale
		for _, p in from.Points do
			local d = Probe.at(to, cf * p)
			if d > best then
				best, where = d, (if turn == 1 then ca else cb) * (p * scale)
			end
		end
	end
	return best, where
end

function Probe.lowest(body: { [string]: Solid }, world: { [string]: CFrame }, scale: number, joints: { string }?): (number, string)
	local low, which = math.huge, ""
	for _, joint in joints or Probe.Joints do
		local s = body[joint]
		if s and (world[joint] * (s.Middle * scale)).Y - s.Radius * scale < low then
			for _, p in s.Points do
				local y = (world[joint] * (p * scale)).Y
				if y < low then
					low, which = y, joint
				end
			end
		end
	end
	return low, which
end

-- Plays a move from the stance (Fade = 0: from its first pose) at 60 steps a second; fn sees every `every`th.
function Probe.sweep(rig: any, name: string, fn: (number, { [string]: CFrame }) -> (), options: any?)
	local o = options or {}
	rig:Play("Idle", { Fade = 0 })
	rig:Step(1)
	rig:Step(1 / 60)
	rig:Play(name, { Fade = o.Fade })
	local length = math.min(o.Seconds or rig:MoveLength(name), 8)
	local every = o.Every or 3
	for i = 1, math.ceil(length * 60) + (o.After or 0) do
		rig:Step(1 / 60)
		if i % every == 0 then
			fn(i / 60, rig._world)
		end
	end
end

-- Takes the meshes off a probe rig's own drawing: it still moves its joints, which is all that is measured.
function Probe.bare(rig: any)
	rig._decor = {}
	rig._parts = {}
	for _, joint in rig._joints do
		table.insert(rig._parts, joint.Part)
	end
	table.clear(rig._cframes)
end

-- Limbs that have no business in one another.
Probe.Apart = {
	{ "ForearmL", "Torso" }, { "ForearmR", "Torso" }, { "ForearmL", "Head" }, { "ForearmR", "Head" }, { "ForearmL", "ForearmR" }, { "ForearmL", "Hips" }, { "ForearmR", "Hips" },
	{ "ForearmL", "ThighL" }, { "ForearmR", "ThighR" }, { "UpperArmL", "Head" }, { "UpperArmR", "Head" }, { "ThighL", "ThighR" }, { "ShinL", "ShinR" }, { "FootL", "FootR" }, { "ShinL", "FootR" }, { "ShinR", "FootL" },
	{ "Torso", "ThighL" }, { "Torso", "ThighR" },
}

-- Plays these moves and gathers { [pair or "Floor"] = { Worst, Move, At, Bad = samples deeper than `limit` } }, and the
-- number of samples.
function Probe.clips(rig: any, body: { [string]: Solid }, moves: { string }, options: any?): ({ [string]: any }, number)
	local o = options or {}
	local limit = o.Limit or 0.12
	local found: { [string]: any } = {}
	local samples = 0
	local function note(key: string, depth: number, move: string, t: number)
		local f = found[key]
		if f == nil then
			f = { Worst = 0, Move = "", At = 0, Bad = 0 }
			found[key] = f
		end
		if depth > limit then
			f.Bad += 1
		end
		if depth > f.Worst then
			f.Worst, f.Move, f.At = depth, move, t
		end
	end
	for _, move in moves do
		Probe.sweep(rig, move, function(t, world)
			samples += 1
			for _, pair in o.Pairs or Probe.Apart do
				local depth = Probe.deepest(body, world, rig.Scale, pair[1], pair[2])
				if depth > 0 then
					note(pair[1] .. "/" .. pair[2], depth, move, t)
				end
			end
			local low, joint = Probe.lowest(body, world, rig.Scale)
			note("Floor", -low, move .. " " .. joint, t)
		end, { Every = o.Every or 5, Seconds = o.Seconds or 5 })
	end
	return found, samples
end

-- Several robots' findings together, and as text: the worst `n` of each kind.
function Probe.gather(total: { [string]: any }, found: { [string]: any }, who: string)
	for key, f in found do
		local all = total[key] or { Worst = 0, Bad = 0, List = {} }
		total[key] = all
		all.Bad += f.Bad
		all.Worst = math.max(all.Worst, f.Worst)
		table.insert(all.List, { Worst = f.Worst, Text = string.format("%s.%s %.2f@%.1f(%d)", who, f.Move, f.Worst, f.At, f.Bad) })
	end
end

function Probe.text(total: { [string]: any }, n: number): string
	local lines = {}
	for key, all in total do
		table.sort(all.List, function(a, b)
			return a.Worst > b.Worst
		end)
		local worst = {}
		for i = 1, math.min(n, #all.List) do
			worst[i] = all.List[i].Text
		end
		table.insert(lines, string.format("%s max %.2f, bad %d | %s", key, all.Worst, all.Bad, table.concat(worst, "; ")))
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Smoothness

local FELT: { [string]: { any } } = {
	FistL = { "ForearmL", Vector3.new(0, -1.1, 0) }, FistR = { "ForearmR", Vector3.new(0, -1.1, 0) }, Head = { "Head", Vector3.new(0, 1, 0) },
	FootL = { "FootL", Vector3.new(0, -1.1, -0.5) }, FootR = { "FootR", Vector3.new(0, -1.1, -0.5) }, KneeL = { "ShinL", Vector3.zero },
	KneeR = { "ShinR", Vector3.zero }, Hips = { "Hips", Vector3.zero },
}

-- One frame of a robot, for `spikes`.
function Probe.frame(rig: any): { [string]: Vector3 }
	local out = {}
	for name, at in FELT do
		out[name] = (rig._world[at[1]] * (at[2] * rig.Scale)) / rig.Scale
	end
	return out
end

-- Where a point changes its speed at once, out of line with the frames around it: { { Much, Point, Frame, Around } }, in
-- studs per frame at 60 frames a second.
function Probe.spikes(frames: { { [string]: Vector3 } }, least: number): { any }
	local out = {}
	for name in FELT do
		local change = {}
		for i = 2, #frames - 1 do
			change[i] = (frames[i + 1][name] - 2 * frames[i][name] + frames[i - 1][name]).Magnitude
		end
		for i = 2, #frames - 1 do
			local around = 0
			for o = 2, 5 do
				around = math.max(around, change[i - o] or 0, change[i + o] or 0)
			end
			if change[i] > least and change[i] > around * 2.2 then
				table.insert(out, { Much = change[i], Point = name, Frame = i, Around = around })
			end
		end
	end
	table.sort(out, function(a, b)
		return a.Much > b.Much
	end)
	return out
end

-- Where a point shakes: pushed to and fro in five consecutive frames, each push at least `least` studs. (An impact or a
-- quick turn pushes back once or twice; that is no shaking.)
function Probe.trembles(frames: { { [string]: Vector3 } }, least: number): { any }
	local out = {}
	for name in FELT do
		local last, much, times = Vector3.zero, math.huge, 0
		for i = 2, #frames - 1 do
			local now = frames[i + 1][name] - 2 * frames[i][name] + frames[i - 1][name]
			if now.Magnitude > least and last:Dot(now) < 0 then
				times += 1
				much = math.min(much, now.Magnitude)
				if times >= 4 then
					table.insert(out, { Much = much, Point = name, Frame = i })
				end
			else
				times, much = 0, math.huge
			end
			last = now
		end
	end
	return out
end

return Probe
