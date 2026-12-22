--!strict
--[[
	Config.World.Theme
	Owner: Person 3 (World, UI and Events)

	The IRONCLASH visual identity: colours, fonts, rarity presentation and
	mutation/variant presentation. UI and effects read from here only, so the
	look can be tuned without touching code.

	Rarity and variant ids must match what the backend sends. Ids not listed
	here fall back to `Theme.FallbackRarity` / no variant effect, so a new
	backend rarity never breaks the UI.
]]

local Theme = {}

-- Core palette: industrial dark metal + electric accents.
Theme.Palette = {
	Steel900 = Color3.fromRGB(14, 16, 20), -- deepest background
	Steel800 = Color3.fromRGB(24, 27, 33), -- panels
	Steel700 = Color3.fromRGB(36, 41, 50), -- raised panels, buttons
	Steel600 = Color3.fromRGB(56, 63, 76), -- borders
	Steel400 = Color3.fromRGB(122, 132, 150), -- muted text
	White = Color3.fromRGB(240, 244, 250), -- main text
	ElectricBlue = Color3.fromRGB(40, 170, 255), -- primary accent
	NeonOrange = Color3.fromRGB(255, 128, 32), -- call to action
	EnergyPurple = Color3.fromRGB(150, 80, 255),
	WarningRed = Color3.fromRGB(235, 50, 60),
	SuccessGreen = Color3.fromRGB(60, 220, 120),
	Gold = Color3.fromRGB(255, 200, 40),
}

Theme.Fonts = {
	Display = Enum.Font.GothamBlack, -- titles, big numbers
	Heading = Enum.Font.GothamBold,
	Body = Enum.Font.GothamMedium,
}

-- Base text sizes at 1x UI scale. The settings screen scales all of them.
Theme.TextSize = {
	Huge = 44,
	Title = 30,
	Heading = 22,
	Body = 17,
	Small = 14,
}

Theme.Corner = 10 -- px corner radius for panels
Theme.TweenFast = 0.15
Theme.TweenNormal = 0.25

export type RarityStyle = {
	Order: number, -- sort order, higher = rarer
	Color: Color3, -- main colour (text, borders)
	Gradient: { Color3 }?, -- 2+ colours for a gradient instead of a flat colour
	Animated: boolean?, -- gradient rotates (prismatic tiers)
	Tier: number, -- reveal tier, 1..6 (see Reveal below)
}

