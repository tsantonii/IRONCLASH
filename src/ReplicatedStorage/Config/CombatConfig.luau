--!strict
-- CombatConfig
-- Owner: Person 2 (Combat)
-- Tunable numbers for robot stats and automatic matches.
-- Every value here is a PLACEHOLDER until SHARED_CONTRACTS.md section 8 is approved.
-- Change balance here, never in code.

local CombatConfig = {}

-- Robot slots, in display order. Each robot holds exactly one component per slot.
CombatConfig.Slots = table.freeze({ "Head", "Torso", "Arms", "Legs" })

-- Rarities from lowest to highest.
CombatConfig.Rarities = table.freeze({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" })

-- A component's stats are multiplied by its rarity's multiplier.
CombatConfig.RarityMultiplier = table.freeze({
	Common = 1.0,
	Uncommon = 1.15,
	Rare = 1.35,
	Epic = 1.6,
	Legendary = 2.0,
	Mythic = 2.5,
})

-- The four combat stats.
CombatConfig.StatNames = table.freeze({ "Health", "Power", "Defense", "Speed" })

-- Every robot starts from these values before its components are added.
CombatConfig.BaseStats = table.freeze({
	Health = 100, -- hit points at the start of a match
	Power = 10, -- damage per landed punch, before the target's Defense
	Defense = 0, -- reduces incoming damage (see DefenseHalfPoint)
	Speed = 5, -- attacks per SpeedWindow seconds
})

CombatConfig.Match = table.freeze({
	-- Longest a match can last, in simulated seconds. No knockout by then = decision on remaining health.
	MaxDuration = 60,
	-- Speed means "attacks per this many seconds".
	SpeedWindow = 10,
	-- Attack rate limits, in attacks per second. The floor keeps very slow robots fighting;
	-- the ceiling keeps the event log (and animations) a sensible size.
	MinAttacksPerSecond = 0.1,
	MaxAttacksPerSecond = 4,
	-- Defense that halves incoming damage. Reduction = Defense / (Defense + DefenseHalfPoint),
	-- so Defense never reaches 100% reduction (diminishing returns).
	DefenseHalfPoint = 50,
	-- Each punch's damage varies randomly by up to this fraction, up or down.
	DamageVariance = 0.1,
	-- A landed punch always does at least this much damage.
	MinDamage = 1,
	-- Chance that a punch misses (deals no damage). Faster targets dodge more:
	-- miss chance = MissChance + (target Speed - attacker Speed) * MissChancePerSpeed,
	-- kept between MinMissChance and MaxMissChance.
	MissChance = 0.1,
	MissChancePerSpeed = 0.01,
	MinMissChance = 0.05,
	MaxMissChance = 0.3,
})

-- Robot ownership and naming (RobotService).
CombatConfig.Robots = table.freeze({
	-- Robots a new player can own. Person 4 may raise a player's limit through upgrades.
	StartingMaxRobots = 3,
	-- Robot names: length limits, and one name submission (create or rename) per player per this many
	-- seconds, as Roblox requires for player-written text that others see.
	NameMinLength = 1,
	NameMaxLength = 20,
	NameSubmitCooldown = 60,
	-- Name given if filtering fails, so a robot is never shown with unfiltered text.
	FallbackName = "Robot",
})

-- Starting matches (MatchService).
CombatConfig.Matches = table.freeze({
	-- A player can't start another match until the last one has finished playing back, plus this
	-- many seconds. Stops players skipping the fight to farm rewards faster.
	SecondsBetweenMatches = 3,
	-- Playback speed the busy time assumes. If the UI plays fights at 2x, set this to 2.
	PlaybackSpeed = 1,
})

-- Fighting styles: a robot's chosen style multiplies its final stats.
-- Styles trade one strength for another; none is strictly better.
CombatConfig.DefaultFightingStyle = "Balanced"
CombatConfig.FightingStyles = table.freeze({
	Balanced = table.freeze({ DisplayName = "Balanced", Multipliers = table.freeze({}) }),
	Brawler = table.freeze({ DisplayName = "Brawler", Multipliers = table.freeze({ Power = 1.15, Speed = 0.9 }) }),
	Speedster = table.freeze({ DisplayName = "Speedster", Multipliers = table.freeze({ Speed = 1.2, Power = 0.9 }) }),
	Tank = table.freeze({ DisplayName = "Tank", Multipliers = table.freeze({ Health = 1.1, Defense = 1.25, Speed = 0.85 }) }),
})

-- PvE opponents. Level 1 is the first fight; each level is stronger by the growth rates below.
-- Rewards per level are Person 4's (economy) and are not set here.
CombatConfig.Pve = table.freeze({
	MaxLevel = 50,
	-- Level 1 stats.
	StartStats = table.freeze({ Health = 80, Power = 8, Defense = 0, Speed = 4 }),
	-- Health and Power multiply by these each level; Defense and Speed add these each level.
	HealthGrowth = 1.12,
	PowerGrowth = 1.1,
	DefensePerLevel = 3,
	SpeedPerLevel = 0.6,
	-- Names cycle through this list; repeats get "Mk 2", "Mk 3"...
	Names = table.freeze({
		"Scrap Bot", "Rust Bucket", "Bolt Biter", "Gear Grinder", "Piston Pete",
		"Copper Crusher", "Volt Vandal", "Iron Jaw", "Steel Sentinel", "Titan Core",
	}),
	-- Styles cycle by level so opponents feel different.
	StyleCycle = table.freeze({ "Balanced", "Brawler", "Speedster", "Tank" }),
})

return table.freeze(CombatConfig)
