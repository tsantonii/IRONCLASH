--!strict
--[[
	Weld
	Owner: Person 1 (Core). Numbers may be tuned by Person 4 through a PR.

	Welding stations: every player gets their own while they are in the server. Standing at it makes
	Scrap (a slow weld by itself, faster when the player taps WELD). A level multiplies ALL click Scrap, on top of
	every other bonus. Upgrades are done at once when the player can pay, and every level has its own look
	(Services/StationLooks).

	Levels[n]: Bonus = every weld makes 1 + Bonus times the Scrap (4 = x5).
	           Cost (Scrap) = what it takes to reach level n from n - 1.
	           New = what is new to see, for the station screen.

	Prices: level 2 costs about half a minute of bare welding, right after the first machine. With Click Power bought
	along the way each later level pays for itself in seconds at first and in about an hour at the end; the last one
	is a goal for a few evenings. Checked by tests/Cases/Welding_Test and ConfigValidator.
]]

local Weld = {}

Weld.Stations = 10 -- slots on the map; one per player (Max Players is 10)
Weld.IdleSeconds = 1 -- while standing at the station the server welds once this often by itself
Weld.Currency = "Scrap"

-- The part of the station a player must stand in, in the station's own space (studs).
Weld.StandZone = { HalfX = 3.4, MinZ = -5, MaxZ = 0.4, Height = 8 }

Weld.Levels = {
	{ Name = "Scrap Bench", Bonus = 0, New = "A rusty bench and a stubborn torch" },
	{ Name = "Bolted Bench", Bonus = 1, Cost = 300, New = "Clean steel, and it stopped wobbling" },
	{ Name = "Hot Seam", Bonus = 3, Cost = 2000, New = "A seam that glows and a pot of fire" },
	{ Name = "Arc Bay", Bonus = 6, Cost = 12000, New = "A fume hood over cold blue light" },
	{ Name = "Twin-Gas Bay", Bonus = 11, Cost = 75000, New = "Two gases, one board of emerald gauges" },
	{ Name = "Extractor Bay", Bonus = 19, Cost = 400000, New = "Ducts as wide as you and lamps to match" },
	{ Name = "Helper Arm", Bonus = 34, Cost = 2000000, New = "A robot arm that welds beside you" },
	{ Name = "Plasma Line", Bonus = 59, Cost = 9000000, New = "Purple plasma, straight through steel" },
	{ Name = "Foundry Line", Bonus = 99, Cost = 35000000, New = "A crucible of molten metal at your elbow" },
	{ Name = "Master Forge", Bonus = 169, Cost = 130000000, New = "Gold everywhere and a second arm" },
	{ Name = "Reactor Forge", Bonus = 279, Cost = 450000000, New = "A reactor, floating. Do not lick it" },
	{ Name = "Star Forge", Bonus = 449, Cost = 1500000000, New = "A captured star with a halo" },
} :: { { Name: string, Bonus: number, Cost: number?, New: string } }

Weld.MaxLevel = #Weld.Levels

-- A safe level from saved data. Upgrades used to take time: one that was still building counts as done.
function Weld.level(saved: any): number
	local raw = type(saved) == "table" and saved.Level
	local level = if type(raw) == "number" and raw == raw then math.clamp(math.floor(raw), 1, Weld.MaxLevel) else 1
	if type(saved) == "table" and saved.UpgradeEndsAt ~= nil then
		level = math.min(level + 1, Weld.MaxLevel)
	end
	return level
end

-- Which of the four basic stations a level is built on (WorldBuilder's WeldStation_1 .. _4).
function Weld.tier(level: number): number
	return if level >= 10 then 4 elseif level >= 7 then 3 elseif level >= 4 then 2 else 1
end

return Weld