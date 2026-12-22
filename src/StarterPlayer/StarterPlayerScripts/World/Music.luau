--!strict
--[[
	Music
	Owner: Person 3 (World, UI and Events)

	Which track plays: the workshop's in the hub, the ring's while a fight is on screen (Person 2's
	"CombatHUD"). Tracks, and how loud they are, live in Config/Sounds; the player's own volume in Settings.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundKit"))

local Music = {}

function Music.Init()
	local playerGui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local function pick()
		SoundKit.Music(if playerGui:FindFirstChild("CombatHUD") then "Fight" else "Hub")
	end
	playerGui.ChildAdded:Connect(pick)
	playerGui.ChildRemoved:Connect(pick)
	pick()
end

return Music