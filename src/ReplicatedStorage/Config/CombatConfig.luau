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
})

return table.freeze(CombatConfig)
