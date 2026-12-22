--!strict
--[[
	PlayerClick
	Owner: Person 3 (World, UI and Events)

	Click (or tap) another player's character to open their stats (UI/Screens/Players). Pointing at one shows a
	soft outline first. Everything here is on this client only.
]]

local Players = game:GetService("Players")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Lib"):WaitForChild("Ui")).Theme

local PlayerClick = {}

local DISTANCE = 40

local clicked = Instance.new("BindableEvent")
PlayerClick.Clicked = clicked.Event -- (Player)

local outline: Highlight? = nil

local function watch(player: Player, character: Model)
	local detector = Instance.new("ClickDetector")
	detector.Name = "ShowStats"
	detector.MaxActivationDistance = DISTANCE
	detector.MouseHoverEnter:Connect(function()
		if outline then
			outline.Adornee, outline.Enabled = character, true
		end
	end)
	detector.MouseHoverLeave:Connect(function()
		if outline and outline.Adornee == character then
			outline.Adornee, outline.Enabled = nil, false
		end
	end)
	detector.MouseClick:Connect(function()
		clicked:Fire(player)
	end)
	detector.Parent = character
end

function PlayerClick.Init()
	local h = Instance.new("Highlight")
	h.Name = "PlayerOutline"
	h.Enabled = false -- without a target it would outline its parent, the whole world
	h.FillTransparency = 0.9
	h.FillColor = Theme.Palette.ElectricBlue
	h.OutlineColor = Theme.Palette.ElectricBlue
	h.OutlineTransparency = 0.2
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = workspace
	outline = h
	local function add(player: Player)
		if player == Players.LocalPlayer then
			return
		end
		player.CharacterAdded:Connect(function(character)
			watch(player, character)
		end)
		if player.Character then
			watch(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
end

return PlayerClick
