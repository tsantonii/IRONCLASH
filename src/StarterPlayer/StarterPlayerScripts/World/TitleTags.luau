--!strict
--[[
	TitleTags
	Owner: Person 3 (World, UI and Events)

	The title a player wears (attributes "Title" and "TitleRarity", set by Progression.ProgressionBootstrap), floating over
	their name in its rarity's colour.
]]

local Players = game:GetService("Players")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Lib"):WaitForChild("Ui")).Theme

local TitleTags = {}

local DISTANCE = 70

local function refresh(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("TitleTag")
	if old then
		old:Destroy()
	end
	local title = player:GetAttribute("Title")
	if type(title) ~= "string" or title == "" then
		return
	end
	local rarity = player:GetAttribute("TitleRarity")
	local gui = Instance.new("BillboardGui")
	gui.Name = "TitleTag"
	gui.Size = UDim2.fromOffset(260, 26)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.9, 0)
	gui.MaxDistance = DISTANCE
	gui.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Theme.Fonts.Display
	text.TextSize = 17
	text.TextColor3 = if type(rarity) == "string" then Theme.GetRarity(rarity).Color:Lerp(Color3.new(1, 1, 1), 0.25) else Color3.fromRGB(225, 230, 240)
	text.TextStrokeTransparency = 0.3
	text.Text = title
	text.Parent = gui
	gui.Parent = head
end

function TitleTags.Init()
	local function track(player: Player)
		for _, name in { "Title", "TitleRarity" } do
			player:GetAttributeChangedSignal(name):Connect(function()
				refresh(player)
			end)
		end
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			refresh(player)
		end)
		refresh(player)
	end
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
end

return TitleTags
