--!strict
--[[
	Config.World.Weather
	Owner: Person 3 (World, UI and Events)

	Global weather definitions. The server (WorldEventService) picks the
	weather; the client (WeatherPresenter) shows it.

	`Modifiers` only DECLARE what a weather boosts. Person 1 (RNG), Person 2
	(combat) and Person 4 (economy) apply them. See SHARED_CONTRACTS.md 9.
	Numbers are placeholders for balancing.
]]

export type WeatherDef = {
	Id: string,
	DisplayName: string,
	Description: string, -- one line shown in the announcement and the events screen
	Weight: number, -- chance to be picked relative to the others (0 = never random)
	DurationMin: number, -- seconds
	DurationMax: number,
	-- Core event modifiers (SHARED_CONTRACTS.md section 8): Kind is one of Config.Inventory.ModifierKinds
	-- (Luck, ClickScrap, MutationChance, AutoScavenge), Mode "Add" or "Multiply", Value within
	-- Config.Inventory.ModifierLimits. WorldEventService pushes them into EventModifierService.
	Modifiers: { { Kind: string, Mode: string, Value: number } },
	Presentation: {
		Ambient: Color3,
		OutdoorAmbient: Color3,
		Brightness: number,
		ClockTime: number,
		FogColor: Color3,
		AtmosphereDensity: number,
		AtmosphereColor: Color3,
		AtmosphereDecay: Color3,
		ColorTint: Color3, -- ColorCorrection tint
		Saturation: number,
		Contrast: number,
		Particle: {
			Kind: string, -- "Snow" | "Sparks" | "Dust" | "Motes" | "None"
			Color: Color3,
			Rate: number, -- particles per second at normal quality
		}?,
		Lightning: boolean?, -- random screen-wide flashes
		AudioAsset: string?, -- ambience loop, "rbxassetid://..."; nil until audio is chosen
		Accent: Color3, -- banner/accent colour
	},
}

local Weather = {}

Weather.CheckInterval = 30 -- seconds between scheduler ticks
Weather.ClearMin = 8 * 60 -- clear skies between weathers
Weather.ClearMax = 15 * 60

-- The default look, used between weathers.
Weather.Clear = {
	Id = "Clear",
	DisplayName = "Clear Skies",
	Description = "Normal workshop conditions.",
	Weight = 0,
	DurationMin = 0,
	DurationMax = 0,
	Modifiers = {},
	Presentation = {
		Ambient = Color3.fromRGB(98, 100, 106),
		OutdoorAmbient = Color3.fromRGB(138, 140, 146),
		Brightness = 2.2,
		ClockTime = 15.6,
		FogColor = Color3.fromRGB(40, 44, 54),
		AtmosphereDensity = 0.3,
		AtmosphereColor = Color3.fromRGB(150, 160, 180),
		AtmosphereDecay = Color3.fromRGB(90, 100, 120),
		ColorTint = Color3.fromRGB(255, 255, 255),
		Saturation = 0.1,
		Contrast = 0.1,
		Accent = Color3.fromRGB(40, 170, 255),
	},
} :: WeatherDef

