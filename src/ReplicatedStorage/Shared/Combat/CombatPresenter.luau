--!strict
-- CombatPresenter
-- Owner: Person 2 (Combat). Client-only.
--
-- Plays a battle packet (Combat_BattleStarted) in the world: two animated robots in the arena, effects,
-- the fight camera and the HUD. The server decides everything; the only thing that goes back to it is which timing
-- circles were hit (CircleGame), and it answers with how the rest of the fight changed (Update).
--
-- Arena: uses Person 3's markers (parts with attribute ArenaMarker = RedCorner / BlueCorner /
-- RedEntrance / BlueEntrance). Side A fights from the red corner, B from the blue one. Without markers it
-- stages the fight in front of the local player.
--
-- Hooks for other systems (crowds, arena screens, sounds):
--   CombatPresenter.Crowd:  BindableEvent, Fire(reaction: "Cheer" | "Ooh" | "Gasp" | "Roar", intensity 0-1)
--   CombatPresenter.Moment: BindableEvent, Fire(kind: string, data: table)   kinds: Intro, Fight, Hit, Crit,
--     Dodge, Block, Ability, Mechanic, KO, GameEnd, Victory, Finished
--
--   local presenter = CombatPresenter.new(packet)
--   presenter:Update(update)          when Combat_BattleUpdate arrives (BattlePatch)
--   presenter:ShowSummary(summary, reward?)   when Combat_BattleFinished arrives; ShowRewards(reward) if it comes later
--   presenter.Finished:Connect(fn)    after the player closes the result (or it times out)
--   presenter:Destroy()

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
local MatchPlayback = require(script.Parent.MatchPlayback) :: any
local RobotRig = require(script.Parent.RobotRig) :: any
local CombatEffects = require(script.Parent.CombatEffects) :: any
local CombatHUD = require(script.Parent.CombatHUD) :: any
local CutsceneFx = require(script.Parent.CutsceneFx)
local DroneCam = require(script.Parent.DroneCam) :: any
local FightMotion = require(script.Parent.FightMotion)
local FightChoreography = require(script.Parent.FightChoreography)
local FightDamage = require(script.Parent.FightDamage) :: any
require(script.Parent.BossScenes)
local CombatNet = require(script.Parent.CombatNet) :: any
local BattlePatch = require(script.Parent.BattlePatch) :: any
local CircleGame = require(script.Parent.CircleGame) :: any
local VersusIntro = require(script.Parent.VersusIntro) :: any
local CombatOpponents = require(ReplicatedStorage.Config.CombatOpponents) :: any

local P = CombatConfig.Presentation
local COLORS = P.Colors

local CombatPresenter = {}
CombatPresenter.__index = CombatPresenter

-- The player's comfort settings, from Core's Settings (Config.Settings): ReducedMotion turns off camera
-- shake, slow motion and the banner pop; SoundEffects = false mutes combat sounds; CameraShake 0..1 = how much of the
-- shake is left. Missing = defaults.
function CombatPresenter.ComfortFrom(settings: any?): any
	local s = if type(settings) == "table" then settings else {}
	return { ReducedMotion = s.ReducedMotion == true, SoundEffects = s.SoundEffects ~= false, CameraShake = if type(s.CameraShake) == "number" then math.clamp(s.CameraShake, 0, 1) else 1 }
end
-- The player's last choice of the 2x button, kept for their next fights this session.
CombatPresenter.WantFast = false
-- "Auto next fight" on the victory card, kept for the session: after a win the next fight starts by itself.
CombatPresenter.AutoNext = false
-- Fired when the victory card has put the player in the PvP queue and closed (CombatClient shows the search).
CombatPresenter.Searching = Instance.new("BindableEvent")
CombatPresenter.Crowd = Instance.new("BindableEvent")
CombatPresenter.Moment = Instance.new("BindableEvent")

-- Seconds from the start of each attack animation to its impact frame (from the Blender keys).
local CONTACT = { Jab = 4 / 30, Cross = 5 / 30, Heavy = 12 / 30, Titan = 16 / 30 }
local ATTACK_ANIMS = { Jab = true, Cross = true, Heavy = true, Titan = true }
-- Follow-up strikes happen in the same engine tick as the strike they follow; show them just after it.
local FOLLOW_UP = { Combo = true, Counter = true }
local BUFF_ABILITIES = { Overdrive = true, ReinforcedGuard = true, AdrenalineSurge = true, CriticalProtocol = true, EmpBurst = true, TitanPunch = true, NaniteRepair = true, PhaseShift = true, BerserkProtocol = true, TurboFlurry = true, RoyalDecree = true, Nightmare = true }

local function other(side: string): string
	return if side == "A" then "B" else "A"
end

local function attackAnim(event: any, fighter: any, alternate: boolean): string
	if event.Kind == "Titan" then
		return "Titan"
	elseif event.Kind == "Inferno" or event.Heavy then
		return "Heavy"
	elseif event.Kind == "Combo" then
		return "Cross"
	elseif (CombatConfig.Styles[fighter.Style] or {}).Heavy then
		return "Heavy"
	end
	return if alternate then "Cross" else "Jab"
end

CombatPresenter.AttackAnim = attackAnim

-- The Config/Sounds name of a punch that lands. `anim` is the swing it was thrown with.
function CombatPresenter.HitSound(event: any, anim: string): string
	if event.Kind == "Titan" then
		return "TitanHit"
	elseif event.Kind == "Inferno" then
		return "InfernoHit"
	elseif event.Heavy or anim == "Heavy" then
		return "Heavy"
	end
	return if anim == "Cross" then "Cross" else "Jab"
end

-- Every swing of a battle in order, with when it must start (battle time) for its impact to be on time.
function CombatPresenter.Windups(packet: any): { any }
	local windups = {}
	local t = packet.Intro
	for g, game in packet.Games do
		if g > 1 then
			t += packet.Gap
		end
		local alternate = { A = false, B = false }
		for _, e in game.Events do
			if e.Type == "Attack" then
				local anim = attackAnim(e, packet.Fighters[e.Actor], alternate[e.Actor])
				if anim == "Jab" or anim == "Cross" then
					alternate[e.Actor] = not alternate[e.Actor]
				end
				table.insert(windups, {
					At = t + e.T - (if FOLLOW_UP[e.Kind] then 0 else CONTACT[anim]),
					Side = e.Actor,
					Anim = anim,
					Event = e,
				})
			end
		end
		t += game.Duration
	end
	table.sort(windups, function(a, b)
		return a.At < b.At
	end)
	return windups
end

---------------------------------------------------------------- Arena

local function findArena(near: Vector3?, ringId: number?): { [string]: BasePart }
	local sets: { [Instance]: { [string]: BasePart } } = {}
	-- A battle given a ring (Person 3's CombatRing models) plays in that ring's markers.
	local searchIn: { Instance } = { workspace }
	if ringId then
		for _, ring in CollectionService:GetTagged(CombatConfig.Rings.Tag) do
			if ring:GetAttribute("RingId") == ringId then
				searchIn = { ring }
				break
			end
		end
	end
	local descendants = {}
	for _, root in searchIn do
		for _, d in root:GetDescendants() do
			table.insert(descendants, d)
		end
	end
	for _, inst in descendants do
		if inst:IsA("BasePart") then
			local marker = inst:GetAttribute("ArenaMarker")
			if type(marker) == "string" then
				-- markers of one arena share a parent model
				local key = inst:FindFirstAncestorWhichIsA("Model") or workspace
				sets[key] = sets[key] or {}
				sets[key][marker] = inst
			end
		end
	end
	local best, bestDistance = {}, math.huge
	for _, set in sets do
		if set.RedCorner and set.BlueCorner then
			local d = if near then (set.RedCorner.Position - near).Magnitude else 0
			if d < bestDistance then
				best, bestDistance = set, d
			end
		end
	end
	return best
end

local function groundAt(position: Vector3, ignore: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -200, 0), params)
	return if hit then hit.Position else position
end

---------------------------------------------------------------- Setup

