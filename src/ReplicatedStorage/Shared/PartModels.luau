--!strict
--[[
	PartModels
	Owner: Person 2 (Combat). Client-side looks only.

	What a component looks like: its own shape (Shared.PartShapes) painted by its line or boss, lit in its
	rarity's colour, changed by its special variant and mutation, and worn by its condition. The same
	description always gives the same look, so everyone sees the same robot.

	  look = { DefinitionId, Rarity?, Variant?, Mutation?, Seed?, Condition? }   (RobotService sends this as Visual[category])

	  PartModels.has(definitionId) -> boolean
	  PartModels.pieces(look, detail?) -> { Piece }     detail 0..1: how many of the pieces (1 = all, 0.5 = far away)
	  PartModels.make(piece, scale) -> BasePart, CFrame       anchored, no collisions, no parent; and its CFrame from the body part
	  PartModels.wear(condition) -> number              0 (like new) .. 1 (wreck)
	  Piece = { Joint, Offset: CFrame (from the middle of that body part, rig units), Size, Shape, Color,
	            Material, Transparency, Reflectance, Role }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Rarities = require(Config.Rarities) :: any
local PartShapes = require(script.Parent.PartShapes)

local PartModels = {}

export type Piece = {
	Joint: string,
	Offset: CFrame,
	Size: Vector3,
	Shape: string,
	Color: Color3,
	Material: Enum.Material,
	Transparency: number,
	Reflectance: number,
	Role: string,
	Loose: boolean?,
}

local M = Enum.Material
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

----------------------------------------------------------------------
-- Paint
----------------------------------------------------------------------

-- b base, d dark, p paint, t trim (colours); bm, pm their materials; g = own glow colour instead of the rarity's
local PAINT: { [string]: any } = {
	Mk1 = { b = rgb(132, 122, 110), d = rgb(66, 60, 56), p = rgb(172, 104, 58), t = rgb(160, 160, 158), bm = M.Metal, pm = M.Metal },
	Apex = { b = rgb(74, 82, 98), d = rgb(34, 38, 48), p = rgb(44, 92, 170), t = rgb(196, 204, 216), bm = M.Metal, pm = M.SmoothPlastic },
	Vector = { b = rgb(150, 160, 170), d = rgb(40, 46, 54), p = rgb(232, 238, 242), t = rgb(90, 200, 220), bm = M.Metal, pm = M.SmoothPlastic },
	Bastion = { b = rgb(98, 100, 88), d = rgb(48, 48, 44), p = rgb(112, 124, 76), t = rgb(176, 142, 82), bm = M.DiamondPlate, pm = M.Metal },
	Obsidian = { b = rgb(24, 20, 34), d = rgb(12, 10, 18), p = rgb(48, 34, 74), t = rgb(130, 110, 170), bm = M.Glass, pm = M.Glass, g = rgb(178, 90, 255) },
	Solar = { b = rgb(226, 176, 78), d = rgb(122, 76, 30), p = rgb(250, 216, 130), t = rgb(255, 236, 180), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 170, 60) },
	Winter = { b = rgb(150, 176, 204), d = rgb(58, 78, 108), p = rgb(238, 246, 255), t = rgb(206, 60, 66), bm = M.Metal, pm = M.Snow, g = rgb(120, 220, 255) },
	Hallow = { b = rgb(226, 118, 32), d = rgb(52, 40, 34), p = rgb(66, 46, 78), t = rgb(150, 130, 90), bm = M.SmoothPlastic, pm = M.WoodPlanks, g = rgb(150, 255, 70) },
	Tide = { b = rgb(214, 184, 130), d = rgb(38, 84, 110), p = rgb(40, 168, 186), t = rgb(250, 244, 226), bm = M.WoodPlanks, pm = M.SmoothPlastic, g = rgb(80, 240, 255) },
	Malfunction = { b = rgb(188, 194, 200), d = rgb(70, 70, 78), p = rgb(222, 96, 84), t = rgb(232, 200, 90), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(0, 255, 200) },
	Overgrowth = { b = rgb(122, 86, 54), d = rgb(66, 48, 34), p = rgb(86, 142, 62), t = rgb(196, 168, 118), bm = M.Wood, pm = M.Grass, g = rgb(255, 170, 220), a = rgb(92, 176, 70), am = M.Grass },
	Spark = { b = rgb(206, 170, 182), d = rgb(98, 44, 64), p = rgb(232, 74, 118), t = rgb(255, 226, 214), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 110, 170) },
	-- Bosses have their own colours.
	Shell_Founders = { b = rgb(44, 58, 88), d = rgb(24, 30, 46), p = rgb(28, 62, 128), t = rgb(240, 196, 84), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(90, 190, 255), a = rgb(255, 214, 96) },
	Shell_DrillSergeant = { b = rgb(92, 96, 72), d = rgb(46, 48, 38), p = rgb(84, 98, 54), t = rgb(214, 186, 96), bm = M.Metal, pm = M.Metal, g = rgb(255, 200, 80) },
	Skeleton_BlockBoss = { b = rgb(206, 128, 44), d = rgb(78, 72, 68), p = rgb(150, 146, 138), t = rgb(236, 206, 60), bm = M.Metal, pm = M.Concrete, g = rgb(255, 180, 40) },
	Shell_Warden = { b = rgb(92, 98, 112), d = rgb(34, 36, 44), p = rgb(66, 72, 88), t = rgb(170, 176, 190), bm = M.CorrodedMetal, pm = M.Metal, g = rgb(255, 70, 50) },
	Neuroptics_Regent = { b = rgb(196, 200, 212), d = rgb(54, 40, 72), p = rgb(110, 46, 140), t = rgb(244, 208, 110), bm = M.Metal, pm = M.Fabric, g = rgb(230, 120, 255), a = rgb(248, 200, 80) },
	Wiring_VoltageQueen = { b = rgb(60, 56, 92), d = rgb(28, 26, 46), p = rgb(106, 80, 190), t = rgb(220, 220, 240), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(250, 240, 90) },
	Skeleton_Colossus = { b = rgb(166, 158, 142), d = rgb(94, 88, 80), p = rgb(192, 184, 164), t = rgb(122, 100, 66), bm = M.Marble, pm = M.Limestone, g = rgb(90, 230, 255) },
	Systems_Inferno = { b = rgb(82, 48, 42), d = rgb(34, 26, 26), p = rgb(150, 38, 26), t = rgb(178, 172, 166), bm = M.Metal, pm = M.Metal, g = rgb(255, 120, 30) },
	Shell_TheWall = { b = rgb(112, 110, 108), d = rgb(66, 64, 62), p = rgb(158, 76, 56), t = rgb(190, 186, 178), bm = M.Concrete, pm = M.Brick, g = rgb(255, 210, 90) },
	Systems_Omega = { b = rgb(52, 54, 62), d = rgb(22, 22, 28), p = rgb(188, 34, 40), t = rgb(212, 216, 224), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 60, 60) },
	Neuroptics_Champion = { b = rgb(226, 190, 96), d = rgb(64, 48, 28), p = rgb(166, 28, 34), t = rgb(255, 240, 200), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 240, 170) },
	Skeleton_DrillSergeant = { b = rgb(92, 96, 72), d = rgb(34, 32, 28), p = rgb(84, 98, 54), t = rgb(214, 186, 96), bm = M.Metal, pm = M.Metal, g = rgb(255, 200, 80), a = rgb(214, 186, 96) },
	Shell_BlockBoss = { b = rgb(150, 146, 138), d = rgb(62, 58, 56), p = rgb(240, 138, 34), t = rgb(236, 206, 60), bm = M.Concrete, pm = M.Fabric, g = rgb(255, 226, 90), a = rgb(236, 206, 60) },
	Skeleton_Warden = { b = rgb(92, 98, 112), d = rgb(34, 36, 44), p = rgb(66, 72, 88), t = rgb(170, 176, 190), bm = M.CorrodedMetal, pm = M.Metal, g = rgb(255, 70, 50) },
	Shell_Regent = { b = rgb(196, 200, 212), d = rgb(54, 40, 72), p = rgb(118, 48, 148), t = rgb(244, 208, 110), bm = M.Metal, pm = M.Fabric, g = rgb(230, 120, 255), a = rgb(248, 200, 80) },
	Shell_Omega = { b = rgb(52, 54, 62), d = rgb(22, 22, 28), p = rgb(188, 34, 40), t = rgb(212, 216, 224), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 60, 60) },
	Shell_Champion = { b = rgb(236, 190, 80), d = rgb(64, 48, 28), p = rgb(170, 28, 34), t = rgb(255, 240, 200), bm = M.Metal, pm = M.Fabric, g = rgb(255, 240, 170) },
	Shell_Lodestone = { b = rgb(96, 34, 42), d = rgb(58, 54, 58), p = rgb(206, 36, 44), t = rgb(206, 210, 220), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 90, 120), a = rgb(206, 210, 220) },
	Skeleton_Lodestone = { b = rgb(96, 34, 42), d = rgb(58, 54, 58), p = rgb(206, 36, 44), t = rgb(206, 210, 220), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 90, 120), a = rgb(206, 210, 220) },
	Shell_Ringmaster = { b = rgb(54, 30, 34), d = rgb(26, 22, 26), p = rgb(186, 24, 40), t = rgb(250, 244, 230), bm = M.SmoothPlastic, pm = M.Fabric, g = rgb(255, 220, 110), a = rgb(240, 200, 90) },
	Skeleton_Ringmaster = { b = rgb(54, 30, 34), d = rgb(26, 22, 26), p = rgb(186, 24, 40), t = rgb(250, 244, 230), bm = M.SmoothPlastic, pm = M.Fabric, g = rgb(255, 220, 110), a = rgb(240, 200, 90) },
	Shell_JadeEmperor = { b = rgb(24, 84, 60), d = rgb(16, 48, 38), p = rgb(40, 160, 106), t = rgb(240, 206, 110), bm = M.Marble, pm = M.Glass, g = rgb(120, 255, 180), a = rgb(240, 206, 110) },
	Skeleton_JadeEmperor = { b = rgb(24, 84, 60), d = rgb(16, 48, 38), p = rgb(40, 160, 106), t = rgb(240, 206, 110), bm = M.Marble, pm = M.Glass, g = rgb(120, 255, 180), a = rgb(240, 206, 110) },
	Shell_TyrantRex = { b = rgb(196, 180, 130), d = rgb(58, 62, 34), p = rgb(112, 126, 58), t = rgb(244, 234, 206), bm = M.Slate, pm = M.Slate, g = rgb(255, 60, 40), a = rgb(76, 88, 38) },
	Skeleton_TyrantRex = { b = rgb(196, 180, 130), d = rgb(58, 62, 34), p = rgb(112, 126, 58), t = rgb(244, 234, 206), bm = M.Slate, pm = M.Slate, g = rgb(255, 60, 40), a = rgb(76, 88, 38) },
	Shell_BlackSun = { b = rgb(38, 32, 54), d = rgb(10, 8, 16), p = rgb(24, 20, 34), t = rgb(255, 170, 60), bm = M.Metal, pm = M.Glass, g = rgb(255, 130, 30), a = rgb(255, 170, 60) },
	Skeleton_BlackSun = { b = rgb(38, 32, 54), d = rgb(10, 8, 16), p = rgb(24, 20, 34), t = rgb(255, 170, 60), bm = M.Metal, pm = M.Glass, g = rgb(255, 130, 30), a = rgb(255, 170, 60) },
	Shell_IroncladZero = { b = rgb(206, 210, 220), d = rgb(120, 124, 136), p = rgb(244, 245, 250), t = rgb(236, 190, 80), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 236, 150), a = rgb(236, 190, 80) },
	Skeleton_IroncladZero = { b = rgb(206, 210, 220), d = rgb(120, 124, 136), p = rgb(244, 245, 250), t = rgb(236, 190, 80), bm = M.Metal, pm = M.SmoothPlastic, g = rgb(255, 236, 150), a = rgb(236, 190, 80) },
}

