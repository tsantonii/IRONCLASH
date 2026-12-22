--!strict
--[[
	CoreRoot
	Owner: Person 1 (Core). Nobody else requires this directly: use the service modules.

	Composition root: builds every Core service once and wires their dependencies.
	  CoreRoot.build(deps) -> services   (tests build an isolated set with fakes)
	  CoreRoot.get() -> services          (the game's shared set; built on first use)
	  CoreRoot.start()                    (CoreBootstrap only: config check, remotes, player hooks, timers)

	Service modules (CurrencyService, InventoryService, ...) expose dot-call
	functions that forward to CoreRoot.get(), so other areas never touch this file.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config

local PlayerDataService = require(script.Parent.PlayerDataService)
local Schema = require(script.Parent.PlayerDataService.Schema)
local SuspicionLog = require(script.Parent.SuspicionLog)
local LimitBonuses = require(script.Parent.LimitBonuses)
local RemoteGuard = require(script.Parent.RemoteGuard)
local EventModifierService = require(script.Parent.EventModifierService)
local BoostService = require(script.Parent.BoostService)
local ModifierService = require(script.Parent.ModifierService)
local CurrencyService = require(script.Parent.CurrencyService)
local RngService = require(script.Parent.RngService)
local ComponentFactory = require(script.Parent.ComponentFactory)
local SerialService = require(script.Parent.SerialService)
local PaidRandomPolicy = require(script.Parent.PaidRandomPolicy)
local InventoryService = require(script.Parent.InventoryService)
local LoadoutService = require(script.Parent.LoadoutService)
local MachineService = require(script.Parent.MachineService)
local ClickService = require(script.Parent.ClickService)
local AutoScavengeService = require(script.Parent.AutoScavengeService)
local SettingsService = require(script.Parent.SettingsService)
local StationService = require(script.Parent.StationService)
local PartShopService = require(script.Parent.PartShopService)
local ControllerService = require(script.Parent.ControllerService)
local SeasonState = require(script.Parent.SeasonState)
local AdminService = require(script.Parent.AdminService)
local CoreRemotes = require(script.Parent.CoreRemotes)
local ConfigValidator = require(script.Parent.ConfigValidator)

local CoreRoot = {}

export type BuildDeps = {
	data: any, -- PlayerDataService instance
	now: () -> number, -- os.time
	clock: () -> number, -- os.clock
	rng: Random,
	uid: () -> string,
	log: (string) -> (),
	wait: (number) -> (),
	getPolicy: (player: any) -> any,
	serialStore: any?,
	isConnected: (player: any) -> boolean,
	isPlayer: (any) -> boolean,
	getRemote: (name: string) -> any,
	definitions: { [string]: any },
	testerGrants: { [number]: { any } }?, -- by UserId; Core.TesterGrants in the game
	pools: { [string]: any }?,
	clickConfig: any?,
	requireStation: boolean?, -- true in the game: clicks only pay at the player's welding station
}

function CoreRoot.build(deps: BuildDeps)
	local clickConfig = deps.clickConfig or require(Config.Click)
	local pools = deps.pools or require(Config.LootPools)
	local s: any = { data = deps.data }

	s.suspicion = SuspicionLog.new({
		clock = deps.clock,
		log = deps.log,
		thresholds = { ["*"] = 30, ClickTooFast = clickConfig.Suspicion.RejectsPerMinuteToLog },
	})
	s.remoteGuard = RemoteGuard.new({
		definitions = deps.definitions,
		getRemote = deps.getRemote,
		clock = deps.clock,
		log = deps.log,
		suspicion = s.suspicion,
		isPlayer = deps.isPlayer,
	})
	s.events = EventModifierService.new({ now = deps.now, pools = pools })
	s.boosts = BoostService.new({ data = deps.data, now = deps.now, pools = pools })
	s.modifiers = ModifierService.new({
		data = deps.data,
		events = s.events,
		boosts = s.boosts,
		log = deps.log,
		clickConfig = clickConfig,
	})
	s.currency = CurrencyService.new({ data = deps.data, log = deps.log })
	s.season = SeasonState.new({ now = deps.now })
	s.rng = RngService.new({ modifiers = s.modifiers, rng = deps.rng, pools = pools, now = deps.now, season = s.season })
	s.factory = ComponentFactory.new({ rng = deps.rng, uid = deps.uid, now = deps.now })
	s.serials = SerialService.new({ store = deps.serialStore, wait = deps.wait, log = deps.log, attempts = 3 })
	s.policy = PaidRandomPolicy.new({ getPolicy = deps.getPolicy, log = deps.log })
	s.bonuses = LimitBonuses.new()
	s.loadouts = LoadoutService.new({ data = deps.data, inventory = nil :: any, bonuses = s.bonuses })
	s.inventory = InventoryService.new({
		data = deps.data,
		factory = s.factory,
		serials = s.serials,
		currency = s.currency,
		bonuses = s.bonuses,
		modifiers = s.modifiers,
		season = s.season,
		isEquipped = function(player, uid)
			return s.loadouts:IsEquipped(player, uid)
		end,
		unequip = function(player, uid)
			s.loadouts:UnequipEverywhere(player, uid)
		end,
		now = deps.now,
		log = deps.log,
	})
	s.loadouts._deps.inventory = s.inventory
	s.machines = MachineService.new({
		data = deps.data,
		pools = pools,
		rng = s.rng,
		factory = s.factory,
		inventory = s.inventory,
		currency = s.currency,
		serials = s.serials,
		policy = s.policy,
		modifiers = s.modifiers,
		season = s.season,
		log = deps.log,
	})
	s.shop = PartShopService.new({
		data = deps.data,
		factory = s.factory,
		inventory = s.inventory,
		currency = s.currency,
		events = s.events,
		season = s.season,
		now = deps.now,
		rng = deps.rng,
		uid = deps.uid,
		log = deps.log,
	})
	s.controllers = ControllerService.new({ data = deps.data, currency = s.currency, shop = s.shop })
	s.settings = SettingsService.new({ data = deps.data })
	s.station = StationService.new({ data = deps.data, currency = s.currency })
	s.modifiers:RegisterSource("Station", function(player, kind)
		return if kind == "ClickScrap" then s.station:GetBonus(player) else 0
	end)
	s.clicks = ClickService.new({
		data = deps.data,
		currency = s.currency,
		modifiers = s.modifiers,
		suspicion = s.suspicion,
		clock = deps.clock,
		rng = deps.rng,
		isConnected = deps.isConnected,
		settings = s.settings,
		station = if deps.requireStation then s.station else nil,
		config = clickConfig,
	})
	s.auto = AutoScavengeService.new({
		data = deps.data,
		currency = s.currency,
		modifiers = s.modifiers,
		isConnected = deps.isConnected,
		log = deps.log,
		config = clickConfig,
	})
	s.admin = AdminService.new({
		data = deps.data,
		inventory = s.inventory,
		currency = s.currency,
		suspicion = s.suspicion,
		now = deps.now,
		log = deps.log,
	})

	-- A failed joint save (SaveTogether) put an inventory back: send the client the difference.
	if deps.data.Restored then
		deps.data.Restored:Connect(function(player, area, before, after)
			if area ~= "Inventory" or type(before) ~= "table" or type(after) ~= "table" then
				return
			end
			local oldParts, newParts = before.Components or {}, after.Components or {}
			local added, removed = {}, {}
			for uid, component in newParts do
				if oldParts[uid] == nil then
					table.insert(added, Schema.frozenCopy(component))
				end
			end
			for uid in oldParts do
				if newParts[uid] == nil then
					table.insert(removed, uid)
				end
			end
			if #added > 0 or #removed > 0 then
				s.inventory.Changed:Fire(player, { Added = added, Removed = removed })
			end
		end)
	end

	-- Validate and repair each player's data as it loads, then pay offline earnings.
	deps.data.Loaded:Connect(function(player)
		s.loadouts:Repair(player)
		s.inventory:ValidateAll(player)
		s.station:Settle(player) -- an upgrade from when they still took time
		s.auto:GrantOffline(player)
		local grants = deps.testerGrants and deps.testerGrants[player.UserId]
		if grants then
			s.admin:ApplyTesterGrants(player, grants)
		end
	end)
	return s
end

--------------------------------------------------------------------------------
-- The game's shared instance
--------------------------------------------------------------------------------

local shared: any = nil

local function isConnected(player: any): boolean
	local ok, presence = pcall(function()
		return player.Presence
	end)
	if not ok then
		return true -- property unavailable: don't block gameplay
	end
	return presence == Enum.PlayerPresence.Connected
end

function CoreRoot.get()
	if shared == nil then
		local HttpService = game:GetService("HttpService")
		local RunService = game:GetService("RunService")
		local DataStoreService = game:GetService("DataStoreService")
		local PolicyService = game:GetService("PolicyService")
		local Net = require(ReplicatedStorage.Remotes.Net)

		local serialStore: any = nil
		local ok, store = pcall(function()
			return DataStoreService:GetDataStore(if RunService:IsStudio() then "Serials_Studio" else "Serials")
		end)
		if ok then
			serialStore = store
		end

		shared = CoreRoot.build({
			data = PlayerDataService._getShared(),
			now = os.time,
			clock = os.clock,
			rng = Random.new(),
			uid = function()
				return HttpService:GenerateGUID(false)
			end,
			log = function(message)
				warn(message)
			end,
			wait = function(seconds)
				task.wait(seconds)
			end,
			getPolicy = function(player)
				return PolicyService:GetPolicyInfoForPlayerAsync(player)
			end,
			serialStore = serialStore,
			isConnected = isConnected,
			isPlayer = function(value)
				return typeof(value) == "Instance" and value:IsA("Player")
			end,
			getRemote = Net.server,
			definitions = Net.Definitions,
			testerGrants = require(script.Parent.TesterGrants),
			requireStation = true,
		})
	end
	return shared
end

local started = false

function CoreRoot.start()
	if started then
		return
	end
	started = true
	local problems = ConfigValidator.check()
	if #problems > 0 then
		error("[Core] Config is invalid, Core NOT started:\n  " .. table.concat(problems, "\n  "))
	end

	local Players = game:GetService("Players")
	local s = CoreRoot.get()
	s.remoteGuard:CreateAll()
	CoreRemotes.bind(s)
	CoreRemotes.replicate(s)
	PlayerDataService.Start()

	Players.PlayerRemoving:Connect(function(player)
		s.remoteGuard:Forget(player)
		s.clicks:Forget(player)
		s.station:Release(player)
		s.auto:Forget(player)
		s.suspicion:Forget(player)
		s.policy:Forget(player)
		s.bonuses:Forget(player)
	end)

	local clickConfig = require(Config.Click)
	local interval = clickConfig.AutoScavenge.TickSeconds
	task.spawn(function()
		while true do
			task.wait(interval)
			s.auto:Tick(Players:GetPlayers())
		end
	end)

	-- The parts shop's restocks (Config.PartShop), announced to everyone.
	task.spawn(function()
		while true do
			local ok, stock = pcall(s.shop.Tick, s.shop)
			if not ok then
				warn("[Core] parts shop: " .. tostring(stock))
			elseif stock then
				s.remoteGuard:FireAll("Core_ShopRestocked", stock)
			end
			task.wait(1)
		end
	end)

	-- Accessibility auto-click: the server clicks for players who turned it on.
	if clickConfig.AutoClick and clickConfig.AutoClick.Enabled then
		local function sendResult(player, result)
			s.remoteGuard:Fire(player, "Core_ClickResult", result)
		end
		task.spawn(function()
			while true do
				task.wait(clickConfig.AutoClick.IntervalSeconds)
				s.clicks:AutoTick(Players:GetPlayers(), sendResult)
			end
		end)
	end
end

return CoreRoot
