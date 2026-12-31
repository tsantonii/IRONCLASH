--!strict
--[[
	PartAura
	Owner: Person 3 (World, UI and Events), with Person 2 (Combat). CLIENT-ONLY visuals.

	The small effect that goes with how a part looks: Winter parts breathe frost and shed snow, Solar ones give
	off warm light, Molten ones burn. A mutation or a special look has its own effect on top of its parts line's.
	Worn Mk1 parts have none, so a special robot stands out.

	  PartAura.attach(places, looks, scale, level)    RobotRig calls it for every robot in the world
	      places = { [body part name] = BasePart }, looks = { [category] = look }, level 0..1 = how much
	  PartAura.effects(look) -> { string }             which effects a part has (pure)
	  PartAura.SetReduced(on)                          "Reduce effects": switches every aura off or on

	Particles are kept few: a whole robot stays under MAX_RATE a second whatever it wears.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Components = require(ReplicatedStorage.Config.Components) :: any

local PartAura = {}

local MAX_RATE = 45
local MAX_EFFECTS = 4 -- different ones on one robot

local rgb = Color3.fromRGB
local FILES = "rbxasset://textures/particles/"

-- Where each category's effect comes from.
local PLACES: { [string]: { string } } = {
	Skeleton = { "ShinL", "ShinR" }, Systems = { "ForearmL", "ForearmR" }, Neuroptics = { "Head" }, Wiring = { "Torso" }, Shell = { "Torso" },
}

-- Kinds of particle. Size and Speed are for a robot of scale 1. Light = how much it glows by itself.
type Kind = { Texture: string, Size: { number }, Life: { number }, Speed: { number }, Accel: Vector3, Alpha: number, Light: number, Rate: number, Spread: number?, Spin: number?, Drag: number?, Down: boolean? }
local KINDS: { [string]: Kind } = {
	-- Cold air that sinks and rolls off.
	Mist = { Texture = "smoke_main.dds", Size = { 0.8, 2.3 }, Life = { 1.2, 2 }, Speed = { 0.2, 0.7 }, Accel = Vector3.new(0, -0.9, 0), Alpha = 0.62, Light = 0.35, Rate = 12, Spin = 30, Down = true },
	-- Smoke that climbs.
	Smoke = { Texture = "smoke_main.dds", Size = { 0.6, 1.8 }, Life = { 1, 1.8 }, Speed = { 0.5, 1.2 }, Accel = Vector3.new(0, 0.8, 0), Alpha = 0.5, Light = 0, Rate = 10, Spin = 40 },
	-- A ghostly light that climbs.
	Wisp = { Texture = "smoke_main.dds", Size = { 1, 0.2 }, Life = { 0.9, 1.5 }, Speed = { 0.7, 1.5 }, Accel = Vector3.new(0, 1.4, 0), Alpha = 0.4, Light = 1, Rate = 12, Spin = 60 },
	Flame = { Texture = "fire_main.dds", Size = { 1.15, 0.25 }, Life = { 0.45, 0.8 }, Speed = { 1, 2 }, Accel = Vector3.new(0, 2.5, 0), Alpha = 0.15, Light = 1, Rate = 16, Spin = 60 },
	-- Hot specks flung up.
	Embers = { Texture = "fire_sparks_main.dds", Size = { 0.7, 0.2 }, Life = { 0.8, 1.6 }, Speed = { 1, 2.4 }, Accel = Vector3.new(0, 1.2, 0), Alpha = 0, Light = 1, Rate = 12, Spread = 40 },
	-- Electric sparks that jump off and drop.
	Sparks = { Texture = "sparkles_main.dds", Size = { 0.55, 0.1 }, Life = { 0.2, 0.45 }, Speed = { 3, 6 }, Accel = Vector3.new(0, -9, 0), Alpha = 0, Light = 1, Rate = 18, Spread = 180, Drag = 2 },
	-- A glint of polished metal.
	Glint = { Texture = "sparkles_main.dds", Size = { 0, 0.85 }, Life = { 0.4, 0.8 }, Speed = { 0, 0.05 }, Accel = Vector3.zero, Alpha = 0, Light = 1, Rate = 6, Spin = 90 },
	-- Specks that hang in the air.
	Motes = { Texture = "sparkles_main.dds", Size = { 0.6, 0.2 }, Life = { 1.4, 2.4 }, Speed = { 0.2, 0.7 }, Accel = Vector3.new(0, 0.25, 0), Alpha = 0, Light = 1, Rate = 12, Spread = 180 },
	-- Snow that falls.
	Snow = { Texture = "sparkles_main.dds", Size = { 0.5, 0.34 }, Life = { 1.4, 2.2 }, Speed = { 0.3, 0.8 }, Accel = Vector3.new(0, -1.1, 0), Alpha = 0, Light = 0.7, Rate = 14, Spread = 180, Drag = 0.6 },
	-- Drops that fall quickly.
	Drops = { Texture = "sparkles_main.dds", Size = { 0.5, 0.2 }, Life = { 0.5, 0.9 }, Speed = { 0.4, 1 }, Accel = Vector3.new(0, -7, 0), Alpha = 0.05, Light = 0.4, Rate = 12, Spread = 120 },
	Bubbles = { Texture = "explosion01_shockwave_main.dds", Size = { 0.2, 0.6 }, Life = { 1, 1.7 }, Speed = { 0.4, 0.9 }, Accel = Vector3.new(0, 0.9, 0), Alpha = 0.35, Light = 0.6, Rate = 9, Spread = 60 },
	Squares = { Texture = "SquareParticle.png", Size = { 0.36, 0.2 }, Life = { 0.4, 0.9 }, Speed = { 0.5, 1.6 }, Accel = Vector3.new(0, 0.6, 0), Alpha = 0, Light = 1, Rate = 12, Spread = 180 },
	-- Pulled inward and gone.
	Vortex = { Texture = "forcefield_vortex_main.dds", Size = { 1.6, 0.1 }, Life = { 0.8, 1.3 }, Speed = { 0, 0 }, Accel = Vector3.zero, Alpha = 0.5, Light = 0.8, Rate = 4, Spin = 260 },
}

-- { kind, colour, end colour?, rate? }
type Effect = { Emit: { { any } }, Light: Color3? }
local EFFECTS: { [string]: Effect } = {
	-- Parts lines
	Apex = { Emit = { { "Glint", rgb(120, 190, 255), nil, 0.7 } } },
	Vector = { Emit = { { "Motes", rgb(150, 245, 255), rgb(240, 255, 255), 0.7 } } },
	Bastion = { Emit = { { "Smoke", rgb(150, 140, 118), rgb(110, 104, 92), 0.6 } } },
	Obsidian = { Emit = { { "Mist", rgb(96, 50, 160), rgb(40, 16, 80), 0.8 }, { "Glint", rgb(200, 140, 255), nil, 0.6 } } },
	Solar = { Emit = { { "Motes", rgb(255, 214, 110), rgb(255, 140, 40) } }, Light = rgb(255, 190, 90) },
	Winter = { Emit = { { "Mist", rgb(214, 240, 255), rgb(160, 214, 255) }, { "Snow", rgb(255, 255, 255) } }, Light = rgb(150, 215, 255) },
	Hallow = { Emit = { { "Wisp", rgb(150, 255, 70), rgb(255, 130, 30) } }, Light = rgb(150, 255, 70) },
	Tide = { Emit = { { "Drops", rgb(110, 235, 255), rgb(230, 252, 255) }, { "Bubbles", rgb(150, 240, 255), nil, 0.7 } } },
	Malfunction = { Emit = { { "Sparks", rgb(0, 255, 200), rgb(255, 220, 90) } } },
	Overgrowth = { Emit = { { "Motes", rgb(255, 170, 220), rgb(150, 230, 110) } } },
	Spark = { Emit = { { "Motes", rgb(255, 110, 170), rgb(255, 210, 225) } } },
	-- Boss parts
	Skeleton_BlockBoss = { Emit = { { "Smoke", rgb(190, 184, 170), nil, 0.7 } } },
	Shell_Warden = { Emit = { { "Smoke", rgb(60, 60, 70) }, { "Embers", rgb(255, 70, 50), nil, 0.5 } } },
	Neuroptics_Regent = { Emit = { { "Glint", rgb(248, 200, 80) }, { "Wisp", rgb(200, 90, 255), nil, 0.5 } } },
	Wiring_VoltageQueen = { Emit = { { "Sparks", rgb(250, 240, 90), rgb(160, 120, 255) } }, Light = rgb(250, 240, 120) },
	Skeleton_Colossus = { Emit = { { "Smoke", rgb(192, 184, 164), nil, 0.6 }, { "Motes", rgb(90, 230, 255), nil, 0.6 } } },
	Systems_Inferno = { Emit = { { "Flame", rgb(255, 170, 60), rgb(255, 60, 10) }, { "Embers", rgb(255, 140, 40), nil, 0.6 } }, Light = rgb(255, 120, 30) },
	Shell_TheWall = { Emit = { { "Smoke", rgb(150, 100, 84), nil, 0.7 } } },
	Systems_Omega = { Emit = { { "Embers", rgb(255, 50, 50) } }, Light = rgb(255, 60, 60) },
	Neuroptics_Champion = { Emit = { { "Glint", rgb(255, 236, 160) } }, Light = rgb(255, 230, 150) },
	Shell_Regent = { Emit = { { "Glint", rgb(248, 200, 80) }, { "Wisp", rgb(200, 90, 255), nil, 0.5 } } },
	Shell_Omega = { Emit = { { "Embers", rgb(255, 50, 50) } }, Light = rgb(255, 60, 60) },
	Shell_Champion = { Emit = { { "Glint", rgb(255, 236, 160) } }, Light = rgb(255, 230, 150) },
	Shell_BlockBoss = { Emit = { { "Smoke", rgb(190, 184, 170), nil, 0.7 } } },
	Skeleton_Warden = { Emit = { { "Smoke", rgb(60, 60, 70), nil, 0.7 } } },
	Shell_Lodestone = { Emit = { { "Sparks", rgb(255, 90, 120), rgb(220, 224, 240), 0.8 } }, Light = rgb(255, 90, 120) },
	Skeleton_Lodestone = { Emit = { { "Sparks", rgb(255, 90, 120), rgb(220, 224, 240), 0.8 } }, Light = rgb(255, 90, 120) },
	Shell_Ringmaster = { Emit = { { "Glint", rgb(255, 220, 110) }, { "Motes", rgb(255, 90, 90), rgb(255, 220, 110), 0.6 } } },
	Skeleton_Ringmaster = { Emit = { { "Glint", rgb(255, 220, 110) }, { "Motes", rgb(255, 90, 90), rgb(255, 220, 110), 0.6 } } },
	Shell_JadeEmperor = { Emit = { { "Wisp", rgb(120, 255, 180), rgb(40, 160, 106), 0.7 }, { "Glint", rgb(240, 206, 110), nil, 0.7 } }, Light = rgb(120, 255, 180) },
	Skeleton_JadeEmperor = { Emit = { { "Wisp", rgb(120, 255, 180), rgb(40, 160, 106), 0.7 }, { "Glint", rgb(240, 206, 110), nil, 0.7 } }, Light = rgb(120, 255, 180) },
	Shell_TyrantRex = { Emit = { { "Smoke", rgb(110, 100, 70), nil, 0.7 }, { "Embers", rgb(255, 60, 40), nil, 0.5 } } },
	Skeleton_TyrantRex = { Emit = { { "Smoke", rgb(110, 100, 70), nil, 0.7 }, { "Embers", rgb(255, 60, 40), nil, 0.5 } } },
	Shell_BlackSun = { Emit = { { "Vortex", rgb(255, 140, 40), rgb(40, 10, 60) }, { "Embers", rgb(255, 150, 50), nil, 0.6 } }, Light = rgb(255, 130, 30) },
	Skeleton_BlackSun = { Emit = { { "Vortex", rgb(255, 140, 40), rgb(40, 10, 60) }, { "Embers", rgb(255, 150, 50), nil, 0.6 } }, Light = rgb(255, 130, 30) },
	Shell_IroncladZero = { Emit = { { "Glint", rgb(255, 244, 200) }, { "Motes", rgb(255, 236, 150), nil, 0.8 } }, Light = rgb(255, 236, 170) },
	Skeleton_IroncladZero = { Emit = { { "Glint", rgb(255, 244, 200) }, { "Motes", rgb(255, 236, 150), nil, 0.8 } }, Light = rgb(255, 236, 170) },
	-- Special looks
	Chrome = { Emit = { { "Glint", rgb(240, 248, 255) } } },
	Gilded = { Emit = { { "Glint", rgb(255, 220, 110), nil, 1.4 } } },
	Neon = { Emit = { { "Motes", rgb(80, 255, 190), rgb(60, 200, 255) } }, Light = rgb(80, 255, 190) },
	Founders = { Emit = { { "Glint", rgb(255, 214, 96) }, { "Motes", rgb(90, 190, 255), nil, 0.6 } } },
	Warlord = { Emit = { { "Embers", rgb(255, 80, 40), rgb(150, 20, 20) } } },
	Frozen = { Emit = { { "Mist", rgb(220, 246, 255), rgb(150, 214, 255), 1.2 }, { "Glint", rgb(220, 248, 255), nil, 0.7 } }, Light = rgb(160, 225, 255) },
	Phantom = { Emit = { { "Wisp", rgb(180, 110, 255), rgb(80, 40, 170) } }, Light = rgb(170, 100, 255) },
	Infernal = { Emit = { { "Flame", rgb(255, 190, 70), rgb(240, 50, 10) }, { "Embers", rgb(255, 150, 50), nil, 0.6 } }, Light = rgb(255, 130, 40) },
	Pixelated = { Emit = { { "Squares", rgb(0, 255, 200), rgb(255, 0, 200) } } },
	Overgrown = { Emit = { { "Motes", rgb(170, 255, 120), rgb(230, 255, 150) } } },
	Lovestruck = { Emit = { { "Motes", rgb(255, 90, 150), rgb(255, 200, 220), 1.2 } } },
	-- Mutations
	Overclocked = { Emit = { { "Sparks", rgb(120, 220, 255), rgb(255, 255, 255) }, { "Smoke", rgb(170, 190, 210), nil, 0.5 } } },
	Galvanized = { Emit = { { "Glint", rgb(200, 240, 226) } } },
	Corrupted = { Emit = { { "Smoke", rgb(110, 14, 60), rgb(20, 0, 14) }, { "Squares", rgb(230, 30, 90), nil, 0.4 } } },
	Prismatic = { Emit = { { "Glint", rgb(255, 90, 90), nil, 0.6 }, { "Glint", rgb(90, 255, 130), nil, 0.6 }, { "Glint", rgb(90, 160, 255), nil, 0.6 } } },
	Glitched = { Emit = { { "Squares", rgb(0, 255, 220), rgb(255, 0, 200), 1.2 } } },
	Molten = { Emit = { { "Flame", rgb(255, 150, 40), rgb(200, 30, 0), 0.8 }, { "Embers", rgb(255, 180, 70) } }, Light = rgb(255, 110, 30) },
	Cryogenic = { Emit = { { "Mist", rgb(200, 240, 255), rgb(120, 200, 255), 1.4 } }, Light = rgb(130, 215, 255) },
	Voltaic = { Emit = { { "Sparks", rgb(255, 240, 80), rgb(255, 255, 220), 1.2 } }, Light = rgb(255, 236, 90) },
	Irradiated = { Emit = { { "Wisp", rgb(150, 255, 40), rgb(40, 120, 0) }, { "Bubbles", rgb(190, 255, 80), nil, 0.7 } }, Light = rgb(150, 255, 40) },
	Voidtouched = { Emit = { { "Vortex", rgb(120, 60, 255), rgb(20, 0, 60) }, { "Mist", rgb(70, 30, 140), rgb(10, 0, 30), 0.6 } }, Light = rgb(130, 70, 255) },
	Radiant = { Emit = { { "Glint", rgb(255, 240, 180) }, { "Motes", rgb(255, 226, 130) } }, Light = rgb(255, 232, 150) },
}
PartAura.Effects = EFFECTS

local reduced = false
local live: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function PartAura.SetReduced(on: boolean)
	reduced = on
	for thing in live do
		(thing :: any).Enabled = not on
	end
end

-- The special ones first: they are what the player paid or got lucky for.
function PartAura.effects(look: any): { string }
	local list = {}
	if type(look) ~= "table" or type(look.DefinitionId) ~= "string" then
		return list
	end
	if look.Mutation and EFFECTS[look.Mutation] then
		table.insert(list, look.Mutation)
	end
	if look.Variant and EFFECTS[look.Variant] then
		table.insert(list, look.Variant)
	end
	local definition = Components.Definitions[look.DefinitionId]
	local line = (definition and definition.Line) or string.match(look.DefinitionId, "_(%w+)$")
	if EFFECTS[look.DefinitionId] then
		table.insert(list, look.DefinitionId)
	elseif line and EFFECTS[line] then
		table.insert(list, line)
	end
	return list
end

local function emitter(spec: { any }, rate: number, scale: number, parent: BasePart)
	local kind = KINDS[spec[1]]
	local color, last = spec[2] :: Color3, (spec[3] or spec[2]) :: Color3
	local e = Instance.new("ParticleEmitter")
	e.Name = "Aura"
	e.Texture = FILES .. kind.Texture
	e.Color = ColorSequence.new(color, last)
	local from, to = kind.Size[1] * scale, kind.Size[2] * scale
	if spec[1] == "Glint" then
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, to), NumberSequenceKeypoint.new(1, 0) })
	else
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, from, from * 0.25), NumberSequenceKeypoint.new(1, to, to * 0.25) })
	end
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, kind.Alpha), NumberSequenceKeypoint.new(0.6, kind.Alpha + (1 - kind.Alpha) * 0.3), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(kind.Life[1], kind.Life[2])
	e.Speed = NumberRange.new(kind.Speed[1] * scale, kind.Speed[2] * scale)
	e.Acceleration = kind.Accel * scale
	e.LightEmission = kind.Light
	e.LightInfluence = 1 - kind.Light
	e.Rate = rate
	e.Drag = kind.Drag or 0
	e.SpreadAngle = Vector2.new(kind.Spread or 25, kind.Spread or 25)
	e.EmissionDirection = if kind.Down then Enum.NormalId.Bottom else Enum.NormalId.Top
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-(kind.Spin or 0), kind.Spin or 0)
	e.ZOffset = 0.3 * scale -- in front of the armour it comes from
	e.Enabled = not reduced
	e.Parent = parent
	live[e] = true
