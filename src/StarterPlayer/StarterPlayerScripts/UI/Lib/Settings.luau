--!strict
--[[
	Settings (client)
	Owner: Person 3 (World, UI and Events)

	Player display preferences. Kept for this session only. Saving them needs
	a "Settings" area in player data (to propose to Person 1). Until then,
	they reset when the player rejoins.
]]

local Settings = {}

local values: { [string]: any } = {
	ReduceEffects = false, -- fewer particles, no screen shake/rays, no animated gradients
	TextSize = "Medium", -- "Small" | "Medium" | "Large"
	WeatherParticles = true,
	AmbienceVolume = 0.6, -- 0..1
}

local changed = Instance.new("BindableEvent")
Settings.Changed = changed.Event -- (key, value)

function Settings.Get(key: string): any
	return values[key]
end

function Settings.Set(key: string, value: any)
	if values[key] == value then
		return
	end
	values[key] = value
	changed:Fire(key, value)
end

function Settings.TextScale(): number
	local size = values.TextSize
	if size == "Small" then
		return 0.9
	elseif size == "Large" then
		return 1.2
	end
	return 1
end

return Settings
