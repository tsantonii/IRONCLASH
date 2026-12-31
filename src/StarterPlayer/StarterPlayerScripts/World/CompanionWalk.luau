--!strict
--[[
	CompanionWalk
	Owner: Person 3 (World, UI and Events)

	How a robot follows its player (World/Companions): only numbers, no instances, so it can be tested. It gathers speed and
	slows down gently, turns like something heavy, and keeps off places it is told about.

	  Follow(c, from, velocity, look, right, dt, areas, reach?)     one step; reads and changes these fields of `c`:
	      Position, Velocity, Offset, Facing, Turning, Walks, Placed (false: put down next to its player)
	  Clear(at, areas) -> Vector3                                   the nearest place outside all of them
	  Room                                                          studs between the robot's middle and what it keeps off
]]

local CompanionWalk = {}

-- A place to keep off: where, half its width, half its depth (with Room in them).
export type Area = { At: CFrame, X: number, Z: number }

local SIDE, BEHIND = 7, 1 -- where it walks next to a moving player: beside them, not between them and the camera
local NEAR, FAR = 5, 9.5 -- a standing player's robot only moves if it is closer or further than this
local FOLLOW = 7 -- how firmly it is drawn to its place (a spring that never swings past)
local LEAD = 0.14 -- it looks this many seconds ahead of a moving player, or it would trail too far
local MAX_SPEED, MAX_GAIN = 30, 1.5 -- studs a second it runs at most; of a faster player's speed
local TELEPORT = 45 -- further than this from its place: appear there instead of running
local LED = 160 -- how firmly it is led out of a place it keeps off
local TURN, MAX_TURN = 7, 5.5 -- heavy: it starts to turn, comes round (radians a second) and stops turning
local WALKS, STANDS = 1.8, 0.8 -- it looks where it goes from this speed on, until it is this slow
CompanionWalk.Room = 2.3

function CompanionWalk.Clear(at: Vector3, list: { Area }): Vector3
	for _, area in list do
		local p = area.At:PointToObjectSpace(Vector3.new(at.X, area.At.Position.Y, at.Z))
		local x, z = area.X - math.abs(p.X), area.Z - math.abs(p.Z)
		if x > 0 and z > 0 then
			p = if x < z then Vector3.new(if p.X < 0 then -area.X else area.X, 0, p.Z) else Vector3.new(p.X, 0, if p.Z < 0 then -area.Z else area.Z)
			local out = area.At:PointToWorldSpace(p)
			at = Vector3.new(out.X, at.Y, out.Z)
		end
	end
	return at
end

-- One step of the way: where the robot is, how fast, and where it looks. `from`, `velocity`, `look`, `right`: its player,
-- flat. `reach(from, goal)` shortens the way to a place that something solid stands in front of.
function CompanionWalk.Follow(c: any, from: Vector3, velocity: Vector3, look: Vector3, right: Vector3, dt: number, list: { Area }, reach: ((Vector3, Vector3) -> Vector3)?)
	local speed = velocity.Magnitude
	if not c.Placed then
		c.Offset = right * SIDE - look * BEHIND
	elseif speed > 2 then
		local ahead = velocity / speed
		local side = Vector3.new(-ahead.Z, 0, ahead.X)
		c.Offset = c.Offset:Lerp(side * SIDE - ahead * BEHIND, 1 - math.exp(-5 * dt))
	else
		-- Standing: it stays where it is coming to rest, unless that is too close or too far.
		local apart = c.Position + c.Velocity / FOLLOW - from
		local distance = apart.Magnitude
		c.Offset = if distance > 0.1 then apart / distance * math.clamp(distance, NEAR, FAR) else right * NEAR
	end
	local goal = from + c.Offset + (if speed > 2 then velocity * LEAD else Vector3.zero)
	if reach then
		goal = reach(from, goal)
	end
	goal = CompanionWalk.Clear(goal, list)
	if not c.Placed or (goal - c.Position).Magnitude > TELEPORT then
		c.Position, c.Velocity, c.Facing, c.Turning = goal, Vector3.zero, look, 0
		c.Placed = true
		return
	end
	local away = c.Position - goal
	local pull = (c.Velocity + away * FOLLOW) * dt
	local left = math.exp(-FOLLOW * dt)
	local now = goal + (away + pull) * left
	c.Velocity = (c.Velocity - pull * FOLLOW) * left
	local most = math.max(MAX_SPEED, speed * MAX_GAIN)
	local moved = now - c.Position
	if moved.Magnitude > most * dt then
		moved = moved.Unit * most * dt
		c.Velocity = moved / dt
	end
	c.Position += moved
	-- Across a corner of such a place it is led round, not thrown out.
	c.Velocity += (CompanionWalk.Clear(c.Position, list) - c.Position) * (LED * dt)

	local pace = c.Velocity.Magnitude
	c.Walks = pace > (if c.Walks then STANDS else WALKS)
	local want = if c.Walks then c.Velocity / pace else look
	if want.Magnitude > 0.1 then
		-- Turned as an angle, so an about-turn goes round instead of through itself.
		local yaw, target = math.atan2(-c.Facing.X, -c.Facing.Z), math.atan2(-want.X, -want.Z)
		local off = -((target - yaw + math.pi) % (2 * math.pi) - math.pi)
		local turn = (c.Turning + off * TURN) * dt
		local fade = math.exp(-TURN * dt)
		local to = math.clamp((off + turn) * fade - off, -MAX_TURN * dt, MAX_TURN * dt)
		c.Turning = math.clamp((c.Turning - turn * TURN) * fade, -MAX_TURN, MAX_TURN)
		yaw += to
		c.Facing = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	end
end

return CompanionWalk
