--!strict
--[[
	Metrics
	Owner: Person 4 (Economy and Progression)

	The numbers unlocks, milestones, quests and all-time boards are based on. Each is read from saved data
	the server already trusts; nothing here comes from a client, and nothing here writes.

	  Metrics.isValid(name) -> boolean
	  Metrics.reader(core, player) -> (name) -> number
	      Reads each data area at most once, so checking many goals is cheap. Make a new reader after data changes.
	  Metrics.requirements(read, requires) -> (met: boolean, { { Metric, Count, Have } })
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
local Titles = require(ReplicatedStorage.Config.Titles) :: any
local PlayerStats = require(ReplicatedStorage.Config.PlayerStats)
local Controllers = require(ReplicatedStorage.Config.Controllers) :: any
local PartMath = require(ReplicatedStorage.Shared.PartMath) :: any

local RARE_ORDER = Rarities.Tiers.Mythic.Order

local Metrics = {}

local function num(value: any): number
	return if type(value) == "number" and value == value then value else 0
end

local function countKeys(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

local function finds(collection: any, minOrder: number): number
	local n = 0
	for _, entry in collection.Discovered or {} do
		for rarity in entry.Rarities or {} do
			local tier = Rarities.Tiers[rarity]
			if tier and tier.Order >= minOrder then
				n += 1
			end
		end
	end
	return n
end

local function counter(name: string): (area: (string) -> any) -> number
	return function(area)
		return num((area("Progression").Counters or {})[name])
	end
end
-- How many different things were done: Progression.Seen[name] = { [thing] = true }.
local function seen(name: string): (area: (string) -> any) -> number
	return function(area)
		return countKeys((area("Progression").Seen or {})[name])
	end
end

local LIST: { [string]: (area: (string) -> any) -> number } = {
	-- Accessibility auto-clicks count too, so nobody is locked out of click goals.
	Clicks = function(area)
		local s = area("Stats")
		return num(s.TotalClicks) + num(s.AutoClicks)
	end,
	MachinesOpened = function(area)
		return num(area("Stats").MachinesOpened)
	end,
	Finds = function(area)
		return finds(area("Collection"), 0)
	end,
	RareFinds = function(area)
		return finds(area("Collection"), RARE_ORDER)
	end,
	MutationFinds = function(area)
		return countKeys(area("Progression").Mutations)
	end,
	PveCleared = function(area)
		local pve = area("Robots").Pve
		return num(type(pve) == "table" and pve.Cleared)
	end,
	BattleWins = function(area)
		local c = area("Progression").Counters or {}
		return num(c.PveWins) + num(c.PvpWins)
	end,
	BossWins = function(area)
		return num((area("Progression").Counters or {}).BossWins)
	end,
	PvpWins = function(area)
		return num((area("Progression").Counters or {}).PvpWins)
	end,
	BestStreak = function(area)
		return num((area("Progression").Counters or {}).BestStreak)
	end,
	TournamentWins = function(area)
		return num(area("Tournaments").Wins)
	end,
	TournamentsPlayed = function(area)
		return num(area("Tournaments").Played)
	end,

	-- For the Achievement Book. Counted by AchievementService and CosmeticService.
	KoWins = counter("KoWins"),
	PerfectWins = counter("PerfectWins"),
	CloseWins = counter("CloseWins"),
	FastWins = counter("FastWins"),
	Losses = counter("Losses"),
	Draws = counter("Draws"),
	Crits = counter("Crits"),
	Dodges = counter("Dodges"),
	Whiffs = counter("Whiffs"),
	ScrapSalvaged = counter("ScrapSalvaged"),
	CreditsFromSales = counter("CreditsFromSales"),
	RustyFinds = counter("RustyFinds"),
	PristineFinds = counter("PristineFinds"),
	EmotesUsed = counter("EmotesUsed"),
	DanceParties = counter("DanceParties"),
	CosmeticCrates = counter("CosmeticCrates"),
	FightsWatched = counter("FightsWatched"),
	BestFriends = counter("BestFriends"),
	StudsWalked = counter("StudsWalked"),
	MinutesPlayed = counter("MinutesPlayed"),
	DifferentEmotes = seen("Emotes"),
	ShopsVisited = seen("Shops"),
	WeatherWins = seen("WeatherWins"),
	CritWelds = function(area)
		return num(area("Stats").CritClicks)
	end,
	GiftsOpened = function(area)
		return num((area("Progression").DailyRewards or {}).Total)
	end,
	StylesOwned = function(area)
		local styles = area("Robots").Styles
		return if type(styles) == "table" then countKeys(styles.Unlocked) else 0
	end,
	TitlesOwned = function(area)
		local n = 0
		for id in area("Progression").Unlocks or {} do
			if Titles[id] and Titles[id].Kind == "Title" then
				n += 1
			end
		end
		return n
	end,
	CosmeticsOwned = function(area)
		return countKeys((area("Progression").Cosmetics or {}).Owned)
	end,
	AchievementsClaimed = function(area)
		return countKeys(area("Progression").Achievements)
	end,
	PlayMinutes = function(area)
		return num(area("Progression").PlayMinutes)
	end,
	BestPower = function(area)
		return num(area("Progression").BestPower)
	end,
	-- In Credits (Config.PlayerStats). Goes over every part, so read it about once a minute, not every second.
	NetWorth = function(area)
		local total = 0
		local money = area("Currencies")
		for currency, rate in PlayerStats.Worth do
			total += num(money[currency]) * rate
		end
		for _, component in area("Inventory").Components or {} do
			total += PartMath.sellValue(component)
		end
		for id in area("Controllers").Owned or {} do
			local controller = Controllers.List[id]
			total += if controller then controller.Price * PlayerStats.ControllerShare else 0
		end
		return math.floor(total)
	end,
}

function Metrics.isValid(name: any): boolean
	return type(name) == "string" and LIST[name] ~= nil
end

function Metrics.reader(core: any, player: any): (string) -> number
	local areas: { [string]: any } = {}
	local function area(name: string): any
		local a = areas[name]
		if a == nil then
			a = core.area(player, name) or {}
			areas[name] = a
		end
		return a
	end
	return function(name: string): number
		return LIST[name](area)
	end
end

function Metrics.requirements(read: (string) -> number, requires: any): (boolean, { any })
	local met, progress = true, {}
	for _, r in requires or {} do
		local have = read(r.Metric)
		if have < r.Count then
			met = false
		end
		table.insert(progress, { Metric = r.Metric, Count = r.Count, Have = math.min(have, r.Count) })
	end
	return met, progress
end

return Metrics
