--!strict
-- HitSparks
-- Owner: Person 2 (Combat). Client-only visuals.
--
-- The sparks where a punch lands. No two hits look alike: each one picks a style (never the last one again) and
-- its own size, spread, tilt and heat, and a harder hit throws more, bigger and faster sparks.
--
--   local sparks = HitSparks.new(parent, scale?)
--   sparks:Hit(position, direction, power, tint?)   direction = the way the punch travels, power 0..1
--   sparks:Destroy()
--   HitSparks.roll(rng, last, power) -> Look        what a hit will look like (pure, for tests)
--
-- Everything is reused: SETS hits can be in the air at once.

local TweenService = game:GetService("TweenService")

local HitSparks = {}
HitSparks.__index = HitSparks

local SETS = 5
local FILES = "rbxasset://textures/particles/"
local WHITE = Color3.new(1, 1, 1)

-- How hot the metal is: from a dull glow to white.
local HEATS = {
	{ Color3.fromRGB(255, 176, 70), Color3.fromRGB(226, 74, 20) },
	{ Color3.fromRGB(255, 214, 120), Color3.fromRGB(255, 130, 40) },
	{ Color3.fromRGB(255, 240, 190), Color3.fromRGB(255, 176, 70) },
	{ Color3.fromRGB(255, 252, 240), Color3.fromRGB(255, 210, 130) },
}

-- Streaks = long sparks, Specks = small ones, Star = one flash in the middle. Amounts at full power.
-- Spread in degrees, Lift = how much they fly up rather than on, Fall = gravity.
local STYLES = {
	{ Name = "Spray", Streaks = 16, Specks = 5, Star = 0, Spread = 28, Lift = 0.3, Speed = 30, Fall = 30, Life = 0.32 },
	{ Name = "Burst", Streaks = 9, Specks = 14, Star = 1, Spread = 180, Lift = 0, Speed = 22, Fall = 12, Life = 0.26 },
	{ Name = "Shower", Streaks = 7, Specks = 16, Star = 0, Spread = 50, Lift = 1.6, Speed = 17, Fall = 58, Life = 0.6 },
	{ Name = "Flash", Streaks = 4, Specks = 6, Star = 2, Spread = 90, Lift = 0.4, Speed = 18, Fall = 20, Life = 0.24 },
	{ Name = "Scrape", Streaks = 20, Specks = 0, Star = 0, Spread = 11, Lift = 0.8, Speed = 38, Fall = 44, Life = 0.36 },
	{ Name = "Crackle", Streaks = 0, Specks = 24, Star = 1, Spread = 120, Lift = 0.5, Speed = 13, Fall = 6, Life = 0.42 },
}
HitSparks.Styles = STYLES

export type Look = { Style: number, Size: number, Heat: number, Amount: number, Speed: number, Tilt: number, Roll: number }

