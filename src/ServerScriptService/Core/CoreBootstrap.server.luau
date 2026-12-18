--[[
	CoreBootstrap
	Owner: Person 1 (Core)

	Starts Core once: checks Config, creates and binds Core remotes, starts
	PlayerDataService (loading, autosave, save on leave/shutdown) and the
	auto-scavenge timer.

	Other areas start their own services from their own bootstrap scripts.
	They may require Core service modules at any time (services are built on
	first use) and must call PlayerDataService.WaitForData before touching a
	player's data.
]]

local CoreRoot = require(script.Parent.CoreRoot)

CoreRoot.start()
