--!strict
--[[
	SoundKit
	Owner: Person 3 (World, UI and Events). CLIENT-ONLY.

	Plays the sounds and music of Config/Sounds by name:
	  SoundKit.Play(name, { Position?, Parent?, Volume?, Pitch? })   one shot; with Position it comes from there
	  SoundKit.Loop(name, parent, volume?) -> Sound?                 a loop on a part or attachment (nil if there is no file yet)
	  SoundKit.Music("Hub" | "Fight" | nil)                          crossfades to a track
	  SoundKit.SetVolumes({ Music?, Effects?, Crowd? })              0..1, from the player's settings
	  SoundKit.Group("Crowd") -> SoundGroup                          for sounds someone plays themselves
	  SoundKit.Has(name) -> boolean

	A sound whose sheet isn't uploaded yet uses its stand-in (Config.Sounds.Fallback). A name nobody knows
	is ignored, so a missing sound never breaks the thing that wanted to play it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Config = ReplicatedStorage:WaitForChild("Config")
local Sounds = require(Config:WaitForChild("Sounds"))
local Regions = require(Config:WaitForChild("SoundRegions"))

local SoundKit = {}

export type Options = { Position: Vector3?, Parent: Instance?, Volume: number?, Pitch: number? }

local MAX_VOICES = 28 -- one-shots at the same time; more would only be noise
local voices = 0
local lastTake: { [string]: number } = {}
local lastPlayed: { [string]: number } = {}

local function group(name: string): SoundGroup
	local g = SoundService:FindFirstChild("IRONCLASH_" .. name)
	if not (g and g:IsA("SoundGroup")) then
		local new = Instance.new("SoundGroup")
		new.Name = "IRONCLASH_" .. name
		new.Volume = if name == "Music" then 0.5 else 0.8
		new.Parent = SoundService
		return new
	end
	return g
end

SoundKit.Group = group

function SoundKit.SetVolumes(v: { Music: number?, Effects: number?, Crowd: number? })
	if v.Crowd then
		group("Crowd").Volume = math.clamp(v.Crowd, 0, 1)
	end
	if v.Music then
		group("Music").Volume = math.clamp(v.Music, 0, 1)
	end
	if v.Effects then
		group("Effects").Volume = math.clamp(v.Effects, 0, 1)
	end
end

-- A take of `name` ("Jab" -> "Jab3"), never the last one again.
function SoundKit._take(name: string): string
	local takes = Sounds.Takes[name]
	if not takes then
		return name
	end
	local i = math.random(1, #takes)
	if i == lastTake[name] then
		i = i % #takes + 1
	end
	lastTake[name] = i
	return takes[i]
end

function SoundKit.Has(name: any): boolean
	return type(name) == "string" and (Sounds.Takes[name] ~= nil or Regions[name] ~= nil or Sounds.Fallback[name] ~= nil or Sounds.Library[name] ~= nil)
end

local function sheetId(region: any): string?
	local id = region and Sounds.Sheets[region.Sheet]
	return if type(id) == "string" and id ~= "" then id else nil
end

local function hold(opts: Options): Instance
	if opts.Parent then
		return opts.Parent
	elseif opts.Position then
		local at = Instance.new("Attachment")
		at.Name = "SoundAt"
		at.Position = opts.Position
		at.Parent = workspace.Terrain
		return at
	end
	return SoundService
end

local function start(sound: Sound, holder: Instance, opts: Options, seconds: number, own: boolean)
	sound.SoundGroup = group("Effects")
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 14
	sound.RollOffMaxDistance = 130
	sound.Parent = holder
	voices += 1
	sound:Play()
	Debris:AddItem(if own and holder.Name == "SoundAt" then holder else sound, seconds)
	task.delay(seconds, function()
		voices -= 1
	end)
end

function SoundKit.Play(name: string, options: Options?)
	local opts: Options = options or {}
	if not SoundKit.Has(name) or voices >= MAX_VOICES then
		return
	end
	-- The same sound twice in one frame is just a louder, uglier one.
	local now = os.clock()
	if now - (lastPlayed[name] or -1) < 0.03 then
		return
	end
	lastPlayed[name] = now
	local pitch = (opts.Pitch or 1) * (if Sounds.Tuned[name] then 1 else 1 + (math.random() * 2 - 1) * Sounds.PitchSpread)
	local volume = (opts.Volume or 1) * (Sounds.Volume[name] or Sounds.DefaultVolume)
	local region = Regions[SoundKit._take(name)]
	local id = sheetId(region)
	local holder = hold(opts)
	if region and id then
		local s = Instance.new("Sound")
		s.Name = name
		s.SoundId = id
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(region.Start, region.Stop)
		s.PlaybackSpeed = pitch
		s.Volume = volume
		start(s, holder, opts, (region.Stop - region.Start) / pitch + 0.6, true)
		return
	end
	local library = Sounds.Library[name]
	if library then
		for i, layer in library do
			local function play()
				if holder.Parent == nil then
					return
				end
				local s = Instance.new("Sound")
				s.Name = name
				s.SoundId = layer[1]
				s.PlaybackSpeed = layer[2] * pitch
				s.Volume = layer[3] * volume
				start(s, holder, opts, 2.4, i == #library)
			end
			if layer[4] then
				task.delay(layer[4], play)
			else
				play()
			end
		end
		return
	end
	local layers = Sounds.Fallback[name] or {}
	for i, layer in layers do
		local function play()
			if holder.Parent == nil then
				return
			end
			local s = Instance.new("Sound")
			s.Name = name
			s.SoundId = Sounds.FallbackFiles .. layer[1]
			s.PlaybackSpeed = layer[2] * pitch
			s.Volume = layer[3] * volume
			start(s, holder, opts, 1.6, i == #layers)
		end
		if layer[4] then
			task.delay(layer[4], play)
		else
			play()
		end
	end
end

function SoundKit.Loop(name: string, parent: Instance, volume: number?): Sound?
	local region = Regions[name]
	local id = sheetId(region)
	if not (region and id) then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(region.Start, region.Stop)
	s.LoopRegion = NumberRange.new(region.Start, region.Stop)
	s.Looped = true
	s.Volume = (volume or 1) * (Sounds.Volume[name] or Sounds.DefaultVolume)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 8
	s.RollOffMaxDistance = 70
	s.SoundGroup = group("Effects")
	s.Parent = parent
	return s
end

local track: string? = nil
local playing: Sound? = nil

function SoundKit.Music(name: string?)
	if name == track then
		return
	end
	track = name
	local fade = TweenInfo.new(Sounds.MusicFade, Enum.EasingStyle.Sine)
	local old = playing
	playing = nil
	if old then
		TweenService:Create(old, fade, { Volume = 0 }):Play()
		Debris:AddItem(old, Sounds.MusicFade + 0.1)
	end
	local def = name and (Sounds.Music :: any)[name]
	local id = def and Sounds.Sheets[def.Sheet]
	if not def then
		return
	end
	local list = Sounds.Playlists[name :: string]
	local at = 0
	if not id or id == "" then
		if not list or #list == 0 then
			return
		end
		at = math.random(#list)
		id = list[at]
	end
	local s = Instance.new("Sound")
	s.Name = "Music" .. (name :: string)
	s.SoundId = id
	s.Looped = at == 0 or #list == 1
	s.Volume = 0
	s.SoundGroup = group("Music")
	-- The next track of the playlist; a track that can't be played is skipped after a moment.
	s.Ended:Connect(function()
		if playing == s then
			at = at % #list + 1
			s.SoundId = list[at]
			s.TimePosition = 0
			s:Play()
		end
	end)
	s.Parent = SoundService
	s:Play()
	TweenService:Create(s, fade, { Volume = def.Volume }):Play()
	playing = s
end

return SoundKit