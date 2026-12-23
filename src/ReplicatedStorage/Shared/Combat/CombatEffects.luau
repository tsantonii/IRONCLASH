--!strict
-- CombatEffects
-- Owner: Person 2 (Combat). Client-only visuals.
--
-- Pooled, cheap combat effects. Everything is reused (no Instance churn per punch) and kept readable:
-- short bursts, no full-screen flashes.
--   Sparks(position, color, amount)      a burst of sparks (abilities, KO)
--   HitSparks(position, direction, power, tint?, scale?)   where a punch lands, different every time (HitSparks)
--   Shockwave(position, color, size)     expanding ring (Titan Punch, EMP, KO)
--   Number(position, text, color, big)   floating damage / DODGE / BLOCK text
--   Aura(rig, color, seconds)            glow around a robot (abilities, mechanics)
--   Fire(rig, seconds)                   burning (Inferno Drive)
--   Shake(intensity) / ShakeOffset(dt)   camera shake, read by the presenter's camera
--   Kick(direction, studs) / KickOffset(dt)   the camera is knocked one way and swings back (world space)
--   ShakeScale                           0..1, the player's own setting for both
--   Dust(position, amount, scale?)       off the floor: a heavy foot, a falling robot
--   Sound(id, position?)                 plays a Config/Sounds name or a sound id (nothing if it is empty)
--   Destroy()

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local HitSparks = require(script.Parent.HitSparks)
local SoundKit = require(script.Parent.Parent.SoundKit)

local CombatEffects = {}
CombatEffects.__index = CombatEffects

local NUMBER_POOL = 24
local RING_POOL = 6

local function anchoredPart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Parent = parent
	return part
end

function CombatEffects.new(parent: Instance?)
	local self = setmetatable({}, CombatEffects)
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "CombatEffects"
	self.Folder.Parent = parent or workspace

	-- One emitter part for all sparks: moved to the impact point, then Emit(n).
	self._sparkPart = anchoredPart("Sparks", self.Folder)
	local attachment = Instance.new("Attachment")
	attachment.Parent = self._sparkPart
	local sparks = Instance.new("ParticleEmitter")
	sparks.Enabled = false
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(0.15, 0.35)
	sparks.Speed = NumberRange.new(18, 34)
	sparks.SpreadAngle = Vector2.new(70, 70)
	sparks.Drag = 6
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Parent = attachment
	self._sparks = sparks
	local flash = Instance.new("PointLight")
	flash.Range = 10
	flash.Brightness = 0
	flash.Parent = self._sparkPart
	self._flash = flash

	self._rings = {}
	for i = 1, RING_POOL do
		local ring = Instance.new("Part")
		ring.Name = "Ring" .. i
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Transparency = 1
		ring.Size = Vector3.new(0.3, 1, 1)
		ring.Parent = self.Folder
		table.insert(self._rings, ring)
	end
	self._ringNext = 1

	self._numbers = {}
	for i = 1, NUMBER_POOL do
		local holder = anchoredPart("Number" .. i, self.Folder)
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(160, 48)
		gui.AlwaysOnTop = true
		gui.LightInfluence = 0
		gui.Enabled = false
		gui.Adornee = holder
		gui.Parent = holder
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextStrokeTransparency = 0.2
		label.Parent = gui
		table.insert(self._numbers, { Part = holder, Gui = gui, Label = label })
	end
	self._numberNext = 1

	local dustPart = anchoredPart("Dust", self.Folder)
	local dust = Instance.new("ParticleEmitter")
	dust.Enabled = false
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 184, 172))
	dust.Lifetime = NumberRange.new(0.4, 0.9)
	dust.Drag = 3
	dust.SpreadAngle = Vector2.new(82, 82)
	dust.Rotation = NumberRange.new(0, 360)
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	dust.Parent = dustPart
	self._dustPart, self._dust = dustPart, dust
	self.ShakeScale = 1
	self._kick, self._kickV = Vector3.zero, Vector3.zero

	self._hits = HitSparks.new(self.Folder)
	self._shake = 0
	self._shakeTime = 0
	self._sounds = {}
	return self
end

function CombatEffects:Sparks(position: Vector3, color: Color3, amount: number?)
	self._sparkPart.Position = position
	self._sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
	self._sparks:Emit(amount or 12)
	self._flash.Color = color
	self._flash.Brightness = 4
	TweenService:Create(self._flash, TweenInfo.new(0.15), { Brightness = 0 }):Play()
end

function CombatEffects:HitSparks(position: Vector3, direction: Vector3, power: number, tint: Color3?, scale: number?, exact: boolean?)
	self._hits.Scale = scale or 1
	self._hits.Calm = self.NoShake == true
	-- Never the same spot on the armour.
	local off = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * (if exact then 0.25 else 0.9) * (scale or 1)
	self._hits:Hit(position + off, direction, power, tint)
end

