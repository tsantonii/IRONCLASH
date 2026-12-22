--[[
	FriendLuck
	Owner: Person 3 (World, UI and Events)

	Connects Core.FriendBonus to the real players: more friends in the server = more luck, more Scrap from
	welding and more Credits from fights (Progression reads the FriendsHere attribute, which only the server sets).
	The same attribute lets the HUD show it.
]]

local Players = game:GetService("Players")
local Core = game:GetService("ServerScriptService"):WaitForChild("Core")
local FriendBonus = require(Core:WaitForChild("FriendBonus"))
local ModifierService = require(Core:WaitForChild("ModifierService"))

local bonus = FriendBonus.new({
	areFriends = function(a, b)
		return a:IsFriendsWithAsync(b.UserId)
	end,
	changed = function(player, count)
		player:SetAttribute("FriendsHere", count)
	end,
})

ModifierService.RegisterSource("Friends", function(player, kind)
	return if kind == "Luck" then bonus:Luck(player) elseif kind == "ClickScrap" then bonus:Currency(player) else 0
end)

Players.PlayerAdded:Connect(function(player)
	bonus:Add(player)
end)
Players.PlayerRemoving:Connect(function(player)
	bonus:Remove(player)
end)
for _, player in Players:GetPlayers() do
	task.spawn(function()
		bonus:Add(player)
	end)
end