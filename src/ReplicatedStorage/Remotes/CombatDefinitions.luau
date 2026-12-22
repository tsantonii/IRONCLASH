--!strict
--[[
	Combat remote definitions
	Owner: Person 2 (Combat). Merged into Remotes.Definitions (Person 1's file), which is the single list
	Core creates remotes from. Same format and rules as Definitions (SHARED_CONTRACTS section 4).
	Handlers: ServerScriptService.Combat.CombatRemotes, bound through Core's RemoteGuard.
	Clients send intent only; everything is decided on the server.
]]

local Inventory = require(script.Parent.Parent.Config.Inventory)
local CombatConfig = require(script.Parent.Parent.Config.CombatConfig)

local INDEX = { Type = "integer", Min = 1, Max = Inventory.MaxLoadouts }
local NAME = { Type = "string", MaxLength = 80 }
local STYLE = { Type = "enum", Values = table.clone(CombatConfig.StyleOrder) }
local RULE = { Type = "enum", Values = table.clone(CombatConfig.ChallengeRuleOrder) }
local ID = { Type = "string", MaxLength = 32 }

return {
	---------------------------------------------------------------- Combat: client -> server
	-- () -> { ok, Value = Profile }  robots per loadout, PvE and PvP progress
	Combat_GetProfile = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 5, PerSecond = 1 } },
	-- (loadoutIndex, name) -> { ok, err? }  filtered; also limited to one name per minute by RobotService
	Combat_RenameRobot = { Kind = "Function", From = "Client", Args = { INDEX, NAME }, Rate = { Capacity = 2, PerSecond = 0.2 }, Exclusive = true },
	-- (loadoutIndex, styleId) -> { ok, err? }
	Combat_SetStyle = { Kind = "Function", From = "Client", Args = { INDEX, STYLE }, Rate = { Capacity = 5, PerSecond = 1 } },
	-- (level) -> { ok, Value?, err? }
	Combat_StartPve = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = 1, Max = 100 } }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (mode "Casual") -> { ok, err? }
	Combat_JoinQueue = { Kind = "Function", From = "Client", Args = { { Type = "enum", Values = { "Casual" } } }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	Combat_LeaveQueue = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 1 } },
	-- (targetUserId, bestOf 1|3|5, private, rule: a CombatConfig.ChallengeRules id) -> { ok, Value = challengeId?, err? }
	-- Target user ids can be negative: Studio's test players are -1, -2... The server checks the player is here.
	Combat_Challenge = { Kind = "Function", From = "Client", Args = { { Type = "integer", Min = -(2 ^ 53), Max = 2 ^ 53 }, { Type = "integer", Min = 1, Max = 5 }, { Type = "boolean" }, RULE }, Rate = { Capacity = 2, PerSecond = 0.2 } },
	-- (challengeId, accept) -> { ok, err? }
	Combat_RespondChallenge = { Kind = "Function", From = "Client", Args = { ID, { Type = "boolean" } }, Rate = { Capacity = 3, PerSecond = 1 } },
	-- () -> { ok, Value = battles }
	Combat_ListBattles = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (battleId) -> { ok, err? }  the battle itself arrives through Combat_BattleStarted
	Combat_Spectate = { Kind = "Function", From = "Client", Args = { ID }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	Combat_StopSpectating = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 1 } },
	-- (kind, beat) -> { ok, Value = { Applied }, err? }  a timing circle in your own fight; the server checks when it was due
	Combat_HitCircle = { Kind = "Function", From = "Client", Args = { { Type = "enum", Values = { "Speed", "Stamina" } }, { Type = "integer", Min = 1, Max = 300 } }, Rate = { Capacity = 6, PerSecond = 2.5 } },
	-- () -> { ok, Value = battleId }  the tutorial fight: short, easy, always won; works with an unfinished robot
	Combat_StartTutorial = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 2, PerSecond = 0.2 } },
	-- () -> { ok, Value = { packet } }  every public battle in progress (spectator packets with Elapsed), for screens
	Combat_GetFeed = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (id) -> { ok, Value = body, err? }  a modelled robot body (about 80 KB) or one robot part (2 to 25 KB), fetched when
	-- first shown; a page of part pictures asks for a dozen at once
	Combat_GetBody = { Kind = "Function", From = "Client", Args = { ID }, Rate = { Capacity = 60, PerSecond = 15 } },

	-- (fast) -> { ok, Value = { BattleId, Speed, Position, Votes } }  2x: how fast your own fight plays; PvP needs both
	Combat_SetSpeed = { Kind = "Function", From = "Client", Args = { { Type = "boolean" } }, Rate = { Capacity = 5, PerSecond = 1 } },
	-- () -> { ok, Value = StyleService state }  rollable fighting styles: owned, exact odds, price
	Combat_GetStyles = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 5, PerSecond = 1 } },
	-- () -> { ok, Value = { Style, New, Refund, State } }  rolls one style for Credits
	Combat_RollStyle = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 4, PerSecond = 1 }, Exclusive = true },

	---------------------------------------------------------------- Combat: server -> client
	Combat_BattleSpeed = { Kind = "Event", From = "Server" }, -- ({ BattleId, Speed, Position, Votes }) a fight changed speed
	Combat_BattleUpdate = { Kind = "Event", From = "Server" }, -- (update) the rest of a fight changed (Shared.Combat.BattlePatch)
	Combat_FeedUpdate = { Kind = "Event", From = "Server" }, -- (update) the same, for screens, every few seconds at most
	Combat_BattleStarted = { Kind = "Event", From = "Server" }, -- (packet) the whole battle
	Combat_BattleFinished = { Kind = "Event", From = "Server" }, -- (summary) results, after playback time
	Combat_ChallengeReceived = { Kind = "Event", From = "Server" }, -- (challenge)
	Combat_ChallengeAnswered = { Kind = "Event", From = "Server" }, -- ({ ChallengeId, Accepted, Reason? })
	Combat_ProfileChanged = { Kind = "Event", From = "Server" }, -- (profile)
	Combat_FeedStarted = { Kind = "Event", From = "Server" }, -- (packet) every public battle, to everyone (TVs and billboards)
	Combat_FeedFinished = { Kind = "Event", From = "Server" }, -- (summary) when a public battle ends
}
