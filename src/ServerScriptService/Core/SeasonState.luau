--!strict
--[[
	SeasonState
	Owner: Person 1 (Core)

	Which season Core should make parts for. Core knows no season by name: ProgressionBootstrap gives it the
	SeasonClock (Person 3's dates), and everything that makes a part asks here.

	  SeasonState.SetProvider(fn: (now) -> { Id, Key, Tag, EndsAt }?)
	  state:Get() -> { Id, Key, Tag, EndsAt }?          nil = no season (or no provider yet)
	  state:EventVariant() -> { Id, Chance, Tag }?      the running season's special variant (Config.Components)
	Must not yield; an error counts as "no season".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Components = require(ReplicatedStorage.Config.Components)

local Class = {}
Class.__index = Class

function Class.new(deps: { now: () -> number })
	return setmetatable({ _now = deps.now, _provider = nil :: any }, Class)
end

function Class.SetProvider(self: any, fn: (number) -> any?)
	self._provider = fn
end

function Class.Get(self: any): any?
	if self._provider == nil then
		return nil
	end
	local ok, season = pcall(self._provider, self._now())
	return if ok and type(season) == "table" and type(season.Id) == "string" then season else nil
end

function Class.EventVariant(self: any): any?
	local season = self:Get()
	if season == nil then
		return nil
	end
	for id, info in Components.EventVariants do
		if info.Season == season.Id then
			return { Id = id, Chance = info.Chance, Tag = season.Tag }
		end
	end
	return nil
end

local SeasonState = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().season
end

function SeasonState.SetProvider(fn: (number) -> any?)
	shared():SetProvider(fn)
end
function SeasonState.Get(): any?
	return shared():Get()
end

return SeasonState
