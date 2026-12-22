--!strict
--[[
	Weld
	Owner: Person 1 (Core). Numbers may be tuned by Person 4 through a PR.

	Welding stations: every player gets their own while they are in the server. Standing at it makes
	Scrap (a slow weld by itself, faster when the player taps WELD). Upgrades add to ALL click Scrap,
	like the Scrap Magnet upgrade does. They are done at once when the player can pay, and every level has
	its own look (Services/StationLooks).

	Levels[n]: Bonus = added to the click multiplier (+0.5 = x1.5 before other bonuses).
	           Cost (Scrap) = what it takes to reach level n from n - 1.
	           New = what is new to see, for the station screen.
]]

local Weld = {}

Weld.Stations = 10 -- slots on the map; one per player (Max Players is 10)
Weld.IdleSeconds = 1 -- while standing at the station the server welds once this often by itself
Weld.Currency = "Scrap"

-- The part of the station a player must stand in, in the station's own space (studs).
Weld.StandZone = { HalfX = 3.4, MinZ = -5, MaxZ = 0.4, Height = 8 }

Weld.Levels = {
	{ Name = "Scrap Bench", Bonus = 0, New = "A rusty bench" },
	{ Name = "Bolted Bench", Bonus = 0.25, Cost = 400, New = "Clean steel and bolted corners" },
	{ Name = "Hot Seam", Bonus = 0.5, Cost = 1600, New = "A glowing seam and a fire pot" },
	{ Name = "Arc Bay", Bonus = 0.8, Cost = 6000, New = "Fume hood and blue floor lights" },
	{ Name = "Twin-Gas Bay", Bonus = 1.15, Cost = 18000, New = "A gauge board in emerald colours" },
	{ Name = "Extractor Bay", Bonus = 1.6, Cost = 50000, New = "Big ducts and work lamps" },
	{ Name = "Helper Arm", Bonus = 2.1, Cost = 130000, New = "A robot arm and light pillars" },
	{ Name = "Plasma Line", Bonus = 2.7, Cost = 320000, New = "A purple plasma tube" },
	{ Name = "Foundry Line", Bonus = 3.5, Cost = 750000, New = "A crucible of molten metal" },
	{ Name = "Master Forge", Bonus = 4.5, Cost = 1700000, New = "Gold everywhere and a second arm" },
	{ Name = "Reactor Forge", Bonus = 6, Cost = 4000000, New = "A floating reactor" },
	{ Name = "Star Forge", Bonus = 8, Cost = 9000000, New = "A captured star with a halo" },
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