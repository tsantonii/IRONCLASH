--!strict
--[[
	Config.SeasonalEconomy
	Owner: Person 4 (Economy and Progression)

	What each season sells and asks for. WHEN seasons run, and their names and looks, are Person 3's
	(Config.World.Seasons); this file is looked up by the season's ShopId and QuestSetId. Services never
	mention a season by name: adding one means adding data here and there.

	All seasons use the EventTokens currency. A season's CurrencyId ("Gifts", "Candy") is only its display name.
	Everything bought or finished is saved per season run ("Winter2026"), so a returning season starts fresh.

	Shops[ShopId]:   { { Id, DisplayName, Cost, Limit, Rewards } }     Limit = purchases per season run
	Quests[QuestSetId]: { { Id, DisplayName, Metric, Goal, Rewards } } progress counts from the player's first visit this season
	Rewards use the kinds in Config.Milestones. Never sell random results here; that is what machines with odds are for.
]]

local MK1 = { "Skeleton_Mk1", "Systems_Mk1", "Neuroptics_Mk1", "Wiring_Mk1", "Shell_Mk1" }

local function currency(id: string, amount: number)
	return { Kind = "Currency", Currency = id, Amount = amount }
end

-- The stock every season sells. A season can have its own list instead.
local function standardShop()
	return {
		{ Id = "ScrapCrate", DisplayName = "Scrap Delivery", Cost = 40, Limit = 20, Rewards = { currency("Scrap", 2500) } },
		{ Id = "CreditCase", DisplayName = "Credit Case", Cost = 60, Limit = 15, Rewards = { currency("Credits", 120) } },
		{ Id = "LuckHour", DisplayName = "Lucky Half Hour", Cost = 80, Limit = 10, Rewards = { { Kind = "Boost", Id = "SeasonLuck", Modifier = "Luck", Value = 0.5, Seconds = 1800 } } },
		{ Id = "SystemsEpic", DisplayName = "Epic Piston Core", Cost = 300, Limit = 1, Rewards = { { Kind = "Part", Choices = { MK1[2] }, Rarity = "Epic" } } },
		{ Id = "ShellLegendary", DisplayName = "Legendary Plate Shell", Cost = 900, Limit = 1, Rewards = { { Kind = "Part", Choices = { MK1[5] }, Rarity = "Legendary" } } },
		{ Id = "CorePouch", DisplayName = "Core Pouch", Cost = 250, Limit = 3, Rewards = { currency("Cores", 5) } },
		{ Id = "Banner", DisplayName = "Season Banner", Cost = 500, Limit = 1, Rewards = { { Kind = "Unlock", Id = "SeasonBanner" } } },
	}
end

local function standardQuests()
	return {
		{ Id = "Clicks", DisplayName = "Click 500 times", Metric = "Clicks", Goal = 500, Rewards = { currency("EventTokens", 50) } },
		{ Id = "Machines", DisplayName = "Open 25 machines", Metric = "MachinesOpened", Goal = 25, Rewards = { currency("EventTokens", 75) } },
		{ Id = "Wins", DisplayName = "Win 15 battles", Metric = "BattleWins", Goal = 15, Rewards = { currency("EventTokens", 100) } },
		{ Id = "Cup", DisplayName = "Finish 3 tournaments", Metric = "TournamentsPlayed", Goal = 3, Rewards = { currency("EventTokens", 100) } },
		{ Id = "Regular", DisplayName = "Win 60 battles", Metric = "BattleWins", Goal = 60, Rewards = { currency("EventTokens", 250), { Kind = "Unlock", Id = "SeasonRegular" } } },
	}
end

return {
	-- Event Tokens from battles while any season runs.
	Battle = { PveWin = 2, PvpWin = 5, MaxPerDay = 150 },

	Shops = {
		WinterShop = standardShop(),
		ValentinesShop = standardShop(),
		SpringShop = standardShop(),
		SummerShop = standardShop(),
		HalloweenShop = standardShop(),
	} :: { [string]: any },

	Quests = {
		WinterQuests = standardQuests(),
		SpringChallenges = standardQuests(),
		SummerQuests = standardQuests(),
		HalloweenQuests = standardQuests(),
	} :: { [string]: any },
}
