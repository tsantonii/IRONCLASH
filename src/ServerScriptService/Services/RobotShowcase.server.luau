--!strict
--[[
	RobotShowcase
	Owner: Person 3 (World, UI and Events) with Person 2 (Combat)

	Shows everybody which robot each player has equipped: the player attribute "Showcase" holds it as JSON,
	{ Name, Style, Power?, Controller?, Parts = { [category] = { DefinitionId, Rarity, Variant, Mutation, Seed, Condition,
	Level, Tag } } }. World/Companions draws the robot walking behind its player from this and opens its parts
	when it is clicked. Only looks and public facts: nobody can change anything with it.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Core = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(Core:WaitForChild("PlayerDataService")) :: any
local LoadoutService = require(Core:WaitForChild("LoadoutService")) :: any
local combat = require(ServerScriptService:WaitForChild("Combat"):WaitForChild("CombatServices")) :: any

local AREAS = { Loadouts = true, Inventory = true, Robots = true, Controllers = true }
local WAIT = 0.4 -- several changes at once are published once

local pending: { [Player]: boolean } = {}

local function publish(player: Player)
	if player.Parent ~= Players or not PlayerDataService.IsLoaded(player) then
		return
	end
	local parts = {}
	for category, component in LoadoutService.GetActiveLoadout(player) or {} do
		parts[category] = {
			DefinitionId = component.DefinitionId,
			Rarity = component.Rarity,
			Variant = component.Variant,
			Mutation = component.Mutation,
			Seed = type(component.Visual) == "table" and component.Visual.Seed or nil,
			Condition = component.Condition,
			Level = component.Level,
			Tag = component.Tag,
		}
	end
	local show: any = { Parts = parts, Controller = PlayerDataService.GetArea(player, "Controllers").Equipped }
	if combat.Robots then
		local fighter = combat.Robots:GetFighter(player)
		local loadouts = LoadoutService.GetLoadouts(player)
		local robot = loadouts and combat.Robots:GetRobot(player, loadouts.Active)
		show.Name = robot and robot.Name
		show.Style = robot and robot.Style
		show.Power = fighter and math.floor(fighter.PowerRating)
	end
	player:SetAttribute("Showcase", if next(parts) then HttpService:JSONEncode(show) else nil)
end

local function soon(player: Player)
	if pending[player] then
		return
	end
	pending[player] = true
	task.delay(WAIT, function()
		pending[player] = nil
		local ok, err = pcall(publish, player)
		if not ok then
			warn("[RobotShowcase] " .. tostring(err))
		end
	end)
end

PlayerDataService.OnLoaded(soon)
PlayerDataService.OnChanged(function(player, area)
	if AREAS[area] then
		soon(player)
	end
end)
for _, player in Players:GetPlayers() do
	soon(player)
end

-- "Fighting" = true while the player's robot is in a fight, so it isn't walking next to them too.
while true do
	task.wait(0.5)
	for _, player in Players:GetPlayers() do
		local fighting = combat.Battles ~= nil and combat.Battles:IsBusy(player)
		player:SetAttribute("Fighting", if fighting then true else nil)
	end
end