function CombatEffects:Dust(position: Vector3, amount: number, scale: number?)
	local k = scale or 1
	self._dustPart.Position = position + Vector3.new(0, 0.15, 0)
	self._dust.Speed = NumberRange.new((2 + 4 * amount) * k, (4 + 9 * amount) * k)
	self._dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4 * k), NumberSequenceKeypoint.new(1, (1 + 1.6 * amount) * k) })
	self._dust:Emit(math.max(1, math.floor((2 + 16 * amount) * (if self.NoShake then 0.5 else 1))))
end

function CombatEffects:Shockwave(position: Vector3, color: Color3, size: number?)
	local ring = self._rings[self._ringNext]
	self._ringNext = self._ringNext % #self._rings + 1
	local radius = size or 12
	ring.Color = color
	ring.Size = Vector3.new(0.25, 1, 1)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.1
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.25, radius, radius),
		Transparency = 1,
	}):Play()
end

function CombatEffects:Number(position: Vector3, text: string, color: Color3, big: boolean?)
	local slot = self._numbers[self._numberNext]
	self._numberNext = self._numberNext % #self._numbers + 1
	local jitter = Vector3.new((math.random() - 0.5) * 2, 0, (math.random() - 0.5) * 2)
	slot.Part.Position = position + jitter
	slot.Label.Text = text
	slot.Label.TextColor3 = color
	slot.Label.TextTransparency = 0
	slot.Label.TextStrokeTransparency = 0.2
	slot.Gui.Size = if big then UDim2.fromOffset(220, 66) else UDim2.fromOffset(150, 44)
	slot.Gui.StudsOffset = Vector3.zero
	slot.Gui.Enabled = true
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(slot.Gui, info, { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(slot.Label, TweenInfo.new(0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.5), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
end

-- A Highlight around the robot for a while. Returns a function that ends it early.
function CombatEffects:Aura(rig: any, color: Color3, seconds: number): () -> ()
	local highlight = Instance.new("Highlight")
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = 0.75
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = rig.Model
	highlight.Parent = self.Folder
	rig:SetGlow(color)
	local ended = false
	local function stop()
		if ended then
			return
		end
		ended = true
		if highlight.Parent then
			TweenService:Create(highlight, TweenInfo.new(0.25), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
			Debris:AddItem(highlight, 0.3)
		end
		if rig.Model.Parent then
			rig:SetGlow(nil)
		end
	end
	task.delay(seconds, stop)
	return stop
end

function CombatEffects:Fire(rig: any, seconds: number)
	local torso = rig:GetPart("Torso")
	if torso == nil then
		return
	end
	local fire = Instance.new("Fire")
	fire.Size = 4 * rig.Scale
	fire.Heat = 8
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
	fire.Parent = torso
	task.delay(seconds, function()
		fire.Enabled = false
		Debris:AddItem(fire, 1)
	end)
end

function CombatEffects:Shake(intensity: number)
	if self.NoShake then
		return
	end
	self._shake = math.max(self._shake, intensity)
	self._shakeTime = 0
end

-- Camera offset for this frame; decays quickly.
function CombatEffects:ShakeOffset(dt: number, max: number): Vector3
	if self._shake <= 0.01 then
		self._shake = 0
		return Vector3.zero
	end
	self._shakeTime += dt
	local s = math.min(self._shake, 1) * max * self.ShakeScale
	self._shake *= math.exp(-dt * 7)
	local t = self._shakeTime * 40
	return Vector3.new(math.noise(t, 0.3) * s, math.noise(0.7, t) * s, math.noise(t, t, 0.1) * s * 0.5)
end

function CombatEffects:Kick(direction: Vector3, studs: number)
	if self.NoShake or direction.Magnitude < 1e-3 then
		return
	end
	self._kickV += direction.Unit * studs * 34
	if self._kickV.Magnitude > 40 then
		self._kickV = self._kickV.Unit * 40
	end
end

-- A stiff spring, a little under critical: out, back, and one small swing past. In small steps, so a slow frame can't upset it.
function CombatEffects:KickOffset(dt: number): Vector3
	local left = math.min(dt, 0.1)
	while left > 0 do
		local step = math.min(left, 1 / 120)
		self._kickV += (self._kick * -190 - self._kickV * 17) * step
		self._kick += self._kickV * step
		left -= step
	end
	return self._kick * self.ShakeScale
end

function CombatEffects:Sound(id: string?, position: Vector3?, volume: number?)
	if self.Muted then
		return
	end
	if type(id) ~= "string" or id == "" then
		return
	end
	-- One of the game's own sounds (Config/Sounds), by name.
	if SoundKit.Has(id) then
		SoundKit.Play(id, { Position = position, Volume = volume })
		return
	end
	local holder = if position then anchoredPart("SoundAt", self.Folder) else self.Folder
	if position then
		(holder :: Part).Position = position
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume or 0.8
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(if position then holder else sound, 4)
end

function CombatEffects:Destroy()
	self.Folder:Destroy()
end

return CombatEffects
