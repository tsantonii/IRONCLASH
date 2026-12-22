--!strict
-- CombatOpponents
-- Owner: Person 2 (Combat). The PvE ladder: twelve tiers of opponents built from the same five-part model
-- as player robots (a definition, rarity and roll quality per category).
-- Levels are save data (the highest one beaten): add new ones at the end, never in between.
-- What each opponent looks like, how it moves and what it says: Shared.Combat.Characters.
-- Rewards are declared here for Person 4 to pay out; combat never grants currency itself.

export type PartSpec = { DefinitionId: string, Rarity: string, Quality: number }
export type Opponent = {
	Id: string,
	Level: number,
	Tier: string,
	DisplayName: string,
	Difficulty: number, -- 1 (easiest) to 10
	Style: string,
	Abilities: { string }, -- its own signature moves, not tied to its parts like a player's
	Passive: string?, -- CombatConfig.Passives
	Mechanics: { string },
	Boss: boolean,
	Parts: { [string]: PartSpec },
	Rewards: { Scrap: number, Credits: number },
	Visual: { Color: Color3 }, -- its tier's colour
	Character: string, -- Shared.Combat.Characters
}

local CombatOpponents = {}

-- HealthMult (optional): scales the tier's opponents' health, to tune fight length per tier.
CombatOpponents.Tiers = table.freeze({
	{ Id = "Training", DisplayName = "Training Bots", Levels = { 1, 5 }, Color = Color3.fromRGB(140, 160, 170), HealthMult = 0.6 }, -- short first fights
	{ Id = "Street", DisplayName = "Street Fighters", Levels = { 6, 10 }, Color = Color3.fromRGB(200, 120, 60) },
	{ Id = "Arena", DisplayName = "Arena Challengers", Levels = { 11, 15 }, Color = Color3.fromRGB(70, 140, 255) },
	{ Id = "Elite", DisplayName = "Elite Machines", Levels = { 16, 20 }, Color = Color3.fromRGB(170, 80, 255) },
	{ Id = "Boss", DisplayName = "Boss Robots", Levels = { 21, 25 }, Color = Color3.fromRGB(255, 60, 60) },
	{ Id = "Champion", DisplayName = "Champion Robots", Levels = { 26, 30 }, Color = Color3.fromRGB(255, 210, 60) },
	{ Id = "Scrapyard", DisplayName = "Scrapyard Legends", Levels = { 31, 35 }, Color = Color3.fromRGB(214, 120, 62) },
	{ Id = "Carnival", DisplayName = "Midnight Carnival", Levels = { 36, 40 }, Color = Color3.fromRGB(240, 80, 170) },
	{ Id = "Dynasty", DisplayName = "Iron Dynasty", Levels = { 41, 45 }, Color = Color3.fromRGB(60, 200, 130) },
	{ Id = "Kennel", DisplayName = "Beast Kennel", Levels = { 46, 50 }, Color = Color3.fromRGB(170, 200, 70) },
	{ Id = "Space", DisplayName = "Deep Space", Levels = { 51, 55 }, Color = Color3.fromRGB(110, 130, 255) },
	{ Id = "Pantheon", DisplayName = "The Pantheon", Levels = { 56, 60 }, Color = Color3.fromRGB(255, 236, 170) },
})