function CombatPresenter.new(packet: any, options: any?)
	local opts = options or {}
	local self = setmetatable({}, CombatPresenter)
	self.Packet = packet
	self.YourSide = packet.YourSide
	self.Playback = MatchPlayback.new(packet)
	self.Finished = Instance.new("BindableEvent")
	self._connections = {}
	self._delayed = {} -- { At (battle time), Fn }
	self._auras = { A = {}, B = {} }
	self._knock = { A = 0, B = 0 }
	self._alternate = { A = false, B = false }
	self._winners = {}
	self._slowUntil = 0
	self._done = false
	-- Where the server says the fight is (battle seconds) and how fast it plays; slow motion falls behind it
	-- for a moment and then catches up.
	self._clock = { At = os.clock(), Position = packet.Elapsed or 0, Speed = packet.Speed or 1 }
	self._votes = 0

	local player = Players.LocalPlayer
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

	self.Effects = CombatEffects.new(workspace)
	self.ReducedMotion = opts.ReducedMotion == true
	self.Effects.NoShake = self.ReducedMotion
	self.Effects.ShakeScale = if type(opts.CameraShake) == "number" then math.clamp(opts.CameraShake, 0, 1) else 1
	self.Effects.Muted = opts.SoundEffects == false
	local ignore: { Instance } = { self.Effects.Folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end

	-- Where the fight happens.
	local arena = opts.Arena or findArena(root and root.Position, if type(packet.RingId) == "number" then packet.RingId else nil)
	local red, blue
	if arena.RedCorner and arena.BlueCorner then
		red, blue = arena.RedCorner.Position, arena.BlueCorner.Position
	else
		local origin = if root then root.Position + root.CFrame.LookVector * 22 else Vector3.new(0, 0, 0)
		local right = if root then root.CFrame.RightVector else Vector3.xAxis
		red, blue = origin - right * 12, origin + right * 12
	end
	local centre = (red + blue) / 2
	local axis = Vector3.new(blue.X - red.X, 0, blue.Z - red.Z)
	axis = if axis.Magnitude > 0.1 then axis.Unit else Vector3.xAxis
	centre = groundAt(centre, ignore)
	self.Centre = centre
	self.Axis = axis
	local gap = P.FightGap * P.RigScale
	self._fightPos = { A = centre - axis * gap / 2, B = centre + axis * gap / 2 }
	self._motion = FightMotion.new(packet, gap)
	self._side = axis:Cross(Vector3.yAxis)
	local function corner(part: BasePart?, fallback: Vector3): Vector3
		return groundAt(if part then part.Position else fallback, ignore)
	end
	self._startPos = {
		A = corner(arena.RedEntrance or arena.RedCorner, centre - axis * gap * 2.2),
		B = corner(arena.BlueEntrance or arena.BlueCorner, centre + axis * gap * 2.2),
	}

	-- Robots.
	self.Rigs = {}
	self._room = { A = 0, B = 0 } -- how far each has stepped back from a falling robot
	self.Damage = {} -- how battered each robot looks (FightDamage)
	self._koClips = {} -- how each of them went down
	for _, side in { "A", "B" } do
		local f = packet.Fighters[side]
		local visual = f.Visual
		local tint = if type(visual) == "table" and typeof(visual.Tint) == "Color3" then visual.Tint
			elseif visual == nil and typeof(f.Color) == "Color3" then f.Color else nil
		local scale = P.RigScale * (if f.Boss then 1.25 else 1)
		local rig = RobotRig.new(visual, { Scale = scale, Tint = tint, Name = "Robot" .. side, Parent = self.Effects.Folder })
		self.Rigs[side] = rig
		table.insert(ignore, rig.Model)
		self.Damage[side] = FightDamage.new(rig, {
			Folder = self.Effects.Folder, Calm = self.ReducedMotion,
			Sound = function(name: string, position: Vector3, volume: number)
				self.Effects:Sound(name, position, volume)
			end,
		})
		-- Every foot that comes down is heard, and a heavy one raises dust.
		rig.OnFoot = function(position: Vector3, strength: number)
			self.Effects:Sound(P.Sounds.Step, position, (if f.Boss then 1.1 else 0.7) * strength)
			if strength * rig.Scale > 0.9 then
				self.Effects:Dust(position, 0.12 * strength, rig.Scale)
			end
		end
	end
	self:_placeAt("A", self._startPos.A)
	self:_placeAt("B", self._startPos.B)
	-- This ring's ropes fade while the fight is on screen, and the camera may look through them.
	self._ropes = {}
	for _, ring in CollectionService:GetTagged(CombatConfig.Rings.Tag) do
		if packet.RingId ~= nil and ring:GetAttribute("RingId") == packet.RingId then
			for _, d in ring:GetDescendants() do
				if d:IsA("BasePart") and (d.Name == "Rope" or string.match(d.Name, "^Post%d?$")) then
					d.LocalTransparencyModifier = P.RopeFade or 0
					table.insert(self._ropes, d)
					table.insert(ignore, d)
				end
			end
		end
	end
	self._cameraIgnore = ignore -- effects (with both robots), player characters and ropes

	-- The attack wind-ups we'll need to start early, in battle time.
	self._windups = CombatPresenter.Windups(packet)
	self._swing = {} -- the swing each attack was thrown with, for its sound
	self._windupIndex = 1
	self._scenes = {} -- cosmetic knock-outs and the victory cutscene (CutsceneFx)
	while self._windups[self._windupIndex] and self._windups[self._windupIndex].At < self.Playback:GetTime() do
		self._windupIndex += 1
	end

	-- HUD and camera.
	self.HUD = CombatHUD.new()
	self.HUD.ReducedMotion = self.ReducedMotion
	self.HUD:SetFighters(packet)
	local voters = if self.YourSide then packet.SpeedVoters or 1 else 0
	self.HUD:SetSpeed(self._clock.Speed, 0, voters)
	if self.YourSide then
		self.HUD:OnSpeed(function()
			CombatPresenter.WantFast = not CombatPresenter.WantFast
			task.spawn(CombatNet.SetSpeed, CombatPresenter.WantFast)
		end)
		if CombatPresenter.WantFast then
			task.spawn(CombatNet.SetSpeed, true)
		end
	end
	-- The timing circles, only for the two who fight.
	self._circlesHit = 0
	if self.YourSide then
		self.Circles = CircleGame.new(self.HUD.Gui, {
			Calm = self.ReducedMotion,
			Sound = function(name: string)
				self.Effects:Sound(name)
			end,
			OnHit = function(kind: string, beat: number)
				self:_circleHit(kind, beat)
			end,
		})
	end
	self:_syncBars()
	-- The crowd is heard as well as seen; one reaction at a time, a bigger one may cut in.
	local crowdUntil, crowdLevel = 0, 0
	table.insert(self._connections, CombatPresenter.Crowd.Event:Connect(function(reaction, intensity)
		local level = tonumber(intensity) or 0.5
		if os.clock() > crowdUntil or level > crowdLevel + 0.2 then
			crowdUntil, crowdLevel = os.clock() + 1.6, level
			self.Effects:Sound(P.CrowdSounds[reaction], nil, 0.35 + 0.65 * level)
		end
	end))
	self._camera = workspace.CurrentCamera
	-- Entering your own fight: the versus screen closes over the map, and the ring is there when it opens.
	self._shownAt = 0
	if self.YourSide and self.Playback:GetTime() <= 0 then
		self:_versus()
		self._shownAt = os.clock() + VersusIntro.CoverSeconds
		self.HUD.Gui.Enabled = false
	end
	if P.TakeCamera and self._camera then
		self._previousCamera = { Type = self._camera.CameraType, Subject = self._camera.CameraSubject, FieldOfView = self._camera.FieldOfView }
		if self._shownAt == 0 then
			self._camera.CameraType = Enum.CameraType.Scriptable
			self._camera.FieldOfView = P.FieldOfView
		end
	end
	self._focus = nil -- side the camera leans toward (KO)
	self._hero = nil -- side it looks at from the front (the winner)
	self._punchIn = 0 -- 0..1: how much a big hit pulls the picture in
	self._orbit = 0 -- where the camera is around the ring, in radians from the side view
	-- Spectators get the camera drones' view: a slow flight around the ring. Fighters keep the steady side view.
	if self.YourSide == nil and not self.ReducedMotion then
		self._drone = DroneCam.new(0.3)
		self._droneFrame = CFrame.fromMatrix(centre, axis, Vector3.yAxis)
	end
	self:_showOnScreens()

	if self.Playback:GetTime() <= 0 then
		self:_intro()
	else
		self:_jumpIn()
	end
	table.insert(self._connections, RunService.RenderStepped:Connect(function(dt)
		self:_update(dt)
	end))
	return self
end

-- Person 3's arena screens (parts with attribute ArenaScreen) show this fight's matchup while it plays,
-- on this client only. Destroy puts their text back unless something else changed it meanwhile.
function CombatPresenter:_showOnScreens()
	self._screens = {}
	local a, b = self.Packet.Fighters.A, self.Packet.Fighters.B
	local text = string.upper(string.format("%s\nVS\n%s", tostring(a.OwnerName or a.Name), tostring(b.OwnerName or b.Name)))
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("BasePart") and inst:GetAttribute("ArenaScreen") ~= nil and (inst.Position - self.Centre).Magnitude < 150 then
			local labelInst = inst:FindFirstChildWhichIsA("SurfaceGui")
			local textLabel = labelInst and labelInst:FindFirstChildWhichIsA("TextLabel")
			if textLabel then
				table.insert(self._screens, { Label = textLabel, Old = textLabel.Text, New = text })
				textLabel.Text = text
			end
		end
	end
end

function CombatPresenter:_placeAt(side: string, position: Vector3)
	local facing = self._fightPos[other(side)]
	local look = Vector3.new(facing.X - position.X, 0, facing.Z - position.Z)
	if look.Magnitude < 0.1 then
		look = if side == "A" then self.Axis else -self.Axis
	end
	local base = CFrame.lookAt(position, position + look)
	local turned = self._turned
	if turned and turned.Side == side then
		base = base:Lerp(CFrame.lookAt(position, position + turned.Look), math.clamp((self.Playback:GetTime() - turned.At) / 0.35, 0, 1))
	end
	self.Rigs[side]:SetBase(base)
end

-- The versus screen of your own fight: who against whom, and what it is about.
function CombatPresenter:_versus()
	local packet = self.Packet
	local function side(key: string): any
		local f = packet.Fighters[key]
		local style = CombatConfig.Styles[f.Style]
		local sub = {}
		if f.OwnerName then
			table.insert(sub, tostring(f.Name))
		elseif style then
			table.insert(sub, style.DisplayName)
		end
		if type(f.PowerRating) == "number" then
			table.insert(sub, "Power " .. math.floor(f.PowerRating + 0.5))
		end
		local visual = f.Visual
		return {
			Name = tostring(f.OwnerName or f.Name or "?"), Sub = table.concat(sub, "  ·  "), Color = COLORS[key], Visual = visual,
			Tint = if type(visual) == "table" and typeof(visual.Tint) == "Color3" then visual.Tint elseif visual == nil and typeof(f.Color) == "Color3" then f.Color else nil,
		}
	end
	local b = packet.Fighters.B
	local rules = CombatConfig.ChallengeRules[packet.Rule or "Classic"]
	local title = if b.Boss then "BOSS FIGHT  ·  LEVEL " .. tostring(b.Level)
		elseif b.Level then "CAMPAIGN  ·  LEVEL " .. b.Level
		elseif packet.Mode == "Tutorial" then "FIRST FIGHT"
		elseif rules and rules ~= CombatConfig.ChallengeRules.Classic then string.upper(rules.DisplayName)
		else string.upper(tostring(packet.Mode))
	if packet.BestOf > 1 then
		title ..= "  ·  BEST OF " .. packet.BestOf
	end
	VersusIntro.Play({ Title = title, Boss = b.Boss, Calm = self.ReducedMotion, A = side("A"), B = side("B") })
	self._introFrom = math.min(VersusIntro.OpenAt - 0.15, packet.Intro - 0.8)
end

-- Entrances: both robots walk from their corner to the centre; bosses get a heavier entrance. In your own fight they
-- set off as the versus screen opens.
function CombatPresenter:_intro()
	local packet = self.Packet
	local own = self._introFrom ~= nil
	local from_ = self._introFrom or 0
	local walk = math.max(packet.Intro - from_ - (if own then 0.7 else 0.9), 0.3)
	for _, side in { "A", "B" } do
		local rig = self.Rigs[side]
		local from, to = self._startPos[side], self._fightPos[side]
		local function enter()
			rig:Play("Walk")
			self:_tween(walk, function(a)
				self:_placeAt(side, from:Lerp(to, a))
			end, function()
				if own or not rig:Taunt() then -- in your own fight it already showed off on the versus screen
					rig:Play("Idle", { Fade = 0.2 })
				end
			end)
		end
		if own then
			self:_later(from_, enter)
		else
			enter()
		end
	end
	local b = packet.Fighters.B
	if own then
		self:_later(math.max(packet.Intro - 1.25, 0), function()
			self.HUD:Banner("READY?", Color3.new(1, 1, 1), 0.85)
		end)
		if b.Boss then
			self.Effects:Shake(0.6)
		end
		CombatPresenter.Crowd:Fire(if b.Boss then "Roar" else "Cheer", if b.Boss then 1 else 0.6)
	elseif b.Boss then
		self.HUD:Banner("BOSS: " .. string.upper(b.Name or "?"), Color3.fromRGB(255, 80, 60), packet.Intro - 0.6)
		self.Effects:Shake(0.6)
		CombatPresenter.Crowd:Fire("Roar", 1)
	else
		self.HUD:Banner(string.upper(packet.Fighters.A.OwnerName or packet.Fighters.A.Name or "?") .. "  VS  " .. string.upper(b.OwnerName or b.Name or "?"), nil, packet.Intro - 0.6)
		CombatPresenter.Crowd:Fire("Cheer", 0.5)
	end
	self.Effects:Sound(P.Sounds.Bell)
	CombatPresenter.Moment:Fire("Intro", { Packet = packet })
end

-- Puts both robots where their footwork has them now, facing each other.
function CombatPresenter:_walk()
	local a, b, speedA, speedB = self._motion:Track(self.Playback:GetTime())
	local function world(p: Vector3): Vector3
		return self.Centre + self.Axis * p.X + self._side * p.Z
	end
	self._fightPos.A, self._fightPos.B = world(a), world(b)
	for side, speed in { A = speedA, B = speedB } do
		self:_placeAt(side, self._fightPos[side])
		self.Rigs[side]:SetStride(if self.Rigs[side]:IsDown() then 0 else speed / P.StrideSpeed)
	end
end

-- Spectator joining late: robots already in place.
function CombatPresenter:_jumpIn()
	self:_walk()
	local state = self.Playback:GetState()
	for _, side in { "A", "B" } do
		if state.Health[side] <= 0 then
			self:_lieDown(side)
		end
	end
end

-- Straight to how it ends: on the floor, lights out.
function CombatPresenter:_lieDown(side: string)
	self.Rigs[side]:Play(self._koClips[side] or self:_koAnim(side, nil), { Fade = 0 })
	self.Rigs[side]:Step(10)
	self.Damage[side]:Set(0)
	self.Damage[side]:PowerDown(0, 0.05)
end

-- Runs fn(alpha) every frame for `seconds` of battle time (follows slow motion), then done().
function CombatPresenter:_tween(seconds: number, fn: (number) -> (), done: (() -> ())?)
	local start = self.Playback:GetTime()
	local entry
	entry = {
		Every = function(now: number): boolean
			local a = math.clamp((now - start) / seconds, 0, 1)
			fn(a)
			if a >= 1 then
				if done then
					done()
				end
				return true
			end
			return false
		end,
	}
	self._tweens = self._tweens or {}
	table.insert(self._tweens, entry)
end

function CombatPresenter:_later(delay: number, fn: () -> ())
	table.insert(self._delayed, { At = self.Playback:GetTime() + delay, Fn = fn })
end

---------------------------------------------------------------- Per frame

function CombatPresenter:_update(dt: number)
	if self._done then
		return
	end
	local now = os.clock()
	if self._slowUntil > 0 and now >= self._slowUntil then
		self._slowUntil = 0
	end
	local clock = self._clock
	if self._slowUntil > 0 then
		self.Playback:SetSpeed(P.SlowMoSpeed)
	else
		local behind = clock.Position + (now - clock.At) * clock.Speed - self.Playback:GetTime()
		self.Playback:SetSpeed(clock.Speed * (1 + 0.3 * math.clamp(behind, 0, 1)))
	end
	local speed = self.Playback:GetSpeed()
	local steps = self.Playback:Advance(dt)
	local time = self.Playback:GetTime()

	-- Start wind-ups before their impact.
	local w = self._windups[self._windupIndex]
	while w and w.At <= time do
		self:_swingAt(w)
		self._windupIndex += 1
		w = self._windups[self._windupIndex]
	end
	for _, step in steps do
		self:_step(step)
	end
	local i = 1
	while i <= #self._delayed do
		local d = self._delayed[i]
		if d.At <= time then
			table.remove(self._delayed, i)
			d.Fn()
		else
			i += 1
		end
	end
	if self._tweens then
		local j = 1
		while j <= #self._tweens do
			if self._tweens[j].Every(time) then
				table.remove(self._tweens, j)
			else
				j += 1
			end
		end
	end

	if time >= self.Packet.Intro then
		self:_walk()
	end
	-- Knockback springs back; robots animate at the playback speed (slow motion slows them too).
	for side, rig in self.Rigs do
		self._knock[side] *= math.exp(-dt * speed * 5)
		-- The winner makes room for the one who is falling.
		local loser = self.Rigs[other(side)]
		local falling = loser:IsDown() and not rig:IsDown()
		local room = if falling then math.max(FightChoreography.Room(rig, loser), self._room[side]) else 0
		self._room[side] += (room - self._room[side]) * (1 - math.exp(-6 * dt * speed))
		rig.Offset = Vector3.new(0, 0, self._knock[side] + self._room[side])
		local watching = not rig:IsDown() and self._hero ~= side
		rig:LookAt(if watching then self.Rigs[other(side)]:GetHead() - Vector3.new(0, 0.7 * rig.Scale, 0) else nil)
		rig:Step(dt * speed)
		self.Damage[side]:Step(dt * speed)
	end
	self:_thud(dt * speed)
	for _, scene in self._scenes do
		scene:Step(dt * speed * (scene.Speed or 1))
	end
	self:_syncBars()
	self.HUD:Step(dt * speed)
	self:_updateCamera(dt)
end

-- The moment a falling body meets the floor: heard, felt, and dust. Read off the robot itself, so it fits every way of
-- going down, in slow motion too.
function CombatPresenter:_thud(dt: number)
	local fall = self._fall
	if fall == nil or dt <= 0 then
		return
	end
	local rig = self.Rigs[fall.Side]
	local torso = rig:GetPart("Torso")
	if not rig:IsDown() or torso == nil then
		self._fall = nil
		return
	end
	local height = (torso.Position.Y - rig.Base.Position.Y) / rig.Scale
	local speed = (height - (fall.Height or height)) / dt
	fall.Height = height
	if speed < -3 then
		fall.Falling = math.min(fall.Falling or 0, speed)
	elseif fall.Falling and speed > -1 then
		local hard = math.clamp(-fall.Falling / 9, 0.3, 1)
		fall.Falling = nil
		fall.Count = (fall.Count or 0) + 1
		local at = Vector3.new(torso.Position.X, rig.Base.Position.Y, torso.Position.Z)
		self.Effects:Sound("BodyFall", at, hard)
		self.Effects:Dust(at, hard * (if height < 1.6 then 1 else 0.45), rig.Scale)
		self.Effects:Shake(0.55 * hard)
		self.Effects:Kick(Vector3.new(0, -1, 0), 0.35 * hard)
		if height < 1.6 or fall.Count >= 4 then
			self._fall = nil
		end
	end
end

-- A blow starts: the robot drives in as far as its own reach needs, so the fist ends on the armour.
function CombatPresenter:_swingAt(w: any)
	local rig, target = self.Rigs[w.Side], self.Rigs[other(w.Side)]
	rig:Play(w.Anim, { Fade = 0.05 })
	self._swing[w.Event] = w.Anim
	local contact = CONTACT[w.Anim]
	local missing = self._motion.Gap - rig:ReachOf(w.Anim) - 0.75 * target.Scale
	rig:Lunge(math.clamp(missing, 0, 1.9 * rig.Scale), contact, if contact > 0.3 then 0.4 else 0.24)
	local chest = rig:GetChest()
	self.Effects:Sound(if w.Anim == "Titan" then "SwingTitan" elseif w.Anim == "Heavy" then "SwingHeavy" else "Swing", chest)
	if contact > 0.3 then -- the machine winding up, and the picture drawing back with it
		self.Effects:Sound("Servo", chest, 0.6 * rig.Scale / P.RigScale)
		self._brace = 1
	end
end

-- Where a blow lands on the other robot, and which way it drives: from the fist itself when that is close, as it is for
-- all blows that were seen coming.
function CombatPresenter:_impact(e: any): (Vector3, Vector3, string)
	local attacker, target = self.Rigs[e.Actor], self.Rigs[e.Target]
	local chest = target:GetChest()
	local across = (chest - attacker:GetChest()) * Vector3.new(1, 0, 1)
	across = if across.Magnitude > 0.1 then across.Unit else attacker.Base.LookVector
	local fist, velocity = attacker:Fist(self._swing[e] or "Jab")
	local at, way = chest, across
	if (fist - chest).Magnitude < 3.2 * target.Scale then
		-- no deeper than the front of the armour
		local depth = (fist - chest):Dot(across)
		at = fist - across * math.max(depth, -0.4 * target.Scale)
		if velocity.Magnitude > 1 then
			way = (across + velocity.Unit * 0.7).Unit
		end
	end
	local where = if at.Y > chest.Y + 0.75 * target.Scale then "Head" else "Body"
	return at, way, where
end

function CombatPresenter:_syncBars()
	local state = self.Playback:GetState()
	local game = self.Packet.Games[state.Game]
	for _, side in { "A", "B" } do
		local maxEnergy = game.MaxEnergy and game.MaxEnergy[side] or 100
		self.HUD:SetBars(side, state.Health[side], game.StartHealth[side], state.Energy[side], maxEnergy)
		if state.Phase == "Fighting" then
			self.Damage[side]:Set(state.Health[side] / math.max(game.StartHealth[side], 1))
		end
	end
	local start = self.Packet.Intro
	for g = 1, state.Game - 1 do
		start += self.Packet.Games[g].Duration + self.Packet.Gap
	end
	if state.Phase == "Fighting" then
		self.HUD:SetTimer(self.Playback:GetTime() - start)
		if self.Circles then
			self.Circles:Step(state.Game, self.Playback:GetTime() - start, game.Duration, self._clock.Speed)
		end
	elseif self.Circles then
		self.Circles:Clear()
	end
end

function CombatPresenter:_updateCamera(dt: number)
	local camera = self._camera
	if self._shownAt > 0 then
		if os.clock() < self._shownAt then
			return -- the versus screen is still closing over the map
		end
		self._shownAt = 0
		self.HUD.Gui.Enabled = true
		if P.TakeCamera and camera then
			camera.CameraType = Enum.CameraType.Scriptable
		end
	end
	if not (P.TakeCamera and camera) then
		return
	end
	if self._drone and not self._victory then
		local down = self._focus
		local look = (self._fightPos.A + self._fightPos.B) / 2
		if down then
			look = look:Lerp(self._fightPos[down], 0.7)
		end
		local seen = self._droneFrame:PointToObjectSpace(look)
		self._drone:Step(dt, Vector3.new(seen.X, if down then 2.8 else 4.4, seen.Z), { Close = down ~= nil })
		camera.FieldOfView = self._drone.FieldOfView
		camera.CFrame = self._droneFrame * self._drone:GetCFrame() * CFrame.new(self.Effects:ShakeOffset(dt, P.MaxShake * 0.5))
		return
	end
	-- The camera goes round with the fighters, a little late, so they really turn in the picture while your
	-- robot stays on its side. It starts high and wide, comes in for big hits, drops low for the knock-out
	-- and ends in front of the winner. Reduced Motion keeps the steady side view.
	local time = self.Playback:GetTime()
	local calm = self.ReducedMotion
	local a, b = self.Rigs.A.Base.Position, self.Rigs.B.Base.Position
	local mid = (a + b) / 2
	local between = b - a
	if not calm and time >= self.Packet.Intro then
		local angle = math.atan2(between:Dot(self._side), between:Dot(self.Axis))
		local turn = (angle - self._orbit + math.pi) % (2 * math.pi) - math.pi
		self._orbit += turn * (1 - math.exp(-dt * 1.4))
	end
	self._punchIn *= math.exp(-dt * 3.5)
	-- A big blow being wound up: the picture draws back a touch before it lands.
	self._brace = math.max(0, (self._brace or 0) - dt / 0.45)
	self._drawn = (self._drawn or 0) + ((if calm then 0 else self._brace) - (self._drawn or 0)) * (1 - math.exp(-dt * 7))
	self._cameraTime = (self._cameraTime or 0) + dt
	local from = self._introFrom or 0
	local entrance = if calm then 0 else 1 - math.clamp((time - from) / math.max(self.Packet.Intro - from, 0.1), 0, 1)
	entrance *= entrance
	-- The entrance: the camera swings in from one side, down to the ring.
	local orbit = self._orbit + entrance * 1.1 + (if calm then 0 else 0.2 * math.sin(self._cameraTime * 0.33))
	local out = self.Axis * -math.sin(orbit) + self._side * math.cos(orbit)
	local distance = P.CameraDistance + math.max(0, between.Magnitude - 9) * 0.45 + entrance * 16 + 1.3 * self._drawn
	local height = P.CameraHeight + entrance * 9 + (if calm then 0 else 1.6 * math.sin(self._cameraTime * 0.21))
	local target = mid + Vector3.new(0, 2.7 * P.RigScale, 0)
	if self._hero and not calm then
		local rig = self.Rigs[self._hero]
		local facing = rig.Base.LookVector
		out = (facing * 0.8 + out * 0.6).Unit
		target = rig:GetChest() + Vector3.new(0, 0.6, 0)
		distance, height = 13 * rig.Scale / P.RigScale, 1.5
		local angle, away, up = nil, nil, nil
		if self._victory then
			angle, away, up = self._victory:Camera()
		end
		if angle then -- the cutscene's own camera
			local torso = rig:GetPart("Torso")
			out = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(rig.Base:VectorToObjectSpace(facing))
			out = rig.Base:VectorToWorldSpace(out)
			target = (if torso then torso.Position else target) + Vector3.new(0, 0.4 * rig.Scale, 0)
			distance, height = away * rig.Scale / P.RigScale, up * rig.Scale / P.RigScale
		end
	elseif self._focus then
		-- Low and close, and slowly on round the one who is going down.
		target = target:Lerp(self.Rigs[self._focus]:GetChest(), 0.7)
		distance *= 0.7
		height = 2.6
		if not calm then
			self._orbit += dt * 0.22 * (if self._focus == "A" then 1 else -1)
			local angle, away, up = nil, nil, nil
			if self._koScene then
				angle, away, up = self._koScene:Camera()
			end
			if angle then
				-- From the side the camera was on, never through the one who stands in front.
				local rig = self.Rigs[self._focus]
				local side = if out:Dot(rig.Base.RightVector) > 0 then -1 else 1
				out = rig.Base:VectorToWorldSpace(CFrame.Angles(0, math.rad((62 + 0.45 * angle) * side), 0).LookVector)
				target = rig:GetChest()
				distance, height = away * rig.Scale / P.RigScale, (up + 2) * rig.Scale / P.RigScale
			end
		end
	end
	local wanted = target + out * distance + Vector3.new(0, height, 0)
	local desired = CFrame.lookAt(self:_unblocked(target, wanted), target)
	local current = self._cameraCFrame or desired
	current = current:Lerp(desired, 1 - math.exp(-dt * 5))
	self._cameraCFrame = current
	camera.CFrame = (current + self.Effects:KickOffset(dt)) * CFrame.new(self.Effects:ShakeOffset(dt, P.MaxShake))
	camera.FieldOfView = P.FieldOfView - 9 * self._punchIn
end

-- A big hit: the picture jumps in and settles back.
function CombatPresenter:_punch(amount: number)
	if not self.ReducedMotion then
		self._punchIn = math.min(1, math.max(self._punchIn, amount))
	end
end

-- Where the camera can go: `wanted`, or just in front of the first solid thing between the fighters and
-- it (ring ropes, walls, stands), so any arena works without hand-placed cameras. See-through parts
-- (markers, glass) are skipped.
-- It also keeps the camera above the floor the robots stand on, so on a raised ring it stays inside the
-- ropes instead of looking through them from outside.
local function solidHit(origin: Vector3, direction: Vector3, ignoreList: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = table.clone(ignoreList)
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, direction, params)
		if hit == nil or hit.Instance.Transparency < 0.9 then
			return hit
		end
		table.insert(ignore, hit.Instance)
	end
	return nil
end

function CombatPresenter:_unblocked(target: Vector3, wanted: Vector3): Vector3
	local ignore = self._cameraIgnore or {}
	local offset = wanted - target
	local length = offset.Magnitude
	if length < 0.01 then
		return wanted
	end
	local dir = offset.Unit
	local minReach = math.min(P.CameraMinDistance or 6, length)
	local margin = P.CameraMargin or 1.5
	local reach = length
	local hit = solidHit(target, offset, ignore)
	if hit then
		reach = math.max(hit.Distance - margin, minReach)
	end
	-- Over the robots' floor? (Binary search for the furthest point that is.)
	-- In a ring whose ropes are faded the camera may stand outside them.
	local floorY = if #self._ropes > 0 then nil else self.Centre and self.Centre.Y
	if floorY then
		local function overFloor(d: number): boolean
			local p = target + dir * d
			local down = solidHit(p, Vector3.new(0, -(p.Y - floorY) - 4, 0), ignore)
			return down ~= nil and math.abs(down.Position.Y - floorY) < 1
		end
		if not overFloor(reach) then
			local lo, hi = minReach, reach
			for _ = 1, 8 do
				local mid = (lo + hi) / 2
				if overFloor(mid) then
					lo = mid
				else
					hi = mid
				end
			end
			reach = math.max(lo - margin * 2, minReach)
		end
	end
	return target + dir * reach
end

function CombatPresenter:_slowMotion(realSeconds: number)
	if self.ReducedMotion then
		return
	end
	self._slowUntil = os.clock() + realSeconds / math.max(1, self._clock.Speed)
end

-- The server changed how fast this fight plays (Combat_BattleSpeed).
function CombatPresenter:SetBattleSpeed(info: any)
	if type(info.Speed) ~= "number" or info.Speed <= 0 or info.Speed > 5 or type(info.Position) ~= "number" then
		return
	end
	self._clock = { At = os.clock(), Position = info.Position, Speed = info.Speed }
	self.HUD:SetSpeed(info.Speed, info.Votes or 0, if self.YourSide then self.Packet.SpeedVoters or 1 else 0)
end

---------------------------------------------------------------- Timing circles

-- You clicked in time. The robot shows it at once; the server's answer makes it real (Update).
function CombatPresenter:_circleHit(kind: string, beat: number)
	self._circlesHit += 1
	local rig = self.Rigs[self.YourSide]
	self.Effects:Sparks(rig:GetChest(), CombatConfig.Circles.Kinds[kind].Color, 14)
	task.spawn(CombatNet.HitCircle, kind, beat)
end

-- The rest of the fight changed. Everything already on screen stays as it was.
function CombatPresenter:Update(update: any)
	if self._done or self._summaryShown then
		return
	end
	local packet = BattlePatch.Apply(self.Packet, update)
	if packet == nil or not self.Playback:Patch(packet, BattlePatch.From(packet, update)) then
		return
	end
	self.Packet = packet
	self._motion = FightMotion.new(packet, P.FightGap * P.RigScale)
	self._windups = CombatPresenter.Windups(packet)
	self._windupIndex = 1
	local time = self.Playback:GetTime()
	while self._windups[self._windupIndex] and self._windups[self._windupIndex].At <= time do
		self._windupIndex += 1
	end
end

-- A circle somebody hit starts to work.
function CombatPresenter:_boost(e: any)
	local cfg = CombatConfig.Circles.Kinds[e.Kind]
	if cfg == nil then
		return
	end
	local rig = self.Rigs[e.Actor]
	self.Effects:Number(rig:GetHead() + Vector3.new(0, 1, 0), if cfg.Energy then cfg.Text .. " STAMINA" else cfg.Text .. " SPEED", cfg.Color)
	table.insert(self._auras[e.Actor], self.Effects:Aura(rig, cfg.Color, cfg.Seconds or 0.5))
	self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), cfg.Color, 9 * rig.Scale)
