--!strict
--[[
	DroneCam
	Owner: Person 3 (World, UI and Events). Pure maths: no Instances, so tests can run it anywhere.

	Flies one camera drone around a ring the way a camera operator would: it keeps moving on a wide curve,
	drifts between a few shots (orbit, low, crane, close), and always looks at the action. Everything is a
	critically damped spring, so there are no jumps, no wobble and no sudden turns.

	Positions are in the ring's own space: the origin is the middle of the canvas, X runs from the red
	corner to the blue one, Y is up. The path stays above the ropes and inside the ring's walls.

	  local cam = DroneCam.new(phase)                     phase 0..1: where on the circle it starts
	  cam:Step(dt, focus, { Avoid = angle?, Close = false? })
	  cam:GetCFrame() -> CFrame    cam.FieldOfView    cam.Velocity    cam.Acceleration
]]

local DroneCam = {}
DroneCam.__index = DroneCam

DroneCam.MinRadius = 9.5 -- never closer to the middle than this (the robots stand within 5)
DroneCam.MaxRadius = 15.6 -- the ropes are at 16.5
DroneCam.MinHeight = 7.4 -- the top rope is at 6.3 above the canvas
DroneCam.MaxHeight = 19

-- Spin: radians a second. Seconds: how long before drifting on.
DroneCam.Shots = {
	{ Name = "Orbit", Radius = 14.6, Height = 9.6, Spin = 0.24, FieldOfView = 50, Seconds = 9 },
	{ Name = "Low", Radius = 13.4, Height = 7.9, Spin = 0.15, FieldOfView = 48, Seconds = 7 },
	{ Name = "Crane", Radius = 13.6, Height = 15.5, Spin = 0.18, FieldOfView = 46, Seconds = 8 },
	{ Name = "Close", Radius = 11.4, Height = 8.8, Spin = 0.3, FieldOfView = 46, Seconds = 6 },
}

local FOLLOW = 2.1 -- spring stiffness: how closely the drone follows its path
local LOOK = 3.2 -- how quickly the camera turns to the action
local AVOID = 1.15 -- radians to keep away from another camera
local MAX_STEP = 1 / 30

function DroneCam.new(phase: number?, direction: number?)
	local self = setmetatable({}, DroneCam)
	local p = phase or 0
	self._angle = p * math.pi * 2
	self._direction = if (direction or 1) < 0 then -1 else 1
	self._shot = math.floor(p * #DroneCam.Shots) % #DroneCam.Shots + 1
	local shot = DroneCam.Shots[self._shot]
	self._radius, self._height, self._spin = shot.Radius, shot.Height, shot.Spin
	self._left = shot.Seconds * (0.6 + 0.4 * p)
	self._time = p * 20
	self.FieldOfView = shot.FieldOfView
	self.Look = Vector3.new(0, 4.5, 0)
	self._lookVelocity = Vector3.zero
	self.Position = self:_target()
	self.Velocity = Vector3.zero
	self.Acceleration = Vector3.zero
	return self
end

function DroneCam:_target(): Vector3
	return Vector3.new(math.cos(self._angle) * self._radius, self._height + math.sin(self._time * 0.8) * 0.3, math.sin(self._angle) * self._radius)
end

-- The angle (radians) a point is at, for Avoid.
function DroneCam.AngleOf(point: Vector3): number
	return math.atan2(point.Z, point.X)
end

local function spring(value: Vector3, velocity: Vector3, target: Vector3, stiffness: number, dt: number): (Vector3, Vector3, Vector3)
	local acceleration = (target - value) * stiffness * stiffness - velocity * 2 * stiffness
	velocity += acceleration * dt
	return value + velocity * dt, velocity, acceleration
end

function DroneCam:_advance(dt: number, focus: Vector3, avoid: number?, close: boolean)
	self._time += dt
	self._left -= dt
	if self._left <= 0 then
		self._shot = self._shot % #DroneCam.Shots + 1
		self._left = DroneCam.Shots[self._shot].Seconds
	end
	local shot = DroneCam.Shots[self._shot]
	local radius, height, fov = shot.Radius, shot.Height, shot.FieldOfView
	if close then -- a knock-out: low, but wide enough for the winner and the one on the canvas
		radius, height, fov = 13.6, 8.8, 50
	end
	local ease = 1 - math.exp(-dt * 0.8)
	self._radius += (radius - self._radius) * ease
	self._height += (height - self._height) * ease
	self._spin += (shot.Spin * (if close then 0.6 else 1) - self._spin) * ease
	self.FieldOfView += (fov - self.FieldOfView) * ease
	self._angle += self._spin * self._direction * dt
	if avoid then
		local apart = (self._angle - avoid + math.pi) % (2 * math.pi) - math.pi
		if math.abs(apart) < AVOID then
			-- Pushed away gently, and it carries on in that direction instead of turning back.
			local side = if apart >= 0 then 1 else -1
			self._direction = side
			self._angle += side * (AVOID - math.abs(apart)) * 1.6 * dt
		end
	end
	self.Position, self.Velocity, self.Acceleration = spring(self.Position, self.Velocity, self:_target(), FOLLOW, dt)
	self.Look, self._lookVelocity = spring(self.Look, self._lookVelocity, focus, LOOK, dt)
end

function DroneCam:Step(dt: number, focus: Vector3, options: any?)
	local opts = options or {}
	local left = math.min(dt, 1) -- after a long pause it simply carries on
	while left > 0 do
		local step = math.min(left, MAX_STEP)
		self:_advance(step, focus, opts.Avoid, opts.Close == true)
		left -= step
	end
end

function DroneCam:GetCFrame(): CFrame
	return CFrame.lookAt(self.Position, self.Look)
end

return DroneCam