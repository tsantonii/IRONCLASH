--!strict
-- CombatConfig
-- Owner: Person 2 (Combat). Every combat balance number lives here; code reads it, never hard-codes it.
-- Shared (ReplicatedStorage) so the UI can show styles, abilities and stat explanations.
--
-- A robot is five components, one per category (SHARED_CONTRACTS v0.3 section 3, owned by Person 1).
-- Each component's rolled stats already include its rarity and mutation, so combat never reads rarity
-- directly: two robots of the same rarity can play very differently.

local CombatConfig = {}

-- Must match Config.Components.CategoryStats (Person 1). CombatBootstrap checks this at startup.
CombatConfig.Categories = table.freeze({ "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" })
CombatConfig.CategoryStats = table.freeze({
	Skeleton = table.freeze({ "Durability", "Weight", "Stability" }),
	Systems = table.freeze({ "Power", "Energy" }),
	Neuroptics = table.freeze({ "Accuracy", "Reaction", "CritChance" }),
	Wiring = table.freeze({ "AttackSpeed", "Efficiency", "AbilityRate" }),
	Shell = table.freeze({ "Armor", "Resistance" }),
})

-- Anti-exploit ceiling for any single component stat. Core's ComponentValidator is the real check;
-- this only stops impossible numbers reaching the simulation if something upstream breaks.
CombatConfig.MaxStatValue = 5000

--[[
	How component stats become fight stats. What each category does:
	  Skeleton   Durability -> health. Weight -> health, harder hits, but slower. Stability -> resists stagger.
	  Systems    Power -> punch damage. Energy -> energy pool for abilities.
	  Neuroptics Accuracy -> hit chance. Reaction -> dodging. CritChance -> critical hits.
	  Wiring     AttackSpeed -> punches per second. Efficiency -> energy regen, cheaper abilities.
	             AbilityRate -> shorter ability cooldowns.
	  Shell      Armor -> less punch damage. Resistance -> less ability damage and disruption.
	A common robot fights for about 10 to 16 seconds against an equal opponent.
]]
CombatConfig.Formulas = table.freeze({
	BaseHealth = 60,
	HealthPerDurability = 1.1,
	HealthPerWeight = 0.3,

	BaseDamage = 6,
	DamagePerPower = 1.4,
	DamagePerWeight = 0.04,

	BaseAttackInterval = 1.6, -- seconds between punches before AttackSpeed
	AttackSpeedFactor = 0.045, -- interval = base / (1 + AttackSpeed * factor)
	WeightSlowdownStart = 50, -- Weight above this slows punches
	WeightSlowdownPerPoint = 0.004,
	MinAttackInterval = 0.45,
	MaxAttackInterval = 3,

	ArmorHalfPoint = 60, -- Armor at which punches lose half their damage
	MaxArmorReduction = 0.75,
	ResistanceHalfPoint = 40,
	MaxResistance = 0.75,

	BaseHitChance = 0.82,
	AccuracyPivot = 60, -- Accuracy above this raises hit chance, below lowers it
	HitPerAccuracy = 0.004,
	MinHitChance = 0.45,
	MaxHitChance = 0.97,
	EvasionPerReaction = 0.006,
	MaxEvasion = 0.3,

	BaseCritChance = 0.03,
	CritPerStat = 0.01,
	MaxCritChance = 0.5,
	CritMultiplier = 1.6,

	StartEnergyFraction = 0.3,
	BaseEnergyRegen = 3, -- energy per second
	RegenPerEfficiency = 0.2,
	CostReductionPerEfficiency = 0.01,
	MinCostMultiplier = 0.5,
	CooldownReductionPerAbilityRate = 0.04,
	MinCooldownMultiplier = 0.4,

	BaseStaggerChance = 0.08,
	StaggerHalfPoint = 20, -- Stability at which stagger chance is halved
	StaggerDelay = 0.45, -- seconds a stagger pushes back the target's next punch

	DamageVariance = 0.08, -- each hit is +/- 8%
	MinDamage = 1,
})

-- Fight timing.
CombatConfig.Battle = table.freeze({
	TickRate = 20, -- simulation steps per second (simulation only; nothing runs per frame on the server)
	MaxDuration = table.freeze({ Standard = 30, Boss = 75 }),
	FastSpeed = 2, -- how fast a fight plays with the 2x button on
	IntroSeconds = 3.6, -- the versus screen and the entrances, before the first punch
	OutroSeconds = 6.4, -- after the last punch: the knock-out, then about five seconds of victory cutscene
	KoSeconds = 1.5, -- of the outro, how long the picture stays on the one who went down
	SeriesGapSeconds = 3, -- between games of a best-of-three
	DrawMargin = 0.005, -- health fractions this close at time-out count as equal
	StartDelay = table.freeze({ 0.2, 0.6 }), -- first punch lands after this fraction of an interval
	BossHealthMult = 2.1, -- bosses get this much more health so their fights last 25 to 50 seconds
	BossDamageMult = 0.75,
})

