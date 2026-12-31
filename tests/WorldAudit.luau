--!strict
--[[
	WorldAudit
	Owner: Person 3 (World, UI and Events)

	Looks at a built map part by part, for what a player would see as broken. WorldBuilder.FindOverlaps only compares
	whole models; this finds:
	  Flicker    two visible faces of different looks in the same plane, on top of each other (z-fighting)
	  Sunk       a part of one object that sticks into another object
	  Floating   pieces that touch nothing which stands on the floor

	  WorldAudit.Run(roots, options?) -> { Flicker: { string }, Sunk: { string }, Floating: { string } }
	    options.Flying    { [Instance]: true }   objects that hang in the air on purpose
	  WorldAudit.PartsMeet(a, b, depth) -> boolean   two parts overlap by more than `depth` (negative: within that gap)

	An "object" is the outermost Model a part is in, or the Folder of loose parts it lies in. Snow and foliage are soft:
	they may lie against things, but still have to rest on something.
]]

local WorldAudit = {}

local PLANE = 0.03 -- studs: closer than this, two faces fight for the same pixels
local AREA = 0.02 -- square studs: smaller patches can't be seen
local DEPTH = 0.12 -- how far things may be pressed together
local TOUCH = 0.12 -- a gap this small still counts as touching
local CELL = 14
local BIG = 60

local SOFT = { [Enum.Material.Snow] = true, [Enum.Material.LeafyGrass] = true }

type Face = { Normal: Vector3, Centre: Vector3, U: Vector3, V: Vector3, Round: boolean }
type Item = { Part: BasePart, CF: CFrame, Half: Vector3, Reach: Vector3, Shape: string, Owner: Instance, Soft: boolean, Faces: { Face }? }

local function shapeOf(p: BasePart): (string, Vector3)
	local size = p.Size
	local mesh = p:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.Sphere then
		return "Ball", size
	elseif p:IsA("WedgePart") then
		return "Wedge", size
	elseif p:IsA("Part") then
		if p.Shape == Enum.PartType.Ball then
			return "Ball", Vector3.one * math.min(size.X, size.Y, size.Z)
		elseif p.Shape == Enum.PartType.Cylinder then
			local across = math.min(size.Y, size.Z)
			return "Cylinder", Vector3.new(size.X, across, across)
		end
	end
	return "Block", size
end

local function ownerOf(part: BasePart, root: Instance): Instance
	local owner: Instance = part
	local at: Instance? = part.Parent
	while at and at ~= root do
		if at:IsA("Model") then
			owner = at
		elseif at:IsA("Folder") and owner == part then
			owner = at
		end
		at = at.Parent
	end
	return owner
end

local function item(p: BasePart, owner: Instance): Item
	local shape, size = shapeOf(p)
	local half, cf = size / 2, p.CFrame
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local reach = Vector3.new(
		math.abs(r.X) * half.X + math.abs(u.X) * half.Y + math.abs(l.X) * half.Z,
		math.abs(r.Y) * half.X + math.abs(u.Y) * half.Y + math.abs(l.Y) * half.Z,
		math.abs(r.Z) * half.X + math.abs(u.Z) * half.Y + math.abs(l.Z) * half.Z
	)
	return { Part = p, CF = cf, Half = half, Reach = reach, Shape = shape, Owner = owner, Soft = SOFT[p.Material] == true }
end

----------------------------------------------------------------------
-- Two parts together
----------------------------------------------------------------------

-- The furthest point of a shape along `n`, measured from its middle.
local function support(it: Item, n: Vector3): number
	local cf, h = it.CF, it.Half
	local x, y, z = cf.RightVector:Dot(n), cf.UpVector:Dot(n), cf.LookVector:Dot(n)
	if it.Shape == "Ball" then
		return math.sqrt((x * h.X) ^ 2 + (y * h.Y) ^ 2 + (z * h.Z) ^ 2)
	elseif it.Shape == "Cylinder" then
		return math.abs(x) * h.X + math.sqrt(y * y + z * z) * h.Y
	end
	return math.abs(x) * h.X + math.abs(y) * h.Y + math.abs(z) * h.Z
end