-- What a special variant does: colours it replaces, and the extra pieces it grows.
-- mix = how much of the variant's colour replaces the part's own.
local VARIANTS: { [string]: any } = {
	Chrome = { all = rgb(222, 230, 240), mix = 0.88, m = M.Metal, shine = 0.45 },
	Gilded = { all = rgb(255, 200, 70), mix = 0.9, m = M.Metal, shine = 0.3, g = rgb(255, 236, 150) },
	Carbon = { all = rgb(34, 36, 42), mix = 0.92, m = M.DiamondPlate, t = rgb(98, 104, 116) },
	Neon = { all = rgb(20, 24, 34), mix = 0.75, m = M.SmoothPlastic, t = rgb(60, 255, 170), tm = M.Neon, g = rgb(80, 255, 190) },
	Founders = { shine = 0.12 },
	Warlord = { all = rgb(58, 20, 22), mix = 0.7, m = M.Metal, t = rgb(196, 40, 34), g = rgb(255, 70, 40), extra = "spike" },
	Frozen = { all = rgb(186, 228, 255), mix = 0.72, m = M.Ice, g = rgb(170, 240, 255), extra = "icicle" },
	Phantom = { all = rgb(96, 60, 160), mix = 0.75, m = M.SmoothPlastic, g = rgb(190, 120, 255), see = 0.35, extra = "wisp" },
	Infernal = { all = rgb(70, 30, 20), mix = 0.7, m = M.CrackedLava, g = rgb(255, 130, 30), t = rgb(255, 170, 60), extra = "flame" },
	Pixelated = { all = rgb(40, 44, 66), mix = 0.45, m = M.SmoothPlastic, g = rgb(0, 255, 200), extra = "pixel" },
	Overgrown = { all = rgb(104, 110, 78), mix = 0.45, m = M.Slate, g = rgb(170, 255, 120), extra = "leaf" },
	Lovestruck = { all = rgb(255, 160, 190), mix = 0.68, m = M.SmoothPlastic, g = rgb(255, 90, 150), extra = "heart" },
}
local MUTATIONS: { [string]: any } = {
	Overclocked = { g = rgb(255, 150, 40), extra = "vent" },
	Galvanized = { all = rgb(196, 206, 212), mix = 0.4, shine = 0.2, extra = "bolt" },
	Corrupted = { all = rgb(44, 16, 54), mix = 0.5, g = rgb(214, 40, 255), extra = "shard" },
	Prismatic = { prism = true, shine = 0.25 },
	Glitched = { g = rgb(0, 255, 220), extra = "ghost" },
	Molten = { all = rgb(58, 26, 18), mix = 0.45, g = rgb(255, 98, 20), extra = "lava" },
	Cryogenic = { all = rgb(186, 226, 244), mix = 0.4, g = rgb(120, 214, 255), shine = 0.12, extra = "frost" },
	Voltaic = { g = rgb(255, 232, 60), extra = "coil" },
	Irradiated = { all = rgb(72, 92, 44), mix = 0.4, g = rgb(150, 255, 40), extra = "barrel" },
	Voidtouched = { all = rgb(20, 10, 42), mix = 0.6, g = rgb(140, 70, 255), extra = "orb" },
	Radiant = { all = rgb(255, 238, 190), mix = 0.45, g = rgb(255, 226, 120), shine = 0.3, extra = "ray" },
}

