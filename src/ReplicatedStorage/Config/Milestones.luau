--!strict
--[[
	Config.Milestones
	Owner: Person 4 (Economy and Progression)

	One-time goals. The server grants each one by itself the moment its metric reaches Goal
	(Progression.MilestoneService), and tells the client with the Progression_Notice remote.
	Ids are stable save-data identifiers: never rename or reuse one.

	  Group    "Starter" | "Collection" | "Battle" (UI sections)
	  Metric   a Progression.Metrics name
	  Luck     optional permanent additive luck (0.02 = +0.02), applied while the milestone is held
	  Rewards  reward list (kinds: Progression.Rewards)

	Reward kinds:
	  { Kind = "Currency", Currency, Amount }
	  { Kind = "Part", Choices = { definitionId }, Rarity }       unserialized rarities only
	  { Kind = "RobotKit", Rarity }   one Mk1 part for every category the player has no part for
	  { Kind = "Boost", Id, Modifier, Value, Seconds }            Core BoostService
	  { Kind = "Unlock", Id }                                     Config.Titles
	  { Kind = "Cosmetic", Id }                                   Config.Cosmetics with Source = "Achievement"
]]

local function scrap(amount: number)
	return { Kind = "Currency", Currency = "Scrap", Amount = amount }
end
local function credits(amount: number)
	return { Kind = "Currency", Currency = "Credits", Amount = amount }
end
local function cores(amount: number)
	return { Kind = "Currency", Currency = "Cores", Amount = amount }
end
local function unlock(id: string)
	return { Kind = "Unlock", Id = id }
end

return {
	-- The first session: a reward within seconds, a whole robot after the first machine.
	{ Id = "FirstSparks", Group = "Starter", DisplayName = "First Sparks", Metric = "Clicks", Goal = 10, Rewards = { scrap(250) } },
	{ Id = "FirstBuild", Group = "Starter", DisplayName = "First Build", Metric = "MachinesOpened", Goal = 1, Rewards = { { Kind = "RobotKit", Rarity = "Common" }, unlock("RookieBuilder") } },
	{ Id = "FirstVictory", Group = "Starter", DisplayName = "First Victory", Metric = "BattleWins", Goal = 1, Rewards = { scrap(500) } },
	{ Id = "WarmedUp", Group = "Starter", DisplayName = "Warmed Up", Metric = "BattleWins", Goal = 3, Rewards = { credits(50) } },

	-- Collection entries = a part line at a rarity (Core's Collection.Discovered).
	{ Id = "Finds5", Group = "Collection", DisplayName = "Parts Drawer", Metric = "Finds", Goal = 5, Rewards = { scrap(500) } },
	{ Id = "Finds10", Group = "Collection", DisplayName = "Scavenger", Metric = "Finds", Goal = 10, Luck = 0.02, Rewards = { unlock("Scavenger") } },
	{ Id = "Finds20", Group = "Collection", DisplayName = "Full Shelves", Metric = "Finds", Goal = 20, Luck = 0.03, Rewards = { credits(150), unlock("ShowcasePlinth") } },
	{ Id = "Finds30", Group = "Collection", DisplayName = "Curator", Metric = "Finds", Goal = 30, Rewards = { cores(5), unlock("Curator") } },
	{ Id = "Finds45", Group = "Collection", DisplayName = "Archivist", Metric = "Finds", Goal = 45, Luck = 0.05, Rewards = { cores(10) } },
	{ Id = "Finds60", Group = "Collection", DisplayName = "Master Collector", Metric = "Finds", Goal = 60, Luck = 0.1, Rewards = { unlock("MasterCollector"), unlock("GoldenWorkbench") } },
	{ Id = "Mutations5", Group = "Collection", DisplayName = "Odd Finishes", Metric = "MutationFinds", Goal = 5, Rewards = { credits(100) } },
	{ Id = "Mutations20", Group = "Collection", DisplayName = "Mutation Hunter", Metric = "MutationFinds", Goal = 20, Rewards = { cores(5), unlock("MutationHunter") } },
	{ Id = "Rare1", Group = "Collection", DisplayName = "Myth Seeker", Metric = "RareFinds", Goal = 1, Rewards = { unlock("MythSeeker") } },
	{ Id = "Rare10", Group = "Collection", DisplayName = "Beyond Legend", Metric = "RareFinds", Goal = 10, Rewards = { cores(15) } },

	{ Id = "Pve10", Group = "Battle", DisplayName = "Street Cleared", Metric = "PveCleared", Goal = 10, Rewards = { credits(100) } },
	{ Id = "Pve20", Group = "Battle", DisplayName = "Elite Cleared", Metric = "PveCleared", Goal = 20, Rewards = { credits(250) } },
	{ Id = "Pve30", Group = "Battle", DisplayName = "Iron Champion", Metric = "PveCleared", Goal = 30, Rewards = { unlock("IronChampion"), unlock("VictoryFlourish") } },
	{ Id = "Pvp10", Group = "Battle", DisplayName = "Contender", Metric = "PvpWins", Goal = 10, Rewards = { credits(150), unlock("Contender") } },
	{ Id = "Pvp100", Group = "Battle", DisplayName = "Ladder Legend", Metric = "PvpWins", Goal = 100, Rewards = { cores(15), unlock("LadderLegend") } },
	{ Id = "Cup1", Group = "Battle", DisplayName = "Cup Winner", Metric = "TournamentWins", Goal = 1, Rewards = { credits(200), unlock("CupWinner") } },
	{ Id = "Cup25", Group = "Battle", DisplayName = "Dynasty", Metric = "TournamentWins", Goal = 25, Rewards = { cores(20), unlock("Dynasty") } },
} :: { any }
