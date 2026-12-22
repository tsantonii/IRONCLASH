--!strict
--[[
	Dances
	Owner: Person 3 (World, UI and Events)

	Makes characters dance. The server says who dances what (player attribute "Emote", Progression.HubActivity); every
	client moves the joints itself with the same motions the robots use (Shared.Combat.CosmeticAnimations), so no
	animation assets are needed and it costs no network traffic. Robots: World/Companions.
	Your own dance stops the moment you move.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RobotRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("RobotRig")) :: any
local ProgressionClient = require(ReplicatedStorage.Shared:WaitForChild("ProgressionClient"))

local Dances = {}

local SHOW_DISTANCE = 130
local FADE = 0.22
local HIP_HEIGHT = 2.9 -- the robot's hips above the floor: its bounces are scaled to the character's legs

-- Robot body part -> the R15 joint that turns the same limb.
local JOINTS: { [string]: { string } } = {
	Hips = { "LowerTorso", "Root" },
	Torso = { "UpperTorso", "Waist" },
	Head = { "Head", "Neck" },
	UpperArmL = { "LeftUpperArm", "LeftShoulder" },
	UpperArmR = { "RightUpperArm", "RightShoulder" },
	ForearmL = { "LeftLowerArm", "LeftElbow" },
	ForearmR = { "RightLowerArm", "RightElbow" },
	ThighL = { "LeftUpperLeg", "LeftHip" },
	ThighR = { "RightUpperLeg", "RightHip" },
	ShinL = { "LeftLowerLeg", "LeftKnee" },
	ShinR = { "RightLowerLeg", "RightKnee" },
}

type Dance = { Id: string, At: number, Character: Model, Joints: { [string]: any }, Legs: number, Pose: any }
local dances: { [Player]: Dance } = {}

local function start(player: Player)
	dances[player] = nil
	local value = player:GetAttribute("Emote")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if type(value) ~= "string" or character == nil or humanoid == nil or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local id = string.split(value, ":")[1]
	if RobotRig.Animations[id] == nil then
		return
	end
	local joints = {}
	for limb, where in JOINTS do
		local part = character:FindFirstChild(where[1])
		local joint = part and part:FindFirstChild(where[2])
		if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
			joints[limb] = joint
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local legs = humanoid.HipHeight + (if root and root:IsA("BasePart") then root.Size.Y / 2 else 1)
	dances[player] = { Id = id, At = os.clock(), Character = character, Joints = joints, Legs = legs, Pose = { Rot = {}, Root = Vector3.zero } }
end

function Dances.Init()
	local function track(player: Player)
		player:GetAttributeChangedSignal("Emote"):Connect(function()
			start(player)
		end)
		start(player)
	end
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		dances[player] = nil
	end)

	local me = Players.LocalPlayer :: Player
	-- After the normal animations have been worked out, before they are used.
	RunService.PreSimulation:Connect(function()
		local camera = workspace.CurrentCamera
		for player, d in dances do
			local humanoid = d.Character:FindFirstChildOfClass("Humanoid")
			if d.Character ~= player.Character or humanoid == nil or humanoid.Health <= 0 then
				dances[player] = nil
				continue
			end
			if player == me and humanoid.MoveDirection.Magnitude > 0.1 then
				dances[player] = nil
				task.spawn(ProgressionClient.StopEmote)
				continue
			end
			if camera and (camera.CFrame.Position - d.Character:GetPivot().Position).Magnitude > SHOW_DISTANCE then
				continue
			end
			local t = os.clock() - d.At
			RobotRig.Sample(d.Id, t, d.Pose)
			local w = math.min(1, t / FADE)
			for limb, joint in d.Joints do
				local turn = d.Pose.Rot[limb] or CFrame.identity
				if limb == "Hips" then
					turn = CFrame.new(d.Pose.Root * d.Legs / HIP_HEIGHT) * turn
				end
				joint.Transform = if w < 1 then joint.Transform:Lerp(turn, w) else turn
			end
		end
	end)
end

return Dances
