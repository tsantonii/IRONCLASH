--!strict
--[[
	AchievementService
	Owner: Person 4 (Economy and Progression). Contents: Config.Achievements.

	The Achievement Book: counts the odd things players do and pays each achievement once, when it is claimed.

	  service:GetState(player) -> { Achievements, Ready }?     nil = data not loaded
	      each: { Id, Chapter, Difficulty, DisplayName, Description, Goal, Have, Claimed, Rewards, Hidden? }
	  service:Claim(player, id) -> ({ Id, Granted }?, err?)
	      err = "not_loaded" | "bad_achievement" | "not_done" | "claimed" | "full" | "boost_full"
	  service:Check(player)     tells the player about what they just finished
	      notices { Type = "Achievement", Id, DisplayName, Difficulty } and { Type = "Achievements", Ready }

	What it counts (only the server calls these):
	  service:Battle(player, outcome)               outcome.Report from Combat (BattleService)
	  service:Watched(player)                       a fight of somebody else, watched to the end
	  service:Currency(player, currency, delta, reason)
	  service:Part(player, component)
	  service:Activity(player, { Studs, Minutes, Friends, Shop })

	Saved in Progression: Counters (numbers), Seen = { [list] = { [thing] = true } } and
	Achievements = { [id] = true } (claimed). Always recorded before anything is paid.
]]

local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Achievements
	weather: () -> string?, -- the weather's id right now
	notify: (player: any, payload: any) -> (),
}

-- Fights that count. Challenges and private fights don't: two friends could trade wins.
local MODES = { Pve = true, Ranked = true, Casual = true, Tournament = true }
local NOT_FOUND = { Trade = true, Admin = true, Test = true }
local RUSTY, PRISTINE = 10, 95 -- part condition
local FAST_SECONDS = 15
local NEW_SECONDS = 5 -- a part this old isn't a new find any more

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _known = {} :: { [any]: any }, _parts = {} :: { [any]: { [string]: boolean } } }, Class)
end

---------------------------------------------------------------- Counting

function Class._count(self: any, player: any, add: { [string]: number }, seen: { [string]: string }?)
	local core = self._deps.core
	if not core.isLoaded(player) or (next(add) == nil and (seen == nil or next(seen) == nil)) then
		return
	end
	core.update(player, "Progression", function(p)
		p.Counters = p.Counters or {}
		for name, amount in add do
			p.Counters[name] = (p.Counters[name] or 0) + amount
		end
		for list, thing in seen or {} do
			p.Seen = p.Seen or {}
			p.Seen[list] = p.Seen[list] or {}
			p.Seen[list][thing] = true
		end
		return p
	end)
end

function Class.Battle(self: any, player: any, outcome: any)
	if type(outcome) ~= "table" or not MODES[outcome.Mode] then
		return
	end
	local add: { [string]: number } = {}
	local seen: { [string]: string } = {}
	local report = outcome.Report
	if type(report) == "table" then
		for _, name in { "Crits", "Dodges", "Whiffs" } do
			if (report[name] or 0) > 0 then
				add[name] = report[name]
			end
		end
	end
	if outcome.Won then
		if type(report) == "table" and not outcome.Forfeit then
			if report.KO then
				add.KoWins = 1
			end
			if report.HealthLeft > 0.9 then
				add.PerfectWins = 1
			elseif report.HealthLeft < 0.1 then
				add.CloseWins = 1
			end
			if report.Seconds < FAST_SECONDS then
				add.FastWins = 1
			end
		end
		local weather = self._deps.weather()
		if weather then
			seen.WeatherWins = weather
		end
	elseif outcome.Draw then
		add.Draws = 1
	else
		add.Losses = 1
	end
	self:_count(player, add, seen)
end

function Class.Watched(self: any, player: any)
	self:_count(player, { FightsWatched = 1 })
end

function Class.Currency(self: any, player: any, currency: string, delta: number, reason: string)
	if delta <= 0 then
		return
	end
	if reason == "Salvage" and currency == "Scrap" then
		self:_count(player, { ScrapSalvaged = delta })
	elseif reason == "Sell" and currency == "Credits" then
		self:_count(player, { CreditsFromSales = delta })
	end
end

