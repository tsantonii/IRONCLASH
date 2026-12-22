--!strict
--[[
	Config.BattleRewards
	Owner: Person 4 (Economy and Progression)

	What battles pay. PvE amounts per level are declared by Person 2 (Config.CombatOpponents.Rewards);
	this file only sets the first-clear bonus. PvP amounts and limits are all here.
	Private, Challenge and Tutorial battles pay nothing: two friends could trade wins.
]]

return {
	Pve = {
		-- The first win against a level pays the declared reward this many times over.
		FirstClearMultiplier = 4,
		-- Cores for beating a boss level for the first time: Levels[level] = Cores.
		FirstClearCores = { ["5"] = 1, ["10"] = 2, ["15"] = 3, ["20"] = 4, ["25"] = 6, ["30"] = 10, ["35"] = 6, ["40"] = 8, ["45"] = 10, ["50"] = 12, ["55"] = 15, ["60"] = 30 } :: { [string]: number },
	},
	Pvp = {
		Ranked = { Win = 15, Draw = 8, Loss = 5, WinPoints = 10, DrawPoints = 4, LossPoints = 2 },
		Casual = { Win = 8, Draw = 4, Loss = 3, WinPoints = 5, DrawPoints = 2, LossPoints = 1 },
		-- Paid PvP battles per UTC day, and paid battles against the same opponent per day.
		-- Past either limit the battle still counts for rating, but pays no Credits, points or win stats.
		MaxPerDay = 40,
		MaxPerOpponentPerDay = 5,
	} :: any,
}
