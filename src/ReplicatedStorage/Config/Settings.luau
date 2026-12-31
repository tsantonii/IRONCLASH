--!strict
--[[
	Settings
	Owner: Person 1 (Core). Person 3 may propose new settings for their UI.

	Player-editable settings. The client may set ONLY these keys, only to values
	matching the spec (SettingsService validates). Adding a key = add it here.
]]

return {
	SoundEffects = { Type = "boolean", Default = true },
	Music = { Type = "boolean", Default = true },
	MusicVolume = { Type = "number", Min = 0, Max = 1, Default = 0.5 },
	EffectsVolume = { Type = "number", Min = 0, Max = 1, Default = 0.8 }, -- sound effects (off with SoundEffects)
	Crowd = { Type = "boolean", Default = true }, -- the crowd's murmur and cheering
	CrowdVolume = { Type = "number", Min = 0, Max = 1, Default = 0.5 },
	ReducedMotion = { Type = "boolean", Default = false },
	CameraShake = { Type = "number", Min = 0, Max = 1, Default = 1 }, -- how much the fight camera shakes (0 = not at all)
	ShowClickNumbers = { Type = "boolean", Default = true },
	-- Accessibility: the server clicks for the player (Config.Click.AutoClick). Saved, but each
	-- session switches off after AutoClick.MaxSessionSeconds and must be turned on again.
	AutoClick = { Type = "boolean", Default = false },
	-- Set to true when the player finishes or skips the tutorial (Person 3's UI). Not shown on the
	-- Settings screen. Players may set it themselves: skipping is always allowed, so it unlocks nothing.
	TutorialDone = { Type = "boolean", Default = false },
}