function Class.Part(self: any, player: any, component: any)
	local condition = component.Condition
	if NOT_FOUND[component.Source] or type(condition) ~= "number" then
		return
	end
	-- Repairs and upgrades report the part again: only the moment it was found counts, once.
	local parts = self._parts[player] or {}
	self._parts[player] = parts
	if parts[component.Uid] or self._deps.core.now() - (component.AcquiredAt or 0) > NEW_SECONDS then
		return
	end
	parts[component.Uid] = true
	if condition <= RUSTY then
		self:_count(player, { RustyFinds = 1 })
	elseif condition >= PRISTINE then
		self:_count(player, { PristineFinds = 1 })
	end
end

function Class.Activity(self: any, player: any, what: any)
	local core = self._deps.core
	if not core.isLoaded(player) then
		return
	end
	local p = core.area(player, "Progression")
	local add: { [string]: number } = {}
	local seen: { [string]: string } = {}
	if (what.Studs or 0) >= 1 then
		add.StudsWalked = math.floor(what.Studs)
	end
	if (what.Minutes or 0) >= 1 then
		add.MinutesPlayed = math.floor(what.Minutes)
	end
	local best = (p.Counters or {}).BestFriends or 0
	if (what.Friends or 0) > best then
		add.BestFriends = what.Friends - best
	end
	if what.Shop and not ((p.Seen or {}).Shops or {})[what.Shop] then
		seen.Shops = what.Shop
	end
	self:_count(player, add, seen)
end

---------------------------------------------------------------- The book

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil
	end
	local read = Metrics.reader(deps.core, player)
	local claimed = deps.core.area(player, "Progression").Achievements or {}
	local list, ready = {}, 0
	for _, a in deps.config.List do
		local have = math.min(math.floor(read(a.Metric)), a.Goal)
		local done = claimed[a.Id] == true
		local hidden = a.Secret == true and not done and have < a.Goal
		if have >= a.Goal and not done then
			ready += 1
		end
		table.insert(list, {
			Id = a.Id, Chapter = a.Chapter, Difficulty = a.Difficulty, DisplayName = a.DisplayName,
			Description = if hidden then "A secret. You will know it when it happens." else a.Description,
			Goal = a.Goal, Have = if done then a.Goal else have, Claimed = done, Rewards = a.Rewards, Hidden = if hidden then true else nil,
		})
	end
	return { Achievements = list, Ready = ready }
end

function Class.Claim(self: any, player: any, id: string): (any?, string?)
	local core = self._deps.core
	if not core.isLoaded(player) then
		return nil, "not_loaded"
	end
	for _, a in self._deps.config.List do
		if a.Id ~= id then
			continue
		end
		if (core.area(player, "Progression").Achievements or {})[id] then
			return nil, "claimed"
		elseif Metrics.reader(core, player)(a.Metric) < a.Goal then
			return nil, "not_done"
		end
		local problem = Rewards.check(core, player, a.Rewards)
		if problem then
			return nil, problem
		end
		core.update(player, "Progression", function(p)
			p.Achievements = p.Achievements or {}
			p.Achievements[id] = true
			return p
		end)
		return { Id = id, Granted = Rewards.grant(core, player, a.Rewards, "Achievement:" .. id) }, nil
	end
	return nil, "bad_achievement"
end

function Class.Check(self: any, player: any)
	local state = self:GetState(player)
	if state == nil then
		return
	end
	local known = self._known[player]
	local first = known == nil
	if first then
		known = { Done = {}, Ready = -1 }
		self._known[player] = known
	end
	for _, a in state.Achievements do
		if not a.Claimed and a.Have >= a.Goal and not known.Done[a.Id] then
			known.Done[a.Id] = true
			if not first then -- what was waiting from before is only in the number
				self._deps.notify(player, { Type = "Achievement", Id = a.Id, DisplayName = a.DisplayName, Difficulty = a.Difficulty })
			end
		end
	end
	if known.Ready ~= state.Ready then
		known.Ready = state.Ready
		self._deps.notify(player, { Type = "Achievements", Ready = state.Ready })
	end
end

function Class.Forget(self: any, player: any)
	self._known[player] = nil
	self._parts[player] = nil
end

return { new = Class.new, Class = Class }