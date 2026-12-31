--!strict
--[[
	PartIcon
	Owner: Person 3 (World, UI and Events)

	Pictures of robot parts and robots for the UI, drawn from the same models the robots wear
	(Shared.PartMeshes; Shared.PartModels where those can't be had), on a plain background. So a picture always shows
	the real variant, rarity and wear.

	  PartIcon.part(props, look, { Locked = false }) -> Frame
	      look = { DefinitionId, Rarity, Variant?, Mutation?, Seed?, Condition? }
	      Locked shows only the outline (collection: not found yet).
	  PartIcon.robot(props, visual, { Turn = true }) -> (Frame, setVisual: (visual) -> (), setShow: (id?) -> ())
	      Show = a Config.Cosmetics id: performs it over and over, with its props (particles don't show in pictures)
	      Moves = { "Jab", ... } makes it throw punches, Angle is where it starts looking
	      Pause = seconds between those, Dark = true shows only its outline
	      a robot that breathes and slowly turns; stops when its frame is destroyed or hidden

	Pictures are built when they are first on screen, a few per frame, so long lists open at once. When a lot of models
	are loaded, pictures that were scrolled away let go of theirs and are drawn again when they come back.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Parent.Lib.Ui)
local PartMeshes = require(ReplicatedStorage.Shared.PartMeshes)
local PartModels = require(ReplicatedStorage.Shared.PartModels)
local MeshRobots = require(ReplicatedStorage.Shared.Combat.MeshRobots)
local RobotRig = require(ReplicatedStorage.Shared.Combat.RobotRig) :: any
local CutsceneFx = require(ReplicatedStorage.Shared.Combat.CutsceneFx)
local Rest = require(ReplicatedStorage.Shared.Combat.RobotAnimations) :: any
local Components = require(ReplicatedStorage.Config.Components) :: any

local Theme = Ui.Theme
local P = Ui.P

local PartIcon = {}

local BUILD_SECONDS = 0.003 -- time spent building pictures per frame
local CHECK_EVERY = 0.1
local FADE_SECONDS = 0.25 -- a robot whose body had to be fetched first fades in
local BIG = 200 -- a picture this many pixels high shows the full model instead of the light one
local CROWDED = 26000 -- triangles loaded: from here on, pictures out of sight are cleared away
local TIDY_EVERY = 1

----------------------------------------------------------------------
-- Where body parts are when the robot stands still
----------------------------------------------------------------------

local CENTRES: { [string]: Vector3 } = {}
do
	local joints: { [string]: Vector3 } = {}
	for _, part in Rest.Parts do
		local at = Vector3.new(part.Joint[1], part.Joint[2], part.Joint[3])
		if part.Parent then
			at += joints[part.Parent]
		end
		joints[part.Name] = at
		CENTRES[part.Name] = at + Vector3.new(part.Offset[1], part.Offset[2], part.Offset[3])
	end
end

-- From which side each category looks best (direction from the part to the camera).
local VIEW = {
	Skeleton = Vector3.new(-0.5, 0.12, -1),
	Systems = Vector3.new(-0.55, 0.25, -1),
	Neuroptics = Vector3.new(-0.55, 0.2, -1),
	Wiring = Vector3.new(-0.8, 0.3, -1),
	Shell = Vector3.new(-0.5, 0.3, -1),
}
local FOV = 28
local FILL = 0.93 -- of the card, by what is shown

-- Points the camera from that side at these parts, so that they lie in the middle and fill the picture either way.
local function frameUp(camera: Camera, parts: { Instance }, from: Vector3, aspect: number)
	local corners: { Vector3 } = {}
	for _, part in parts do
		if part:IsA("BasePart") then
			for i = 0, 7 do
				table.insert(corners, part.CFrame * (part.Size / 2 * Vector3.new(if i % 2 == 0 then 1 else -1, if i // 2 % 2 == 0 then 1 else -1, if i // 4 == 0 then 1 else -1)))
			end
		end
	end
	if #corners == 0 then
		return
	end
	local turned = CFrame.lookAt(Vector3.zero, -from)
	local tall = math.tan(math.rad(FOV / 2)) * FILL
	local at, away = Vector3.zero, 0
	for _, corner in corners do
		at += corner / #corners
	end
	for _, corner in corners do
		away = math.max(away, (corner - at).Magnitude / tall)
	end
	for _ = 1, 4 do -- what is nearer looks bigger: closing in on it takes a few rounds
		local eye = turned + at + from * away
		local left, right, low, high, near = math.huge, -math.huge, math.huge, -math.huge, math.huge
		for _, corner in corners do
			local p = eye:PointToObjectSpace(corner)
			left, right = math.min(left, p.X / -p.Z), math.max(right, p.X / -p.Z)
			low, high = math.min(low, p.Y / -p.Z), math.max(high, p.Y / -p.Z)
			near = math.min(near, -p.Z)
		end
		at += (turned.RightVector * (left + right) / 2 + turned.UpVector * (low + high) / 2) * away
		away = math.max(away * math.max((high - low) / 2, (right - left) / 2 / aspect) / tall, away - near + 0.5)
	end
	camera.CFrame = turned + at + from * away
end

local function aspectOf(frame: Frame): number
	return math.max(frame.AbsoluteSize.X, 1) / math.max(frame.AbsoluteSize.Y, 1)
end

local function newViewport(parent: Instance): (ViewportFrame, Camera)
	local view: ViewportFrame = Ui.make("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(165, 170, 185),
		LightColor = Color3.fromRGB(255, 248, 235),
		LightDirection = Vector3.new(0.6, -1, 0.9),
	})
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent
	return view, camera
end

local function background(props: any, color: Color3): Frame
	local merged = { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClipsDescendants = true }
	for k, v in props do
		merged[k] = v
	end
	local frame: Frame = Ui.make("Frame", merged)
	Ui.corner(frame, 8)
	Ui.gradient(frame, { P.Steel700:Lerp(color, 0.3), P.Steel900 }, false, 90)
	return frame
end

local function definitionOf(look: any): any
	return Components.Definitions[look.DefinitionId]
end

local function categoryOf(look: any): string
	local definition = definitionOf(look)
	return if definition then definition.Category else string.match(look.DefinitionId, "^(%a+)_") or "Shell"
end

-- The modelled part standing where it sits on a robot.
local function assemble(set: any, scale: number): Model
	local model = Instance.new("Model")
	for _, piece in PartMeshes.pieces(set) do
		local part = piece.Part
		part.Size *= scale
		part.CFrame = CFrame.new((PartMeshes.Rest[piece.Joint] + piece.Offset.Position) * scale) * piece.Offset.Rotation
		part.Parent = model
	end
	return model
end

-- The modelled part as an anchored Model for the world; yields while it loads, nil when there is none to be had.
function PartIcon.meshModel(look: any, scale: number): Model?
	local set = PartMeshes.request({ [categoryOf(look)] = look }, true, true)
	if set and PartMeshes.load(set) then
		local model = assemble(set, scale)
		model.Name = "PartOnShow"
		return model
	end
	return nil
end

-- One part on its own as an anchored Model, built from blocks: there at once, until PartIcon.meshModel has loaded.
function PartIcon.model(look: any, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "PartOnShow"
	for _, piece in PartModels.pieces(look, 1) do
		local part, offset = PartModels.make(piece, scale)
		part.CFrame = CFrame.new(CENTRES[piece.Joint] * scale) * offset
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		part.Parent = model
	end
	return model
end

local function buildBlocks(frame: Frame, look: any, locked: boolean)
	local category = categoryOf(look)
	local view, camera = newViewport(frame)
	local model = Instance.new("Model")
	for _, piece in PartModels.pieces(look, 1) do
		local part, offset = PartModels.make(piece, 1)
		part.CFrame = CFrame.new(CENTRES[piece.Joint]) * offset
		part.Parent = model
	end
	if category == "Wiring" then
		-- Cables need something to hang on: a dark stand-in for the torso.
		local stand = Instance.new("Part")
		stand.Size = Vector3.new(1.7, 1.5, 1.1)
		stand.Color = Color3.fromRGB(44, 48, 58)
		stand.Material = Enum.Material.Metal
		stand.Position = CENTRES.Torso
		stand.Anchored = true
		stand.Parent = model
	end
	model.Parent = view
	frameUp(camera, model:GetDescendants(), (VIEW[category] or VIEW.Shell).Unit, aspectOf(frame))
	if locked then
		view.ImageColor3 = Color3.new(0, 0, 0)
		view.ImageTransparency = 0.25
	end
end

local function buildMeshes(frame: Frame, look: any, locked: boolean, set: any): ViewportFrame
	local model = assemble(set, 1)
	local view, camera = newViewport(frame)
	model.Parent = view
	frameUp(camera, model:GetChildren(), (VIEW[categoryOf(look)] or VIEW.Shell).Unit, aspectOf(frame))
	if locked then
		view.ImageColor3 = Color3.new(0, 0, 0)
	end
	view.ImageTransparency = 1
	TweenService:Create(view, TweenInfo.new(FADE_SECONDS), { ImageTransparency = if locked then 0.25 else 0 }):Play()
	return view
end

----------------------------------------------------------------------
-- Build when seen
----------------------------------------------------------------------

local waiting: { [Frame]: () -> () } = {}
local loop: RBXScriptConnection? = nil

local function onScreen(frame: GuiObject): boolean
	local position, size = frame.AbsolutePosition, frame.AbsoluteSize
	if size.X < 1 then
		return false
	end
	local at: Instance? = frame
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		if at:IsA("ScrollingFrame") then
			local p, s = at.AbsolutePosition, at.AbsoluteSize
			if position.Y > p.Y + s.Y + 60 or position.Y + size.Y < p.Y - 60 then
				return false
			end
		end
		at = at.Parent
	end
	return at ~= nil and (not at:IsA("ScreenGui") or at.Enabled)
end
PartIcon.OnScreen = onScreen

local function whenSeen(frame: Frame, fn: () -> ())
	waiting[frame] = fn
	frame.Destroying:Connect(function()
		waiting[frame] = nil
	end)
	if loop then
		return
	end
	local nextCheck = 0
	local ready: { Frame } = {}
	loop = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if #ready == 0 then
			if now < nextCheck then
				return
			end
			nextCheck = now + CHECK_EVERY
			for f in waiting do
				if onScreen(f) then
					table.insert(ready, f)
				end
			end
			if next(waiting) == nil and loop then
				loop:Disconnect()
				loop = nil
				return
			end
		end
		while #ready > 0 and os.clock() - now < BUILD_SECONDS do
			local f = table.remove(ready) :: Frame
			local make = waiting[f]
			waiting[f] = nil
			if make and f.Parent then
				make()
			end
		end
	end)
end

-- Pictures of robots: [frame] = its robot leaves until the picture is on screen again (false: it had left already).
local sleepers: { [Frame]: () -> boolean } = {}

-- Finished pictures that could be cleared away: [frame] = what to do then.
local finished: { [Frame]: () -> () } = {}
local tidying = false

local function clearLater(frame: Frame, clear: () -> ())
	finished[frame] = clear
	if tidying then
		return
	end
	tidying = true
	task.spawn(function()
		while next(finished) do
			task.wait(TIDY_EVERY)
			if MeshRobots.Triangles() > CROWDED then
				for f, fn in finished do
					if not onScreen(f) then
						finished[f] = nil
						fn()
					end
				end
			end
		end
		tidying = false
	end)
end

-- Room is needed for a robot in sight: what is out of sight goes first.
table.insert(MeshRobots.OnShort, 1, function(): boolean
	local gone = false
	for f, fn in finished do
		if not onScreen(f) then
			finished[f] = nil
			fn()
			gone = true
		end
	end
	for f, sleep in sleepers do
		if not onScreen(f) and sleep() then
			gone = true
		end
	end
	return gone
end)

local function draw(frame: Frame, look: any, locked: boolean)
	local function again()
		if frame.Parent then
			whenSeen(frame, function()
				draw(frame, look, locked)
			end)
		end
	end
	local set = PartMeshes.request({ [categoryOf(look)] = look }, frame.AbsoluteSize.Y < BIG, true)
	if set == nil then
		buildBlocks(frame, look, locked)
		return
	end
	task.spawn(function()
		local gone = false
		local function wanted(): boolean
			gone = gone or not onScreen(frame)
			return not gone
		end
		if not PartMeshes.load(set, wanted) then
			if gone then
				again() -- it was scrolled away meanwhile
			elseif frame.Parent then
				buildBlocks(frame, look, locked)
			end
		elseif frame.Parent then
			local view = buildMeshes(frame, look, locked, set)
			clearLater(frame, function()
				view:Destroy()
				again()
			end)
		end
	end)
end

function PartIcon.part(props: any, look: any, opts: any?): Frame
	local locked = opts ~= nil and opts.Locked == true
	local color = if locked then P.Steel600 else Theme.GetRarity(look.Rarity).Color
	local frame = background(props, color)
	whenSeen(frame, function()
		draw(frame, look, locked)
	end)
	frame.Destroying:Once(function()
		finished[frame] = nil
	end)
	return frame
end

function PartIcon.robot(props: any, visual: any, opts: any?): (Frame, (any) -> (), (string?) -> ())
	local options = opts or {}
	local frame = background(props, options.Color or P.ElectricBlue)
	local view, camera = newViewport(frame)
	local solid = if options.Dark then 0.25 else 0
	if options.Dark then
		view.ImageColor3 = Color3.new(0, 0, 0)
	end
	view.ImageTransparency = solid
	local rig: any = nil
	local shown = 1 -- 0 (its body isn't here yet) .. 1
	local angle = options.Angle or 0.5
	local nextMove, move = 0.6, 0
	local show: string? = options.Show
	local showFor, scene = 0, nil :: any
	local viewScale = 0
	local function aim() -- a tall robot's camera stands further back
		viewScale = rig.ViewScale
		if show then
			local wide = if string.sub(show, 1, 6) == "Emote_" then 1.18 else 1.5
			camera.CFrame = CFrame.lookAt(Vector3.new(0, 4.2, -15.5 * wide) * viewScale, Vector3.new(0, if wide > 1.2 then 3.8 else 3.3, 0) * viewScale)
		else
			camera.CFrame = CFrame.lookAt(Vector3.new(0, 3.6, -15.5) * viewScale, Vector3.new(0, 2.95, 0) * viewScale)
		end
	end
	local function clearScene()
		if scene then
			scene:Destroy()
			scene = nil
		end
	end
	local function perform()
		clearScene()
		local id = show :: string
		aim()
		local name = if string.sub(id, 1, 3) == "KO_" then CutsceneFx.KoAnim(id) elseif string.sub(id, 1, 4) == "Win_" then CutsceneFx.VictoryAnim(id) else id
		rig:SetBase(CFrame.Angles(0, angle, 0))
		rig:SetGlow(nil)
		rig:Play(name, { Fade = 0.12 })
		scene = CutsceneFx.new(id, { Parent = view, Rig = rig, Calm = true })
		showFor = if RobotRig.Animations[name].Loop then math.huge else RobotRig.Length(name) + 1.1
	end
	local current: any = nil
	-- A small picture of a player's robot shows its light model.
	local size = props.Size :: UDim2?
	local detail = if size and size.Y.Scale == 0 and size.Y.Offset < BIG then 0.8 else nil
	local function setVisual(next: any)
		current = next
		clearScene()
		if rig then
			rig:Destroy()
		end
		rig = RobotRig.new(next, { Scale = 1, Parent = view, Direct = true, Wait = true, Detail = if type(next) == "table" and next.Character == nil then detail else nil })
		shown = if rig.Ready then 1 else 0
		view.ImageTransparency = if rig.Ready then solid else 1
		rig:SetBase(CFrame.Angles(0, angle, 0))
		if show then
			perform()
		else
			aim()
		end
		rig:Step(0)
	end
	setVisual(visual)
	sleepers[frame] = function(): boolean
		if rig == nil then
			return false
		end
		clearScene()
		rig:Destroy()
		rig = nil
		return true
	end
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt)
		if not frame.Parent then
			return
		end
		if onScreen(frame) then
			if rig == nil then
				setVisual(current)
			end
			if shown < 1 and rig.Ready then
				shown = math.min(1, shown + dt / FADE_SECONDS)
				view.ImageTransparency = 1 - (1 - solid) * shown
			end
			if show then
				showFor -= dt
				if showFor <= 0 then
					perform()
				end
			elseif options.Turn ~= false then
				angle += dt * 0.5
			end
			if rig.ViewScale ~= viewScale then
				aim() -- its modelled body arrived
			end
			if options.Moves and not show then -- shows off: throws these one after the other
				nextMove -= dt
				if nextMove <= 0 then
					move = move % #options.Moves + 1
					nextMove = rig:MoveLength(options.Moves[move]) + (options.Pause or 0.35)
					rig:Play(options.Moves[move], { Fade = 0.08 })
				end
			end
			rig:SetBase(CFrame.Angles(0, angle, 0))
			rig:Step(dt)
			if scene then
				scene:Step(dt)
			end
		end
	end)
	frame.Destroying:Connect(function()
		connection:Disconnect()
		sleepers[frame] = nil
		clearScene()
		if rig then
			rig:Destroy()
		end
	end)
	return frame, setVisual, function(id: string?)
		show = id
		if rig == nil then
			return -- it does so when it is back
		elseif id then
			perform()
		else
			clearScene()
			rig:Play("Idle", { Fade = 0.15 })
			aim()
		end
	end
end

return PartIcon