-- Separating directions: each box's own axes, their crossings, the line between the middles, and for round things a
-- fan of directions round their side.
local function meet(a: Item, b: Item, depth: number): boolean
	local gap = b.CF.Position - a.CF.Position
	if math.abs(gap.X) > a.Reach.X + b.Reach.X - depth or math.abs(gap.Y) > a.Reach.Y + b.Reach.Y - depth or math.abs(gap.Z) > a.Reach.Z + b.Reach.Z - depth then
		return false
	end
	local function apart(n: Vector3): boolean
		return math.abs(gap:Dot(n)) >= support(a, n) + support(b, n) - depth
	end
	if gap.Magnitude > 1e-3 and apart(gap.Unit) then
		return false
	end
	local axesA, axesB = { a.CF.RightVector, a.CF.UpVector, a.CF.LookVector }, { b.CF.RightVector, b.CF.UpVector, b.CF.LookVector }
	for k = 1, 3 do
		if apart(axesA[k]) or apart(axesB[k]) then
			return false
		end
	end
	for _, x in axesA do
		for _, y in axesB do
			local n = x:Cross(y)
			if n.Magnitude > 0.05 and apart(n.Unit) then
				return false
			end
		end
	end
	for _, it in { a, b } do
		if it.Shape ~= "Block" and it.Shape ~= "Wedge" then
			local y, z = it.CF.UpVector, it.CF.LookVector
			for i = 0, 11 do
				local angle = i / 12 * math.pi
				if apart(y * math.cos(angle) + z * math.sin(angle)) then
					return false
				end
			end
			-- Towards the nearest point of the other part.
			local other = if it == a then b else a
			local at = other.CF:PointToObjectSpace(it.CF.Position)
			local h = other.Half
			local near = other.CF * Vector3.new(math.clamp(at.X, -h.X, h.X), math.clamp(at.Y, -h.Y, h.Y), math.clamp(at.Z, -h.Z, h.Z))
			local n = near - it.CF.Position
			if n.Magnitude > 1e-3 and apart(n.Unit) then
				return false
			end
		end
	end
	return true
end

function WorldAudit.PartsMeet(a: BasePart, b: BasePart, depth: number): boolean
	return meet(item(a, a), item(b, b), depth)
end

----------------------------------------------------------------------
-- Faces in the same plane
----------------------------------------------------------------------

local function facesOf(it: Item): { Face }
	local known = it.Faces
	if known then
		return known
	end
	local cf, h = it.CF, it.Half
	local x, y, z = cf.RightVector, cf.UpVector, -cf.LookVector
	local out: { Face } = {}
	local function add(n: Vector3, reach: number, u: Vector3, v: Vector3, round: boolean)
		table.insert(out, { Normal = n, Centre = cf.Position + n * reach, U = u, V = v, Round = round })
	end
	if it.Shape == "Block" then
		for _, s in { -1, 1 } do
			add(x * s, h.X, y * h.Y, z * h.Z, false)
			add(y * s, h.Y, x * h.X, z * h.Z, false)
			add(z * s, h.Z, x * h.X, y * h.Y, false)
		end
	elseif it.Shape == "Cylinder" then
		for _, s in { -1, 1 } do
			add(x * s, h.X, y * h.Y, z * h.Z, true)
		end
	elseif it.Shape == "Wedge" then -- its two full faces: the bottom and the back
		add(-y, h.Y, x * h.X, z * h.Z, false)
		add(z, h.Z, x * h.X, y * h.Y, false)
	end
	it.Faces = out
	return out
end

local function outline(f: Face): { Vector3 }
	if not f.Round then
		return { f.Centre - f.U - f.V, f.Centre + f.U - f.V, f.Centre + f.U + f.V, f.Centre - f.U + f.V }
	end
	local out = {}
	for i = 0, 23 do
		local a = i / 24 * 2 * math.pi
		table.insert(out, f.Centre + f.U * math.cos(a) + f.V * math.sin(a))
	end
	return out
end

