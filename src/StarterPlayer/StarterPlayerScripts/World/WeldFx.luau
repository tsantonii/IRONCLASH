--!strict
--[[
	WeldFx
	Owner: Person 3 (World, UI and Events)

	Brings the welding stations (Models tagged "WeldStation", Services/WeldStations) to life on this client:
	  - while someone welds: a flickering blue-white arc, orange sparks that fall and bounce light, drifting
	    smoke, and the welder's own buzz; a bigger burst on each of your own presses
	  - a small sign above each station: whose it is and its level
	  - helper arms that swing over the work, turning rings, and a big burst when a station levels up
	  - the trail to your own station (Station.SetGuide), and other players' upgrade panels switched off
	Reduce effects: a steady arc instead of a flickering one, fewer sparks, no smoke.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Settings = require(UI:WaitForChild("Lib"):WaitForChild("Settings")) :: any
local Station = require(UI.Lib:WaitForChild("Station"))
local WeldMeter = require(UI:WaitForChild("WeldMeter"))
local GameData = require(UI.Lib:WaitForChild("GameData"))
local Ui = require(UI.Lib:WaitForChild("Ui"))
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))
local CoreClient = require(ReplicatedStorage.Shared:WaitForChild("CoreClient"))
local Weld = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Weld"))

local WeldFx = {}

local FAR = 170 -- studs; stations further away rest
local STAND_Z = -0.45 -- where a welder stands, in the station's space (the bench starts at 0.7)
local ARC = Color3.fromRGB(190, 220, 255)
local HOT = Color3.fromRGB(255, 190, 90)

type Fx = {
	Model: Model,
	Point: Attachment,
	Own: boolean,
	Light: PointLight,
	Core: ParticleEmitter,
	Sparks: ParticleEmitter,
	Smoke: ParticleEmitter,
	Hum: Sound?,
	Name: TextLabel,
	Info: TextLabel,
	Arms: { { Model: Model, Rest: CFrame, Phase: number } }, -- Phase runs on, faster while welding, so a change of speed never jumps
	Spinners: { { Model: Model, Rest: CFrame, Speed: number, Angle: number } },
	On: number, -- 0..1, eased
	Kick: number, -- extra light from a press
	Level: number,
}
local stations: { [Model]: Fx } = {}
local levels: { [number]: number } = {} -- owner -> level last seen, so a new look still counts as "levelled up"
local onLevelUp = Instance.new("BindableEvent")
WeldFx.LevelUp = onLevelUp.Event -- (level) your own station was upgraded

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

local function fade(...: { number }): NumberSequence
	local keys = {}
	for _, k in { ... } do
		table.insert(keys, NumberSequenceKeypoint.new(k[1], k[2], k[3] or 0))
	end
	return NumberSequence.new(keys)
end