local RUST = { rgb(112, 62, 38), rgb(138, 78, 44), rgb(84, 58, 46) }

-- Secret and Exclusive are near black and white in the rarity list; on a robot they need a colour that reads.
local GLOW_OVERRIDE = { Secret = rgb(255, 40, 70), Exclusive = rgb(255, 230, 150), Common = rgb(176, 196, 206) }
local function rarityColor(rarity: any): Color3
	local tier = Rarities.Tiers[rarity]
	return GLOW_OVERRIDE[rarity] or (tier and tier.Color) or GLOW_OVERRIDE.Common
end
PartModels.rarityColor = rarityColor

function PartModels.wear(condition: any): number
	local c = if type(condition) == "number" and condition == condition then math.clamp(condition, 0, 100) else 75
	return 1 - c / 100
end

----------------------------------------------------------------------
-- Shapes
----------------------------------------------------------------------

local JOINTS = { P = "Hips", G = "Thigh", S = "Shin", A = "UpperArm", F = "Forearm", T = "Torso", H = "Head" }
local LIMB = { G = true, S = true, A = true, F = true }
local parsed: { [string]: { any } } = {}

local function rotation(rx: number, ry: number, rz: number): CFrame
	return CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

local function mirror(cf: CFrame): CFrame
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	return CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end

