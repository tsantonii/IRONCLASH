--!strict
--[[
	FightStage
	Owner: Person 3 (World, UI and Events)

	Plays a battle from Person 2's feed with two robots and nothing else: no HUD, no camera. Used for the
	billboards' live picture and for the fights other players walk past. The fight is the server's own log
	(BattleFeed), so everybody sees the same punches at the same moment; nothing here decides anything.

	  local stage = FightStage.new(packet, elapsed, { Parent, Frame, Direct?, Sounds?, Calm? })
	      Frame   the middle of the canvas, X from the red corner to the blue one
	      Direct  true inside a ViewportFrame (parts are moved one by one)
	  stage:Step(dt)      stage:Focus() -> Vector3 (in the Frame's space)     stage.Down (someone is out)
	  stage:Stop(winner)  someone left: the fight ends here and the one who stayed celebrates (safe to repeat)
	  stage:Destroy()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat")
local MatchPlayback = require(Combat:WaitForChild("MatchPlayback")) :: any
local RobotRig = require(Combat:WaitForChild("RobotRig")) :: any
local HitSparks = require(Combat:WaitForChild("HitSparks")) :: any
local FightMotion = require(Combat:WaitForChild("FightMotion"))
local CutsceneFx = require(Combat:WaitForChild("CutsceneFx"))
local FightChoreography = require(Combat:WaitForChild("FightChoreography"))
local FightDamage = require(Combat:WaitForChild("FightDamage")) :: any
local CombatPresenter = require(Combat:WaitForChild("CombatPresenter")) :: any
local SoundKit = require(ReplicatedStorage.Shared:WaitForChild("SoundKit"))
local CombatConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("CombatConfig")) :: any
local P = CombatConfig.Presentation

local FightStage = {}
FightStage.__index = FightStage

local CORNER = 13 -- where the robots walk in from
local HALF = P.FightGap * P.RigScale / 2

local function flash(parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = "HitFlash"
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	p.Size = Vector3.one
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

function FightStage.new(packet: any, elapsed: number, opts: any)
	local self = setmetatable({}, FightStage)
	local copy = table.clone(packet)
	copy.Elapsed = elapsed
	self.Packet = packet
	self.Playback = MatchPlayback.new(copy)
	self.Frame = opts.Frame
	self._sounds = opts.Sounds == true
	self._effects = opts.Direct ~= true -- cosmetic scenes need the real world (particles, lights)
	self._scenes = {}
	self._folder = Instance.new("Model")
	self._folder.Name = "FightStage"
	self._folder.Parent = opts.Parent
	self.Rigs = {}
	self.Damage = {}
	self._knock = { A = 0, B = 0 }
	self._room = { A = 0, B = 0 } -- how far each has stepped back from a falling robot
	self._walking = false
	self.Down = nil :: string?
	for _, side in { "A", "B" } do
		local f = packet.Fighters[side]
		local visual = f.Visual
		local tint = if type(visual) == "table" and typeof(visual.Tint) == "Color3" then visual.Tint elseif visual == nil and typeof(f.Color) == "Color3" then f.Color else nil
		self.Rigs[side] = RobotRig.new(visual, { Scale = P.RigScale * (if f.Boss then 1.25 else 1), Tint = tint, Name = "Robot" .. side, Parent = self._folder, Direct = opts.Direct, Detail = opts.Detail or 0.5 })
		self.Damage[side] = FightDamage.new(self.Rigs[side], { Folder = self._folder, Few = true })
	end
	self._motion = FightMotion.new(packet, P.FightGap * P.RigScale)
	self._at = { A = Vector3.new(-CORNER, 0, 0), B = Vector3.new(CORNER, 0, 0) }
	self._flash = flash(self._folder)
	if not opts.Direct then -- particles don't show inside a ViewportFrame
		self._sparks = HitSparks.new(self._folder, P.RigScale)
		self._sparks.Calm = opts.Calm == true
	end
	self._flashLeft = 0
	self._windups = CombatPresenter.Windups(packet)
	self._next = 1
	while self._windups[self._next] and self._windups[self._next].At < self.Playback:GetTime() do
		self._next += 1
	end
	local state = self.Playback:GetState()
	for _, side in { "A", "B" } do
		if state.Health[side] <= 0 then
			self.Rigs[side]:Play(self:_koAnim(side), { Fade = 0 })
			self.Down = side
		end
	end
	self:Step(0)
	return self
end

-- The winner chose how the other one goes down (Config.Cosmetics, only for show).
function FightStage:_look(side: string): any
	local look = self.Packet.Fighters[side].Look
	return if type(look) == "table" then look else {}
end

function FightStage:_koAnim(loser: string, swing: string?): string
	local rig = self.Rigs[loser]
	return FightChoreography.Ko({
		Look = self:_look(if loser == "A" then "B" else "A").KO, Own = rig:ClipOf("KO") ~= "KO", Boss = self.Packet.Fighters[loser].Boss,
		Swing = swing, Heavy = rig.Scale > 1.62, Seed = self.Packet.BattleId,
	})
end

function FightStage:_scene(id: any, rig: any)
	local scene = if self._effects then CutsceneFx.new(id, { Parent = self._folder, Rig = rig, Calm = true }) else nil
	if scene then
		table.insert(self._scenes, scene)
	end
end

function FightStage:_clearScenes()
	for _, scene in self._scenes do
		scene:Destroy()
	end
	table.clear(self._scenes)
end

function FightStage:_celebrate(winner: string)
	for side, rig in self.Rigs do
		if side == winner then
			local id = self:_look(side).Victory
			-- Turns to the side of the ring, not over the one on the floor.
			self._turned = { Side = side, Look = Vector3.new(if side == "A" then -0.35 else 0.35, 0, 1) }
			self:_place()
			local clip = FightChoreography.Win({ Look = id, Character = rig.Character and rig.Character.Id, Seed = self.Packet.BattleId })
			rig:Play(clip, { Fade = 0.24, Speed = FightChoreography.Speed(RobotRig.Length(clip)) })
			self:_scene(id, rig)
		elseif winner ~= "Draw" and not rig:IsDown() then
			rig:Play("Defeat", { Fade = 0.2 })
		end
	end
end

function FightStage:_place()
	local intro = math.max(self.Packet.Intro - 0.9, 0.3)
	local time = self.Playback:GetTime()
	local a = math.clamp(time / intro, 0, 1)
	local at = self._at
	if a < 1 then
		local x = CORNER + (HALF - CORNER) * a
		at.A, at.B = Vector3.new(-x, 0, 0), Vector3.new(x, 0, 0)
	else
		local speedA, speedB
		at.A, at.B, speedA, speedB = self._motion:Track(time)
		self.Rigs.A:SetStride(if self.Down == "A" then 0 else speedA / P.StrideSpeed)
		self.Rigs.B:SetStride(if self.Down == "B" then 0 else speedB / P.StrideSpeed)
		-- Between the games of a series the one who fell gets up before walking back.
		if self.Down and self.Playback:GetState().Phase == "Gap" and speedA > 0.5 then
			self.Rigs[self.Down]:Play("Idle", { Fade = 0.4 })
			self.Down = nil
		end
	end
	local turned = self._turned
	for side, rig in self.Rigs do
		local p = at[side]
		rig:SetBase(self.Frame * CFrame.lookAt(p, if turned and turned.Side == side then p + turned.Look else at[if side == "A" then "B" else "A"]))
	end
	local walking = a > 0 and a < 1
	if walking ~= self._walking then
		self._walking = walking
		for _, rig in self.Rigs do
			if walking or not rig:Taunt() then
				rig:Play(if walking then "Walk" else "Idle", { Fade = 0.2 })
			end
		end
	end
end

function FightStage:_sound(name: string, position: Vector3)
	if self._sounds then
		SoundKit.Play(name, { Position = position, Volume = 0.55 })
	end
end

function FightStage:_event(e: any)
	if e.Type == "Ability" then
		local rig = self.Rigs[e.Actor]
		local playing = rig:Playing()
		if playing == "Idle" then
			rig:Play("Charge", { Fade = 0.06 })
		end
		self:_sound(CombatConfig.AbilitySounds[e.Ability] or "AbilityGeneric", rig:GetChest())
		return
	elseif e.Type ~= "Attack" and e.Type ~= "Burn" then
		return
	end
	local rig = self.Rigs[e.Target]
	if not rig then
		return
	end
	local chest = rig:GetChest()
	local state = self.Playback:GetState()
	self.Damage[e.Target]:Set(e.Health[e.Target] / math.max(self.Packet.Games[state.Game].StartHealth[e.Target], 1))
	if (e.Result == "Hit" or e.Result == "Block") and self.Rigs[e.Actor] then
		rig:Push(chest, chest - self.Rigs[e.Actor]:GetChest(), if e.Heavy or e.Crit or e.Kind == "Titan" then 0.8 else 0.4, if e.Result == "Block" then "Guard" else "Body")
	end
	if e.Health[e.Target] <= 0 then
		local swing = if e.Type == "Burn" then "Burn" else self.Rigs[e.Actor]:ClipOf(CombatPresenter.AttackAnim(e, self.Packet.Fighters[e.Actor], false))
		local anim = self:_koAnim(e.Target, swing)
		local bought = anim == self:_look(if e.Target == "A" then "B" else "A").KO
		rig:Play(anim, { Fade = 0.03, Speed = if bought then 1 else FightChoreography.KoSpeed })
		self.Down = e.Target
		self._knock[e.Target] += 0.5 * rig.Scale
		self.Damage[e.Target]:PowerDown(1.45, 0.85)
		self:_scene(self:_look(if e.Target == "A" then "B" else "A").KO, rig)
		self:_sound("KO", chest)
	elseif e.Type == "Burn" then
		return
	elseif e.Result == "Hit" then
		self._knock[e.Target] += (if e.Kind == "Titan" then 3.2 elseif e.Stagger then 1.8 elseif e.Heavy then 1 else 0.5) * rig.Scale
		local playing = rig:Playing()
		if e.Stagger then
			rig:Play("Stagger", { Fade = 0.04 })
		elseif playing == "Idle" or playing == "Hit" then
			rig:Play("Hit", { Fade = 0.04 })
		end
		self:_sound(CombatPresenter.HitSound(e, CombatPresenter.AttackAnim(e, self.Packet.Fighters[e.Actor], false)), chest)
	elseif e.Result == "Dodge" or e.Result == "Block" then
		rig:Play(e.Result, { Fade = 0.04 })
		self:_sound(e.Result, chest)
	end
	if e.Result == "Hit" or e.Result == "Block" then
		self._flash.Color = if e.Result == "Block" then P.Colors.Block elseif e.Crit then P.Colors.Crit else Color3.fromRGB(255, 232, 196)
		self._flash.Position = chest
		self._flashSize = if e.Heavy or e.Crit or e.Kind == "Titan" then 3.4 else 2
		self._flashLeft = 0.14
		local from = self.Rigs[e.Actor]
		if self._sparks and from then
			local power = if e.Kind == "Titan" or e.Kind == "Inferno" then 1 elseif e.Crit then 0.75 elseif e.Heavy then 0.5 else 0.25
			local off = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.9 * rig.Scale
			self._sparks:Hit(chest + off, chest - from:GetChest(), if e.Result == "Block" then power * 0.5 else power, if e.Result == "Block" or e.Crit then self._flash.Color else nil)
		end
	end
end

-- The rest of the fight changed (BattleFeed.GetPacket gave a new packet).
function FightStage:Patch(packet: any, from: number)
	if self._stopped or not self.Playback:Patch(packet, from) then
		return
	end
	self.Packet = packet
	self._motion = FightMotion.new(packet, P.FightGap * P.RigScale)
	self._windups = CombatPresenter.Windups(packet)
	self._next = 1
	local time = self.Playback:GetTime()
	while self._windups[self._next] and self._windups[self._next].At < time do
		self._next += 1
	end
	-- What this screen showed may not have happened after all.
	local state = self.Playback:GetState()
	for side, rig in self.Rigs do
		if state.Health[side] > 0 and rig:IsDown() and state.Phase == "Fighting" then
			rig:Play("Idle", { Fade = 0.3 })
			self.Down = nil
		elseif state.Health[side] <= 0 and not rig:IsDown() then
			rig:Play(self:_koAnim(side), { Fade = 0.1 })
			self.Down = side
		end
	end
end

function FightStage:Step(dt: number)
	local steps = self.Playback:Advance(dt)
	local time = self.Playback:GetTime()
	local w = self._windups[self._next]
	while w and w.At <= time do
		if time - w.At < 0.5 then -- after a pause, old punches are skipped
			local rig, target = self.Rigs[w.Side], self.Rigs[if w.Side == "A" then "B" else "A"]
			rig:Play(w.Anim, { Fade = 0.05 })
			local contact = RobotRig.Strikes[w.Anim]
			rig:Lunge(math.clamp(self._motion.Gap - rig:ReachOf(w.Anim) - 0.75 * target.Scale, 0, 1.9 * rig.Scale), contact, if contact > 0.3 then 0.4 else 0.24)
		end
		self._next += 1
		w = self._windups[self._next]
	end
	local late = dt > 0.5
	for _, step in steps do
		if step.Kind == "GameStart" then
			self.Down = nil
			self._turned = nil
			self:_clearScenes()
			for side, rig in self.Rigs do
				rig:Play("Idle", { Fade = 0.4 })
				self.Damage[side]:Reset()
			end
			self:_sound("Bell", self.Frame.Position)
		elseif step.Kind == "Event" and (not late or step.Event.Health.A <= 0 or step.Event.Health.B <= 0) then
			self:_event(step.Event)
		elseif step.Kind == "Outro" then
			-- First the knock-out, then the one who won.
			local down = self.Down ~= nil and self.Down ~= step.Winner
			self._party = { Winner = step.Winner, At = time + (if down then FightChoreography.KoSeconds else 0) }
		end
	end
	if self._party and time >= self._party.At then
		self:_celebrate(self._party.Winner)
		self._party = nil
	end
	self:_place()
	for side, rig in self.Rigs do
		self._knock[side] *= math.exp(-dt * 5)
		local loser = if self.Down and self.Down ~= side then self.Rigs[self.Down] else nil
		local room = if loser then FightChoreography.Room(rig, loser) else 0
		self._room[side] += ((if loser then math.max(room, self._room[side]) else 0) - self._room[side]) * (1 - math.exp(-6 * math.min(dt, 0.25)))
		rig.Offset = Vector3.new(0, 0, self._knock[side] + self._room[side])
		rig:Step(math.min(dt, 0.25))
		self.Damage[side]:Step(math.min(dt, 0.25))
	end
	for _, scene in self._scenes do
		scene:Step(math.min(dt, 0.25))
	end
	if self._flashLeft > -1 then
		self._flashLeft -= dt
		local k = math.clamp(self._flashLeft / 0.14, 0, 1)
		self._flash.Transparency = 1 - 0.75 * k
		self._flash.Size = Vector3.one * math.max((self._flashSize or 1) * (1.25 - 0.5 * k), 0.1)
		if k == 0 then
			self._flash.Transparency = 1
			self._flashLeft = -1
		end
	end
end

-- Where a camera should look: between the robots, or toward the one that went down.
function FightStage:Focus(): Vector3
	local mid = (self._at.A + self._at.B) / 2 + Vector3.new(0, 4.4, 0)
	if self.Down then
		return mid:Lerp(self._at[self.Down] + Vector3.new(0, 2.4, 0), 0.4)
	end
	return mid
end

function FightStage:Stop(winner: string)
	if self._stopped then
		return
	end
	self._stopped = true
	self._next = #self._windups + 1
	self.Playback:Stop(winner)
	if self.Down == winner then
		self.Down = nil -- they get up for it
	end
end

function FightStage:Destroy()
	self:_clearScenes()
	for side, rig in self.Rigs do
		self.Damage[side]:Destroy()
		rig:Destroy()
	end
	self._folder:Destroy()
end

return FightStage