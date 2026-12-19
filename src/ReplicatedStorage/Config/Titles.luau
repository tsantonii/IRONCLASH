--!strict
--[[
	Config.Titles
	Owner: Person 4 (Economy and Progression) for ids and how they are earned. Looks: Person 3.

	Unlockable titles and cosmetics. Ids are stable save-data identifiers: never rename one.
	Saved in Progression.Unlocks = { [id] = true }; the worn title is Progression.Title and is published as
	the player attribute "Title" (its DisplayName) for nameplates.

	  Kind   "Title" (text) | "Cosmetic" (Person 3 decides how it looks: an aura, animation, showcase piece...)
	  Pass   optional Config.Store pass: usable only while that pass is owned, never saved
]]

return {
	RookieBuilder = { Kind = "Title", DisplayName = "Rookie Builder" },
	Scavenger = { Kind = "Title", DisplayName = "Scavenger" },
	Curator = { Kind = "Title", DisplayName = "Curator" },
	MasterCollector = { Kind = "Title", DisplayName = "Master Collector" },
	MutationHunter = { Kind = "Title", DisplayName = "Mutation Hunter" },
	MythSeeker = { Kind = "Title", DisplayName = "Myth Seeker" },
	Contender = { Kind = "Title", DisplayName = "Contender" },
	IronChampion = { Kind = "Title", DisplayName = "Iron Champion" },
	LadderLegend = { Kind = "Title", DisplayName = "Ladder Legend" },
	CupWinner = { Kind = "Title", DisplayName = "Cup Winner" },
	Dynasty = { Kind = "Title", DisplayName = "Dynasty" },
	WeeklyChampion = { Kind = "Title", DisplayName = "Weekly Champion" },
	WeeklyElite = { Kind = "Title", DisplayName = "Weekly Elite" },
	Vip = { Kind = "Title", DisplayName = "VIP", Pass = "VipWorkshop" },
	SeasonRegular = { Kind = "Title", DisplayName = "Season Regular" },

	ShowcasePlinth = { Kind = "Cosmetic", DisplayName = "Showcase Plinth" },
	GoldenWorkbench = { Kind = "Cosmetic", DisplayName = "Golden Workbench" },
	VictoryFlourish = { Kind = "Cosmetic", DisplayName = "Victory Flourish" },
	WeeklyTrophy = { Kind = "Cosmetic", DisplayName = "Weekly Trophy" },
	SeasonBanner = { Kind = "Cosmetic", DisplayName = "Season Banner" },
} :: { [string]: any }
