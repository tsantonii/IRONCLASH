--!strict
--[[
	Missions
	Owner: Person 4 (Economy and Progression)

	Daily, weekly and event missions (the panel on the left of the screen). Harder missions pay better
	materials: Easy = Scrap, Medium = Credits, Hard = Cores.

	Daily and weekly lists hold several missions per difficulty; one of each is picked by the date, the same for
	everybody. Event missions run once per season run, and the hard ones pay parts that only that season has,
	always in the season's own finish (Config.Components.EventVariants).

	  Missions.daily(day) / Missions.weekly(week) -> { Mission }
	  Missions.event(seasonId) -> { Mission }
	  Mission = { Id, DisplayName, Difficulty, Metric, Goal, Rewards }     Metric: Progression.Metrics
]]

local Components = require(script.Parent.Components) :: any

local Missions = {}

local function pay(id: string, amount: number)
	return { Kind = "Currency", Currency = id, Amount = amount }
end
local function mission(id: string, name: string, metric: string, goal: number, rewards: { any })
	return { Id = id, DisplayName = name, Metric = metric, Goal = goal, Rewards = rewards }
end

Missions.Difficulties = { "Easy", "Medium", "Hard" }

Missions.Daily = {
	Easy = {
		mission("Weld", "Weld 150 times", "Clicks", 150, { pay("Scrap", 600) }),
		mission("Open", "Open 5 machines", "MachinesOpened", 5, { pay("Scrap", 700) }),
		mission("Win", "Win 3 fights", "BattleWins", 3, { pay("Scrap", 650) }),
	},
	Medium = {
		mission("Win", "Win 8 fights", "BattleWins", 8, { pay("Credits", 45), pay("Scrap", 500) }),
		mission("Open", "Open 20 machines", "MachinesOpened", 20, { pay("Credits", 50) }),
		mission("Weld", "Weld 600 times", "Clicks", 600, { pay("Credits", 40), pay("Scrap", 800) }),
	},
	Hard = {
		mission("Boss", "Beat 3 bosses", "BossWins", 3, { pay("Cores", 2), pay("Credits", 40) }),
		mission("Win", "Win 20 fights", "BattleWins", 20, { pay("Cores", 2), pay("Credits", 50) }),
		mission("Open", "Open 60 machines", "MachinesOpened", 60, { pay("Cores", 2), pay("Credits", 40) }),
	},
}

Missions.Weekly = {
	Easy = {
		mission("Weld", "Weld 2,500 times", "Clicks", 2500, { pay("Scrap", 6000) }),
		mission("Open", "Open 60 machines", "MachinesOpened", 60, { pay("Scrap", 6500) }),
	},
	Medium = {
		mission("Win", "Win 40 fights", "BattleWins", 40, { pay("Credits", 220), pay("Scrap", 3000) }),
		mission("Open", "Open 150 machines", "MachinesOpened", 150, { pay("Credits", 240) }),
	},
	Hard = {
		mission("Boss", "Beat 15 bosses", "BossWins", 15, { pay("Cores", 10), pay("Credits", 200) }),
		mission("Win", "Win 100 fights", "BattleWins", 100, { pay("Cores", 10), pay("Credits", 220) }),
	},
}

local function pick(pools: any, turn: number): { any }
	local list = {}
	for i, difficulty in Missions.Difficulties do
		local pool = pools[difficulty]
		local entry = table.clone(pool[(turn + i) % #pool + 1])
		entry.Difficulty = difficulty
		table.insert(list, entry)
	end
	return list
end

function Missions.daily(day: number): { any }
	return pick(Missions.Daily, day)
end
function Missions.weekly(week: number): { any }
	return pick(Missions.Weekly, week)
end

local events: { [string]: { any } } = {}
function Missions.event(seasonId: string): { any }
	local list = events[seasonId]
	if list then
		return list
	end
	local parts = {}
	for id, definition in Components.Definitions do
		if definition.Season == seasonId then
			table.insert(parts, id)
		end
	end
	table.sort(parts)
	list = {
		{ Id = "Join", DisplayName = "Win 5 fights during the event", Difficulty = "Easy", Metric = "BattleWins", Goal = 5, Rewards = { pay("EventTokens", 60) } },
		{ Id = "Forge", DisplayName = "Open 40 machines during the event", Difficulty = "Medium", Metric = "MachinesOpened", Goal = 40, Rewards = { pay("EventTokens", 120), pay("Cores", 3) } },
	}
	local finish: string? = nil
	for id, variant in Components.EventVariants do
		if variant.Season == seasonId then
			finish = id
		end
	end
	if #parts > 0 then
		table.insert(list, { Id = "Trophy", DisplayName = "Win 50 fights during the event", Difficulty = "Hard", Metric = "BattleWins", Goal = 50, Rewards = { { Kind = "Part", Choices = parts, Rarity = "Epic", Variant = finish } } })
		table.insert(list, { Id = "Legend", DisplayName = "Beat 25 bosses during the event", Difficulty = "Hard", Metric = "BossWins", Goal = 25, Rewards = { { Kind = "Part", Choices = parts, Rarity = "Legendary", Variant = finish }, pay("EventTokens", 200) } })
	end
	events[seasonId] = list
	return list
end

return Missions