local function sign(model: Model, own: boolean): (TextLabel, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "StationSign"
	gui.Size = UDim2.fromScale(9, 2)
	gui.StudsOffsetWorldSpace = Vector3.new(0, if (model:GetAttribute("Level") or 1) >= 10 then 10.6 else 8.8, 0)
	gui.MaxDistance = if own then 200 else 75 -- your own reads from anywhere on the plaza
	gui.LightInfluence = 0
	gui.Adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	local function line(y: number, h: number, color: Color3, font: Enum.Font): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.Font = font
		l.TextScaled = true
		l.TextColor3 = color
		l.TextStrokeTransparency = 0.55
		l.Parent = gui
		return l
	end
	local name = line(0, 0.52, if own then Ui.P.Gold else Ui.P.White, Enum.Font.GothamBlack)
	local info = line(0.54, 0.42, Ui.P.White, Enum.Font.GothamBold)
	gui.Parent = model
	return name, info
end

local function drawSign(fx: Fx)
	local m = fx.Model
	local level = m:GetAttribute("Level") or 1
	fx.Name.Text = if fx.Own then "YOUR STATION" else string.upper(tostring(m:GetAttribute("OwnerName") or "")) .. "'S STATION"
	fx.Info.Text = "Level " .. level .. " · " .. (if Weld.Levels[level] then Weld.Levels[level].Name else "")
end

-- A press, a crit or a new level.
local function burst(fx: Fx, sparks: number, kick: number)
	if Settings.Get("ReduceEffects") then
		sparks, kick = math.ceil(sparks / 3), kick * 0.3
	end
	fx.Sparks:Emit(sparks)
	fx.Kick = math.max(fx.Kick, kick)
end

local function levelChanged(fx: Fx)
	local owner = fx.Model:GetAttribute("OwnerId") :: number
	local level = fx.Model:GetAttribute("Level") or 1
	local before = levels[owner]
	levels[owner] = level
	if before and level > before then
		burst(fx, 140, 6)
		task.delay(0.25, burst, fx, 60, 3)
		SoundKit.Play("BuildDone", { Position = fx.Point.WorldPosition, Volume = if fx.Own then 1 else 0.4 })
		if fx.Own then
			onLevelUp:Fire(level)
		end
	end
	drawSign(fx)
end

local function add(inst: Instance)
	if not inst:IsA("Model") or stations[inst] then
		return
	end
	local model = inst
	local point = model:FindFirstChild("WeldPoint", true) or model:WaitForChild("Work", 20) and model:FindFirstChild("WeldPoint", true)
	if not (point and point:IsA("Attachment")) or model.Parent == nil then
		return
	end
	local own = model:GetAttribute("OwnerId") == (Players.LocalPlayer :: Player).UserId
	local light = Instance.new("PointLight")
	light.Color = ARC
	light.Range = 13
	light.Brightness = 0
	light.Shadows = false
	light.Parent = point
	local name, info = sign(model, own)
	local fx: Fx = {
		Model = model,
		Point = point,
		Own = own,
		Light = light,
		Core = emitter(point, {
			Name = "Arc", Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(ARC), LightEmission = 1, LightInfluence = 0,
			Lifetime = NumberRange.new(0.05, 0.11), Rate = 34, Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360),
			Size = fade({ 0, 0.55, 0.2 }, { 1, 0.15 }), Transparency = fade({ 0, 0.1 }, { 1, 0.7 }),
		}),
		Sparks = emitter(point, {
			Name = "Sparks", Texture = "rbxasset://textures/particles/sparkles_main.dds", LightEmission = 1, LightInfluence = 0,
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 200)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 160, 60)), ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 50, 15)) }),
			Lifetime = NumberRange.new(0.35, 0.95), Rate = 26, Speed = NumberRange.new(5, 14), SpreadAngle = Vector2.new(75, 75), Acceleration = Vector3.new(0, -34, 0), Drag = 1.2,
			Size = fade({ 0, 0.13, 0.05 }, { 0.7, 0.08 }, { 1, 0 }), Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = fade({ 0, 1.6 }, { 1, 0.6 }), EmissionDirection = Enum.NormalId.Top,
		}),
		Smoke = emitter(point, {
			Name = "Smoke", Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(196, 206, 224)), LightEmission = 0.1, LightInfluence = 0.7,
			Lifetime = NumberRange.new(2, 3.4), Rate = 5, Speed = NumberRange.new(1.4, 2.4), SpreadAngle = Vector2.new(14, 14), Acceleration = Vector3.new(0.4, 0.8, 0),
			RotSpeed = NumberRange.new(-20, 20), Rotation = NumberRange.new(0, 360), Size = fade({ 0, 0.4 }, { 1, 3.2, 0.6 }), Transparency = fade({ 0, 1 }, { 0.15, 0.78 }, { 1, 1 }),
		}),
		Hum = SoundKit.Loop("WeldLoop", point, 1),
		Name = name,
		Info = info,
		Arms = {},
		Spinners = {},
		On = 0,
		Kick = 0,
		Level = 0,
	}
	for i, d in model:GetDescendants() do
		if d:IsA("Model") and d.Name == "HelperArm" then
			table.insert(fx.Arms, { Model = d, Rest = d:GetPivot(), Phase = i * 1.9 })
		elseif d:IsA("Model") and d.Name == "Spinner" then
			table.insert(fx.Spinners, { Model = d, Rest = d:GetPivot(), Speed = if #fx.Spinners == 0 then 0.9 else -1.4, Angle = 0 })
		elseif d:IsA("ProximityPrompt") and not own then
			d.Enabled = false
		end
	end
	stations[model] = fx
	levelChanged(fx)
	model:GetAttributeChangedSignal("Level"):Connect(function()
		levelChanged(fx)
	end)
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local reduce = Settings.Get("ReduceEffects")
	local t = os.clock()
	for model, fx in stations do
		if model.Parent == nil then
			stations[model] = nil
			continue
		end
		local near = (fx.Point.WorldPosition - eye).Magnitude < FAR
		if fx.Own then
			(fx.Name.Parent :: BillboardGui).Enabled = model:GetAttribute("Welding") ~= true -- the sign has done its work
		end
		local on = near and model:GetAttribute("Welding") == true
		fx.On += ((if on then 1 else 0) - fx.On) * (1 - math.exp(-dt * 12))
		fx.Kick *= math.exp(-dt * 9)
		fx.Core.Enabled = on
		fx.Sparks.Enabled = on
		-- Your own arc runs hotter as the button's heat builds up.
		local heat = if fx.Own then WeldMeter.Heat() else 0
		fx.Sparks.Rate = if reduce then 8 else 26 + 26 * heat
		fx.Light.Color = ARC:Lerp(HOT, heat * 0.6)
		fx.Smoke.Enabled = on and not reduce
		local flicker = if reduce then 0.75 else 0.62 + 0.38 * math.noise(t * 17, fx.Point.WorldPosition.X)
		fx.Light.Brightness = fx.On * 1.9 * flicker + fx.Kick
		local hum = fx.Hum
		if hum then
			if on and not hum.Playing then
				hum:Play()
			elseif not on and hum.Playing and fx.On < 0.05 then
				hum:Stop()
			end
		end
		if near then
			for _, s in fx.Spinners do
				s.Angle = (s.Angle + dt * s.Speed * (1 + fx.On)) % (2 * math.pi)
				s.Model:PivotTo(s.Rest * CFrame.Angles(0, s.Angle, 0))
			end
		end
		if near and #fx.Arms > 0 then
			for _, arm in fx.Arms do
				arm.Phase = (arm.Phase + dt * (0.5 + fx.On * 0.9)) % (2 * math.pi)
				local swing = if reduce then 0 else math.sin(arm.Phase) * math.rad(9 + 13 * fx.On)
				arm.Model:PivotTo(arm.Rest * CFrame.Angles(0, swing, 0))
			end
		end
	end
end

----------------------------------------------------------------------
-- Your own character: turn to the work, and the trail that leads there
----------------------------------------------------------------------

local trail: { Beam: Beam, From: Attachment, To: Attachment }? = nil

local function guide(root: BasePart, target: Vector3)
	local g = trail
	if g == nil or g.Beam.Parent == nil then
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		to.Parent = workspace.Terrain
		local beam = Instance.new("Beam")
		beam.Name = "StationTrail"
		beam.Attachment0, beam.Attachment1 = from, to
		beam.FaceCamera = true
		beam.Width0, beam.Width1 = 0.6, 1.4
		beam.Color = ColorSequence.new(Ui.P.NeonOrange, Ui.P.Gold)
		beam.LightEmission = 0.4
		beam.Transparency = fade({ 0, 0.6 }, { 0.2, 0.25 }, { 1, 0.1 })
		beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = 3
		beam.TextureSpeed = 1.4
		beam.Segments = 20
		beam.Parent = workspace.Terrain
		g = { Beam = beam, From = from, To = to }
		trail = g
	end
	local live = g :: { Beam: Beam, From: Attachment, To: Attachment }
	if live.From.Parent ~= root then
		live.From.Parent = root
		live.From.Position = Vector3.new(0, -1.5, 0)
	end
	live.To.WorldPosition = target
	live.Beam.Enabled = true
end

local function own(dt: number)
	local character = (Players.LocalPlayer :: Player).Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local mine = Station.Mine()
	if not (root and humanoid and mine) then
		if trail then
			trail.Beam.Enabled = false
		end
		return
	end
	local frame = mine:GetPivot()
	if Station.IsWelding() then
		if trail then
			trail.Beam.Enabled = false
		end
		-- Standing still: step up to the bench and turn to the work (the station's +Z), smoothly.
		if humanoid.MoveDirection.Magnitude < 0.05 and humanoid.FloorMaterial ~= Enum.Material.Air then
			local wanted = -frame.LookVector
			local look = root.CFrame.LookVector
			local spot = frame:PointToWorldSpace(Vector3.new(0, 0, STAND_Z))
			local there = Vector3.new(spot.X, root.Position.Y, spot.Z)
			if look:Dot(wanted) < 0.999 or (there - root.Position).Magnitude > 0.05 then
				local cf = CFrame.lookAlong(there, wanted)
				root.CFrame = root.CFrame:Lerp(cf, 1 - math.exp(-dt * 7))
			end
		end
	elseif Station.Guide then
		guide(root, frame:PointToWorldSpace(Vector3.new(0, 1, -2.2)))
	elseif trail then
		trail.Beam.Enabled = false
	end
end

function WeldFx.Init()
	Station.Init()
	for _, m in CollectionService:GetTagged("WeldStation") do
		task.spawn(add, m)
	end
	CollectionService:GetInstanceAddedSignal("WeldStation"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("WeldStation"):Connect(function(m)
		stations[m :: Model] = nil
	end)
	-- Your presses answer at once; the Scrap itself is whatever the server pays.
	CoreClient.Clicked:Connect(function()
		local fx = Station.Mine() and stations[Station.Mine() :: Model]
		if fx then
			burst(fx, 9, 1.4)
			SoundKit.Play("WeldTap", { Position = fx.Point.WorldPosition })
		end
	end)
	local overcharged = false
	GameData.ClickConfirmed:Connect(function(result)
		local fx = Station.Mine() and stations[Station.Mine() :: Model]
		if fx and type(result) == "table" and result.Overcharged and not overcharged then
			burst(fx, 60, 4) -- the heat is full
		end
		overcharged = type(result) == "table" and result.Overcharged == true
		if fx and type(result) == "table" and result.Crit then
			burst(fx, 34, 2.4)
			SoundKit.Play("WeldCrit", { Position = fx.Point.WorldPosition })
		end
	end)
	Station.Changed:Connect(function()
		if Station.IsWelding() then
			SoundKit.Play("GearOn")
		end
	end)
	RunService.RenderStepped:Connect(step)
	RunService.Heartbeat:Connect(own) -- with the physics: it moves the character
	task.spawn(function()
		while true do
			task.wait(1)
			for _, fx in stations do
				drawSign(fx)
			end
		end
	end)
end

return WeldFx