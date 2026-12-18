--!strict
--[[
	TesterGrants
	Owner: Person 1 (Core). SERVER ONLY (lives in ServerScriptService, never replicated).

	One-time currency gifts for named team testers, keyed by Roblox UserId. When a listed
	player's data loads, AdminService.ApplyTesterGrants pays each grant they haven't had yet,
	writes it to their Audit log, and marks it in Audit.TesterGrants so it never repeats on
	that account. Studio test sessions without saved data start fresh, so they get it every
	session.

	To give a tester more, add a grant with a NEW Key (an old Key is never paid twice).
	Remove entries before launch if you don't want them in the live game.
]]

export type Grant = {
	Key: string, -- unique id for this grant; never reuse one
	Currency: string,
	Amount: number,
	Note: string, -- who and why, for the audit log
}

local TesterGrants: { [number]: { Grant } } = {
	-- drslater2000 (Person 1): test currency
	[95009791] = {
		{ Key = "scrap-5000-2026-12-18", Currency = "Scrap", Amount = 5000, Note = "Tester grant: Person 1 testing" },
	},
}

return TesterGrants
