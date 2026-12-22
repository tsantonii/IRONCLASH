--!strict
--[[
	StationService
	Owner: Person 1 (Core)

	The rules of the welding stations (numbers: Config.Weld). Services/WeldStations puts them in the world.

	  Assign(player) -> slot?          gives the player a free slot (1..Config.Weld.Stations), keeps the one they have
	  GetSlot(player) -> slot?
	  Release(player)                  when they leave: the slot is free again
	  SetWelding(player, on) / IsWelding(player)    set by the world service from where the character stands;
	                                   ClickService pays only while it is on
	  GetLevel(player) -> number       counts an upgrade whose time is up
	  GetBonus(player) -> number       added to the click multiplier (registered with ModifierService)
	  StartUpgrade(player, currentLevel) -> (ok, err?)   pays and starts the timer.
	      currentLevel is the level the player was looking at; it is only compared, so a double click can't buy twice.
	      err = "not_loaded" | "stale" | "max_level" | "upgrading" | "insufficient" | "failed"
	  Settle(player) -> boolean        saves a finished upgrade (true if one finished)

	Saved in the `Station` area: { Level, UpgradeEndsAt? } (os.time, so it also runs while the player is away).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Weld = require(ReplicatedStorage.Config.Weld)

local Class = {}
Class.__index = Class

function Class.new(deps: { data: any, currency: any, now: () -> number })
	return setmetatable({ _deps = deps, _slots = {} :: { [number]: any }, _welding = {} :: { [any]: boolean } }, Class)
end

-- Slots fill in the order the map numbers them (the map mirrors odd and even ones, so few players look balanced too).
function Class.Assign(self: any, player: any): number?
	local have = self:GetSlot(player)
	if have then
		return have
	end
	for slot = 1, Weld.Stations do
		if self._slots[slot] == nil then
			self._slots[slot] = player
			return slot
		end
	end
	return nil
end

function Class.GetSlot(self: any, player: any): number?
	for slot, owner in self._slots do
		if owner == player then
			return slot
		end
	end
	return nil
end

function Class.Release(self: any, player: any)
	local slot = self:GetSlot(player)
	if slot then
		self._slots[slot] = nil
	end
	self._welding[player] = nil
end

function Class.SetWelding(self: any, player: any, on: boolean)
	self._welding[player] = if on and self:GetSlot(player) ~= nil then true else nil
end

function Class.IsWelding(self: any, player: any): boolean
	return self._welding[player] == true
end

function Class.GetLevel(self: any, player: any): number
	return Weld.level(self._deps.data:_peek(player, "Station"), self._deps.now())
end

function Class.GetBonus(self: any, player: any): number
	return Weld.Levels[self:GetLevel(player)].Bonus
end

function Class.Settle(self: any, player: any): boolean
	local saved = self._deps.data:_peek(player, "Station")
	if saved == nil or type(saved.UpgradeEndsAt) ~= "number" or self._deps.now() < saved.UpgradeEndsAt then
		return false
	end
	local level = self:GetLevel(player)
	self._deps.data:Update(player, "Station", function(station)
		station.Level = level
		station.UpgradeEndsAt = nil
		return station
	end)
	return true
end

function Class.StartUpgrade(self: any, player: any, currentLevel: any): (boolean, string?)
	local deps = self._deps
	if not deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	self:Settle(player)
	local saved = deps.data:_peek(player, "Station")
	local level = self:GetLevel(player)
	if currentLevel ~= level then
		return false, "stale"
	end
	if saved and saved.UpgradeEndsAt ~= nil then
		return false, "upgrading"
	end
	local nextLevel = Weld.Levels[level + 1]
	if nextLevel == nil then
		return false, "max_level"
	end
	local ok, err = deps.currency:Purchase(player, Weld.Currency, nextLevel.Cost, `Station:{level + 1}`, "Station", function(station)
		station.Level = level
		station.UpgradeEndsAt = deps.now() + nextLevel.Seconds
		return station
	end)
	if not ok then
		return false, if err == "insufficient" or err == "not_loaded" then err else "failed"
	end
	return true, nil
end

--------------------------------------------------------------------------------

local StationService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().station
end

function StationService.Assign(player: Player): number?
	return shared():Assign(player)
end
function StationService.GetSlot(player: Player): number?
	return shared():GetSlot(player)
end
function StationService.Release(player: Player)
	shared():Release(player)
end
function StationService.SetWelding(player: Player, on: boolean)
	shared():SetWelding(player, on)
end
function StationService.GetLevel(player: Player): number
	return shared():GetLevel(player)
end
function StationService.Settle(player: Player): boolean
	return shared():Settle(player)
end

return StationService