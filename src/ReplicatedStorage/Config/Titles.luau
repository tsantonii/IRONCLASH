--!strict
--[[
	Config.Titles
	Owner: Person 4 (Economy and Progression) for ids and how they are earned. Looks: Person 3.

	Titles and cosmetics. Ids are stable save-data identifiers: never rename one.
	Saved in Progression.Unlocks = { [id] = true }; the worn title is Progression.Title and is published as
	the player attribute "Title" (its DisplayName) for nameplates.

	  Kind   "Title" (text) | "Cosmetic" (Person 3 decides how it looks: an aura, animation, showcase piece...)
	  Pass   optional Config.Store pass: usable only while that pass is owned, never saved
	  Rarity optional Config.Rarities id: its colour on nameplates and lists (none = plain)

	Most titles are RETIRED: the milestones, season goals, weekly prizes and Achievement Book that gave them are
	gone. They stay here so that players who own one keep wearing it. Still to be had: Vip (game pass) and
	SeasonBanner (season shop).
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

	-- Retired: from the old Achievement Book.
	PunchingBag = { Kind = "Title", DisplayName = "Professional Punching Bag" },
	RustBucket = { Kind = "Title", DisplayName = "Certified Rust Bucket" },
	Tourist = { Kind = "Title", DisplayName = "Professional Tourist" },
	FistOfFury = { Kind = "Title", DisplayName = "Mr. Fist of Fury", Rarity = "Rare" },
	BlinkOfDoom = { Kind = "Title", DisplayName = "Blink of Doom", Rarity = "Rare" },
	DuctTape = { Kind = "Title", DisplayName = "Held Together by Tape", Rarity = "Rare" },
	Untouchable = { Kind = "Title", DisplayName = "Can't Touch This", Rarity = "Rare" },
	WeldWizard = { Kind = "Title", DisplayName = "Weld Wizard", Rarity = "Rare" },
	Salesbot = { Kind = "Title", DisplayName = "Salesbot of the Month", Rarity = "Rare" },
	SirDabsALot = { Kind = "Title", DisplayName = "Sir Dabs-a-Lot", Rarity = "Rare" },
	PartyStarter = { Kind = "Title", DisplayName = "Party Starter", Rarity = "Rare" },
	LegDay = { Kind = "Title", DisplayName = "Never Skips Leg Day", Rarity = "Rare" },
	StormChaser = { Kind = "Title", DisplayName = "Storm Chaser", Rarity = "Rare" },
	Diplomat = { Kind = "Title", DisplayName = "Accidental Diplomat", Rarity = "Rare" },
	FactoryFresh = { Kind = "Title", DisplayName = "Not a Scratch", Rarity = "Epic" },
	Calculator = { Kind = "Title", DisplayName = "Professor Knockout", Rarity = "Epic" },
	BossOfBosses = { Kind = "Title", DisplayName = "Boss of Bosses", Rarity = "Epic" },
	JustOneMore = { Kind = "Title", DisplayName = "Just One More", Rarity = "Epic" },
	BlackBelt = { Kind = "Title", DisplayName = "Black Belt in Everything", Rarity = "Epic" },
	ManyNames = { Kind = "Title", DisplayName = "Goes by Many Names", Rarity = "Epic" },
	MainCharacter = { Kind = "Title", DisplayName = "Main Character", Rarity = "Epic" },
	GhostBoxer = { Kind = "Title", DisplayName = "Boxer of Ghosts", Rarity = "Epic" },
	Unstoppable = { Kind = "Title", DisplayName = "Somebody Stop Me", Rarity = "Legendary" },
	MadMechanic = { Kind = "Title", DisplayName = "Mad Mechanic", Rarity = "Legendary" },
	DanceCommander = { Kind = "Title", DisplayName = "Supreme Dance Commander", Rarity = "Legendary" },
	Mayor = { Kind = "Title", DisplayName = "Mayor of Ironclash", Rarity = "Legendary" },
	ThousandBells = { Kind = "Title", DisplayName = "Ringer of a Thousand Bells", Rarity = "Mythic" },
	BoltKeeper = { Kind = "Title", DisplayName = "Keeper of Every Bolt", Rarity = "Celestial" },
	WholeShow = { Kind = "Title", DisplayName = "The Whole Show", Rarity = "Exotic" },
	LivingLegend = { Kind = "Title", DisplayName = "Living Legend", Rarity = "Divine" },

	ShowcasePlinth = { Kind = "Cosmetic", DisplayName = "Showcase Plinth" },
	GoldenWorkbench = { Kind = "Cosmetic", DisplayName = "Golden Workbench" },
	VictoryFlourish = { Kind = "Cosmetic", DisplayName = "Victory Flourish" },
	WeeklyTrophy = { Kind = "Cosmetic", DisplayName = "Weekly Trophy" },
	SeasonBanner = { Kind = "Cosmetic", DisplayName = "Season Banner" },
} :: { [string]: any }
