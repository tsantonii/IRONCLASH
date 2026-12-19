--!strict
--[[
	DailyRewardService
	Owner: Person 4 (Economy and Progression). First version written by Person 1 for Person 4.
	Rewards: Config.DailyRewards. Started by ProgressionBootstrap.

	  DailyRewardService.new(deps)
	  service:GetState(player) -> State?          nil until the player's data has loaded
	  service:Claim(player) -> (ClaimResult?, err?)
	      err = "not_loaded" | "already_claimed" | "full" (no room for the part) | "failed"
	      Nothing is saved unless the reward was paid, so a failed claim can be tried again.
	  DailyRewardService.validate(config) -> { string }   problems; empty = fine

	State = {
		SetId, SetName,                -- active reward set ("Default" outside seasons)
		Rewards = { Reward },          -- the whole set, for the tree's calendar
		CanClaim: boolean,
		Day: number,                   -- 1..#Rewards: the reward the next claim gives (today's, if already claimed)
		Streak: number,                -- days in a row including today's claim (0 = none running)
		NextClaimAt: number,           -- unix time of the next UTC midnight
	}
	ClaimResult = { Day, Streak, Reward, Granted = { Currency, Amount } | { Uid, DefinitionId, Rarity }, State }

	Saved in the Progression area (Person 4's), under DailyRewards = { LastDay, Streak, Total },
	where LastDay = floor(os.time() / 86400) of the last claim. Everything is decided on the server
	from os.time(); the client only asks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Rarities = require(Config.Rarities) :: any
local Currencies = require(Config.Currencies) :: any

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
	local function checkSet(id: string, set: any)
		if type(set) ~= "table" or type(set.DisplayName) ~= "string" or type(set.Days) ~= "table" then
			fail(`{id}: needs DisplayName and Days`)
			return
		end
		if #set.Days < 1 or #set.Days > 31 then
			fail(`{id}: needs 1 to 31 days`)
		end
		for i, reward in set.Days do
			local where = `{id} day {i}`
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
				else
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
				end
			else
				fail(`{where}: Kind must be "Currency" or "Part"`)
			end
		end
	end
	if type(config) ~= "table" then
		fail("config missing")
		return problems
	end
	checkSet("Default", config.Default)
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

-- Works out claim state from the saved record. Pure.
local function compute(record: any, today: number, dayCount: number)
	local last = record and record.LastDay
	local streak = record and record.Streak or 0
	local claimedToday = last == today
	local nextStreak
	if claimedToday then
		nextStreak = streak
	elseif last == today - 1 then
		nextStreak = streak + 1
	else
		nextStreak = 1
	end
	local running = if claimedToday or last == today - 1 then streak else 0
	return {
		CanClaim = not claimedToday,
		NextStreak = nextStreak,
		Streak = running,
		Day = ((nextStreak - 1) % dayCount) + 1,
	}
end

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.isLoaded(player) then
		return nil
	end
	local now = deps.now()
	local today = math.floor(now / DAY)
	local setId, set = self:_set(now)
	local progression = deps.getArea(player)
	local c = compute(progression and progression.DailyRewards, today, #set.Days)
	return deepFreeze({
		SetId = setId,
		SetName = set.DisplayName,
		Rewards = set.Days,
		CanClaim = c.CanClaim,
		Day = c.Day,
		Streak = c.Streak,
		NextClaimAt = (today + 1) * DAY,
	})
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
	deps.update(player, function(progression)
		local record = progression.DailyRewards
		local c = compute(record, today, #set.Days)
		if not c.CanClaim then
			return progression
		end
		previous = if type(record) == "table" then table.clone(record) else false
		progression.DailyRewards = {
			LastDay = today,
			Streak = c.NextStreak,
			Total = (if type(record) == "table" then record.Total or 0 else 0) + 1,
		}
		claimed = c
		return progression
	end)
	if claimed == nil then
		return nil, "already_claimed"
	end

	local reward = set.Days[claimed.Day]
	local reason = `DailyReward:{setId}`
	local granted: any = nil
	local err: string? = nil
	if reward.Kind == "Currency" then
		local ok, result = deps.addCurrency(player, reward.Currency, reward.Amount, reason)
		if ok then
			granted = { Currency = reward.Currency, Amount = reward.Amount }
		else
			err = tostring(result)
		end
	else
		local defId = reward.Choices[deps.rng:NextInteger(1, #reward.Choices)]
		local component, result = deps.grantPart(player, defId, reward.Rarity, "Event", { SourceId = reason })
		if component then
			granted = { Uid = component.Uid, DefinitionId = defId, Rarity = reward.Rarity }
		else
			err = tostring(result)
		end
	end

	if granted == nil then
		-- Not paid: undo the record so the player can try again (e.g. after making room).
		if deps.isLoaded(player) then
			deps.update(player, function(progression)
				local record = progression.DailyRewards
				if type(record) == "table" and record.LastDay == today then
					progression.DailyRewards = if previous then previous else nil
				end
				return progression
			end)
		end
		deps.log(`[DailyRewards] {tostring(player.Name)}: claim failed ({tostring(err)})`)
		return nil, if err == "full" then "full" else "failed"
	end

	return deepFreeze({
		Day = claimed.Day,
		Streak = claimed.NextStreak,
		Reward = reward,
		Granted = granted,
		State = self:GetState(player),
	}),
		nil
end

--------------------------------------------------------------------------------

return { new = Class.new, validate = Class.validate, Class = Class, DAY = DAY, AREA = AREA }