-- The campaign gets steeper: on top of its better parts, every opponent after level EasyLevels has this much
-- more health and damage per level.
CombatConfig.Campaign = table.freeze({ EasyLevels = 3, HealthPerLevel = 0.02, DamagePerLevel = 0.01 })

--[[
	Fighting styles. Each changes how the fight is simulated, not just how it looks.
	Multipliers: 1 = no change. Chances: 0 to 1.
	Styles with a Rarity are unlocked by rolling (Config.StyleRolls); the rest everyone has. Rarer styles are
	rarer, not much stronger: every style beats and loses to others.
]]
CombatConfig.DefaultStyle = "Aggressor"
CombatConfig.Styles = table.freeze({
	Aggressor = table.freeze({
		DisplayName = "Aggressor",
		Description = "Fast, relentless punches and follow-up jabs. Takes more damage in return.",
		IntervalMult = 0.8,
		DamageMult = 0.95,
		IncomingMult = 1.1,
		ComboChance = 0.18, -- after a hit, chance of an extra quick jab
		ComboDamage = 0.5,
	}),
	Heavyweight = table.freeze({
		DisplayName = "Heavyweight",
		Description = "Slow, crushing punches that stagger and knock opponents back.",
		IntervalMult = 1.35,
		DamageMult = 1.5,
		StaggerBonus = 0.2,
		Heavy = true,
	}),
	Technical = table.freeze({
		DisplayName = "Technical",
		Description = "Dodges, precise hits and counters after a dodge.",
		DamageMult = 0.95,
		EvasionBonus = 0.08,
		HitBonus = 0.05,
		CritBonus = 0.05,
		CounterOnDodge = 0.35,
		CounterDamage = 0.7,
	}),
	Defensive = table.freeze({
		DisplayName = "Defensive",
		Description = "Blocks punches, shrugs off damage and counters after a block.",
		DamageMult = 0.92,
		IncomingMult = 0.9,
		BlockChance = 0.2,
		BlockReduction = 0.6,
		CounterOnBlock = 0.2,
		CounterDamage = 0.6,
	}),
	Berserker = table.freeze({
		DisplayName = "Berserker",
		Description = "Gets faster and hits harder as its health drops. Risky but built for comebacks.",
		IncomingMult = 1.1,
		LowHealthDamage = 0.45, -- +45% damage at 0 health, scaling linearly
		LowHealthSpeed = 0.2, -- up to 20% shorter interval
	}),

	Southpaw = table.freeze({
		DisplayName = "Southpaw", Rarity = "Uncommon",
		Description = "Leads from the other side: awkward angles that land more often and follow up.",
		HitBonus = 0.08, EvasionBonus = 0.03, ComboChance = 0.12, ComboDamage = 0.5,
	}),
	Swarmer = table.freeze({
		DisplayName = "Swarmer", Rarity = "Uncommon",
		Description = "Never stops punching. Each hit is light, but they come in flurries.",
		IntervalMult = 0.68, DamageMult = 0.76, IncomingMult = 1.08, ComboChance = 0.28, ComboDamage = 0.5,
	}),
	Outfighter = table.freeze({
		DisplayName = "Outfighter", Rarity = "Rare",
		Description = "Stays on the move. Very hard to hit, and picks its punches.",
		EvasionBonus = 0.14, HitBonus = 0.05, IntervalMult = 1.05,
	}),
	Counterpuncher = table.freeze({
		DisplayName = "Counterpuncher", Rarity = "Rare",
		Description = "Waits for you to swing first, then makes you pay for it.",
		IntervalMult = 1.15, EvasionBonus = 0.05, CounterOnDodge = 0.7, BlockChance = 0.15, BlockReduction = 0.5, CounterOnBlock = 0.6, CounterDamage = 0.9,
	}),
	Bulldozer = table.freeze({
		DisplayName = "Bulldozer", Rarity = "Epic",
		Description = "Walks through punches and throws heavy ones back.",
		IntervalMult = 1.25, DamageMult = 1.25, IncomingMult = 0.9, StaggerBonus = 0.15, Heavy = true,
	}),
	Precision = table.freeze({
		DisplayName = "Precision", Rarity = "Epic",
		Description = "Finds the weak spots: far more critical hits.",
		CritBonus = 0.15, HitBonus = 0.1, DamageMult = 0.95,
	}),
	Phoenix = table.freeze({
		DisplayName = "Phoenix", Rarity = "Legendary",
		Description = "Slips punches early and burns brighter the closer it is to going down.",
		EvasionBonus = 0.04, LowHealthDamage = 0.25, LowHealthSpeed = 0.12,
	}),
	Grandmaster = table.freeze({
		DisplayName = "Grandmaster", Rarity = "Mythic",
		Description = "A bit of everything: flurries, slips, blocks and counters.",
		EvasionBonus = 0.03, HitBonus = 0.04, ComboChance = 0.08, ComboDamage = 0.5,
		BlockChance = 0.08, BlockReduction = 0.5, CounterOnDodge = 0.25, CounterOnBlock = 0.25, CounterDamage = 0.7,
	}),
})
-- How menus list them: the ones everyone has, then common to rare.
CombatConfig.StyleOrder = table.freeze({
	"Aggressor", "Heavyweight", "Technical", "Defensive", "Berserker",
	"Southpaw", "Swarmer", "Outfighter", "Counterpuncher", "Bulldozer", "Precision", "Phoenix", "Grandmaster",
})

