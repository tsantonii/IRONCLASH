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

-- Which volume slider a sheet belongs to is always "Effects" except the music. Loudness per sound. The files are
-- not equally loud (measured with Sound.PlaybackLoudness: the footstep recordings peak at 600-750, the built-in
-- Roblox ones at 50-190), so the numbers here and in Library and Fallback even them out: buttons quietest, then
-- steps, then punches, then knockouts.
Sounds.Volume = {
	Hover = 0.18, Click = 0.45, Tab = 0.4, Swing = 0.45, Step = 0.4, HeavyStep = 0.22, TeaserRise = 0.5, TeaserHit = 0.5, StatueSwing = 0.35, WeldLoop = 0.35, DroneLoop = 0.12,
	WindLoop = 0.3, CrowdCheer = 0.6, CrowdRoar = 0.75, CrowdOoh = 0.5, CrowdGasp = 0.5, WeldTap = 0.5, CapsuleShake = 0.5,
} :: { [string]: number }
Sounds.DefaultVolume = 0.7

-- Small random pitch change, so repeats never sound mechanical.
Sounds.PitchSpread = 0.045
-- Sounds that must stay in tune.
Sounds.Tuned = { Bell = true, RoundEnd = true, Victory = true, Defeat = true, Confirm = true, Announce = true, Upgrade = true, BuildDone = true }

Sounds.Music = { Hub = { Sheet = "MusicHub", Volume = 0.38 }, Fight = { Sheet = "MusicFight", Volume = 0.42 } }
Sounds.MusicFade = 1.6 -- seconds

-- Music from Roblox's free Creator Store library (APM Music), played one after the other while our own
-- track has no id. Futuristic techno that stays in the background: steady pulses in the hub, a tenser pulse
-- in fights, no big rock or orchestra.
Sounds.Playlists = {
	Hub = { "rbxassetid://9038812820", "rbxassetid://9042500703", "rbxassetid://9039784856" }, -- Neutral Pulse, The Virus, Spray Shop
	Fight = { "rbxassetid://1839855840", "rbxassetid://1843033382", "rbxassetid://1847815586" }, -- Moment of Truth, Gamma (pulse only), Tech Id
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
	-- The machine itself (fights): motors, armour coming off, a robot falling and running down. The fourth number
	-- is a delay in seconds.
	Servo = { { "rbxasset://sounds/volume_slider.ogg", 0.42, 0.55 }, { "rbxasset://sounds/volume_slider.ogg", 0.62, 0.4, 0.12 } },
	ArmorChip = { { "rbxasset://sounds/action_footsteps_plastic.mp3", 2.3, 1.3 }, { "rbxasset://sounds/volume_slider.ogg", 1.3, 0.7 }, { "rbxasset://sounds/impact_explosion_03.mp3", 3, 0.12 } },
	Debris = { { "rbxasset://sounds/action_footsteps_plastic.mp3", 2.6, 0.8 } },
	Zap = { { "rbxasset://sounds/volume_slider.ogg", 2.6, 0.7 }, { "rbxasset://sounds/volume_slider.ogg", 2.1, 0.5, 0.04 } },
	BodyFall = { { "rbxasset://sounds/impact_explosion_03.mp3", 1.15, 0.4 }, { "rbxasset://sounds/action_jump_land.mp3", 0.55, 2.6 }, { "rbxasset://sounds/action_footsteps_plastic.mp3", 0.7, 1.2, 0.09 } },
	PowerDown = { { "rbxasset://sounds/volume_slider.ogg", 0.9, 0.7 }, { "rbxasset://sounds/volume_slider.ogg", 0.62, 0.7, 0.14 }, { "rbxasset://sounds/volume_slider.ogg", 0.4, 0.7, 0.32 }, { "rbxasset://sounds/volume_slider.ogg", 0.26, 0.6, 0.56 } },
	HeavyStep = { { "rbxassetid://9118209272", 0.72, 0.9 }, { "rbxassetid://9116887596", 0.6, 0.28 } },
	TeaserRise = { { "rbxassetid://1837834257", 1.5, 0.6 } }, -- before a Mythic or rarer reveal
	TeaserHit = { { "rbxassetid://9043340576", 1, 0.8 } },
} :: { [string]: { { any } } }

-- Stand-ins from sounds every Roblox client has. { File, Speed, Volume, Delay? }
local FILES = "rbxasset://sounds/"
Sounds.FallbackFiles = FILES
local tick = { { "volume_slider.ogg", 1.6, 0.5 } }
local clunk = { { "volume_slider.ogg", 0.8, 0.6 }, { "action_footsteps_plastic.mp3", 1.9, 0.9 } }
local hit = { { "action_jump_land.mp3", 1.5, 2.2 }, { "volume_slider.ogg", 0.6, 0.8 }, { "impact_explosion_03.mp3", 2.6, 0.1 } }
local heavy = { { "action_jump_land.mp3", 0.9, 2.6 }, { "impact_explosion_03.mp3", 1.9, 0.34 } }
local boom = { { "impact_explosion_03.mp3", 0.8, 0.55 }, { "action_jump_land.mp3", 0.6, 2.4 } }
local swish = { { "action_jump.mp3", 1.7, 1 } }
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