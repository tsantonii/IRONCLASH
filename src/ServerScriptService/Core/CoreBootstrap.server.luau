--[[
	CoreBootstrap
	Owner: Person 1 (Core)

	Starts the core services in order. Other areas start their own services
	from their own bootstrap scripts and should call PlayerDataService.WaitForData
	before touching a player's data.
]]

local PlayerDataService = require(script.Parent.PlayerDataService)

PlayerDataService.Start()
