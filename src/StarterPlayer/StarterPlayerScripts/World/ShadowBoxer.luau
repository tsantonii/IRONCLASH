--!strict
--[[
	ShadowBoxer
	Owner: Person 3 (World, UI and Events)

	A bronze champion robot that shadow-boxes in place: what the flying screens show when no fight is on
	(World/LiveBoard). It works through short combinations with real pauses, shifts its weight, slips and guards
	between them, so it never looks like a loop.

	ShadowBoxer.new(parent, base, scale) -> boxer    inside a WorldModel of a ViewportFrame
	boxer:Step(dt), boxer:Destroy()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RobotRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("RobotRig")) :: any

local ShadowBoxer = {}
ShadowBoxer.__index = ShadowBoxer

local BRONZE = Color3.fromRGB(148, 104, 62)
local DEEP = Color3.fromRGB(96, 68, 44)
local GOLD = Color3.fromRGB(206, 160, 84)
local GLOVE = Color3.fromRGB(122, 46, 36)

-- { animation, speed }. Punches overlap a little: the next one starts before the last has settled.
local COMBOS = {
	{ { "Jab", 1 }, { "Jab", 1.1 }, { "Cross", 1 } },
	{ { "Dodge", 0.9 }, { "Cross", 1.05 }, { "Jab", 1.1 }, { "Heavy", 0.95 } },
	{ { "Jab", 1.1 }, { "Cross", 1.05 }, { "Jab", 1.15 }, { "Cross", 1.05 } },
	{ { "Block", 0.9 }, { "Dodge", 0.95 }, { "Heavy", 0.9 } },
	{ { "Jab", 1 }, { "Block", 1 }, { "Cross", 1 } },
	{ { "Dodge", 1 }, { "Dodge", 1 }, { "Jab", 1.15 }, { "Cross", 1.1 }, { "Heavy", 0.9 } },
}
local OVERLAP = 0.86 -- share of an animation before the next begins

-- What makes the plain robot a champion: round gloves, headgear, a title belt, shoulder guards and boots.
-- Sizes are for scale 1, measured from the middle of each body part (front is -Z).
local function dress(rig: any, scale: number)
	local function add(parent: string, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Name = "Champion" .. parent
		p.Shape = shape
		p.Size = size * scale
		p.Color = color
		p.Material = Enum.Material.Metal
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		rig:AddPart(parent, p, CFrame.new(offset.Position * scale) * offset.Rotation)
	end
	local ball, block, tube = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
	local up = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder standing up
	local forward = CFrame.Angles(0, math.rad(90), 0) -- a disc facing the front
	for side, x in { L = -1, R = 1 } do
		local inner = -x
		add("Forearm" .. side, ball, Vector3.one * 1.42, CFrame.new(0, -0.55, -0.05), GLOVE)
		add("Forearm" .. side, ball, Vector3.one * 0.58, CFrame.new(inner * 0.5, -0.42, -0.5), GLOVE)
		add("Forearm" .. side, tube, Vector3.new(0.34, 1.12, 1.12), CFrame.new(0, 0.2, 0) * up, GOLD)
		add("Forearm" .. side, ball, Vector3.one * 0.86, CFrame.new(0, 0.6, 0), DEEP) -- elbow
		add("UpperArm" .. side, ball, Vector3.one * 1.3, CFrame.new(0, 0.42, 0), BRONZE) -- shoulder
		add("Head", block, Vector3.new(0.24, 0.62, 0.62), CFrame.new(x * 0.6, -0.12, -0.18), GLOVE) -- cheek guard
		add("Torso", block, Vector3.new(1, 0.72, 0.26), CFrame.new(x * 0.54, 0.42, -0.86) * CFrame.Angles(math.rad(-7), 0, 0), BRONZE) -- chest
		add("Thigh" .. side, block, Vector3.new(0.96, 0.66, 1), CFrame.new(0, 0.22, 0), GLOVE) -- trunks
		add("Thigh" .. side, block, Vector3.new(0.06, 0.66, 0.34), CFrame.new(x * 0.5, 0.22, 0), GOLD)
		add("Shin" .. side, ball, Vector3.one * 0.84, CFrame.new(0, 0.58, 0.02), BRONZE) -- knee
		add("Shin" .. side, block, Vector3.new(0.95, 0.14, 1.18), CFrame.new(0, 0.2, 0), GOLD) -- boot top
		add("Shin" .. side, block, Vector3.new(0.97, 0.16, 1.5), CFrame.new(0, -0.53, -0.16), DEEP) -- sole
	end
	for i = 0, 2 do
		add("Torso", block, Vector3.new(1.05 - i * 0.12, 0.16, 0.16), CFrame.new(0, -0.18 - i * 0.24, -0.78), DEEP) -- stomach plates
	end
	add("Torso", tube, Vector3.new(0.4, 0.78, 0.78), CFrame.new(0, 1.08, 0) * up, DEEP) -- neck
	add("Head", block, Vector3.new(1.26, 0.3, 1.16), CFrame.new(0, 0.4, 0), GLOVE)
	add("Head", block, Vector3.new(0.18, 0.3, 1), CFrame.new(0, 0.64, 0), GOLD)
	add("Hips", block, Vector3.new(2.02, 0.36, 1.12), CFrame.new(0, 0.2, 0), DEEP)
	add("Hips", tube, Vector3.new(0.16, 0.94, 0.94), CFrame.new(0, 0.2, -0.6) * forward, GOLD)
	add("Hips", tube, Vector3.new(0.22, 0.5, 0.5), CFrame.new(0, 0.2, -0.62) * forward, GLOVE)
end

function ShadowBoxer.new(parent: Instance, base: CFrame, scale: number)
	local self = setmetatable({}, ShadowBoxer)
	self.Base = base
	self.Scale = scale
	self.Rig = RobotRig.new(nil, { Scale = scale, Tint = BRONZE, Name = "Champion", Parent = parent, Direct = true })
	for _, part in self.Rig.Model:GetDescendants() do
		if part:IsA("BasePart") then
			local glow = part.Material == Enum.Material.Neon
			part.Material = Enum.Material.Metal
			part.Color = if glow then GOLD elseif part.Name == "Hips" or string.find(part.Name, "UpperArm") or string.find(part.Name, "Thigh") then DEEP else BRONZE
		end
	end
	dress(self.Rig, scale)
	self.Rig:Step(0)
	self._time = math.random() * 10
	self._wait = 1
	self._combo = nil
	self._at = 0
	self._last = 0
	return self
end

function ShadowBoxer:Step(dt: number)
	self._time += dt
	self._wait -= dt
	if self._wait <= 0 then
		if self._combo == nil then
			local i = math.random(1, #COMBOS)
			if i == self._last then
				i = i % #COMBOS + 1
			end
			self._last = i
			self._combo, self._at = COMBOS[i], 0
		end
		self._at += 1
		local move = self._combo[self._at]
		if move then
			self.Rig:Play(move[1], { Speed = move[2], Fade = 0.1 })
			self._wait = RobotRig.Length(move[1]) / move[2] * OVERLAP
		else
			self._combo = nil
			self._wait = 0.9 + math.random() * 1.6
		end
	end
	-- Weight shifts from foot to foot while the hips turn a little.
	local t = self._time
	local sway = CFrame.new(math.sin(t * 1.15) * 0.16 * self.Scale, 0, math.sin(t * 0.8 + 1) * 0.1 * self.Scale)
	self.Rig:SetBase(self.Base * sway * CFrame.Angles(0, math.sin(t * 0.55) * math.rad(9), 0))
	self.Rig:Step(dt)
end

function ShadowBoxer:Destroy()
	self.Rig:Destroy()
end

return ShadowBoxer