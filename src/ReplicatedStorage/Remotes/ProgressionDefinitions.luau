--!strict
--[[
	Progression remote definitions
	Owner: Person 4 (Economy and Progression). Merged into Remotes.Definitions (Person 1's file), the single
	list Core creates remotes from. Same format and rules as Definitions (SHARED_CONTRACTS section 4).
	Handlers: ServerScriptService.Progression.ProgressionBootstrap, bound through Core's RemoteGuard.
]]

return {
	-- () -> { ok, Value = DailyRewardService State, err? }
	Progression_GetDailyReward = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 5, PerSecond = 1 } },
	-- () -> { ok, Value = ClaimResult, err? }  err = "not_loaded" | "already_claimed" | "full" | "failed"
	Progression_ClaimDailyReward = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 }, Exclusive = true },
}
