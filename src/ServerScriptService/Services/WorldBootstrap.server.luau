--[[
	WorldBootstrap
	Owner: Person 3 (World, UI and Events)

	Starts the world services: weather, global events, seasons, and seasonal decorations.
]]

local WorldEventService = require(script.Parent.WorldEventService)
local DecorationService = require(script.Parent.WorldEventService.DecorationService)

WorldEventService.Start()

local function applyDecor(state)
	DecorationService.Apply(if state and state.Season then state.Season.Id else nil)
end
applyDecor(WorldEventService.GetState())
WorldEventService.Changed:Connect(applyDecor)
