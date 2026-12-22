--!strict
--[[
	Drone
	Owner: Person 3 (World, UI and Events)

	The look of one camera drone: a small quadcopter whose camera follows the action while the body leans
	into its turns, the way a real one does. Its path comes from Shared/Combat/DroneCam.

	  local drone = Drone.new(parent)
	  drone:Pose(cameraCFrame, acceleration, dt)     world space
	  drone:Destroy()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))

local Drone = {}
Drone.__index = Drone

local SHELL = Color3.fromRGB(44, 49, 60)
local TRIM = Color3.fromRGB(226, 120, 44)
local DARK = Color3.fromRGB(20, 22, 28)
local MAX_LEAN = math.rad(22)

type Piece = { Part: BasePart, Offset: CFrame, Kind: string, Spin: number }

function Drone.new(parent: Instance)
	local self = setmetatable({}, Drone)
	self.Model = Instance.new("Model")
	self.Model.Name = "CameraDrone"
	self._pieces = {} :: { Piece }
	self._parts, self._cframes = {}, {}
	self._spin = math.random() * 6
	self._lean = Vector3.zero
	self._yaw = nil :: CFrame?

	local function piece(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, kind: string?, shape: Enum.PartType?, spin: number?)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = material
		p.Shape = shape or Enum.PartType.Block
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = kind == nil
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = self.Model
		table.insert(self._pieces, { Part = p, Offset = offset, Kind = kind or "Body", Spin = spin or 0 })
		table.insert(self._parts, p)
		return p
	end
	local up = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder standing up
	local smooth, metal = Enum.Material.SmoothPlastic, Enum.Material.Metal
	local body = piece(Vector3.new(0.95, 0.42, 1.5), CFrame.new(0, 0, 0), SHELL, metal)
	piece(Vector3.new(0.7, 0.2, 1.05), CFrame.new(0, 0.28, 0.08), TRIM, smooth)
	piece(Vector3.new(0.5, 0.26, 0.5), CFrame.new(0, 0.05, 0.86), DARK, smooth) -- battery
	for i, corner in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local x, z = corner[1] * 1.15, corner[2] * 1.05
		local reach = Vector3.new(x, 0, z)
		piece(Vector3.new(0.16, 0.14, reach.Magnitude), CFrame.lookAt(Vector3.new(x / 2, 0.05, z / 2), Vector3.new(x, 0.05, z)), SHELL, metal)
		piece(Vector3.new(0.34, 0.3, 0.3), CFrame.new(x, 0.16, z) * up, DARK, metal, nil, Enum.PartType.Cylinder)
		piece(Vector3.new(1.35, 0.04, 0.13), CFrame.new(x, 0.36, z), DARK, smooth, "Blade", nil, if i % 2 == 0 then 1 else -1)
		-- The blur of the spinning blades.
		local disc = piece(Vector3.new(0.03, 1.4, 1.4), CFrame.new(x, 0.36, z) * up, Color3.fromRGB(170, 180, 195), smooth, "Disc", Enum.PartType.Cylinder)
		disc.Transparency = 0.8
		piece(Vector3.new(0.12, 0.1, 0.12), CFrame.new(x, 0.05, z + corner[2] * 0.2), if corner[2] < 0 then Color3.fromRGB(80, 170, 120) else Color3.fromRGB(180, 60, 60), Enum.Material.Neon, "Light")
	end
	-- The camera hangs below the nose on its own gimbal.
	piece(Vector3.new(0.5, 0.44, 0.56), CFrame.new(0, 0, 0), DARK, metal, "Camera")
	piece(Vector3.new(0.3, 0.32, 0.32), CFrame.new(0, 0, -0.36) * CFrame.Angles(0, math.rad(90), 0), SHELL, metal, "Camera", Enum.PartType.Cylinder)
	piece(Vector3.new(0.05, 0.24, 0.24), CFrame.new(0, 0, -0.52) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(70, 110, 170), Enum.Material.Glass, "Camera", Enum.PartType.Cylinder)
	piece(Vector3.new(0.09, 0.09, 0.05), CFrame.new(0.17, 0.15, -0.29), Color3.fromRGB(220, 40, 40), Enum.Material.Neon, "Camera")

	self.Model.PrimaryPart = body
	self.Model.Parent = parent
	self._hum = SoundKit.Loop("DroneLoop", body)
	if self._hum then
		self._hum:Play()
	end
	return self
end

function Drone:Pose(camera: CFrame, acceleration: Vector3, dt: number)
	self._spin += dt * 38
	-- Lean into the acceleration (smoothed), like a quadcopter has to.
	local lean = acceleration / 26
	if lean.Magnitude > 1 then
		lean = lean.Unit
	end
	self._lean = self._lean:Lerp(lean, 1 - math.exp(-dt * 4))
	local look = camera.LookVector * Vector3.new(1, 0, 1)
	local yaw = if look.Magnitude > 0.05 then CFrame.lookAlong(camera.Position, look) else CFrame.new(camera.Position)
	local axis = Vector3.yAxis:Cross(self._lean)
	local tilt = if axis.Magnitude > 1e-3 then CFrame.fromAxisAngle(axis.Unit, math.min(axis.Magnitude, 1) * MAX_LEAN) else CFrame.identity
	local body = CFrame.new(camera.Position) * tilt * yaw.Rotation * CFrame.new(0, 0.5, 0.55)
	local cframes = self._cframes
	for i, piece in self._pieces do
		if piece.Kind == "Camera" then
			cframes[i] = camera * piece.Offset
		elseif piece.Kind == "Blade" then
			cframes[i] = body * piece.Offset * CFrame.Angles(0, self._spin * piece.Spin, 0)
		else
			cframes[i] = body * piece.Offset
		end
	end
	workspace:BulkMoveTo(self._parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

function Drone:Destroy()
	self.Model:Destroy()
end

return Drone