--[[
	Abilities. A robot has the ones its parts bring (PartAbilities below): one from its Systems part, one from its
	Neuroptics part. Each is a module in
	ServerScriptService.Combat.Abilities; these are its balance numbers and presentation.
	Theme links to Person 3's world modifier CombatThemeBoost (ability damage multiplier).
	Sound: asset id string or nil (Person 3 to supply); presentation skips nil sounds.
]]
CombatConfig.MaxEquippedAbilities = 2 -- the most a fighter can have
CombatConfig.AbilityInitialDelay = 2.5 -- no ability fires in the first seconds of a fight
CombatConfig.Abilities = table.freeze({
	Overdrive = table.freeze({
		DisplayName = "Overdrive", Theme = "Kinetic", Color = Color3.fromRGB(255, 200, 60),
		Description = "Punches much faster for a few seconds.",
		Cooldown = 12, EnergyCost = 30, Duration = 4, IntervalMult = 0.6,
	}),
	TitanPunch = table.freeze({
		DisplayName = "Titan Punch", Theme = "Kinetic", Color = Color3.fromRGB(255, 120, 40),
		Description = "Replaces the next punch with a huge strike that always staggers.",
		Cooldown = 10, EnergyCost = 35, DamageMult = 2.5, HitBonus = 0.1,
	}),
	EmpBurst = table.freeze({
		DisplayName = "EMP Burst", Theme = "Electric", Color = Color3.fromRGB(90, 180, 255),
		Description = "Shuts down the opponent's abilities and drains their energy.",
		Cooldown = 15, EnergyCost = 30, DisableSeconds = 4, EnergyDrain = 30,
	}),
	ReinforcedGuard = table.freeze({
		DisplayName = "Reinforced Guard", Theme = "Kinetic", Color = Color3.fromRGB(160, 200, 220),
		Description = "Takes half damage for a few seconds when hurt.",
		Cooldown = 14, EnergyCost = 25, Duration = 4, IncomingMult = 0.5, HealthBelow = 0.75,
	}),
	AdrenalineSurge = table.freeze({
		DisplayName = "Adrenaline Surge", Theme = "Bio", Color = Color3.fromRGB(255, 70, 90),
		Description = "Once per fight at low health: repairs a little and fights harder.",
		Cooldown = 0, EnergyCost = 20, HealthBelow = 0.4, Duration = 6,
		DamageMult = 1.3, IntervalMult = 0.8, HealFraction = 0.08,
	}),
	Counterstrike = table.freeze({
		DisplayName = "Counterstrike", Theme = "Kinetic", Color = Color3.fromRGB(240, 240, 240),
		Description = "Hits back straight after a dodge or block.",
		Cooldown = 4, EnergyCost = 10, DamageMult = 1.2,
	}),
	InfernoDrive = table.freeze({
		DisplayName = "Inferno Drive", Theme = "Fire", Color = Color3.fromRGB(255, 90, 20),
		Description = "Burns stored energy into a fiery strike that keeps burning.",
		Cooldown = 14, EnergyCost = 40, BaseMult = 1.0, MultPerEnergy = 0.03,
		BurnSeconds = 3, BurnFraction = 0.3,
	}),
	CriticalProtocol = table.freeze({
		DisplayName = "Critical Protocol", Theme = "Electric", Color = Color3.fromRGB(180, 120, 255),
		Description = "Raises critical chance and critical damage for a few seconds.",
		Cooldown = 14, EnergyCost = 30, Duration = 5, CritAdd = 0.3, CritMultAdd = 0.4,
	}),
	NaniteRepair = table.freeze({
		DisplayName = "Nanite Repair", Theme = "Bio", Color = Color3.fromRGB(90, 255, 150),
		Description = "Tiny machines patch up part of the damage when hurt.",
		Cooldown = 18, EnergyCost = 35, HealthBelow = 0.6, HealFraction = 0.13,
	}),
	LifeSiphon = table.freeze({
		DisplayName = "Life Siphon", Theme = "Bio", Color = Color3.fromRGB(200, 60, 140),
		Description = "A draining strike: part of the damage comes back as health.",
		Cooldown = 12, EnergyCost = 30, HealthBelow = 0.85, DamageMult = 1.4, HealShare = 0.6,
	}),
	RocketBarrage = table.freeze({
		DisplayName = "Rocket Barrage", Theme = "Fire", Color = Color3.fromRGB(255, 170, 70),
		Description = "A volley that can't be dodged, then more rockets for two seconds.",
		Cooldown = 13, EnergyCost = 35, DamageMult = 1.1, BurnSeconds = 2, BurnFraction = 0.6,
	}),
	PhaseShift = table.freeze({
		DisplayName = "Phase Shift", Theme = "Electric", Color = Color3.fromRGB(120, 235, 255),
		Description = "Flickers in and out: much harder to hit for a few seconds.",
		Cooldown = 14, EnergyCost = 25, Duration = 3.5, EvasionAdd = 0.3,
	}),
	SeismicSlam = table.freeze({
		DisplayName = "Seismic Slam", Theme = "Kinetic", Color = Color3.fromRGB(205, 150, 90),
		Description = "Shakes the ring: can't be blocked, always staggers and drains some energy.",
		Cooldown = 13, EnergyCost = 35, DamageMult = 1.5, EnergyDrain = 15,
	}),
	BerserkProtocol = table.freeze({
		DisplayName = "Berserk Protocol", Theme = "Bio", Color = Color3.fromRGB(255, 50, 40),
		Description = "Safety off: hits much harder, but takes more damage too.",
		Cooldown = 15, EnergyCost = 30, Duration = 5, DamageMult = 1.4, IncomingMult = 1.15,
	}),
	-- From here on: one for every other Systems and Neuroptics part. DebuffSeconds = how long it lasts on the opponent.
	TurboFlurry = table.freeze({
		DisplayName = "Turbo Flurry", Theme = "Kinetic", Color = Color3.fromRGB(150, 255, 90),
		Description = "A blur of light punches, one after another.",
		Cooldown = 12, EnergyCost = 30, Duration = 2.2, IntervalMult = 0.36, DamageMult = 0.75,
	}),
	OmegaCrush = table.freeze({
		DisplayName = "Omega Crush", Theme = "Kinetic", Color = Color3.fromRGB(255, 80, 120),
		Description = "A heavy strike that cracks armor: the opponent takes more damage for a while.",
		Cooldown = 14, EnergyCost = 35, DamageMult = 1.4, DebuffSeconds = 5, EnemyIncomingMult = 1.2,
	}),
	CryoLock = table.freeze({
		DisplayName = "Cryo Lock", Theme = "Frost", Color = Color3.fromRGB(150, 225, 255),
		Description = "A freezing strike: the opponent punches much slower for a few seconds.",
		Cooldown = 14, EnergyCost = 35, DamageMult = 1.0, DebuffSeconds = 5, EnemyIntervalMult = 1.45,
	}),
	TidalCrash = table.freeze({
		DisplayName = "Tidal Crash", Theme = "Water", Color = Color3.fromRGB(60, 150, 255),
		Description = "A wave that can't be blocked and washes away the opponent's next punch.",
		Cooldown = 12, EnergyCost = 30, DamageMult = 1.3, DelaySeconds = 0.9,
	}),
	Springload = table.freeze({
		DisplayName = "Springload", Theme = "Kinetic", Color = Color3.fromRGB(230, 190, 90),
		Description = "Winds up tighter every time: each use hits harder than the last.",
		Cooldown = 9, EnergyCost = 28, DamageMult = 1.1, MultPerTurn = 0.45, MaxTurns = 4,
	}),
	HawkeyeShot = table.freeze({
		DisplayName = "Hawkeye Shot", Theme = "Kinetic", Color = Color3.fromRGB(255, 235, 110),
		Description = "Perfect aim: can't miss, can't be blocked, always a critical hit.",
		Cooldown = 11, EnergyCost = 32, DamageMult = 1.05,
	}),
	RoyalDecree = table.freeze({
		DisplayName = "Royal Decree", Theme = "Electric", Color = Color3.fromRGB(255, 205, 80),
		Description = "The opponent holds back: their punches do less damage for a while.",
		Cooldown = 14, EnergyCost = 30, DebuffSeconds = 5, EnemyDamageMult = 0.65,
	}),
	Nightmare = table.freeze({
		DisplayName = "Nightmare", Theme = "Bio", Color = Color3.fromRGB(190, 110, 255),
		Description = "The opponent sees ghosts: they miss more often and recharge slowly.",
		Cooldown = 15, EnergyCost = 30, DebuffSeconds = 5, EnemyHitAdd = -0.25, EnemyRegenMult = 0.4,
	}),
	Malfunction = table.freeze({
		DisplayName = "Malfunction", Theme = "Fire", Color = Color3.fromRGB(255, 150, 60),
		Description = "Repairs itself, breathes fire or speeds up. Nobody knows which.",
		Cooldown = 12, EnergyCost = 30, HealFraction = 0.12, DamageMult = 1.9, HasteSeconds = 4.5, IntervalMult = 0.55,
	}),
})

