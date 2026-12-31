--!strict
--[[
	LiveBoard
	Owner: Person 3 (World, UI and Events)

	The big billboards: a live picture of a fight, filmed by that ring's camera drones (World/RingFights),
	with the fighters' names and health, which drone and ring it is, and the weather. With several fights on, each
	board picks a different one and moves on now and then. With none, it shows the champion warming up (World/ShadowBoxer).

	The picture is a ViewportFrame with its own small copy of the ring and robots playing the same server log.
	It only runs while the player can actually see that side of the board, about 30 times a second up close.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BattleFeed = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("BattleFeed")) :: any
local FightStage = require(script.Parent:WaitForChild("FightStage"))
local ShadowBoxer = require(script.Parent:WaitForChild("ShadowBoxer"))
local RingFights = require(script.Parent:WaitForChild("RingFights"))

local LiveBoard = {}
LiveBoard.__index = LiveBoard

local RED, BLUE, GOLD = Color3.fromRGB(235, 60, 70), Color3.fromRGB(50, 160, 255), Color3.fromRGB(255, 200, 40)
local DARK, DIM, WHITE = Color3.fromRGB(16, 18, 22), Color3.fromRGB(150, 158, 172), Color3.fromRGB(240, 244, 250)
local SEE_DISTANCE = 330
local FRAME = 1 / 30
local FAR_FRAME = 1 / 12 -- a board further away than FAR moves less often: there are four
local FAR = 150
local LINGER = 1.5 -- seconds a board keeps its robots after the player looks away
local STAY = 27 -- seconds on one fight while others are on

local function make(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local base: { [string]: any } = { BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Text = "", ZIndex = 5, Parent = parent }
	for k, v in props do
		base[k] = v
	end
	return make("TextLabel", base)
end

local function health(parent: Instance, x: number, color: Color3, mirrored: boolean): Frame
	local back = make("Frame", { BackgroundColor3 = Color3.fromRGB(38, 42, 52), BorderSizePixel = 0, Position = UDim2.fromScale(x, 0.62), Size = UDim2.fromScale(0.42, 0.2), ZIndex = 5, Parent = parent })
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = back })
	local fill = make("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(if mirrored then 1 else 0, 0), Position = UDim2.fromScale(if mirrored then 1 else 0, 0), Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = back })
	make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = fill })
	return fill
end

