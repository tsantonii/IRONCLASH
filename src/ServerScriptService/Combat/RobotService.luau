--!strict
-- RobotService
-- Owner: Person 2 (Combat). Server-only.
--
-- A robot = one of the player's saved loadouts (Core's LoadoutService, five component Uids) plus
-- combat's own settings for it in the "Robots" data area: name, fighting style and abilities.
-- Implements SHARED_CONTRACTS v0.3 section 12.1. Parts are equipped through Core (Core_EquipComponent);
-- this service never copies components and computes stats fresh every time, never stores them.
--
-- Dependencies (RobotService.new(deps)), so tests can pass fakes:
--   PlayerData   Core PlayerDataService: WaitForData(player), Update(player, "Robots", fn)
--   Loadouts     Core LoadoutService: GetLoadouts(player), GetActiveLoadout(player)
--   FilterName   optional (player, text) -> string?  (default TextService, for everyone to see)
--   Now          optional clock (default os.clock)
-- Results are (value) or (nil, "ErrorCode"). Every argument is treated as untrusted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local Controllers = require(ReplicatedStorage.Config.Controllers)
local RobotAssembler = require(script.Parent.RobotAssembler)
local Abilities = require(script.Parent.Abilities)

local RobotService = {}
RobotService.__index = RobotService

RobotService.AREA = "Robots"
RobotService.VERSION = 1

function RobotService.DefaultFilterName(player: Player, text: string): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok and type(result) == "string" then result else nil
end

function RobotService.new(deps: any)
	assert(type(deps) == "table" and deps.PlayerData and deps.Loadouts, "RobotService.new needs PlayerData and Loadouts")
	local self = setmetatable({}, RobotService)
	self._data = deps.PlayerData
	self._loadouts = deps.Loadouts
	self._filter = deps.FilterName or RobotService.DefaultFilterName
	self._now = deps.Now or os.clock
	self._lastName = {} :: { [number]: number }
	-- Person 4 can restrict abilities to unlocked ones: fn(player, abilityId) -> boolean. Must not yield.
	self._abilityUnlocked = function(_player: any, _id: string): boolean
		return true
	end
	return self
end

function RobotService:SetAbilityUnlockCheck(fn: (any, string) -> boolean)
	self._abilityUnlocked = fn
end

-- A complete, valid Robots area from whatever is saved (nil, {}, or older data). Never deletes fields.
function RobotService.Normalize(saved: any): any
	local area: any = if type(saved) == "table" then table.clone(saved) else {}
	area.Version = RobotService.VERSION
	area.Robots = if type(area.Robots) == "table" then table.clone(area.Robots) else {}
	area.Pve = if type(area.Pve) == "table" then table.clone(area.Pve) else {}
	if type(area.Pve.Cleared) ~= "number" then
		area.Pve.Cleared = 0
	end
	area.Pvp = if type(area.Pvp) == "table" then table.clone(area.Pvp) else {}
	local P = CombatConfig.Pvp
	for key, default in { Rating = P.StartRating, Peak = P.StartRating, Games = 0, Wins = 0, Losses = 0, Draws = 0 } do
		if type(area.Pvp[key]) ~= "number" then
			area.Pvp[key] = default
		end
	end
	-- Rolled fighting styles (StyleService): { Unlocked = { [id] = true }, SinceNew = repeats in a row }.
	area.Styles = if type(area.Styles) == "table" then table.clone(area.Styles) else {}
	area.Styles.Unlocked = if type(area.Styles.Unlocked) == "table" then table.clone(area.Styles.Unlocked) else {}
	if type(area.Styles.SinceNew) ~= "number" then
		area.Styles.SinceNew = 0
	end
	for key, robot in area.Robots do
		local r = if type(robot) == "table" then table.clone(robot) else {}
		if type(r.Name) ~= "string" then
			r.Name = CombatConfig.Robots.DefaultName .. " " .. tostring(key)
		end
		if CombatConfig.Styles[r.Style] == nil then
			r.Style = CombatConfig.DefaultStyle
		end
		local abilities = {}
		if type(r.Abilities) == "table" then
			for _, id in r.Abilities do
				if Abilities.Exists(id) and not table.find(abilities, id) and #abilities < CombatConfig.MaxEquippedAbilities then
					table.insert(abilities, id)
				end
			end
		end
		r.Abilities = abilities
		area.Robots[key] = r
	end
	return area
