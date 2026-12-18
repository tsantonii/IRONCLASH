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
	Weight: number, -- relative chance when an event is rolled (0 = manual/scheduled only)
	Duration: number, -- seconds
	Cooldown: number, -- seconds after it ends before it can be picked again
	Modifiers: { [string]: any },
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
		Modifiers = { Luck = 2 },
		Accent = Color3.fromRGB(60, 220, 120),
		Icon = "🍀",
	},
	{
		Id = "GoldenRush",
		DisplayName = "Golden Rush",
		Description = "Golden variants are much easier to find.",
		Weight = 3,
		Duration = 15 * 60,
		Cooldown = 60 * 60,
		Modifiers = { VariantWeight = { Golden = 4 } },
		Accent = Color3.fromRGB(255, 200, 40),
		Icon = "💰",
	},
	{
		Id = "ScrapFrenzy",
		DisplayName = "Scrap Frenzy",
		Description = "2x scrap from everything.",
		Weight = 4,
		Duration = 20 * 60,
		Cooldown = 60 * 60,
		Modifiers = { ScrapMultiplier = 2 },
		Accent = Color3.fromRGB(255, 128, 32),
		Icon = "⚙",
	},
	{
		Id = "LegendaryHour",
		DisplayName = "Legendary Hour",
		Description = "Legendary components are 2x more likely.",
		Weight = 2,
		Duration = 20 * 60,
		Cooldown = 2 * 60 * 60,
		Modifiers = { RarityWeight = { Legendary = 2 } },
		Accent = Color3.fromRGB(255, 190, 30),
		Icon = "★",
	},
	{
		Id = "OverdriveStorm",
		DisplayName = "Overdrive Storm",
		Description = "Energy abilities surge and Overcharged variants appear more often.",
		Weight = 2,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { VariantWeight = { Overcharged = 2 }, CombatThemeBoost = { Electric = 1.2 } },
		Accent = Color3.fromRGB(80, 200, 255),
		Icon = "⚡",
	},
	{
		Id = "NuclearSurge",
		DisplayName = "Nuclear Surge",
		Description = "Radioactive mutations are 3x more likely.",
		Weight = 2,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { VariantWeight = { Radioactive = 3 } },
		Accent = Color3.fromRGB(140, 255, 60),
		Icon = "☢️",
	},
	{
		Id = "CelestialAlignment",
		DisplayName = "Celestial Alignment",
		Description = "A rare alignment: Mythic and Celestial discoveries are boosted.",
		Weight = 0.5,
		Duration = 10 * 60,
		Cooldown = 6 * 60 * 60,
		Modifiers = { RarityWeight = { Mythic = 2, Celestial = 3 } },
		Accent = Color3.fromRGB(140, 200, 255),
		Icon = "🌌",
	},
	{
		Id = "CriticalChaos",
		DisplayName = "Critical Chaos",
		Description = "Robots land critical hits more often (where combat allows).",
		Weight = 2,
		Duration = 15 * 60,
		Cooldown = 90 * 60,
		Modifiers = { CritChanceBonus = 0.1 },
		Accent = Color3.fromRGB(235, 50, 60),
		Icon = "💥",
	},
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
