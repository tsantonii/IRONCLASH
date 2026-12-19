--!strict
--[[
	DailyRewardsClient
	Owner: Person 4 (Economy and Progression). CLIENT-ONLY. For Person 3's tree prompt and calendar UI.

	  DailyRewardsClient.Get() -> { ok, Value = State?, err? }
	  DailyRewardsClient.Claim() -> { ok, Value = ClaimResult?, err? }
	      err = "not_loaded" | "already_claimed" | "full" | "failed" | "network"

	State = { SetId, SetName, Rewards, CanClaim, Day, Streak, NextClaimAt }
	  Rewards[i] is { Kind = "Currency", Currency, Amount } or { Kind = "Part", Choices, Rarity }.
	  Highlight Rewards[Day]. When CanClaim is false, count down to NextClaimAt (unix seconds, UTC):
	  compare with workspace:GetServerTimeNow(), not os.time() on the client.
	ClaimResult = { Day, Streak, Reward, Granted, State }
	  Granted = { Currency, Amount } or { Uid, DefinitionId, Rarity } (the part also arrives through
	  CoreClient.InventoryChanged, so the normal reveal can play).
	On "full", tell the player to make room in their inventory; nothing was used up.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Remotes.Net)

local DailyRewardsClient = {}

local function invoke(name: string): any
	local ok, reply = pcall(function()
		return (Net.client(name) :: any):InvokeServer()
	end)
	if not ok or type(reply) ~= "table" then
		return { ok = false, err = "network" }
	end
	return reply
end

function DailyRewardsClient.Get()
	return invoke("Progression_GetDailyReward")
end

function DailyRewardsClient.Claim()
	return invoke("Progression_ClaimDailyReward")
end

return DailyRewardsClient