-- Passives: always on, no energy, no cooldown. Logic in ServerScriptService.Combat.Passives.
CombatConfig.Passives = table.freeze({
	SteadyCurrent = table.freeze({
		DisplayName = "Steady Current", Color = Color3.fromRGB(255, 225, 120),
		Description = "Energy comes back 25% faster.", RegenMult = 1.25,
	}),
	HotSwap = table.freeze({
		DisplayName = "Hot Swap", Color = Color3.fromRGB(255, 140, 70),
		Description = "Punches 18% faster for 3 seconds after every ability.", Seconds = 3, IntervalMult = 0.82,
	}),
	QuickStep = table.freeze({
		DisplayName = "Quick Step", Color = Color3.fromRGB(150, 255, 90),
		Description = "Dodges 4% more punches.", EvasionAdd = 0.04,
	}),
	StaticArmor = table.freeze({
		DisplayName = "Static Armor", Color = Color3.fromRGB(110, 190, 255),
		Description = "Anyone who hits this robot gets 8% of the damage back.", ReturnShare = 0.08,
	}),
	Bloodcurrent = table.freeze({
		DisplayName = "Bloodcurrent", Color = Color3.fromRGB(230, 60, 90),
		Description = "Repairs itself for 7% of the damage it deals.", HealShare = 0.07,
	}),
	SolarCharge = table.freeze({
		DisplayName = "Solar Charge", Color = Color3.fromRGB(255, 190, 60),
		Description = "Hits 16% harder once it is below half health.", HealthBelow = 0.5, DamageMult = 1.16,
	}),
	ChainLightning = table.freeze({
		DisplayName = "Chain Lightning", Color = Color3.fromRGB(170, 130, 255),
		Description = "Every fourth punch that lands sends out an extra jolt.", EveryHits = 4, DamageMult = 0.45,
	}),
	Permafrost = table.freeze({
		DisplayName = "Permafrost", Color = Color3.fromRGB(150, 225, 255),
		Description = "The opponent punches 7% slower for the whole fight.", EnemyIntervalMult = 1.07,
	}),
	Regrowth = table.freeze({
		DisplayName = "Regrowth", Color = Color3.fromRGB(110, 230, 110),
		Description = "Slowly repairs itself all fight long.", HealPerSecond = 0.005,
	}),
})

