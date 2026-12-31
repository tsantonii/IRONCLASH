--!strict
--[[
	SkyTrain
	Owner: Person 3 (World, UI and Events). CLIENT-ONLY visuals.

	Drives the elevated train round the arena. The server's copy (tools/WorldBuilder, Model tagged "SkyTrain") stands
	still. The track is a circle round the world's middle, so every part just turns about it.
	Reduce effects leaves the train parked.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Settings = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Lib"):WaitForChild("Settings")) :: any

local SkyTrain = {}

local LAP_SECONDS = 55

-- Where the train is `t` seconds in: a turn about the middle. Pure, for tests.
function SkyTrain.Turn(t: number): CFrame
	return CFrame.Angles(0, -(t / LAP_SECONDS % 1) * 2 * math.pi, 0)
end

local started = false
function SkyTrain.Init()
	if started then
		return
	end
	started = true
	local parts: { BasePart } = {}
	local rest: { CFrame } = {}
	local function add(train: Instance)
		for _, d in train:GetDescendants() do
			if d:IsA("BasePart") and not table.find(parts, d) then
				table.insert(parts, d)
				table.insert(rest, d.CFrame)
			end
		end
	end
	for _, train in CollectionService:GetTagged("SkyTrain") do
		add(train)
	end
	CollectionService:GetInstanceAddedSignal("SkyTrain"):Connect(function(train)
		task.defer(add, train)
	end)
	local clock = 0
	RunService.RenderStepped:Connect(function(dt: number)
		if #parts == 0 or Settings.Get("ReduceEffects") == true then
			return
		end
		clock += dt
		local turn = SkyTrain.Turn(clock)
		local frames = table.create(#parts)
		for i, cf in rest do
			frames[i] = turn * cf
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return SkyTrain