-- Rarities. Person 2's contract proposes Common..Mythic. Divine, Celestial,
-- Secret and Exclusive come from the Person 3 brief and are styled here in
-- case the team adopts them; unused entries cost nothing.
Theme.Rarities = {
	Common = { Order = 1, Color = Color3.fromRGB(170, 178, 190), Tier = 1 },
	Uncommon = { Order = 2, Color = Color3.fromRGB(90, 220, 110), Tier = 1 },
	Rare = { Order = 3, Color = Color3.fromRGB(40, 150, 255), Tier = 2 },
	Epic = { Order = 4, Color = Color3.fromRGB(170, 80, 255), Tier = 3 },
	Legendary = {
		Order = 5,
		Color = Color3.fromRGB(255, 190, 30),
		Gradient = { Color3.fromRGB(255, 230, 120), Color3.fromRGB(255, 150, 20) },
		Tier = 4,
	},
	Exotic = {
		Order = 6,
		Color = Color3.fromRGB(190, 255, 60),
		Gradient = { Color3.fromRGB(235, 255, 120), Color3.fromRGB(90, 210, 40) },
		Tier = 4,
	},
	Mythic = {
		Order = 7,
		Color = Color3.fromRGB(255, 60, 90),
		Gradient = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 40, 180) },
		Tier = 5,
	},
	Divine = {
		Order = 8,
		Color = Color3.fromRGB(255, 250, 215),
		Gradient = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 255, 255) },
		Animated = true,
		Tier = 6,
	},
	Celestial = {
		Order = 9,
		Color = Color3.fromRGB(140, 200, 255),
		Gradient = {
			Color3.fromRGB(60, 30, 140),
			Color3.fromRGB(80, 180, 255),
			Color3.fromRGB(255, 120, 240),
			Color3.fromRGB(60, 30, 140),
		},
		Animated = true,
		Tier = 6,
	},
	Relic = {
		Order = 10,
		Color = Color3.fromRGB(255, 120, 50),
		Gradient = { Color3.fromRGB(255, 190, 110), Color3.fromRGB(190, 60, 20), Color3.fromRGB(255, 190, 110) },
		Animated = true,
		Tier = 6,
	},
	Seasonal = {
		Order = 11,
		Color = Color3.fromRGB(90, 255, 225),
		Gradient = { Color3.fromRGB(120, 255, 230), Color3.fromRGB(90, 150, 255), Color3.fromRGB(255, 130, 200) },
		Animated = true,
		Tier = 6,
	},
	Ascendant = {
		Order = 12,
		Color = Color3.fromRGB(255, 190, 240),
		Gradient = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 150, 235), Color3.fromRGB(150, 215, 255), Color3.fromRGB(255, 255, 255) },
		Animated = true,
		Tier = 6,
	},
	Primordial = {
		Order = 14,
		Color = Color3.fromRGB(60, 255, 140),
		Gradient = { Color3.fromRGB(4, 48, 26), Color3.fromRGB(60, 255, 140), Color3.fromRGB(255, 232, 100), Color3.fromRGB(4, 48, 26) },
		Animated = true,
		Tier = 6,
	},
	Secret = {
		Order = 13,
		Color = Color3.fromRGB(20, 20, 24),
		Gradient = { Color3.fromRGB(10, 10, 12), Color3.fromRGB(255, 40, 60), Color3.fromRGB(10, 10, 12) },
		Animated = true,
		Tier = 6,
	},
	Exclusive = {
		Order = 15,
		Color = Color3.fromRGB(255, 140, 40),
		Gradient = { Color3.fromRGB(255, 80, 20), Color3.fromRGB(255, 220, 60), Color3.fromRGB(40, 170, 255) },
		Animated = true,
		Tier = 6,
	},
} :: { [string]: RarityStyle }

Theme.FallbackRarity = Theme.Rarities.Common

export type RevealTier = {
	Suspense: number, -- seconds of capsule shake before the reveal
	Flash: number, -- 0..1 screen flash strength
	Rays: number, -- number of light rays behind the item (0 = none)
	Particles: number, -- sparks in the burst
	Shake: number, -- capsule shake strength in px
	Hold: number, -- seconds the result card stays before it can be skipped
}

-- Reveal intensity by tier. Suspense depends ONLY on the real result the
-- server sent: there are no fake-outs where a capsule looks better than
-- what was actually awarded.
Theme.Reveal = {
	[1] = { Suspense = 0.35, Flash = 0, Rays = 0, Particles = 6, Shake = 2, Hold = 0.4 },
	[2] = { Suspense = 0.6, Flash = 0.15, Rays = 6, Particles = 14, Shake = 4, Hold = 0.6 },
	[3] = { Suspense = 0.9, Flash = 0.3, Rays = 8, Particles = 22, Shake = 6, Hold = 0.8 },
	[4] = { Suspense = 1.3, Flash = 0.55, Rays = 12, Particles = 34, Shake = 9, Hold = 1.2 },
	[5] = { Suspense = 1.7, Flash = 0.75, Rays = 16, Particles = 46, Shake = 12, Hold = 1.6 },
	[6] = { Suspense = 2.2, Flash = 0.95, Rays = 20, Particles = 60, Shake = 15, Hold = 2.0 },
} :: { [number]: RevealTier }

export type VariantStyle = {
	DisplayName: string,
	Color: Color3,
	Gradient: { Color3 }?,
	Animated: boolean?,
	Particle: Color3?, -- spark colour in reveals and inspection
	Tag: string, -- short label shown on item cards
}