local ALL = { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" }

-- Builds part specs: every category at the given rarity and quality, using Mk1 or Apex lines,
-- with per-category overrides so each opponent has a recognisable build.
local function parts(line: string, rarity: string, quality: number, overrides: { [string]: { string | number } }?)
	local result = {}
	for _, category in ALL do
		local o = overrides and overrides[category]
		result[category] = {
			DefinitionId = category .. "_" .. ((o and o[1] :: string) or line),
			Rarity = (o and o[2] :: string) or rarity,
			Quality = (o and o[3] :: number) or quality,
		}
	end
	return result
end

local list: { any } = {
	-- Training Bots: Common parts, gentle introductions to each style.
	{ "Practice Dummy", "Training", 1, "Defensive", {}, {}, parts("Mk1", "Common", 0.1, { Systems = { "Mk1", "Common", 0 } }), 20, 0 },
	{ "Sparring Unit", "Training", 1, "Aggressor", {}, {}, parts("Mk1", "Common", 0.25), 25, 0 },
	{ "Rust Jabber", "Training", 2, "Technical", { "Counterstrike" }, {}, parts("Mk1", "Common", 0.35), 30, 0 },
	{ "Bolt Bruiser", "Training", 2, "Heavyweight", { "TitanPunch" }, {}, parts("Mk1", "Common", 0.45), 35, 0 },
	{ "Drill Sergeant", "Training", 3, "Defensive", { "ReinforcedGuard" }, { "ArmoredPhase" }, parts("Mk1", "Common", 0.6), 60, 1 },
	-- Street Fighters: Uncommon parts, mixed builds.
	{ "Alley Cat", "Street", 3, "Technical", { "PhaseShift" }, {}, parts("Mk1", "Uncommon", 0.3, { Neuroptics = { "Mk1", "Rare", 0.4 } }), 45, 1 },
	{ "Scrap Brawler", "Street", 3, "Aggressor", { "Overdrive" }, {}, parts("Mk1", "Uncommon", 0.45), 50, 1 },
	{ "Pipe Wrench", "Street", 4, "Heavyweight", { "TitanPunch" }, {}, parts("Mk1", "Uncommon", 0.55, { Skeleton = { "Mk1", "Rare", 0.5 } }), 55, 1 },
	{ "Neon Viper", "Street", 4, "Berserker", { "AdrenalineSurge" }, {}, parts("Mk1", "Uncommon", 0.65), 60, 2 },
	{ "Block Boss", "Street", 5, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "SecondWind" }, parts("Mk1", "Rare", 0.15), 100, 3 },
	-- Arena Challengers: Rare parts, two abilities.
	{ "Circuit Breaker", "Arena", 5, "Technical", { "EmpBurst", "PhaseShift" }, {}, parts("Mk1", "Rare", 0.45), 80, 3 },
	{ "Firebrand", "Arena", 6, "Aggressor", { "RocketBarrage", "Overdrive" }, {}, parts("Mk1", "Rare", 0.65), 90, 3 },
	{ "Hammerhead", "Arena", 5, "Heavyweight", { "SeismicSlam", "ReinforcedGuard" }, {}, parts("Mk1", "Rare", 0.55), 85, 3 },
	{ "Glass Cannon", "Arena", 6, "Berserker", { "CriticalProtocol", "AdrenalineSurge" }, {}, parts("Mk1", "Rare", 0.75, { Shell = { "Mk1", "Uncommon", 0.2 } }), 95, 4 },
	{ "Arena Warden", "Arena", 7, "Defensive", { "ReinforcedGuard", "EmpBurst" }, { "ArmoredPhase" }, parts("Mk1", "Epic", 0.55), 160, 6 },
	-- Elite Machines: Epic parts, Apex lines start appearing.
	{ "Specter", "Elite", 7, "Technical", { "CriticalProtocol", "Counterstrike" }, {}, parts("Mk1", "Epic", 0.5, { Neuroptics = { "Apex", "Epic", 0.4 } }), 130, 6 },
	{ "Static Storm", "Elite", 8, "Aggressor", { "EmpBurst", "Overdrive" }, {}, parts("Mk1", "Epic", 0.7, { Wiring = { "Apex", "Epic", 0.4 } }), 140, 7 },
	{ "Juggernaut", "Elite", 7, "Heavyweight", { "TitanPunch", "Overdrive" }, {}, parts("Mk1", "Epic", 0.6, { Skeleton = { "Apex", "Epic", 0.4 } }), 135, 6 },
	{ "Bloodline", "Elite", 8, "Berserker", { "AdrenalineSurge", "LifeSiphon" }, {}, parts("Apex", "Epic", 0.35), 145, 7 },
	{ "Iron Regent", "Elite", 8, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "SecondWind" }, parts("Apex", "Epic", 0.5), 240, 10 },
	-- Boss Robots: every one has special mechanics and a longer fight.
	{ "Voltage Queen", "Boss", 9, "Technical", { "EmpBurst", "CriticalProtocol" }, { "Overcharged", "SecondWind" }, parts("Apex", "Legendary", 0.6), 320, 13 },
	{ "Foundry Colossus", "Boss", 8, "Heavyweight", { "TitanPunch", "ReinforcedGuard" }, { "ArmoredPhase", "Enrage" }, parts("Apex", "Legendary", 0.3), 300, 12 },
	{ "Inferno Engine", "Boss", 9, "Aggressor", { "InfernoDrive", "Overdrive" }, { "Overcharged", "Enrage" }, parts("Apex", "Legendary", 0.6), 340, 14 },
	{ "The Wall", "Boss", 9, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "ArmoredPhase", "SecondWind" }, parts("Apex", "Legendary", 0.75), 360, 15 },
	{ "Omega Breaker", "Boss", 10, "Berserker", { "AdrenalineSurge", "TitanPunch" }, { "Enrage", "SecondWind", "Overcharged" }, parts("Apex", "Mythic", 0.4), 500, 25 },
	-- Champion Robots: the best builds in the game.
	{ "Silver Fang", "Champion", 10, "Technical", { "CriticalProtocol", "Counterstrike" }, { "Overcharged" }, parts("Apex", "Mythic", 0.7), 450, 20 },
	{ "Titan Prime", "Champion", 10, "Heavyweight", { "SeismicSlam", "Overdrive" }, { "ArmoredPhase" }, parts("Apex", "Mythic", 0.95), 475, 22 },
	{ "Aegis Eternal", "Champion", 10, "Defensive", { "ReinforcedGuard", "NaniteRepair" }, { "SecondWind", "ArmoredPhase" }, parts("Apex", "Divine", 0.8), 525, 26 },
	{ "Crimson Fury", "Champion", 10, "Berserker", { "AdrenalineSurge", "BerserkProtocol" }, { "Enrage" }, parts("Apex", "Divine", 0.45), 500, 24 },
	{ "The Champion", "Champion", 10, "Aggressor", { "Overdrive", "CriticalProtocol" }, { "Enrage", "SecondWind", "Overcharged" }, parts("Apex", "Divine", 0.5), 1000, 50 },
	-- Scrapyard Legends: Divine parts, and from here on every fifth opponent is a boss.
	{ "Magpie", "Scrapyard", 10, "Swarmer", { "TurboFlurry", "LifeSiphon" }, {}, parts("Apex", "Divine", 0.85), 540, 24 },
	{ "Crankshaft", "Scrapyard", 10, "Heavyweight", { "Springload", "TitanPunch" }, {}, parts("Apex", "Divine", 0.95), 560, 25 },
	{ "Rust Reaper", "Scrapyard", 10, "Counterpuncher", { "Counterstrike", "LifeSiphon" }, {}, parts("Apex", "Celestial", 0.6), 580, 26 },
	{ "Twin Barrel", "Scrapyard", 10, "Outfighter", { "RocketBarrage", "HawkeyeShot" }, {}, parts("Apex", "Celestial", 0.68), 600, 27 },
	{ "Lady Lodestone", "Scrapyard", 10, "Defensive", { "EmpBurst", "ReinforcedGuard" }, { "ArmoredPhase", "Overcharged" }, parts("Apex", "Celestial", 0.55), 1150, 55 },
	-- Midnight Carnival: Celestial parts.
	{ "Tumbler", "Carnival", 10, "Southpaw", { "PhaseShift", "Springload" }, {}, parts("Apex", "Celestial", 0.66), 640, 28 },
	{ "Strongbot", "Carnival", 10, "Bulldozer", { "SeismicSlam", "TitanPunch" }, {}, parts("Apex", "Celestial", 0.72), 660, 29 },
	{ "Marionette", "Carnival", 10, "Swarmer", { "Nightmare", "AdrenalineSurge" }, { "SecondWind" }, parts("Apex", "Celestial", 0.96), 680, 30 },
	{ "Madame Fortune", "Carnival", 10, "Precision", { "HawkeyeShot", "Malfunction" }, { "Overcharged" }, parts("Apex", "Celestial", 0.98), 700, 31 },
	{ "The Ringmaster", "Carnival", 10, "Technical", { "InfernoDrive", "Counterstrike" }, { "SecondWind", "Enrage" }, parts("Apex", "Celestial", 0.9), 1300, 62 },
	-- Iron Dynasty: Ascendant parts.
	{ "Ronin", "Dynasty", 10, "Counterpuncher", { "Counterstrike", "CriticalProtocol" }, {}, parts("Apex", "Ascendant", 0.55), 740, 32 },
	{ "Paper Crane", "Dynasty", 10, "Outfighter", { "TidalCrash", "NaniteRepair" }, { "Overcharged" }, parts("Apex", "Ascendant", 0.62), 760, 33 },
	{ "Stone Monk", "Dynasty", 10, "Defensive", { "SeismicSlam", "NaniteRepair" }, { "ArmoredPhase" }, parts("Apex", "Ascendant", 0.66), 780, 34 },
	{ "Lantern General", "Dynasty", 10, "Precision", { "InfernoDrive", "RoyalDecree" }, { "Enrage" }, parts("Apex", "Ascendant", 0.74), 800, 35 },
	{ "Jade Emperor", "Dynasty", 10, "Grandmaster", { "NaniteRepair", "RoyalDecree" }, { "SecondWind", "Overcharged" }, parts("Apex", "Ascendant", 0.8), 1450, 70 },
	-- Beast Kennel: Secret parts.
	{ "Dire Wolf", "Kennel", 10, "Swarmer", { "BerserkProtocol", "LifeSiphon" }, {}, parts("Apex", "Secret", 0.55), 840, 36 },
	{ "Mantis", "Kennel", 10, "Counterpuncher", { "Counterstrike", "TurboFlurry" }, { "Overcharged" }, parts("Apex", "Secret", 0.62), 860, 37 },
	{ "Kodiak", "Kennel", 10, "Heavyweight", { "SeismicSlam", "ReinforcedGuard" }, { "ArmoredPhase" }, parts("Apex", "Secret", 0.66), 880, 38 },
	{ "Hydra", "Kennel", 10, "Phoenix", { "NaniteRepair", "RocketBarrage" }, { "SecondWind" }, parts("Apex", "Secret", 0.72), 900, 39 },
	{ "Tyrant Rex", "Kennel", 10, "Bulldozer", { "OmegaCrush", "BerserkProtocol" }, { "Enrage", "ArmoredPhase" }, parts("Apex", "Secret", 0.7), 1650, 80 },
	-- Deep Space: the best Secret and the first Primordial parts.
	{ "Moonwalker", "Space", 10, "Outfighter", { "CryoLock", "PhaseShift" }, { "Overcharged" }, parts("Apex", "Secret", 0.9), 950, 41 },
	{ "Pulsar", "Space", 10, "Technical", { "EmpBurst", "Overdrive" }, { "Overcharged" }, parts("Apex", "Primordial", 0.62), 980, 42 },
	{ "Stinger Nine", "Space", 10, "Swarmer", { "LifeSiphon", "CriticalProtocol" }, { "Enrage" }, parts("Apex", "Primordial", 0.66), 1010, 43 },
	{ "Comet", "Space", 10, "Aggressor", { "InfernoDrive", "Overdrive" }, { "Enrage" }, parts("Apex", "Primordial", 0.72), 1040, 44 },
	{ "Black Sun", "Space", 10, "Grandmaster", { "InfernoDrive", "LifeSiphon" }, { "ArmoredPhase", "Enrage" }, parts("Apex", "Primordial", 0.7), 1900, 92 },
	-- The Pantheon: Primordial parts. For robots that have everything.
	{ "Valkyrie", "Pantheon", 10, "Phoenix", { "Counterstrike", "NaniteRepair" }, { "SecondWind" }, parts("Apex", "Primordial", 0.72), 1100, 46 },
	{ "Chronos", "Pantheon", 10, "Precision", { "CryoLock", "HawkeyeShot" }, { "Overcharged", "SecondWind" }, parts("Apex", "Primordial", 0.9), 1150, 48 },
	{ "Prometheus", "Pantheon", 10, "Berserker", { "InfernoDrive", "BerserkProtocol" }, { "Enrage" }, parts("Apex", "Primordial", 0.86), 1200, 50 },
	{ "Oblivion", "Pantheon", 10, "Counterpuncher", { "Nightmare", "EmpBurst" }, { "ArmoredPhase", "Overcharged" }, parts("Apex", "Primordial", 1), 1250, 52 },
	{ "Ironclad Zero", "Pantheon", 10, "Grandmaster", { "OmegaCrush", "NaniteRepair" }, { "ArmoredPhase", "Enrage", "SecondWind", "Overcharged" }, parts("Apex", "Primordial", 1), 3000, 150 },
}