end

---------------------------------------------------------------- Steps

function CombatPresenter:_step(step: any)
	if step.Kind == "GameStart" then
		self:_gameStart(step.Game)
	elseif step.Kind == "Event" then
		local e = step.Event
		if e.Type == "Attack" and FOLLOW_UP[e.Kind] then
			local anim = attackAnim(e, self.Packet.Fighters[e.Actor], false)
			self:_later(CONTACT[anim], function()
				self:_attack(e)
			end)
		elseif e.Type == "Attack" then
			self:_attack(e)
		elseif e.Type == "Ability" then
			self:_ability(e)
		elseif e.Type == "Burn" then
			self:_burn(e)
		elseif e.Type == "Mechanic" then
			self:_mechanic(e)
		elseif e.Type == "Boost" then
			self:_boost(e)
		elseif e.Type == "KO" then
			-- shown with the finishing blow (in _attack / _burn), which comes just before
		end
	elseif step.Kind == "GameEnd" then
		self:_gameEnd(step.Game, step.Result)
	elseif step.Kind == "Outro" then
		self:_outro(step.Winner)
	elseif step.Kind == "Done" then
		CombatPresenter.Moment:Fire("Finished", { BattleId = self.Packet.BattleId })
	end
end

function CombatPresenter:_gameStart(g: number)
	self:_walk()
	self:_clearScenes()
	for _, side in { "A", "B" } do
		self._knock[side] = 0
		self:_clearAuras(side)
		self.Rigs[side]:Play("Idle", { Fade = 0.4 })
		self.Damage[side]:Reset() -- a whole robot for every game
	end
	self._koClips = {}
	self._fall = nil
	self._focus = nil
	self.HUD:ResetCooldowns()
	self.HUD:SetSeries(self._winners, g)
	local text = if self.Packet.BestOf > 1 then string.format("GAME %d  ·  FIGHT!", g) else "FIGHT!"
	local rules = CombatConfig.ChallengeRules[self.Packet.Rule or "Classic"]
	if rules and rules ~= CombatConfig.ChallengeRules.Classic then
		text = string.upper(rules.DisplayName) .. "  ·  " .. text
	end
	self.HUD:Banner(text, Color3.fromRGB(255, 220, 80), 0.9)
	self.Effects:Sound(P.Sounds.Bell)
	CombatPresenter.Crowd:Fire("Cheer", 0.6)
	CombatPresenter.Moment:Fire("Fight", { Game = g })