local function parse(id: string): { any }
	local list = parsed[id]
	if list then
		return list
	end
	list = {}
	for text in string.gmatch(PartShapes[id], "[^\n]+") do
		local words = string.split(text, " ")
		local numbers, flags = {}, {}
		for i = 4, #words do
			local n = tonumber(words[i])
			if n then
				table.insert(numbers, n)
			else
				flags[words[i]] = true
			end
		end
		table.insert(list, {
			Joint = words[1],
			Shape = words[2],
			Role = words[3],
			Size = Vector3.new(numbers[1], numbers[2], numbers[3]),
			Offset = CFrame.new(numbers[4], numbers[5], numbers[6]) * rotation(numbers[7] or 0, numbers[8] or 0, numbers[9] or 0),
			Mirror = flags.m == true,
			Loose = flags["?"] == true,
		})
	end
	parsed[id] = list
	return list
end

-- The id whose shape to use: its own, or its category's Mk1.
local function shapeOf(definitionId: any): string?
	if type(definitionId) ~= "string" then
		return nil
	end
	if PartShapes[definitionId] then
		return definitionId
	end
	local definition = Components.Definitions[definitionId]
	return if definition then definition.Category .. "_Mk1" else nil
end

function PartModels.has(definitionId: any): boolean
	return shapeOf(definitionId) ~= nil
end

