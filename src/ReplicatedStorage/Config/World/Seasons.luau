--!strict
--[[
	Config.World.Seasons
	Owner: Person 3 (World, UI and Events)

	Seasonal events are DATA, not code: add a season by adding an entry
	here. WorldEventService activates whichever season's date window contains
	"now" (UTC). Nothing here is hard-wired to a calendar script.

	Person 3 owns the theme, decorations, lighting and presentation.
	Person 4 owns the currency, shop, quests and rewards. The reference
	fields (CurrencyId, ShopId, ...) are the ids Person 4's systems use
	for this season. Contents of the reward lists live in Person 4's config.

	Dates:
	  Start/End = { Month, Day } in UTC. If End is earlier in the year than
	  Start, the season wraps over New Year. `Year` (optional) makes a
	  one-time season that only runs in that year.
	  When windows overlap, the season with the higher `Priority` wins.

	Return policy (shown to players on the season screen):
	  "Returning"  - items may come back in a future edition of this season,
	                 possibly as an alternate edition (e.g. "Winter '27").
	  "Exclusive"  - one-time milestone items that never return.
]]

export type SeasonDef = {
	Id: string,
	DisplayName: string,
	TagName: string?, -- used in item tags instead of Id: "Malfunction 2027"
	Tagline: string,
	Start: { Month: number, Day: number },
	End: { Month: number, Day: number }, -- inclusive
	Year: number?, -- one-time season if set
	Priority: number,
	ReturnPolicy: "Returning" | "Exclusive",
	-- Person 4 references (ids in economy config; nil = not used this season)
	CurrencyId: string?,
	ShopId: string?,
	MachineId: string?,
	QuestSetId: string?,
	LoginRewardsId: string?,
	LeaderboardId: string?,
	TournamentId: string?,
	BossId: string?, -- Person 2 PvE boss id
	-- Person 3 presentation
	DecorationSet: string?, -- name of a decoration model set (see documentation/SEASONAL_EVENTS.md)
	Variants: { string }?, -- the season's special look: Config.Components.EventVariants and Theme.Variants
	Palette: { Primary: Color3, Secondary: Color3 },
	LightingOverride: { Ambient: Color3?, ColorTint: Color3?, ClockTime: number? }?,
	Particle: { Kind: string, Color: Color3, Rate: number }?,
	-- Core event modifiers (SHARED_CONTRACTS.md section 8): Kind is one of Config.Inventory.ModifierKinds
	-- (Luck, ClickScrap, MutationChance, AutoScavenge), Mode "Add" or "Multiply", Value within
	-- Config.Inventory.ModifierLimits. WorldEventService pushes them into EventModifierService.
	Modifiers: { { Kind: string, Mode: string, Value: number } }?, -- small season-wide boosts
}

local Seasons = {}

