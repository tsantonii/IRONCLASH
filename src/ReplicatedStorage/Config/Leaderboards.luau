--!strict
--[[
	Config.Leaderboards
	Owner: Person 4 (Economy and Progression)

	The boards. They are for glory: no board pays a prize. Scores are written by the server only (Progression.LeaderboardService).

	  Period   "Week"     points that start again every Monday 00:00 UTC (lifetime stats are kept elsewhere)
	           "Season"   points for the running season only
	           "AllTime"  the value of a lifetime metric (Progression.Metrics), never reset
	  Slow     true = the metric is only looked at once a minute (it is dear to work out)
	  Store    OrderedDataStore name. Week and Season boards add the period to it. Never rename a live one.
]]

return {
	Boards = {
		Weekly = { Order = 1, DisplayName = "This Week", Period = "Week", Store = "Weekly_v1", ValueName = "Points" },
		Season = { Order = 2, DisplayName = "Season", Period = "Season", Store = "Season_v1", ValueName = "Event Tokens earned" },
		Wins = { Order = 3, DisplayName = "PvP Wins", Period = "AllTime", Store = "AllTimePvpWins_v1", Metric = "PvpWins", ValueName = "Wins" },
		Championships = { Order = 4, DisplayName = "Championships", Period = "AllTime", Store = "AllTimeCups_v1", Metric = "TournamentWins", ValueName = "Titles" },
		Collection = { Order = 5, DisplayName = "Collection", Period = "AllTime", Store = "AllTimeFinds_v1", Metric = "Finds", ValueName = "Entries" },
		RareFinds = { Order = 6, DisplayName = "Rarest Finds", Period = "AllTime", Store = "AllTimeRare_v1", Metric = "RareFinds", ValueName = "Mythic+" },
		WinStreak = { Order = 7, DisplayName = "Best Win Streak", Period = "AllTime", Store = "AllTimeStreak_v1", Metric = "BestStreak", ValueName = "Wins in a row" },
		NetWorth = { Order = 8, DisplayName = "Net Worth", Period = "AllTime", Slow = true, Store = "AllTimeWorth_v1", Metric = "NetWorth", ValueName = "Highest ever, in Credits" },
		Power = { Order = 9, DisplayName = "Strongest Robots", Period = "AllTime", Slow = true, Store = "AllTimePower_v1", Metric = "BestPower", ValueName = "Best power" },
		Victories = { Order = 10, DisplayName = "Fights Won", Period = "AllTime", Store = "AllTimeVictories_v1", Metric = "BattleWins", ValueName = "Wins, all modes" },
		PlayTime = { Order = 11, DisplayName = "Time Played", Period = "AllTime", Slow = true, Store = "AllTimeMinutes_v1", Metric = "PlayMinutes", ValueName = "Minutes" },
	} :: { [string]: any },

	Size = 50, -- entries kept and sent to clients
	FlushSeconds = 60, -- scores are written this often...
	MaxWritesPerFlush = 30, -- ...and no more than this many at once; the rest wait for the next round
	RefreshSeconds = 15, -- one board's top list is read every this many seconds: one somebody waits for, else the next in turn
}
