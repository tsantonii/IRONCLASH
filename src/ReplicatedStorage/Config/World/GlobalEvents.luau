--!strict
--[[
	Config.World.GlobalEvents
	Owner: Person 3 (World, UI and Events)

	Random global events that start automatically on each server.
	`Modifiers` only DECLARE the boost; the backend owners apply it
	(SHARED_CONTRACTS.md 9). All numbers are placeholders for balancing.
]]

export type EventDef = {
	Id: string,
	DisplayName: string,
	Description: string,
	Season: string?, -- only while this season runs
	Weight: number, -- relative chance when an event is rolled (0 = manual/scheduled only)
	Duration: number, -- seconds
	Cooldown: number, -- seconds after it ends before it can be picked again
	-- Core event modifiers (SHARED_CONTRACTS.md section 8): Kind is one of Config.Inventory.ModifierKinds
	-- (Luck, ClickScrap, MutationChance, AutoScavenge), Mode "Add" or "Multiply", Value within
	-- Config.Inventory.ModifierLimits. WorldEventService pushes them into EventModifierService.
	Modifiers: { { Kind: string, Mode: string, Value: number } },
	Accent: Color3,
	Icon: string, -- short glyph shown on the event chip
}

local GlobalEvents = {}

GlobalEvents.CheckInterval = 60 -- seconds between rolls
GlobalEvents.StartChance = 0.12 -- chance per roll that an event starts (when allowed)
GlobalEvents.MinGap = 10 * 60 -- minimum seconds between event starts
GlobalEvents.MaxConcurrent = 2
GlobalEvents.HistorySize = 10

