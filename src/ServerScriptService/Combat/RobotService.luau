--!strict
-- RobotService
-- Owner: Person 2 (Combat)
-- Server-only. Creates, names, deletes and assembles a player's robots, and answers questions other
-- systems ask about them (stats, power rating, "is this component equipped?").
-- Implements SHARED_CONTRACTS.md section 8 (proposed, PR #4).
--
-- Dependencies are passed in to RobotService.new(deps) instead of required directly, because Person 1's
-- PlayerDataService and InventoryService don't exist yet. The game will pass the real services; tests
-- pass fakes. Only the functions listed in the contract are used:
--   PlayerData.WaitForData(player) -> PlayerData?
--   PlayerData.Update(player, "Robots", fn)        -- fn gets the current Robots table, returns the new one
--   Inventory.GetComponents(player) -> { [uid]: ComponentInstance }
--
-- Every function that takes player input treats it as untrusted (it will be reached from remotes):
-- types, lengths and ownership are checked here. Results are (ok-value, nil) or (nil, "ErrorCode").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local HttpService = game:GetService("HttpService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatTypes = require(script.Parent.CombatTypes)
local StatCalculator = require(script.Parent.StatCalculator)

type RobotStats = CombatTypes.RobotStats
type ComponentDefinition = CombatTypes.ComponentDefinition

export type Robot = {
	Id: string,
	Name: string,
	Parts: { [string]: string }, -- slot -> component Uid; a missing key means the slot is empty
	FightingStyle: string,
	CreatedAt: number,
}

export type RobotsData = {
	List: { [string]: Robot },
	ActiveRobotId: string?,
	MaxRobots: number,
}

export type Dependencies = {
	PlayerData: {
		WaitForData: (player: any) -> any,
		Update: (player: any, area: string, fn: (any) -> any) -> (),
	},
	Inventory: {
		GetComponents: (player: any) -> { [string]: any },
	},
	-- Looks up a component definition by DefinitionId (component definitions live in ReplicatedStorage.Config).
	GetDefinition: (definitionId: string) -> ComponentDefinition?,
	-- Returns the filtered name everyone may see, or nil if filtering failed. Defaults to TextService.
	FilterName: ((player: any, text: string) -> string?)?,
	-- Current time in seconds. Defaults to os.time.
	Now: (() -> number)?,
	-- New unique robot id. Defaults to HttpService:GenerateGUID(false).
	GenerateId: (() -> string)?,
}

local RobotService = {}
RobotService.__index = RobotService

local MAX_ID_LENGTH = 64

local isSlot: { [string]: boolean } = {}
for _, slot in CombatConfig.Slots do
	isSlot[slot] = true
end

-- Filters a robot name with TextService for everyone in the server to see. Nil on any failure.
function RobotService.DefaultFilterName(player: Player, text: string): string?
	local ok, result = pcall(function()
		local filterResult = TextService:FilterStringAsync(text, player.UserId)
		return filterResult:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(result) == "string" then
		return result
	end
	return nil
end

function RobotService.new(deps: Dependencies)
	assert(type(deps) == "table", "RobotService.new needs dependencies")
	assert(deps.PlayerData and deps.Inventory and deps.GetDefinition, "RobotService.new: missing a required dependency")
	local self = setmetatable({}, RobotService)
	self._playerData = deps.PlayerData
	self._inventory = deps.Inventory
	self._getDefinition = deps.GetDefinition
	self._filterName = deps.FilterName or RobotService.DefaultFilterName
	self._now = deps.Now or os.time
	self._generateId = deps.GenerateId or function()
		return HttpService:GenerateGUID(false)
	end
	self._lastNameSubmit = {} :: { [any]: number }
	return self
end

local function isShortString(value: any, maxLength: number): boolean
	return type(value) == "string" and #value > 0 and #value <= maxLength
end

-- Turns whatever is saved (nil, {}, or a full RobotsData) into a complete RobotsData.
local function normalize(saved: any): RobotsData
	local data: any = if type(saved) == "table" then saved else {}
	if type(data.List) ~= "table" then
		data.List = {}
	end
	if type(data.MaxRobots) ~= "number" then
		data.MaxRobots = CombatConfig.Robots.StartingMaxRobots
	end
	if data.ActiveRobotId ~= nil and data.List[data.ActiveRobotId] == nil then
		data.ActiveRobotId = nil
	end
	return data
end

local function countRobots(robots: RobotsData): number
	local count = 0
	for _ in robots.List do
		count += 1
	end
	return count
end

local function playerKey(player: any): any
	return if type(player) == "table" or typeof(player) == "Instance" then player.UserId else player
end

-- Applies fn to the player's Robots table inside PlayerData.Update. fn returns (result, errorCode);
-- on an error the saved data is left as it was.
function RobotService:_mutate(player: any, fn: (RobotsData) -> (any, string?)): (any, string?)
	local result, errorCode
	self._playerData.Update(player, "Robots", function(current)
		local robots = normalize(current)
		result, errorCode = fn(robots)
		if errorCode then
			return current
		end
		return robots
	end)
	return result, errorCode
end

-- Checks the name length and the one-submission-per-minute limit, then filters it.
function RobotService:_prepareName(player: any, name: any): (string?, string?)
	local settings = CombatConfig.Robots
	if type(name) ~= "string" then
		return nil, "InvalidName"
	end
	local trimmed = string.match(name, "^%s*(.-)%s*$") or ""
	if utf8.len(trimmed) == nil or #trimmed < settings.NameMinLength or (utf8.len(trimmed) :: number) > settings.NameMaxLength then
		return nil, "InvalidName"
	end
	local key = playerKey(player)
	local now = self._now()
	local last = self._lastNameSubmit[key]
	if last and now - last < settings.NameSubmitCooldown then
		return nil, "NameCooldown"
	end
	self._lastNameSubmit[key] = now
	local filtered = self._filterName(player, trimmed)
	if type(filtered) ~= "string" or filtered == "" then
		return nil, "FilterFailed"
	end
	return filtered
end

-- The player's robots, or nil if their data isn't loaded (for example they left).
function RobotService:GetRobots(player: any): RobotsData?
	local data = self._playerData.WaitForData(player)
	if data == nil then
		return nil
	end
	return normalize(data.Robots)
end

function RobotService:CreateRobot(player: any, name: any): (string?, string?)
	local robots = self:GetRobots(player)
	if robots == nil then
		return nil, "NoData"
	end
	if countRobots(robots) >= robots.MaxRobots then
		return nil, "RobotLimit"
	end
	local filtered, nameError = self:_prepareName(player, name)
	if not filtered then
		return nil, nameError
	end
	return self:_mutate(player, function(current)
		if countRobots(current) >= current.MaxRobots then
			return nil, "RobotLimit"
		end
		local id = self._generateId()
		current.List[id] = {
			Id = id,
			Name = filtered,
			Parts = {},
			FightingStyle = CombatConfig.DefaultFightingStyle,
			CreatedAt = self._now(),
		}
		if current.ActiveRobotId == nil then
			current.ActiveRobotId = id
		end
		return id
	end)
end

function RobotService:RenameRobot(player: any, robotId: any, name: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	local robots = self:GetRobots(player)
	if robots == nil then
		return nil, "NoData"
	end
	if robots.List[robotId] == nil then
		return nil, "InvalidRobot"
	end
	local filtered, nameError = self:_prepareName(player, name)
	if not filtered then
		return nil, nameError
	end
	return self:_mutate(player, function(current)
		local robot = current.List[robotId]
		if robot == nil then
			return nil, "InvalidRobot"
		end
		robot.Name = filtered
		return true
	end)
end

-- Deletes a robot. Its components stay in the inventory, just no longer equipped.
function RobotService:DeleteRobot(player: any, robotId: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	return self:_mutate(player, function(current)
		if current.List[robotId] == nil then
			return nil, "InvalidRobot"
		end
		current.List[robotId] = nil
		if current.ActiveRobotId == robotId then
			current.ActiveRobotId = next(current.List)
		end
		return true
	end)
end

-- Puts an owned component into its slot on a robot. A component already in that slot is unequipped
-- (it stays in the inventory). A component equipped on another robot must be unequipped there first.
function RobotService:EquipPart(player: any, robotId: any, componentUid: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	if not isShortString(componentUid, MAX_ID_LENGTH) then
		return nil, "InvalidComponent"
	end
	local owned = self._inventory.GetComponents(player)
	local instance = owned and owned[componentUid]
	if instance == nil then
		return nil, "NotOwned"
	end
	local definition = self._getDefinition(instance.DefinitionId)
	if definition == nil or not isSlot[definition.Slot] then
		return nil, "UnknownComponent"
	end
	return self:_mutate(player, function(current)
		local robot = current.List[robotId]
		if robot == nil then
			return nil, "InvalidRobot"
		end
		for otherId, other in current.List do
			for _, uid in other.Parts do
				if uid == componentUid and otherId ~= robotId then
					return nil, "EquippedElsewhere"
				end
			end
		end
		robot.Parts[definition.Slot] = componentUid
		return true
	end)
end

function RobotService:UnequipPart(player: any, robotId: any, slot: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	if type(slot) ~= "string" or not isSlot[slot] then
		return nil, "InvalidSlot"
	end
	return self:_mutate(player, function(current)
		local robot = current.List[robotId]
		if robot == nil then
			return nil, "InvalidRobot"
		end
		robot.Parts[slot] = nil
		return true
	end)
end

function RobotService:SetActiveRobot(player: any, robotId: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	return self:_mutate(player, function(current)
		if current.List[robotId] == nil then
			return nil, "InvalidRobot"
		end
		current.ActiveRobotId = robotId
		return true
	end)
end

function RobotService:SetFightingStyle(player: any, robotId: any, styleId: any): (boolean?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	if type(styleId) ~= "string" or CombatConfig.FightingStyles[styleId] == nil then
		return nil, "InvalidStyle"
	end
	return self:_mutate(player, function(current)
		local robot = current.List[robotId]
		if robot == nil then
			return nil, "InvalidRobot"
		end
		robot.FightingStyle = styleId
		return true
	end)
end

-- True if the component is in any of the player's robots. Inventory removal and trading must refuse it.
function RobotService:IsComponentEquipped(player: any, uid: string): boolean
	local robots = self:GetRobots(player)
	if robots == nil then
		return false
	end
	for _, robot in robots.List do
		for _, equippedUid in robot.Parts do
			if equippedUid == uid then
				return true
			end
		end
	end
	return false
end

--[[
	A robot's final fight stats (components, rarity and fighting style applied), or nil and a reason.
	A part the player no longer owns counts as an empty slot, so a robot can't fight with traded-away parts.
]]
function RobotService:GetStats(player: any, robotId: any): (RobotStats?, string?)
	if not isShortString(robotId, MAX_ID_LENGTH) then
		return nil, "InvalidRobot"
	end
	local robots = self:GetRobots(player)
	if robots == nil then
		return nil, "NoData"
	end
	local robot = robots.List[robotId]
	if robot == nil then
		return nil, "InvalidRobot"
	end
	local owned = self._inventory.GetComponents(player) or {}
	local definitions = {}
	for slot, uid in robot.Parts do
		local instance = owned[uid]
		local definition = instance and self._getDefinition(instance.DefinitionId)
		if definition then
			definitions[slot] = definition
		end
	end
	local stats, reason = StatCalculator.Calculate(definitions)
	if not stats then
		return nil, reason
	end
	return StatCalculator.ApplyStyle(stats, robot.FightingStyle)
end

function RobotService:GetPowerRating(player: any, robotId: any): number?
	local stats = self:GetStats(player, robotId)
	return if stats then StatCalculator.PowerRating(stats) else nil
end

-- Refilters every robot name. Call when the player joins: Roblox requires saved player text to be
-- filtered again while its author is in the server. A name that fails filtering becomes FallbackName.
function RobotService:RefilterNames(player: any)
	self:_mutate(player, function(current)
		for _, robot in current.List do
			local filtered = self._filterName(player, robot.Name)
			robot.Name = if type(filtered) == "string" and filtered ~= "" then filtered else CombatConfig.Robots.FallbackName
		end
		return true
	end)
end

return RobotService
