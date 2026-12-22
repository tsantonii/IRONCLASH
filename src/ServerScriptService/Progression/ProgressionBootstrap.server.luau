--!strict
-- ProgressionBootstrap
-- Owner: Person 4 (Economy and Progression). First version written by Person 1 for Person 4.
--
-- Starts Person 4's server systems on top of Core:
--   1. daily rewards at the giant tree (DailyRewardService, Config.DailyRewards)
--   2. the economy: upgrades, machine unlocks, battle rewards, milestones, seasons, leaderboards, tournaments,
--      trading and the Robux store (ProgressionRoot)
-- Remotes are declared in Remotes.ProgressionDefinitions and bound through Core's RemoteGuard, which checks
-- argument types and rate limits first. This file only connects real services; the rules are in the modules.

local AnalyticsService = game:GetService("AnalyticsService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local Core = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(Core:WaitForChild("PlayerDataService")) :: any
local CurrencyService = require(Core:WaitForChild("CurrencyService")) :: any
local InventoryService = require(Core:WaitForChild("InventoryService")) :: any
local LoadoutService = require(Core:WaitForChild("LoadoutService")) :: any
local BoostService = require(Core:WaitForChild("BoostService")) :: any
local ModifierService = require(Core:WaitForChild("ModifierService")) :: any
local MachineService = require(Core:WaitForChild("MachineService")) :: any
local SeasonState = require(Core:WaitForChild("SeasonState")) :: any
local ClickService = require(Core:WaitForChild("ClickService")) :: any
local PaidRandomPolicy = require(Core:WaitForChild("PaidRandomPolicy")) :: any
local RemoteGuard = require(Core:WaitForChild("RemoteGuard")) :: any

local DailyRewardService = require(script.Parent.DailyRewardService)
local DailyRewardsConfig = require(ReplicatedStorage.Config.DailyRewards)
local FriendLuckConfig = require(ReplicatedStorage.Config.FriendLuck)
local EconomyLog = require(script.Parent.EconomyLog)
local Hub = require(script.Parent.HubActivity)
local EconomyValidator = require(script.Parent.EconomyValidator)
local ProgressionRoot = require(script.Parent.ProgressionRoot)
local SeasonClock = require(script.Parent.SeasonClock)
local TournamentCombat = require(script.Parent.TournamentCombat)
local shared = require(script.Parent.ProgressionServices) :: any

-- Person 3's seasons, worked out from their dates (UTC) with their pure Scheduler module when it's present.
local function makeSeasonClock(): (number) -> any?
	local services = ServerScriptService:FindFirstChild("Services")
	local world = services and services:FindFirstChild("WorldEventService")
	local schedulerModule = world and world:FindFirstChild("Scheduler")
	local worldConfig = ReplicatedStorage.Config:FindFirstChild("World")
	local seasonsModule = worldConfig and worldConfig:FindFirstChild("Seasons")
	if not (schedulerModule and seasonsModule) then
		return SeasonClock.new(nil, nil)
	end
	return SeasonClock.new(require(schedulerModule) :: any, require(seasonsModule) :: any)
end
local season = makeSeasonClock()
SeasonState.SetProvider(season) -- seasonal machines, tags and variants

local function reply(value: any, err: string?): any
	if value == nil or value == false then
		return { ok = false, err = err or "failed" }
	end
	return { ok = true, Value = value }
end

---------------------------------------------------------------- Daily rewards

local dailyProblems = DailyRewardService.validate(DailyRewardsConfig)
if #dailyProblems > 0 then
	error("[Progression] Config.DailyRewards is invalid, progression NOT started:\n  " .. table.concat(dailyProblems, "\n  "))
end

local daily = DailyRewardService.new({
	config = DailyRewardsConfig,
	now = os.time,
	rng = Random.new(),
	rewardSetId = function(now)
		local current = season(now)
		return current and current.Def.LoginRewardsId
	end,
	isLoaded = function(player)
		return PlayerDataService.IsLoaded(player)
	end,
	getArea = function(player)
		return PlayerDataService.GetArea(player, DailyRewardService.AREA)
	end,
	update = function(player, fn)
		PlayerDataService.Update(player, DailyRewardService.AREA, fn)
	end,
	addCurrency = function(player, currency, amount, reason)
		return CurrencyService.Add(player, currency, amount, reason)
	end,
	grantPart = function(player, definitionId, rarity, source, opts)
		return InventoryService.GrantSpecific(player, definitionId, rarity, source, opts)
	end,
	log = function(message)
		warn(message)
	end,
})

RemoteGuard.Bind("Progression_GetDailyReward", function(player)
	return reply(daily:GetState(player), "not_loaded")
end)
RemoteGuard.Bind("Progression_ClaimDailyReward", function(player)
	return reply(daily:Claim(player))
end)
RemoteGuard.Bind("Progression_ClaimMonthReward", function(player, goal)
	return reply(daily:ClaimMonth(player, goal))
end)
shared.DailyRewards = daily

---------------------------------------------------------------- The economy

local configs = ProgressionRoot.configs()
local problems = EconomyValidator.check(configs)
if #problems > 0 then
	error("[Progression] The economy config is invalid, the economy is NOT started:\n  " .. table.concat(problems, "\n  "))
end

-- Everything the economy uses from Core, in one place (see ProgressionRoot).
local core = {
	rng = Random.new(),
	now = os.time,
	log = function(message: string)
		warn(message)
	end,
	isLoaded = PlayerDataService.IsLoaded,
	area = PlayerDataService.GetArea,
	update = PlayerDataService.Update,
	get = CurrencyService.Get,
	add = CurrencyService.Add,
	spend = CurrencyService.Spend,
	canAfford = CurrencyService.CanAfford,
	purchase = CurrencyService.Purchase,
	components = InventoryService.GetComponents,
	component = InventoryService.GetComponent,
	count = InventoryService.Count,
	capacity = InventoryService.Capacity,
	isEquipped = LoadoutService.IsEquipped,
	grantPart = InventoryService.GrantSpecific,
	transfer = InventoryService.TransferComponent,
	-- The market needs both (contracts 15.8); without them it stays closed.
	takeOut = if type(InventoryService.TakeOut) == "function" then InventoryService.TakeOut else nil,
	putBack = if type(InventoryService.PutBack) == "function" then InventoryService.PutBack else nil,
	boosts = BoostService.GetActive,
	addBoost = BoostService.AddTimed,
	luck = ModifierService.GetLuck,
	clickState = ClickService.GetState,
	openMachine = MachineService.OpenMachine,
	isRestricted = PaidRandomPolicy.IsRestricted,
	isPaidTradingAllowed = PaidRandomPolicy.IsPaidTradingAllowed,
}

-- Shared boards. Studio uses its own stores, so tests never reach live boards.
local function boardStore(name: string): any?
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(if RunService:IsStudio() then "Studio_" .. name else name)
	end)
	if not ok then
		return nil
	end
	return {
		Raise = function(userId: number, value: number)
			store:UpdateAsync(tostring(userId), function(old: any)
				return if type(old) == "number" and old >= value then nil else value
			end)
		end,
		Top = function(count: number): { any }
			local list = {}
			for _, item in store:GetSortedAsync(false, count):GetCurrentPage() do
				local userId = tonumber(item.key)
				if userId then
					table.insert(list, { UserId = userId, Value = item.value })
				end
			end
			return list
		end,
	}
