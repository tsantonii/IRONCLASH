--!strict
--[[
	RingFights
	Owner: Person 3 (World, UI and Events)

	What a passer-by sees at a ring with a fight on: the two robots fighting (World/FightStage) and two
	camera drones filming them (World/Drone, flown by Shared/Combat/DroneCam). The billboards show the
	drones' picture: RingFights.View(ringId) is exactly where the active drone is and looks.
	With no fight on, one drone films the champion statue instead.

	While the player is in or watching a fight (Person 2's "CombatHUD" is up) the robots here step aside, because
	the presenter draws its own; the drones stay and keep out of the player's own camera.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Combat = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat")
local DroneCam = require(Combat:WaitForChild("DroneCam"))
local BattleFeed = require(Combat:WaitForChild("BattleFeed")) :: any
local Drone = require(script.Parent:WaitForChild("Drone"))
local FightStage = require(script.Parent:WaitForChild("FightStage"))
local Settings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Lib"):WaitForChild("Settings")) :: any

local RingFights = {}

RingFights.CanvasHeight = 3.3 -- the canvas above a ring's pivot (tools/WorldBuilder)
RingFights.CutSeconds = 9 -- the billboards switch drone this often
local STAGE_DISTANCE = 190 -- robots and drones are only drawn this near
local LEAVE_SECONDS = 2.5

type Crew = { Cams: { any }, Drones: { any }, Stage: any?, BattleId: string?, Frame: CFrame?, Down: string?, Leaving: number?, Started: number }
local crews: { [number]: Crew } = {} -- by ring id
local idleCam = DroneCam.new(0.1)
local idleDrone: any = nil
local folder: Folder

-- The active drone of a ring: its camera in the ring's own space, field of view and number.
function RingFights.View(ringId: number?): (CFrame, number, number)
	local crew = ringId and crews[ringId]
	if not crew then
		return idleCam:GetCFrame(), idleCam.FieldOfView, 1
	end
	local n = math.floor((os.clock() - crew.Started) / RingFights.CutSeconds) % #crew.Cams + 1
	return crew.Cams[n]:GetCFrame(), crew.Cams[n].FieldOfView, n
end

local function ringFrame(ringId: number): CFrame?
	for _, ring in CollectionService:GetTagged("CombatRing") do
		if ring:IsA("Model") and ring:GetAttribute("RingId") == ringId then
			return ring:GetPivot() * CFrame.new(0, RingFights.CanvasHeight, 0)
		end
	end
	return nil
end

local function newCrew(): Crew
	local cams = { DroneCam.new(0.12, 1), DroneCam.new(0.62, 1) }
	for i, cam in cams do
		-- They come down from above the ring, clear of the scoreboard.
		cam.Position = Vector3.new(if i == 1 then 13 else -13, 32, 4)
	end
	return { Cams = cams, Drones = {}, Started = os.clock() }
end

local function dropStage(crew: Crew)
	if crew.Stage then
		crew.Stage:Destroy()
		crew.Stage = nil
	end
end

local function dropDrones(crew: Crew)
	for _, d in crew.Drones do
		d:Destroy()
	end
	table.clear(crew.Drones)
end

local function focusOf(b: any, crew: Crew): Vector3
	if crew.Stage then
		return crew.Stage:Focus()
	end
	return if b and (b.A.Health <= 0 or b.B.Health <= 0) then Vector3.new(if b.A.Health <= 0 then -1.8 else 1.8, 3.6, 0) else Vector3.new(0, 4.4, 0)
end

local started = false
function RingFights.Init()
	if started then
		return
	end
	started = true
	folder = Instance.new("Folder")
	folder.Name = "RingFights"
	folder.Parent = workspace
	BattleFeed.Start()
	local playerGui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")

	local byRing: { [number]: any } = {}
	local sinceFeed = math.huge
	RunService.Heartbeat:Connect(function(dt)
		sinceFeed += dt
		if sinceFeed > 0.2 then
			sinceFeed = 0
			table.clear(byRing)
			for _, b in BattleFeed.GetLive() do
				if type(b.RingId) == "number" then
					local old = byRing[b.RingId]
					if old == nil or (old.Winner ~= nil and b.Winner == nil) then
						byRing[b.RingId] = b
					end
				end
			end
		end
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position else Vector3.zero
		local watching = playerGui:FindFirstChild("CombatHUD") ~= nil

		for ringId, b in byRing do
			local crew = crews[ringId]
			if crew == nil then
				crew = newCrew()
				crews[ringId] = crew
			end
			crew.Leaving = nil
			crew.Frame = ringFrame(ringId)
			local near = crew.Frame ~= nil and ((crew.Frame :: CFrame).Position - eye).Magnitude < STAGE_DISTANCE
			if crew.BattleId ~= b.BattleId or not near or watching then
				dropStage(crew)
			end
			crew.BattleId = b.BattleId
			if near and not watching and crew.Stage == nil then
				local packet, elapsed = BattleFeed.GetPacket(b.BattleId)
				if packet then
					crew.Stage = FightStage.new(packet, elapsed, { Parent = folder, Frame = crew.Frame, Sounds = true, Calm = Settings.Get("ReduceEffects") })
				end
			end
		end

		for ringId, crew in crews do
			local b = byRing[ringId]
			if b == nil then
				-- The fight is over: the drones climb away.
				crew.Leaving = (crew.Leaving or 0) + dt
				dropStage(crew)
				if crew.Leaving > LEAVE_SECONDS then
					dropDrones(crew)
					crews[ringId] = nil
					continue
				end
			end
			if crew.Stage then
				if b and b.Forfeit then
					crew.Stage:Stop(b.Winner)
				end
				local newest, _, from = BattleFeed.GetPacket(crew.BattleId)
				if newest and from and newest ~= crew.Stage.Packet then
					crew.Stage:Patch(newest, from)
				end
				crew.Stage:Step(dt * (if crew.BattleId then BattleFeed.GetSpeed(crew.BattleId) else 1))
			end
			local frame = crew.Frame
			local near = frame ~= nil and (frame.Position - eye).Magnitude < STAGE_DISTANCE
			local avoid = if watching and near then DroneCam.AngleOf((frame :: CFrame):PointToObjectSpace(eye)) else nil
			local focus = focusOf(b, crew)
			for i, cam in crew.Cams do
				cam:Step(dt, focus, { Avoid = avoid, Close = b ~= nil and (b.A.Health <= 0 or b.B.Health <= 0) })
				if near and frame then
					local drone = crew.Drones[i]
					if drone == nil then
						drone = Drone.new(folder)
						crew.Drones[i] = drone
					end
					local lift = if crew.Leaving then (crew.Leaving / LEAVE_SECONDS) ^ 2 * 45 else 0
					drone:Pose(frame * CFrame.new(0, lift, 0) * cam:GetCFrame(), frame:VectorToWorldSpace(cam.Acceleration), dt)
				end
			end
			if not near and #crew.Drones > 0 then
				dropDrones(crew)
			end
		end

		-- Nothing on: one drone keeps the champion company.
		idleCam:Step(dt, Vector3.new(0, 5.2, 0))
		local spot = CollectionService:GetTagged("ChampionStatue")[1]
		local wanted = next(crews) == nil and spot ~= nil and spot:IsA("BasePart") and ((spot :: BasePart).Position - eye).Magnitude < STAGE_DISTANCE
		if wanted then
			if idleDrone == nil then
				idleDrone = Drone.new(folder)
			end
			local base = (spot :: BasePart).CFrame
			idleDrone:Pose(base * idleCam:GetCFrame(), base:VectorToWorldSpace(idleCam.Acceleration), dt)
		elseif idleDrone then
			idleDrone:Destroy()
			idleDrone = nil
		end
	end)
end

return RingFights