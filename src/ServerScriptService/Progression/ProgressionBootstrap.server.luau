--!strict
-- ProgressionBootstrap
-- Owner: Person 4 (Economy and Progression). First version written by Person 1 for Person 4.
--
-- Starts Person 4's server systems on top of Core. Today: daily rewards at the giant tree
-- (DailyRewardService, Config.DailyRewards). Remotes are declared in Remotes.ProgressionDefinitions and
-- bound through Core's RemoteGuard, which checks argument types and rate limits first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Core = ServerScriptService:WaitForChild("Core")
local PlayerDataService = require(Core:WaitForChild("PlayerDataService")) :: any
local CurrencyService = require(Core:WaitForChild("CurrencyService")) :: any
local InventoryService = require(Core:WaitForChild("InventoryService")) :: any
local RemoteGuard = require(Core:WaitForChild("RemoteGuard")) :: any

local DailyRewardService = require(script.Parent.DailyRewardService)
local DailyRewardsConfig = require(ReplicatedStorage.Config.DailyRewards)

local problems = DailyRewardService.validate(DailyRewardsConfig)
if #problems > 0 then
	error("[Progression] Config.DailyRewards is invalid, daily rewards NOT started:\n  " .. table.concat(problems, "\n  "))
end

-- The active season's LoginRewardsId, worked out from Person 3's season dates (UTC). Uses their pure
-- Scheduler module when it's present; without it, every day uses the Default set.
local function makeSeasonLookup(): (number) -> string?
	local services = ServerScriptService:FindFirstChild("Services")
	local world = services and services:FindFirstChild("WorldEventService")
	local schedulerModule = world and world:FindFirstChild("Scheduler")
	local seasonsModule = ReplicatedStorage.Config:FindFirstChild("World") and ReplicatedStorage.Config.World:FindFirstChild("Seasons")
	if not (schedulerModule and seasonsModule) then
		return function()
			return nil
		end
	end
	local Scheduler = require(schedulerModule) :: any
	local Seasons = require(seasonsModule) :: any
	return function(now: number): string?
		local d = os.date("!*t", math.floor(now)) :: any
		local ok, season = pcall(Scheduler.PickSeason, Seasons.List, { year = d.year, month = d.month, day = d.day })
		return if ok and season then season.LoginRewardsId else nil
	end
end

local daily = DailyRewardService.new({
	config = DailyRewardsConfig,
	now = os.time,
	rng = Random.new(),
	rewardSetId = makeSeasonLookup(),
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

local function reply(value: any, err: string?): any
	if value == nil then
		return { ok = false, err = err or "failed" }
	end
	return { ok = true, Value = value }
end

RemoteGuard.Bind("Progression_GetDailyReward", function(player)
	return reply(daily:GetState(player), "not_loaded")
end)
RemoteGuard.Bind("Progression_ClaimDailyReward", function(player)
	return reply(daily:Claim(player))
end)

-- Other server code (Person 3's tree, quests) can reach the service through this shared table.
local shared = require(script.Parent.ProgressionServices) :: any
shared.DailyRewards = daily