end

function CombatPresenter:_attack(e: any)
	local attacker, target = self.Rigs[e.Actor], self.Rigs[e.Target]
	local chest = target:GetChest()
	local maxHealth = self.Packet.Games[self.Playback:GetState().Game].StartHealth[e.Target]
	local share = math.clamp((e.Damage or 0) / math.max(maxHealth, 1), 0, 1)
	local playing = target:Playing()
	local busy = playing ~= nil and ATTACK_ANIMS[playing] == true
	local ko = e.Health[e.Target] <= 0
	local at, way, where = chest, Vector3.zAxis, "Body"

	if e.Result == "Hit" or e.Result == "Block" then
		local color = if e.Result == "Block" then COLORS.Block
			elseif e.Kind == "Inferno" then (CombatConfig.Abilities[e.Ability or "InfernoDrive"] or CombatConfig.Abilities.InfernoDrive).Color
			elseif e.Crit then COLORS.Crit else Color3.fromRGB(255, 235, 200)
		-- How hard it landed decides how much flies off; what it looks like is different every time.
		local power = math.clamp(0.15 + share * 4 + (if e.Heavy then 0.2 else 0) + (if e.Crit then 0.35 else 0) + (if e.Kind == "Titan" or e.Kind == "Inferno" then 0.5 else 0), 0, 1)
		at, way, where = self:_impact(e)
		local blocked = e.Result == "Block"
		self.Effects:HitSparks(at, way, if blocked then power * 0.5 else power, if blocked or e.Crit or e.Kind == "Inferno" then color else nil, target.Scale, true)
		-- The part that was struck gives, the way it was struck; the fist that struck feels it too.
		target:Push(at, way, if blocked then 0.35 + 0.5 * power else 0.3 + 0.7 * power, if blocked then "Guard" else where)
		attacker:Jolt(0.25 + 0.4 * power)
		self.Damage[e.Target]:Set(e.Health[e.Target] / math.max(maxHealth, 1), at, way)
		if not blocked and power > 0.62 then
			self.Damage[e.Target]:Break(at, way, power)
		end
		-- The camera goes with the blow: hardly at all for a jab, a short sharp knock for a heavy one.
		self.Effects:Kick(way, if blocked then 0.12 * power else 0.05 + 0.4 * power * power)
		if P.DamageNumbers and (e.Damage or 0) > 0 then
			self.Effects:Number(chest + Vector3.new(0, 2, 0), tostring(math.floor(e.Damage + 0.5)) .. (if e.Crit then "!" else ""), color, e.Crit)
		end
	end
	if ko then
		self:_ko(e.Target, e.Actor, attacker:ClipOf(self._swing[e] or "Jab"), way)
		return
	end
	if e.Result == "Hit" then
		local kb = if e.Kind == "Titan" then 3.2 elseif e.Stagger then 1.8 elseif e.Heavy then 1 else 0.5
		self._knock[e.Target] += kb * attacker.Scale
		if e.Stagger then
			target:Play("Stagger", { Fade = 0.04 })
		elseif not busy then
			target:Play("Hit", { Fade = 0.04 })
		end
		self.Effects:Shake(math.clamp(share * 2.6 + (if e.Crit then 0.25 else 0) + (if e.Kind == "Titan" then 0.5 else 0), 0.04, 1))
		self.Effects:Sound(CombatPresenter.HitSound(e, self._swing[e] or "Jab"), chest)
		if e.Stagger then
			self.Effects:Sound(P.Sounds.Stagger, chest)
		end
		if e.Kind == "Titan" then
			self.Effects:Shockwave(target.Base.Position + Vector3.new(0, 0.3, 0), (CombatConfig.Abilities[e.Ability or "TitanPunch"] or CombatConfig.Abilities.TitanPunch).Color, 16 * attacker.Scale)
			self:_slowMotion(0.35)
		end
		local ability = e.Ability and CombatConfig.Abilities[e.Ability]
		if e.Kind == "Inferno" and ability and ability.Theme == "Fire" then
			self.Effects:Fire(target, ability.BurnSeconds or 2)
		end
		self:_punch(if e.Kind == "Titan" then 1 elseif e.Crit then 0.65 elseif e.Stagger then 0.5 else math.clamp(share * 2.5, 0, 0.4))
		if e.Crit then
			self.Effects:Sound(P.Sounds.Crit, chest)
			CombatPresenter.Crowd:Fire("Ooh", math.clamp(share * 5, 0.3, 1))
			CombatPresenter.Moment:Fire("Crit", { Side = e.Actor, Damage = e.Damage })
		end
		CombatPresenter.Moment:Fire("Hit", { Side = e.Actor, Target = e.Target, Damage = e.Damage, Kind = e.Kind })
	elseif e.Result == "Dodge" then
		-- Back from the big ones, under the quick ones; now and then the other way round.
		local big = CONTACT[self._swing[e] or "Jab"] > 0.3
		self._dodges = (self._dodges or 0) + 1
		target:Play(if big ~= (self._dodges % 4 == 0) then "DodgeBack" else "Dodge", { Fade = 0.04 })
		self.Effects:Number(chest + Vector3.new(0, 2, 0), "DODGE", Color3.fromRGB(180, 255, 180))
		self.Effects:Sound(P.Sounds.Dodge, chest)
		CombatPresenter.Moment:Fire("Dodge", { Side = e.Target })
	elseif e.Result == "Block" then
		target:Play("Block", { Fade = 0.04 })
		self._knock[e.Target] += 0.25 * attacker.Scale
		self.Effects:Number(chest + Vector3.new(0, 3, 0), "BLOCK", COLORS.Block)
		self.Effects:Sound(P.Sounds.Block, chest)
		self.Effects:Shake(0.08)
		CombatPresenter.Moment:Fire("Block", { Side = e.Target })
	elseif e.Result == "Miss" then
		self.Effects:Number(chest + Vector3.new(0, 2, 0), "MISS", Color3.fromRGB(200, 200, 200))
	end
