--!strict
--[[
	WeatherPresenter (client)
	Owner: Person 3 (World, UI and Events)

	Shows the current weather and season. Purely visual and local:
	  - Lighting, Atmosphere and a ColorCorrection effect tween between presets
	  - one particle emitter that follows the camera (snow, sparks, motes)
	  - lightning flashes (skipped when "Reduce effects" is on)
	  - parts tagged "WeatherAccent" (machine lights, signs) take the weather's accent colour
	  - optional ambience loop through the Audio API (AudioPlayer -> Wire -> AudioDeviceOutput)

	Priority: active weather > season LightingOverride > Clear preset.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Settings = require(UI.Lib.Settings)
local WorldState = require(UI.Lib.WorldState)
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))

local Weather = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Weather")) :: any

local WeatherPresenter = {}

local TRANSITION = 4 -- seconds to blend between looks
local ACCENT_TAG = "WeatherAccent"
local DEFAULT_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local atmosphere: Atmosphere
local correction: ColorCorrectionEffect
local emitterPart: Part
local emitter: ParticleEmitter
local audioPlayer: AudioPlayer
local currentKey = ""
local lightningOn = false
local currentAccent = Color3.fromRGB(40, 170, 255)
local followConn: RBXScriptConnection? = nil
local wind: Sound? = nil
local clock = Instance.new("NumberValue") -- the hour being blended to; may run past 24 or below 0

local function tween(inst: Instance, goal: { [string]: any }, t: number?)
	TweenService:Create(inst, TweenInfo.new(t or TRANSITION, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goal):Play()
end

local function setup()
	clock.Value = Lighting.ClockTime
	clock.Changed:Connect(function(hour)
		Lighting.ClockTime = hour % 24
	end)
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Parent = Lighting
	local cc = Lighting:FindFirstChild("IRONCLASH_Weather")
	if not (cc and cc:IsA("ColorCorrectionEffect")) then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "IRONCLASH_Weather"
		cc.Parent = Lighting
	end
	correction = cc :: ColorCorrectionEffect

	-- Particles come from a box above the camera. Parented to the camera so only this player sees it.
	emitterPart = Instance.new("Part")
	emitterPart.Name = "IRONCLASH_WeatherEmitter"
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.Transparency = 1
	emitterPart.Size = Vector3.new(90, 1, 90)
	emitterPart.Parent = workspace.CurrentCamera
	emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Texture = DEFAULT_TEXTURE
	emitter.LightEmission = 0.6
	emitter.Parent = emitterPart

	audioPlayer = Instance.new("AudioPlayer")
	audioPlayer.Looping = true
	audioPlayer.Parent = SoundService
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = SoundService
	local wire = Instance.new("Wire")
	wire.SourceInstance = audioPlayer
	wire.TargetInstance = output
	wire.Parent = audioPlayer
end

local function followCamera()
	if followConn then
		return
	end
	followConn = RunService.RenderStepped:Connect(function()
		if not emitter.Enabled then
			if followConn then
				followConn:Disconnect()
				followConn = nil
			end
			return
		end
		local cam = workspace.CurrentCamera
		if cam then
			if emitterPart.Parent ~= cam then
				emitterPart.Parent = cam
			end
			emitterPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 25, 0))
		end
	end)
end

local function setParticles(p: any)
	if not p or p.Kind == "None" or not Settings.Get("WeatherParticles") then
		emitter.Enabled = false
		return
	end
	local reduce = Settings.Get("ReduceEffects")
	emitter.Texture = p.Texture or DEFAULT_TEXTURE
	emitter.Color = ColorSequence.new(p.Color)
	emitter.Rate = if reduce then p.Rate * 0.3 else p.Rate
	-- Falling streaks (Rain, Meteors) turn along their path; everything else faces the camera.
	local streak = p.Kind == "Rain" or p.Kind == "Meteors"
	emitter.Orientation = if streak then Enum.ParticleOrientation.VelocityParallel else Enum.ParticleOrientation.FacingCamera
	emitter.Squash = NumberSequence.new(if streak then -3 else 0)
	if p.Kind == "Snow" then
		emitter.Lifetime = NumberRange.new(5, 7)
		emitter.Speed = NumberRange.new(2, 4)
		emitter.Acceleration = Vector3.new(1.5, -6, 0)
		emitter.Size = NumberSequence.new(0.35)
		emitter.SpreadAngle = Vector2.new(30, 30)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 0.2
	elseif p.Kind == "Sparks" then
		emitter.Lifetime = NumberRange.new(0.6, 1.2)
		emitter.Speed = NumberRange.new(20, 30)
		emitter.Acceleration = Vector3.new(0, -30, 0)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		emitter.SpreadAngle = Vector2.new(15, 15)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 1
	elseif p.Kind == "Rain" then
		emitter.Lifetime = NumberRange.new(0.7, 0.9)
		emitter.Speed = NumberRange.new(48, 60)
		emitter.Acceleration = Vector3.new(3, -20, 0)
		emitter.Size = NumberSequence.new(0.45)
		emitter.SpreadAngle = Vector2.new(2, 2)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 0.7
	elseif p.Kind == "Meteors" then
		emitter.Lifetime = NumberRange.new(0.9, 1.3)
		emitter.Speed = NumberRange.new(34, 52)
		emitter.Acceleration = Vector3.new(26, -18, 8)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.2) })
		emitter.SpreadAngle = Vector2.new(8, 8)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 1
	elseif p.Kind == "Dust" then -- low and fast, blown sideways
		emitter.Lifetime = NumberRange.new(2, 3.5)
		emitter.Speed = NumberRange.new(6, 12)
		emitter.Acceleration = Vector3.new(12, -4, 3)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.4) })
		emitter.SpreadAngle = Vector2.new(60, 60)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 0.1
	else -- Motes: slow floating glow
		emitter.Lifetime = NumberRange.new(6, 9)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.Acceleration = Vector3.new(0, -0.5, 0)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.4), NumberSequenceKeypoint.new(1, 0) })
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LightEmission = 0.8
	end
	emitter.Enabled = true
	followCamera()
