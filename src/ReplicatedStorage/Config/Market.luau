--!strict
--[[
	Config.Market
	Owner: Person 4 (Economy and Progression)

	The player market: list a part for Cores, every server sees it, anyone buys it even while the seller is
	offline. Robux can't go from one player to another on Roblox, so prices are in Cores (which players buy
	with Robux). Because of that the market is paid item trading: players whose region doesn't allow it
	(PolicyService IsPaidItemTradingAllowed) don't see it. How it stays safe: documentation/ECONOMY.md section 7b.
]]

return {
	Enabled = true,
	Currency = "Cores",
	FeePercent = 10, -- taken from the seller's payout and removed from the game (rounded down)
	MinPrice = 1,
	MaxPrice = 1000000,
	MaxListings = 10, -- per player at a time
	MaxPending = 3, -- purchases a player can have waiting to settle
	ListingSeconds = 3 * 24 * 3600, -- unsold parts go back to their seller after this
	-- Same gate as trading: new accounts can't list or buy.
	MinAccountAgeDays = 7,
	Requires = { { Metric = "MachinesOpened", Count = 25 } },
	-- A part bought or traded can't be listed again for this long (Config.Trading.HoldSeconds).
	HoldSeconds = 24 * 3600,
	BrowseCount = 200, -- cheapest listings read per refresh
	BrowseCacheSeconds = 10, -- one read of the shared index per server this often
	SweepSeconds = 30, -- how often an online player's sold, expired or waiting listings are settled
	SettleAfterSeconds = 120, -- a purchase or listing with no answer from the store is settled after this
	HistorySize = 20,
}