end

-- How a robot goes down (FightChoreography): the winner's own finisher, a boss's own end, or what the last blow does to it.
function CombatPresenter:_koAnim(loser: string, swing: string?): string
	local fighters = self.Packet.Fighters
	local look = fighters[other(loser)].Look
	local rig = self.Rigs[loser]
	return FightChoreography.Ko({
		Look = type(look) == "table" and look.KO, Own = rig:ClipOf("KO") ~= "KO", Boss = fighters[loser].Boss, Swing = swing,
		Heavy = rig.Scale > 1.62, Seed = self.Packet.BattleId,
	})
end

function CombatPresenter:_scene(id: any, rig: any): any?
	local scene = CutsceneFx.new(id, {
		Parent = self.Effects.Folder, Rig = rig, Calm = self.ReducedMotion,
		Shake = function(amount: number)
			self.Effects:Shake(amount)
		end,
		Sound = function(name: string, volume: number)
			self.Effects:Sound(name, rig:GetChest(), volume)
		end,
		Grade = function(color: Color3, seconds: number)
			local grade = self:_colour()
			if grade then
				TweenService:Create(grade, TweenInfo.new(0.35), { TintColor = color }):Play()
				self:_later(seconds, function()
					TweenService:Create(grade, TweenInfo.new(0.7), { TintColor = Color3.new(1, 1, 1) }):Play()
				end)
			end
		end,
	})
	if scene then
		table.insert(self._scenes, scene)
	end
	return scene
