--[[
	WorldBootstrap
	Owner: Person 3 (World, UI and Events)

	Starts the world services: weather, global events, seasons, seasonal decorations, and the
	movement speed check, and the players' welding stations.
]]

local WorldEventService = require(script.Parent.WorldEventService)
local DecorationService = require(script.Parent.WorldEventService.DecorationService)

WorldEventService.Start()
require(script.Parent.MovementGuard).Start()
require(script.Parent.WeldStations).Start()

local function applyDecor(state)
	DecorationService.Apply(if state and state.Season then state.Season.Id else nil)
end
applyDecor(WorldEventService.GetState())
WorldEventService.Changed:Connect(applyDecor)
