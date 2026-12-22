--!strict
-- VersusIntro
-- Owner: Person 2 (Combat). Client-only: the versus screen that opens your own fights.
--
-- Two slanted halves close over the screen, one in each corner's colour, with both robots on them, their names and
-- their power. "VS" lands in the middle, then the halves part and the ring is there. With Reduced Motion nothing
-- slides or bounces: the same picture fades in and out.
--
--   VersusIntro.Play({ Title, Boss?, Calm?, A = Side, B = Side })   returns at once
--     Side = { Name, Sub, Color, Visual, Tint? }   Visual: what RobotRig draws
--   VersusIntro.CoverSeconds   after this long the screen is covered: swap what is behind it then
--   VersusIntro.OpenAt         the halves start to part; OpenAt + OpenSeconds: they are gone

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RobotRig = require(script.Parent.RobotRig) :: any

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local CENTER = Vector2.new(0.5, 0.5)

local VersusIntro = { CoverSeconds = 0.34, OpenAt = 1.85, OpenSeconds = 0.4 }

local LEAN = 10 -- degrees the cut between the halves leans
local SLAM = 0.34 -- when VS lands

local function make(class: string, props: { [string]: any }): any
	local inst = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end

local function easeOut(a: number): number
	return 1 - (1 - math.clamp(a, 0, 1)) ^ 3
end

local function easeIn(a: number): number
	return math.clamp(a, 0, 1) ^ 3
end

-- Far enough away for the whole robot (its modelled body can arrive while the intro is on screen).
local function aim(camera: Camera, rig: any)
	local k = rig.ViewScale
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 4.3, -11) * k, Vector3.new(0, 3.7, 0) * k)
end

-- One robot from the knees up, turned a little toward the other.
local function portrait(root: Instance, side: any, turn: number): (ViewportFrame, any)
	local view = make("ViewportFrame", { Name = "Robot", BackgroundTransparency = 1, AnchorPoint = CENTER, Ambient = rgb(150, 150, 170), LightColor = rgb(255, 250, 240), LightDirection = Vector3.new(turn * 1.2, -1, 1.2), ZIndex = 4, Parent = root })
	local camera = make("Camera", { FieldOfView = 34, Parent = view })
	view.CurrentCamera = camera
	local rig = RobotRig.new(side.Visual, { Scale = 1, Tint = side.Tint, Name = "Versus", Parent = view, Direct = true, Wait = true })
	rig:SetBase(CFrame.Angles(0, turn, 0))
	rig:Step(0)
	aim(camera, rig)
	return view, rig
end