-- Where a variant's or mutation's extra pieces can sit, per category: { joint, position, outward direction }
local SPOTS: { [string]: { any } } = {
	Skeleton = {
		{ "S", Vector3.new(-0.3, 0.45, -0.38), Vector3.new(-0.3, 0.6, -1) },
		{ "G", Vector3.new(-0.38, 0.2, 0), Vector3.new(-1, 0.3, 0) },
		{ "A", Vector3.new(-0.32, -0.1, 0), Vector3.new(-1, 0.2, 0) },
		{ "S", Vector3.new(-0.38, -0.1, 0.1), Vector3.new(-1, 0, 0) },
	},
	Systems = {
		{ "F", Vector3.new(-0.45, 0, 0), Vector3.new(-1, 0.4, 0) },
		{ "T", Vector3.new(-0.9, -0.5, -0.62), Vector3.new(-0.5, 0.2, -1) },
		{ "T", Vector3.new(0.75, -0.75, -0.62), Vector3.new(0.5, 0, -1) },
		{ "F", Vector3.new(0, 0.1, -0.46), Vector3.new(0, 0.5, -1) },
	},
	Neuroptics = {
		{ "H", Vector3.new(0, 0.5, 0), Vector3.new(0, 1, 0) },
		{ "H", Vector3.new(-0.42, 0.4, 0), Vector3.new(-0.7, 1, 0) },
		{ "H", Vector3.new(0.42, 0.4, 0), Vector3.new(0.7, 1, 0) },
		{ "H", Vector3.new(0.5, -0.1, 0.2), Vector3.new(1, 0, 0.3) },
	},
	Wiring = {
		{ "T", Vector3.new(0.45, 0.7, 0.95), Vector3.new(0.3, 1, 0.6) },
		{ "T", Vector3.new(-0.45, 0.4, 0.98), Vector3.new(-0.3, 0.6, 1) },
		{ "T", Vector3.new(0.42, -0.35, -0.75), Vector3.new(0.6, 0, -1) },
		{ "A", Vector3.new(-0.38, 0, 0.1), Vector3.new(-1, 0, 0.3) },
	},
	Shell = {
		{ "A", Vector3.new(-0.35, 0.72, 0), Vector3.new(-0.4, 1, 0) },
		{ "A", Vector3.new(0.1, 0.75, 0.1), Vector3.new(0.1, 1, 0) },
		{ "T", Vector3.new(-0.7, 0.8, -0.95), Vector3.new(-0.2, 0.7, -1) },
		{ "T", Vector3.new(0.75, 0.15, -0.98), Vector3.new(0.4, 0.2, -1) },
	},
}