-- Looks for Core's component Mutation ids (Config.Mutations) and non-standard
-- Variant ids (Config.Components). An item shows its mutation if it has one,
-- else its variant; "Standard" has no look. Ids must match Core's exactly.
Theme.Variants = {
	-- Mutations
	Overclocked = {
		DisplayName = "Overclocked",
		Color = Color3.fromRGB(80, 200, 255),
		Gradient = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(40, 150, 255) },
		Particle = Color3.fromRGB(120, 220, 255),
		Tag = "OVERCLOCK",
	},
	Galvanized = {
		DisplayName = "Galvanized",
		Color = Color3.fromRGB(150, 230, 200),
		Gradient = { Color3.fromRGB(230, 245, 240), Color3.fromRGB(90, 170, 150) },
		Particle = Color3.fromRGB(190, 240, 220),
		Tag = "GALV",
	},
	Corrupted = {
		DisplayName = "Corrupted",
		Color = Color3.fromRGB(200, 20, 60),
		Gradient = { Color3.fromRGB(40, 0, 10), Color3.fromRGB(230, 30, 70) },
		Particle = Color3.fromRGB(200, 20, 60),
		Tag = "CORRUPT",
	},
	Prismatic = {
		DisplayName = "Prismatic",
		Color = Color3.fromRGB(255, 255, 255),
		Gradient = {
			Color3.fromRGB(255, 60, 60),
			Color3.fromRGB(255, 220, 40),
			Color3.fromRGB(60, 255, 120),
			Color3.fromRGB(40, 160, 255),
			Color3.fromRGB(200, 60, 255),
		},
		Animated = true,
		Particle = Color3.fromRGB(255, 255, 255),
		Tag = "PRISM",
	},
	Glitched = {
		DisplayName = "Glitched",
		Color = Color3.fromRGB(0, 255, 200),
		Gradient = { Color3.fromRGB(255, 0, 200), Color3.fromRGB(0, 255, 200) },
		Animated = true,
		Particle = Color3.fromRGB(0, 255, 200),
		Tag = "GLITCH",
	},
	Molten = {
		DisplayName = "Molten",
		Color = Color3.fromRGB(255, 104, 24),
		Gradient = { Color3.fromRGB(255, 226, 110), Color3.fromRGB(226, 40, 0) },
		Particle = Color3.fromRGB(255, 130, 40),
		Tag = "MOLTEN",
	},
	Cryogenic = {
		DisplayName = "Cryogenic",
		Color = Color3.fromRGB(150, 226, 255),
		Gradient = { Color3.fromRGB(245, 253, 255), Color3.fromRGB(70, 170, 235) },
		Particle = Color3.fromRGB(200, 240, 255),
		Tag = "CRYO",
	},
	Voltaic = {
		DisplayName = "Voltaic",
		Color = Color3.fromRGB(255, 236, 70),
		Gradient = { Color3.fromRGB(255, 255, 210), Color3.fromRGB(255, 196, 0) },
		Particle = Color3.fromRGB(255, 244, 130),
		Tag = "VOLT",
	},
	Irradiated = {
		DisplayName = "Irradiated",
		Color = Color3.fromRGB(150, 255, 40),
		Gradient = { Color3.fromRGB(220, 255, 90), Color3.fromRGB(50, 170, 10) },
		Animated = true,
		Particle = Color3.fromRGB(170, 255, 60),
		Tag = "RAD",
	},
	Voidtouched = {
		DisplayName = "Voidtouched",
		Color = Color3.fromRGB(150, 90, 255),
		Gradient = { Color3.fromRGB(24, 4, 60), Color3.fromRGB(150, 80, 255), Color3.fromRGB(24, 4, 60) },
		Animated = true,
		Particle = Color3.fromRGB(150, 90, 255),
		Tag = "VOID",
	},
	Radiant = {
		DisplayName = "Radiant",
		Color = Color3.fromRGB(255, 240, 180),
		Gradient = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 214, 90), Color3.fromRGB(255, 255, 255) },
		Animated = true,
		Particle = Color3.fromRGB(255, 246, 200),
		Tag = "RADIANT",
	},
	-- Variants
	Weathered = {
		DisplayName = "Weathered",
		Color = Color3.fromRGB(190, 140, 90),
		Tag = "WEATHERED",
	},
	Chrome = {
		DisplayName = "Chrome",
		Color = Color3.fromRGB(225, 235, 245),
		Gradient = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(140, 155, 175) },
		Particle = Color3.fromRGB(230, 240, 255),
		Tag = "CHROME",
	},
	Carbon = {
		DisplayName = "Carbon",
		Color = Color3.fromRGB(120, 126, 138),
		Gradient = { Color3.fromRGB(170, 176, 190), Color3.fromRGB(64, 68, 78) },
		Tag = "CARBON",
	},
	Neon = {
		DisplayName = "Neon",
		Color = Color3.fromRGB(90, 255, 170),
		Gradient = { Color3.fromRGB(90, 255, 170), Color3.fromRGB(60, 200, 255) },
		Particle = Color3.fromRGB(120, 255, 200),
		Tag = "NEON",
	},
	Gilded = {
		DisplayName = "Gilded",
		Color = Color3.fromRGB(255, 205, 80),
		Gradient = { Color3.fromRGB(255, 240, 170), Color3.fromRGB(214, 146, 30) },
		Animated = true,
		Particle = Color3.fromRGB(255, 220, 110),
		Tag = "GILDED",
	},
	Founders = {
		DisplayName = "Founders'",
		Color = Color3.fromRGB(255, 170, 60),
		Gradient = { Color3.fromRGB(255, 220, 90), Color3.fromRGB(40, 170, 255) },
		Particle = Color3.fromRGB(255, 220, 90),
		Tag = "FOUNDER",
	},
	Warlord = {
		DisplayName = "Warlord",
		Color = Color3.fromRGB(230, 70, 50),
		Gradient = { Color3.fromRGB(255, 120, 70), Color3.fromRGB(110, 14, 20) },
		Particle = Color3.fromRGB(255, 100, 60),
		Tag = "WARLORD",
	},
	-- Seasonal looks (Config.Components.EventVariants)
	Frozen = {
		DisplayName = "Frozen",
		Color = Color3.fromRGB(150, 225, 255),
		Gradient = { Color3.fromRGB(240, 252, 255), Color3.fromRGB(90, 180, 255) },
		Animated = true,
		Particle = Color3.fromRGB(200, 240, 255),
		Tag = "FROZEN",
	},
	Phantom = {
		DisplayName = "Phantom",
		Color = Color3.fromRGB(180, 110, 255),
		Gradient = { Color3.fromRGB(210, 170, 255), Color3.fromRGB(90, 30, 170) },
		Animated = true,
		Particle = Color3.fromRGB(190, 130, 255),
		Tag = "PHANTOM",
	},
	Infernal = {
		DisplayName = "Infernal",
		Color = Color3.fromRGB(255, 110, 40),
		Gradient = { Color3.fromRGB(255, 220, 90), Color3.fromRGB(230, 40, 20) },
		Animated = true,
		Particle = Color3.fromRGB(255, 140, 50),
		Tag = "INFERNAL",
	},
	Pixelated = {
		DisplayName = "Pixelated",
		Color = Color3.fromRGB(0, 255, 200),
		Gradient = { Color3.fromRGB(0, 255, 200), Color3.fromRGB(255, 0, 200) },
		Animated = true,
		Particle = Color3.fromRGB(255, 80, 220),
		Tag = "PIXEL",
	},
	Overgrown = {
		DisplayName = "Overgrown",
		Color = Color3.fromRGB(130, 230, 110),
		Gradient = { Color3.fromRGB(190, 255, 150), Color3.fromRGB(50, 150, 60) },
		Particle = Color3.fromRGB(170, 255, 130),
		Tag = "OVERGROWN",
	},
	Lovestruck = {
		DisplayName = "Lovestruck",
		Color = Color3.fromRGB(255, 110, 160),
		Gradient = { Color3.fromRGB(255, 200, 220), Color3.fromRGB(240, 50, 110) },
		Particle = Color3.fromRGB(255, 130, 180),
		Tag = "LOVE",
	},
} :: { [string]: VariantStyle }

function Theme.GetRarity(rarity: string?): RarityStyle
	return (rarity and Theme.Rarities[rarity]) or Theme.FallbackRarity
end

function Theme.GetVariant(variant: string?): VariantStyle?
	return variant and Theme.Variants[variant] or nil
end

return Theme
