--!strict
-- CombatOpponents
-- Owner: Person 2 (Combat). The PvE ladder: six tiers of opponents built from the same five-part model
-- as player robots (a definition, rarity and roll quality per category).
-- Rewards are declared here for Person 4 to pay out; combat never grants currency itself.
-- Visual.Color is a placeholder tint until Person 3 supplies models (Visual.ModelRef).

export type PartSpec = { DefinitionId: string, Rarity: string, Quality: number }
export type Opponent = {
	Id: string,
	Level: number,
	Tier: string,
	DisplayName: string,
	Difficulty: number, -- 1 (easiest) to 10
	Style: string,
	Abilities: { string },
	Mechanics: { string },
	Boss: boolean,
	Parts: { [string]: PartSpec },
	Rewards: { Scrap: number, Credits: number },
	Visual: { Color: Color3, ModelRef: string? },
	Intro: string?,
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
	{ "Alley Cat", "Street", 3, "Technical", { "Counterstrike" }, {}, parts("Mk1", "Uncommon", 0.3, { Neuroptics = { "Mk1", "Rare", 0.4 } }), 45, 1 },
	{ "Scrap Brawler", "Street", 3, "Aggressor", { "Overdrive" }, {}, parts("Mk1", "Uncommon", 0.45), 50, 1 },
	{ "Pipe Wrench", "Street", 4, "Heavyweight", { "TitanPunch" }, {}, parts("Mk1", "Uncommon", 0.55, { Skeleton = { "Mk1", "Rare", 0.5 } }), 55, 1 },
	{ "Neon Viper", "Street", 4, "Berserker", { "AdrenalineSurge" }, {}, parts("Mk1", "Uncommon", 0.65), 60, 2 },
	{ "Block Boss", "Street", 5, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "SecondWind" }, parts("Mk1", "Rare", 0.15), 100, 3 },
	-- Arena Challengers: Rare parts, two abilities.
	{ "Circuit Breaker", "Arena", 5, "Technical", { "EmpBurst", "Counterstrike" }, {}, parts("Mk1", "Rare", 0.45), 80, 3 },
	{ "Firebrand", "Arena", 6, "Aggressor", { "InfernoDrive", "Overdrive" }, {}, parts("Mk1", "Rare", 0.65), 90, 3 },
	{ "Hammerhead", "Arena", 5, "Heavyweight", { "TitanPunch", "ReinforcedGuard" }, {}, parts("Mk1", "Rare", 0.55), 85, 3 },
	{ "Glass Cannon", "Arena", 6, "Berserker", { "CriticalProtocol", "AdrenalineSurge" }, {}, parts("Mk1", "Rare", 0.75, { Shell = { "Mk1", "Uncommon", 0.2 } }), 95, 4 },
	{ "Arena Warden", "Arena", 7, "Defensive", { "ReinforcedGuard", "EmpBurst" }, { "ArmoredPhase" }, parts("Mk1", "Epic", 0.55), 160, 6 },
	-- Elite Machines: Epic parts, Apex lines start appearing.
	{ "Specter", "Elite", 7, "Technical", { "CriticalProtocol", "Counterstrike" }, {}, parts("Mk1", "Epic", 0.5, { Neuroptics = { "Apex", "Epic", 0.4 } }), 130, 6 },
	{ "Static Storm", "Elite", 8, "Aggressor", { "EmpBurst", "Overdrive" }, {}, parts("Mk1", "Epic", 0.7, { Wiring = { "Apex", "Epic", 0.4 } }), 140, 7 },
	{ "Juggernaut", "Elite", 7, "Heavyweight", { "TitanPunch", "Overdrive" }, {}, parts("Mk1", "Epic", 0.6, { Skeleton = { "Apex", "Epic", 0.4 } }), 135, 6 },
	{ "Bloodline", "Elite", 8, "Berserker", { "AdrenalineSurge", "InfernoDrive" }, {}, parts("Apex", "Epic", 0.35), 145, 7 },
	{ "Iron Regent", "Elite", 8, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "SecondWind" }, parts("Apex", "Epic", 0.5), 240, 10 },
	-- Boss Robots: every one has special mechanics and a longer fight.
	{ "Voltage Queen", "Boss", 9, "Technical", { "EmpBurst", "CriticalProtocol" }, { "Overcharged", "SecondWind" }, parts("Apex", "Legendary", 0.6), 320, 13 },
	{ "Foundry Colossus", "Boss", 8, "Heavyweight", { "TitanPunch", "ReinforcedGuard" }, { "ArmoredPhase", "Enrage" }, parts("Apex", "Legendary", 0.3), 300, 12 },
	{ "Inferno Engine", "Boss", 9, "Aggressor", { "InfernoDrive", "Overdrive" }, { "Overcharged", "Enrage" }, parts("Apex", "Legendary", 0.6), 340, 14 },
	{ "The Wall", "Boss", 9, "Defensive", { "ReinforcedGuard", "Counterstrike" }, { "ArmoredPhase", "SecondWind" }, parts("Apex", "Legendary", 0.75), 360, 15 },
	{ "Omega Breaker", "Boss", 10, "Berserker", { "AdrenalineSurge", "TitanPunch" }, { "Enrage", "SecondWind", "Overcharged" }, parts("Apex", "Mythic", 0.4), 500, 25 },
	-- Champion Robots: the best builds in the game.
	{ "Silver Fang", "Champion", 10, "Technical", { "CriticalProtocol", "Counterstrike" }, { "Overcharged" }, parts("Apex", "Mythic", 0.7), 450, 20 },
	{ "Titan Prime", "Champion", 10, "Heavyweight", { "TitanPunch", "Overdrive" }, { "ArmoredPhase" }, parts("Apex", "Mythic", 0.95), 475, 22 },
	{ "Aegis Eternal", "Champion", 10, "Defensive", { "ReinforcedGuard", "EmpBurst" }, { "SecondWind", "ArmoredPhase" }, parts("Apex", "Divine", 0.8), 525, 26 },
	{ "Crimson Fury", "Champion", 10, "Berserker", { "AdrenalineSurge", "InfernoDrive" }, { "Enrage" }, parts("Apex", "Divine", 0.45), 500, 24 },
	{ "The Champion", "Champion", 10, "Aggressor", { "Overdrive", "CriticalProtocol" }, { "Enrage", "SecondWind", "Overcharged" }, parts("Apex", "Celestial", 0.4), 1000, 50 },
}

local tierById = {}
for _, tier in CombatOpponents.Tiers do
	tierById[tier.Id] = tier
end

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
		Mechanics = row[6],
		Boss = row[2] == "Boss" or #row[6] > 0 and level % 5 == 0,
		Parts = row[7],
		Rewards = { Scrap = row[8], Credits = row[9] },
		Visual = { Color = tier.Color },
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
