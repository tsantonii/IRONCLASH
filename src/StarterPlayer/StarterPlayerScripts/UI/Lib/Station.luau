--!strict
--[[
	Station (client)
	Owner: Person 3 (World, UI and Events)

	This player's own welding station, for the HUD, the Station screen and World/WeldFx.
	  Station.Mine() -> Model?      the model in the world (Services/WeldStations)
	  Station.IsWelding() -> boolean   standing at it right now (the server decides)
	  Station.Changed               Welding or the model changed
	  Station.SetGuide(on), Station.Guide   the trail that leads the player there
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Station = {}

local changed = Instance.new("BindableEvent")
Station.Changed = changed.Event
Station.Guide = false

local mine: Model? = nil

function Station.Mine(): Model?
	return if mine and mine.Parent then mine else nil
end

function Station.IsWelding(): boolean
	local m = Station.Mine()
	return m ~= nil and m:GetAttribute("Welding") == true
end

function Station.SetGuide(on: boolean)
	if Station.Guide ~= on then
		Station.Guide = on
		changed:Fire()
	end
end

local function take(m: Instance)
	local player = Players.LocalPlayer
	if player and m:IsA("Model") and m:GetAttribute("OwnerId") == player.UserId then
		mine = m
		m:GetAttributeChangedSignal("Welding"):Connect(function()
			if m:GetAttribute("Welding") then
				Station.Guide = false
			end
			changed:Fire()
		end)
		changed:Fire()
	end
end

local started = false
function Station.Init()
	if started then
		return
	end
	started = true
	for _, m in CollectionService:GetTagged("WeldStation") do
		take(m)
	end
	CollectionService:GetInstanceAddedSignal("WeldStation"):Connect(take)
end

return Station