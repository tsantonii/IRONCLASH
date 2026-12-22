--!strict
--[[
	Weld
	Owner: Person 1 (Core). Numbers may be tuned by Person 4 through a PR.

	Welding stations: every player gets their own while they are in the server. Standing at it makes
	Scrap (a slow weld by itself, faster when the player taps WELD). Upgrades add to ALL click Scrap,
	like the Scrap Magnet upgrade does, and take real time to build, also while the player is away.

	Levels[n]: Bonus = added to the click multiplier (+0.5 = x1.5 before other bonuses).
	           Cost (Scrap) and Seconds = what it takes to reach level n from n - 1.
]]

local Weld = {}

Weld.Stations = 10 -- slots on the map; one per player (Max Players is 10)
Weld.IdleSeconds = 1 -- while standing at the station the server welds once this often by itself
Weld.Currency = "Scrap"

-- The part of the station a player must stand in, in the station's own space (studs).
Weld.StandZone = { HalfX = 3.4, MinZ = -5, MaxZ = 0.4, Height = 8 }

Weld.Levels = {
	{ Name = "Scrap Bench", Bonus = 0 },
	{ Name = "Bolted Bench", Bonus = 0.15, Cost = 250, Seconds = 30 },
	{ Name = "Hot Seam", Bonus = 0.3, Cost = 900, Seconds = 2 * 60 },
	{ Name = "Arc Bay", Bonus = 0.45, Cost = 3000, Seconds = 5 * 60 },
	{ Name = "Twin-Gas Bay", Bonus = 0.6, Cost = 9000, Seconds = 10 * 60 },
	{ Name = "Extractor Bay", Bonus = 0.8, Cost = 25000, Seconds = 20 * 60 },
	{ Name = "Helper Arm", Bonus = 1, Cost = 60000, Seconds = 40 * 60 },
	{ Name = "Plasma Line", Bonus = 1.2, Cost = 150000, Seconds = 75 * 60 },
	{ Name = "Foundry Line", Bonus = 1.45, Cost = 350000, Seconds = 2 * 3600 },
	{ Name = "Master Forge", Bonus = 1.75, Cost = 800000, Seconds = 4 * 3600 },
} :: { { Name: string, Bonus: number, Cost: number?, Seconds: number? } }

Weld.MaxLevel = #Weld.Levels

-- A safe level from saved data, counting an upgrade whose time is up.
function Weld.level(saved: any, now: number?): number
	local raw = type(saved) == "table" and saved.Level
	local level = if type(raw) == "number" and raw == raw then math.clamp(math.floor(raw), 1, Weld.MaxLevel) else 1
	local ends = type(saved) == "table" and saved.UpgradeEndsAt
	if now and type(ends) == "number" and now >= ends then
		level = math.min(level + 1, Weld.MaxLevel)
	end
	return level
end

-- Which of the four looks a level has (WorldBuilder's WeldStation_1 .. _4).
function Weld.tier(level: number): number
	return if level >= 10 then 4 elseif level >= 7 then 3 elseif level >= 4 then 2 else 1
end

return Weld