end

-- Styles without a Rarity belong to everyone; the others must have been rolled.
function RobotService.OwnsStyle(area: any, style: string): boolean
	local config = CombatConfig.Styles[style]
	return config ~= nil and (config.Rarity == nil or area.Styles.Unlocked[style] == true)
end

local function key(index: number): string
	return tostring(index)
end

function RobotService:GetArea(player: any): any?
	local data = self._data.WaitForData(player)
	if data == nil then
		return nil
	end
	return RobotService.Normalize(data.Robots)
end

-- Loadout index the player fights with, and the loadouts area.
function RobotService:_loadoutsOf(player: any): (any?, number?)
	local loadouts = self._loadouts.GetLoadouts(player)
	if type(loadouts) ~= "table" or type(loadouts.List) ~= "table" then
		return nil, nil
	end
	return loadouts, loadouts.Active
end

local function validIndex(loadouts: any, index: any): boolean
	return type(index) == "number" and index % 1 == 0 and index >= 1 and loadouts.List[index] ~= nil
end

-- Robot settings for a loadout index (defaults if never customised).
function RobotService:GetRobot(player: any, index: number): any?
	local area = self:GetArea(player)
	if area == nil then
		return nil
	end
	local robot = area.Robots[key(index)]
	if robot then
		return robot
	end
	return { Name = CombatConfig.Robots.DefaultName .. " " .. index, Style = CombatConfig.DefaultStyle, Abilities = {} }
end

function RobotService:_update(player: any, fn: (any) -> string?): (boolean?, string?)
	local err
	local ok, updateErr = pcall(function()
		self._data.Update(player, RobotService.AREA, function(current)
			local area = RobotService.Normalize(current)
			err = fn(area)
			return if err then current or area else area
		end)
	end)
	if not ok then
		warn("[RobotService] update failed: " .. tostring(updateErr))
		return nil, "NotLoaded"
	end
	if err then
		return nil, err
	end
	return true
end

function RobotService:_robotFor(area: any, index: number): any
	local k = key(index)
	if area.Robots[k] == nil then
		area.Robots[k] = { Name = CombatConfig.Robots.DefaultName .. " " .. index, Style = CombatConfig.DefaultStyle, Abilities = {} }
	end
	return area.Robots[k]
end

function RobotService:_checkIndex(player: any, index: any): string?
	local loadouts = self:_loadoutsOf(player)
	if loadouts == nil then
		return "NotLoaded"
	end
	if not validIndex(loadouts, index) then
		return "InvalidRobot"
	end
	return nil
end

-- Filters and saves a robot name. One name per player per NameSubmitCooldown seconds.
function RobotService:Rename(player: any, index: any, name: any): (boolean?, string?)
	local bad = self:_checkIndex(player, index)
	if bad then
		return nil, bad
	end
	local settings = CombatConfig.Robots
	if type(name) ~= "string" then
		return nil, "InvalidName"
	end
	local trimmed = string.match(name, "^%s*(.-)%s*$") or ""
	local length = utf8.len(trimmed)
	if length == nil or length < settings.NameMinLength or length > settings.NameMaxLength then
		return nil, "InvalidName"
	end
	local now = self._now()
	local last = self._lastName[player.UserId]
	if last and now - last < settings.NameSubmitCooldown then
		return nil, "NameCooldown"
	end
	self._lastName[player.UserId] = now
	local filtered = self._filter(player, trimmed)
	if type(filtered) ~= "string" or filtered == "" then
		return nil, "FilterFailed"
	end
	return self:_update(player, function(area)
		self:_robotFor(area, index).Name = filtered
		return nil
	end)
end