--[[
	Which part brings which: the ONLY way a robot gets abilities. Every Systems and Neuroptics part has its own
	ability and every Wiring part its own passive, so a robot has up to two abilities and one passive. Skeletons
	and shells have none. A new part in Config.Components needs a line here (Combat_Abilities_Test checks).
]]
CombatConfig.PartAbilities = table.freeze({
	Systems_Mk1 = "TitanPunch", Systems_Apex = "Overdrive", Systems_Vector = "TurboFlurry", Systems_Bastion = "SeismicSlam",
	Systems_Obsidian = "BerserkProtocol", Systems_Solar = "RocketBarrage", Systems_Inferno = "InfernoDrive", Systems_Omega = "OmegaCrush",
	Systems_Winter = "CryoLock", Systems_Tide = "TidalCrash", Systems_WindUp = "Springload", Systems_Spark = "LifeSiphon",
	Neuroptics_Mk1 = "Counterstrike", Neuroptics_Apex = "CriticalProtocol", Neuroptics_Vector = "HawkeyeShot", Neuroptics_Bastion = "ReinforcedGuard",
	Neuroptics_Obsidian = "PhaseShift", Neuroptics_Solar = "NaniteRepair", Neuroptics_Regent = "RoyalDecree", Neuroptics_Champion = "AdrenalineSurge",
	Neuroptics_Winter = "EmpBurst", Neuroptics_Hallow = "Nightmare", Neuroptics_Toaster = "Malfunction",
	Wiring_Mk1 = "SteadyCurrent", Wiring_Apex = "HotSwap", Wiring_Vector = "QuickStep", Wiring_Bastion = "StaticArmor",
	Wiring_Obsidian = "Bloodcurrent", Wiring_Solar = "SolarCharge", Wiring_VoltageQueen = "ChainLightning", Wiring_Winter = "Permafrost",
	Wiring_Ivy = "Regrowth",
} :: { [string]: string })

