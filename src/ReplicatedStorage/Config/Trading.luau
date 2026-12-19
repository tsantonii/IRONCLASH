--!strict
--[[
	Config.Trading
	Owner: Person 4 (Economy and Progression)

	Parts for parts (or a gift). Currency can't be traded.

	Enabled stays FALSE until both are true:
	  1. Core can save both traders together (PlayerDataService.SaveTogether, proposed in SHARED_CONTRACTS 15.5).
	     Without it, a server crash between the two players' saves could duplicate or destroy a part.
	  2. The security checklist in documentation/ECONOMY.md has passed on a published test place.
	TradeService also refuses to run by itself while SaveTogether is missing, whatever this says.
]]

return {
	Enabled = false,
	MaxItems = 8, -- per side
	InviteSeconds = 30,
	InviteCooldownSeconds = 10, -- between invitations from the same player
	IdleSeconds = 180, -- a trade nobody touches is closed
	ReviewSeconds = 5, -- both confirmed: last look, anyone can still cancel
	MaxPerDay = 20,
	-- A part received in a trade can't be traded again for this long. Stops a part being passed along a
	-- chain of accounts for first-discovery rewards, and gives scam reports time.
	HoldSeconds = 24 * 3600,
	MinAccountAgeDays = 7,
	Requires = { { Metric = "MachinesOpened", Count = 25 } },
	HistorySize = 30,
}
