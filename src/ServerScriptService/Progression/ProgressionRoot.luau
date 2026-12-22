--!strict
--[[
	ProgressionRoot
	Owner: Person 4 (Economy and Progression)

	Builds Person 4's services and wires them together. ProgressionBootstrap gives it the real game; the tests
	give it fakes, so the wiring itself is tested. Other areas use ProgressionServices, never this.

	  ProgressionRoot.configs() -> the shipped configs (for build and EconomyValidator)
	  ProgressionRoot.build(env) -> root
	    root.Upgrades, .Machines, .Milestones, .Battles, .Seasons, .Boards, .Tournaments, .Trades, .Market, .Store, .Missions,
	         .Cosmetics, .Achievements, .Stats
	    root:PlayerLoaded(player)            data is ready
	    root:PlayerReleasing(player)         leaving, before Core's final save; never yields
	    root:Forget(player)                  gone
	    root:DataChanged(player, area), :CurrencyChanged(...), :InventoryChanged(player, change), :BattleFinished(player, outcome)
	    root:Modifier(player, kind)          for ModifierService.RegisterSource; never yields
	    root:Tick()                          about once a second
	    root:GetOverview(player)             goals, machines and active bonuses in one reply

	env.core is the only way these services touch Core:
	  isLoaded(p)  area(p, name) -> frozen copy?  update(p, name, fn)  now()  rng  log(message)
	  get/add/spend/canAfford(p, currency, amount, reason)  purchase(p, currency, cost, reason, area, fn)
	  components(p)  component(p, uid)  count(p)  capacity(p)  isEquipped(p, uid)
	  grantPart(p, definitionId, rarity, source, opts)  transfer(from, to, uid, reason, opts)
	  takeOut(p, uid, reason, opts)  putBack(p, component, reason, opts)      (the market; nil = market closed)
	  boosts(p)  addBoost(p, id, kind, value, seconds, source)  luck(p) -> total, breakdown  clickState(p)
	  openMachine(p, poolId)  isRestricted(p)  isPaidTradingAllowed(p)      (these three may yield)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config

local UpgradeService = require(script.Parent.UpgradeService)
local MachineProgressionService = require(script.Parent.MachineProgressionService)
local MilestoneService = require(script.Parent.MilestoneService)
local BattleRewardService = require(script.Parent.BattleRewardService)
local SeasonService = require(script.Parent.SeasonService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local TournamentService = require(script.Parent.TournamentService)
local TradeService = require(script.Parent.TradeService)
local MarketService = require(script.Parent.MarketService)
local StoreService = require(script.Parent.StoreService)
local MissionService = require(script.Parent.MissionService)
local CosmeticService = require(script.Parent.CosmeticService)
local AchievementService = require(script.Parent.AchievementService)
local PlayerStatsService = require(script.Parent.PlayerStatsService)

export type Env = {
	core: any,
	configs: any, -- ProgressionRoot.configs()
	clock: () -> number,
	season: (number) -> any?,
	send: (player: any, remote: string, payload: any) -> (),
	broadcast: (remote: string, payload: any) -> (),
	setTitle: (player: any, text: string?, rarity: string?) -> (),
	getPlayer: (userId: number) -> any?,
	boardStore: (name: string) -> any?,
	getNames: (userIds: { number }) -> { [number]: string },
	rankedBoard: () -> any?,
	combat: any, -- TournamentCombat
	market: any,
	saveNow: ((player: any) -> boolean)?,
	commitTogether: ((a: any, b: any, apply: () -> (boolean, string?)) -> (boolean, string?))?,
	marketStore: any?, -- MarketService deps.store; nil = the market is closed
	newId: () -> string,
	friendBonus: ((player: any) -> number)?,
	-- Emotes and achievements; without these emotes aren't shown and weather doesn't count.
	canEmote: ((player: any) -> boolean)?,
	showEmote: ((player: any, id: string) -> ())?,
	dancersNear: ((player: any) -> number)?,
	weather: (() -> string?)?,
	-- For the public stats cards (PlayerStatsService); without them only players in this server can be looked up.
	statsStore: any?,
	userIdOf: ((name: string) -> number?)?,
	players: (() -> { any })?,
	division: ((rating: number) -> any?)?,
}

local Root = {}
Root.__index = Root

-- Areas whose changes can finish a goal.
local GOAL_AREAS = { Stats = true, Collection = true, Robots = true, Progression = true, Tournaments = true, Inventory = true }

function Root.build(env: Env)
	local core, configs = env.core, env.configs
	local self: any = setmetatable({ _env = env, _dirty = {} :: { [any]: boolean } }, Root)

	local function notify(player: any, payload: any)
		env.send(player, "Progression_Notice", payload)
	end
	local function upgradeLevel(player: any, id: string): number
		return self.Upgrades:Level(player, id)
	end
	local function addPoints(player: any, points: number)
		self.Boards:AddPoints(player, points)
	end

	self.Upgrades = UpgradeService.new(core)
	self.Store = StoreService.new({
		core = core,
		config = configs.Store,
		market = env.market,
		getPlayer = env.getPlayer,
		saveNow = env.saveNow,
		passesChanged = function(player)
			self.Milestones:RefreshTitle(player)
			notify(player, { Type = "PassesChanged" })
		end,
		notify = notify,
	})
	self.Milestones = MilestoneService.new({
		core = core,
		milestones = configs.Milestones,
		ownsPass = function(player, key)
			return self.Store:HasPass(player, key)
		end,
		setTitle = env.setTitle,
		notify = notify,
	})
	self.Machines = MachineProgressionService.new({
		core = core,
		config = configs.MachineProgression,
		pools = configs.LootPools,
		clock = env.clock,
		season = env.season,
		upgradeLevel = upgradeLevel,
		passSpeed = function(player)
			return self.Store:ProductionSpeed(player)
		end,
		passUnlocks = function(player)
			return self.Store:UnlocksProduction(player)
		end,
		notify = notify,
	})
	self.Boards = LeaderboardService.new({
		core = core,
		config = configs.Leaderboards,
		season = env.season,
		store = env.boardStore,
		getNames = env.getNames,
		global = env.rankedBoard,
		notify = notify,
	})
	self.Seasons = SeasonService.new({
		core = core,
		config = configs.SeasonalEconomy,
		season = env.season,
		submitEarned = function(player, key, total)
			self.Boards:SubmitSeason(player, key, total)
		end,
		notify = notify,
	})
	self.Battles = BattleRewardService.new({
		core = core,
		config = configs.BattleRewards,
		bossDrops = configs.BossDrops,
		friendBonus = env.friendBonus or function()
			return 0
		end,
		upgradeLevel = upgradeLevel,
		passCreditBonus = function(player)
			return self.Store:CreditBonus(player)
		end,
		addPoints = addPoints,
		seasonBattle = function(player, pvp)
			return self.Seasons:BattleWon(player, pvp)
		end,
		notify = notify,
	})
	self.Missions = MissionService.new({ core = core, config = configs.Missions, season = env.season, notify = notify })
	self.Cosmetics = CosmeticService.new({
		core = core,
		config = configs.Cosmetics,
		hasPass = function(player, key)
			return self.Store:HasPass(player, key)
		end,
		clock = env.clock,
		canEmote = env.canEmote or function()
			return true
		end,
		showEmote = env.showEmote or function() end,
		dancersNear = env.dancersNear or function()
			return 0
		end,
	})
	self.Achievements = AchievementService.new({
		core = core,
		config = configs.Achievements,
		weather = env.weather or function()
			return nil
		end,
		notify = notify,
	})
	self.Tournaments = TournamentService.new({
		core = core,
		config = configs.Tournaments,
		combat = env.combat,
		season = env.season,
		addPoints = addPoints,
		notify = notify,
		announce = function(view, event)
			env.broadcast("Progression_TournamentUpdate", { View = view, Event = event })
		end,
		newId = env.newId,
	})
	self.Stats = PlayerStatsService.new({
		core = core,
		config = configs.PlayerStats,
		fighter = function(player)
			return if env.combat:Available() then (env.combat:Fighter(player)) else nil
		end,
		division = env.division or function()
			return nil
		end,
		getPlayer = env.getPlayer,
		players = env.players or function()
			return {}
		end,
		userIdOf = env.userIdOf or function()
			return nil
		end,
		store = env.statsStore,
		submitSlow = function(player)
			self.Boards:SubmitAllTime(player, true)
		end,
	})
	self.Trades = TradeService.new({
		core = core,
		config = configs.Trading,
		commitTogether = env.commitTogether,
		notify = notify,
		sendView = function(player, view)
			env.send(player, "Progression_TradeUpdate", view)
		end,
	})
	self.Market = MarketService.new({
		core = core,
		config = configs.Market,
		store = env.marketStore,
		saveNow = env.saveNow,
		notify = notify,
		newId = env.newId,
	})
	return self
end

function Root.configs(): any
	local world = Config:FindFirstChild("World")
	local seasons = world and world:FindFirstChild("Seasons")
	return {
		Upgrades = require(Config.Upgrades),
		MachineProgression = require(Config.MachineProgression),
		BattleRewards = require(Config.BattleRewards),
		BossDrops = require(Config.BossDrops),
		Missions = require(Config.Missions),
		Cosmetics = require(Config.Cosmetics),
		Achievements = require(Config.Achievements),
		Milestones = require(Config.Milestones),
		Leaderboards = require(Config.Leaderboards),
		PlayerStats = require(Config.PlayerStats),
		Tournaments = require(Config.Tournaments),
		Trading = require(Config.Trading),
		Market = require(Config.Market),
		Store = require(Config.Store),
		SeasonalEconomy = require(Config.SeasonalEconomy),
		LootPools = require(Config.LootPools),
		Seasons = if seasons then require(seasons) :: any else nil,
	}
end

---------------------------------------------------------------- Player lifecycle

function Root.PlayerLoaded(self: any, player: any)
	local core = self._env.core
	if not core.isLoaded(player) then
		return
	end
	self.Store:PlayerLoaded(player)
	self.Market:Track(player)
	self.Milestones:RefreshTitle(player)
	-- Parts owned before mutations were tracked.
	for _, component in core.components(player) or {} do
		self.Milestones:Track(player, component)
	end
	self._dirty[player] = true
end

function Root.PlayerReleasing(self: any, player: any)
	self.Trades:RemovePlayer(player)
	self.Tournaments:RemovePlayer(player)
end

function Root.Forget(self: any, player: any)
	self._dirty[player] = nil
	for _, service in { self.Upgrades, self.Machines, self.Milestones, self.Battles, self.Boards, self.Store, self.Missions, self.Market, self.Cosmetics, self.Achievements } :: { any } do
		service:Forget(player)
	end
end

---------------------------------------------------------------- Events from Core and Combat

function Root.DataChanged(self: any, player: any, area: string)
	self.Upgrades:Invalidate(player, area)
	self.Milestones:Invalidate(player, area)
	if GOAL_AREAS[area] then
		self._dirty[player] = true
	end
end

function Root.CurrencyChanged(self: any, player: any, currency: string, delta: number, _balance: number, reason: string)
	self.Achievements:Currency(player, currency, delta, reason)
	if currency == "EventTokens" and delta > 0 then
		self.Seasons:Earned(player, delta)
	end
end

function Root.InventoryChanged(self: any, player: any, change: any)
	for _, component in change.Added do
		self.Achievements:Part(player, component)
		self.Milestones:Track(player, component)
	end
end

function Root.BattleFinished(self: any, player: any, outcome: any)
	self.Achievements:Battle(player, outcome)
	if not self.Tournaments:OnOutcome(player, outcome) then
		self.Battles:OnBattle(player, outcome)
	end
end

-- One modifier source for Core: upgrades, milestones and passes.
function Root.Modifier(self: any, player: any, kind: string): (number, number)
	local add, mult = self.Store:Modifier(player, kind)
	if kind == "Luck" then
		add += self.Milestones:GetLuck(player)
	elseif kind == "ClickScrap" then
		add += self.Upgrades:ClickBonus(player)
		mult *= self.Upgrades:ClickMultiplier(player)
	end
	return add, mult
end

function Root.Tick(self: any)
	local log = self._env.core.log
	local function run(name: string, fn: (...any) -> (), ...: any)
		local ok, err = pcall(fn, ...)
		if not ok then
			log(`[Progression] {name} failed: {tostring(err)}`)
		end
	end
	run("production", self.Machines.Update, self.Machines)
	run("tournaments", self.Tournaments.Update, self.Tournaments)
	run("trading", self.Trades.Update, self.Trades)
	run("market", self.Market.Update, self.Market)
	local dirty = self._dirty
	self._dirty = {}
	for player in dirty do
		run("milestones", self.Milestones.Check, self.Milestones, player)
		run("quests", self.Seasons.Check, self.Seasons, player)
		run("missions", self.Missions.Check, self.Missions, player)
		run("achievements", self.Achievements.Check, self.Achievements, player)
		run("boards", self.Boards.SubmitAllTime, self.Boards, player)
	end
end

---------------------------------------------------------------- Overview

-- Everything the player is working toward and every bonus that is active, for the home screen.
function Root.GetOverview(self: any, player: any): any?
	local core = self._env.core
	local progress = self.Milestones:GetState(player)
	if progress == nil then
		return nil
	end
	local machines = self.Machines:GetState(player)
	local nextMachine = nil
	for _, machine in machines.Machines do
		if machine.Enabled and not machine.Unlocked then
			nextMachine = machine
			break
		end
	end
	local nextUpgrade = nil
	for _, item in self.Upgrades:GetShop(player) do
		if item.Cost and item.Unlocked then
			local share = math.min(1, (core.get(player, item.Currency) or 0) / item.Cost)
			if nextUpgrade == nil or share > nextUpgrade.Share then
				nextUpgrade = { Share = share, Item = item }
			end
		end
	end
	local luck, breakdown = core.luck(player)
	local passAdd, passMult = self.Store:Modifier(player, "Luck")
	return {
		Progress = progress,
		Machines = machines.Machines,
		Production = machines.Production,
		Next = { Milestones = progress.Goals, Machine = nextMachine, Upgrade = nextUpgrade and nextUpgrade.Item },
		Luck = {
			Total = luck,
			-- Core's parts: Upgrades, Boosts, Collection, EventsAdd/Multiply (weather, events, season), SourcesAdd/Multiply.
			Breakdown = breakdown,
			-- What Sources is made of.
			Milestones = self.Milestones:GetLuck(player),
			PassAdd = passAdd,
			PassMultiply = passMult,
		},
		Boosts = core.boosts(player),
		CreditMultiplier = self.Battles:CreditMultiplier(player),
		Week = self.Boards:PlayerWeek(player),
	}
end

return { build = Root.build, configs = Root.configs }
