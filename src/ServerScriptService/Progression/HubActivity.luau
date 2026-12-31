--!strict
--[[
	HubActivity
	Owner: Person 4 (Economy and Progression)

	Dancing in the hub, decided by the server and shown to everybody through the player attribute "Emote".

	  HubActivity.ShowEmote(player, id)   attribute "Emote" = "<id>:<n>"; n changes so the same dance can restart
	  HubActivity.StopEmote(player)
	  HubActivity.CanEmote(player)        standing in the hub, not in a fight
	  HubActivity.Step()                  once a second; ends dances whose time is up or whose dancer walked away
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Config.Cosmetics)

local HubActivity = {}

local dances: { [Player]: { From: Vector3, Until: number } } = {}
local serial = 0

Players.PlayerRemoving:Connect(function(player)
	dances[player] = nil
end)

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

function HubActivity.CanEmote(player: Player): boolean
	return rootOf(player) ~= nil and player:GetAttribute("Fighting") ~= true
end

function HubActivity.ShowEmote(player: Player, id: string)
	local root = rootOf(player)
	if root then
		serial += 1
		dances[player] = { From = root.Position, Until = os.clock() + Cosmetics.EmoteSeconds }
		player:SetAttribute("Emote", `{id}:{serial}`)
	end
end

function HubActivity.StopEmote(player: Player)
	dances[player] = nil
	player:SetAttribute("Emote", nil)
end

function HubActivity.Step()
	for player, dance in table.clone(dances) do
		local root = rootOf(player)
		if
			root == nil
			or os.clock() > dance.Until
			or (root.Position - dance.From).Magnitude > Cosmetics.EmoteLeash
			or player:GetAttribute("Fighting")
		then
			HubActivity.StopEmote(player)
		end
	end
end

return HubActivity
