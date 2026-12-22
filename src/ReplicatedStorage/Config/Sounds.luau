--!strict
--[[
	Sounds
	Owner: Person 3 (World, UI and Events)

	Every sound in the game by name. All of them are our own, made by tools/audio/make_sounds.py; many
	sounds share one uploaded file ("sheet") and Config/SoundRegions says where each one is in it.

	To switch the custom sounds on: upload assets/audio/*.ogg (Creator Dashboard or Asset Manager, by the
	game's owner) and paste the five asset ids below. Until a sheet has an id, its sounds use a simple
	stand-in made from sounds built into Roblox (Fallback), and the music plays the free library tracks below.
]]

local Sounds = {}

Sounds.Sheets = {
	Ui = "", -- assets/audio/ui.ogg
	World = "", -- assets/audio/world.ogg
	Combat = "", -- assets/audio/combat.ogg
	MusicHub = "", -- assets/audio/music_hub.ogg
	MusicFight = "", -- assets/audio/music_fight.ogg
} :: { [string]: string }

-- Names with several takes: one is picked at random, never the same twice in a row.
Sounds.Takes = {
	Jab = { "Jab1", "Jab2", "Jab3", "Jab4" },
	Cross = { "Cross1", "Cross2", "Cross3" },
	Heavy = { "Heavy1", "Heavy2", "Heavy3" },
	Swing = { "Swing1", "Swing2", "Swing3" },
	Step = { "Step1", "Step2", "Step3" },
	Dodge = { "Dodge1", "Dodge2" },
	Block = { "Block1", "Block2" },
	WeldTap = { "WeldTap1", "WeldTap2", "WeldTap3" },
} :: { [string]: { string } }

-- Which volume slider a sheet belongs to is always "Effects" except the music. Loudness per sound:
Sounds.Volume = {
	Hover = 0.25, Click = 0.5, Tab = 0.45, Swing = 0.45, Step = 0.5, StatueSwing = 0.35, WeldLoop = 0.35, DroneLoop = 0.12,
	WindLoop = 0.3, CrowdCheer = 0.6, CrowdRoar = 0.75, CrowdOoh = 0.5, CrowdGasp = 0.5, WeldTap = 0.5, CapsuleShake = 0.5,
} :: { [string]: number }
Sounds.DefaultVolume = 0.7

-- Small random pitch change, so repeats never sound mechanical.
Sounds.PitchSpread = 0.045
-- Sounds that must stay in tune.
Sounds.Tuned = { Bell = true, RoundEnd = true, Victory = true, Defeat = true, Confirm = true, Announce = true, Upgrade = true, BuildDone = true }

Sounds.Music = { Hub = { Sheet = "MusicHub", Volume = 0.5 }, Fight = { Sheet = "MusicFight", Volume = 0.5 } }
Sounds.MusicFade = 1.6 -- seconds

-- Music from Roblox's free Creator Store library (APM Music), played one after the other while our own
-- track has no id.
Sounds.Playlists = {
	Hub = { "rbxassetid://1842238517", "rbxassetid://1837534956", "rbxassetid://1841008096" }, -- Bottling Plant, More Muscle, Crunch Time
	Fight = { "rbxassetid://1839854183", "rbxassetid://1839853991", "rbxassetid://1844326040" }, -- Ultimate Rush, Primal Instinct, Aggressive Intent
} :: { [string]: { string } }

-- The crowd (World/CrowdSound), from the same library (Pro Sound Effects): a murmur that never stops, cheering
-- that rises with the fights, and short cheers now and then.
Sounds.Crowd = {
	Murmur = "rbxassetid://9112780027",
	Cheering = "rbxassetid://9119562636",
	Cheers = { "rbxassetid://9120973904", "rbxassetid://9119562631" },
}

-- Single effects from that library, by name: { Id, Speed, Volume } layers, all played together.
Sounds.Library = {
	HeavyStep = { { "rbxassetid://9118209272", 0.72, 0.9 }, { "rbxassetid://9116887596", 0.6, 0.28 } },
} :: { [string]: { { any } } }

-- Stand-ins from sounds every Roblox client has. { File, Speed, Volume, Delay? }
local FILES = "rbxasset://sounds/"
Sounds.FallbackFiles = FILES
local tick = { { "volume_slider.ogg", 1.6, 0.5 } }
local clunk = { { "volume_slider.ogg", 0.8, 0.6 }, { "action_footsteps_plastic.mp3", 1.9, 0.4 } }
local hit = { { "action_jump_land.mp3", 1.5, 0.9 }, { "volume_slider.ogg", 0.6, 0.6 } }
local heavy = { { "action_jump_land.mp3", 0.9, 1 }, { "impact_explosion_03.mp3", 1.9, 0.25 } }
local boom = { { "impact_explosion_03.mp3", 0.8, 0.6 }, { "action_jump_land.mp3", 0.6, 1 } }
local swish = { { "action_jump.mp3", 1.7, 0.4 } }
local rise = { { "volume_slider.ogg", 1, 0.6 }, { "volume_slider.ogg", 1.35, 0.6, 0.09 }, { "volume_slider.ogg", 1.8, 0.6, 0.18 } }
Sounds.Fallback = {
	Hover = tick, Click = tick, Tab = tick, ToggleOn = tick, ToggleOff = tick, Cancel = clunk, Error = clunk, Open = swish, Close = swish,
	Confirm = rise, Coins = rise, Sell = rise, Upgrade = rise, Gift = rise, Announce = rise, Repair = rise, BuildDone = rise,
	Equip = clunk, Unequip = clunk, Lock = clunk, Salvage = heavy, CapsuleShake = clunk, BatchTick = tick,
	Reveal1 = rise, Reveal2 = rise, Reveal3 = rise, Reveal4 = rise, Reveal5 = rise,
	WeldTap = tick, WeldCrit = rise, ScrapDrop = clunk, GearOn = clunk, BuildStart = clunk,
	Swing = swish, SwingHeavy = swish, SwingTitan = swish, StatueSwing = swish, Dodge = swish,
	Jab = hit, Cross = hit, Block = clunk, Stagger = clunk, Step = { { "action_footsteps_plastic.mp3", 0.8, 0.5 } },
	Heavy = heavy, Crit = heavy, TitanHit = boom, InfernoHit = boom, KO = boom, EmpBurst = boom, ArmorBreak = heavy,
	Bell = rise, RoundEnd = rise, Victory = rise, Defeat = clunk,
	Overdrive = swish, ReinforcedGuard = clunk, AdrenalineSurge = rise, CriticalProtocol = rise, TitanCharge = heavy, InfernoDrive = boom,
	AbilityGeneric = rise, Enrage = boom, ArmorUp = clunk, SecondWind = rise, Overcharged = rise,
} :: { [string]: { { any } } }

return Sounds