-- Extra pieces: shape, size, role colour, material. Built pointing up, then turned to face outward.
local EXTRAS: { [string]: { any } } = {
	spike = { { "w", Vector3.new(0.14, 0.42, 0.16), "t", M.Metal, Vector3.zero } },
	icicle = { { "w", Vector3.new(0.15, 0.46, 0.15), rgb(214, 242, 255), M.Ice, Vector3.zero }, { "w", Vector3.new(0.1, 0.28, 0.1), rgb(240, 250, 255), M.Ice, Vector3.new(0.14, -0.06, 0.03) } },
	wisp = { { "o", Vector3.new(0.24, 0.24, 0.24), "g", M.Neon, Vector3.new(0, 0.1, 0), 0.35 }, { "o", Vector3.new(0.13, 0.13, 0.13), "g", M.Neon, Vector3.new(0.05, 0.32, 0), 0.5 } },
	flame = { { "w", Vector3.new(0.16, 0.44, 0.18), rgb(255, 120, 30), M.Neon, Vector3.zero, 0.1 }, { "w", Vector3.new(0.09, 0.26, 0.1), rgb(255, 226, 110), M.Neon, Vector3.new(0, 0, -0.06) } },
	pixel = { { "b", Vector3.new(0.18, 0.18, 0.18), rgb(255, 40, 200), M.Neon, Vector3.zero }, { "b", Vector3.new(0.11, 0.11, 0.11), rgb(0, 255, 210), M.Neon, Vector3.new(0.16, 0.16, 0) }, { "b", Vector3.new(0.09, 0.09, 0.09), rgb(255, 230, 60), M.Neon, Vector3.new(-0.12, 0.26, 0.05) } },
	leaf = { { "o", Vector3.new(0.34, 0.34, 0.34), rgb(84, 160, 62), M.Grass, Vector3.zero }, { "o", Vector3.new(0.2, 0.2, 0.2), rgb(126, 196, 84), M.Grass, Vector3.new(0.18, 0.06, 0) }, { "o", Vector3.new(0.12, 0.12, 0.12), rgb(255, 190, 224), M.SmoothPlastic, Vector3.new(0, 0.2, 0) } },
	heart = { { "b", Vector3.new(0.2, 0.2, 0.1), rgb(255, 60, 120), M.Neon, Vector3.new(0, 0.1, 0), 0, 45 }, { "z", Vector3.new(0.2, 0.2, 0.1), rgb(255, 60, 120), M.Neon, Vector3.new(-0.07, 0.17, 0) }, { "z", Vector3.new(0.2, 0.2, 0.1), rgb(255, 60, 120), M.Neon, Vector3.new(0.07, 0.17, 0) } },
	vent = { { "v", Vector3.new(0.16, 0.24, 0.16), "t", M.Metal, Vector3.zero }, { "v", Vector3.new(0.1, 0.27, 0.1), "g", M.Neon, Vector3.zero } },
	bolt = { { "v", Vector3.new(0.18, 0.1, 0.18), rgb(214, 222, 230), M.Metal, Vector3.zero } },
	shard = { { "w", Vector3.new(0.12, 0.4, 0.14), "g", M.Neon, Vector3.zero, 0.1 } },
	lava = { { "b", Vector3.new(0.3, 0.07, 0.12), "g", M.Neon, Vector3.zero, 0, 28 }, { "b", Vector3.new(0.2, 0.06, 0.12), rgb(255, 210, 80), M.Neon, Vector3.new(0.12, -0.12, 0), 0, -34 }, { "o", Vector3.new(0.13, 0.13, 0.13), rgb(255, 170, 50), M.Neon, Vector3.new(-0.12, 0.1, 0) } },
	frost = { { "w", Vector3.new(0.13, 0.5, 0.13), rgb(222, 246, 255), M.Ice, Vector3.zero, 0.15 }, { "w", Vector3.new(0.1, 0.3, 0.1), "g", M.Neon, Vector3.new(0.12, -0.04, 0), 0.35, -22 }, { "w", Vector3.new(0.1, 0.26, 0.1), rgb(236, 250, 255), M.Ice, Vector3.new(-0.12, -0.05, 0), 0.1, 24 } },
	coil = { { "v", Vector3.new(0.12, 0.44, 0.12), "t", M.Metal, Vector3.zero }, { "v", Vector3.new(0.22, 0.05, 0.22), "g", M.Neon, Vector3.new(0, -0.08, 0) }, { "v", Vector3.new(0.2, 0.05, 0.2), "g", M.Neon, Vector3.new(0, 0.05, 0) }, { "o", Vector3.new(0.17, 0.17, 0.17), "g", M.Neon, Vector3.new(0, 0.22, 0) } },
	barrel = { { "v", Vector3.new(0.24, 0.34, 0.24), rgb(196, 170, 30), M.Metal, Vector3.zero }, { "v", Vector3.new(0.26, 0.09, 0.26), "g", M.Neon, Vector3.new(0, 0.02, 0) } },
	orb = { { "o", Vector3.new(0.26, 0.26, 0.26), rgb(8, 2, 20), M.SmoothPlastic, Vector3.new(0, 0.06, 0) }, { "o", Vector3.new(0.36, 0.36, 0.36), "g", M.ForceField, Vector3.new(0, 0.06, 0), 0.1 }, { "o", Vector3.new(0.09, 0.09, 0.09), "g", M.Neon, Vector3.new(0.22, 0.2, 0) } },
	ray = { { "w", Vector3.new(0.09, 0.52, 0.12), "g", M.Neon, Vector3.zero }, { "w", Vector3.new(0.08, 0.34, 0.1), "g", M.Neon, Vector3.new(0.14, -0.04, 0), 0, -30 }, { "w", Vector3.new(0.08, 0.34, 0.1), "g", M.Neon, Vector3.new(-0.14, -0.04, 0), 0, 30 } },
	ghost = { { "b", Vector3.new(0.4, 0.05, 0.12), "g", M.Neon, Vector3.new(0.06, 0, 0), 0.3 }, { "b", Vector3.new(0.26, 0.05, 0.12), rgb(255, 40, 170), M.Neon, Vector3.new(-0.08, 0.1, 0), 0.3 } },
}

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------

local function hash(text: string): number
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

local function outward(direction: Vector3): CFrame
	local up = direction.Unit
	local side = if math.abs(up.Z) < 0.95 then up:Cross(Vector3.zAxis).Unit else Vector3.xAxis
	return CFrame.fromMatrix(Vector3.zero, side, up)
