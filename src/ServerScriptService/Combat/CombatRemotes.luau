--!strict
-- CombatRemotes
-- Owner: Person 2 (Combat). Server-only.
--
-- Combat's remotes in Core's declaration format (SHARED_CONTRACTS v0.3 section 4). Core only creates
-- remotes listed in ReplicatedStorage.Remotes.Definitions, so these entries must be added there by PR
-- (they are copied verbatim). Handlers are bound through Core's RemoteGuard, which checks argument
-- types, sizes and rate before the handler runs. Handlers still check ownership; clients send intent only.

local CombatRemotes = {}

local INDEX = { Type = "integer", Min = 1, Max = 8 }
local NAME = { Type = "string", MaxLength = 80 }
local STYLE = { Type = "enum", Values = { "Aggressor", "Heavyweight", "Technical", "Defensive", "Berserker" } }
local ABILITY = { Type = "enum", Optional = true, Values = { "Overdrive", "TitanPunch", "EmpBurst", "ReinforcedGuard", "AdrenalineSurge", "Counterstrike", "InfernoDrive", "CriticalProtocol" } }
local ID = { Type = "string", MaxLength = 32 }

CombatRemotes.Definitions = {
	-- () -> { ok, Profile }  robots per loadout, PvE and PvP progress
	Combat_GetProfile = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 5, PerSecond = 1 } },
	-- (loadoutIndex, name) -> { ok, err? }  filtered; also limited to one name per minute by RobotService
	Combat_RenameRobot = { Kind = "Function", From = "Client", Args = { INDEX, NAME }, Rate = { Capacity = 2, PerSecond = 0.2 }, Exclusive = true },
	-- (loadoutIndex, styleId) -> { ok, err? }
	Combat_SetStyle = { Kind = "Function", From = "Client", Args = { INDEX, STYLE }, Rate = { Capacity = 5, PerSecond = 1 } },
	-- (loadoutIndex, abilityId?, abilityId?) -> { ok, err? }
	Combat_SetAbilities = { Kind = "Function", From = "Client", Args = { INDEX, ABILITY, ABILITY }, Rate = { Capacity = 5, PerSecond = 1 } },
	-- (level) -> { ok, BattleId?, err? }
	Combat_StartPve = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = 1, Max = 100 } }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (mode "Casual" | "Ranked") -> { ok, err? }
	Combat_JoinQueue = { Kind = "Function", From = "Client", Args = { { Type = "enum", Values = { "Casual", "Ranked" } } }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	Combat_LeaveQueue = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 1 } },
	-- (targetUserId, bestOf 1|3, private) -> { ok, ChallengeId?, err? }
	Combat_Challenge = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = 1, Max = 2 ^ 53 }, { Type = "integer", Min = 1, Max = 3 }, { Type = "boolean" } }, Rate = { Capacity = 2, PerSecond = 0.2 } },
	-- (challengeId, accept) -> { ok, BattleId?, err? }
	Combat_RespondChallenge = { Kind = "Function", From = "Client", Args = { ID, { Type = "boolean" } }, Rate = { Capacity = 3, PerSecond = 1 } },
	-- () -> { ok, Battles }
	Combat_ListBattles = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (battleId) -> { ok, err? }  the battle itself arrives through Combat_BattleStarted
	Combat_Spectate = { Kind = "Function", From = "Client", Args = { ID }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	Combat_StopSpectating = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 1 } },

	-- Server -> client
	Combat_BattleStarted = { Kind = "Event", From = "Server" }, -- (packet) whole battle, once
	Combat_BattleFinished = { Kind = "Event", From = "Server" }, -- (summary) results after playback
	Combat_ChallengeReceived = { Kind = "Event", From = "Server" }, -- (challenge)
	Combat_ChallengeAnswered = { Kind = "Event", From = "Server" }, -- ({ ChallengeId, Accepted, Reason? })
	Combat_ProfileChanged = { Kind = "Event", From = "Server" }, -- (profile)
}

local function reply(value: any, err: string?): any
	if value == nil then
		return { ok = false, err = err or "failed" }
	end
	return { ok = true, Value = value }
end

-- Binds every client -> server handler. bind = RemoteGuard.Bind; services = { Robots, Battles, Players }.
function CombatRemotes.BindAll(bind: (string, any) -> (), services: any)
	local robots, battles, Players = services.Robots, services.Battles, services.Players
	local function pushProfile(player: Player)
		local profile = robots:GetProfile(player)
		if profile and services.Send then
			services.Send(player, "Combat_ProfileChanged", profile)
		end
	end

	bind("Combat_GetProfile", function(player)
		return reply(robots:GetProfile(player), "NotLoaded")
	end)
	bind("Combat_RenameRobot", function(player, index, name)
		local ok, err = robots:Rename(player, index, name)
		if ok then pushProfile(player) end
		return reply(ok, err)
	end)
	bind("Combat_SetStyle", function(player, index, style)
		local ok, err = robots:SetStyle(player, index, style)
		if ok then pushProfile(player) end
		return reply(ok, err)
	end)
	bind("Combat_SetAbilities", function(player, index, a1, a2)
		local list = {}
		if a1 then table.insert(list, a1) end
		if a2 then table.insert(list, a2) end
		local ok, err = robots:SetAbilities(player, index, list)
		if ok then pushProfile(player) end
		return reply(ok, err)
	end)
	bind("Combat_StartPve", function(player, level)
		local battle, err = battles:StartPve(player, level)
		return reply(battle and battle.Id, err)
	end)
	bind("Combat_JoinQueue", function(player, mode)
		return reply(battles:JoinQueue(player, mode))
	end)
	bind("Combat_LeaveQueue", function(player)
		return reply(battles:LeaveQueue(player))
	end)
	bind("Combat_Challenge", function(player, targetUserId, bestOf, private)
		local target = Players:GetPlayerByUserId(targetUserId)
		return reply(battles:Challenge(player, target, bestOf, private))
	end)
	bind("Combat_RespondChallenge", function(player, challengeId, accept)
		return reply(battles:RespondChallenge(player, challengeId, accept))
	end)
	bind("Combat_ListBattles", function(_player)
		return reply(battles:ListLive())
	end)
	bind("Combat_Spectate", function(player, battleId)
		return reply(battles:Spectate(player, battleId))
	end)
	bind("Combat_StopSpectating", function(player)
		battles:StopSpectating(player)
		return reply(true)
	end)
end

return CombatRemotes
