--!strict
--[[
	Settings (client)
	Owner: Person 3 (World, UI and Events)

	Player display and sound preferences. The ones in SAVED are kept by Core (Config.Settings, saved with the
	player); the others last for this session. Settings.Connect() loads the saved ones and keeps SoundKit's
	volumes in step; UIMain calls it once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Settings = {}

local values: { [string]: any } = {
	ReduceEffects = false, -- fewer particles, no screen shake/rays, no animated gradients
	CameraShake = 1, -- 0 | 0.5 | 1: the fight camera
	TextSize = "Medium", -- "Small" | "Medium" | "Large"
	WeatherParticles = true,
	Music = true,
	MusicVolume = 0.5, -- 0..1
	SoundEffects = true,
	EffectsVolume = 0.8, -- 0..1
	Crowd = true,
	CrowdVolume = 0.5, -- 0..1
}

-- Here -> Core's saved setting.
local SAVED = {
	ReduceEffects = "ReducedMotion",
	CameraShake = "CameraShake",
	Music = "Music",
	MusicVolume = "MusicVolume",
	SoundEffects = "SoundEffects",
	EffectsVolume = "EffectsVolume",
	Crowd = "Crowd",
	CrowdVolume = "CrowdVolume",
}
Settings.SAVED = SAVED

local changed = Instance.new("BindableEvent")
Settings.Changed = changed.Event -- (key, value)

local CoreClient: any = nil
local SoundKit: any = nil
local pending: { [string]: any } = {}

function Settings.Get(key: string): any
	return values[key]
end

-- The volumes the player hears: a switched-off kind is silent whatever its slider says.
function Settings.Volumes(): { Music: number, Effects: number, Crowd: number }
	return {
		Music = if values.Music then values.MusicVolume else 0,
		Effects = if values.SoundEffects then values.EffectsVolume else 0,
		Crowd = if values.Crowd then values.CrowdVolume else 0,
	}
end

local function put(key: string, value: any): boolean
	if values[key] == value then
		return false
	end
	values[key] = value
	if SoundKit then
		SoundKit.SetVolumes(Settings.Volumes())
	end
	changed:Fire(key, value)
	return true
end

function Settings.Set(key: string, value: any)
	if not put(key, value) or not SAVED[key] or not CoreClient then
		return
	end
	-- Save the last value only, shortly after the player stops changing it.
	local first = pending[key] == nil
	pending[key] = value
	if first then
		task.delay(0.6, function()
			local last = pending[key]
			pending[key] = nil
			local reply = CoreClient.SetSetting(SAVED[key], last)
			if not reply.ok then
				warn("[Settings] " .. key .. " not saved: " .. tostring(reply.err))
			end
		end)
	end
end

local function load(saved: any)
	if type(saved) ~= "table" then
		return
	end
	for key, id in SAVED do
		if saved[id] ~= nil and pending[key] == nil then
			put(key, saved[id])
		end
	end
end

function Settings.Connect()
	if CoreClient then
		return
	end
	SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))
	CoreClient = require(ReplicatedStorage.Shared:WaitForChild("CoreClient"))
	SoundKit.SetVolumes(Settings.Volumes())
	CoreClient.Ready:Connect(function(profile)
		load(profile.Settings)
	end)
	CoreClient.DataChanged:Connect(function(area, snapshot)
		if area == "Settings" then
			load(snapshot)
		end
	end)
	local profile = CoreClient.GetProfile()
	if profile then
		load(profile.Settings)
	end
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