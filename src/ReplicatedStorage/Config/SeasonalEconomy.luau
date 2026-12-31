--!strict
--[[
	Config.SeasonalEconomy
	Owner: Person 4 (Economy and Progression)

	What each season sells, and the Event Tokens fights pay while it runs. WHEN seasons run, and their names and looks, are Person 3's
	(Config.World.Seasons); this file is looked up by the season's ShopId. Services never
	mention a season by name: adding one means adding data here and there.

	All seasons use the EventTokens currency. A season's CurrencyId ("Gifts", "Candy") is only its display name.
	Everything bought is saved per season run ("Winter2026"), so a returning season starts fresh.

	Shops[ShopId]:   { { Id, DisplayName, Cost, Limit, Rewards } }     Limit = purchases per season run
	Rewards use the kinds in Progression.Rewards. Never sell random results here; that is what machines with odds are for.
]]

local MK1 = { "Skeleton_Mk1", "Systems_Mk1", "Neuroptics_Mk1", "Wiring_Mk1", "Shell_Mk1" }

local function currency(id: string, amount: number)
	return { Kind = "Currency", Currency = id, Amount = amount }
end

-- The stock every season sells. A season can have its own list instead.
local function standardShop()
	return {
		{ Id = "ScrapCrate", DisplayName = "Scrap Delivery", Cost = 40, Limit = 20, Rewards = { currency("Scrap", 20000) } },
		{ Id = "CreditCase", DisplayName = "Credit Case", Cost = 60, Limit = 15, Rewards = { currency("Credits", 120) } },
		{ Id = "LuckHour", DisplayName = "Lucky Half Hour", Cost = 80, Limit = 10, Rewards = { { Kind = "Boost", Id = "SeasonLuck", Modifier = "Luck", Value = 0.5, Seconds = 1800 } } },
		{ Id = "SystemsEpic", DisplayName = "Epic Piston Core", Cost = 300, Limit = 1, Rewards = { { Kind = "Part", Choices = { MK1[2] }, Rarity = "Epic" } } },
		{ Id = "ShellLegendary", DisplayName = "Legendary Plate Shell", Cost = 900, Limit = 1, Rewards = { { Kind = "Part", Choices = { MK1[5] }, Rarity = "Legendary" } } },
		{ Id = "CorePouch", DisplayName = "Core Pouch", Cost = 250, Limit = 3, Rewards = { currency("Cores", 5) } },
		{ Id = "Banner", DisplayName = "Season Banner", Cost = 500, Limit = 1, Rewards = { { Kind = "Unlock", Id = "SeasonBanner" } } },
	}
end

return {
	-- Event Tokens for won fights while any season runs. Only Season Cups pay some too. A Season Forge opening costs 100
	-- (Config.LootPools.EventCrate), so an evening of fights is two or three openings.
	Battle = { PveWin = 6, PvpWin = 12, MaxPerDay = 300 },

	Shops = {
		WinterShop = standardShop(),
		ValentinesShop = standardShop(),
		SpringShop = standardShop(),
		SummerShop = standardShop(),
		HalloweenShop = standardShop(),
	} :: { [string]: any },
}