-- The ring as the drones see it, around the middle of the canvas.
local function buildSet(parent: Instance)
	local function part(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
		return make("Part", { Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic, Anchored = true, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth, Parent = parent })
	end
	part(Vector3.new(150, 1, 150), CFrame.new(0, -3.9, 0), Color3.fromRGB(34, 38, 48))
	part(Vector3.new(36, 3, 36), CFrame.new(0, -1.85, 0), Color3.fromRGB(56, 62, 76), Enum.Material.Metal)
	part(Vector3.new(34, 0.3, 34), CFrame.new(0, -0.15, 0), Color3.fromRGB(44, 54, 82), Enum.Material.Fabric)
	part(Vector3.new(0.3, 0.04, 34), CFrame.new(0, 0.02, 0), Color3.fromRGB(110, 118, 142))
	for _, x in { -13, 13 } do
		part(Vector3.new(4.5, 0.04, 6), CFrame.new(x, 0.02, 0), if x < 0 then Color3.fromRGB(110, 40, 48) else Color3.fromRGB(34, 74, 124))
	end
	for i, corner in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		part(Vector3.new(1.4, 8, 1.4), CFrame.new(corner[1] * 16.5, 3.7, corner[2] * 16.5), Color3.fromRGB(30, 33, 41), Enum.Material.Metal)
		part(Vector3.new(1.8, 5.2, 1.8), CFrame.new(corner[1] * 16.5, 4.2, corner[2] * 16.5), if i % 2 == 1 then Color3.fromRGB(150, 44, 52) else Color3.fromRGB(38, 92, 150), Enum.Material.Leather)
	end
	for r, h in { 2.3, 4.3, 6.3 } do
		local color = if r == 1 then Color3.fromRGB(130, 44, 50) elseif r == 2 then Color3.fromRGB(160, 166, 178) else Color3.fromRGB(40, 90, 142)
		for _, s in { -16.5, 16.5 } do
			part(Vector3.new(33, 0.16, 0.16), CFrame.new(0, h, s), color, Enum.Material.Fabric)
			part(Vector3.new(0.16, 0.16, 33), CFrame.new(s, h, 0), color, Enum.Material.Fabric)
		end
	end
	-- The crowd in the dark behind it.
	local colors = { Color3.fromRGB(52, 60, 78), Color3.fromRGB(66, 54, 64), Color3.fromRGB(48, 66, 72), Color3.fromRGB(70, 62, 50) }
	for i = 1, 30 do
		local a = i / 30 * math.pi * 2
		local radius, y = if i % 2 == 0 then 28 else 33, if i % 2 == 0 then -1.6 else 0.2
		local cf = CFrame.lookAt(Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius), Vector3.new(0, y, 0))
		part(Vector3.new(2.6, 4, 1.7), cf, colors[i % #colors + 1])
		part(Vector3.new(1.5, 1.2, 1.4), cf * CFrame.new(0, 2.7, 0), colors[(i + 1) % #colors + 1])
	end
	for _, s in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		part(Vector3.new(1, 26, 1), CFrame.new(s[1] * 25, 9, s[2] * 25), Color3.fromRGB(40, 44, 54), Enum.Material.Metal)
		part(Vector3.new(4, 2.2, 1.4), CFrame.lookAt(Vector3.new(s[1] * 25, 22, s[2] * 25), Vector3.zero), Color3.fromRGB(255, 240, 212), Enum.Material.Neon)
	end
end

function LiveBoard.new(gui: SurfaceGui, part: BasePart, face: Enum.NormalId, index: number)
	local self = setmetatable({}, LiveBoard)
	self._part, self._normal, self._index = part, Vector3.fromNormalId(face), index
	self._since = 0
	self._chosenAt = 0
	local root = make("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = gui })
	make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(24, 28, 42), Color3.fromRGB(58, 64, 84)), Rotation = 90, Parent = root })
	local view = make("ViewportFrame", {
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Ambient = Color3.fromRGB(142, 148, 166), LightColor = Color3.fromRGB(255, 244, 222), LightDirection = Vector3.new(-0.5, -1, -0.35), ZIndex = 1, Parent = root,
	})
	local world = make("WorldModel", { Parent = view })
	local camera = make("Camera", { FieldOfView = 50, Parent = view })
	view.CurrentCamera = camera
	buildSet(world)
	self.View, self.World, self.Camera = view, world, camera

	-- Top: what this is.
	local tag = make("Frame", { BackgroundColor3 = RED, BorderSizePixel = 0, Position = UDim2.fromScale(0.025, 0.045), Size = UDim2.fromScale(0.13, 0.09), ZIndex = 4, Parent = root })
	make("UICorner", { CornerRadius = UDim.new(0.25, 0), Parent = tag })
	self.Tag = tag
	self.TagText = text(tag, { Text = "LIVE", Position = UDim2.fromScale(0.08, 0.14), Size = UDim2.fromScale(0.84, 0.72) })
	self.Where = text(root, { Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.6, Position = UDim2.fromScale(0.175, 0.055), Size = UDim2.fromScale(0.4, 0.07) })
	self.Weather = text(root, { Font = Enum.Font.GothamBold, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.6, Position = UDim2.fromScale(0.58, 0.06), Size = UDim2.fromScale(0.395, 0.055) })
	-- Bottom: who is fighting.
	local lower = make("Frame", { BackgroundColor3 = DARK, BackgroundTransparency = 0.18, BorderSizePixel = 0, Position = UDim2.fromScale(0, 0.8), Size = UDim2.fromScale(1, 0.2), ZIndex = 4, Parent = root })
	self.Lower = lower
	self.NameA = text(lower, { TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.03, 0.12), Size = UDim2.fromScale(0.42, 0.42) })
	self.NameB = text(lower, { TextColor3 = BLUE, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromScale(0.55, 0.12), Size = UDim2.fromScale(0.42, 0.42) })
	self.Middle = text(lower, { Text = "VS", TextColor3 = GOLD, Position = UDim2.fromScale(0.455, 0.25), Size = UDim2.fromScale(0.09, 0.5) })
	self.BarA, self.BarB = health(lower, 0.03, RED, false), health(lower, 0.55, BLUE, true)
	self.Banner = text(root, { TextColor3 = GOLD, TextStrokeTransparency = 0.2, Position = UDim2.fromScale(0.05, 0.6), Size = UDim2.fromScale(0.9, 0.16), Visible = false })
	return self
end

-- Which fight this board shows. Pure, for tests: stays on `current` until it is over or its time is up.
function LiveBoard.Choose(live: { any }, current: string?, stayed: number, index: number): any?
	if #live == 0 then
		return nil
	end
	for i, b in live do
		if b.BattleId == current then
			if stayed < STAY or #live == 1 then
				return b
			end
			return live[i % #live + 1]
		end
	end
	-- Prefer fights still going on, and a different one on each board.
	local going = {}
	for _, b in live do
		if b.Winner == nil then
			table.insert(going, b)
		end
	end
	local from = if #going > 0 then going else live
	return from[(index - 1) % #from + 1]
end

-- What the board calls a fighter: the player whose robot it is (new robots all have the same name), else the
-- robot's own name (campaign opponents). Pure, for tests.
function LiveBoard.Label(side: any): string
	return string.upper(tostring(side.Owner or side.Name or "?"))
end

function LiveBoard:Draw(live: { any }, weatherLine: string)
	local now = os.clock()
	local b = LiveBoard.Choose(live, self._id, now - self._chosenAt, self._index)
	local id = b and b.BattleId
	if id ~= self._id then
		self._id, self._chosenAt = id, now
		self:_clear()
	end
	self._battle = b
	self.Weather.Text = weatherLine
	self.Lower.Visible = b ~= nil
	self.Tag.BackgroundColor3 = if b then RED else Color3.fromRGB(70, 78, 94)
	self.TagText.Text = if b then "LIVE" else "CAM"
	if not b then
		self.Banner.Visible = false
		self.Where.Text = "CHAMPION WARM-UP"
		return
	end
	self.Where.Text = if b.RingId then "RING " .. b.RingId else ""
	self.NameA.Text = LiveBoard.Label(b.A)
	self.NameB.Text = LiveBoard.Label(b.B)
	self.Middle.Text = if (b.BestOf or 1) > 1 then "G" .. (b.Game or 1) else "VS"
	self.BarA.Size = UDim2.fromScale(math.clamp(b.A.Health / b.A.MaxHealth, 0, 1), 1)
	self.BarB.Size = UDim2.fromScale(math.clamp(b.B.Health / b.B.MaxHealth, 0, 1), 1)
	self.Banner.Visible = b.Winner ~= nil
	if b.Winner then
		self.Banner.Text = if b.Winner == "Draw" then "DRAW!" else LiveBoard.Label(b[b.Winner]) .. " WINS!"
		self.Banner.TextColor3 = if b.Winner == "A" then RED elseif b.Winner == "B" then BLUE else GOLD
	end
end

function LiveBoard:_clear()
	if self._stage then
		self._stage:Destroy()
		self._stage = nil
	end
	if self._boxer then
		self._boxer:Destroy()
		self._boxer = nil
	end
end

function LiveBoard:Step(dt: number)
	self._since += dt
	-- (A hair early, so at 60 frames a second it falls on every second one instead of the 2nd and 3rd in turn.)
	if self._since < (self._frame or FRAME) - 0.004 then
		return
	end
	local step = self._since
	self._since = 0
	local camera = workspace.CurrentCamera
	local toEye = if camera then camera.CFrame.Position - self._part.Position else Vector3.zero
	local seen = false
	if camera and toEye.Magnitude < SEE_DISTANCE and toEye:Dot(self._part.CFrame:VectorToWorldSpace(self._normal)) > 0 then
		-- In the picture, give or take the board's own size.
		local at = camera.CFrame:PointToObjectSpace(self._part.Position)
		local half = math.tan(math.rad(camera.FieldOfView / 2)) * math.max(-at.Z, 0)
		local view = camera.ViewportSize
		local across = half * view.X / math.max(view.Y, 1)
		local size = self._part.Size.X * 0.7
		seen = at.Z < size and math.abs(at.X) < across + size and math.abs(at.Y) < half + size
	end
	self._frame = if toEye.Magnitude > FAR then FAR_FRAME else FRAME
	if self.View.Visible ~= seen then
		self.View.Visible = seen
	end
	if not seen then
		self._away = (self._away or 0) + step
		if self._away > LINGER then
			self:_clear() -- it picks the fight up at the right moment when the player looks again
		end
		return
	end
	if (self._away or 0) > 0 then
		if self._stage and self._away > 0.4 then
			self:_clear()
		end
		self._away = 0
	end
	local b = self._battle
	if b then
		if self._stage == nil then
			local packet, elapsed = BattleFeed.GetPacket(b.BattleId)
			if not packet then
				return
			end
			self._stage = FightStage.new(packet, elapsed, { Parent = self.World, Frame = CFrame.new(), Direct = true })
		end
		if b.Forfeit then
			self._stage:Stop(b.Winner)
		end
		local newest, _, from = BattleFeed.GetPacket(b.BattleId)
		if newest and from and newest ~= self._stage.Packet then
			self._stage:Patch(newest, from)
		end
		self._stage:Step(step)
	else
		if self._boxer == nil then
			self._boxer = ShadowBoxer.new(self.World, CFrame.new(0, 0, 0), 1.7)
		end
		self._boxer:Step(step)
	end
	local cf, fov, drone = RingFights.View(b and b.RingId)
	self.Camera.CFrame = cf
	self.Camera.FieldOfView = fov
	if b then
		self.Where.Text = if b.RingId then "DRONE " .. drone .. " · RING " .. b.RingId else "DRONE " .. drone
	end
end

return LiveBoard