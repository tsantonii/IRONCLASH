--!strict
--[[
	WorldEventService.DecorationService
	Owner: Person 3 (World, UI and Events)

	Swaps seasonal decorations in and out of the world. Decoration sets are
	Models built in Studio and stored in ServerStorage.IRONCLASH_SeasonDecor,
	one Model per DecorationSet name used in Config.World.Seasons
	(e.g. "Winter", "Halloween"). The active season's set is cloned into
	Workspace.IRONCLASH_World.SeasonDecor. Nothing happens if a set doesn't exist yet.
]]

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Seasons = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("World"):WaitForChild("Seasons")) :: any

local DecorationService = {}

local currentSet: string? = nil

local function target(): Instance?
	local world = workspace:FindFirstChild("IRONCLASH_World")
	if not world then
		return nil
	end
	local folder = world:FindFirstChild("SeasonDecor")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "SeasonDecor"
		folder.Parent = world
	end
	return folder
end

function DecorationService.Apply(seasonId: string?)
	local def = if seasonId then Seasons.Get(seasonId) else nil
	local setName = def and def.DecorationSet
	if setName == currentSet then
		return
	end
	local folder = target()
	if not folder then
		return
	end
	folder:ClearAllChildren()
	currentSet = setName
	if not setName then
		return
	end
	local library = ServerStorage:FindFirstChild("IRONCLASH_SeasonDecor")
	local source = library and library:FindFirstChild(setName)
	if source then
		source:Clone().Parent = folder
	end
end

return DecorationService
