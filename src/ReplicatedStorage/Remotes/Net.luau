--!strict
--[[
	Net
	Owner: Person 1 (Core)

	Finds the remote instances declared in Definitions.
	  Server: Net.server(name)  creates the instance on first use (only the server creates remotes)
	  Client: Net.client(name)  waits for it

	Instances live in ReplicatedStorage.IRONCLASH_Remotes (created at runtime, not by Rojo).
	Handlers must be bound through Core's RemoteGuard on the server, never directly.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Definitions = require(script.Parent.Definitions)

local Net = {}

Net.FOLDER_NAME = "IRONCLASH_Remotes"
Net.Definitions = Definitions

local function definition(name: string): any
	local def = (Definitions :: any)[name]
	if def == nil then
		error(`Net: remote "{name}" is not declared in Remotes.Definitions`, 3)
	end
	return def
end

function Net.server(name: string): Instance
	assert(RunService:IsServer(), "Net.server is server-only")
	local def = definition(name)
	local folder = ReplicatedStorage:FindFirstChild(Net.FOLDER_NAME)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = Net.FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	local existing = (folder :: Instance):FindFirstChild(name)
	if existing then
		return existing
	end
	local remote = Instance.new(if def.Kind == "Function" then "RemoteFunction" else "RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

function Net.client(name: string, timeout: number?): Instance
	definition(name)
	local folder = ReplicatedStorage:WaitForChild(Net.FOLDER_NAME, timeout or 30)
	assert(folder, "Net: remotes folder not found")
	local remote = (folder :: Instance):WaitForChild(name, timeout or 30)
	assert(remote, `Net: remote {name} not found`)
	return remote :: Instance
end

return Net
