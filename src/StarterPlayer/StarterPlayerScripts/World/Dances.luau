--!strict
--[[
	Dances
	Owner: Person 3 (World, UI and Events)

	Makes characters dance. The server says who dances what (player attribute "Emote", Progression.HubActivity); every
	client moves the joints itself with the same motions the robots use (Shared.Combat.CosmeticAnimations), so no
	animation assets are needed and it costs no network traffic. Robots: World/Companions.
	The legs are bent to this character's own proportions so that its soles are on the floor (RobotMotion's Feet).
	Your own dance stops the moment you move.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RobotRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Combat"):WaitForChild("RobotRig")) :: any
local RobotMotion = require(ReplicatedStorage.Shared.Combat:WaitForChild("RobotMotion")) :: any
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
	FootL = { "LeftFoot", "LeftAnkle" },
	FootR = { "RightFoot", "RightAnkle" },
}

type Dance = { Id: string, At: number, Character: Model, Joints: { [string]: any }, Legs: number, Pose: any, Build: any?, Motion: any, Drawn: number }
local dances: { [Player]: Dance } = {}

-- Where a joint sits on the part above it and on the part it turns.
local function ends(joint: any): (CFrame?, CFrame?)
	if joint:IsA("Motor6D") then
		return joint.C0, joint.C1
	end
	local a, b = joint.Attachment0, joint.Attachment1
	return if a then a.CFrame else nil, if b then b.CFrame else nil
end

-- The legs of this character, as RobotMotion's Feet wants them; nil when it isn't put together the usual way.
local function measure(character: Model, joints: { [string]: any }, legs: number): any
	local function bone(upper: string, lower: string): Vector3?
		if joints[upper] == nil or joints[lower] == nil then
			return nil
		end
		local _, top = ends(joints[upper])
		local bottom = ends(joints[lower])
		return if top and bottom then bottom.Position - top.Position else nil
	end
	local build: any = { S = legs / HIP_HEIGHT }
	local longest = 0
	for _, side in { "L", "R" } do
		local hip, thigh, shin = bone("Hips", "Thigh" .. side), bone("Thigh" .. side, "Shin" .. side), bone("Shin" .. side, "Foot" .. side)
		local _, ankle = nil, nil
		if joints["Foot" .. side] then
			_, ankle = ends(joints["Foot" .. side])
		end
		local foot = character:FindFirstChild(if side == "L" then "LeftFoot" else "RightFoot")
		if not (hip and thigh and shin and ankle and foot and foot:IsA("BasePart")) or thigh.Magnitude < 0.05 or shin.Magnitude < 0.05 then
			return nil
		end
		build["Thigh" .. side], build["Shin" .. side] = { Joint = hip }, { Joint = thigh }
		build.Ankle, build.Boot = -shin.Magnitude / build.S, (ankle.Y + foot.Size.Y / 2) / build.S
		longest = math.max(longest, -hip.Y + thigh.Magnitude + shin.Magnitude + ankle.Y + foot.Size.Y / 2)
	end
	build.Hips = { Joint = Vector3.new(0, longest, 0) } -- straight legs reach the floor from here
	return build
end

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
	local build = measure(character, joints, legs)
	local motion = RobotMotion.new()
	if build then
		motion.Ankles, motion.Ankle, motion.Boot, motion.Mass = true, build.Ankle, build.Boot, 0
	end
	dances[player] = { Id = id, At = os.clock(), Character = character, Joints = joints, Legs = legs, Pose = { Rot = {}, Root = Vector3.zero }, Build = build, Motion = motion, Drawn = os.clock() }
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
			local build = d.Build
			local root = d.Character:FindFirstChild("HumanoidRootPart")
			local lower = 0 -- how far the hips' own joint is from where straight legs would put it
			if build and root and root:IsA("BasePart") then
				local now = os.clock()
				local floor = root.CFrame * CFrame.new(0, -d.Legs, 0)
				local hips = ends(d.Joints.Hips)
				lower = build.Hips.Joint.Y - (d.Legs + (if hips then hips.Position.Y else 0))
				d.Motion:Track(floor, now - d.Drawn)
				d.Motion:Feet(d.Pose, build, floor, build.S, now - d.Drawn, 1, nil, if RobotRig.Slides[d.Id] then "slide" else "step")
				d.Drawn = now
				for _, side in { "L", "R" } do -- a boot turns against its shin
					local own = d.Pose.Foot[side]
					local leg = d.Pose.Rot.Hips * d.Pose.Rot["Thigh" .. side] * d.Pose.Rot["Shin" .. side]
					d.Pose.Rot["Foot" .. side] = if own then CFrame.identity:Lerp(leg.Rotation:ToObjectSpace(own[1]), own[2]) else CFrame.identity
				end
			end
			local w = math.min(1, t / FADE)
			for limb, joint in d.Joints do
				local turn = d.Pose.Rot[limb] or CFrame.identity
				if limb == "Hips" then
					turn = CFrame.new(d.Pose.Root * d.Legs / HIP_HEIGHT + Vector3.new(0, lower, 0)) * turn
				end
				joint.Transform = if w < 1 then joint.Transform:Lerp(turn, w) else turn
			end
		end
	end)
end

return Dances
