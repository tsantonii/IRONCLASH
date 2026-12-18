--!strict
--[[
	SettingsService
	Owner: Person 1 (Core). Settings list: Config.Settings.

	  SettingsService.Get(player) -> { [SettingId]: value }   (defaults filled in, read-only)
	  SettingsService.Set(player, id, value) -> (ok, err?)   err = "not_loaded" | "bad_setting" | "bad_value"
	Client: remote Core_UpdateSetting(id, value).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SettingsConfig = require(ReplicatedStorage.Config.Settings)

local Class = {}
Class.__index = Class

local function valid(spec: any, value: any): boolean
	if spec.Type == "boolean" then
		return type(value) == "boolean"
	elseif spec.Type == "number" then
		return type(value) == "number" and value == value and value >= spec.Min and value <= spec.Max
	end
	return false
end

function Class.new(deps: { data: any })
	return setmetatable({ _deps = deps }, Class)
end

function Class.Get(self: any, player: any): { [string]: any }?
	local saved = self._deps.data:_peek(player, "Settings")
	if saved == nil then
		return nil
	end
	local result = {}
	for id, spec in SettingsConfig do
		local value = saved[id]
		result[id] = if valid(spec, value) then value else spec.Default
	end
	return table.freeze(result)
end

function Class.Set(self: any, player: any, id: string, value: any): (boolean, string?)
	if not self._deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local spec = if type(id) == "string" then (SettingsConfig :: any)[id] else nil
	if spec == nil then
		return false, "bad_setting"
	end
	if not valid(spec, value) then
		return false, "bad_value"
	end
	self._deps.data:Update(player, "Settings", function(settings)
		settings[id] = value
		return settings
	end)
	return true, nil
end

--------------------------------------------------------------------------------

local SettingsService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().settings
end

function SettingsService.Get(player: Player)
	return shared():Get(player)
end
function SettingsService.Set(player: Player, id: string, value: any)
	return shared():Set(player, id, value)
end

return SettingsService