-- The abilities (Systems, then Neuroptics) and the passive (Wiring) of a robot's parts: { [Category]: { DefinitionId } }.
function CombatConfig.AbilitiesOf(parts: any): ({ string }, string?)
	local list = {}
	for _, category in { "Systems", "Neuroptics" } do
		local part = parts[category]
		local id = part and CombatConfig.PartAbilities[part.DefinitionId]
		if id and CombatConfig.Abilities[id] then
			table.insert(list, id)
		end
	end
	local wiring = parts.Wiring
	return list, if wiring then CombatConfig.PartAbilities[wiring.DefinitionId] else nil
end

-- Optional sound asset ids per ability, filled in by Person 3. Missing = no sound.
CombatConfig.AbilitySounds = table.freeze({
	Overdrive = "Overdrive", ReinforcedGuard = "ReinforcedGuard", AdrenalineSurge = "AdrenalineSurge", CriticalProtocol = "CriticalProtocol",
	EmpBurst = "EmpBurst", TitanPunch = "TitanCharge", InfernoDrive = "InfernoDrive", Counterstrike = "AbilityGeneric",
	NaniteRepair = "SecondWind", LifeSiphon = "AdrenalineSurge", RocketBarrage = "InfernoDrive", PhaseShift = "Overdrive",
	SeismicSlam = "TitanCharge", BerserkProtocol = "Enrage",
	TurboFlurry = "Overdrive", OmegaCrush = "TitanCharge", CryoLock = "EmpBurst", TidalCrash = "InfernoDrive", Springload = "TitanCharge",
	HawkeyeShot = "CriticalProtocol", RoyalDecree = "ReinforcedGuard", Nightmare = "EmpBurst", Malfunction = "AbilityGeneric",
} :: { [string]: string })

-- Special mechanics opponents can have (bosses mostly). Logic in ServerScriptService.Combat.Mechanics.
CombatConfig.Mechanics = table.freeze({
	ArmoredPhase = table.freeze({ DisplayName = "Armored Phase", Description = "Takes half damage until below 75% health.", HealthAbove = 0.75, IncomingMult = 0.5 }),
	Enrage = table.freeze({ DisplayName = "Enrage", Description = "After 20 seconds, hits harder and faster.", After = 20, DamageMult = 1.4, IntervalMult = 0.8 }),
	SecondWind = table.freeze({ DisplayName = "Second Wind", Description = "Once, at 30% health, repairs 25%.", HealthBelow = 0.3, HealFraction = 0.25 }),
	Overcharged = table.freeze({ DisplayName = "Overcharged", Description = "Starts with full energy and recharges faster.", RegenMult = 1.5 }),
})

-- Robot names (player-written text that others see).
CombatConfig.Robots = table.freeze({
	NameMinLength = 1,
	NameMaxLength = 20,
	NameSubmitCooldown = 60, -- one name per player per minute, as Roblox requires
	DefaultName = "Robot",
})

-- PvP matchmaking.
CombatConfig.Pvp = table.freeze({
	StartRating = 1000, -- only fills the old rating field in saves; there is no ranked mode any more
	-- Matchmaking: the allowed gap in Power widens the longer someone waits (per second waited).
	PowerRatio = 1.3, PowerRatioGrowth = 0.02, MaxPowerRatio = 2.0,
	-- Beginner protection: a player who has cleared fewer PvE levels than this, or played fewer
	-- PvP games, never faces a robot more than BeginnerMaxPowerRatio times stronger.
	BeginnerPveLevel = 5, BeginnerGames = 5, BeginnerMaxPowerRatio = 1.25,
	-- Evened-out fights (tournaments, the Fair Fight challenge): health and damage are scaled so power ratings
	-- converge toward NormalizeTarget. Strength 0 = no change, 1 = everyone equal. Build choices and style still matter.
	NormalizeTarget = 400, NormalizeStrength = 0.7,
	ChallengeSeconds = 30, -- a challenge expires after this
	MaxSpectators = 30,
	-- Saved robots: if nobody suitable is queued after SavedRobotWaitSeconds, the player fights a saved
	-- copy of another player's robot (same fairness rules).
	SavedRobotWaitSeconds = 15,
	SavedRobotRetrySeconds = 20, -- if no copy fits, look again after this
	SavedRobotSaveEverySeconds = 60, -- a player's copy is updated at most this often
	SavedRobotDays = 7, -- copies expire after this
	ChallengeLengths = table.freeze({ 1, 3, 5 }), -- best of
})