end

-- In Studio without API access every call would fail: turn shared boards off once instead of warning forever.
local boardsAvailable = true
if RunService:IsStudio() then
	local probe = boardStore("Probe")
	boardsAvailable = probe ~= nil and (pcall(probe.Top, 1))
	if not boardsAvailable then
		warn("[Progression] DataStores unavailable in Studio: leaderboards stay empty and weekly prizes wait.")
	end
end

-- The player market's shared records (one per listing) and the browse list every server reads.
-- Studio uses its own stores, so tests never touch the live market.
local function marketStore(): any?
	local prefix = if RunService:IsStudio() then "Studio_" else ""
	local ok, records, index = pcall(function()
		return DataStoreService:GetDataStore(prefix .. "Market_v1"), MemoryStoreService:GetSortedMap(prefix .. "MarketIndex_v1")
	end)
	if not ok then
		return nil
	end
	local fresh = Instance.new("DataStoreGetOptions")
	fresh.UseCache = false
	return {
		get = function(id: string): any?
			return (records:GetAsync(id, fresh))
		end,
		update = function(id: string, fn: (any) -> any): any?
			local stored
			records:UpdateAsync(id, function(old: any)
				local new = fn(old)
				stored = if new == nil then old else new
				return new
			end)
			return stored
		end,
		indexSet = function(id: string, entry: any, price: number, seconds: number)
			index:SetAsync(id, entry, math.clamp(seconds, 60, 3888000), price)
		end,
		indexRemove = function(id: string)
			index:RemoveAsync(id)
		end,
		indexRange = function(count: number): { any }
			local list = {}
			for _, item in index:GetRangeAsync(Enum.SortDirection.Ascending, math.clamp(count, 1, 200)) do
				table.insert(list, item.value)
			end
			return list
		end,
	}