function RobotService:SetStyle(player: any, index: any, style: any): (boolean?, string?)
	local bad = self:_checkIndex(player, index)
	if bad then
		return nil, bad
	end
	if type(style) ~= "string" or CombatConfig.Styles[style] == nil then
		return nil, "InvalidStyle"
	end
	return self:_update(player, function(area)
		if not RobotService.OwnsStyle(area, style) then
			return "StyleLocked"
		end
		self:_robotFor(area, index).Style = style
		return nil
	end)
end

-- Equips up to MaxEquippedAbilities abilities (a list; empty clears them).
function RobotService:SetAbilities(player: any, index: any, list: any): (boolean?, string?)
	local bad = self:_checkIndex(player, index)
	if bad then
		return nil, bad
	end
	if type(list) ~= "table" or #list > CombatConfig.MaxEquippedAbilities then
		return nil, "InvalidAbilities"
	end
	local clean = {}
	for i, id in list do
		if type(i) ~= "number" or not Abilities.Exists(id) or table.find(clean, id) then
			return nil, "InvalidAbilities"
		end
		if not self._abilityUnlocked(player, id) then
			return nil, "AbilityLocked"
		end
		table.insert(clean, id)
	end
	return self:_update(player, function(area)
		self:_robotFor(area, index).Abilities = clean
		return nil
	end)
end

local function visualOf(parts: any): any
	local visual = {}
	for category, component in parts do
		visual[category] = {
			DefinitionId = component.DefinitionId,
			Rarity = component.Rarity,
			Mutation = component.Mutation,
			Variant = component.Variant,
			Seed = type(component.Visual) == "table" and component.Visual.Seed or nil,
			Condition = component.Condition,
			Tag = component.Tag,
		}
	end
	return visual
end

--[[
	The fighter for the player's active loadout, ready for BattleEngine.Simulate, or nil and a reason.
	options.Normalize: apply the competitive ruleset (ranked).
	Abilities the player no longer has unlocked are dropped, so locked abilities never reach a fight.
]]
function RobotService:GetFighter(player: any, options: any?): (any?, string?)
	local loadouts, active = self:_loadoutsOf(player)
	if loadouts == nil or active == nil then
		return nil, "NotLoaded"
	end
	local parts = self._loadouts.GetActiveLoadout(player)
	if type(parts) ~= "table" then
		return nil, "NotLoaded"
	end
	local data = self._data.WaitForData(player)
	local stats, reason = RobotAssembler.Build(parts, Controllers.buff(data and data.Controllers))
	if not stats then
		return nil, "Incomplete:" .. tostring(reason)
	end
	local robot = self:GetRobot(player, active)
	if robot == nil then
		return nil, "NotLoaded"
	end
	local abilities = {}
	for _, id in robot.Abilities do
		if self._abilityUnlocked(player, id) then
			table.insert(abilities, id)
		end
	end
	local rating = RobotAssembler.PowerRating(stats)
	if options and options.Normalize then
		local P = CombatConfig.Pvp
		stats = RobotAssembler.Normalize(stats, P.NormalizeTarget, P.NormalizeStrength)
	end
	return {
		Name = robot.Name,
		Stats = stats,
		Style = robot.Style,
		Abilities = abilities,
		Mechanics = {},
		PowerRating = rating, -- unnormalised, for matchmaking and display
		Visual = visualOf(parts),
		LoadoutIndex = active,
	}
end

-- Called by BattleService only.
function RobotService:RecordPveWin(player: any, level: number): boolean
	local firstClear = false
	self:_update(player, function(area)
		if level > area.Pve.Cleared then
			area.Pve.Cleared = level
			firstClear = true
		end
		return nil
	end)
	return firstClear
end

-- Called by BattleService only. ratingAfter is nil for unranked games.
function RobotService:RecordPvp(player: any, score: number, ratingAfter: number?)
	self:_update(player, function(area)
		local p = area.Pvp
		if score == 1 then p.Wins += 1 elseif score == 0 then p.Losses += 1 else p.Draws += 1 end
		if ratingAfter then
			p.Games += 1
			p.Rating = ratingAfter
			p.Peak = math.max(p.Peak, ratingAfter)
		end
		return nil
	end)
end