--[[
	Rules a challenge can be fought with (menus list them in this order). Every rule changes both robots the same way:
	  Normalize  stats are evened out        HealthMult, RegenMult (energy), CooldownMult, CritAdd (0..1)
	  NoAbilities no abilities or passives   Swap  each player fights with the other one's robot
	  MaxDuration seconds before the judges decide
]]
CombatConfig.ChallengeRuleOrder = table.freeze({ "Classic", "FairFight", "SuddenDeath", "Marathon", "PowerSurge", "FistsOnly", "CritChaos", "RobotSwap" })
CombatConfig.ChallengeRules = table.freeze({
	Classic = table.freeze({ DisplayName = "Classic", Icon = "🥊", Color = Color3.fromRGB(60, 150, 255), Description = "Your robots exactly as you built them." }),
	FairFight = table.freeze({ DisplayName = "Fair Fight", Icon = "⚖️", Color = Color3.fromRGB(120, 230, 160), Description = "Stats are evened out. Style and abilities decide it.", Normalize = true }),
	SuddenDeath = table.freeze({ DisplayName = "Sudden Death", Icon = "💥", Color = Color3.fromRGB(255, 80, 80), Description = "Very little health. One good hit can end it.", HealthMult = 0.35 }),
	Marathon = table.freeze({ DisplayName = "Marathon", Icon = "🛡️", Color = Color3.fromRGB(170, 140, 255), Description = "Double health and twice the time. Built to last.", HealthMult = 2, MaxDuration = 60 }),
	PowerSurge = table.freeze({ DisplayName = "Power Surge", Icon = "⚡", Color = Color3.fromRGB(255, 215, 70), Description = "Energy floods in and abilities come back in half the time.", RegenMult = 3, CooldownMult = 0.5 }),
	FistsOnly = table.freeze({ DisplayName = "Fists Only", Icon = "👊", Color = Color3.fromRGB(255, 160, 80), Description = "No abilities, no passives. Just punches.", NoAbilities = true }),
	CritChaos = table.freeze({ DisplayName = "Crit Chaos", Icon = "🎯", Color = Color3.fromRGB(255, 110, 200), Description = "Critical hits everywhere.", CritAdd = 0.4 }),
	RobotSwap = table.freeze({ DisplayName = "Robot Swap", Icon = "🔄", Color = Color3.fromRGB(90, 230, 240), Description = "You fight with their robot. They fight with yours.", Swap = true }),
} :: { [string]: any })

