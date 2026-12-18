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
	ReducedMotion = { Type = "boolean", Default = false },
	ShowClickNumbers = { Type = "boolean", Default = true },
}
