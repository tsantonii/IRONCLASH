--!strict
--[[
	Sprint
	Owner: Person 3 (World, UI and Events)

	Walk a little faster than default, and sprint: hold Shift (or click the gamepad's left stick)
	on desktop and console; on touch a Sprint button toggles it. The speed eases between walk and
	sprint, and the camera widens a touch while sprinting (off with Reduce effects).
	Speeds are in Config.World.Movement; the server's MovementGuard checks the limit.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Movement = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Movement")) :: any
local UI = script.Parent.Parent:WaitForChild("UI")
local Settings = require(UI:WaitForChild("Lib"):WaitForChild("Settings")) :: any

local Sprint = {}

local player = Players.LocalPlayer
local sprinting = false
local humanoid: Humanoid? = nil
local baseFov: number? = nil
local speedTween: Tween? = nil
local fovTween: Tween? = nil

local ACTION = "IRONCLASH_Sprint"

local function apply()
	local h = humanoid
	if not h or h.Parent == nil then
		return
	end
	local info = TweenInfo.new(Movement.RampSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if speedTween then
		speedTween:Cancel()
	end
	speedTween = TweenService:Create(h, info, { WalkSpeed = if sprinting then Movement.SprintSpeed else Movement.WalkSpeed })
	;(speedTween :: Tween):Play()
	local camera = workspace.CurrentCamera
	if camera and Movement.SprintFovBoost > 0 and not Settings.Get("ReduceEffects") then
		baseFov = baseFov or camera.FieldOfView
		if fovTween then
			fovTween:Cancel()
		end
		-- Leave the camera alone while a fight has it (CombatPresenter sets Scriptable).
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			fovTween = TweenService:Create(camera, info, { FieldOfView = (baseFov :: number) + (if sprinting then Movement.SprintFovBoost else 0) })
			;(fovTween :: Tween):Play()
		end
	end
	local button = ContextActionService:GetButton(ACTION)
	if button then
		ContextActionService:SetTitle(ACTION, if sprinting then "Walk" else "Sprint")
	end
end

function Sprint.Set(on: boolean)
	if sprinting ~= on then
		sprinting = on
		apply()
	end
end

function Sprint.IsSprinting(): boolean
	return sprinting
end

local function onAction(_name: string, state: Enum.UserInputState, input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch then
		-- Touch: the on-screen button toggles.
		if state == Enum.UserInputState.Begin then
			Sprint.Set(not sprinting)
		end
	else
		-- Keyboard and gamepad: hold to sprint.
		if state == Enum.UserInputState.Begin then
			Sprint.Set(true)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			Sprint.Set(false)
		end
	end
	return Enum.ContextActionResult.Pass
end

local function onCharacter(character: Model)
	local h = character:WaitForChild("Humanoid", 10)
	if not (h and h:IsA("Humanoid")) then
		return
	end
	humanoid = h
	sprinting = false
	h.WalkSpeed = Movement.WalkSpeed
	apply()
end

local started = false
function Sprint.Init()
	if started then
		return
	end
	started = true
	ContextActionService:BindAction(ACTION, onAction, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle(ACTION, "Sprint")
	ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -150))
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	player.CharacterAdded:Connect(onCharacter)
	-- Typing in a text box never leaves sprint stuck on.
	UserInputService.TextBoxFocused:Connect(function()
		if not UserInputService.TouchEnabled then
			Sprint.Set(false)
		end
	end)
end

return Sprint