end

function CombatPresenter:_clearScenes()
	for _, scene in self._scenes do
		scene:Destroy()
	end
	table.clear(self._scenes)
	self._victory = nil
	self._koScene = nil
end

function CombatPresenter:_ko(loser: string, winner: string, swing: string?, way: Vector3?)
	local rig = self.Rigs[loser]
	local look = self.Packet.Fighters[winner].Look
	local id = type(look) == "table" and look.KO or nil
	local clip = self:_koAnim(loser, swing)
	self._koClips[loser] = clip
	local bought = clip == id -- a finisher of Config.Cosmetics, with its own scene and pace
	rig:Play(clip, { Fade = 0.03, Speed = if bought then 1 else FightChoreography.KoSpeed })
	self._knock[loser] += 0.5 * rig.Scale
	local scene = self:_scene(if bought then id else rig:ClipOf(clip), rig)
	self._koScene = nil
	if scene and not bought then
		scene.Speed = FightChoreography.KoSpeed
		self._koScene = scene -- a boss has its own camera, too
	end
	self._fall = { Side = loser }
	local damage = self.Damage[loser]
	damage:Set(0)
	damage:Break(rig:GetChest(), way or Vector3.yAxis, 1)
	damage:PowerDown(1.45, 0.85)
	self:_later(1.4, function()
		if rig:IsDown() then
			self.Effects:Sound("PowerDown", rig:GetChest())
		end
	end)
	self.Effects:Kick(way or Vector3.yAxis, 0.75)
	self:_flash()
	self._focus = loser
	self.Effects:Sparks(rig:GetChest(), COLORS.Crit, 40)
	self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), Color3.new(1, 1, 1), 22 * rig.Scale)
	self.Effects:Shake(1)
	self:_punch(1)
	self.Effects:Sound(P.Sounds.KO)
	self:_slowMotion(P.SlowMoSeconds)
	self:_clearAuras(loser)
	self.HUD:Banner("K.O.!", Color3.fromRGB(255, 70, 60), 1.6)
	CombatPresenter.Crowd:Fire("Roar", 1)
	CombatPresenter.Moment:Fire("KO", { Winner = winner, Loser = loser })
end

-- The knock-out blow: for a moment the arena loses its colour and the contrast jumps. Never white, never with Reduced Motion.
function CombatPresenter:_colour(): any?
	if self.ReducedMotion or self._camera == nil or not P.TakeCamera then
		return nil
	end
	local grade = self._grade
	if grade == nil then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "FightGrade"
		grade.Parent = self._camera
		self._grade = grade
	end
	return grade
end

function CombatPresenter:_flash()
	local grade = self:_colour()
	if grade == nil then
		return
	end
	grade.Saturation, grade.Contrast = -0.55, 0.22
	TweenService:Create(grade, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Saturation = 0, Contrast = 0 }):Play()
end

