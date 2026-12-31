--!strict
--[[
	PartMeshes
	Owner: Person 2 (Combat). Client-side looks only.

	The modelled look of players' robots: one mechanical frame that every robot has inside, and a model for each of the
	components on it (made by tools/blender/robots/player, stored in ServerScriptService.Combat.PartBodies, loaded through
	Shared.Combat.MeshRobots). The models all keep to the same boundaries, so any five parts make a whole robot. A finish
	(variant, mutation, wear) changes colours and materials, lays cracks or blotches over the plates and grows small
	pieces; the meshes themselves are shared by every robot with that part.

	Shared.PartModels is the look built from blocks: shown until the models have arrived, and where a device or a game
	can't make meshes.

	  look = { DefinitionId, Rarity?, Variant?, Mutation?, Seed?, Condition? }     looks = { [category] = look }

	  PartMeshes.request(looks, lite, picture?) -> Set?   what these looks need; nil when they have no models.
	      lite = plain edges and few sides (pictures, robots further away); picture = one part on its own, with only the
	      bits of frame it hangs on
	  PartMeshes.ready(set) -> boolean        everything is loaded already
	  PartMeshes.load(set, wanted?, humble?) -> boolean    yields until it is; false when it can't be had or isn't wanted
	      any more; humble = never at the cost of another robot
	  PartMeshes.pieces(set) -> { Piece }     fresh clones; only when ready
	  PartMeshes.preload(looks, lite)
	  PartMeshes.Rest[joint] -> Vector3       where a joint is when the robot stands still, studs at scale 1
	  Piece = { Joint, Offset: CFrame from the joint, Part, Glow: boolean, Category?, Mesh and its Grow (scale) }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Components = require(ReplicatedStorage.Config.Components) :: any
local MeshRobots = require(script.Parent.Combat.MeshRobots)
local PartModels = require(script.Parent.PartModels) :: any

export type Piece = { Joint: string, Offset: CFrame, Part: MeshPart, Glow: boolean, Category: string?, Mesh: any, Grow: number }
export type Set = { Looks: { [string]: any }, Lite: boolean, Picture: boolean, Bodies: { any }, Ids: { string } }

local PartMeshes = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new()

-- The rig's joints for these bodies, from their parents.
PartMeshes.Joints = table.freeze({
	Hips = Vector3.new(0, 2.6, 0),
	Torso = Vector3.new(0, 0.35, 0),
	Head = Vector3.new(0, 1.95, 0),
	UpperArmL = Vector3.new(-1.55, 1.65, 0),
	UpperArmR = Vector3.new(1.55, 1.65, 0),
	ForearmL = Vector3.new(0, -0.95, 0),
	ForearmR = Vector3.new(0, -0.95, 0),
	ThighL = Vector3.new(-0.55, -0.3, 0),
	ThighR = Vector3.new(0.55, -0.3, 0),
	ShinL = Vector3.new(0, -1.1, 0),
	ShinR = Vector3.new(0, -1.1, 0),
}) :: { [string]: Vector3 }

local J = PartMeshes.Joints
local rest: { [string]: Vector3 } = { Hips = J.Hips, Torso = J.Hips + J.Torso }
rest.Head = rest.Torso + J.Head
for _, side in { "L", "R" } do
	rest["UpperArm" .. side] = rest.Torso + J["UpperArm" .. side]
	rest["Forearm" .. side] = rest["UpperArm" .. side] + J["Forearm" .. side]
	rest["Thigh" .. side] = rest.Hips + J["Thigh" .. side]
	rest["Shin" .. side] = rest["Thigh" .. side] + J["Shin" .. side]
	rest["Foot" .. side] = rest["Shin" .. side] -- boots are measured from the knee too (MeshRobots.Boot)
end
PartMeshes.Rest = rest

----------------------------------------------------------------------
-- Finishes
----------------------------------------------------------------------

-- all, mix: how much of this colour the painted plates take; m material; shine reflectance; dark: the same for the parts
-- that aren't painted (they can only get darker); g light; crack / patch: colour of the cracks or blotches; extra: what
-- grows on it; see: transparency; trim: colour of the trim, else the rarity's
local VARIANTS: { [string]: any } = {
	Weathered = { all = rgb(112, 92, 76), mix = 0.22, m = M.CorrodedMetal, patch = rgb(142, 82, 46), pm = M.CorrodedMetal },
	Chrome = { all = rgb(236, 240, 246), mix = 0.92, m = M.Metal, shine = 0.42 },
	Gilded = { all = rgb(255, 196, 62), mix = 0.92, m = M.Metal, shine = 0.26, dark = rgb(255, 226, 160), g = rgb(255, 236, 150) },
	Carbon = { all = rgb(66, 69, 77), mix = 0.95, m = M.Metal, shine = 0.16 },
	Neon = { all = rgb(34, 38, 50), mix = 0.85, m = M.SmoothPlastic, shine = 0.06, g = rgb(60, 232, 240), crack = "g", cracks = 0.55 },
	Founders = { all = rgb(38, 56, 112), mix = 0.8, m = M.Metal, shine = 0.18, g = rgb(255, 214, 90), trim = rgb(240, 186, 66) },
	Warlord = { all = rgb(66, 26, 28), mix = 0.82, m = M.Metal, g = rgb(255, 70, 40), crack = rgb(150, 26, 24), extra = "spike" },
	Frozen = { all = rgb(186, 226, 255), mix = 0.78, m = M.Ice, shine = 0.08, g = rgb(120, 214, 255), patch = rgb(240, 250, 255), pm = M.Ice, extra = "icicle" },
	Phantom = { all = rgb(136, 84, 214), mix = 0.72, m = M.SmoothPlastic, g = rgb(170, 84, 255), see = 0.38, extra = "wisp" },
	Infernal = { all = rgb(60, 46, 44), mix = 0.88, m = M.Slate, g = rgb(255, 130, 30), crack = "g", extra = "flame" },
	Pixelated = { all = rgb(66, 74, 116), mix = 0.4, m = M.SmoothPlastic, g = rgb(0, 236, 230), extra = "pixel" },
	Overgrown = { all = rgb(96, 104, 86), mix = 0.5, m = M.Slate, g = rgb(140, 255, 90), patch = rgb(84, 134, 52), pm = M.Grass, extra = "leaf" },
	Lovestruck = { all = rgb(255, 150, 186), mix = 0.76, m = M.SmoothPlastic, shine = 0.08, g = rgb(255, 96, 156), extra = "heart" },
}
local MUTATIONS: { [string]: any } = {
	Overclocked = { all = rgb(78, 88, 128), mix = 0.12, shine = 0.05, g = rgb(255, 206, 50), extra = "vent" },
	Galvanized = { all = rgb(206, 214, 224), mix = 0.74, m = M.DiamondPlate, shine = 0.16, extra = "bolt" },
	Corrupted = { all = rgb(46, 26, 56), mix = 0.8, g = rgb(238, 50, 255), crack = "g", extra = "shard" },
	Prismatic = { all = rgb(255, 255, 255), mix = 0.9, m = M.SmoothPlastic, shine = 0.24, prism = true },
	Glitched = { all = rgb(74, 74, 100), mix = 0.35, g = rgb(0, 240, 236), extra = "ghost" },
	Molten = { all = rgb(58, 42, 40), mix = 0.8, m = M.Basalt, g = rgb(255, 118, 24), crack = "g", extra = "lava" },
	Cryogenic = { all = rgb(196, 224, 240), mix = 0.66, m = M.Glacier, shine = 0.1, g = rgb(120, 220, 255), patch = rgb(236, 250, 255), pm = M.Snow, extra = "frost" },
	Voltaic = { all = rgb(70, 84, 140), mix = 0.15, shine = 0.05, g = rgb(255, 232, 60), extra = "coil" },
	Irradiated = { all = rgb(78, 92, 46), mix = 0.6, m = M.Metal, g = rgb(178, 255, 40), patch = rgb(140, 190, 40), extra = "barrel" },
	Voidtouched = { all = rgb(34, 22, 58), mix = 0.78, g = rgb(178, 84, 255), extra = "orb" },
	Radiant = { all = rgb(255, 244, 214), mix = 0.76, m = M.Marble, shine = 0.2, g = rgb(255, 196, 70), extra = "ray" },
}
PartMeshes.Variants, PartMeshes.Mutations = VARIANTS, MUTATIONS

local RUST = { rgb(124, 68, 40), rgb(146, 82, 46), rgb(100, 66, 48) }

type Paint = { Color: Color3, Material: Enum.Material, Reflectance: number, Transparency: number }
type Style = { Groups: { [string]: Paint }, Glow: Color3, Prism: boolean, Crack: Paint?, Patch: Paint?, Grow: { { Kind: string, First: number, Last: number } }, Random: Random }

local function hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

local function paint(color: Color3, material: Enum.Material, reflectance: number?, transparency: number?): Paint
	return { Color = color, Material = material, Reflectance = math.clamp(reflectance or 0, 0, 0.6), Transparency = transparency or 0 }
end

-- What a component looks like: a paint for every group of its mesh, and what lies or grows on it. Pure, for tests.
function PartMeshes.style(look: any, own: any): Style
	local variant, mutation = VARIANTS[look.Variant], MUTATIONS[look.Mutation]
	local random = Random.new(if type(look.Seed) == "number" then look.Seed else hash(look.DefinitionId))
	local wear = PartModels.wear(look.Condition)
	if look.Variant == "Weathered" then
		wear = math.min(1, wear + 0.35)
	end
	local rust = RUST[random:NextInteger(1, #RUST)]
	local rarity = PartModels.rarityColor(look.Rarity)
	local glow = (variant and variant.g) or (mutation and mutation.g) or own.Glow or rarity:Lerp(WHITE, 0.15)
	if wear > 0.85 then
		glow = glow:Lerp(BLACK, 0.45)
	end
	local finish = MeshRobots.Finishes[own.Finish] or MeshRobots.Finishes.Painted
	local material, shine, see = finish.Material, finish.Reflectance, 0
	local main, second, dark = own.Paint :: Color3, own.Base :: Color3, WHITE
	local cracks: Paint? = nil
	local patches: Paint? = nil
	local grow = {}
	for _, s in { mutation, variant } do -- the variant has the last word
		if s then
			main = main:Lerp(s.all, s.mix)
			second = second:Lerp(s.all:Lerp(BLACK, 0.16), s.mix * 0.94) -- the two paints stay apart
			material = s.m or material
			shine = math.max(shine, s.shine or 0)
			see = s.see or see
			dark = s.dark or dark
			if s.crack then
				local lit = s.crack == "g"
				cracks = paint(if lit then glow else s.crack, if lit then M.Neon else M.SmoothPlastic, 0, s.cracks)
			end
			if s.patch then
				patches = paint(s.patch, s.pm or M.Slate)
			end
			if s.extra then
				table.insert(grow, { Kind = s.extra, First = if s == variant then 1 else 2, Last = if s == variant then 4 else 3 })
			end
		end
	end
	if wear < 0.1 then
		shine += 0.05 -- like new: polished
	elseif wear > 0.15 then -- dirt first, then rust
		local amount = math.clamp((wear - 0.15) * 0.75, 0, 0.6)
		main, second = main:Lerp(rust, amount), second:Lerp(rust, amount * 1.15)
		dark = dark:Lerp(rgb(150, 126, 110), amount)
		shine *= 1 - wear
		if wear > 0.38 and not patches then
			patches = paint(rust:Lerp(BLACK, 0.12), M.CorrodedMetal)
		end
		if wear > 0.65 then
			material = M.CorrodedMetal
		end
	end
	local accent = (variant and variant.trim) or own.Accent or rarity
	if wear > 0.4 then
		accent = accent:Lerp(rust, (wear - 0.4) * 0.6)
	end
	return {
		Groups = {
			paint = paint(main, material, shine, see),
			base = paint(second, material, shine * 0.8, see),
			fixed = paint(dark, M.Metal, 0.04, see),
			accent = paint(accent, M.SmoothPlastic, 0.04 + shine * 0.4, see),
			glow = paint(glow, M.Neon, 0, if see > 0 then 0.1 else 0),
			lit = paint(WHITE, M.Neon),
			ice = paint(rgb(196, 236, 255), M.Glass, 0.12, 0.22),
		},
		Glow = glow,
		Prism = mutation ~= nil and mutation.prism == true and look.Variant ~= "Phantom",
		Crack = cracks,
		Patch = patches,
		Grow = grow,
		Random = random,
	}
end

----------------------------------------------------------------------
-- Which bodies a robot needs
----------------------------------------------------------------------

local ORDER = { "Skeleton", "Systems", "Wiring", "Shell", "Neuroptics" }
local COVERED = { Skeleton = true, Systems = true, Shell = true, Neuroptics = true } -- wiring has no plates to crack
-- In a picture of one part: the joints of the frame that it hangs on.
local HOLDERS: { [string]: { [string]: boolean } } = {
	Skeleton = { Hips = true, ThighL = true, ThighR = true, ShinL = true, ShinR = true, FootL = true, FootR = true, UpperArmL = true, UpperArmR = true },
	Wiring = { UpperArmL = true, UpperArmR = true, ForearmL = true, ForearmR = true, Hips = true, ThighL = true, ThighR = true, ShinL = true, ShinR = true, FootL = true, FootR = true },
}

-- The id whose model to use: its own, or its category's Mk1.
local function modelOf(id: any): string?
	if type(id) ~= "string" then
		return nil
	elseif MeshRobots.IsPart(id) then
		return id
	end
	local definition = Components.Definitions[id]
	return if definition then definition.Category .. "_Mk1" else nil
end

function PartMeshes.request(looks: { [string]: any }, lite: boolean, picture: boolean?): Set?
	local bodies, ids = {}, {}
	local function need(id: string, more: any)
		more.Id = id
		table.insert(bodies, more)
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	local tail = if lite then "_Lite" else ""
	local found = false
	for _, category in ORDER do
		local look = looks[category]
		local id = if type(look) == "table" then modelOf(look.DefinitionId) else nil
		if not id then
			continue
		end
		found = true
		local own = MeshRobots.Looks(id)
		local mutation = MUTATIONS[look.Mutation]
		local prism = mutation and mutation.prism
		need(id .. (if prism then (if lite then "_PrismLite" else "_Prism") else tail), { Category = category, Look = look, Main = true })
		if COVERED[category] then
			local style = PartMeshes.style(look, own)
			if style.Crack then
				need(id .. "_Crack", { Category = category, Overlay = "Crack" })
			end
			if style.Patch then
				need(id .. "_Patch", { Category = category, Overlay = "Patch" })
			end
			for _, g in style.Grow do
				need("Extra_" .. g.Kind, { Category = category, First = g.First, Last = if lite and not picture then math.min(g.Last, 2) else g.Last })
			end
		else
			for _, g in PartMeshes.style(look, own).Grow do
				need("Extra_" .. g.Kind, { Category = category, First = g.First, Last = if lite and not picture then math.min(g.Last, 2) else g.Last })
			end
		end
		if picture and HOLDERS[category] then
			need("Frame" .. tail, { Joints = HOLDERS[category] })
			if category == "Wiring" then
				need("WiringStand" .. tail, {})
			end
		end
	end
	if not found then
		return nil
	elseif not picture then
		need("Frame" .. tail, {})
	end
	for _, id in ids do
		if not MeshRobots.Has(id) and MeshRobots.Get(id) == nil then
			return nil -- switched off, or it failed a moment ago
		end
	end
	return { Looks = looks, Lite = lite, Picture = picture == true, Bodies = bodies, Ids = ids }
end

function PartMeshes.ready(set: Set): boolean
	for _, id in set.Ids do
		if MeshRobots.Get(id) == nil then
			return false
		end
	end
	return true
end

function PartMeshes.load(set: Set, wanted: (() -> boolean)?, humble: boolean?): boolean
	if PartMeshes.ready(set) then
		return true
	end
	local token = Instance.new("Folder") -- keeps the first ones loaded until the last one is here
	local left, ok = #set.Ids, true
	local waiting: thread? = nil
	local function going(): boolean -- one missing: the others aren't needed either
		return ok and (wanted == nil or wanted())
	end
	for i = #set.Ids, 1, -1 do -- the newest wish is served first
		local id = set.Ids[i]
		task.spawn(function()
			local body = MeshRobots.Load(id, going, humble)
			if body then
				MeshRobots.Hold(id, token)
			else
				ok = false
			end
			left -= 1
			if left == 0 and waiting then
				task.spawn(waiting)
			end
		end)
	end
	if left > 0 then
		waiting = coroutine.running()
		coroutine.yield()
	end
	if not ok then
		token:Destroy()
		task.wait() -- their room is free from the next frame on
		return false
	end
	task.delay(0.5, function() -- whoever asked puts them on right away
		token:Destroy()
	end)
	return PartMeshes.ready(set)
end

function PartMeshes.preload(looks: { [string]: any }, lite: boolean)
	local set = PartMeshes.request(looks, lite)
	if set then
		MeshRobots.Preload(set.Ids)
	end
end

----------------------------------------------------------------------
-- Putting it together
----------------------------------------------------------------------

local LIMB = { Thigh = true, Shin = true, UpperArm = true, Forearm = true }

local function mirror(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function outward(direction: Vector3): CFrame
	local up = direction.Unit
	local side = if math.abs(up.Z) < 0.95 then up:Cross(Vector3.zAxis).Unit else Vector3.xAxis
	return CFrame.fromMatrix(Vector3.zero, side, up)
end

local function dress(part: MeshPart, p: Paint)
	part.Color = p.Color
	part.Material = p.Material
	part.Reflectance = p.Reflectance
	part.Transparency = p.Transparency
	part.CastShadow = p.Material ~= M.Neon and p.Transparency < 0.1
end

local PLAIN: { [string]: Paint } = PartMeshes.style({ DefinitionId = "Frame", Condition = 75 }, { Finish = "Scratched", Paint = WHITE, Base = WHITE }).Groups

function PartMeshes.pieces(set: Set): { Piece }
	local list: { Piece } = {}
	local styles: { [string]: Style } = {}
	local ids: { [string]: string } = {}
	for _, b in set.Bodies do
		if b.Main then
			local id = modelOf(b.Look.DefinitionId) :: string
			ids[b.Category] = id
			styles[b.Category] = PartMeshes.style(b.Look, MeshRobots.Looks(id))
		end
	end
	for _, b in set.Bodies do
		local body = MeshRobots.Get(b.Id)
		if body == nil then
			continue
		end
		local style = if b.Category then styles[b.Category] else nil
		local first: BasePart? = nil
		local function add(piece: any, joint: string, offset: CFrame, scale: number, p: Paint)
			local part = piece.Part:Clone()
			part.Size = piece.Size * scale
			dress(part, p)
			if not first then
				first = part
				MeshRobots.Hold(b.Id, part) -- in use until this robot's copy is gone
			end
			table.insert(list, { Joint = joint, Offset = offset, Part = part, Glow = p.Material == M.Neon and piece.Group ~= "lit", Category = b.Category, Mesh = piece.Mesh, Grow = scale })
		end
		if b.First then -- things that grow
			local anchors = MeshRobots.Anchors(ids[b.Category])
			local s = style :: Style
			for n = b.First, math.min(b.Last, #anchors) do
				local spot = anchors[n]
				local base = CFrame.new(spot.At) * outward(spot.Out) * CFrame.Angles(0, s.Random:NextNumber(-0.6, 0.6), 0)
				local size = s.Random:NextNumber(0.95, 1.3)
				for _, side in if LIMB[spot.Joint] then { "L", "R" } else { "" } do
					local at = if side == "R" then mirror(base) else base
					for _, piece in body.Pieces do
						local p = if piece.Group == "paint" or piece.Group == "base" or piece.Group == "fixed" then nil else s.Groups[piece.Group]
						if p == nil then
							p = paint(if piece.Group == "fixed" then WHITE else body.Looks[if piece.Group == "paint" then "Paint" else "Base"], M.SmoothPlastic, 0.04)
						end
						add(piece, spot.Joint .. side, at * CFrame.new(piece.Centre * size), size, p :: Paint)
					end
				end
			end
			continue
		end
		for _, piece in body.Pieces do
			if b.Joints and not b.Joints[piece.Joint] then
				continue
			end
			local p: Paint
			if b.Overlay then
				p = (if b.Overlay == "Crack" then (style :: Style).Crack else (style :: Style).Patch) :: Paint
			elseif style then
				p = style.Groups[piece.Group]
			elseif piece.Group == "paint" or piece.Group == "base" then
				p = paint(body.Looks[if piece.Group == "paint" then "Paint" else "Base"], M.Metal, 0.02)
			else
				p = PLAIN[piece.Group]
			end
			add(piece, piece.Joint, CFrame.new(piece.Centre), 1, p)
		end
	end
	return list
end

-- The colour of the robot's own light (its cables), for effects.
function PartMeshes.glow(set: Set): Color3?
	local look = set.Looks.Wiring
	local id = if type(look) == "table" then modelOf(look.DefinitionId) else nil
	return if id and MeshRobots.Looks(id) then PartMeshes.style(look, MeshRobots.Looks(id)).Glow else nil
end

return PartMeshes
