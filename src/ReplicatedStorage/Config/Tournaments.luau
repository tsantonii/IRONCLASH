--!strict
--[[
	Config.Tournaments
	Owner: Person 4 (Economy and Progression)

	A new registration opens every CycleSeconds on every server, at the same clock times (00:00, 00:05, ...).
	A tournament may run longer than a cycle: the next registration opens anyway, but a player can be in
	only one tournament at a time. Fights are Person 2's battles (Progression.TournamentCombat).

	Money: entry fees are charged when the bracket is drawn, never at sign-up, so cancelling needs no refund.
	Prize pool = fees * FeeShare + SponsorPerEntrant * entrants. A player can win sponsored money at most
	MaxSponsoredPerDay times a day; after that only the fees part is paid.
]]

return {
	Enabled = true,
	CycleSeconds = 300,
	RegistrationSeconds = 120,
	MinEntrants = 2,
	MaxEntrants = 16,

	BestOf = 1, -- 1 or 3 (combat supports both)
	ReadySeconds = 60, -- a fighter who isn't ready (busy, wrong robot) by then loses the match
	MatchTimeoutSeconds = 300, -- a battle that never reports back is decided after this
	RoundGapSeconds = 5,
	MaxDraws = 2, -- replays after a draw; then a coin flip decides

	FeeShare = 0.9, -- the rest leaves the economy
	SponsorPerEntrant = 15,
	MaxSponsoredPerDay = 12,
	-- Share of the pool per place. Both losing semi-finalists get place 3.
	Shares = { [1] = 0.6, [2] = 0.25, [3] = 0.075 },
	-- Extras for champions of tournaments with at least RecordEntrants players (also within the daily limit).
	ChampionCores = 1,
	-- Championships count for titles and leaderboards only with this many players, so two accounts can't farm them.
	RecordEntrants = 4,
	Points = { [1] = 30, [2] = 15, [3] = 8 }, -- weekly board, RecordEntrants or more

	HistorySize = 20,

	--[[
		Types. Rotation is the order they come round in; a Season type is used in its slot only while a
		season with a TournamentId runs, otherwise the slot is Standard.
		Rules (all optional), checked on the server at sign-up and again before every fight:
		  Style             the robot's fighting style
		  MaxPower          highest robot PowerRating
		  MinMutated        parts with a mutation
		  MinRarity + MinRarityCount   parts at that rarity or better
	]]
	Types = {
		Standard = { DisplayName = "Standard Cup", Description = "Any robot. Free entry.", Fee = 0, Rules = {} },
		Heavyweight = { DisplayName = "Heavyweight Cup", Description = "Heavyweight style only.", Fee = 20, Rules = { Style = "Heavyweight" } },
		Mutation = { DisplayName = "Mutation Cup", Description = "At least two mutated parts.", Fee = 20, Rules = { MinMutated = 2 } },
		Restricted = { DisplayName = "Featherweight Cup", Description = "Robots with a power rating of 700 or less. Free entry.", Fee = 0, Rules = { MaxPower = 700 } },
		RareParts = { DisplayName = "Rare Parts Cup", Description = "At least three Epic or better parts.", Fee = 40, Rules = { MinRarity = "Epic", MinRarityCount = 3 } },
		Seasonal = { DisplayName = "Season Cup", Description = "A cup for the running season. Pays Event Tokens too.", Fee = 0, Rules = {}, Season = true, EventTokens = { [1] = 60, [2] = 30, [3] = 15 } },
		Special = { DisplayName = "Special Event Cup", Description = "Started by the team.", Fee = 0, Rules = {} },
	} :: { [string]: any },
	Rotation = { "Standard", "Restricted", "Standard", "Seasonal", "Heavyweight", "Standard", "Mutation", "RareParts" },
}
