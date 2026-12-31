--!strict
--[[
	RobotClearance
	Owner: Person 2 (Combat). Client-only visuals.

	Keeps the pieces of a modelled robot out of one another and out of the floor, whatever it wears and whatever it does.
	The moves were made on a plain rig; a thick chest plate or a wide gauntlet needs more room than that. So the shape of
	every model is read off its own triangles while it is built (MeshRobots), and RobotRig asks here, every frame:

	  Shape                     what one body fills, by joint: Cells (a coarse grid) and Hull (its outermost points)
	  RobotClearance.Add(shape, joint, verts, faces, mirrored, breathe)     adds one mesh to it, in the joint's space
	  local c = RobotClearance.new({ Shape })      a robot wearing these; cheap, the rest is worked out when first needed
	  c:Arm(side, upper, joints, fore, head) -> Vector3     how far the upper arm must turn (an axis times an angle, in the
	                                                        chest's space) for the forearm to lie on chest and head
	                                                        instead of in them; zero nearly always. The forearm itself
	                                                        turns by only Tilt of that
	  c:Crouch(thigh, ankle, up) -> number                  how close a hip may come to a planted ankle before its shin lies
	                                                        in the floor (lengths of the leg, height of the ankle)
	  c:Below(world, scale, floor) -> number                how far its lowest point is under the floor

	Everything is a smooth function of the pose, so it never makes a robot tremble.
]]

local RobotClearance = {}
RobotClearance.__index = RobotClearance

local CELL = 0.2 -- studs at scale 1
local HALF = CELL / 2
local BACK = 0.3
local SPAN, MID = 128, 64 -- cells are numbered on one grid around the joint, so that shapes can be laid over each other
local TOUCH = 0.02 -- this much is allowed: plates rest on each other
local MOST = 0.9 -- radians an arm gives way
local ROUNDS = 5
local FORWARD = 1.2 -- off the front of the chest an arm goes forward more than aside: a guard stays a guard
local TILT = 0.3 -- how much of the upper arm's extra turn the forearm takes; the rest it keeps its own way up
RobotClearance.Tilt = TILT
local FEELS = { ForearmL = true, ForearmR = true }
local SOLID = { Torso = true, Head = true, ForearmL = true, ForearmR = true }
local CAPE = -0.5 -- what hangs from the chest below here is cloth: it doesn't hold a lying robot up
local TAIL = 0.9 -- nor does what sticks out behind the hips

export type Shape = { [string]: { Cells: { [number]: boolean }, Hull: { Vector3 }, Far: { number } } }
type Field = { X: number, Y: number, Z: number, NX: number, NY: number, NZ: number, Value: { number }, Middle: Vector3, Radius: number }

local DIRECTIONS: { Vector3 } = {}
for x = -1, 1 do
	for y = -1, 1 do
		for z = -1, 1 do
			if x ~= 0 or y ~= 0 or z ~= 0 then
				table.insert(DIRECTIONS, Vector3.new(x, y, z).Unit)
			end
		end
	end
end

local function nothing() end

function RobotClearance.Add(shape: Shape, joint: string, verts: { Vector3 }, faces: { { number } }, mirrored: boolean, breathe: (() -> ())?)
	local pause = breathe or nothing
	local own = shape[joint]
	if own == nil then
		own = { Cells = {}, Hull = table.create(#DIRECTIONS, Vector3.zero), Far = table.create(#DIRECTIONS, -math.huge) }
		shape[joint] = own
	end
	-- The outermost points, for the floor.
	local hull, far = own.Hull, own.Far
	local least = if joint == "Torso" then CAPE else -math.huge
	local seen: { [number]: boolean } = {}
	for i, f in faces do
		for k = 1, 3 do
			local n = f[k]
			if seen[n] then
				continue
			end
			seen[n] = true
			local v = verts[n]
			if v.Y > least and not (joint == "Hips" and v.Z > TAIL) then
				for d, way in DIRECTIONS do
					local at = v:Dot(way)
					if at > far[d] then
						far[d], hull[d] = at, v
					end
				end
			end
		end
		if i % 60 == 0 then
			pause()
		end
	end
	if not SOLID[joint] then
		return
	end
	-- What it fills: lines along Z go in at one triangle and out at another.
	local columns: { [number]: { number } } = {}
	for i, f in faces do
		local a, b, c = verts[f[1]], verts[f[2]], verts[f[3]]
		local ax, ay, bx, by, cx, cy = a.X, a.Y, b.X, b.Y, c.X, c.Y
		local fromX, toX = math.ceil(math.min(ax, bx, cx) / CELL - 0.03), math.floor(math.max(ax, bx, cx) / CELL - 0.03)
		local fromY, toY = math.ceil(math.min(ay, by, cy) / CELL - 0.02), math.floor(math.max(ay, by, cy) / CELL - 0.02)
		if fromX <= toX and fromY <= toY then
			local area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
			if math.abs(area) > 1e-9 then
				local out = (area > 0) ~= mirrored -- it faces +Z: the way out
				for ix = fromX, toX do
					local x = (ix + 0.03) * CELL -- (a hair beside the middle: models like round numbers)
					for iy = fromY, toY do
						local y = (iy + 0.02) * CELL
						local u = ((bx - x) * (cy - y) - (cx - x) * (by - y)) / area
						local v = ((cx - x) * (ay - y) - (ax - x) * (cy - y)) / area
						if u >= 0 and v >= 0 and u + v <= 1 then
							local key = (ix + MID) + (iy + MID) * SPAN
							local list = columns[key]
							if list == nil then
								list = {}
								columns[key] = list
							end
							-- which way is kept in the last digit, so the list can be sorted as numbers
							table.insert(list, math.round((u * a.Z + v * b.Z + (1 - u - v) * c.Z) * 4096) * 2 + (if out then 1 else 0))
						end
					end
				end
			end
		end
		if i % 60 == 0 then
			pause()
		end
	end
	local cells = own.Cells
	local function fill(key: number, from: number, to: number)
		local first, last = math.ceil(from / CELL), math.floor(to / CELL)
		if first > last then -- a plate thinner than a cell
			first = math.round((from + to) / 2 / CELL)
			last = first
		end
		for iz = first, last do
			cells[key + (iz + MID) * SPAN * SPAN] = true
		end
	end
	for key, list in columns do
		table.sort(list)
		-- Armour has no back where it lies on the body: a side that is missing is taken to be BACK away.
		local depth, from = 0, 0
		for _, n in list do
			local z = (n // 2) / 4096
			if n % 2 == 0 then
				depth += 1
				if depth == 1 then
					from = z
				end
			elseif depth == 0 then
				fill(key, z - BACK, z)
			else
				depth -= 1
				if depth == 0 then
					fill(key, from, z)
				end
			end
		end
		if depth > 0 then
			fill(key, from, from + BACK)
		end
	end
	pause()
end

local function together(shapes: { Shape }, joint: string): { [number]: boolean }
	local all = {}
	for _, shape in shapes do
		if shape[joint] then
			for key in shape[joint].Cells do
				all[key] = true
			end
		end
	end
	return all
end

local function place(key: number): (number, number, number)
	return key % SPAN - MID, (key // SPAN) % SPAN - MID, key // (SPAN * SPAN) - MID
end

-- A grid of how deep every cell lies in the shape (below 0: how far outside).
local function field(cells: { [number]: boolean }): Field?
	if next(cells) == nil then
		return nil
	end
	local lx, ly, lz, hx, hy, hz = MID, MID, MID, -MID, -MID, -MID
	for key in cells do
		local x, y, z = place(key)
		lx, ly, lz, hx, hy, hz = math.min(lx, x), math.min(ly, y), math.min(lz, z), math.max(hx, x), math.max(hy, y), math.max(hz, z)
	end
	lx, ly, lz = lx - 2, ly - 2, lz - 2
	local nx, ny, nz = hx - lx + 3, hy - ly + 3, hz - lz + 3
	local count = nx * ny * nz
	local inside, outside = table.create(count, 0), table.create(count, 9)
	for key in cells do
		local x, y, z = place(key)
		local at = (x - lx) + (y - ly) * nx + (z - lz) * nx * ny + 1
		inside[at], outside[at] = 9, 0
	end
	local near, cost = {}, {}
	for z = -1, 0 do
		for y = -1, 1 do
			for x = -1, 1 do
				if z < 0 or y < 0 or (y == 0 and x < 0) then
					table.insert(near, x + y * nx + z * nx * ny)
					table.insert(cost, math.sqrt(x * x + y * y + z * z))
				end
			end
		end
	end
	for way = 1, -1, -2 do
		for n = if way == 1 then 1 else count, if way == 1 then count else 1, way do
			local a, b = inside[n], outside[n]
			for i, step in near do
				local at = n + step * way
				if a > 0 then
					a = math.min(a, (inside[at] or 0) + cost[i])
				else
					b = math.min(b, (outside[at] or 9) + cost[i])
				end
			end
			inside[n], outside[n] = a, b
		end
	end
	for n = 1, count do
		inside[n] = if inside[n] > 0 then (inside[n] - 0.5) * CELL else (0.5 - outside[n]) * CELL
	end
	local size = Vector3.new(hx - lx - 1, hy - ly - 1, hz - lz - 1) * CELL
	return {
		X = lx, Y = ly, Z = lz, NX = nx, NY = ny, NZ = nz, Value = inside,
		Middle = Vector3.new(lx + hx + 2, ly + hy + 2, lz + hz + 2) * HALF, Radius = size.Magnitude / 2,
	}
end

-- How deep a point is; nil when it is well outside.
local function deep(f: Field, p: Vector3): number?
	local x, y, z = p.X / CELL - f.X, p.Y / CELL - f.Y, p.Z / CELL - f.Z
	local ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
	local nx, nxy = f.NX, f.NX * f.NY
	if ix < 0 or iy < 0 or iz < 0 or ix >= nx - 1 or iy >= f.NY - 1 or iz >= f.NZ - 1 then
		return nil
	end
	x, y, z = x - ix, y - iy, z - iz
	local v = f.Value
	local n = ix + iy * nx + iz * nxy + 1
	local a = v[n] + (v[n + 1] - v[n]) * x
	local b = v[n + nx] + (v[n + nx + 1] - v[n + nx]) * x
	n += nxy
	local c = v[n] + (v[n + 1] - v[n]) * x
	local d = v[n + nx] + (v[n + nx + 1] - v[n + nx]) * x
	a += (b - a) * y
	c += (d - c) * y
	return a + (c - a) * z
end

-- The way out from there.
local EX, EY, EZ = Vector3.xAxis * CELL, Vector3.yAxis * CELL, Vector3.zAxis * CELL
local function outOf(f: Field, p: Vector3): Vector3
	local low = -2 * CELL
	local way = Vector3.new(
		(deep(f, p - EX) or low) - (deep(f, p + EX) or low),
		(deep(f, p - EY) or low) - (deep(f, p + EY) or low),
		(deep(f, p - EZ) or low) - (deep(f, p + EZ) or low)
	)
	return if way.Magnitude > 1e-4 then way.Unit else Vector3.zero
end

----------------------------------------------------------------------

type Feel = { Points: { Vector3 }, Deep: { number } } -- every cell of a forearm, and how deep in it that lies
type Worked = { Torso: Field?, Head: Field?, ForearmL: Feel, ForearmR: Feel, Reach: number }
-- Robots that wear the same share this.
local worked: { [Shape]: { [string]: Worked } } = setmetatable({}, { __mode = "k" }) :: any
local names: { [Shape]: number } = setmetatable({}, { __mode = "k" }) :: any
local nextName = 0

function RobotClearance.new(shapes: { Shape })
	local self = setmetatable({}, RobotClearance)
	self._shapes = shapes
	self._work = nil :: Worked?
	self._hulls = nil :: { [string]: { Points: { Vector3 }, Far: number } }?
	return self
end

function RobotClearance:_worked(): Worked
	if self._work then
		return self._work
	end
	local shapes: { Shape } = self._shapes
	local key = {}
	for i, shape in shapes do
		if names[shape] == nil then
			nextName += 1
			names[shape] = nextName
		end
		key[i] = tostring(names[shape])
	end
	local first = shapes[1] or {}
	worked[first] = worked[first] or {}
	local name = table.concat(key, " ")
	local work = worked[first][name]
	if work == nil then
		work = { Torso = field(together(shapes, "Torso")), Head = field(together(shapes, "Head")), ForearmL = { Points = {}, Deep = {} }, ForearmR = { Points = {}, Deep = {} }, Reach = 0 }
		for joint in FEELS do
			local cells = together(shapes, joint)
			local own, feel = field(cells), (work :: any)[joint]
			for at in cells do
				local x, y, z = place(at)
				local p = Vector3.new(x, y, z) * CELL
				if (x + y + z) % 2 == 0 then -- like the black fields of a chessboard: half the work, and nothing slips between
					table.insert(feel.Points, p)
					table.insert(feel.Deep, (deep(own :: Field, p) or 0) + HALF - TOUCH)
				end
				work.Reach = math.max(work.Reach, p.Magnitude)
			end
		end
		worked[first][name] = work
	end
	self._work = work
	return work
end

-- One obstacle against the forearm: gathers where they meet, the deepest places counting most.
local function press(f: Field, at: CFrame, feel: Feel): (number, number, Vector3, Vector3)
	local weights, depths, spot, way = 0, 0, Vector3.zero, Vector3.zero
	local own = feel.Deep
	for i, p in feel.Points do
		local q = at * p
		local d = deep(f, q)
		if d and d > -HALF then
			local much = d + own[i] -- as far as the two overlap there
			if much > 0 then
				local weight = much * much
				weight *= weight * math.min(1, (d + HALF) / CELL)
				weights += weight
				depths += weight * much
				spot += q * weight
				way += outOf(f, q) * weight
			end
		end
	end
	return weights, depths, spot, way
end

-- `upper`: the upper arm's turn against the chest; `joints` = { Shoulder, Elbow, Neck } in studs at scale 1; `fore`: the
-- forearm's turn against the upper arm; `head`: the head's against the chest.
function RobotClearance:Arm(side: string, upper: CFrame, joints: { [string]: Vector3 }, fore: CFrame, head: CFrame): Vector3
	local work = self:_worked()
	local points: Feel = (work :: any)["Forearm" .. side]
	local shoulder, elbow = joints.Shoulder, joints.Elbow
	local total, tilt = CFrame.identity, CFrame.identity
	local moved = false
	local neck = head.Rotation + joints.Neck
	local own = upper * fore
	for _ = 1, ROUNDS do
		local bone = total * upper * elbow
		local at = CFrame.new(shoulder + bone) * tilt * own
		local weights, depths, spot, way = 0, 0, Vector3.zero, Vector3.zero
		local torso, skull = work.Torso, work.Head
		if torso and (at.Position - torso.Middle).Magnitude < torso.Radius + work.Reach then
			weights, depths, spot, way = press(torso, at, points)
			if weights > 0 and way.Magnitude > 1e-9 then
				way += Vector3.new(0, 0, -FORWARD * weights * math.clamp((0.35 - way.Unit.Z) / 0.7, 0, 1))
			end
		end
		if skull and (at.Position - neck * skull.Middle).Magnitude < skull.Radius + work.Reach then
			local s, c, p, w = press(skull, neck:ToObjectSpace(at), points)
			if s > 0 then
				weights += s
				depths += c
				spot += neck.Rotation * p + neck.Position * s
				way += neck.Rotation * w
			end
		end
		if weights < 1e-9 or way.Magnitude < 1e-9 then
			break
		end
		-- What moves there when the upper arm turns: the elbow, and a little of what lies beyond it.
		local much, arm = depths / weights * 1.15, bone + (spot / weights - shoulder - bone) * TILT
		way = way.Unit
		local along = arm.Unit:Dot(way)
		local turn = arm:Cross(way) * (much / (arm:Dot(arm) * math.max(1 - along * along, 0.35)))
		local angle = turn.Magnitude
		if angle < 1e-5 then
			break
		end
		total = CFrame.fromAxisAngle(turn / angle, math.min(angle, 0.35)) * total
		local axis, all = total:ToAxisAngle()
		tilt = CFrame.fromAxisAngle(axis, all * TILT)
		moved = true
	end
	if not moved then
		return Vector3.zero
	end
	local axis, angle = total:ToAxisAngle()
	return axis * math.min(angle, MOST)
end

function RobotClearance:_outline(): { [string]: { Points: { Vector3 }, Far: number } }
	local hulls = self._hulls
	if hulls == nil then
		hulls = {}
		for _, shape: Shape in self._shapes do
			for joint, own in shape do
				local list = (hulls :: any)[joint] or { Points = {}, Far = 0 }
				;(hulls :: any)[joint] = list
				for i, p in own.Hull do
					if own.Far[i] > -math.huge and not table.find(list.Points, p) then
						table.insert(list.Points, p)
						list.Far = math.max(list.Far, p.Magnitude)
					end
				end
			end
		end
		self._hulls = hulls
	end
	return hulls :: any
end

function RobotClearance:Crouch(thigh: number, ankle: number, up: number): number
	local most = math.rad(60)
	for _, joint in { "ShinL", "ShinR" } do
		local shin = self:_outline()[joint]
		while shin and most > math.rad(36) do
			local low = 0
			for _, p in shin.Points do
				low = math.min(low, up + (p.Y - ankle) * math.cos(most) - math.abs(p.Z) * math.sin(most))
			end
			if low > -0.1 then
				break
			end
			most -= 0.05
		end
	end
	return -ankle * math.cos(most) + math.sqrt(thigh * thigh - (ankle * math.sin(most)) ^ 2)
end

function RobotClearance:Below(world: { [string]: CFrame }, scale: number, floor: number): number
	local low = floor
	for joint, hull in self:_outline() do
		local cf = world[joint]
		if cf and cf.Position.Y - hull.Far * scale < low then
			for _, p in hull.Points do
				local y = (cf * (p * scale)).Y
				if y < low then
					low = y
				end
			end
		end
	end
	return floor - low
end

return RobotClearance
