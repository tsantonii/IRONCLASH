--!strict
--[[
	DailyRewardService
	Owner: Person 4 (Economy and Progression). First version written by Person 1 for Person 4.
	Rewards: Config.DailyRewards. Started by ProgressionBootstrap.

	  DailyRewardService.new(deps)
	  service:GetState(player) -> State?          nil until the player's data has loaded
	  service:Claim(player) -> (ClaimResult?, err?)            today's gift: the week's next one
	  service:ClaimMonth(player, goal) -> (MonthResult?, err?) one of the month's gifts
	      err = "not_loaded" | "already_claimed" | "not_reached" (month) | "full" (no room for the part) | "failed"
	      Nothing is saved unless the reward was paid, so a failed claim can be tried again.
	  DailyRewardService.validate(config) -> { string }   problems; empty = fine

	State = {
		SetId, SetName,                -- active reward set ("Default" outside seasons)
		Rewards = { Reward },          -- the week's gifts
		CanClaim: boolean,             -- today's gift is waiting
		Day: number,                   -- 1..#Rewards: the gift the next claim gives (today's, if already claimed)
		Claimed: number,               -- gifts taken this week
		WeekEndsAt: number,            -- unix time of next Monday 00:00 UTC, when the week starts again
		Streak: number,                -- days in a row including today's claim (0 = none running); only shown
		NextClaimAt: number,           -- unix time of the next UTC midnight
		Month = { Name, EndsAt, Days = days claimed this month, Goals = { { Days, Reward, Ready, Claimed } } },
	}
	ClaimResult = { Day, Streak, Reward, Granted = { Currency, Amount } | { Uid, DefinitionId, Rarity }, State }
	MonthResult = { Goal, Reward, Granted, State }

	Saved in the Progression area (Person 4's), under DailyRewards = { LastDay, Streak, Total,
	Week, WeekClaims, Month, MonthClaims, MonthPaid = { [days string] = true } }, where LastDay = floor(os.time() / 86400)
	of the last claim, Week = the week's number (LeaderboardService.weekOf) and Month = year * 12 + month. A record
	of an earlier week or month counts as empty, so nothing has to run at the moment of a reset. Everything is
	decided on the server from os.time(); the client only asks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Rarities = require(Config.Rarities) :: any
local Currencies = require(Config.Currencies) :: any
local LeaderboardService = require(script.Parent.LeaderboardService) :: any

local DAY = 86400
local AREA = "Progression"

export type Deps = {
	config: any, -- Config.DailyRewards
	now: () -> number,
	rng: Random,
	rewardSetId: (now: number) -> string?, -- the active season's LoginRewardsId, or nil
	isLoaded: (player: any) -> boolean,
	getArea: (player: any) -> any?, -- Progression snapshot
	update: (player: any, fn: (any) -> any) -> (), -- PlayerDataService.Update on Progression
	addCurrency: (player: any, currency: string, amount: number, reason: string) -> (boolean, any),
	grantPart: (player: any, definitionId: string, rarity: string, source: string, opts: any) -> (any?, any),
	log: (string) -> (),
}

local Class = {}
Class.__index = Class

local function deepFreeze(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepFreeze(v)
	end
	return table.freeze(copy)
end

function Class.validate(config: any): { string }
	local problems = {}
	local function fail(message: string)
		table.insert(problems, "DailyRewards: " .. message)
	end
	local function checkReward(where: string, reward: any)
		if type(reward) ~= "table" then
			fail(`{where}: not a table`)
		elseif reward.Kind == "Currency" then
			if not Currencies.isValid(reward.Currency) then
				fail(`{where}: unknown currency {tostring(reward.Currency)}`)
			end
			local a = reward.Amount
			if type(a) ~= "number" or a ~= math.floor(a) or a < 1 or a > 1000000 then
				fail(`{where}: Amount must be a whole number from 1 to 1,000,000`)
			end
		elseif reward.Kind == "Part" then
			local tier = Rarities.Tiers[reward.Rarity]
			if tier == nil then
				fail(`{where}: unknown rarity {tostring(reward.Rarity)}`)
			elseif tier.Serialized then
				fail(`{where}: {reward.Rarity} is serialized; use an unserialized rarity`)
			end
			if type(reward.Choices) ~= "table" or #reward.Choices == 0 then
				fail(`{where}: needs Choices`)
				return
			end
			for _, defId in reward.Choices do
				local def = Components.Definitions[defId]
				if def == nil then
					fail(`{where}: unknown part {tostring(defId)}`)
				elseif tier then
					local lo, hi = Rarities.Tiers[def.MinRarity], Rarities.Tiers[def.MaxRarity]
					if tier.Order < lo.Order or tier.Order > hi.Order then
						fail(`{where}: {defId} can't be {reward.Rarity}`)
					end
				end
			end
		else
			fail(`{where}: Kind must be "Currency" or "Part"`)
		end
	end
	local function checkMonth(id: string, month: any)
		local last = 0
		for i, goal in month do
			-- February has 28 days, so nothing may ask for more.
			if type(goal.Days) ~= "number" or goal.Days % 1 ~= 0 or goal.Days <= last or goal.Days > 28 then
				fail(`{id} month gift {i}: Days must rise and be at most 28`)
			else
				last = goal.Days
			end
			checkReward(`{id} month gift {i}`, goal.Reward)
		end
	end
	local function checkSet(id: string, set: any)
		if type(set) ~= "table" or type(set.DisplayName) ~= "string" or type(set.Days) ~= "table" then
			fail(`{id}: needs DisplayName and Days`)
			return
		end
		if #set.Days < 1 or #set.Days > 7 then
			fail(`{id}: needs 1 to 7 days`)
		end
		for i, reward in set.Days do
			checkReward(`{id} day {i}`, reward)
		end
		checkMonth(id, set.Month or {})
	end
	if type(config) ~= "table" then
		fail("config missing")
		return problems
	end
	checkSet("Default", config.Default)
	checkMonth("Default", config.Month or {})
	for id, set in config.Sets or {} do
		checkSet(id, set)
	end
	return problems
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps }, Class)
end

function Class._set(self: any, now: number): (string, any)
	local config = self._deps.config
	local id = self._deps.rewardSetId(now)
	if id ~= nil and config.Sets and config.Sets[id] then
		return id, config.Sets[id]
	end
	return "Default", config.Default
end

-- The calendar month of a time (UTC): its number, name and end.
local function monthOf(now: number): (number, string, number)
	local d = os.date("!*t", now) :: any
	local nextYear, nextMonth = if d.month == 12 then d.year + 1 else d.year, d.month % 12 + 1
	return d.year * 12 + d.month, os.date("!%B", now) :: string, os.time({ year = nextYear, month = nextMonth, day = 1, hour = 0, min = 0, sec = 0 })
end

-- Works out claim state from the saved record. Pure.
local function compute(record: any, now: number, dayCount: number)
	local r = if type(record) == "table" then record else {}
	local today = math.floor(now / DAY)
	local week, month = LeaderboardService.weekOf(now), (monthOf(now))
	local claimedToday = r.LastDay == today
	local streak = r.Streak or 0
	-- Claimed today under the rules before weeks and months were counted: that is the first of both.
	local first = if claimedToday and r.Week == nil then 1 else 0
	local thisWeek = if r.Week == week then r.WeekClaims or 0 else first
	local thisMonth = r.Month == month
	return {
		CanClaim = not claimedToday,
		NextStreak = if claimedToday then streak elseif r.LastDay == today - 1 then streak + 1 else 1,
		Streak = if claimedToday or r.LastDay == today - 1 then streak else 0,
		Week = week,
		Claimed = thisWeek,
		-- A short set (fewer gifts than days) goes round.
		Day = ((if claimedToday then math.max(thisWeek - 1, 0) else thisWeek) % dayCount) + 1,
		Month = month,
		MonthClaims = if thisMonth then r.MonthClaims or 0 else first,
		MonthPaid = if thisMonth and type(r.MonthPaid) == "table" then r.MonthPaid else {},
	}
end

function Class._month(self: any, set: any): { any }
	return set.Month or self._deps.config.Month or {}
end

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.isLoaded(player) then
		return nil
	end
	local now = deps.now()
	local setId, set = self:_set(now)
	local progression = deps.getArea(player)
	local c = compute(progression and progression.DailyRewards, now, #set.Days)
	local _, monthName, monthEnds = monthOf(now)
	local goals = {}
	for i, goal in self:_month(set) do
		local paid = c.MonthPaid[tostring(goal.Days)] == true
		goals[i] = { Days = goal.Days, Reward = goal.Reward, Claimed = paid, Ready = not paid and c.MonthClaims >= goal.Days }
	end
	return deepFreeze({
		SetId = setId,
		SetName = set.DisplayName,
		Rewards = set.Days,
		CanClaim = c.CanClaim,
		Day = c.Day,
		Claimed = c.Claimed,
		WeekEndsAt = LeaderboardService.weekStart(c.Week + 1),
		Streak = c.Streak,
		NextClaimAt = (math.floor(now / DAY) + 1) * DAY,
		Month = { Name = monthName, EndsAt = monthEnds, Days = c.MonthClaims, Goals = goals },
	})
end

-- Pays one reward. Returns what was granted, or nil and "full" | "failed".
function Class._pay(self: any, player: any, reward: any, reason: string): (any?, string?)
	local deps: Deps = self._deps
	local err: any
	if reward.Kind == "Currency" then
		local ok, result = deps.addCurrency(player, reward.Currency, reward.Amount, reason)
		if ok then
			return { Currency = reward.Currency, Amount = reward.Amount }, nil
		end
		err = result
	else
		local defId = reward.Choices[deps.rng:NextInteger(1, #reward.Choices)]
		local component, result = deps.grantPart(player, defId, reward.Rarity, "Event", { SourceId = reason })
		if component then
			return { Uid = component.Uid, DefinitionId = defId, Rarity = reward.Rarity }, nil
		end
		err = result
	end
	deps.log(`[DailyRewards] {tostring(player.Name)}: claim failed ({tostring(err)})`)
	return nil, if err == "full" then "full" else "failed"
end

-- Changes the saved record in one non-yielding update.
function Class._record(self: any, player: any, fn: (any) -> any)
	if self._deps.isLoaded(player) then
		self._deps.update(player, function(progression)
			progression.DailyRewards = fn(if type(progression.DailyRewards) == "table" then progression.DailyRewards else nil)
			return progression
		end)
	end
end

function Class.Claim(self: any, player: any): (any?, string?)
	local deps: Deps = self._deps
	if not deps.isLoaded(player) then
		return nil, "not_loaded"
	end
	local now = deps.now()
	local today = math.floor(now / DAY)
	local setId, set = self:_set(now)

	-- Record the claim first, in one non-yielding update, so two requests can't both claim.
	local previous: any = nil
	local claimed: any = nil
	self:_record(player, function(record)
		local c = compute(record, now, #set.Days)
		if not c.CanClaim then
			return record
		end
		previous, claimed = record, c
		return {
			LastDay = today,
			Streak = c.NextStreak,
			Total = (record and record.Total or 0) + 1,
			Week = c.Week,
			WeekClaims = c.Claimed + 1,
			Month = c.Month,
			MonthClaims = c.MonthClaims + 1,
			MonthPaid = c.MonthPaid,
		}
	end)
	if claimed == nil then
		return nil, "already_claimed"
	end

	local reward = set.Days[claimed.Day]
	local granted, err = self:_pay(player, reward, `DailyReward:{setId}`)
	if granted == nil then
		-- Not paid: undo the claim so the player can try again (e.g. after making room). A month gift taken in
		-- the meantime stays taken.
		self:_record(player, function(record)
			if record == nil or record.LastDay ~= today then
				return record
			end
			if previous and previous.Month == record.Month then
				local undone = table.clone(previous)
				undone.MonthPaid = record.MonthPaid
				return undone
			end
			return previous
		end)
		return nil, err
	end
	return deepFreeze({ Day = claimed.Day, Streak = claimed.NextStreak, Reward = reward, Granted = granted, State = self:GetState(player) }), nil
end

function Class.ClaimMonth(self: any, player: any, index: number): (any?, string?)
	local deps: Deps = self._deps
	if not deps.isLoaded(player) then
		return nil, "not_loaded"
	end
	local now = deps.now()
	local setId, set = self:_set(now)
	local goal = self:_month(set)[index]
	if goal == nil then
		return nil, "failed"
	end
	local key = tostring(goal.Days)
	local month: number
	local err: string? = "not_reached"
	self:_record(player, function(record)
		local c = compute(record, now, #set.Days)
		month = c.Month
		if c.MonthPaid[key] then
			err = "already_claimed"
		elseif c.MonthClaims >= goal.Days then
			err = nil
			record.MonthPaid = if type(record.MonthPaid) == "table" then record.MonthPaid else {}
			record.MonthPaid[key] = true
		end
		return record
	end)
	if err then
		return nil, err
	end
	local granted, payErr = self:_pay(player, goal.Reward, `MonthReward:{setId}:{key}`)
	if granted == nil then
		self:_record(player, function(record)
			if record and record.Month == month and record.MonthPaid then
				record.MonthPaid[key] = nil
			end
			return record
		end)
		return nil, payErr
	end
	return deepFreeze({ Goal = index, Reward = goal.Reward, Granted = granted, State = self:GetState(player) }), nil
end

--------------------------------------------------------------------------------

return { new = Class.new, validate = Class.validate, Class = Class, DAY = DAY, AREA = AREA }
