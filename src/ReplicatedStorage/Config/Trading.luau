--!strict
--[[
	Config.Trading
	Owner: Person 4 (Economy and Progression)

	Parts for parts (or a gift). Currency can't be traded.

	Switched on 2026-12-21 (Person 4, the user's call): Core saves both traders together (SaveTogether) and the
	unit tests pass. Before the game is PUBLISHED with this on, do the two-account test in documentation/ECONOMY.md
	section 7 on a published test place. If anything goes wrong there, set this back to false.
	TradeService also refuses to run by itself while SaveTogether is missing, whatever this says.
]]

return {
	Enabled = true,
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