function CombatPresenter:_ability(e: any)
	local cfg = CombatConfig.Abilities[e.Ability]
	if cfg == nil then
		return
	end
	local rig = self.Rigs[e.Actor]
	local color = cfg.Color or Color3.new(1, 1, 1)
	local fighter = self.Packet.Fighters[e.Actor]
	local cooldown = if cfg.Cooldown then cfg.Cooldown * (fighter.CooldownMultiplier or 1) else 999
	self.HUD:AbilityUsed(e.Actor, e.Ability, cooldown)
	self.Effects:Number(rig:GetHead() + Vector3.new(0, 1, 0), string.upper(cfg.DisplayName or e.Ability), color, true)
	self.Effects:Sparks(rig:GetChest(), color, 18)
	self.Effects:Sound(CombatConfig.AbilitySounds[e.Ability], rig:GetChest())
	local playing = rig:Playing()
	if BUFF_ABILITIES[e.Ability] and not (playing and ATTACK_ANIMS[playing]) then
		rig:Play("Charge", { Fade = 0.06 })
	end
	if cfg.Duration then
		table.insert(self._auras[e.Actor], self.Effects:Aura(rig, color, cfg.Duration))
	end
	if cfg.DebuffSeconds then
		-- It sits on the opponent: they glow in its colour for as long as it lasts.
		local target = self.Rigs[e.Target]
		table.insert(self._auras[e.Target], self.Effects:Aura(target, color, cfg.DebuffSeconds))
		self.Effects:Shockwave(target.Base.Position + Vector3.new(0, 0.3, 0), color, 14 * target.Scale)
	end
	if e.Ability == "EmpBurst" then
		local target = self.Rigs[e.Target]
		self.Effects:Shockwave(rig:GetChest(), color, 26 * rig.Scale)
		table.insert(self._auras[e.Target], self.Effects:Aura(target, Color3.fromRGB(90, 90, 110), cfg.DisableSeconds or 3))
		self.Effects:Shake(0.3)
	elseif e.Ability == "InfernoDrive" then
		self.Effects:Fire(rig, 1)
	elseif e.Ability == "AdrenalineSurge" then
		self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), color, 12 * rig.Scale)
	elseif e.Ability == "NaniteRepair" then
		table.insert(self._auras[e.Actor], self.Effects:Aura(rig, color, 1.4))
		self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), color, 10 * rig.Scale)
	elseif e.Ability == "LifeSiphon" then
		table.insert(self._auras[e.Actor], self.Effects:Aura(rig, color, 1))
		self.Effects:Sparks(self.Rigs[e.Target]:GetChest(), color, 26)
	elseif e.Ability == "RocketBarrage" then
		self.Effects:Fire(self.Rigs[e.Target], cfg.BurnSeconds or 2)
		self.Effects:Sparks(self.Rigs[e.Target]:GetChest(), color, 40)
		self.Effects:Shake(0.45)
	elseif e.Ability == "TidalCrash" then
		self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), color, 26 * rig.Scale)
		self.Effects:Shockwave(self.Rigs[e.Target]:GetChest(), Color3.fromRGB(200, 235, 255), 14 * rig.Scale)
		self.Effects:Shake(0.4)
	elseif e.Ability == "HawkeyeShot" then
		self.Effects:Sparks(rig:GetHead(), color, 30)
	elseif e.Ability == "SeismicSlam" then
		self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), color, 30 * rig.Scale)
		self.Effects:Shake(0.7)
	end
	CombatPresenter.Crowd:Fire("Ooh", 0.5)
	CombatPresenter.Moment:Fire("Ability", { Side = e.Actor, Ability = e.Ability })
end

function CombatPresenter:_burn(e: any)
	local target = self.Rigs[e.Target]
	local passive = CombatConfig.Passives[e.Ability or ""] -- sparks from a passive: its colour, no fire
	if passive then
		self.Effects:Sparks(target:GetChest(), passive.Color, 10)
	else
		self.Effects:Sound(P.Sounds.Burn, target:GetChest())
	end
	if P.DamageNumbers then
		self.Effects:Number(target:GetChest() + Vector3.new(0, 1, 0), tostring(math.max(1, math.floor(e.Damage + 0.5))), if passive then passive.Color else COLORS.Burn)
	end
	if e.Health[e.Target] <= 0 then
		self:_ko(e.Target, e.Actor, "Burn")
	end
end

function CombatPresenter:_mechanic(e: any)
	local texts = P.MechanicText[e.Mechanic]
	local text = texts and texts[e.Phase]
	local rig = self.Rigs[e.Actor]
	local cfg = CombatConfig.Mechanics[e.Mechanic] or {}
	local color = if e.Mechanic == "Enrage" then Color3.fromRGB(255, 50, 40)
		elseif e.Mechanic == "SecondWind" then Color3.fromRGB(90, 255, 120)
		elseif e.Mechanic == "ArmoredPhase" then Color3.fromRGB(170, 180, 200) else Color3.fromRGB(255, 220, 80)
	if text then
		self.Effects:Number(rig:GetHead() + Vector3.new(0, 1.5, 0), text, color, true)
	end
	local sounds = P.MechanicSounds[e.Mechanic]
	self.Effects:Sound(sounds and sounds[e.Phase], rig:GetChest())
	if e.Phase == "Started" then
		if e.Mechanic == "Enrage" then
			table.insert(self._auras[e.Actor], self.Effects:Aura(rig, color, 120))
			rig:Play("Charge", { Fade = 0.06 })
			self.Effects:Shake(0.4)
			CombatPresenter.Crowd:Fire("Gasp", 0.8)
		elseif e.Mechanic == "ArmoredPhase" then
			self._armor = self.Effects:Aura(rig, color, 120)
			table.insert(self._auras[e.Actor], self._armor)
		else
			self.Effects:Shockwave(rig.Base.Position + Vector3.new(0, 0.3, 0), color, 14 * rig.Scale)
			table.insert(self._auras[e.Actor], self.Effects:Aura(rig, color, cfg.Duration or 1.5))
			CombatPresenter.Crowd:Fire("Gasp", 0.6)
		end
	elseif e.Phase == "Ended" and e.Mechanic == "ArmoredPhase" and self._armor then
		self._armor()
		self._armor = nil
		self.Effects:Sparks(rig:GetChest(), color, 30)
	end
	CombatPresenter.Moment:Fire("Mechanic", { Side = e.Actor, Mechanic = e.Mechanic, Phase = e.Phase })
end

function CombatPresenter:_clearAuras(side: string)
	for _, stop in self._auras[side] do
		stop()
	end
	self._auras[side] = {}
end

function CombatPresenter:_gameEnd(g: number, result: any)
	table.insert(self._winners, result.Winner)
	self.HUD:SetSeries(self._winners, g + 1)
	self.Effects:Sound(P.Sounds.RoundEnd)
	if g < #self.Packet.Games then
		-- Whoever is down gets up before they walk back to the middle.
		self:_later(self.Packet.Gap - 1.3, function()
			for side, rig in self.Rigs do
				rig:Play("Idle", { Fade = 0.35 })
				self.Damage[side]:PowerUp()
			end
			self._focus = nil
		end)
	end
	if result.EndReason ~= "KO" then
		self.HUD:Banner(if result.Winner == "Draw" then "TIME!  DRAW" else "TIME!  DECISION", Color3.fromRGB(255, 220, 80), 1.4)
		local loser = if result.Winner == "A" then "B" elseif result.Winner == "B" then "A" else nil
		if loser then
			self.Rigs[loser]:Play("Stagger")
		end
	end
	CombatPresenter.Moment:Fire("GameEnd", { Game = g, Winner = result.Winner, Reason = result.EndReason })
end