Seasons.List = {
	{
		Id = "Winter",
		DisplayName = "Frostforge Festival",
		Tagline = "The workshop is snowed in. Forge frost parts and unwrap gifts!",
		Start = { Month = 12, Day = 1 },
		End = { Month = 1, Day = 6 },
		Priority = 10,
		ReturnPolicy = "Returning",
		CurrencyId = "Gifts",
		ShopId = "WinterShop",
		MachineId = "GiftForge",
		QuestSetId = "WinterQuests",
		LoginRewardsId = "WinterAdvent",
		LeaderboardId = "WinterGifts",
		TournamentId = "WinterCup",
		BossId = "FrostTitan",
		DecorationSet = "Winter",
		Variants = { "Frozen" },
		Palette = { Primary = Color3.fromRGB(160, 230, 255), Secondary = Color3.fromRGB(230, 40, 60) },
		LightingOverride = { ColorTint = Color3.fromRGB(235, 245, 255) },
		Particle = { Kind = "Snow", Color = Color3.fromRGB(255, 255, 255), Rate = 15 },
		Modifiers = { { Kind = "Luck", Mode = "Add", Value = 0.1 } },
	},
	{
		Id = "Valentines",
		DisplayName = "Spark of Affection",
		Tagline = "Pair up your robots for heart-powered rewards.",
		Start = { Month = 2, Day = 7 },
		End = { Month = 2, Day = 21 },
		Priority = 10,
		ReturnPolicy = "Returning",
		CurrencyId = "Hearts",
		ShopId = "ValentinesShop",
		DecorationSet = "Valentines",
		Palette = { Primary = Color3.fromRGB(255, 90, 150), Secondary = Color3.fromRGB(255, 210, 230) },
	},
	{
		Id = "Spring",
		DisplayName = "Overgrowth",
		Tagline = "Vines reclaim the scrapyard. New energy, new parts.",
		Start = { Month = 3, Day = 20 },
		End = { Month = 4, Day = 30 },
		Priority = 5,
		ReturnPolicy = "Returning",
		CurrencyId = "Seeds",
		ShopId = "SpringShop",
		QuestSetId = "SpringChallenges",
		DecorationSet = "Spring",
		Palette = { Primary = Color3.fromRGB(120, 230, 110), Secondary = Color3.fromRGB(255, 180, 220) },
		LightingOverride = { ColorTint = Color3.fromRGB(245, 255, 240) },
	},
	{
		Id = "AprilEvent",
		DisplayName = "Malfunction Day",
		TagName = "Malfunction",
		Tagline = "Something's wrong with the robots... mutations are spiking.",
		Start = { Month = 4, Day = 1 },
		End = { Month = 4, Day = 3 },
		Priority = 20, -- wins over Spring for these days
		ReturnPolicy = "Returning",
		DecorationSet = "Glitch",
		Variants = { "Pixelated" },
		Palette = { Primary = Color3.fromRGB(0, 255, 200), Secondary = Color3.fromRGB(255, 0, 200) },
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 1.5 } },
	},
	{
		Id = "Summer",
		DisplayName = "Neon Heatwave",
		Tagline = "An industrial beach festival under neon lights.",
		Start = { Month = 6, Day = 20 },
		End = { Month = 8, Day = 31 },
		Priority = 5,
		ReturnPolicy = "Returning",
		CurrencyId = "Shells",
		ShopId = "SummerShop",
		MachineId = "TidalPress",
		QuestSetId = "SummerQuests",
		TournamentId = "SummerSlam",
		DecorationSet = "Summer",
		Variants = { "Infernal" },
		Palette = { Primary = Color3.fromRGB(255, 120, 60), Secondary = Color3.fromRGB(40, 220, 255) },
		LightingOverride = { ClockTime = 18.5, ColorTint = Color3.fromRGB(255, 240, 225) },
	},
	{
		Id = "Halloween",
		DisplayName = "Haunted Foundry",
		Tagline = "The arena is haunted. Mutations creep in more often.",
		Start = { Month = 10, Day = 10 },
		End = { Month = 11, Day = 3 },
		Priority = 10,
		ReturnPolicy = "Returning",
		CurrencyId = "Candy",
		ShopId = "HalloweenShop",
		MachineId = "CursedCrucible",
		QuestSetId = "HalloweenQuests",
		LeaderboardId = "HalloweenCandy",
		BossId = "PhantomForgemaster",
		DecorationSet = "Halloween",
		Variants = { "Phantom" },
		Palette = { Primary = Color3.fromRGB(255, 120, 20), Secondary = Color3.fromRGB(120, 40, 200) },
		LightingOverride = { ClockTime = 0.5, Ambient = Color3.fromRGB(60, 30, 80), ColorTint = Color3.fromRGB(255, 225, 200) },
		Particle = { Kind = "Motes", Color = Color3.fromRGB(255, 140, 40), Rate = 10 },
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 1.25 } },
	},
	-- Template for a one-time milestone event. Copy, set the dates and Year, and set
	-- Id to something unique like "Anniversary2027".
	-- {
	-- 	Id = "Anniversary2027", DisplayName = "IRONCLASH: Year One", Tagline = "...",
	-- 	Start = { Month = 7, Day = 1 }, End = { Month = 7, Day = 14 }, Year = 2027,
	-- 	Priority = 30, ReturnPolicy = "Exclusive", DecorationSet = "Anniversary",
	-- 	Palette = { Primary = Color3.fromRGB(255, 200, 40), Secondary = Color3.fromRGB(40, 170, 255) },
	-- },
} :: { SeasonDef }

function Seasons.Get(id: string): SeasonDef?
	for _, def in Seasons.List do
		if def.Id == id then
			return def
		end
	end
	return nil
end

return Seasons