end

local function getNames(userIds: { number }): { [number]: string }
	local names = {}
	for _, info in UserService:GetUserInfosByUserIdsAsync(userIds) :: any do
		names[info.Id] = info.DisplayName
	end
	return names
end

-- Filled in by CombatBootstrap when combat has started.
local combatFolder = ServerScriptService:WaitForChild("Combat", 10)
local combatServices = if combatFolder then require(combatFolder:WaitForChild("CombatServices")) :: any else {}

-- Public stats cards of players who aren't here (PlayerStatsService). A store of its own: never real player data.
local statsStore: any = nil
if boardsAvailable then
	local name = configs.PlayerStats.Store
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(if RunService:IsStudio() then "Studio_" .. name else name)
	end)
	if ok then
		statsStore = {
			Get = function(userId: number)
				return (store:GetAsync(tostring(userId)))
			end,
			Set = function(userId: number, card: any)
				store:SetAsync(tostring(userId), card, { userId })
			end,
		}
	end
end

-- Proposed to Person 1 in SHARED_CONTRACTS 15.5; used as soon as Core has them.
local saveNow = PlayerDataService.SaveNow
local saveTogether = PlayerDataService.SaveTogether

local economy = ProgressionRoot.build({
	core = core,
	configs = configs,
	clock = os.clock,
	season = season,
	send = function(player, name, payload)
		RemoteGuard.Fire(player, name, payload)
	end,
	broadcast = function(name, payload)
		RemoteGuard.FireAll(name, payload)
	end,
	setTitle = function(player, text, rarity)
		player:SetAttribute("TitleRarity", rarity)
		player:SetAttribute("Title", text)
	end,
	canEmote = Hub.CanEmote,
	showEmote = Hub.ShowEmote,
	dancersNear = Hub.DancersNear,
	weather = function()
		local world = ReplicatedStorage:FindFirstChild("WorldState")
		local id = world and world:GetAttribute("WeatherId")
		return if type(id) == "string" and id ~= "" then id else nil
	end,
	getPlayer = function(userId)
		return Players:GetPlayerByUserId(userId)
	end,
	boardStore = function(name)
		return if boardsAvailable then boardStore(name) else nil
	end,
	getNames = getNames,
	rankedBoard = function()
		return combatServices.Leaderboard and combatServices.Leaderboard:Get()
	end,
	combat = TournamentCombat.new(function()
		return combatServices
	end),
	market = {
		OwnsPass = function(userId: number, passId: number): boolean
			return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
		end,
		PromptPass = function(player: Player, passId: number)
			MarketplaceService:PromptGamePassPurchase(player, passId)
		end,
		PromptProduct = function(player: Player, productId: number)
			MarketplaceService:PromptProductPurchase(player, productId)
		end,
	},
	saveNow = if type(saveNow) == "function" then saveNow else nil,
	commitTogether = if type(saveTogether) == "function" then saveTogether else nil,
	marketStore = if boardsAvailable then marketStore() else nil,
	newId = function()
		return HttpService:GenerateGUID(false)
	end,
	statsStore = statsStore,
	userIdOf = function(name)
		return Players:GetUserIdFromNameAsync(name)
	end,
	players = function()
		return Players:GetPlayers()
	end,
	division = function(rating)
		local module = combatFolder and combatFolder:FindFirstChild("Rating")
		return if module then (require(module) :: any).Division(rating) else nil
	end,
	-- FriendsHere is set by Services/FriendLuck on the server, so a client can't change what counts here.
	friendBonus = function(player)
		local here = player:GetAttribute("FriendsHere")
		return if type(here) == "number" then math.min(here, FriendLuckConfig.MaxFriends) * FriendLuckConfig.CurrencyPerFriend else 0
	end,
})

local log = EconomyLog.new(function(player, isSource, currency, amount, balance, transactionType, sku)
	if not RunService:IsStudio() then
		AnalyticsService:LogEconomyEvent(
			player,
			if isSource then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			currency, amount, balance, transactionType, sku
		)
	end
end, core.log)

