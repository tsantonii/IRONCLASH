--!strict
--[[
	EmoteWheel
	Owner: Person 3 (World, UI and Events)

	Press V (or the dancer button next to WELD, or D-pad down) and pick a dance: your character and your robot both do
	it, for everybody. Moving stops it. What is on the wheel is chosen in Craft, Cosmetics.

	  EmoteWheel.Init(openCosmetics: () -> ())
	  EmoteWheel.Toggle()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Lib.Ui)
local GameData = require(script.Parent.Lib.GameData)
local CosmeticData = require(script.Parent.Lib.CosmeticData)
local ProgressionClient = require(ReplicatedStorage.Shared.ProgressionClient)
local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any

local Theme = Ui.Theme
local P = Ui.P

local EmoteWheel = {}

local RADIUS = 158
local NUMBERS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight }

local player = Players.LocalPlayer :: Player
local gui: ScreenGui?
local scale: UIScale
local note: TextLabel
local centre: TextButton
local slots: { TextButton } = {}
local openCosmetics: () -> ()

local function close()
	if gui then
		gui.Enabled = false
	end
end

local function dance(slot: number)
	local state = CosmeticData.Get()
	local id = state and state.Wheel[slot]
	if id == nil then
		return
	elseif id == "" then
		close()
		openCosmetics()
		return
	end
	local reply = ProgressionClient.Emote(id)
	if reply.ok then
		close()
	else
		SoundKit.Play("Error")
		note.Text = if reply.err == "busy" then "Not right now" else GameData.ErrorText(reply.err)
	end
end

local function draw()
	local state = CosmeticData.Get()
	for i, b in slots do
		local entry = if state then Cosmetics.List[state.Wheel[i]] else nil
		b.Text = if entry then entry.Icon else "+"
		b.TextColor3 = if entry then P.White else P.Steel400
		;(b:FindFirstChild("Caption") :: TextLabel).Text = if entry then entry.DisplayName else "Empty"
		local stroke = b:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = if entry then Theme.GetRarity(entry.Rarity).Color else P.Steel600
		stroke.Thickness = 2.5
	end
	centre.Text = if player:GetAttribute("Emote") then "STOP" else "CLOSE"
end

function EmoteWheel.Toggle()
	if gui == nil then
		return
	elseif gui.Enabled then
		close()
	elseif Ui.playerGui():FindFirstChild("CombatHUD") == nil then -- not over a fight
		note.Text = "Pick a dance"
		draw()
		gui.Enabled = true
		scale.Scale = 0.8
		Ui.tween(scale, Theme.TweenNormal, { Scale = 1 }, Enum.EasingStyle.Back)
		SoundKit.Play("Open")
		if CosmeticData.Get() == nil then
			task.spawn(CosmeticData.Load)
		end
	end
end

function EmoteWheel.Init(open: () -> ())
	openCosmetics = open
	local screen = Ui.screenGui("IRONCLASH_Emotes", 21)
	gui = screen
	screen.Enabled = false
	Ui.attachScale(screen)
	-- A click next to the wheel closes it.
	local back = Ui.make("TextButton", { AutoButtonColor = false, Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = screen })
	back.Activated:Connect(close)
	local wheel = Ui.make("Frame", { BackgroundColor3 = P.Steel900, BackgroundTransparency = 0.25, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.48), Size = UDim2.fromOffset(460, 460), Parent = screen })
	Ui.corner(wheel, 230)
	Ui.stroke(wheel, P.EnergyPurple, 2, 0.3)
	scale = Ui.make("UIScale", { Parent = wheel })
	local function round(button: TextButton)
		(button:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
	end
	for i = 1, Cosmetics.WheelSlots do
		local a = (i - 1) / Cosmetics.WheelSlots * 2 * math.pi
		local b = Ui.button({ Name = "Slot" .. i, Text = "+", TextSize = 34, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.sin(a) * RADIUS, 0.5, -math.cos(a) * RADIUS - 8), Size = UDim2.fromOffset(72, 72), Parent = wheel }, "Ghost")
		round(b)
		Ui.label({ Name = "Caption", Text = "", Font = Theme.Fonts.Heading, TextSize = 12, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 3), Size = UDim2.fromOffset(110, 0), Parent = b })
		b.Activated:Connect(function()
			dance(i)
		end)
		slots[i] = b
	end
	centre = Ui.button({ Name = "Centre", Text = "CLOSE", Font = Theme.Fonts.Display, TextSize = 18, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromOffset(84, 84), Parent = wheel }, "Danger")
	round(centre)
	centre.Activated:Connect(function()
		close()
		if player:GetAttribute("Emote") then
			ProgressionClient.StopEmote()
		end
	end)
	note = Ui.label({ Text = "", Font = Theme.Fonts.Heading, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.44, 47), Size = UDim2.fromOffset(170, 0), Parent = wheel })
	local more = Ui.button({ Name = "More", Text = "Get more", TextSize = 13, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.44, 70), Size = UDim2.fromOffset(110, 26), Parent = wheel }, "Primary")
	more.Activated:Connect(function()
		close()
		openCosmetics()
	end)
	CosmeticData.Changed:Connect(draw)
	player:GetAttributeChangedSignal("Emote"):Connect(draw)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		elseif input.KeyCode == Enum.KeyCode.V or input.KeyCode == Enum.KeyCode.DPadDown then
			EmoteWheel.Toggle()
		elseif screen.Enabled then
			local slot = table.find(NUMBERS, input.KeyCode)
			if slot then
				dance(slot)
			end
		end
	end)
	Ui.playerGui().ChildAdded:Connect(function(child)
		if child.Name == "CombatHUD" then
			close()
		end
	end)
end

return EmoteWheel
