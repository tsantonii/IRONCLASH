--!strict
--[[
	Config.BattleRewards
	Owner: Person 4 (Economy and Progression)

	What battles pay. PvE amounts per level are declared by Person 2 (Config.CombatOpponents.Rewards);
	this file adds the win and first-clear bonuses. PvP amounts and limits are all here.
	Fights are the main way to earn Credits and, next to cups and the season shop, the way to earn Cores by playing.
	Private and Challenge battles pay nothing: two friends could trade wins. The tutorial fight pays once per account.
]]

return {
	Pve = {
		-- The first win against a level pays the declared reward this many times over.
		FirstClearMultiplier = 4,
		-- Credits for every win, on top of what the level declares: a win always pays something, from the first level on.
		WinCredits = 5,
		-- Cores for beating a boss level for the first time: Levels[level] = Cores.
		FirstClearCores = { ["5"] = 1, ["10"] = 2, ["15"] = 3, ["20"] = 4, ["25"] = 6, ["30"] = 10, ["35"] = 6, ["40"] = 8, ["45"] = 10, ["50"] = 12, ["55"] = 15, ["60"] = 30 } :: { [string]: number },
		-- Cores for beating any boss again, and the most of these one player gets per UTC day.
		RepeatBossCores = 1,
		RepeatBossCoresPerDay = 4,
	},
	-- The first fight, once: enough for the next tutorial step, the station's first upgrade (Config.Weld).
	Tutorial = { Scrap = 300 } :: { [string]: number },
	Pvp = {
		Casual = { Win = 12, Draw = 6, Loss = 5, WinPoints = 5, DrawPoints = 2, LossPoints = 1 },
		-- Paid PvP battles per UTC day, and paid battles against the same opponent per day.
		-- Past either limit the battle still counts on the record, but pays no Credits, points or win stats.
		MaxPerDay = 40,
		MaxPerOpponentPerDay = 5,
	} :: any,
}
