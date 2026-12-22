--!strict
-- CombatRemotes
-- Owner: Person 2 (Combat). Server-only.
--
-- Combat's remotes in Core's declaration format (SHARED_CONTRACTS v0.3 section 4). Core only creates
-- remotes listed in ReplicatedStorage.Remotes.Definitions, which merges Remotes.CombatDefinitions. Handlers are bound through Core's RemoteGuard, which checks argument
-- types, sizes and rate before the handler runs. Handlers still check ownership; clients send intent only.

local CombatRemotes = {}
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- The declarations live next to Core's (Remotes.CombatDefinitions, merged into Remotes.Definitions).
CombatRemotes.Definitions = require(ReplicatedStorage.Remotes.CombatDefinitions)

local function reply(value: any, err: string?): any
	if value == nil then
		return { ok = false, err = err or "failed" }
	end
	return { ok = true, Value = value }
end

-- Binds every client -> server handler. bind = RemoteGuard.Bind; services = { Robots, Battles, Players, Send?, Leaderboard? }.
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
	bind("Combat_StartTutorial", function(player)
		local battle, err = battles:StartTutorial(player)
		return reply(battle and battle.Id, err)
	end)
	bind("Combat_SetSpeed", function(player, fast)
		return reply(battles:SetSpeed(player, fast))
	end)
	bind("Combat_GetStyles", function(player)
		if services.Styles == nil then
			return reply(nil, "Unavailable")
		end
		return reply(services.Styles:GetState(player), "NotLoaded")
	end)
	bind("Combat_RollStyle", function(player)
		if services.Styles == nil then
			return reply(nil, "Unavailable")
		end
		local result, err = services.Styles:Roll(player)
		if result then pushProfile(player) end
		return reply(result, err)
	end)
	bind("Combat_GetFeed", function(_player)
		return reply(battles:GetFeed())
	end)
	bind("Combat_GetLeaderboard", function(_player)
		if services.Leaderboard == nil then
			return reply(nil, "Unavailable")
		end
		return reply(services.Leaderboard:Get())
	end)
end

return CombatRemotes