function HitSparks.roll(rng: Random, last: number?, power: number): Look
	local style = rng:NextInteger(1, if last then #STYLES - 1 else #STYLES)
	if last and style >= last then
		style += 1
	end
	local p = math.clamp(power, 0, 1)
	return {
		Style = style,
		Size = (0.6 + 0.6 * p) * rng:NextNumber(0.7, 1.35),
		Heat = math.clamp(math.floor(rng:NextNumber(0.6, 2.6) + p * 2), 1, #HEATS),
		Amount = (0.3 + 0.7 * p) * rng:NextNumber(0.75, 1.3),
		Speed = (0.75 + 0.45 * p) * rng:NextNumber(0.8, 1.25),
		Tilt = rng:NextNumber(-32, 32),
		Roll = rng:NextNumber(-24, 24),
	}
end

local function emitter(parent: Instance, name: string, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Texture = FILES .. texture
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Parent = parent
	return e
end

function HitSparks.new(parent: Instance, scale: number?)
	local self = setmetatable({}, HitSparks)
	self.Scale = scale or 1
	self.Calm = false -- fewer sparks and no light (reduced motion)
	self._rng = Random.new()
	self._last = nil :: number?
	self._next = 1
	self._sets = {}
	local part = Instance.new("Part")
	part.Name = "HitSparks"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.identity
	part.Parent = parent
	self._part = part
	for i = 1, SETS do
		local at = Instance.new("Attachment")
		at.Name = "Set" .. i
		at.Parent = part
		local streaks = emitter(at, "Streaks", "sparkles_main.dds")
		streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
		streaks.Drag = 3
		local specks = emitter(at, "Specks", "sparkles_main.dds")
		specks.Drag = 2
		specks.Rotation = NumberRange.new(0, 360)
		local star = emitter(at, "Star", "sparkles_main.dds")
		star.Speed = NumberRange.new(0, 0)
		star.Rotation = NumberRange.new(0, 360)
		local light = Instance.new("PointLight")
		light.Brightness = 0
		light.Parent = at
		self._sets[i] = { At = at, Streaks = streaks, Specks = specks, Star = star, Light = light }
	end
	return self
end

function HitSparks:Hit(position: Vector3, direction: Vector3, power: number, tint: Color3?)
	local rng: Random = self._rng
	local look = HitSparks.roll(rng, self._last, power)
	self._last = look.Style
	local style = STYLES[look.Style]
	local set = self._sets[self._next]
	self._next = self._next % SETS + 1
	local s = self.Scale
	local size = look.Size * s

	-- They leave the way the punch travels, tilted a little differently every time.
	local along = if direction.Magnitude > 1e-3 then direction.Unit else Vector3.zAxis
	local side = along:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local out = (along + Vector3.yAxis * style.Lift).Unit
	out = (CFrame.fromAxisAngle(Vector3.yAxis, math.rad(look.Tilt)) * CFrame.fromAxisAngle(side, math.rad(look.Roll))):VectorToWorldSpace(out)
	set.At.WorldCFrame = CFrame.lookAt(position, position + out) * CFrame.Angles(math.rad(-90), 0, 0) -- emitters send along Y

	local heat = HEATS[look.Heat]
	local hot, cool = heat[1], heat[2]
	if tint then
		hot, cool = hot:Lerp(tint, 0.45), cool:Lerp(tint, 0.7)
	end
	local color = ColorSequence.new(hot:Lerp(WHITE, 0.4), cool)
	local spread = Vector2.new(style.Spread, style.Spread)
	local amount = look.Amount * (if self.Calm then 0.4 else 1)
	local speed = style.Speed * look.Speed * s

	local streaks, specks, star = set.Streaks, set.Specks, set.Star
	streaks.Color, specks.Color, star.Color = color, color, color
	streaks.SpreadAngle, specks.SpreadAngle = spread, spread
	streaks.Speed = NumberRange.new(speed * 0.55, speed * 1.2)
	specks.Speed = NumberRange.new(speed * 0.2, speed * 0.8)
	local fall = Vector3.new(0, -style.Fall * s, 0)
	streaks.Acceleration, specks.Acceleration = fall, fall
	streaks.Lifetime = NumberRange.new(style.Life * 0.5, style.Life * 1.1)
	specks.Lifetime = NumberRange.new(style.Life * 0.6, style.Life * 1.5)
	streaks.Squash = NumberSequence.new(rng:NextNumber(1.6, 2.6))
	streaks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.42 * size, 0.2 * size), NumberSequenceKeypoint.new(1, 0) })
	specks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3 * size, 0.16 * size), NumberSequenceKeypoint.new(1, 0) })
	star.Lifetime = NumberRange.new(0.07, 0.14)
	star.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9 * size), NumberSequenceKeypoint.new(0.35, 2.6 * size, 0.6 * size), NumberSequenceKeypoint.new(1, 0) })
	if style.Streaks > 0 then
		streaks:Emit(math.max(2, math.floor(style.Streaks * amount + 0.5)))
	end
	if style.Specks > 0 then
		specks:Emit(math.max(2, math.floor(style.Specks * amount + 0.5)))
	end
	if style.Star > 0 then
		star:Emit(style.Star)
	end
	if not self.Calm then
		set.Light.Color = hot
		set.Light.Range = 7 * size
		set.Light.Brightness = 1 + 2.5 * math.clamp(power, 0, 1) * look.Amount
		TweenService:Create(set.Light, TweenInfo.new(0.1 + 0.08 * look.Size), { Brightness = 0 }):Play()
	end
end

function HitSparks:Destroy()
	self._part:Destroy()
end

return HitSparks
