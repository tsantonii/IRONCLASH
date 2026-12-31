--!strict
--[[
	FightChoreography
	Owner: Person 2 (Combat). Client-side looks only; no clock, and only Room looks at the robots themselves.

	Which knock-out and which victory a fight gets to see. The same battle always gives the same answer, so the fight
	camera, the ring from outside and the billboards agree. Who wins, and when, is the server's.

	  FightChoreography.Ko(o) -> clip      o = { Look: the winner's knock-out cosmetic?, Own: the loser has its own way of
	                                       going down?, Boss: ...and always uses it?, Swing: the clip of the last blow?,
	                                       Heavy: the loser is a big one?, Seed: BattleId }
	  FightChoreography.Win(o) -> clip     o = { Look: the winner's victory cosmetic?, Character: a campaign robot's id?,
	                                       Seed }
	  FightChoreography.Room(winner, loser) -> number        studs the winner has to step back so nobody falls onto its feet
	  FightChoreography.Speed(length) -> number      how fast a victory plays so that it fits after the knock-out
]]

local RobotRig = require(script.Parent.RobotRig) :: any

local FightChoreography = {}

-- From the last blow to the winner's victory, in seconds of fight time. The loser is down by then and still settling. Together they
-- fill CombatConfig.Battle.OutroSeconds, which is the server's and stays what it was.
FightChoreography.KoSeconds = 2.45
FightChoreography.KoSpeed = 1.15 -- knock-outs were made a little longer than that
FightChoreography.WinSeconds = 4

-- What a blow does to the one it knocks out. The first is for lighter robots, the last for the biggest.
local FALLS = {
	Uppercut = { "KOUppercut" },
	Spin = { "KOShoulder", "KOSpin" },
	Hook = { "KOSpin", "KOShoulder", "KOFailed" },
	Elbow = { "KOSpin", "KOFailed" },
	Kick = { "KO", "KODelayed" },
	Double = { "KO", "KODelayed" },
	Palm = { "KO", "KODelayed" },
	Hammer = { "KOForward", "KOFailed" },
	Headbutt = { "KODelayed", "KOForward" },
	Claw = { "KOShoulder", "KOShutdown" },
	Titan = { "KOUppercut", "KO", "KOForward" },
	Heavy = { "KO", "KOShoulder", "KOFailed" },
	Cross = { "KO", "KODelayed", "KOFailed" },
	Jab = { "KOFailed", "KOShutdown", "KODelayed" },
	Burn = { "KOShutdown", "KOForward" },
}
local ORDER = { "Uppercut", "Spin", "Hook", "Elbow", "Kick", "Double", "Palm", "Hammer", "Headbutt", "Claw", "Titan", "Heavy", "Cross", "Jab", "Burn" }
local WINS = { "WinRaise", "WinStrike", "WinChest", "WinFlex", "WinRoar", "WinTurn" }

local function hash(text: string): number
	local h = 11
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 1000003
	end
	return h
end

local function known(name: any): boolean
	return type(name) == "string" and RobotRig.Animations[name] ~= nil
end

function FightChoreography.Ko(o: any): string
	if known(o.Look) and RobotRig.Animations[o.Look].Down then
		return o.Look -- the winner chose it
	end
	local seed = hash("ko" .. tostring(o.Seed))
	if o.Own and (o.Boss or seed % 2 == 0) then
		return "KO" -- (the rig knows its own version)
	end
	local list = nil
	for _, key in ORDER do
		if type(o.Swing) == "string" and string.find(o.Swing, key, 1, true) then
			list = FALLS[key]
			break
		end
	end
	if list == nil then
		return "KO"
	end
	local n = #list
	local pick = if n == 1 then 1 elseif o.Heavy then 2 + seed // 2 % (n - 1) else 1 + seed // 2 % math.max(1, n - 1)
	return if known(list[pick]) then list[pick] else "KO"
end

function FightChoreography.Win(o: any): string
	if o.Character then
		local own = tostring(o.Character) .. "_Win"
		return if known(own) then own else "Victory"
	end
	if known(o.Look) and string.sub(o.Look, 1, 4) == "Win_" and o.Look ~= "Win_Champion" then
		return o.Look
	end
	local name = WINS[1 + hash("win" .. tostring(o.Seed)) % #WINS]
	return if known(name) then name else "Victory"
end

local REACH = { "Head", "Torso", "ForearmL", "ForearmR", "ShinL", "ShinR" }

function FightChoreography.Room(winner: any, loser: any): number
	local base: CFrame = winner.Base
	local need = 0
	local half = 1.5 * winner.Scale -- how wide it stands
	for _, name in REACH do
		local at = loser._world[name]
		if at then
			local p = base:PointToObjectSpace(at.Position)
			if p.Y < 2.6 * winner.Scale and math.abs(p.X) < 2.4 * winner.Scale then
				need = math.max(need, half + 0.9 * loser.Scale + p.Z) -- (its front is -Z)
			end
		end
	end
	return math.min(need, 7)
end

function FightChoreography.Speed(length: number): number
	return math.clamp(length / FightChoreography.WinSeconds, 1, 1.25)
end

return FightChoreography