-- Rules and bonuses Core asks for.
MachineService.SetUnlockCheck(function(player, poolId)
	return economy.Machines:IsUnlocked(player, poolId)
end)
ModifierService.RegisterSource("Progression", function(player, kind)
	return economy:Modifier(player, kind)
end)

-- Events.
PlayerDataService.OnChanged(function(player, area)
	economy:DataChanged(player, area)
end)
CurrencyService.OnChanged(function(player, currency, delta, balance, reason)
	log:Record(player, currency, delta, balance, reason)
	economy:CurrencyChanged(player, currency, delta, balance, reason)
end)
InventoryService.OnChanged(function(player, change)
	economy:InventoryChanged(player, change)
end)
task.spawn(function()
	for _ = 1, 120 do
		if combatServices.Battles then
			combatServices.Battles:SetOnFinished(function(player, outcome)
				economy:BattleFinished(player, outcome)
			end)
			combatServices.Battles:SetGetLook(function(player)
				return economy.Cosmetics:Look(player)
			end)
			combatServices.Battles:SetOnWatched(function(player)
				economy.Achievements:Watched(player)
			end)
			return
		end
		task.wait(0.5)
	end
	warn("[Progression] Combat never started: no battle rewards or tournaments.")
end)

local function playerLoaded(player: Player)
	economy:PlayerLoaded(player)
	economy.Store:RefreshPasses(player)
	economy.Boards:Settle(player)
end
PlayerDataService.OnLoaded(playerLoaded)
for _, player in Players:GetPlayers() do
	if PlayerDataService.IsLoaded(player) then
		task.spawn(playerLoaded, player)
	end
end

local closing = false
PlayerDataService.OnReleasing(function(player)
	economy:PlayerReleasing(player)
	task.wait() -- on shutdown Core's handler can run just before ours below; one frame settles which it is
	if closing then
		economy.Tournaments:RefundUnfinished(player)
	end
	log:Flush(player)
	economy.Stats:Save(player)
end)
Players.PlayerRemoving:Connect(function(player)
	-- Late on purpose: their last battle result and final save arrive after this event.
	task.delay(30, function()
		economy:Forget(player)
	end)
end)
game:BindToClose(function()
	closing = true
	economy.Boards:Flush(true)
end)

-- Robux purchases. ProcessReceipt can have only one handler in the whole game, and this is it.
for _, product in configs.Store.Products do
	if product.Id > 0 then
		MarketplaceService.ProcessReceipt = function(info)
			return if economy.Store:OnReceipt(info)
				then Enum.ProductPurchaseDecision.PurchaseGranted
				else Enum.ProductPurchaseDecision.NotProcessedYet
		end
		break
	end
end
-- A closed purchase window is only a reason to ask Roblox again, never proof of a purchase.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player)
	economy.Store:RefreshPasses(player)
end)

---------------------------------------------------------------- Loops

local function every(seconds: number, name: string, fn: () -> ())
	task.spawn(function()
		while not closing do
			task.wait(seconds)
			local ok, err = pcall(fn)
			if not ok then
				warn(`[Progression] {name} failed: {tostring(err)}`)
			end
		end
	end)
end

every(1, "tick", function()
	economy:Tick()
end)
every(1, "hub activity", function()
	Hub.Step(function(player, what)
		economy.Achievements:Activity(player, what)
	end)
end)
every(configs.Leaderboards.FlushSeconds, "leaderboard save", function()
	economy.Boards:Flush()
end)
every(configs.Leaderboards.RefreshSeconds, "leaderboard refresh", function()
	economy.Boards:RefreshNext()
end)
every(60, "weekly prizes and analytics", function()
	log:Flush()
	for _, player in Players:GetPlayers() do
		economy.Boards:Settle(player)
	end
end)
every(60, "play time", function()
	for _, player in Players:GetPlayers() do
		economy.Stats:Minute(player)
	end
end)
every(configs.PlayerStats.SaveSeconds, "public stats", function()
	for _, player in Players:GetPlayers() do
		economy.Stats:Save(player)
	end
end)
every(configs.Store.PassRefreshSeconds, "pass check", function()
	for _, player in Players:GetPlayers() do
		economy.Store:RefreshPasses(player)
	end
end)

---------------------------------------------------------------- Remotes

local bind = RemoteGuard.Bind

