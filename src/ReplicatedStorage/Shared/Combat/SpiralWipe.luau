--!strict
-- SpiralWipe
-- Owner: Person 2 (Combat). Client-only: the spiral that swallows the screen when you enter a fight.
--
-- Arms of coloured dots spin out from the middle until they cover everything, then fly on outwards and leave the
-- ring on screen. With Reduced Motion it is a short, plain fade.
--
--   SpiralWipe.Play(calm)      returns at once
--   SpiralWipe.CoverSeconds    after this long the screen is covered: swap what is behind it then

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local rgb = Color3.fromRGB

local SpiralWipe = { CoverSeconds = 0.5 }

local HOLD = 0.12
local OPEN = 0.65
local ARMS, DOTS = 6, 13
local COLORS = { rgb(235, 70, 60), rgb(255, 178, 40), rgb(60, 140, 255), rgb(190, 80, 255), rgb(255, 110, 60), rgb(70, 220, 235) }

local function easeOut(a: number): number
	return 1 - (1 - a) ^ 3
end

function SpiralWipe.Play(calm: boolean?): ScreenGui?
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local old = playerGui:FindFirstChild("SpiralWipe")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SpiralWipe"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = rgb(12, 12, 20)
	back.BackgroundTransparency = 1
	back.BorderSizePixel = 0
	back.Parent = gui

	local dots = {}
	if not calm then
		for arm = 1, ARMS do
			for i = 1, DOTS do
				local dot = Instance.new("Frame")
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.BackgroundColor3 = COLORS[arm]:Lerp(Color3.new(1, 1, 1), 0.35 * (1 - i / DOTS))
				dot.BorderSizePixel = 0
				dot.Size = UDim2.new()
				dot.ZIndex = DOTS - i + 2
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0.5, 0)
				corner.Parent = dot
				dot.Parent = gui
				table.insert(dots, { Frame = dot, Arm = arm, Out = i / DOTS })
			end
		end
	end
	gui.Parent = playerGui

	local start = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if gui.Parent == nil or t > SpiralWipe.CoverSeconds + HOLD + OPEN then
			connection:Disconnect()
			gui:Destroy()
			return
		end
		local closing = math.clamp(t / SpiralWipe.CoverSeconds, 0, 1)
		local opening = math.clamp((t - SpiralWipe.CoverSeconds - HOLD) / OPEN, 0, 1)
		-- The dots do the work; the dark behind them only fills the gaps.
		back.BackgroundTransparency = if opening > 0 then math.min(1, opening * 2) else 1 - math.clamp((closing - 0.45) / 0.5, 0, 1)
		local size = gui.AbsoluteSize
		local reach = size.Magnitude / 2
		for _, dot in dots do
			-- Each dot sets off a little later the further out it belongs.
			local a = easeOut(math.clamp((closing - dot.Out * 0.35) / 0.65, 0, 1))
			local away = easeOut(math.clamp((opening - (1 - dot.Out) * 0.3) / 0.7, 0, 1))
			local radius = reach * (dot.Out * a + away * 1.25)
			local angle = dot.Arm / ARMS * 2 * math.pi + dot.Out * 3.4 + t * 4.2
			local d = reach * (0.16 + 0.4 * dot.Out) * a * (1 - away * 0.8)
			dot.Frame.Position = UDim2.fromOffset(size.X / 2 + math.cos(angle) * radius, size.Y / 2 + math.sin(angle) * radius)
			dot.Frame.Size = UDim2.fromOffset(d, d)
		end
	end)
	return gui
end

return SpiralWipe