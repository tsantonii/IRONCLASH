--!strict
-- FightMotion
-- Owner: Person 2 (Combat). Shared, pure maths (no rendering, no clock).
--
-- Where the two robots stand at any moment of a battle: they circle each other, drift around the canvas
-- and step in for every punch. It only depends on the battle packet and the battle time, so the fight
-- camera, the ring seen from outside and the billboards all show the same footwork. Nothing here changes
-- a fight: who hits whom is in the server's log.
--
--   local motion = FightMotion.new(packet, gap)      gap = studs between the robots when a punch lands
--   local a, b = motion:At(time)                     Vector3s in ring space: X runs red corner -> blue corner
--   local a, b, speedA, speedB = motion:Track(time)  also how fast each is walking (studs per second)

local FightMotion = {}
FightMotion.__index = FightMotion

FightMotion.Reach = 3.2 -- how far the middle of the fight drifts from the middle of the ring
FightMotion.StepBack = 2.4 -- studs further apart between punches

local TURN = 0.36 -- radians per second, plus the swings below
local SETTLE = 1.3 -- seconds to get going after the bell
local RETURN = 1.2 -- seconds to walk back before the next game

local function smooth(a: number): number
	a = math.clamp(a, 0, 1)
	return a * a * (3 - 2 * a)
end

local function hash(text: string): number
	local h = 7
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 1000003
	end
	return h
end

function FightMotion.new(packet: any, gap: number)
	local self = setmetatable({}, FightMotion)
	self.Gap = gap
	self._games = {}
	local t = packet.Intro
	for g, game in packet.Games do
		if g > 1 then
			t += packet.Gap
		end
		local punches = {}
		for _, e in game.Events do
			if e.Type == "Attack" then
				table.insert(punches, e.T)
			end
		end
		table.insert(self._games, { Start = t, Length = game.Duration, Punches = punches })
		t += game.Duration
	end
	local seed = hash(tostring(packet.BattleId or "fight"))
	self._turn = if seed % 2 == 0 then 1 else -1
	self._phase = (seed % 628) / 100
	return self
end

-- Seconds to the nearest punch.
local function toPunch(punches: { number }, t: number): number
	local lo, hi = 1, #punches
	if hi == 0 then
		return math.huge
	end
	while lo < hi do
		local mid = (lo + hi) // 2
		if punches[mid] < t then
			lo = mid + 1
		else
			hi = mid
		end
	end
	local near = math.abs(punches[lo] - t)
	if lo > 1 then
		near = math.min(near, math.abs(punches[lo - 1] - t))
	end
	return near
end

function FightMotion:At(time: number): (Vector3, Vector3)
	local game = self._games[1]
	local back = 0 -- 1 = walked back to the middle
	for i, g in self._games do
		if time >= g.Start then
			game = g
			local after = self._games[i + 1]
			back = if after then smooth((time - (after.Start - RETURN)) / RETURN) else 0
		end
	end
	-- When a game ends everyone stays where they are (nobody walks off during a knock-out).
	local t = math.clamp(time - game.Start, 0, game.Length)
	local ease = smooth(t / SETTLE) * (1 - back)
	local p = self._phase
	local angle = self._turn * (TURN * t + 0.55 * math.sin(0.8 * t + p) - 0.55 * math.sin(p)) * (1 - back)
	local centre = Vector3.new(math.sin(0.47 * t + p), 0, math.sin(0.61 * t + 2.1 * p)) * (FightMotion.Reach * ease)
	local apart = self.Gap + FightMotion.StepBack * ease * smooth((toPunch(game.Punches, t) - 0.12) / 0.4)
	local arm = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (apart / 2)
	return centre - arm, centre + arm
end

function FightMotion:Track(time: number): (Vector3, Vector3, number, number)
	local a, b = self:At(time)
	local a0, b0 = self:At(time - 0.05)
	return a, b, (a - a0).Magnitude / 0.05, (b - b0).Magnitude / 0.05
end

return FightMotion
