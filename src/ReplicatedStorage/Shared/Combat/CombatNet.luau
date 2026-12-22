--!strict
-- CombatNet
-- Owner: Person 2 (Combat). Client-side API for combat, for menus and UI (Person 3) to call.
-- Every call goes to a validated server remote; the server decides everything.
-- Function calls return (value, nil) on success or (nil, errorCode).
--
--   CombatNet.GetProfile()                      robots, PvE progress, PvP record
--   CombatNet.RenameRobot(index, name)          CombatNet.SetStyle(index, style)
--   CombatNet.StartPve(level)
--   CombatNet.JoinQueue("Casual")               CombatNet.LeaveQueue()
--   CombatNet.Challenge(userId, bestOf, private, rule)  CombatNet.RespondChallenge(challengeId, accept)
--   CombatNet.HitCircle(kind, beat)             a timing circle in your own fight (CombatConfig.Circles)
--   CombatNet.ListBattles()                     CombatNet.Spectate(battleId) / StopSpectating()
--   CombatNet.SetSpeed(fast)                    CombatNet.GetStyles() / RollStyle()
--   CombatNet.On(eventName, callback)           server events: Combat_BattleSpeed, Combat_BattleUpdate, Combat_BattleStarted, Combat_BattleFinished,
--                                               Combat_ChallengeReceived, Combat_ChallengeAnswered, Combat_ProfileChanged

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FOLDER = "IRONCLASH_Remotes"

local CombatNet = {}
CombatNet.QueueLeft = Instance.new("BindableEvent") -- fired when this client leaves the PvP queue

-- Waits for a child without the "infinite yield" warning; nil after `timeout` seconds.
local function waitFor(parent: Instance, name: string, timeout: number): Instance?
	return parent:FindFirstChild(name) or parent:WaitForChild(name, timeout)
end

-- Finds a remote by name in Person 1's remotes folder (Net.client does the same, and errors for names
-- not yet in Remotes.Definitions, so it isn't used here). Remotes appear once Core binds them.
local function remote(name: string, timeout: number?): Instance?
	local folder = waitFor(ReplicatedStorage, FOLDER, timeout or 30)
	return folder and waitFor(folder, name, timeout or 30)
end

local function invoke(name: string, ...: any): (any, string?)
	local r = remote(name)
	if r == nil or not r:IsA("RemoteFunction") then
		return nil, "unavailable"
	end
	local ok, reply = pcall((r :: RemoteFunction).InvokeServer, r :: RemoteFunction, ...)
	if not ok or type(reply) ~= "table" then
		return nil, "server_error"
	end
	if reply.ok then
		return reply.Value, nil
	end
	return nil, reply.err or "failed"
end

function CombatNet.GetProfile() return invoke("Combat_GetProfile") end
function CombatNet.RenameRobot(index: number, name: string) return invoke("Combat_RenameRobot", index, name) end
function CombatNet.SetStyle(index: number, style: string) return invoke("Combat_SetStyle", index, style) end
function CombatNet.StartPve(level: number) return invoke("Combat_StartPve", level) end
function CombatNet.JoinQueue(mode: string) return invoke("Combat_JoinQueue", mode) end
function CombatNet.LeaveQueue()
	CombatNet.QueueLeft:Fire()
	return invoke("Combat_LeaveQueue")
end
function CombatNet.Challenge(userId: number, bestOf: number, private: boolean, rule: string?) return invoke("Combat_Challenge", userId, bestOf, private, rule or "Classic") end
function CombatNet.HitCircle(kind: string, beat: number) return invoke("Combat_HitCircle", kind, beat) end
function CombatNet.RespondChallenge(id: string, accept: boolean) return invoke("Combat_RespondChallenge", id, accept) end
function CombatNet.ListBattles() return invoke("Combat_ListBattles") end
function CombatNet.Spectate(battleId: string) return invoke("Combat_Spectate", battleId) end
function CombatNet.StopSpectating() return invoke("Combat_StopSpectating") end
function CombatNet.StartTutorial() return invoke("Combat_StartTutorial") end
function CombatNet.GetFeed() return invoke("Combat_GetFeed") end
function CombatNet.GetBody(id: string) return invoke("Combat_GetBody", id) end
function CombatNet.SetSpeed(fast: boolean) return invoke("Combat_SetSpeed", fast) end
function CombatNet.GetStyles() return invoke("Combat_GetStyles") end
function CombatNet.RollStyle() return invoke("Combat_RollStyle") end

-- Connects to a server -> client combat event, waiting as long as needed for it to exist (yields).
-- Returns the connection, or nil if it exists but isn't an event.
function CombatNet.On(name: string, callback: (...any) -> ()): RBXScriptConnection?
	local r = remote(name, math.huge)
	if r and r:IsA("RemoteEvent") then
		return (r :: RemoteEvent).OnClientEvent:Connect(callback)
	end
	return nil
end

return CombatNet