end

function PartAura.attach(places: { [string]: BasePart }, looks: { [string]: any }, scale: number, level: number)
	-- Which effects, and on which body parts.
	local where: { [string]: { BasePart } } = {}
	local order: { string } = {}
	for category, look in looks do
		for rank, id in PartAura.effects(look) do
			if not where[id] then
				where[id] = {}
				table.insert(order, id)
			end
			-- A part with something special shows its line's effect only where it has no other.
			if rank == 1 or #where[id] == 0 then
				for _, name in PLACES[category] or {} do
					local part = places[name]
					if part and not table.find(where[id], part) then
						table.insert(where[id], part)
					end
				end
			end
		end
	end
	if #order == 0 then
		return
	end
	table.sort(order, function(a, b)
		if #where[a] ~= #where[b] then
			return #where[a] > #where[b]
		end
		return a < b
	end)
	-- What it would all come to, then scaled down to fit.
	local total = 0
	local function rateOf(id: string, spec: { any }): number
		return KINDS[spec[1]].Rate * (spec[4] or 1) * math.min(1.8, 0.7 + 0.2 * #where[id])
	end
	for i = 1, math.min(#order, MAX_EFFECTS) do
		for _, spec in EFFECTS[order[i]].Emit do
			total += rateOf(order[i], spec)
		end
	end
	local share = math.min(1, MAX_RATE / total) * level
	local lit = false
	for i = 1, math.min(#order, MAX_EFFECTS) do
		local id = order[i]
		local effect, parts = EFFECTS[id], where[id]
		for _, spec in effect.Emit do
			for _, part in parts do
				emitter(spec, rateOf(id, spec) * share / #parts, scale, part)
			end
		end
		if effect.Light and not lit and level >= 0.8 and places.Torso then
			lit = true
			local light = Instance.new("PointLight")
			light.Name = "AuraLight"
			light.Color = effect.Light
			light.Brightness = 0.7
			light.Range = 7 * scale
			light.Enabled = not reduced
			light.Parent = places.Torso
			live[light] = true
		end
	end
end

return PartAura
