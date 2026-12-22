--!strict
--[[
	Companions
	Owner: Person 3 (World, UI and Events)

	Every player's equipped robot walks beside them, so everyone sees what they built. Clicking one opens its parts
	(UI/RobotInspect). What each robot wears comes from the server in the player attribute "Showcase"
	(Services/RobotShowcase); how it walks is worked out on each client, so it costs no network traffic.

	They are heavy machines: they plant their feet, stomp, turn slowly and look about with servo stops
	(RobotRig's Heavy walk).
	Walking: a robot keeps its place next to a standing player and goes to the back right of a moving one, out of
	the camera's way. Its name shines in the colours of its rarest part. It can never be left behind: the further away it is the faster it runs, it is held
	within MAX_LAG of its place, and after a teleport it appears next to its player again.
	A robot steps aside while its player is in a fight, because then it is in the ring.
	When its player dances (attribute "Emote") the robot does the same dance.
	Your own shows its full model, the others the light ones. When mesh memory runs short (a fight, the campaign's
	pictures) yours goes light first, then the furthest ones go back to the look built from blocks, until there is room.
	Only the nearest MAX_SHOWN robots within SHOW_DISTANCE are built, with fewer pieces when further off.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RobotRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("RobotRig")) :: any
local MeshRobots = require(ReplicatedStorage.Shared.Combat.MeshRobots)
local UI = script.Parent.Parent:WaitForChild("UI")
local RobotInspect = require(UI:WaitForChild("RobotInspect"))
local Theme = require(UI:WaitForChild("Lib"):WaitForChild("Ui")).Theme
local Settings = require(UI.Lib:WaitForChild("Settings")) :: any
local SoundKit = require(ReplicatedStorage.Shared:WaitForChild("SoundKit"))

local Companions = {}

-- About 7 studs tall: a good head above its player, but it still fits next to them.
local SCALE = 1.15
local SIDE, BEHIND = 5.6, 4.6 -- where it walks next to a moving player
local NEAR, FAR = 5, 9.5 -- a standing player's robot only moves if it is closer or further than this
local FOLLOW = 5.5 -- how firmly it holds its place; at a sprint it trails by about speed / FOLLOW studs
local MAX_LAG = 7
local TELEPORT = 45 -- further than this from its place: appear there instead of running
local TURN = 6 -- heavy: it comes round slowly
local STEP_DISTANCE = 75 -- how far its footsteps are heard and seen
local STRIDE_SPEED = 8 -- studs a second that count as one normal walk
local SHOW_DISTANCE, HIDE_DISTANCE = 130, 145
local MAX_SHOWN = 12
local RETRY_SECONDS = 12 -- a robot that gave way tries again
local LIGHT, FULL = 8000, 20000 -- triangles a robot may need
local CLOSE, LEAVE_CLOSE = 45, 55 -- full detail
local CLICK_DISTANCE = 45
local TRICKS = { "Jab", "Cross", "Dodge" }
local NAME_SWAY, NAME_SPEED = 0.45, 0.9 -- how far and how fast the colours move through a name
local WHITE = Color3.new(1, 1, 1)

type Companion = {
	Show: any?, -- decoded Showcase
	Rig: any?,
	Fine: boolean,
	Level: number, -- 0 = as good as it gets, 1 = light, 2 = built from blocks: gave way to robots that matter more
	Retry: number,
	Distance: number,
	Hitbox: BasePart?,
	Shine: UIGradient?, -- the name's colours
	Dust: ParticleEmitter?,
	Position: Vector3,
	Offset: Vector3,
	Facing: Vector3,
	Ground: number,
	Lean: number,
	NextTrick: number,
	Placed: boolean,
	Emote: string?, -- the dance its player does
}
local companions: { [Player]: Companion } = {}
local folder: Folder

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function drop(c: Companion)
	if c.Rig then
		c.Rig:Destroy()
		c.Rig = nil
	end
	if c.Hitbox then
		c.Hitbox:Destroy()
		c.Hitbox = nil
		c.Dust = nil
		c.Shine = nil
	end
	c.Placed = false
end

-- The colours of a robot's name: those of its rarest equipped part, light enough to read on any background.
-- Pure, for tests.
function Companions.NameColors(parts: { [string]: any }): { Color3 }
	local best: any = nil
	for _, part in parts do
		local rarity = if type(part) == "table" then Theme.GetRarity(part.Rarity) else nil
		if rarity and (best == nil or rarity.Order > best.Order) then
			best = rarity
		end
	end
	if best == nil then
		return { WHITE, WHITE }
	end
	local colors = {}
	for _, color in best.Gradient or { best.Color, best.Color:Lerp(WHITE, 0.55) } do
		local h, s, v = color:ToHSV()
		table.insert(colors, Color3.fromHSV(h, math.min(s, 0.72), math.max(v, 0.82)))
	end
	return colors
end

-- A foot lands: a clank with some weight behind it, and dust.
local function footstep(player: Player, c: Companion, at: Vector3, strength: number)
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - at).Magnitude > STEP_DISTANCE then
		return
	end
	local own = player == Players.LocalPlayer
	SoundKit.Play("HeavyStep", { Position = at, Volume = strength * (if own then 0.8 else 0.4) })
	local dust = c.Dust
	if dust and c.Fine and not Settings.Get("ReduceEffects") then
		(dust.Parent :: Attachment).WorldPosition = at + Vector3.new(0, 0.15, 0)
		dust:Emit(math.floor(4 + 5 * strength))
	end
end

local function build(player: Player, c: Companion, fine: boolean)
	local placed = c.Placed
	drop(c)
	c.Placed = placed -- a change of detail or parts happens where it stands
	c.Fine = fine
	c.Rig = RobotRig.new((c.Show :: any).Parts, { Scale = SCALE, Name = player.Name .. "Robot", Parent = folder, Detail = if not fine then 0.35 elseif player == Players.LocalPlayer and c.Level == 0 then 1 else 0.8, Heavy = true, Humble = true, Plain = c.Level == 2 })
	;(c.Rig :: any).OnStep = function(at: Vector3, strength: number)
		footstep(player, c, at, strength)
	end

	-- What is clicked, and what carries the name.
	local box = Instance.new("Part")
	box.Name = "Click"
	box.Size = Vector3.new(4.2, 6.6, 3) * SCALE
	box.Transparency = 1
	box.Anchored = true
	box.CanCollide = false
	box.CanTouch = false
	box.Parent = folder
	local detector = Instance.new("ClickDetector")
	detector.MaxActivationDistance = CLICK_DISTANCE
	detector.Parent = box
	detector.MouseClick:Connect(function()
		if c.Show then
			RobotInspect.Open(player, c.Show)
		end
	end)
	local sign = Instance.new("BillboardGui")
	sign.Size = UDim2.fromOffset(200, 34)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 4 * SCALE, 0)
	sign.MaxDistance = CLICK_DISTANCE
	sign.Parent = box
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Theme.Fonts.Display
	text.TextSize = 16
	text.TextColor3 = WHITE
	text.Text = (c.Show :: any).Name or player.DisplayName .. "'s robot"
	text.Parent = sign
	local colors = Companions.NameColors((c.Show :: any).Parts)
	local edge = Instance.new("UIStroke")
	edge.Color = colors[1]:Lerp(Color3.new(), 0.82)
	edge.Thickness = 1.6
	edge.Transparency = 0.15
	edge.Parent = text
	-- There and back again, so it can slide without a seam.
	local keys = {}
	local steps = #colors * 2 - 2
	for i = 0, steps do
		table.insert(keys, ColorSequenceKeypoint.new(i / steps, colors[if i < #colors then i + 1 else steps - i + 1]))
	end
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new(keys)
	shine.Rotation = 12
	shine.Parent = text
	c.Shine = shine
	local ground = Instance.new("Attachment")
	ground.Parent = box
	local dust = Instance.new("ParticleEmitter")
	dust.Enabled = false
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(176, 168, 156))
	dust.LightInfluence = 1
	dust.Lifetime = NumberRange.new(0.35, 0.7)
	dust.Speed = NumberRange.new(3, 6)
	dust.Drag = 5
	dust.SpreadAngle = Vector2.new(82, 82)
	dust.Rotation = NumberRange.new(0, 360)
	dust.Size = NumberSequence.new(0.5, 1.7)
	dust.Transparency = NumberSequence.new(0.65, 1)
	dust.Parent = ground
	c.Dust = dust
	c.Hitbox = box
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function groundAt(position: Vector3, feet: number): number
	local hit = workspace:Raycast(Vector3.new(position.X, feet + 4, position.Z), Vector3.new(0, -14, 0), params)
	return if hit then hit.Position.Y else feet
end

local function step(c: Companion, root: BasePart, humanoid: Humanoid, dt: number)
	local feet = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
	local velocity = flat(root.AssemblyLinearVelocity)
	local speed = velocity.Magnitude
	local from = flat(root.Position)
	if speed > 2 then
		local ahead = velocity / speed
		local side = Vector3.new(-ahead.Z, 0, ahead.X)
		c.Offset = c.Offset:Lerp(side * SIDE - ahead * BEHIND, 1 - math.exp(-5 * dt))
	elseif c.Placed then
		-- Standing: stay put unless too close or too far.
		local apart = c.Position - from
		local distance = apart.Magnitude
		c.Offset = if distance > 0.1 then apart / distance * math.clamp(distance, NEAR, FAR) else root.CFrame.RightVector * NEAR
	end
	if not c.Placed then
		c.Offset = flat(root.CFrame.RightVector) * SIDE - flat(root.CFrame.LookVector) * BEHIND
	end

	local goal = from + c.Offset
	local before = c.Position
	if not c.Placed or (goal - before).Magnitude > TELEPORT then
		c.Position = goal
		before = goal
		c.Facing = flat(root.CFrame.LookVector)
		c.Ground = groundAt(goal, feet)
		c.Placed = true
	else
		local nextPosition = before:Lerp(goal, 1 - math.exp(-FOLLOW * dt))
		local lag = nextPosition - goal
		if lag.Magnitude > MAX_LAG then
			nextPosition = goal + lag.Unit * MAX_LAG
		end
		c.Position = nextPosition
	end
	local moved = (c.Position - before) / math.max(dt, 1e-3)
	local pace = moved.Magnitude
	local want = if pace > 1.2 then moved / pace else flat(root.CFrame.LookVector)
	if want.Magnitude > 0.1 then
		-- Turned as an angle, so an about-turn goes round instead of through itself.
		local now, target = math.atan2(-c.Facing.X, -c.Facing.Z), math.atan2(-want.X, -want.Z)
		local delta = (target - now + math.pi) % (2 * math.pi) - math.pi
		local yaw = now + delta * (1 - math.exp(-TURN * dt))
		c.Facing = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	end
	local ground = groundAt(c.Position, feet)
	c.Ground += (ground - c.Ground) * (1 - math.exp(-14 * dt))
	c.Lean += (math.clamp(pace / 30, 0, 1) * 0.12 - c.Lean) * (1 - math.exp(-6 * dt))

	local at = Vector3.new(c.Position.X, c.Ground, c.Position.Z)
	local rig = c.Rig
	rig:SetBase(CFrame.lookAlong(at, c.Facing) * CFrame.Angles(-c.Lean, 0, 0))
	rig:SetStride(if pace > 0.6 then pace / STRIDE_SPEED else 0)
	-- Dances with its player, once it has caught up.
	local dance = if pace < 1.5 then c.Emote else nil
	local playing = rig:Playing()
	if dance and playing ~= dance then
		rig:Play(dance, { Fade = 0.25 })
	elseif dance == nil and playing and string.sub(playing, 1, 6) == "Emote_" then
		rig:Play("Idle", { Fade = 0.25 })
	end
	local clock = os.clock()
	if clock > c.NextTrick then
		c.NextTrick = clock + math.random(9, 20)
		if pace < 1 and c.Fine and not dance then
			rig:Play(TRICKS[math.random(#TRICKS)], { Fade = 0.15 })
		end
	end
	rig:Step(dt)
	if c.Shine and c.Fine and not Settings.Get("ReduceEffects") then
		c.Shine.Offset = Vector2.new(math.sin(clock * NAME_SPEED) * NAME_SWAY, 0)
	end
	if c.Hitbox then
		c.Hitbox.CFrame = CFrame.new(at + Vector3.new(0, 3.2 * SCALE, 0)) * CFrame.lookAlong(Vector3.zero, c.Facing)
	end
end

local function track(player: Player)
	local c: Companion = {
		Fine = false, Level = 0, Retry = 0, Distance = 0, Position = Vector3.zero, Offset = Vector3.zero, Facing = Vector3.new(0, 0, -1), Ground = 0, Lean = 0,
		NextTrick = os.clock() + math.random(5, 15), Placed = false,
	}
	companions[player] = c
	local function read()
		local json = player:GetAttribute("Showcase")
		local ok, show = pcall(function()
			return HttpService:JSONDecode(json :: string)
		end)
		c.Show = if type(json) == "string" and ok and type(show) == "table" and type(show.Parts) == "table" then show else nil
		if c.Rig then
			if c.Show then
				build(player, c, c.Fine)
			else
				drop(c)
			end
		end
	end
	player:GetAttributeChangedSignal("Showcase"):Connect(read)
	read()
	local function readEmote()
		local value = player:GetAttribute("Emote")
		local id = if type(value) == "string" then string.split(value, ":")[1] else nil
		c.Emote = if id and RobotRig.Animations[id] then id else nil
	end
	player:GetAttributeChangedSignal("Emote"):Connect(readEmote)
	readEmote()
end

local started = false
function Companions.Init()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "Companions"
	folder.Parent = workspace
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		local c = companions[player]
		companions[player] = nil
		if c then
			drop(c)
		end
	end)

	local me = Players.LocalPlayer :: Player
	local playerGui = me:WaitForChild("PlayerGui")
	table.insert(MeshRobots.OnShort, function(): boolean
		local furthest: Player? = if companions[me] and companions[me].Rig and companions[me].Level == 0 then me else nil
		for player, c in if furthest then {} else companions do
			if c.Rig and c.Level < 2 and not c.Rig.Short and (furthest == nil or c.Distance > companions[furthest].Distance) then
				furthest = player
			end
		end
		if furthest == nil then
			return false
		end
		local c = companions[furthest]
		c.Level = if furthest == me and c.Level == 0 then 1 else 2
		c.Retry = os.clock() + RETRY_SECONDS
		build(furthest, c, c.Fine)
		return true
	end)
	local shown: { [Player]: { Root: BasePart, Humanoid: Humanoid, Distance: number } } = {}
	local sinceSort = math.huge
	local function sort()
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local ignore: { Instance } = { folder }
		local near = {}
		for player, c in companions do
			local character = player.Character
			if character then
				table.insert(ignore, character)
			end
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local away = player:GetAttribute("Fighting") == true or (player == me and playerGui:FindFirstChild("CombatHUD") ~= nil)
			if c.Show and not away and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
				local distance = (root.Position - eye).Magnitude
				if distance < (if c.Rig then HIDE_DISTANCE else SHOW_DISTANCE) then
					table.insert(near, { Player = player, Root = root, Humanoid = humanoid, Distance = if player == me then 0 else distance })
				end
			end
		end
		params.FilterDescendantsInstances = ignore
		table.sort(near, function(a, b)
			return a.Distance < b.Distance
		end)
		table.clear(shown)
		local built = false
		for i = 1, math.min(#near, MAX_SHOWN) do
			local n = near[i]
			local c = companions[n.Player]
			c.Distance = n.Distance
			if c.Rig and (c.Level > 0 or c.Rig.Short) and not built and os.clock() > c.Retry then
				c.Retry = os.clock() + RETRY_SECONDS
				local better = if n.Player == me and c.Level <= 1 and not c.Rig.Short then 0 elseif n.Player == me then 1 else 0
				if MeshRobots.Room(if n.Player == me and better == 0 then FULL else LIGHT) then
					c.Level = better
					built = true
					build(n.Player, c, c.Fine)
				end
			end
			local fine = n.Distance < (if c.Fine then LEAVE_CLOSE else CLOSE)
			if (c.Rig == nil or c.Fine ~= fine) and not built then
				built = true -- one new robot at a time keeps the frame rate steady
				build(n.Player, c, fine)
			end
			if c.Rig then
				shown[n.Player] = n
			end
		end
		for player, c in companions do
			if c.Rig and shown[player] == nil then
				drop(c)
			end
		end
	end
	RunService.PreRender:Connect(function(dt)
		sinceSort += dt
		if sinceSort > 0.25 then
			sinceSort = 0
			sort()
		end
		for player, n in shown do
			local c = companions[player]
			if c and c.Rig and n.Root.Parent then
				step(c, n.Root, n.Humanoid, math.min(dt, 0.1))
			end
		end
	end)
end

return Companions