bind("Progression_GetOverview", function(player)
	return reply(economy:GetOverview(player), "not_loaded")
end)
bind("Progression_EquipTitle", function(player, id)
	return reply(economy.Milestones:EquipTitle(player, id))
end)
bind("Progression_GetUpgrades", function(player)
	return reply(economy.Upgrades:GetShop(player), "not_loaded")
end)
bind("Progression_BuyUpgrade", function(player, id, level)
	return reply(economy.Upgrades:Buy(player, id, level))
end)
bind("Progression_SetProduction", function(player, poolId)
	return reply(economy.Machines:SetProduction(player, poolId))
end)
bind("Progression_GetSeason", function(player)
	return reply(economy.Seasons:GetState(player), "not_loaded")
end)
bind("Progression_BuySeasonItem", function(player, itemId)
	return reply(economy.Seasons:Buy(player, itemId))
end)
bind("Progression_GetMissions", function(player)
	return reply(economy.Missions:GetState(player), "not_loaded")
end)
bind("Progression_ClaimMission", function(player, groupId, missionId)
	return reply(economy.Missions:Claim(player, groupId, missionId))
end)
bind("Progression_GetAchievements", function(player)
	return reply(economy.Achievements:GetState(player), "not_loaded")
end)
bind("Progression_ClaimAchievement", function(player, id)
	return reply(economy.Achievements:Claim(player, id))
end)
bind("Progression_GetCosmetics", function(player)
	return reply(economy.Cosmetics:GetState(player), "not_loaded")
end)
bind("Progression_EquipCosmetic", function(player, id)
	local ok, err = economy.Cosmetics:Equip(player, id)
	return reply(ok and economy.Cosmetics:GetState(player), err)
end)
bind("Progression_SetEmoteSlot", function(player, slot, id)
	local ok, err = economy.Cosmetics:SetWheel(player, slot, id)
	return reply(ok and economy.Cosmetics:GetState(player), err)
end)
bind("Progression_OpenCosmeticCrate", function(player, crateId)
	return reply(economy.Cosmetics:OpenCrate(player, crateId))
end)
bind("Progression_Emote", function(player, id)
	return reply(economy.Cosmetics:Emote(player, id))
end)
bind("Progression_StopEmote", function(player)
	Hub.StopEmote(player)
	return reply(true)
end)
bind("Progression_GetLeaderboard", function(_player, boardId)
	return reply(economy.Boards:Get(boardId), "bad_board")
end)
bind("Progression_GetPlayerStats", function(_player, userId)
	return reply(economy.Stats:Get(userId))
end)
bind("Progression_FindPlayer", function(_player, name)
	return reply(economy.Stats:Find(name))
end)
bind("Progression_GetTournaments", function(player)
	return reply({ View = economy.Tournaments:GetView(), Me = economy.Tournaments:GetPlayer(player) })
end)
bind("Progression_JoinTournament", function(player)
	return reply(economy.Tournaments:Join(player))
end)
bind("Progression_LeaveTournament", function(player)
	return reply(economy.Tournaments:Leave(player))
end)
bind("Progression_GetStore", function(player)
	return reply(economy.Store:GetStore(player))
end)
bind("Progression_BuyStoreItem", function(player, kind, key)
	return reply(economy.Store:Buy(player, kind, key))
end)
bind("Progression_TradeInvite", function(player, userId)
	return reply(economy.Trades:Invite(player, Players:GetPlayerByUserId(userId)))
end)
bind("Progression_TradeRespond", function(player, fromUserId, accept)
	return reply(economy.Trades:Respond(player, fromUserId, accept))
end)
bind("Progression_TradeSetItem", function(player, uid, offered)
	return reply(economy.Trades:SetItem(player, uid, offered))
end)
bind("Progression_TradeConfirm", function(player, revision)
	return reply(economy.Trades:Confirm(player, revision))
end)
bind("Progression_TradeCancel", function(player)
	return reply(economy.Trades:Cancel(player))
end)
bind("Progression_MarketBrowse", function(player, rarity, slot)
	return reply(economy.Market:Browse(player, { Rarity = rarity, Slot = slot }))
end)
bind("Progression_MarketMine", function(player)
	return reply(if economy._env.core.isLoaded(player) then economy.Market:GetMine(player) else nil, "not_loaded")
end)
bind("Progression_MarketList", function(player, uid, price)
	return reply(economy.Market:List(player, uid, price))
end)
bind("Progression_MarketCancel", function(player, id)
	return reply(economy.Market:Cancel(player, id))
end)
bind("Progression_MarketBuy", function(player, id, price)
	return reply(economy.Market:Buy(player, id, price))
end)

-- Other server code (Person 3's world, live events) can reach the economy through this shared table.
shared.Economy = economy
