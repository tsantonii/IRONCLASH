--!strict
--[[
	Crowd
	Owner: Person 3 (World, UI and Events)

	Animates the robot spectators on each ring's bleacher (Models tagged "Spectator" with a RingId,
	built by tools/WorldBuilder). They sway gently when their ring is empty, bounce and wave while a
	fight is on there, and jump with both arms up when it ends. Moves are eased (smooth sine arcs and
	an eased excitement level), and every robot has its own timing so they never move in lockstep.
	Each robot only moves straight up from its own spot, so robots never run into each other.

	Client-only and purely visual. Off when the player turns on Reduce effects.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Settings = require(UI:WaitForChild("Lib"):WaitForChild("Settings")) :: any

local Crowd = {}

local MAX_DISTANCE = 260 -- studs from the camera; robots further away stay still
local FRAME = 1 / 30 -- update rate

type Fan = {
	Model: Model,
	Ring: number,
	Base: CFrame, -- the body's resting CFrame
	Parts: { BasePart },
	Offsets: { CFrame }, -- each part relative to the body at rest
	Phase: number,
	Speed: number,
}

local fans: { Fan } = {}
local excitement: { [number]: number } = {} -- per ring, eased toward its target
local boost: { [number]: number } = {} -- short extra cheer from the fight being watched

-- Target excitement per ring state.
Crowd.IDLE = 0.08
Crowd.LIVE = 0.55
Crowd.WINNER = 1

-- Every part a spectator has (tools/WorldBuilder). With streaming on, a model can arrive before
-- its parts, so add() waits for them instead of skipping the robot.
local PART_NAMES = { "Legs", "Body", "Head", "Visor", "ArmL", "ArmR" }

local function add(model: Instance)
	if not model:IsA("Model") then
		return
	end
	for _, fan in fans do
		if fan.Model == model then
			return
		end
	end
	local ring = model:GetAttribute("RingId")
	if type(ring) ~= "number" then
		return
	end
	for _, name in PART_NAMES do
		if not model:FindFirstChild(name) then
			task.spawn(function()
				for _, n in PART_NAMES do
					if not model:WaitForChild(n, 30) then
						return -- streamed away again; it is added when it comes back
					end
				end
				add(model)
			end)
			return
		end
	end
	local body = model.PrimaryPart or model:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		return
	end
	local parts, offsets = {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			table.insert(offsets, body.CFrame:ToObjectSpace(d.CFrame))
		end
	end
	-- Timing from the position: stable per robot, different between neighbours.
	local p = body.Position
	local seed = math.abs(math.sin(p.X * 12.9898 + p.Z * 78.233)) * 43758.5453 % 1
	table.insert(fans, {
		Model = model,
		Ring = ring,
		Base = body.CFrame,
		Parts = parts,
		Offsets = offsets,
		Phase = seed * math.pi * 2,
		Speed = 5.5 + seed * 2.5,
	})
end

-- The pose of one robot at time `t` with excitement `e` (0..1). Returns CFrames for its parts.
function Crowd.Pose(fan: Fan, t: number, e: number): { CFrame }
	local wave = math.sin(t * fan.Speed + fan.Phase)
	-- A jump is the positive half of the wave, squared: eases off the ground and back down.
	local hop = math.max(0, wave) ^ 2 * 1.6 * e
	local sway = math.sin(t * 1.7 + fan.Phase) * math.rad(6) * (1 - e * 0.5)
	local body = fan.Base * CFrame.new(0, hop, 0) * CFrame.Angles(0, 0, sway)
	local raise = math.rad(150) * math.clamp(e * 1.4, 0, 1) * (0.75 + 0.25 * math.sin(t * fan.Speed * 0.5 + fan.Phase))
	local out = table.create(#fan.Parts)
	for i, part in fan.Parts do
		local offset = fan.Offsets[i]
		if part.Name == "ArmL" or part.Name == "ArmR" then
			local side = if part.Name == "ArmL" then -1 else 1
			-- Swing the arm up around its shoulder (the top of the arm).
			local shoulder = offset * CFrame.new(0, part.Size.Y / 2, 0)
			offset = shoulder * CFrame.Angles(0, 0, -side * raise) * CFrame.new(0, -part.Size.Y / 2, 0)
		end
		out[i] = body * offset
	end
	return out
end

local function ringTargets(BattleFeed: any): { [number]: number }
	local targets = {}
	if BattleFeed then
		for _, b in BattleFeed.GetLive() do
			if type(b.RingId) == "number" then
				local v = if b.Winner then Crowd.WINNER else Crowd.LIVE
				targets[b.RingId] = math.max(targets[b.RingId] or 0, v)
			end
		end
	end
	return targets
end

Crowd.RingTargets = ringTargets

local started = false
function Crowd.Init()
	if started then
		return
	end
	started = true
	for _, m in CollectionService:GetTagged("Spectator") do
		add(m)
	end
	CollectionService:GetInstanceAddedSignal("Spectator"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Spectator"):Connect(function(m)
		for i = #fans, 1, -1 do
			if fans[i].Model == m then
				table.remove(fans, i)
			end
		end
	end)

	local BattleFeed = nil
	local Presenter = nil
	pcall(function()
		local combat = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat", 10)
		if combat then
			BattleFeed = require(combat:WaitForChild("BattleFeed")) :: any
			Presenter = require(combat:WaitForChild("CombatPresenter")) :: any
		end
	end)
	if BattleFeed then
		BattleFeed.Start()
	end
	-- Big moments in the fight the player is watching make that ring's crowd roar.
	if Presenter and Presenter.Crowd then
		Presenter.Crowd.Event:Connect(function(_reaction, intensity)
			local camera = workspace.CurrentCamera
			if not camera then
				return
			end
			local best, bestDistance = nil, 80
			for _, fan in fans do
				local d = (fan.Base.Position - camera.Focus.Position).Magnitude
				if d < bestDistance then
					best, bestDistance = fan.Ring, d
				end
			end
			if best then
				boost[best] = math.max(boost[best] or 0, math.clamp(tonumber(intensity) or 0.5, 0, 1))
			end
		end)
	end

	local acc = 0
	local targets: { [number]: number } = {}
	local sinceFeed = math.huge
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < FRAME then
			return
		end
		local step = acc
		acc = 0
		if Settings.Get("ReduceEffects") then
			return
		end
		sinceFeed += step
		if sinceFeed > 0.5 then
			sinceFeed = 0
			targets = ringTargets(BattleFeed)
		end
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local t = os.clock()
		local movedParts, movedCFrames = {}, {}
		for ring, value in boost do
			boost[ring] = if value > 0.02 then value * math.exp(-step * 1.5) else nil
		end
		-- Each ring's excitement eases toward its target (about half a second).
		local seen = {}
		for _, fan in fans do
			if not seen[fan.Ring] then
				seen[fan.Ring] = true
				local target = math.max(targets[fan.Ring] or Crowd.IDLE, boost[fan.Ring] or 0)
				local e = excitement[fan.Ring] or Crowd.IDLE
				excitement[fan.Ring] = e + (target - e) * (1 - math.exp(-step * 2.5))
			end
		end
		for _, fan in fans do
			if (fan.Base.Position - eye).Magnitude <= MAX_DISTANCE then
				local pose = Crowd.Pose(fan, t, excitement[fan.Ring] or Crowd.IDLE)
				for i, part in fan.Parts do
					table.insert(movedParts, part)
					table.insert(movedCFrames, pose[i])
				end
			end
		end
		if #movedParts > 0 then
			workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Crowd