local tierById = {}
for _, tier in CombatOpponents.Tiers do
	tierById[tier.Id] = tier
end

-- What each tier's robots are wired with (CombatConfig.Passives); bosses can have their own.
local PASSIVES = {
	Arena = "SteadyCurrent", Elite = "HotSwap", Boss = "StaticArmor", Champion = "SolarCharge", Scrapyard = "StaticArmor",
	Carnival = "QuickStep", Dynasty = "Permafrost", Kennel = "Bloodcurrent", Space = "ChainLightning", Pantheon = "Regrowth",
	["Voltage Queen"] = "ChainLightning", ["Lady Lodestone"] = "ChainLightning", ["Jade Emperor"] = "Regrowth", ["Black Sun"] = "SolarCharge",
} :: { [string]: string }

CombatOpponents.List = {} :: { Opponent }
for level, row in list do
	local tier = tierById[row[2]]
	local opponent: Opponent = {
		Id = "pve_" .. level,
		Level = level,
		Tier = row[2],
		DisplayName = row[1],
		Difficulty = row[3],
		Style = row[4],
		Abilities = row[5],
		Passive = PASSIVES[row[1]] or PASSIVES[row[2]],
		Mechanics = row[6],
		Boss = row[2] == "Boss" or #row[6] > 0 and level % 5 == 0,
		Parts = row[7],
		Rewards = { Scrap = row[8], Credits = row[9] },
		Visual = { Color = tier.Color },
		Character = (string.gsub(row[1], "%W", "")),
	}
	CombatOpponents.List[level] = opponent
end
CombatOpponents.MaxLevel = #CombatOpponents.List

function CombatOpponents.Get(level: any): Opponent?
	if type(level) ~= "number" or level % 1 ~= 0 then
		return nil
	end
	return CombatOpponents.List[level]
end

return CombatOpponents