Weather.List = {
	{
		Id = "ElectricalStorm",
		DisplayName = "Electrical Storm",
		Description = "Lightning charges the workshop. Mutations are 1.5x more likely.",
		Weight = 3,
		DurationMin = 5 * 60,
		DurationMax = 8 * 60,
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 1.5 } },
		Presentation = {
			Ambient = Color3.fromRGB(62, 70, 96),
			OutdoorAmbient = Color3.fromRGB(82, 98, 140),
			Brightness = 1.4,
			ClockTime = 20.5,
			FogColor = Color3.fromRGB(20, 30, 60),
			AtmosphereDensity = 0.45,
			AtmosphereColor = Color3.fromRGB(80, 110, 200),
			AtmosphereDecay = Color3.fromRGB(30, 50, 120),
			ColorTint = Color3.fromRGB(215, 230, 255),
			Saturation = 0.05,
			Contrast = 0.2,
			Particle = { Kind = "Sparks", Color = Color3.fromRGB(120, 210, 255), Rate = 12 },
			Lightning = true,
			Accent = Color3.fromRGB(80, 200, 255),
		},
	},
	{
		Id = "Blizzard",
		DisplayName = "Blizzard",
		Description = "Snow and frost sweep in. +0.25 luck on every discovery.",
		Weight = 3,
		DurationMin = 5 * 60,
		DurationMax = 8 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Add", Value = 0.25 } },
		Presentation = {
			Ambient = Color3.fromRGB(120, 140, 170),
			OutdoorAmbient = Color3.fromRGB(170, 190, 220),
			Brightness = 1.6,
			ClockTime = 14,
			FogColor = Color3.fromRGB(200, 215, 235),
			AtmosphereDensity = 0.55,
			AtmosphereColor = Color3.fromRGB(220, 235, 255),
			AtmosphereDecay = Color3.fromRGB(170, 190, 220),
			ColorTint = Color3.fromRGB(225, 240, 255),
			Saturation = -0.15,
			Contrast = 0.05,
			Particle = { Kind = "Snow", Color = Color3.fromRGB(255, 255, 255), Rate = 60 },
			Accent = Color3.fromRGB(160, 230, 255),
		},
	},
	{
		Id = "RadiationLeak",
		DisplayName = "Radiation Leak",
		Description = "A reactor is leaking. Mutations are 2x more likely.",
		Weight = 2,
		DurationMin = 4 * 60,
		DurationMax = 6 * 60,
		Modifiers = { { Kind = "MutationChance", Mode = "Multiply", Value = 2 } },
		Presentation = {
			Ambient = Color3.fromRGB(50, 80, 40),
			OutdoorAmbient = Color3.fromRGB(80, 120, 60),
			Brightness = 1.4,
			ClockTime = 18,
			FogColor = Color3.fromRGB(60, 100, 40),
			AtmosphereDensity = 0.5,
			AtmosphereColor = Color3.fromRGB(140, 220, 80),
			AtmosphereDecay = Color3.fromRGB(60, 140, 30),
			ColorTint = Color3.fromRGB(220, 255, 200),
			Saturation = 0.15,
			Contrast = 0.15,
			Particle = { Kind = "Motes", Color = Color3.fromRGB(150, 255, 70), Rate = 20 },
			Accent = Color3.fromRGB(140, 255, 60),
		},
	},
	{
		Id = "GoldenAtmosphere",
		DisplayName = "Golden Atmosphere",
		Description = "The air shimmers gold. 1.5x scrap from clicking.",
		Weight = 1,
		DurationMin = 3 * 60,
		DurationMax = 5 * 60,
		Modifiers = { { Kind = "ClickScrap", Mode = "Multiply", Value = 1.5 } },
		Presentation = {
			Ambient = Color3.fromRGB(110, 85, 40),
			OutdoorAmbient = Color3.fromRGB(170, 130, 60),
			Brightness = 2.4,
			ClockTime = 17.8,
			FogColor = Color3.fromRGB(120, 90, 40),
			AtmosphereDensity = 0.4,
			AtmosphereColor = Color3.fromRGB(255, 210, 120),
			AtmosphereDecay = Color3.fromRGB(200, 140, 50),
			ColorTint = Color3.fromRGB(255, 240, 205),
			Saturation = 0.2,
			Contrast = 0.1,
			Particle = { Kind = "Motes", Color = Color3.fromRGB(255, 215, 80), Rate = 25 },
			Accent = Color3.fromRGB(255, 200, 40),
		},
	},
	{
		Id = "VoidDistortion",
		DisplayName = "Void Distortion",
		Description = "Reality bends purple and black. +0.5 luck on every discovery.",
		Weight = 1,
		DurationMin = 3 * 60,
		DurationMax = 5 * 60,
		Modifiers = { { Kind = "Luck", Mode = "Add", Value = 0.5 } },
		Presentation = {
			Ambient = Color3.fromRGB(72, 52, 96),
			OutdoorAmbient = Color3.fromRGB(96, 68, 128),
			Brightness = 1.2,
			ClockTime = 0,
			FogColor = Color3.fromRGB(20, 5, 35),
			AtmosphereDensity = 0.6,
			AtmosphereColor = Color3.fromRGB(120, 50, 200),
			AtmosphereDecay = Color3.fromRGB(30, 0, 60),
			ColorTint = Color3.fromRGB(230, 210, 255),
			Saturation = -0.05,
			Contrast = 0.25,
			Particle = { Kind = "Motes", Color = Color3.fromRGB(160, 70, 255), Rate = 30 },
			Accent = Color3.fromRGB(150, 70, 255),
		},
	},
} :: { WeatherDef }

function Weather.Get(id: string): WeatherDef?
	if id == Weather.Clear.Id then
		return Weather.Clear
	end
	for _, def in Weather.List do
		if def.Id == id then
			return def
		end
	end
	return nil
end

return Weather