end

-- Glowing trims carry a Glow attribute (0..1): how bright that piece may be, so accents stay accents.
local function accentFor(inst: Instance, color: Color3): Color3
	local glow = inst:GetAttribute("Glow")
	if inst:IsA("BasePart") and type(glow) == "number" then
		return Color3.new(color.R * glow, color.G * glow, color.B * glow)
	end
	return color
end

local function setAccent(color: Color3)
	currentAccent = color
	for _, inst in CollectionService:GetTagged(ACCENT_TAG) do
		if inst:IsA("BasePart") then
			tween(inst, { Color = accentFor(inst, color) }, 2)
		elseif inst:IsA("Light") then
			tween(inst, { Color = color }, 2)
		end
	end
end

local function lightningLoop()
	if lightningOn then
		return
	end
	lightningOn = true
	task.spawn(function()
		while lightningOn do
			task.wait(3 + math.random() * 6)
			if not lightningOn then
				break
			end
			if not Settings.Get("ReduceEffects") then
				-- A soft double flash, kept well short of full white for comfort.
				correction.Brightness = 0.35
				tween(correction, { Brightness = 0 }, 0.25)
				task.wait(0.12)
				correction.Brightness = 0.2
				tween(correction, { Brightness = 0 }, 0.4)
			end
		end
	end)
end

local function setAudio(asset: string?)
	if not asset or asset == "" then
		audioPlayer:Stop()
		audioPlayer.Asset = ""
		return
	end
	if audioPlayer.Asset ~= asset then
		audioPlayer.Asset = asset
		audioPlayer.Volume = Settings.Volumes().Effects * 0.6
		audioPlayer:Play()
	end
end

local function apply(snapshot: WorldState.Snapshot)
	local weatherDef = snapshot.Weather.Def
	local season = snapshot.Season and snapshot.Season.Def
	local key = snapshot.Weather.Id .. "|" .. (if season then season.Id else "")
	if key == currentKey then
		return
	end
	currentKey = key

	local p = weatherDef.Presentation
	local base = Weather.Clear.Presentation
	local isClear = snapshot.Weather.Id == Weather.Clear.Id
	local override = if isClear and season then season.LightingOverride else nil

	tween(Lighting, {
		Ambient = (override and override.Ambient) or p.Ambient,
		OutdoorAmbient = p.OutdoorAmbient,
		Brightness = p.Brightness,
		FogColor = p.FogColor,
	})
	-- The shorter way round the clock: from afternoon to midnight is forward, not back through the morning.
	local hour = (override and override.ClockTime) or p.ClockTime
	clock.Value = Lighting.ClockTime
	tween(clock, { Value = clock.Value + (hour - clock.Value + 12) % 24 - 12 })
	tween(atmosphere, {
		Density = p.AtmosphereDensity,
		Color = p.AtmosphereColor,
		Decay = p.AtmosphereDecay,
	})
	tween(correction, {
		TintColor = (override and override.ColorTint) or p.ColorTint or base.ColorTint,
		Saturation = p.Saturation,
		Contrast = p.Contrast,
	})

	setParticles(p.Particle or (if isClear and season then season.Particle else nil))
	setAccent(if isClear and season then season.Palette.Primary else p.Accent)
	setAudio(p.AudioAsset)
	-- Wind whenever snow falls: a breeze in the winter season, a gale in a blizzard.
	local particle = p.Particle or (if isClear and season then season.Particle else nil)
	local snowing = particle ~= nil and particle.Kind == "Snow"
	if snowing and wind == nil then
		wind = SoundKit.Loop("WindLoop", SoundService)
	end
	if wind then
		wind.Volume = if p.Particle then 0.5 else 0.16
		if snowing then
			wind:Play()
		else
			wind:Stop()
		end
	end

	if p.Lightning then
		lightningLoop()
	else
		lightningOn = false
	end
end

function WeatherPresenter.Init()
	setup()
	apply(WorldState.Get())
	WorldState.Changed:Connect(apply)
	CollectionService:GetInstanceAddedSignal(ACCENT_TAG):Connect(function(inst)
		if inst:IsA("BasePart") or inst:IsA("Light") then
			(inst :: any).Color = accentFor(inst, currentAccent)
		end
	end)
	Settings.Changed:Connect(function(k)
		if k == "WeatherParticles" or k == "ReduceEffects" then
			currentKey = "" -- force re-apply
			apply(WorldState.Get())
		elseif k == "EffectsVolume" or k == "SoundEffects" then
			audioPlayer.Volume = Settings.Volumes().Effects * 0.6
		end
	end)
end

return WeatherPresenter
