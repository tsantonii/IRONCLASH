--[[
	WorldBootstrap
	Owner: Person 3 (World, UI and Events)

	Starts the world services: weather, global events, seasons, seasonal decorations, and the
	movement speed check, the players' welding stations and the parts shop.
]]

local WorldEventService = require(script.Parent.WorldEventService)
local DecorationService = require(script.Parent.WorldEventService.DecorationService)

WorldEventService.Start()
require(script.Parent.MovementGuard).Start()
require(script.Parent.WeldStations).Start()
require(script.Parent.ShopStall).Start()

local function applyDecor(state)
	DecorationService.Apply(if state and state.Season then state.Season.Id else nil)
end
applyDecor(WorldEventService.GetState())
WorldEventService.Changed:Connect(applyDecor)