function VersusIntro.Play(info: any): ScreenGui?
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local old = playerGui:FindFirstChild("VersusIntro")
	if old then
		old:Destroy()
	end
	local calm = info.Calm == true
	local gui = make("ScreenGui", { Name = "VersusIntro", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 90, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	-- Calm fades the whole picture at once; otherwise a plain frame, which can shake.
	local root = make(if calm then "CanvasGroup" else "Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	if calm then
		root.GroupTransparency = 1
	end

	local sides = {}
	for i, key in { "A", "B" } do
		local side = info[key]
		local dir = if i == 1 then -1 else 1
		local color: Color3 = side.Color
		local half = make("Frame", { Name = "Half" .. key, AnchorPoint = CENTER, BackgroundColor3 = WHITE, BorderSizePixel = 0, Rotation = LEAN, ZIndex = 1, Parent = root })
		local deep, bright = color:Lerp(rgb(10, 10, 24), 0.82), color:Lerp(rgb(10, 10, 24), 0.25)
		make("UIGradient", { Color = ColorSequence.new(if i == 1 then deep else bright, if i == 1 then bright else deep), Parent = half })
		-- A few thin lines run across it.
		local lines = {}
		for k = 1, if calm then 0 else 5 do
			local line = make("Frame", { AnchorPoint = CENTER, BackgroundColor3 = WHITE, BackgroundTransparency = 0.86, BorderSizePixel = 0, Size = UDim2.new(0.22 + 0.05 * (k % 3), 0, 0, 2 + k % 2), Position = UDim2.fromScale(0.5, 0.2 + k * 0.1), Parent = half })
			table.insert(lines, { Frame = line, Y = 0.2 + k * 0.1, Start = (k * 0.37) % 1, Speed = 0.5 + 0.12 * (k % 3) })
		end
		local view, rig = portrait(root, side, if i == 1 then 0.5 else -0.5)

		local align = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
		local plate = make("Frame", { Name = "Plate", AnchorPoint = Vector2.new(if i == 1 then 0 else 1, 0.5), BackgroundColor3 = rgb(8, 8, 18), BorderSizePixel = 0, ZIndex = 5, Parent = root })
		make("UIGradient", { Transparency = NumberSequence.new(if i == 1 then 0.15 else 1, if i == 1 then 1 else 0.15), Parent = plate })
		make("Frame", { AnchorPoint = Vector2.new(if i == 1 then 0 else 1, 0), Position = UDim2.fromScale(if i == 1 then 0 else 1, 0), Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = color, BorderSizePixel = 0, Parent = plate })
		local name = make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, Text = string.upper(side.Name), TextColor3 = WHITE, TextScaled = true, TextXAlignment = align, Position = UDim2.new(0, 22, 0.1, 0), Size = UDim2.new(1, -44, 0.52, 0), ZIndex = 6, Parent = plate })
		make("UIStroke", { Color = rgb(8, 8, 18), Thickness = 2, Parent = name })
		make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, Text = side.Sub, TextColor3 = color:Lerp(WHITE, 0.55), TextScaled = true, TextXAlignment = align, Position = UDim2.new(0, 22, 0.64, 0), Size = UDim2.new(1, -44, 0.24, 0), ZIndex = 6, Parent = plate })
		table.insert(sides, { Dir = dir, Half = half, Lines = lines, View = view, Rig = rig, Plate = plate })
	end

	local cut = make("Frame", { Name = "Cut", AnchorPoint = CENTER, BackgroundColor3 = WHITE, BorderSizePixel = 0, Rotation = LEAN, ZIndex = 2, Parent = root })
	make("UIGradient", { Color = ColorSequence.new(rgb(255, 240, 190), rgb(255, 180, 60)), Rotation = 90, Parent = cut })

	local vs = make("TextLabel", { Name = "VS", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(240, 110), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, Text = "VS", TextSize = 100, TextColor3 = WHITE, Rotation = -6, ZIndex = 8, Parent = root })
	make("UIGradient", { Color = ColorSequence.new(rgb(255, 248, 205), rgb(255, 160, 40)), Rotation = 90, Parent = vs })
	local vsEdge = make("UIStroke", { Color = rgb(40, 14, 8), Thickness = 6, Parent = vs })
	local vsScale = make("UIScale", { Scale = 0, Parent = vs })

	local title = make("TextLabel", { Name = "Title", AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.1), Size = UDim2.fromScale(0.36, 0.06), BackgroundColor3 = if info.Boss then rgb(150, 20, 24) else rgb(8, 8, 18), BackgroundTransparency = 0.15, Font = Enum.Font.GothamBlack, Text = info.Title, TextScaled = true, TextColor3 = if info.Boss then rgb(255, 226, 190) else rgb(255, 214, 120), ZIndex = 7, Parent = root })
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = title })
	make("UIPadding", { PaddingTop = UDim.new(0.18, 0), PaddingBottom = UDim.new(0.18, 0), Parent = title })

	local flash = make("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = root })
	gui.Parent = playerGui

	local start = os.clock()
	local moved = false
	local connection: RBXScriptConnection
	local function finish()
		connection:Disconnect()
		for _, s in sides do
			s.Rig:Destroy()
		end
		gui:Destroy()
	end
	connection = RunService.RenderStepped:Connect(function(dt)
		local t = os.clock() - start
		if gui.Parent == nil or t > VersusIntro.OpenAt + VersusIntro.OpenSeconds then
			finish()
			return
		end
		local size = gui.AbsoluteSize
		local W, H = size.X, size.Y
		local open = math.clamp((t - VersusIntro.OpenAt) / VersusIntro.OpenSeconds, 0, 1)
		local shut = if calm then 1 else easeOut(t / (VersusIntro.CoverSeconds * 0.9))
		local apart = if calm then 0 else (1 - shut) + easeIn(open)
		if calm then
			root.GroupTransparency = 1 - math.min(1, t / 0.25) * (1 - open)
		end

		local far = W * 0.55 + H * 0.25 -- moved this much, a half is off the screen
		local width = W * 0.95
		local lean = math.rad(LEAN)
		for _, s in sides do
			local edge = W / 2 + s.Dir * far * apart
			s.Half.Size = UDim2.fromOffset(width, H * 1.7)
			s.Half.Position = UDim2.fromOffset(edge + s.Dir * width / 2 / math.cos(lean), H / 2)
			for _, line in s.Lines do
				local x = (line.Start + t * line.Speed) % 1.3 - 0.15
				line.Frame.Position = UDim2.fromScale(if s.Dir < 0 then x else 1 - x, line.Y)
			end
			-- The robots drift slowly toward each other while the picture holds.
			local drift = if calm then 0 else 0.012 * W * math.clamp(t / VersusIntro.OpenAt, 0, 1)
			-- The picture ends at the bottom of the screen (on a tall, narrow one: behind the name).
			local box = math.min(W * 0.5, H)
			local foot = if box < H * 0.9 then H * 0.86 else H
			s.View.Size = UDim2.fromOffset(box, box)
			s.View.Position = UDim2.fromOffset(W / 2 + s.Dir * (W * 0.27 + far * apart - drift), foot - box / 2)
			s.Rig:Step(if calm then 0 else dt)
			aim(s.View.CurrentCamera, s.Rig)
			local slide = if calm then 0 else (1 - easeOut((t - 0.26) / 0.3)) + easeIn(open)
			local plateWidth = W * 0.4
			s.Plate.Size = UDim2.fromOffset(plateWidth, H * 0.13)
			s.Plate.Position = UDim2.new(if s.Dir < 0 then 0 else 1, s.Dir * plateWidth * slide, 0.82, 0)
		end
		cut.Size = UDim2.fromOffset(math.max(5, W * 0.006), H * 1.7)
		cut.Position = UDim2.fromScale(0.5, 0.5)
		cut.BackgroundTransparency = if calm then 0 elseif t < VersusIntro.CoverSeconds * 0.8 then 1 else math.min(1, open * 3)

		local big = H * 0.24 / 100 -- (text stops growing at 100, so it is scaled up)
		if calm then
			vsScale.Scale = big
		else
			local land = t - SLAM + 0.12
			vsScale.Scale = if land < 0 then 0 else big * (1 + 1.5 * (1 - easeOut(land / 0.2))) * (1 + 0.5 * open)
			local gone = math.clamp(open * 2, 0, 1)
			vs.TextTransparency, vsEdge.Transparency = gone, gone
			title.TextTransparency = 1 - math.clamp((t - 0.3) / 0.2, 0, 1) * (1 - gone)
			title.BackgroundTransparency = 1 - 0.85 * (1 - title.TextTransparency)
			-- It lands: a short, soft flash and a small knock.
			local since = t - SLAM - 0.06
			flash.BackgroundTransparency = if since < 0 then 1 else math.min(1, 0.65 + since * 2.4)
			local knock = if since < 0 or since > 0.22 then 0 else (1 - since / 0.22) * H * 0.006
			root.Position = UDim2.fromOffset(knock * math.sin(since * 90), knock * math.cos(since * 70))
			if not moved and since > 0.05 then
				moved = true
				for _, s in sides do
					if not s.Rig:Taunt() then
						s.Rig:Play("Charge", { Fade = 0.12 })
					end
				end
			end
		end
	end)
	return gui
end

return VersusIntro