--[[
	The timing circles a fighter clicks during their own fight. A circle's ring closes on it; clicking when they meet
	helps that player's robot. The server checks each hit and works out the rest of the fight again.
	Times are fight seconds; First and Every: when a circle is due (a game's clock starts again each game).
]]
CombatConfig.Circles = table.freeze({
	Kinds = table.freeze({
		Speed = table.freeze({ First = 2, Every = 2, Text = "2x", Color = Color3.fromRGB(70, 200, 255), SpeedMult = 2, Seconds = 1 }), -- punches come twice as fast
		Stamina = table.freeze({ First = 3, Every = 4, Text = "+20", Color = Color3.fromRGB(120, 255, 110), Energy = 20 }),
	} :: { [string]: any }),
	Approach = 0.95, -- real seconds a ring takes to close
	Window = 0.26, -- real seconds before or after the due time that still count
	Early = 0.8, Late = 6, -- what the server accepts, in fight seconds: the picture can run behind it (slow motion, lag)
	Lead = 0.7, -- the boost starts this much later, so no punch that is already on its way changes
	FeedSeconds = 3, -- screens around the map hear about changed fights at most this often
})

-- The tutorial fight (Person 3's tutorial starts it): short, easy and always won. Works with an
-- unfinished robot; empty slots borrow level 1's parts. No progress, rating or rewards.
CombatConfig.Tutorial = table.freeze({
	TargetSeconds = 20, -- the fight's length is tuned toward this
	MinSeconds = 12, MaxSeconds = 28, -- a fight outside this is simulated again
	DummyName = "Training Dummy",
	DummyDamageMult = 0.3, -- the dummy hits back softly, so the fight still looks like a fight
})

-- Rings (Person 3 places them): a Model tagged "CombatRing" with a number attribute RingId, holding
-- the ArenaMarker parts. Each battle gets a free ring and plays there; walking within WatchRadius of a
-- ring with a live battle spectates it (optional WatchRadius attribute on the ring overrides this).
-- With no tagged rings, battles play at the nearest arena markers as before.
CombatConfig.Rings = table.freeze({
	Tag = "CombatRing",
	WatchRadius = 35, -- studs from the ring's centre
	CheckSeconds = 0.5, -- how often the client checks which ring it is near
})

-- Client presentation (pure visuals; never affects results). Person 3 may restyle any of this.
CombatConfig.Presentation = table.freeze({
	RigScale = 1.5, -- robot rig is ~5.5 studs tall at scale 1
	StrideSpeed = 3.4, -- studs per second at which a robot's legs walk at full stride
	FightGap = 5.6, -- studs between the two fighters' centres, before scale
	TakeCamera = true, -- fight camera for players in the battle and spectators
	CameraDistance = 21,
	CameraHeight = 6,
	FieldOfView = 54,
	AutoNextSeconds = 5, -- how long the victory card counts down before the next fight (when the player turned that on)
	CameraMargin = 1.5, -- the camera stops this far in front of ropes, walls and stands
	CameraMinDistance = 6, -- but never closer to the fighters than this
	SlowMoSpeed = 0.3, -- playback speed during KO and big-hit slow motion
	SlowMoSeconds = 0.7,
	MaxShake = 1.2, -- studs
	DamageNumbers = true,
	Colors = table.freeze({
		A = Color3.fromRGB(235, 70, 60), -- red corner
		B = Color3.fromRGB(60, 140, 255), -- blue corner
		Crit = Color3.fromRGB(255, 210, 60),
		Block = Color3.fromRGB(120, 200, 255),
		Burn = Color3.fromRGB(255, 120, 30),
		Metal = Color3.fromRGB(120, 125, 135),
		DarkMetal = Color3.fromRGB(62, 66, 74),
	}),
	-- Used when Config.Rarities (Core) has no Color for a rarity.
	RarityColors = table.freeze({
		Common = Color3.fromRGB(190, 190, 190), Uncommon = Color3.fromRGB(90, 200, 90), Rare = Color3.fromRGB(70, 140, 255),
		Epic = Color3.fromRGB(170, 80, 255), Legendary = Color3.fromRGB(255, 170, 40), Mythic = Color3.fromRGB(255, 60, 90),
		Divine = Color3.fromRGB(255, 240, 150), Celestial = Color3.fromRGB(120, 230, 255), Secret = Color3.fromRGB(30, 30, 30),
		Exotic = Color3.fromRGB(190, 255, 60), Ascendant = Color3.fromRGB(255, 190, 240), Primordial = Color3.fromRGB(60, 255, 140),
		Relic = Color3.fromRGB(255, 120, 50), Seasonal = Color3.fromRGB(90, 255, 225),
		Exclusive = Color3.fromRGB(255, 90, 200),
	}),
	-- Mechanic banners.
	MechanicText = table.freeze({
		ArmoredPhase = { Started = "ARMORED", Ended = "ARMOR BROKEN" },
		Enrage = { Started = "ENRAGED!" },
		SecondWind = { Started = "SECOND WIND!" },
		Overcharged = { Started = "OVERCHARGED" },
	}),
	-- Names in Config/Sounds (or sound ids). Punches pick theirs in CombatPresenter.HitSound.
	Sounds = table.freeze({
		Crit = "Crit", Block = "Block", Dodge = "Dodge", KO = "KO", Bell = "Bell", RoundEnd = "RoundEnd", Victory = "Victory", Defeat = "Defeat",
		Burn = "Burn", Stagger = "Stagger", Step = "Step",
	} :: { [string]: string }),
	CrowdSounds = table.freeze({ Cheer = "CrowdCheer", Roar = "CrowdRoar", Ooh = "CrowdOoh", Gasp = "CrowdGasp" }),
	MechanicSounds = table.freeze({
		ArmoredPhase = { Started = "ArmorUp", Ended = "ArmorBreak" }, Enrage = { Started = "Enrage" }, SecondWind = { Started = "SecondWind" }, Overcharged = { Started = "Overcharged" },
	}),
	RopeFade = 0.72, -- how see-through a ring's ropes get while its fight is on screen (0..1)
})

return table.freeze(CombatConfig)