GlobalEvents.List = {
	{
		Id = "LuckyHour",
		DisplayName = "Lucky Hour",
		Description = "2x luck on every discovery.",
		Weight = 4,
		Duration = 30 * 60,
		Cooldown = 90 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Multiply", Value = 2 } },
		Accent = Color3.fromRGB(60, 220, 120),
		Icon = "🍀",
	},
	{
		Id = "GoldenRush",
		DisplayName = "Golden Rush",
		Description = "Auto-scavenging finds 2x scrap.",
		Weight = 3,
		Duration = 15 * 60,
		Cooldown = 60 * 60,
		Modifiers = { { Kind = "AutoScavenge", Mode = "Multiply", Value = 2 } },
		Accent = Color3.fromRGB(255, 200, 40),
		Icon = "💰",
	},
	{
		Id = "ScrapFrenzy",
		DisplayName = "Scrap Frenzy",
		Description = "2x Scrap from welding and auto-scavenging.",
		Weight = 4,
		Duration = 20 * 60,
		Cooldown = 60 * 60,
		Modifiers = { { Kind = "ClickScrap", Mode = "Multiply", Value = 2 }, { Kind = "AutoScavenge", Mode = "Multiply", Value = 2 } },
		Accent = Color3.fromRGB(255, 128, 32),
		Icon = "⚙",
	},
	{
		Id = "LegendaryHour",
		DisplayName = "Legendary Hour",
		Description = "+1 luck: rare components are much more likely.",
		Weight = 2,
		Duration = 20 * 60,
		Cooldown = 2 * 60 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Add", Value = 1 } },
		Accent = Color3.fromRGB(255, 190, 30),
		Icon = "★",
	},
	{
		Id = "OverdriveStorm",
		DisplayName = "Overdrive Storm",
		Description = "1.5x Scrap from welding and 1.5x mutation chance.",
		Weight = 2,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { { Kind = "ClickScrap", Mode = "Multiply", Value = 1.5 }, { Kind = "MutationChance", Mode = "Multiply", Value = 1.5 } },
		Accent = Color3.fromRGB(80, 200, 255),
		Icon = "⚡",
	},
	{
		Id = "NuclearSurge",
		DisplayName = "Nuclear Surge",
		Description = "Mutations are 3x more likely.",
		Weight = 2,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(140, 255, 60),
		Icon = "☢️",
	},
	{
		Id = "CelestialAlignment",
		DisplayName = "Celestial Alignment",
		Description = "A rare alignment: 3x luck on every discovery.",
		Weight = 0.5,
		Duration = 10 * 60,
		Cooldown = 6 * 60 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(140, 200, 255),
		Icon = "🌌",
	},
	{
		Id = "MutationMadness",
		DisplayName = "Mutation Madness",
		Description = "The lab lost control: mutations are 4x more likely.",
		Weight = 1.2,
		Duration = 10 * 60,
		Cooldown = 120 * 60,
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 4 } },
		Accent = Color3.fromRGB(190, 80, 255),
		Icon = "🧬",
	},
	{
		Id = "ShowroomShine",
		DisplayName = "Showroom Shine",
		Description = "Every part leaves the machine polished: special variants are 3x more likely.",
		Weight = 3,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(225, 235, 245),
		Icon = "✨",
	},
	{
		Id = "DealersDay",
		DisplayName = "Dealer's Day",
		Description = "The Parts Dealer opened the back room: rare parts are far more likely in every restock.",
		Weight = 2.5,
		Duration = 20 * 60,
		Cooldown = 120 * 60,
		Modifiers = { { Kind = "ShopLuck", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(70, 230, 180),
		Icon = "🛒",
	},
	{
		Id = "NightShift",
		DisplayName = "Night Shift",
		Description = "The drones work overtime: 4x automatic Scrap.",
		Weight = 3,
		Duration = 15 * 60,
		Cooldown = 60 * 60,
		Modifiers = { { Kind = "AutoScavenge", Mode = "Multiply", Value = 4 } },
		Accent = Color3.fromRGB(100, 140, 255),
		Icon = "🌙",
	},
	{
		Id = "PrimeTime",
		DisplayName = "Prime Time",
		Description = "The whole city is watching: +0.75 luck and 1.5x Scrap from welding.",
		Weight = 2.5,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Add", Value = 0.75 }, { Kind = "ClickScrap", Mode = "Multiply", Value = 1.5 } },
		Accent = Color3.fromRGB(255, 90, 120),
		Icon = "📺",
	},
	{
		Id = "Jackpot",
		DisplayName = "Jackpot",
		Description = "Everything at once: 2x luck, 2x mutations, 2x variants and better shop stock.",
		Weight = 0.4,
		Duration = 8 * 60,
		Cooldown = 6 * 60 * 60,
		Modifiers = {
			{ Kind = "Luck", Mode = "Multiply", Value = 2 },
			{ Kind = "MutationChance", Mode = "Multiply", Value = 2 },
			{ Kind = "VariantChance", Mode = "Multiply", Value = 2 },
			{ Kind = "ShopLuck", Mode = "Multiply", Value = 2 },
		},
		Accent = Color3.fromRGB(255, 215, 60),
		Icon = "🎰",
	},
	-- Seasonal events: only while that season runs (Season).
	{
		Id = "FrostSurge",
		Season = "Winter",
		DisplayName = "Frost Surge",
		Description = "The forge freezes over: Frozen parts are 3x more likely, from every machine and boss.",
		Weight = 4,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(150, 225, 255),
		Icon = "❄",
	},
	{
		Id = "GiftStorm",
		Season = "Winter",
		DisplayName = "Gift Storm",
		Description = "It's raining gifts: 2x Scrap from welding and +0.5 luck.",
		Weight = 3,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { { Kind = "ClickScrap", Mode = "Multiply", Value = 2 }, { Kind = "Luck", Mode = "Add", Value = 0.5 } },
		Accent = Color3.fromRGB(255, 90, 100),
		Icon = "🎁",
	},
	{
		Id = "HauntedHour",
		Season = "Halloween",
		DisplayName = "Haunted Hour",
		Description = "Something is in the machines: Phantom parts are 3x more likely.",
		Weight = 5,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(170, 90, 255),
		Icon = "👻",
	},
	{
		Id = "HeatWave",
		Season = "Summer",
		DisplayName = "Heat Wave",
		Description = "Metal is glowing: Infernal parts are 3x more likely.",
		Weight = 5,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(255, 130, 50),
		Icon = "🔥",
	},
	{
		Id = "SystemError",
		Season = "AprilEvent",
		DisplayName = "System Error",
		Description = "Everything is broken: Pixelated parts are 3x more likely and mutations 2x.",
		Weight = 6,
		Duration = 15 * 60,
		Cooldown = 45 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 }, { Kind = "MutationChance", Mode = "Multiply", Value = 2 } },
		Accent = Color3.fromRGB(0, 255, 200),
		Icon = "⚠",
	},
	{
		Id = "FullBloom",
		Season = "Spring",
		DisplayName = "Full Bloom",
		Description = "Vines in the gears: Overgrown parts are 3x more likely.",
		Weight = 5,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(130, 230, 110),
		Icon = "🌸",
	},
	{
		Id = "HeartRace",
		Season = "Valentines",
		DisplayName = "Heart Race",
		Description = "Cores beat faster: Lovestruck parts are 3x more likely.",
		Weight = 5,
		Duration = 15 * 60,
		Cooldown = 75 * 60,
		Modifiers = { { Kind = "VariantChance", Mode = "Multiply", Value = 3 } },
		Accent = Color3.fromRGB(255, 100, 150),
		Icon = "💗",
	},
	-- Critical Chaos is switched off: Core has no crit-chance event modifier yet, so it
	-- would show players a boost that does nothing. Re-enable once Core (Person 1) or
	-- combat (Person 2) offers one.
	-- {
	-- 	Id = "CriticalChaos",
	-- 	DisplayName = "Critical Chaos",
	-- 	Description = "Robots land critical hits more often.",
	-- 	Weight = 2,
	-- 	Duration = 15 * 60,
	-- 	Cooldown = 90 * 60,
	-- 	Modifiers = {},
	-- 	Accent = Color3.fromRGB(235, 50, 60),
	-- 	Icon = "💥",
	-- },
} :: { EventDef }

function GlobalEvents.Get(id: string): EventDef?
	for _, def in GlobalEvents.List do
		if def.Id == id then
			return def
		end
	end
	return nil
end

return GlobalEvents
