--!strict
--[[
	Characters
	Owner: Person 2 (Combat). Client-side looks only: nothing here changes a fight.

	Who each campaign opponent is: what it wears (Shared.Combat.RobotGear), its colours, how it stands, walks,
	punches, wins and falls (animations from the Blender rig), its size and what it says. No two are the same.

	A robot whose Visual has Character = id gets all of this from RobotRig, wherever it is shown: the ring, the
	big screens, the spectator camera and the campaign menu.

	  Characters.Get(id) -> Character?
	  Characters.idOf(displayName) -> id           "Rust Jabber" -> "RustJabber"
	  Characters.visual(opponent) -> Visual        what an opponent of Config.CombatOpponents looks like
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Components = require(ReplicatedStorage.Config.Components) :: any
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any

export type Character = {
	Id: string,
	Gear: { string },
	Moves: { [string]: string }, -- animation -> the one this robot uses instead
	Accent: Color3,
	Second: Color3,
	Glow: Color3,
	Paint: Color3?, -- its armour's colour, over its parts' own
	Scale: number,
	Float: boolean, -- never touches the ground
	Line: string, -- what it says before the fight
	Look: { string }?, -- part definitions, in CombatConfig.Categories order (later opponents)
	Finish: string?, -- variant of all its parts
	Mutation: string?,
}

local Characters = {}

local rgb = Color3.fromRGB
local list: { [string]: Character } = {}

-- gear, moves ("Idle=Brawler Heavy=Kick"), { accent, second, glow, paint }, line, more
local function add(id: string, gear: string, moves: string, colors: { Color3 }, line: string, more: any?)
	local swaps = {}
	for base, suffix in string.gmatch(moves, "(%a+)=(%a+)") do
		swaps[base] = base .. suffix
	end
	local m = more or {}
	list[id] = {
		Id = id,
		Gear = string.split(gear, " "),
		Moves = swaps,
		Accent = colors[1],
		Second = colors[2],
		Glow = colors[3],
		Paint = colors[4],
		Scale = m.Scale or 1,
		Float = swaps.Idle == "IdleFloat",
		Line = line,
		Look = m.Look and string.split(m.Look, " ") or nil,
		Finish = m.Finish,
		Mutation = m.Mutation,
	}
end

-- Training Bots
add("PracticeDummy", "Chains", "Idle=Puppet KO=Spin", { rgb(222, 190, 120), rgb(180, 60, 50), rgb(255, 230, 140), rgb(214, 178, 110) }, "Please hit me gently.", { Scale = 0.94 })
add("SparringUnit", "Bandana Belt", "Taunt=Point", { rgb(210, 60, 60), rgb(240, 240, 240), rgb(255, 120, 90), rgb(180, 190, 205) }, "Hands up. Let's work.")
add("RustJabber", "GasMask Smokestacks", "Jab=Hook Idle=Brawler", { rgb(176, 92, 44), rgb(90, 70, 60), rgb(255, 160, 60), rgb(150, 84, 48) }, "Cough... just a little rust.")
add("BoltBruiser", "BigFists HardHat", "Idle=Brawler Heavy=Hammer Taunt=Beat", { rgb(240, 180, 40), rgb(60, 60, 66), rgb(255, 220, 90), rgb(206, 150, 40) }, "You bent my favourite bolt.", { Scale = 1.05 })
add("DrillSergeant", "Beret Drills Belt", "Idle=Regal Walk=Stomp Heavy=Double Taunt=Point", { rgb(84, 104, 56), rgb(196, 166, 90), rgb(255, 200, 80) }, "Drop and give me twenty rounds!", { Scale = 1.05 })
-- Street Fighters
add("AlleyCat", "CatEars Claws FoxTail", "Idle=Beast Jab=Claw Cross=Claw Walk=Swagger Victory=Dance", { rgb(60, 62, 74), rgb(240, 200, 220), rgb(160, 255, 120), rgb(70, 72, 86) }, "Curiosity broke the last robot.", { Scale = 0.95 })
add("ScrapBrawler", "Bandana ShoulderSpikes Chains", "Idle=Brawler Cross=Elbow Taunt=Beat", { rgb(196, 56, 44), rgb(150, 150, 156), rgb(255, 140, 60), rgb(136, 96, 74) }, "Everything here used to be someone.")
add("PipeWrench", "Smokestacks BigFists Moustache", "Walk=Stomp Heavy=Hammer Victory=Flex", { rgb(200, 60, 40), rgb(170, 176, 184), rgb(255, 210, 120), rgb(46, 92, 160) }, "I fix leaks. You're leaking.", { Scale = 1.06 })
add("NeonViper", "Fin ArmBlades", "Idle=Swagger Jab=Claw Heavy=Spin KO=Spin Taunt=Spin", { rgb(28, 190, 90), rgb(230, 60, 220), rgb(110, 255, 90), rgb(30, 110, 74) }, "Blink and it bites.")
add("BlockBoss", "HardHat Barbell Belt", "Idle=Brawler Walk=Stomp Heavy=Headbutt Victory=Flex Taunt=Beat KO=Forward", { rgb(240, 150, 40), rgb(236, 206, 60), rgb(255, 180, 40) }, "This is my block. My rules.", { Scale = 1.05 })
-- Arena Challengers
add("CircuitBreaker", "Bracers GearBack", "Idle=Monk Jab=Palm Taunt=Spin", { rgb(60, 90, 160), rgb(220, 224, 232), rgb(90, 220, 255), rgb(48, 74, 134) }, "I'll have you off in a second.")
add("Firebrand", "FlameCrown Bracers Scarf", "Idle=Swagger Cross=Uppercut Heavy=Kick Victory=Roar", { rgb(210, 60, 24), rgb(60, 30, 26), rgb(255, 150, 40), rgb(170, 44, 26) }, "Warm welcome!")
add("Hammerhead", "HammerHead BigFists", "Idle=Brawler Walk=Stomp Heavy=Headbutt KO=Forward", { rgb(84, 116, 140), rgb(220, 230, 236), rgb(90, 230, 255), rgb(74, 104, 128) }, "I smell oil in the water.", { Scale = 1.08 })
add("GlassCannon", "Cannons Crystals", "Heavy=Double KO=Spin Taunt=Point Idle=Regal", { rgb(180, 220, 240), rgb(80, 90, 110), rgb(150, 240, 255), rgb(200, 230, 244) }, "One shot. That's all either of us needs.", { Scale = 0.96 })
add("ArenaWarden", "Shield Plates Banners", "Idle=Regal Walk=Stomp Heavy=Hammer Victory=Bow KO=Forward", { rgb(70, 76, 94), rgb(170, 176, 190), rgb(255, 80, 60) }, "None leave without a pass.", { Scale = 1.08 })
-- Elite Machines
add("Specter", "Hood RaggedCape", "Idle=Float Walk=Float Jab=Claw Heavy=Spin Victory=Rise", { rgb(50, 54, 70), rgb(110, 120, 140), rgb(170, 255, 230), rgb(60, 66, 84) }, "You were already beaten here once.")
add("StaticStorm", "Tanks Crystals Whiskers", "Idle=Puppet Jab=Hook Cross=Uppercut Victory=Dance Taunt=Roar", { rgb(70, 76, 140), rgb(230, 230, 250), rgb(255, 240, 90), rgb(66, 72, 134) }, "Mind your fingers. And your circuits.")
add("Juggernaut", "BullHorns Pauldrons KneeSpikes", "Idle=Beast Walk=Stomp Heavy=Headbutt Taunt=Beat Victory=Roar KO=Forward", { rgb(120, 34, 34), rgb(180, 180, 186), rgb(255, 70, 40), rgb(104, 36, 36) }, "Stand there. Exactly there.", { Scale = 1.12 })
add("Bloodline", "BatWings Eyepatch Cape", "Idle=Regal Jab=Claw Cross=Elbow Victory=Rise Taunt=Bow", { rgb(120, 14, 34), rgb(30, 20, 28), rgb(255, 40, 70), rgb(56, 18, 30) }, "Old iron. Older thirst.")
add("IronRegent", "Cape Pauldrons Swords", "Idle=Regal Walk=Swagger Jab=Palm Heavy=Double Taunt=Point Victory=Bow", { rgb(120, 50, 150), rgb(244, 208, 110), rgb(230, 120, 255) }, "Kneel, or be knelt.", { Scale = 1.06 })
-- Boss Robots
add("VoltageQueen", "Crown Orbs Skirt", "Idle=Float Walk=Float Jab=Palm Heavy=Spin Victory=Rise KO=Spin", { rgb(110, 84, 200), rgb(230, 230, 250), rgb(255, 244, 90), rgb(96, 72, 180) }, "Bow. The voltage does the rest.")
add("FoundryColossus", "Smokestacks Pauldrons Plates", "Idle=Beast Walk=Stomp Heavy=Hammer Taunt=Roar Victory=Roar KO=Forward", { rgb(150, 142, 126), rgb(110, 92, 62), rgb(90, 230, 255) }, "THE FLOOR FEARS ME.", { Scale = 1.14 })
add("InfernoEngine", "FlameCrown Smokestacks Tanks", "Idle=Brawler Jab=Hook Cross=Uppercut Heavy=Kick Taunt=Roar Victory=Roar", { rgb(170, 40, 22), rgb(178, 172, 166), rgb(255, 130, 30) }, "All pressure. No release valve.", { Scale = 1.05 })
add("TheWall", "Shield Totems Belt", "Idle=Regal Walk=Stomp Jab=Palm Heavy=Headbutt Victory=Flex KO=Forward", { rgb(168, 84, 62), rgb(190, 186, 178), rgb(255, 210, 90) }, "Go around. Oh wait.", { Scale = 1.1 })
add("OmegaBreaker", "DemonHorns BigFists BackSpikes", "Idle=Beast Walk=Stomp Jab=Hook Cross=Elbow Heavy=Hammer Taunt=Beat Victory=Roar KO=Spin", { rgb(190, 30, 38), rgb(212, 216, 224), rgb(255, 60, 60) }, "Last letter. Last fight.", { Scale = 1.1 })
-- Champion Robots
add("SilverFang", "WolfHead Scarf Claws", "Idle=Beast Jab=Claw Cross=Claw Heavy=Spin Victory=Roar", { rgb(206, 212, 224), rgb(60, 80, 130), rgb(120, 220, 255), rgb(196, 204, 218) }, "I hunted the ones before you.")
add("TitanPrime", "Pauldrons BigFists GearBack", "Idle=Regal Walk=Stomp Cross=Uppercut Heavy=Double Victory=Flex KO=Forward", { rgb(60, 100, 190), rgb(230, 190, 80), rgb(110, 220, 255), rgb(50, 88, 170) }, "Built first. Built biggest.", { Scale = 1.16 })
add("AegisEternal", "Halo Shield Skirt", "Idle=Monk Jab=Palm Cross=Elbow Heavy=Double Victory=Bow", { rgb(240, 214, 130), rgb(250, 250, 244), rgb(150, 255, 200), rgb(246, 236, 206) }, "I have never been opened.", { Scale = 1.05 })
add("CrimsonFury", "Mohawk ArmBlades ShoulderSpikes", "Idle=Beast Jab=Hook Cross=Uppercut Heavy=Kick Taunt=Roar Victory=Dance KO=Spin", { rgb(220, 20, 40), rgb(40, 20, 24), rgb(255, 80, 60), rgb(150, 16, 32) }, "Finally. Something to break!")
add("TheChampion", "Belt Cape Sunburst", "Idle=Swagger Walk=Swagger Cross=Uppercut Heavy=Spin Taunt=Point Victory=Flex", { rgb(236, 190, 80), rgb(170, 28, 34), rgb(255, 240, 170) }, "Thirty tried this belt on. It fits me.", { Scale = 1.06 })

-- Scrapyard Legends
add("Magpie", "Beak FeatherWings TailFeathers", "Idle=Swagger Walk=Swagger Jab=Claw Heavy=Kick Taunt=Spin Victory=Dance", { rgb(28, 30, 44), rgb(240, 244, 250), rgb(90, 220, 255), rgb(30, 34, 52) }, "Ooh. Shiny. Mine.", { Scale = 0.94, Look = "Skeleton_Vector Systems_Vector Neuroptics_Vector Wiring_Vector Shell_Vector", Finish = "Chrome" })
add("Crankshaft", "GearBack Pincers Moustache", "Idle=Puppet Walk=Stomp Heavy=Hammer Cross=Elbow Taunt=Beat", { rgb(196, 148, 60), rgb(120, 70, 40), rgb(255, 190, 70), rgb(170, 120, 54) }, "Wound up all night for this.", { Look = "Skeleton_BlockBoss Systems_WindUp Neuroptics_Bastion Wiring_Mk1 Shell_Bastion", Mutation = "Overclocked" })
add("RustReaper", "SkullMask Scythe RaggedCape", "Idle=Float Walk=Float Jab=Claw Cross=Claw Heavy=Spin Victory=Rise", { rgb(142, 72, 40), rgb(60, 52, 50), rgb(130, 255, 110), rgb(92, 60, 48) }, "Everything rusts. I just hurry it along.", { Look = "Skeleton_Obsidian Systems_Mk1 Neuroptics_Obsidian Wiring_Ivy Shell_Hallow", Finish = "Weathered" })
add("TwinBarrel", "Cannons Eyepatch Tanks", "Idle=Regal Walk=Swagger Heavy=Double Jab=Hook Taunt=Point KO=Forward", { rgb(96, 104, 82), rgb(206, 170, 80), rgb(255, 120, 50), rgb(88, 96, 72) }, "Left one's called Please. Right one's Thank You.", { Scale = 1.05, Look = "Skeleton_Bastion Systems_Omega Neuroptics_Bastion Wiring_Bastion Shell_DrillSergeant", Mutation = "Molten" })
add("LadyLodestone", "Magnet Scraps Skirt", "Idle=Float Walk=Float Jab=Palm Cross=Elbow Heavy=Double Taunt=Roar Victory=Rise KO=Spin", { rgb(206, 36, 44), rgb(196, 200, 210), rgb(255, 90, 120), rgb(120, 28, 40) }, "Come closer. You haven't a choice.", { Scale = 1.12, Look = "Skeleton_Colossus Systems_Inferno Neuroptics_Regent Wiring_VoltageQueen Shell_Warden", Mutation = "Galvanized" })
-- Midnight Carnival
add("Tumbler", "JesterHat Bracers", "Idle=Puppet Walk=Swagger Jab=Hook Cross=Uppercut Heavy=Kick Taunt=Spin Victory=Dance KO=Spin", { rgb(230, 50, 120), rgb(60, 200, 210), rgb(255, 230, 90), rgb(110, 40, 150) }, "Watch the bells. Not the feet.", { Scale = 0.95, Look = "Skeleton_Vector Systems_Tide Neuroptics_Toaster Wiring_Solar Shell_Spark", Finish = "Neon" })
add("Strongbot", "Barbell Moustache Belt BearEars", "Idle=Brawler Walk=Stomp Cross=Elbow Heavy=Hammer Taunt=Beat Victory=Flex", { rgb(206, 150, 90), rgb(120, 40, 40), rgb(255, 210, 120), rgb(214, 160, 104) }, "Lift with the hydraulics, not the back.", { Scale = 1.14, Look = "Skeleton_Colossus Systems_Omega Neuroptics_Mk1 Wiring_Bastion Shell_TheWall", Finish = "Gilded" })
add("Marionette", "Strings Heart Skirt", "Idle=Puppet Walk=Float Jab=Palm Cross=Claw Heavy=Spin Taunt=Bow Victory=Dance KO=Forward", { rgb(240, 224, 206), rgb(190, 40, 70), rgb(255, 120, 170), rgb(236, 214, 200) }, "Someone else is moving my hands.", { Look = "Skeleton_Ivy Systems_Spark Neuroptics_Regent Wiring_Ivy Shell_Spark" })
add("MadameFortune", "Turban Orbs Cards", "Idle=Float Walk=Float Jab=Palm Cross=Elbow Heavy=Double Taunt=Bow Victory=Bow", { rgb(80, 40, 130), rgb(236, 190, 80), rgb(120, 255, 220), rgb(72, 36, 116) }, "I see a floor in your future.", { Look = "Skeleton_Solar Systems_Spark Neuroptics_Solar Wiring_VoltageQueen Shell_Tide", Mutation = "Prismatic" })
add("TheRingmaster", "TopHat CoatTails Moustache Swords", "Idle=Regal Walk=Swagger Jab=Palm Cross=Uppercut Heavy=Kick Taunt=Bow Victory=Bow KO=Spin", { rgb(186, 24, 40), rgb(240, 200, 90), rgb(255, 220, 110), rgb(150, 20, 36) }, "Ladies, gentlemen, wreckage!", { Scale = 1.1, Look = "Skeleton_Solar Systems_Inferno Neuroptics_Champion Wiring_Solar Shell_Founders", Finish = "Gilded" })
-- Iron Dynasty
add("Ronin", "StrawHat ArmBlades Scarf", "Idle=Monk Jab=Hook Cross=Elbow Heavy=Spin Taunt=Bow Victory=Bow KO=Forward", { rgb(196, 160, 96), rgb(150, 30, 36), rgb(255, 90, 70), rgb(50, 54, 70) }, "One road. One duel. One of us.", { Look = "Skeleton_Obsidian Systems_Vector Neuroptics_Vector Wiring_Obsidian Shell_Vector", Finish = "Carbon" })
add("PaperCrane", "Fans FeatherWings Skirt", "Idle=Float Walk=Swagger Jab=Palm Cross=Claw Heavy=Kick Taunt=Spin Victory=Rise KO=Spin", { rgb(250, 246, 238), rgb(224, 70, 70), rgb(255, 170, 170), rgb(246, 240, 230) }, "A thousand folds. Not one crease.", { Scale = 0.95, Look = "Skeleton_Winter Systems_Tide Neuroptics_Vector Wiring_Winter Shell_Vector" })
add("StoneMonk", "Beads Loincloth Totems", "Idle=Monk Walk=Stomp Jab=Palm Cross=Elbow Heavy=Headbutt Taunt=Bow Victory=Bow KO=Forward", { rgb(214, 130, 50), rgb(130, 124, 112), rgb(255, 210, 110), rgb(150, 142, 128) }, "The mountain does not hurry.", { Scale = 1.1, Look = "Skeleton_Colossus Systems_Bastion Neuroptics_Bastion Wiring_Ivy Shell_TheWall" })
add("LanternGeneral", "Kabuto Lanterns Banners Skirt", "Idle=Regal Walk=Stomp Jab=Hook Heavy=Hammer Taunt=Point Victory=Roar", { rgb(170, 24, 34), rgb(230, 190, 90), rgb(255, 170, 60), rgb(140, 20, 30) }, "My army is behind me. Look closer.", { Scale = 1.08, Look = "Skeleton_Bastion Systems_Solar Neuroptics_Obsidian Wiring_Solar Shell_Obsidian", Mutation = "Molten" })
add("JadeEmperor", "Crown Whiskers Cape Orbs", "Idle=Float Walk=Float Jab=Palm Cross=Uppercut Heavy=Double Taunt=Point Victory=Rise KO=Forward", { rgb(40, 160, 106), rgb(240, 206, 110), rgb(120, 255, 180), rgb(30, 130, 86) }, "Ten thousand years undefeated.", { Scale = 1.14, Look = "Skeleton_Solar Systems_Solar Neuroptics_Champion Wiring_Ivy Shell_Solar", Finish = "Gilded" })
-- Beast Kennel
add("DireWolf", "WolfHead BackSpikes FoxTail Claws", "Idle=Beast Walk=Swagger Jab=Claw Cross=Claw Heavy=Headbutt Taunt=Roar Victory=Roar KO=Forward", { rgb(70, 74, 92), rgb(170, 176, 190), rgb(255, 210, 60), rgb(64, 68, 84) }, "Run. It's better when you run.", { Scale = 1.05, Look = "Skeleton_Vector Systems_Obsidian Neuroptics_Vector Wiring_Obsidian Shell_Obsidian" })
add("Mantis", "BugFace ArmBlades Stilts", "Idle=Monk Walk=Float Jab=Claw Cross=Elbow Heavy=Double Taunt=Spin Victory=Dance KO=Spin", { rgb(90, 190, 60), rgb(50, 90, 40), rgb(255, 90, 160), rgb(84, 170, 60) }, "I pray before every meal.", { Look = "Skeleton_Ivy Systems_Vector Neuroptics_Vector Wiring_Ivy Shell_Vector", Mutation = "Irradiated" })
add("Kodiak", "BearEars BigFists Pauldrons Scarf", "Idle=Brawler Walk=Stomp Jab=Hook Cross=Claw Heavy=Hammer Taunt=Roar Victory=Flex KO=Forward", { rgb(116, 74, 44), rgb(214, 180, 140), rgb(255, 170, 70), rgb(108, 70, 44) }, "Woke me early. Bad idea.", { Scale = 1.2, Look = "Skeleton_Colossus Systems_Omega Neuroptics_Bastion Wiring_Bastion Shell_Bastion" })
add("Hydra", "HydraHeads Tail Fin", "Idle=Swagger Walk=Stomp Jab=Hook Cross=Uppercut Heavy=Headbutt Taunt=Beat Victory=Dance KO=Spin", { rgb(36, 130, 130), rgb(210, 200, 120), rgb(255, 80, 80), rgb(34, 112, 116) }, "Go on. Knock one off.", { Scale = 1.1, Look = "Skeleton_Obsidian Systems_Tide Neuroptics_Obsidian Wiring_VoltageQueen Shell_Tide", Mutation = "Corrupted" })
add("TyrantRex", "RexJaw Tail BackSpikes KneeSpikes", "Idle=Beast Walk=Stomp Jab=Claw Cross=Uppercut Heavy=Headbutt Taunt=Roar Victory=Roar KO=Forward", { rgb(120, 134, 60), rgb(196, 180, 130), rgb(255, 60, 40), rgb(104, 116, 56) }, "Extinct? Ask the last one.", { Scale = 1.24, Look = "Skeleton_Colossus Systems_Omega Neuroptics_Champion Wiring_Obsidian Shell_Bastion", Mutation = "Irradiated" })
-- Deep Space
add("Moonwalker", "Dome JetPack Boosters", "Idle=Float Walk=Float Jab=Hook Cross=Uppercut Heavy=Kick Taunt=Point Victory=Dance", { rgb(236, 120, 40), rgb(60, 100, 180), rgb(120, 220, 255), rgb(240, 242, 246) }, "Small step. Big punch.", { Look = "Skeleton_Winter Systems_Winter Neuroptics_Vector Wiring_Winter Shell_Winter", Finish = "Chrome" })
add("Pulsar", "BigEye Ring Bracers", "Idle=Float Walk=Swagger Jab=Palm Cross=Elbow Heavy=Spin Taunt=Spin Victory=Rise KO=Spin", { rgb(80, 60, 190), rgb(210, 214, 240), rgb(255, 100, 240), rgb(62, 50, 150) }, "716 spins a second. Dizzy yet?", { Look = "Skeleton_Solar Systems_Spark Neuroptics_Winter Wiring_VoltageQueen Shell_Solar", Mutation = "Voltaic" })
add("StingerNine", "ScorpionTail Pincers BugFace", "Idle=Beast Walk=Stomp Jab=Hook Cross=Claw Heavy=Double Taunt=Beat Victory=Dance KO=Forward", { rgb(100, 40, 120), rgb(220, 150, 60), rgb(190, 255, 60), rgb(80, 36, 98) }, "Nine worlds. Nine stings.", { Scale = 1.08, Look = "Skeleton_Obsidian Systems_Obsidian Neuroptics_Obsidian Wiring_Obsidian Shell_Warden", Mutation = "Irradiated" })
add("Comet", "Comet FlameCrown Boosters", "Idle=Swagger Walk=Float Jab=Hook Cross=Uppercut Heavy=Headbutt Taunt=Spin Victory=Flex KO=Spin", { rgb(70, 160, 255), rgb(240, 248, 255), rgb(150, 235, 255), rgb(50, 110, 200) }, "I only stop by hitting things.", { Look = "Skeleton_Vector Systems_Winter Neuroptics_Solar Wiring_Winter Shell_Winter", Mutation = "Cryogenic" })
add("BlackSun", "Sunburst Ring Cape", "Idle=Float Walk=Float Jab=Palm Cross=Claw Heavy=Hammer Taunt=Roar Victory=Rise KO=Forward", { rgb(24, 20, 34), rgb(255, 170, 60), rgb(255, 130, 30), rgb(18, 14, 26) }, "Your light is late. I ate it.", { Scale = 1.2, Look = "Skeleton_Obsidian Systems_Solar Neuroptics_Solar Wiring_Solar Shell_Obsidian", Mutation = "Voidtouched" })
-- The Pantheon
add("Valkyrie", "WingedHelm BladeWings Shield Skirt", "Idle=Regal Walk=Float Jab=Hook Cross=Elbow Heavy=Kick Taunt=Point Victory=Rise KO=Spin", { rgb(230, 190, 90), rgb(120, 160, 220), rgb(150, 220, 255), rgb(226, 232, 242) }, "I choose who gets back up.", { Scale = 1.06, Look = "Skeleton_Winter Systems_Solar Neuroptics_Champion Wiring_Winter Shell_Founders", Mutation = "Radiant" })
add("Chronos", "ClockBack Whiskers Loincloth", "Idle=Monk Walk=Swagger Jab=Palm Cross=Uppercut Heavy=Hammer Taunt=Bow Victory=Bow KO=Spin", { rgb(190, 150, 70), rgb(50, 60, 100), rgb(130, 220, 255), rgb(60, 66, 104) }, "We've done this before. You lost.", { Scale = 1.08, Look = "Skeleton_Solar Systems_WindUp Neuroptics_Regent Wiring_Solar Shell_Founders", Finish = "Gilded" })
add("Prometheus", "FlameCrown Chains BigFists Smokestacks", "Idle=Brawler Walk=Stomp Jab=Hook Cross=Uppercut Heavy=Double Taunt=Roar Victory=Roar KO=Forward", { rgb(150, 52, 24), rgb(120, 116, 110), rgb(255, 160, 40), rgb(80, 40, 30) }, "I stole fire once. Come take it.", { Scale = 1.16, Look = "Skeleton_Colossus Systems_Inferno Neuroptics_Solar Wiring_Obsidian Shell_Solar", Mutation = "Molten" })
add("Oblivion", "Hood DemonHorns BatWings Orbs", "Idle=Float Walk=Float Jab=Claw Cross=Claw Heavy=Double Taunt=Roar Victory=Rise KO=Spin", { rgb(34, 16, 60), rgb(110, 60, 190), rgb(180, 80, 255), rgb(20, 10, 38) }, "Shh. It's nearly quiet.", { Scale = 1.14, Look = "Skeleton_Obsidian Systems_Obsidian Neuroptics_Obsidian Wiring_Obsidian Shell_Obsidian", Mutation = "Voidtouched" })
add("IroncladZero", "Halo BladeWings Pauldrons Swords", "Idle=Float Walk=Float Jab=Hook Cross=Uppercut Heavy=Spin Taunt=Point Victory=Rise KO=Forward", { rgb(250, 250, 252), rgb(236, 190, 80), rgb(255, 236, 150), rgb(238, 240, 246) }, "I am the first. You will be the last.", { Scale = 1.22, Look = "Skeleton_Solar Systems_Omega Neuroptics_Champion Wiring_Solar Shell_Founders", Mutation = "Radiant" })

for _, character in list do
	table.freeze(character)
end
Characters.List = table.freeze(list)

function Characters.Get(id: any): Character?
	return if type(id) == "string" then list[id] else nil
end

function Characters.idOf(displayName: string): string
	return (string.gsub(displayName, "%W", ""))
end

----------------------------------------------------------------------
-- What an opponent looks like. Only looks: its stats come from its Parts.
----------------------------------------------------------------------

-- The parts a robot wears because they are its own: Components definitions with Boss or Contender = level.
local ownParts: { [number]: { string } } = {}
for id, definition in Components.Definitions do
	local level = definition.Boss or definition.Contender
	if level then
		ownParts[level] = ownParts[level] or {}
		table.insert(ownParts[level], id)
	end
end

local STYLE_LINE = { Heavyweight = "Bastion", Defensive = "Bastion", Technical = "Vector", Aggressor = "Vector", Berserker = "Mk1" }
local FINISHES = { "Carbon", "Chrome", "Neon", "Gilded" }

-- Early robots are worn Mk1s, later ones wear the line that suits their style, characters with a Look wear that,
-- and every boss wears its own parts.
function Characters.visual(opponent: any): any
	local level = opponent.Level
	local character = list[opponent.Character]
	local styleLine = STYLE_LINE[opponent.Style] or "Mk1"
	local visual: any = { Character = opponent.Character }
	for i, category in CombatConfig.Categories do
		local spec = opponent.Parts[category]
		local line = styleLine
		if opponent.Tier == "Training" then
			line = "Mk1"
		elseif opponent.Tier == "Street" then
			line = if (level + i) % 2 == 0 then styleLine else "Mk1"
		elseif opponent.Tier == "Elite" then
			line = if (level + i) % 3 == 0 then "Apex" else styleLine
		elseif opponent.Tier == "Boss" then
			line = if i % 2 == 0 then "Apex" else styleLine
		elseif opponent.Tier == "Champion" then
			line = ({ "Apex", "Obsidian", "Solar" })[(level + i) % 3 + 1]
		end
		local fancy = opponent.Boss or opponent.Tier == "Champion"
		visual[category] = {
			DefinitionId = category .. "_" .. line,
			Rarity = spec.Rarity,
			Variant = if fancy then FINISHES[level % #FINISHES + 1] elseif opponent.Tier == "Street" then "Weathered" else "Standard",
			Mutation = "None",
			Seed = level * 97 + i,
			Condition = math.floor(if opponent.Tier == "Training" then 25 + 60 * spec.Quality else 50 + 45 * spec.Quality),
		}
		if character and character.Look then
			visual[category].DefinitionId = character.Look[i]
			visual[category].Variant = character.Finish or "Standard"
			visual[category].Mutation = character.Mutation or "None"
		end
	end
	for _, own in ownParts[level] or {} do
		local category = Components.Definitions[own].Category
		visual[category].DefinitionId = own
		visual[category].Variant = "Standard"
		visual[category].Mutation = "None"
	end
	return visual
end

return Characters
