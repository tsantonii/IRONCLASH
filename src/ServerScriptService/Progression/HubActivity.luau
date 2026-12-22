--!strict
--[[
	HubActivity
	Owner: Person 4 (Economy and Progression)

	What players do in the hub, measured by the server: dancing (the player attribute "Emote") and, for the
	Achievement Book, steps walked, minutes played, friends here and shops visited.

	  HubActivity.ShowEmote(player, id)   attribute "Emote" = "<id>:<n>"; n changes so the same dance can restart
	  HubActivity.StopEmote(player)
	  HubActivity.CanEmote(player)        standing in the hub, not in a fight
	  HubActivity.DancersNear(player)     other players dancing within 18 studs
	  HubActivity.Step(report)            once a second; report(player, { Studs, Minutes, Friends, Shop })
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Achievements = require(ReplicatedStorage.Config.Achievements)
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics)

local HubActivity = {}

local NEAR = 18
local REPORT_SECONDS = 60 -- walking and time are saved in bundles

type Record = { At: Vector3?, Studs: number, Seconds: number, Dance: { From: Vector3, Until: number }?, Shop: string? }
local records: { [Player]: Record } = {}
local serial = 0
local shops: { [string]: Vector3 }? = nil

local function record(player: Player): Record
	local r = records[player]
	if r == nil then
		r = { At = nil, Studs = 0, Seconds = 0, Dance = nil, Shop = nil }
		records[player] = r
	end
	return r
end
Players.PlayerRemoving:Connect(function(player)
	records[player] = nil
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
		record(player).Dance = { From = root.Position, Until = os.clock() + Cosmetics.EmoteSeconds }
		player:SetAttribute("Emote", `{id}:{serial}`)
	end
end

function HubActivity.StopEmote(player: Player)
	record(player).Dance = nil
	player:SetAttribute("Emote", nil)
end

function HubActivity.DancersNear(player: Player): number
	local root = rootOf(player)
	local n = 0
	for other, r in records do
		local theirs = if other ~= player and r.Dance then rootOf(other) else nil
		if root and theirs and (theirs.Position - root.Position).Magnitude <= NEAR then
			n += 1
		end
	end
	return n
end

local function shopAt(position: Vector3): string?
	if shops == nil then
		local found: { [string]: Vector3 } = {}
		for _, name in Achievements.Shops do
			local model = Workspace:FindFirstChild(name, true)
			if model and model:IsA("Model") then
				found[name] = model:GetPivot().Position
			end
		end
		local count = 0
		for _ in found do
			count += 1
		end
		if count == #Achievements.Shops then
			shops = found -- all there (the parts shop is built while the server starts)
		end
		return nil
	end
	for name, at in shops :: { [string]: Vector3 } do
		if ((position - at) * Vector3.new(1, 0, 1)).Magnitude <= Achievements.ShopRange then
			return name
		end
	end
	return nil
end

function HubActivity.Step(report: (player: Player, what: any) -> ())
	for _, player in Players:GetPlayers() do
		local r = record(player)
		r.Seconds += 1
		local root = rootOf(player)
		local shop: string? = nil
		if root then
			local position = root.Position
			if r.At then
				local moved = ((position - r.At) * Vector3.new(1, 0, 1)).Magnitude
				if moved <= Achievements.MaxWalkSpeed then
					r.Studs += moved
				end
			end
			r.At = position
			shop = shopAt(position)
			local dance = r.Dance
			if dance and (os.clock() > dance.Until or (position - dance.From).Magnitude > Cosmetics.EmoteLeash or player:GetAttribute("Fighting")) then
				HubActivity.StopEmote(player)
			end
		else
			r.At = nil
			if r.Dance then
				HubActivity.StopEmote(player)
			end
		end
		local due = r.Seconds >= REPORT_SECONDS
		if due or (shop and shop ~= r.Shop) then
			local friends = player:GetAttribute("FriendsHere")
			local minutes = 0
			if due then
				-- Whole minutes only: the rest waits for the next report.
				minutes = r.Seconds // 60
				r.Seconds -= minutes * 60
			end
			local studs = r.Studs // 1
			r.Studs -= studs
			report(player, { Studs = studs, Minutes = minutes, Friends = if type(friends) == "number" then friends else 0, Shop = shop })
		end
		r.Shop = shop
	end
end

return HubActivity