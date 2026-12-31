--!strict
--[[
	Config.PlayerStats
	Owner: Person 4 (Economy and Progression)

	Numbers behind the public stats card (Progression.PlayerStatsService, the Players screen).

	Net worth is in Credits: money at these rates, every part at its sell value (Shared.PartMath.sellValue) and
	every controller at a share of its shop price. It is only shown and ranked; nothing can be bought with it.
]]

return {
	-- What one of each currency counts for, in Credits. Scrap counts for nothing: a high station makes millions a minute
	-- and none of it can become Credits, so any share of it would drown everything else.
	Worth = { Credits = 1, Cores = 25 } :: { [string]: number },
	ControllerShare = 0.5,

	SaveSeconds = 300, -- how often an online player's public card is saved for other servers
	CacheSeconds = 60, -- how long a looked-up card (or "nobody there") is remembered by a server
	Store = "PublicStats_v1",
}
