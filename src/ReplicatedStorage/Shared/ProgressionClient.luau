--!strict
--[[
	ProgressionClient
	Owner: Person 4 (Economy and Progression). CLIENT-ONLY. For Person 3's screens.

	Every call yields and returns { ok = true, Value } or { ok = false, err }. err is also "network", "rate_limited",
	"busy" (the last request is still running) or "bad_request". Never work out a price or result on the client:
	show what these return. What each Value holds is in documentation/ECONOMY.md, section 10.

	  GetOverview()                        goals, milestones, titles, machines, production line, active bonuses
	  EquipTitle(id?)
	  GetUpgrades() / BuyUpgrade(id, level)        level = the Level shown on the card; "stale" = refresh the shop
	  SetProduction(poolId?)
	  GetSeason() / BuySeasonItem(id)
	  GetMissions() / ClaimMission("Daily" | "Weekly" | "Event", id)
	  GetAchievements() / ClaimAchievement(id)                the Achievement Book
	  GetCosmetics() / EquipCosmetic(id) / SetEmoteSlot(slot, id?) / OpenCosmeticCrate(crateId)
	  Emote(id) / StopEmote()              everybody sees the dance (player attribute "Emote")
	  GetLeaderboard(boardId)              "Weekly", "Season", "Wins", "Championships", "Collection", "RareFinds", "WinStreak",
	                                       "NetWorth", "Power", "Victories", "PlayTime", "Global". No UpdatedAt = not read yet, ask again
	  GetPlayerStats(userId) / FindPlayer(username)      a public stats card, online or not (PlayerStatsService)
	  GetTournaments() / JoinTournament() / LeaveTournament()
	  GetStore() / BuyStoreItem("Pass" | "Product", key)      Robux prices: GetPrice(kind, id)
	  TradeInvite(userId) / TradeRespond(fromUserId, accept) / TradeSetItem(uid, offered) / TradeConfirm(revision) / TradeCancel()
	  MarketBrowse(rarity?, slot?) / MarketMine() / MarketList(uid, price) / MarketCancel(id) / MarketBuy(id, price)
	                                       prices in Cores; price for MarketBuy = the price shown ("stale" if it changed)

	Events (each returns a connection):
	  OnNotice(fn(notice))        notice.Type = "Milestone" | "Quest" | "BattleReward" | "Produced" | "ProductionStopped" |
	                              "WeeklyPrize" | "TournamentPrize" | "TournamentDropped" | "Purchase" | "PassesChanged" |
	                              "TradeInvite" | "TradeClosed" | "Missions" ({ Ready } = rewards waiting) |
	                              "Achievement" ({ Id, DisplayName, Difficulty }) | "Achievements" ({ Ready }) |
	                              "MarketSold" ({ Part, Price, Got, Buyer }) | "MarketReturned" ({ Part })
	                              A "BattleReward" from a boss can carry Drop (the part) or DropFull
	  OnTournament(fn({ View, Event? }))
	  OnTrade(fn(view?))
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Remotes.Net)

local ProgressionClient = {}

local function invoke(name: string, ...: any): any
	local args = table.pack(...)
	local ok, reply = pcall(function()
		return (Net.client(name) :: any):InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok or type(reply) ~= "table" then
		return { ok = false, err = "network" }
	end
	return reply
end

local function listen(name: string, fn: (any) -> ()): RBXScriptConnection
	return (Net.client(name) :: any).OnClientEvent:Connect(fn)
end

function ProgressionClient.GetOverview()
	return invoke("Progression_GetOverview")
end
function ProgressionClient.EquipTitle(id: string?)
	return invoke("Progression_EquipTitle", id)
end
function ProgressionClient.GetAchievements()
	return invoke("Progression_GetAchievements")
end
function ProgressionClient.ClaimAchievement(id: string)
	return invoke("Progression_ClaimAchievement", id)
end
function ProgressionClient.GetCosmetics()
	return invoke("Progression_GetCosmetics")
end
function ProgressionClient.EquipCosmetic(id: string)
	return invoke("Progression_EquipCosmetic", id)
end
function ProgressionClient.SetEmoteSlot(slot: number, id: string?)
	return invoke("Progression_SetEmoteSlot", slot, id)
end
function ProgressionClient.OpenCosmeticCrate(crateId: string)
	return invoke("Progression_OpenCosmeticCrate", crateId)
end
function ProgressionClient.Emote(id: string)
	return invoke("Progression_Emote", id)
end
function ProgressionClient.StopEmote()
	return invoke("Progression_StopEmote")
end
function ProgressionClient.GetUpgrades()
	return invoke("Progression_GetUpgrades")
end
function ProgressionClient.BuyUpgrade(id: string, level: number)
	return invoke("Progression_BuyUpgrade", id, level)
end
function ProgressionClient.SetProduction(poolId: string?)
	return invoke("Progression_SetProduction", poolId)
end
function ProgressionClient.GetSeason()
	return invoke("Progression_GetSeason")
end
function ProgressionClient.BuySeasonItem(id: string)
	return invoke("Progression_BuySeasonItem", id)
end
function ProgressionClient.GetMissions()
	return invoke("Progression_GetMissions")
end
function ProgressionClient.ClaimMission(groupId: string, missionId: string)
	return invoke("Progression_ClaimMission", groupId, missionId)
end
function ProgressionClient.GetLeaderboard(boardId: string)
	return invoke("Progression_GetLeaderboard", boardId)
end
function ProgressionClient.GetPlayerStats(userId: number)
	return invoke("Progression_GetPlayerStats", userId)
end
function ProgressionClient.FindPlayer(name: string)
	return invoke("Progression_FindPlayer", name)
end
function ProgressionClient.GetTournaments()
	return invoke("Progression_GetTournaments")
end
function ProgressionClient.JoinTournament()
	return invoke("Progression_JoinTournament")
end
function ProgressionClient.LeaveTournament()
	return invoke("Progression_LeaveTournament")
end
function ProgressionClient.GetStore()
	return invoke("Progression_GetStore")
end
function ProgressionClient.BuyStoreItem(kind: string, key: string)
	return invoke("Progression_BuyStoreItem", kind, key)
end
function ProgressionClient.TradeInvite(userId: number)
	return invoke("Progression_TradeInvite", userId)
end
function ProgressionClient.TradeRespond(fromUserId: number, accept: boolean)
	return invoke("Progression_TradeRespond", fromUserId, accept)
end
function ProgressionClient.TradeSetItem(uid: string, offered: boolean)
	return invoke("Progression_TradeSetItem", uid, offered)
end
function ProgressionClient.TradeConfirm(revision: number)
	return invoke("Progression_TradeConfirm", revision)
end
function ProgressionClient.TradeCancel()
	return invoke("Progression_TradeCancel")
end

function ProgressionClient.MarketBrowse(rarity: string?, slot: string?)
	return invoke("Progression_MarketBrowse", rarity, slot)
end
function ProgressionClient.MarketMine()
	return invoke("Progression_MarketMine")
end
function ProgressionClient.MarketList(uid: string, price: number)
	return invoke("Progression_MarketList", uid, price)
end
function ProgressionClient.MarketCancel(id: string)
	return invoke("Progression_MarketCancel", id)
end
function ProgressionClient.MarketBuy(id: string, price: number)
	return invoke("Progression_MarketBuy", id, price)
end

-- The live Robux price of a store item, or nil if Roblox doesn't answer. Yields.
function ProgressionClient.GetPrice(kind: string, id: number): number?
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(id, if kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
	end)
	return if ok and type(info) == "table" then info.PriceInRobux else nil
end

function ProgressionClient.OnNotice(fn: (any) -> ())
	return listen("Progression_Notice", fn)
end
function ProgressionClient.OnTournament(fn: (any) -> ())
	return listen("Progression_TournamentUpdate", fn)
end
function ProgressionClient.OnTrade(fn: (any) -> ())
	return listen("Progression_TradeUpdate", fn)
end

return ProgressionClient
