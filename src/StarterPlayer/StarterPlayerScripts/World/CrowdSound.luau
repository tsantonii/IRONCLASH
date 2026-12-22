--!strict
--[[
	CrowdSound
	Owner: Person 3 (World, UI and Events)

	The sound of the fans: a quiet murmur everywhere, cheering that swells with live fights (louder near a ring,
	loudest at a knockout), and a short cheer now and then. Files: Config/Sounds.Crowd. The player has their own
	switch and slider for it in Settings (SoundKit group "Crowd").
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Sounds"))
local SoundKit = require(Shared:WaitForChild("SoundKit"))
local Crowd = require(script.Parent:WaitForChild("Crowd")) :: any

local CrowdSound = {}

local MURMUR = 0.22
local CHEERING = 0.5 -- at full excitement
local CHEER = 0.32
local HEARD_FROM = 220 -- studs: a fight further off than this doesn't raise the cheering
local TICK = 0.2
local GAP_MIN, GAP_MAX = 25, 55 -- seconds between the short cheers

-- How loud the cheering is (0..1) for someone at `eye`: the nearest exciting ring decides. Pure, for tests.
function CrowdSound.Level(targets: { [number]: number }, rings: { [number]: Vector3 }, eye: Vector3): number
	local best = 0
	for ring, excitement in targets do
		local at = rings[ring]
		if at then
			local near = 1 - math.clamp((at - eye).Magnitude / HEARD_FROM, 0, 1)
			best = math.max(best, excitement * (0.25 + 0.75 * near))
		end
	end
	return best
end

local function sound(id: string, volume: number, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.Name = "Crowd"
	s.SoundId = id
	s.Volume = volume
	s.Looped = looped
	s.SoundGroup = SoundKit.Group("Crowd")
	s.Parent = SoundService
	return s
end

local started = false
function CrowdSound.Init()
	if started then
		return
	end
	started = true
	local murmur = sound(Sounds.Crowd.Murmur, MURMUR, true)
	local cheering = sound(Sounds.Crowd.Cheering, 0, true)
	murmur:Play()
	cheering:Play()

	local boost = 0 -- a big moment in the fight being watched
	local BattleFeed: any = nil
	task.spawn(function()
		local combat = Shared:WaitForChild("Combat", 20)
		if combat then
			BattleFeed = require(combat:WaitForChild("BattleFeed"))
			local Presenter = require(combat:WaitForChild("CombatPresenter")) :: any
			if Presenter.Crowd then
				Presenter.Crowd.Event:Connect(function(_reaction, intensity)
					boost = math.max(boost, math.clamp(tonumber(intensity) or 0.5, 0, 1))
				end)
			end
		end
	end)

	task.spawn(function()
		local nextCheer = os.clock() + 12
		local level = 0
		while true do
			task.wait(TICK)
			local camera = workspace.CurrentCamera
			local rings = {}
			for _, ring in CollectionService:GetTagged("CombatRing") do
				local id = ring:GetAttribute("RingId")
				if ring:IsA("Model") and type(id) == "number" then
					rings[id] = ring:GetPivot().Position
				end
			end
			local target = CrowdSound.Level(Crowd.RingTargets(BattleFeed), rings, if camera then camera.CFrame.Position else Vector3.zero)
			target = math.max(target, boost)
			boost *= math.exp(-TICK * 0.9)
			-- Quick to rise, slow to settle, like people are.
			level += (target - level) * (1 - math.exp(-TICK * (if target > level then 4 else 0.8)))
			cheering.Volume = CHEERING * level
			if os.clock() > nextCheer then
				nextCheer = os.clock() + math.random(GAP_MIN, GAP_MAX)
				local s = sound(Sounds.Crowd.Cheers[math.random(#Sounds.Crowd.Cheers)], 0, false)
				s:Play()
				-- Swells up and dies away again, so it never starts or stops with a click.
				task.spawn(function()
					local length = 7
					local from = os.clock()
					while os.clock() - from < length do
						s.Volume = CHEER * math.sin(math.pi * (os.clock() - from) / length)
						task.wait(0.05)
					end
					s:Destroy()
				end)
			end
		end
	end)
end

return CrowdSound