-- What two outlines in one plane share (both are convex).
local function shared(a: { Vector3 }, b: { Vector3 }, normal: Vector3): { Vector3 }
	local middle = Vector3.zero
	for _, p in b do
		middle += p / #b
	end
	local poly = a
	for i, p in b do
		local q = b[i % #b + 1]
		local inward = normal:Cross(q - p)
		if inward:Dot(middle - p) < 0 then
			inward = -inward
		end
		local cut = {}
		for k, v in poly do
			local w = poly[k % #poly + 1]
			local dv, dw = (v - p):Dot(inward), (w - p):Dot(inward)
			if dv >= 0 then
				table.insert(cut, v)
			end
			if (dv >= 0) ~= (dw >= 0) then
				table.insert(cut, v:Lerp(w, dv / (dv - dw)))
			end
		end
		poly = cut
		if #poly < 3 then
			return {}
		end
	end
	return poly
end

local function inside(it: Item, p: Vector3): boolean
	local at, h = it.CF:PointToObjectSpace(p), it.Half
	if it.Shape == "Ball" then
		return (at.X / h.X) ^ 2 + (at.Y / h.Y) ^ 2 + (at.Z / h.Z) ^ 2 < 1
	elseif it.Shape == "Cylinder" then
		return math.abs(at.X) < h.X and at.Y * at.Y + at.Z * at.Z < h.Y * h.Y
	elseif it.Shape == "Wedge" and at.Y / h.Y > at.Z / h.Z then
		return false
	end
	return math.abs(at.X) < h.X and math.abs(at.Y) < h.Y and math.abs(at.Z) < h.Z
end

local function sameLook(a: BasePart, b: BasePart): boolean
	local d = Vector3.new(a.Color.R - b.Color.R, a.Color.G - b.Color.G, a.Color.B - b.Color.B)
	return a.Material == b.Material and d.Magnitude < 0.02
end

-- True if part of a shared patch can be seen: a bit in front of it lies in no other part.
local function shows(patch: { Vector3 }, normal: Vector3, near: { Item }): boolean
	local middle, area = Vector3.zero, 0
	for _, p in patch do
		middle += p / #patch
	end
	for i = 2, #patch - 1 do
		area += (patch[i] - patch[1]):Cross(patch[i + 1] - patch[1]).Magnitude / 2
	end
	if area < AREA then
		return false
	end
	local points = { middle }
	for _, p in patch do
		table.insert(points, p:Lerp(middle, 0.15))
	end
	for _, p in points do
		local eye, hidden = p + normal * 0.05, false
		for _, it in near do
			if it.Part.Transparency < 0.1 and inside(it, eye) then
				hidden = true
				break
			end
		end
		if not hidden then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------

local function name(it: Item): string
	return it.Owner.Name .. (if it.Owner == it.Part then "" else "." .. it.Part.Name) .. string.format(" (%.1f, %.1f, %.1f)", it.CF.X, it.CF.Y, it.CF.Z)
end

function WorldAudit.Run(roots: { Instance }, options: { Flying: { [Instance]: boolean }? }?): { Flicker: { string }, Sunk: { string }, Floating: { string } }
	local flying: { [Instance]: boolean } = (options and options.Flying) or {}
	local items: { Item } = {}
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 0.95 then
				table.insert(items, item(d, ownerOf(d, root)))
			end
		end
	end

	-- Neighbours: what shares a cell of the grid, plus the few parts too big for it (floors).
	local grid: { [number]: { number } } = {}
	local big: { number } = {}
	local function cells(it: Item): { number }
		local p, r = it.CF.Position, it.Reach
		local out = {}
		for x = math.floor((p.X - r.X - 0.2) / CELL), math.floor((p.X + r.X + 0.2) / CELL) do
			for z = math.floor((p.Z - r.Z - 0.2) / CELL), math.floor((p.Z + r.Z + 0.2) / CELL) do
				table.insert(out, x * 4096 + z)
			end
		end
		return out
	end
	for i, it in items do
		if math.max(it.Reach.X, it.Reach.Z) > BIG then
			table.insert(big, i)
		else
			for _, key in cells(it) do
				local list = grid[key]
				if list then
					table.insert(list, i)
				else
					grid[key] = { i }
				end
			end
		end
	end
	local function touchBox(a: Item, b: Item): boolean
		local d = a.CF.Position - b.CF.Position
		return math.abs(d.X) <= a.Reach.X + b.Reach.X + TOUCH and math.abs(d.Y) <= a.Reach.Y + b.Reach.Y + TOUCH and math.abs(d.Z) <= a.Reach.Z + b.Reach.Z + TOUCH
	end
	local near: { { Item } } = table.create(#items)
	local index: { [Item]: number } = {}
	for i, it in items do
		index[it] = i
		near[i] = {}
	end
	for i, it in items do
		if math.max(it.Reach.X, it.Reach.Z) > BIG then
			for j, other in items do
				if j ~= i and touchBox(it, other) then
					table.insert(near[i], other)
				end
			end
		else
			local seen = {}
			for _, key in cells(it) do
				for _, j in grid[key] do
					if j ~= i and not seen[j] then
						seen[j] = true
						if touchBox(it, items[j]) then
							table.insert(near[i], items[j])
						end
					end
				end
			end
			for _, j in big do
				if touchBox(it, items[j]) then
					table.insert(near[i], items[j])
				end
			end
		end
	end

	local flicker, sunk, floating = {}, {}, {}
	local links: { { number } } = table.create(#items)
	for i in items do
		links[i] = {}
	end
	for i, a in items do
		for _, b in near[i] do
			local j = index[b]
			if j < i then
				continue
			end
			if meet(a, b, -TOUCH) then
				table.insert(links[i], j)
				table.insert(links[j], i)
			end
			if a.Owner ~= b.Owner and not a.Soft and not b.Soft and meet(a, b, DEPTH) then
				table.insert(sunk, name(a) .. " <-> " .. name(b))
			end
			if not sameLook(a.Part, b.Part) then
				for _, fa in facesOf(a) do
					for _, fb in facesOf(b) do
						if fa.Normal:Dot(fb.Normal) > 0.9999 and math.abs((fb.Centre - fa.Centre):Dot(fa.Normal)) < PLANE then
							local patch = shared(outline(fa), outline(fb), fa.Normal)
							if #patch >= 3 and shows(patch, fa.Normal, near[i]) then
								table.insert(flicker, name(a) .. " <-> " .. name(b))
							end
						end
					end
				end
			end
		end
	end

	-- Everything reached from the floors stands on something.
	local stands: { [number]: boolean } = {}
	local open = table.clone(big)
	for _, i in big do
		stands[i] = true
	end
	while #open > 0 do
		local i = table.remove(open) :: number
		for _, j in links[i] do
			if not stands[j] then
				stands[j] = true
				table.insert(open, j)
			end
		end
	end
	for i, it in items do
		if not stands[i] and not flying[it.Owner] then
			table.insert(floating, name(it))
		end
	end
	return { Flicker = flicker, Sunk = sunk, Floating = floating }
end

return WorldAudit