end

function PartModels.pieces(look: any, detail: number?): { Piece }
	local shape = type(look) == "table" and shapeOf(look.DefinitionId) or nil
	if shape == nil then
		return {}
	end
	local definition = Components.Definitions[look.DefinitionId]
	local line = string.match(look.DefinitionId, "_(%w+)$") or "Mk1"
	local paint = PAINT[look.DefinitionId] or PAINT[(definition and definition.Line) or line] or PAINT.Mk1
	local variant = VARIANTS[look.Variant]
	local mutation = MUTATIONS[look.Mutation]
	local rng = Random.new(if type(look.Seed) == "number" then look.Seed else hash(look.DefinitionId))
	local wear = PartModels.wear(look.Condition)
	if look.Variant == "Weathered" then
		wear = math.min(1, wear + 0.35)
	end
	local accent = paint.a or rarityColor(look.Rarity)
	local glow = (variant and variant.g) or (mutation and mutation.g) or paint.g or rarityColor(look.Rarity):Lerp(WHITE, 0.15)
	local shine = (if variant and variant.shine then variant.shine else 0) + (if mutation and mutation.shine then mutation.shine else 0)
	if wear < 0.1 then
		shine += 0.1 -- pristine: polished
	end

	local function recolor(color: Color3, material: Enum.Material): (Color3, Enum.Material)
		for _, style in { mutation, variant } do
			if style and style.all then
				color = color:Lerp(style.all, style.mix)
				material = if style.m then style.m else material
			end
		end
		return color, material
	end

	local function paintOf(role: string): (Color3, Enum.Material, number, number)
		if role == "g" then
			return if wear > 0.85 then glow:Lerp(Color3.new(), 0.45) else glow, M.Neon, 0, 0
		elseif role == "a" then
			return accent, paint.am or M.SmoothPlastic, 0, shine * 0.5
		elseif role == "r" then
			return rgb(28, 28, 32), M.Rubber, 0, 0
		elseif role == "l" then
			return (paint.g or accent):Lerp(WHITE, 0.5), if paint.pm == M.Snow then M.Ice else M.Glass, 0.25, 0.1
		elseif role == "t" then
			local color, material = paint.t, M.Metal
			if variant and variant.t then
				return variant.t, variant.tm or M.Metal, 0, 0.1
			end
			color, material = recolor(color, material)
			return color, material, 0, shine + 0.08
		end
		local color, material = recolor(paint[role] or paint.b, if role == "p" then paint.pm else paint.bm)
		if role == "d" and variant and variant.all then
			color = color:Lerp(Color3.new(), 0.35)
		end
		return color, material, 0, shine
	end

	local source = parse(shape)
	local count = math.max(3, math.ceil(#source * math.clamp(detail or 1, 0.1, 1)))
	local full = count >= #source
	local list: { Piece } = {}

	local function add(jointKey: string, piece: any, isMirror: boolean)
		local copy = table.clone(piece)
		copy.Joint = JOINTS[jointKey] .. (if LIMB[jointKey] then (if isMirror then "R" else "L") else "")
		if isMirror then
			copy.Offset = mirror(piece.Offset)
		end
		table.insert(list, copy)
	end
	local function addBoth(jointKey: string, piece: any, mirrored: boolean)
		add(jointKey, piece, false)
		if LIMB[jointKey] then
			add(jointKey, piece, true)
		elseif mirrored then
			local other = table.clone(piece)
			other.Offset = mirror(piece.Offset)
			table.insert(list, other)
			other.Joint = JOINTS[jointKey]
		end
	end

	for i, s in source do
		-- Draw the same random numbers for every piece whatever the detail, so near and far robots match.
		local rustRoll, tintRoll, tiltA, tiltB, dropRoll = rng:NextNumber(), rng:NextInteger(1, #RUST), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber()
		if i > count or (s.Loose and wear > 0.8 and dropRoll < 0.75) then
			continue
		end
		local color, material, transparency, reflectance = paintOf(s.Role)
		local offset = s.Offset
		local isMetal = s.Role == "b" or s.Role == "p" or s.Role == "d" or s.Role == "t"
		if isMetal and wear > 0.15 then
			-- Wear: dirt first, then rust eats whole plates.
			color = color:Lerp(RUST[tintRoll], math.clamp((wear - 0.15) * (0.55 + rustRoll * 0.6), 0, 0.8))
			if rustRoll < (wear - 0.35) * 1.2 then
				material = M.CorrodedMetal
			end
			reflectance *= 1 - wear
		elseif s.Role == "a" and wear > 0.4 then
			color = color:Lerp(RUST[tintRoll], (wear - 0.4) * 0.6)
		end
		if mutation and mutation.prism and (s.Role == "p" or s.Role == "a") then
			color = Color3.fromHSV((i * 0.13 + rustRoll * 0.1) % 1, 0.55, 1)
		end
		if variant and variant.see and s.Role ~= "g" then
			transparency = math.max(transparency, variant.see)
		end
		if wear > 0.5 and i > 3 and s.Role ~= "g" then
			offset *= CFrame.Angles(0, 0, math.rad(tiltA * (wear - 0.4) * 16)) * CFrame.Angles(math.rad(tiltB * (wear - 0.4) * 10), 0, 0)
		end
		addBoth(s.Joint, {
			Offset = offset, Size = s.Size, Shape = s.Shape, Color = color, Material = material,
			Transparency = transparency, Reflectance = math.clamp(reflectance, 0, 0.6), Role = s.Role,
		}, s.Mirror)
	end

	local category = definition and definition.Category or string.match(look.DefinitionId, "^(%a+)_")
	local spots = SPOTS[category :: string]
	local function grow(kind: string, first: number, last: number)
		for n = first, last do
			local spot = spots[n]
			local base = CFrame.new(spot[2]) * outward(spot[3]) * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0)
			local size = rng:NextNumber(0.85, 1.25)
			for _, e in EXTRAS[kind] do
				local color = e[3]
				if color == "g" then
					color = glow
				elseif color == "t" then
					color = (variant and variant.t) or paint.t
				end
				addBoth(spot[1], {
					Offset = base * CFrame.new((e[5] + Vector3.new(0, e[2].Y * 0.35, 0)) * size) * CFrame.Angles(0, 0, math.rad(e[7] or 0)),
					Size = e[2] * size, Shape = e[1], Color = color, Material = e[4], Transparency = e[6] or 0, Reflectance = 0,
					Role = if e[4] == M.Neon then "g" else "x",
				}, false)
			end
		end
	end
	if variant and variant.extra then
		grow(variant.extra, 1, if full then 4 else 1)
	end
	if mutation and mutation.extra then
		grow(mutation.extra, 2, if full then 3 else 2)
	end

	-- Scratches: thin bare-metal cuts on the big plates.
	if full and wear > 0.3 then
		for n = 1, math.floor((wear - 0.2) * 7) do
			local s = source[rng:NextInteger(1, math.min(4, #source))]
			local along, up, angle, long = rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.3, 0.3), rng:NextNumber(20, 70), rng:NextNumber(0.25, 0.5)
			if s.Shape == "b" then
				addBoth(s.Joint, {
					Offset = s.Offset * CFrame.new(s.Size.X * along, s.Size.Y * up, -s.Size.Z / 2 - 0.005) * CFrame.Angles(0, 0, math.rad(if n % 2 == 0 then angle else -angle)),
					Size = Vector3.new(math.min(long, s.Size.X * 0.6), 0.035, 0.03), Shape = "b", Color = rgb(196, 190, 182), Material = M.Metal,
					Transparency = 0, Reflectance = 0, Role = "x",
				}, false)
			end
		end
	end
	return list
end

-- The offset a piece's Roblox part needs on top of its own: cylinders lie along X in Roblox.
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local FORWARD = CFrame.Angles(0, math.rad(90), 0)

function PartModels.make(piece: any, scale: number): (BasePart, CFrame)
	local part: any
	local size, offset = piece.Size, piece.Offset
	if piece.Shape == "w" then
		part = Instance.new("WedgePart")
	else
		part = Instance.new("Part")
		if piece.Shape == "o" then
			part.Shape = Enum.PartType.Ball
			size = Vector3.one * size.X
		elseif piece.Shape == "x" then
			part.Shape = Enum.PartType.Cylinder
		elseif piece.Shape == "v" then
			part.Shape = Enum.PartType.Cylinder
			size = Vector3.new(size.Y, size.X, size.X)
			offset *= UPRIGHT
		elseif piece.Shape == "z" then
			part.Shape = Enum.PartType.Cylinder
			size = Vector3.new(size.Z, size.X, size.X)
			offset *= FORWARD
		end
	end
	part.Name = "Piece"
	part.Size = size * scale
	part.Color = piece.Color
	part.Material = piece.Material
	part.Transparency = piece.Transparency
	part.Reflectance = piece.Reflectance
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = piece.Role ~= "g" and piece.Role ~= "x"
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part, offset.Rotation + offset.Position * scale
end

return PartModels
