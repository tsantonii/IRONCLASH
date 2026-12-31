--!strict
--[[
	FlyingScreens
	Owner: Person 3 (World, UI and Events), with Person 2 (Combat). CLIENT-ONLY visuals.

	The big fight screens hang in the air under four propellers. This keeps them there: they bob, drift and lean a
	little like a drone holding its place, each in its own time, and their propellers spin.
	The server's copy (tools/WorldBuilder, Models named "FightBillboard" around a part tagged FightScreen with
	Billboard = true) stands still; players only ever see this one. Reduce effects holds the screens steady.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Lib"):WaitForChild("Settings")) :: any
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit")) :: any

local FlyingScreens = {}

local MOVE_DISTANCE = 420 -- further away than this they hold still
local SPIN = 26 -- radians a second

type Flyer = { Home: CFrame, Parts: { BasePart }, Rest: { CFrame }, Spin: { number }, Phase: number, Still: boolean }
local flyers: { [Model]: Flyer } = {}
local count = 0

-- Where a screen is, from its home, `t` seconds in. Pure, for tests: never more than a couple of studs away.
function FlyingScreens.Drift(t: number, phase: number, calm: boolean): CFrame
	if calm then
		return CFrame.identity
	end
	local a = t + phase * 7.3
	local offset = Vector3.new(math.sin(a * 0.41) * 0.7, math.sin(a * 0.83) * 0.8 + math.sin(a * 1.9) * 0.15, math.sin(a * 0.33 + 1) * 0.5)
	return CFrame.new(offset) * CFrame.Angles(math.sin(a * 0.52) * 0.018, math.sin(a * 0.29) * 0.03, -math.cos(a * 0.41) * 0.022)
end

local function add(screen: Instance)
	local m = screen.Parent
	if not screen:IsA("BasePart") or not screen:GetAttribute("Billboard") or not m or not m:IsA("Model") or flyers[m] then
		return
	end
	local home = m:GetPivot()
	local flyer: Flyer = { Home = home, Parts = {}, Rest = {}, Spin = {}, Phase = count, Still = false }
	count += 1
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(flyer.Parts, d)
			table.insert(flyer.Rest, home:ToObjectSpace(d.CFrame))
			table.insert(flyer.Spin, tonumber(d:GetAttribute("Spin")) or 0)
		end
	end
	flyers[m] = flyer
	m.Destroying:Connect(function()
		flyers[m] = nil
	end)
	local hum = SoundKit.Loop("DroneLoop", screen)
	if hum then
		hum:Play()
	end
end

local started = false
function FlyingScreens.Init()
	if started then
		return
	end
	started = true
	for _, screen in CollectionService:GetTagged("FightScreen") do
		add(screen)
	end
	CollectionService:GetInstanceAddedSignal("FightScreen"):Connect(function(screen)
		task.defer(add, screen)
	end)
	CollectionService:GetInstanceRemovedSignal("FightScreen"):Connect(function(screen)
		for m, flyer in flyers do
			if table.find(flyer.Parts, screen :: any) then
				flyers[m] = nil -- streamed out; picked up again when it comes back
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye, now = camera.CFrame.Position, os.clock()
		local calm = Settings.Get("ReduceEffects") == true
		for _, flyer in flyers do
			if (flyer.Home.Position - eye).Magnitude > MOVE_DISTANCE then
				continue
			end
			local at = flyer.Home * FlyingScreens.Drift(now, flyer.Phase, calm)
			local frames = table.create(#flyer.Parts)
			for i, rest in flyer.Rest do
				local spin = flyer.Spin[i]
				frames[i] = if spin ~= 0 then at * rest * CFrame.Angles(0, now * SPIN * spin % (2 * math.pi), 0) else at * rest
			end
			workspace:BulkMoveTo(flyer.Parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return FlyingScreens