-- The fight is over. After a knock-out the picture stays on the one who went down for a moment.
function CombatPresenter:_outro(winner: string)
	local last = self.Packet.Games[#self.Packet.Games]
	if winner ~= "Draw" and last.EndReason == "KO" and self.Rigs[other(winner)]:IsDown() and not self._skipped then
		self:_later(FightChoreography.KoSeconds, function()
			self:_celebrate(winner)
		end)
	else
		self:_celebrate(winner)
	end
end

function CombatPresenter:_celebrate(winner: string)
	self._focus = nil
	self._hero = if winner == "Draw" then nil else winner
	for _, side in { "A", "B" } do
		self:_clearAuras(side)
		local rig = self.Rigs[side]
		if side == winner then
			local look = self.Packet.Fighters[side].Look
			local id = if type(look) == "table" then look.Victory else nil
			-- Turns to the camera, a little away from the one on the floor, who would be in the picture otherwise.
			local at = self._fightPos[side]
			local away = at - self._fightPos[other(side)]
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.zero
			local out = self.Axis * -math.sin(self._orbit) + self._side * math.cos(self._orbit)
			local facing = (out + away * 0.35) * Vector3.new(1, 0, 1)
			self._turned = { Side = side, Look = facing.Unit, At = self.Playback:GetTime() }
			rig:SetBase(CFrame.lookAt(at, at + facing)) -- the cutscene's props are placed by this
			local clip = FightChoreography.Win({ Look = id, Character = rig.Character and rig.Character.Id, Seed = self.Packet.BattleId })
			local pace = FightChoreography.Speed(RobotRig.Length(clip))
			rig:Play(clip, { Fade = 0.24, Speed = pace })
			self._victory = self:_scene(if rig.Character and CutsceneFx.Ids[clip] then clip else id, rig)
			if self._victory then
				self._victory.Speed = pace
			end
			if self._victory then
				self.HUD:ShowTimer(false)
			end
		elseif winner ~= "Draw" and not rig:IsDown() then
			rig:Play("Defeat", { Fade = 0.2 })
		elseif winner == "Draw" then
			rig:Play("Idle", { Fade = 0.2 })
		end
	end
	local text, color
	if winner == "Draw" then
		text, color = "DRAW", Color3.fromRGB(220, 220, 220)
	elseif self.YourSide then
		local won = winner == self.YourSide
		text, color = if won then "VICTORY!" else "DEFEAT", if won then Color3.fromRGB(255, 215, 70) else Color3.fromRGB(200, 70, 70)
		self.Effects:Sound(if won then P.Sounds.Victory else P.Sounds.Defeat)
	else
		text, color = string.upper(self.Packet.Fighters[winner].OwnerName or self.Packet.Fighters[winner].Name or "?") .. " WINS", COLORS[winner]
	end
	self.HUD:Banner(text, color, 1.7) -- then out of the cutscene's way
	CombatPresenter.Crowd:Fire("Cheer", 1)
	CombatPresenter.Moment:Fire("Victory", { Winner = winner })
end

---------------------------------------------------------------- Controls

-- Jumps to the result without effects.
function CombatPresenter:Skip()
	if self.Playback:IsDone() then
		return
	end
	self._windupIndex = #self._windups + 1
	self._delayed = {}
	self._slowUntil = 0
	self._skipped = true
	self._tweens = nil
	self:_clearScenes()
	self.Playback:Skip()
	self._winners = {}
	for _, game in self.Packet.Games do
		table.insert(self._winners, game.Winner)
	end
	local last = self.Packet.Games[#self.Packet.Games]
	self:_walk()
	for _, side in { "A", "B" } do
		self._knock[side] = 0
		if last.FinalHealth[side] <= 0 then
			self:_lieDown(side)
		end
	end
	self.HUD:SetSeries(self._winners, #self.Packet.Games)
	self:_outro(self.Packet.Winner)
end

-- Someone left: the fight stops where it is and the one who stayed celebrates, whatever the log would have shown.
function CombatPresenter:_forfeit(winner: string)
	self._windupIndex = #self._windups + 1
	self._delayed = {}
	self._slowUntil = 0
	self.Playback:Stop(winner)
end

-- What the fight paid (Person 4's BattleReward notice), on the result card.
function CombatPresenter:ShowRewards(reward: any)
	self._reward = reward
	self.HUD:ShowRewards(reward.Rewards, reward.Limited == true)
end

-- The server's final summary (Combat_BattleFinished). Shows the result card.
function CombatPresenter:ShowSummary(summary: any, reward: any?)
	if self._summaryShown then
		return
	end
	self._summaryShown = true
	-- The server's clock is a little ahead of the picture: let the last moments of the cutscene play.
	if summary.Reason ~= "Forfeit" and self.Playback:GetState().Phase == "Outro" then
		local until_ = os.clock() + 2.5
		while not self.Playback:IsDone() and not self._done and os.clock() < until_ do
			task.wait()
		end
		if self._done then
			return
		end
	end
	local winner = summary.Winner
	local info: any = { Lines = {}, Stats = {} }
	local lines = info.Lines
	if self.YourSide then
		local won = winner == self.YourSide
		info.Kind = if winner == "Draw" then "Draw" elseif won then "Win" else "Loss"
		info.Title = if winner == "Draw" then "DRAW!" elseif won then "VICTORY!" else "SO CLOSE!"
		if summary.Reason == "Forfeit" then
			table.insert(lines, if won then "Your opponent left the battle." else "You left the battle.")
		end
		if summary.Tutorial then
			table.insert(lines, "Tutorial fight complete!")
		end
		if summary.Saved then
			local owner = self.Packet.Fighters[other(self.YourSide)].OwnerName
			table.insert(lines, "vs " .. (if type(owner) == "string" then owner else "another player") .. "'s saved robot")
		end
		if summary.Level then
			local name = tostring(self.Packet.Fighters.B.Name)
			table.insert(lines, if summary.FirstClear then string.format("Level %d: you beat %s for the first time!", summary.Level, name)
				elseif won then string.format("Level %d: %s is beaten", summary.Level, name)
				else string.format("%s won this one. Upgrade your parts and try again.", name))
		elseif not won and winner ~= "Draw" and summary.Reason ~= "Forfeit" then
			table.insert(lines, "Upgrade your parts and get them next time.")
		end
		-- How your robot did.
		local damage, crits, seconds = 0, 0, 0
		for _, game in self.Packet.Games do
			local totals = game.Totals and game.Totals[self.YourSide]
			damage += totals and totals.Damage or 0
			crits += totals and totals.Crits or 0
			seconds += game.Duration
		end
		if summary.Reason ~= "Forfeit" then
			table.insert(info.Stats, { Name = "Damage", Value = tostring(math.floor(damage + 0.5)) })
			table.insert(info.Stats, { Name = "Critical hits", Value = tostring(crits) })
			if self.Circles then
				table.insert(info.Stats, { Name = "Circles hit", Value = tostring(self._circlesHit) })
			end
			table.insert(info.Stats, { Name = "Fight time", Value = string.format("%d:%02d", seconds // 60, math.floor(seconds % 60)) })
		end
	else
		info.Kind = if winner == "Draw" then "Draw" else "Watch"
		info.Title = if winner == "Draw" then "DRAW!" else string.upper(self.Packet.Fighters[winner].OwnerName or self.Packet.Fighters[winner].Name or "?") .. " WINS!"
	end
	if summary.Reason == "Forfeit" and winner ~= "Draw" then
		self:_forfeit(winner)
	elseif not self.Playback:IsDone() then
		self:Skip()
	end
	if self.Circles then
		self.Circles:Clear()
	end
	info.Next = self:_nextFight(summary)
	self.HUD:ShowResult(info, function()
		self:Destroy()
	end)
	local paid = reward or self._reward
	if paid then
		self:ShowRewards(paid)
	end
	task.delay(12, function()
		self:Destroy()
	end)
end

-- After a win: what the card's "next fight" button does (VictoryCard info.Next). The next campaign level, or another
-- casual match. nil when there is nothing to go on to.
function CombatPresenter:_nextFight(summary: any): any?
	if self.YourSide == nil or summary.Winner ~= self.YourSide or summary.Tutorial then
		return nil
	end
	local start, text, busy
	if type(summary.Level) == "number" then
		local level = summary.Level + 1
		if level > CombatOpponents.MaxLevel then
			return nil
		end
		text, busy = "NEXT: LEVEL " .. level, "STARTING..."
		start = function(): (boolean, string?)
			local _, err = CombatNet.StartPve(level) -- its packet closes this one (CombatClient)
			return err == nil, err
		end
	elseif self.Packet.Mode == "Casual" then
		text, busy = "NEXT MATCH", "JOINING..."
		start = function(): (boolean, string?)
			local _, err = CombatNet.JoinQueue("Casual")
			if err ~= nil and err ~= "AlreadyQueued" then
				return false, err
			end
			if not self._done then -- (a match may have been found already)
				self:Destroy()
				CombatPresenter.Searching:Fire()
			end
			return true
		end
	else
		return nil
	end
	return {
		Text = text, Busy = busy, Run = start, Auto = CombatPresenter.AutoNext, Seconds = P.AutoNextSeconds,
		SetAuto = function(on: boolean)
			CombatPresenter.AutoNext = on
		end,
	}
end

function CombatPresenter:Destroy()
	if self._done then
		return
	end
	self._done = true
	for _, rope in self._ropes do
		rope.LocalTransparencyModifier = 0
	end
	for _, c in self._connections do
		c:Disconnect()
	end
	if self._grade then
		self._grade:Destroy()
	end
	for _, side in { "A", "B" } do
		self:_clearAuras(side)
		self.Damage[side]:Destroy()
		self.Rigs[side]:Destroy()
	end
	-- Give the arena screens back.
	for _, screen in self._screens or {} do
		if screen.Label.Parent and screen.Label.Text == screen.New then
			screen.Label.Text = screen.Old
		end
	end
	self:_clearScenes()
	self.Effects:Destroy()
	if self.Circles then
		self.Circles:Destroy()
	end
	self.HUD:Destroy()
	if self._previousCamera and self._camera then
		self._camera.CameraType = self._previousCamera.Type
		self._camera.CameraSubject = self._previousCamera.Subject
		self._camera.FieldOfView = self._previousCamera.FieldOfView
	end
	self.Finished:Fire()
end

return CombatPresenter
