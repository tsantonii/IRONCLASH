--!strict
--[[
	CosmeticData
	Owner: Person 3 (World, UI and Events), data from Person 4 (Progression.CosmeticService)

	What the player owns, uses and has on the emote wheel, as the server last said. Shared by Craft's Cosmetics tab
	and the emote wheel, so a change in one shows in the other.

	  CosmeticData.Get() -> State?       nil until loaded
	  CosmeticData.Load()                asks the server (yields)
	  CosmeticData.Set(state)            after a request that returned the new state
	  CosmeticData.Changed               fires after either
]]

local ProgressionClient = require(game:GetService("ReplicatedStorage").Shared.ProgressionClient)

local CosmeticData = {}
local state: any = nil
local changed = Instance.new("BindableEvent")
CosmeticData.Changed = changed.Event

function CosmeticData.Get(): any
	return state
end

function CosmeticData.Set(next: any)
	if type(next) == "table" then
		state = next
		changed:Fire()
	end
end

function CosmeticData.Load(): (any, string?)
	local reply = ProgressionClient.GetCosmetics()
	if reply.ok then
		CosmeticData.Set(reply.Value)
	end
	return state, reply.err
end

return CosmeticData