-- Refilters saved robot names. Call when a player joins (Roblox requires refiltering stored text).
-- The filter waits on a web call, and Core refuses update functions that wait, so names are filtered
-- first and the results saved in one quick update. A name renamed meanwhile is left alone.
function RobotService:RefilterNames(player: any)
	local area = self:GetArea(player)
	if area == nil then
		return
	end
	local results = {}
	for k, robot in area.Robots do
		local original = robot.Name
		local ok, filtered = pcall(self._filter, player, original)
		results[k] = {
			Original = original,
			Name = if ok and type(filtered) == "string" and filtered ~= "" then filtered else CombatConfig.Robots.DefaultName .. " " .. k,
		}
	end
	if next(results) == nil then
		return
	end
	self:_update(player, function(current)
		for k, r in results do
			local robot = current.Robots[k]
			if robot and robot.Name == r.Original then
				robot.Name = r.Name
			end
		end
		return nil
	end)
end

-- What the player's combat UI needs: robots per loadout with power ratings, PvE and PvP progress.
function RobotService:GetProfile(player: any): any?
	local area = self:GetArea(player)
	local loadouts, active = self:_loadoutsOf(player)
	if area == nil or loadouts == nil then
		return nil
	end
	local robots = {}
	for index in loadouts.List do
		local robot = area.Robots[key(index)] or { Name = CombatConfig.Robots.DefaultName .. " " .. index, Style = CombatConfig.DefaultStyle, Abilities = {} }
		robots[key(index)] = { Name = robot.Name, Style = robot.Style, Abilities = robot.Abilities }
	end
	local fighter = self:GetFighter(player)
	return {
		Robots = robots,
		ActiveIndex = active,
		ActivePower = if fighter then fighter.PowerRating else nil,
		Pve = area.Pve,
		Pvp = area.Pvp,
		UnlockedStyles = area.Styles.Unlocked,
	}
end

-- The fighter for the tutorial fight: the active robot as it is, with any empty slot filled by the
-- matching part of PvE level 1, so a player with one crafted part can still fight. nil if not loaded.
function RobotService:GetTutorialFighter(player: any, fillers: { [string]: any }): any?
	local loadouts, active = self:_loadoutsOf(player)
	if loadouts == nil or active == nil then
		return nil
	end
	local equipped = self._loadouts.GetActiveLoadout(player)
	local parts = {}
	for _, category in CombatConfig.Categories do
		local part = type(equipped) == "table" and equipped[category] or nil
		parts[category] = if type(part) == "table" and type(part.Stats) == "table" then part else fillers[category]
	end
	local stats = RobotAssembler.Build(parts)
	if stats == nil then
		return nil
	end
	local robot = self:GetRobot(player, active)
	local abilities = {}
	for _, id in (robot and robot.Abilities or {}) do
		if self._abilityUnlocked(player, id) then
			table.insert(abilities, id)
		end
	end
	return {
		Name = robot and robot.Name or (CombatConfig.Robots.DefaultName .. " " .. active),
		Stats = stats,
		Style = robot and robot.Style or CombatConfig.DefaultStyle,
		Abilities = abilities,
		Mechanics = {},
		PowerRating = RobotAssembler.PowerRating(stats),
		Visual = visualOf(parts),
		LoadoutIndex = active,
	}
end

-- Core deleted robot preset `deleted` and moved every preset above it down by one
-- (LoadoutService.OnLoadoutDeleted). Robots are keyed by preset index, so do the same: drop the
-- deleted robot's name and style, and move each one above it down. One quick update; never yields.
function RobotService:OnLoadoutDeleted(player: any, deleted: number): (boolean?, string?)
	if type(deleted) ~= "number" or deleted < 1 or deleted % 1 ~= 0 then
		return nil, "InvalidIndex"
	end
	return self:_update(player, function(area)
		local moved = {}
		for k, robot in area.Robots do
			local index = tonumber(k)
			if index == nil or index < deleted then
				moved[k] = robot
			elseif index > deleted then
				moved[key(index - 1)] = robot
			end
		end
		area.Robots = moved
		return nil
	end)
end

function RobotService:RemovePlayer(player: any)
	self._lastName[player.UserId] = nil
end

return RobotService
