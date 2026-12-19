--!strict
--[[
	SeasonService
	Owner: Person 4 (Economy and Progression). Contents: Config.SeasonalEconomy. Dates: Person 3's Seasons.

	The seasonal shop, quests and battle tokens for whichever season is running. Nothing here knows a
	season by name.

	  service:GetState(player) -> State?     nil = data not loaded; State.Active = false outside seasons
	  service:Buy(player, itemId) -> ({ Id, Bought, Granted }?, err?)
	      err = "not_loaded" | "no_season" | "bad_item" | "limit" | "insufficient" | "full" | "boost_full" | "failed"
	  service:Check(player)                  pays finished quests; call when data changed
	  service:BattleWon(player, pvp) -> tokens paid (daily limit applies)
	  service:Earned(player, amount)         counts Event Tokens earned, for the season board

	Saved in Progression.Season = { Key, Bought, QuestStart, QuestsDone, Earned, Day, DayTokens }. A new season run
	(new Key) starts it afresh. Event Tokens themselves are kept: players can spend leftovers next season.
	Notice: { Type = "Quest", Id, DisplayName, Granted }.
]]

local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local DAY = 86400

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.SeasonalEconomy
	season: (number) -> any?, -- SeasonClock
	submitEarned: (player: any, seasonKey: string, total: number) -> (),
	notify: (player: any, payload: any) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps }, Class)
end

-- The running season with its shop and quests, and the player's record for it (created on first use).
function Class._current(self: any, player: any): (any?, any?)
	local deps: Deps = self._deps
	local core = deps.core
	if not core.isLoaded(player) then
		return nil, nil
	end
	local season = deps.season(core.now())
	if season == nil then
		return nil, nil
	end
	local shop = season.Def.ShopId and deps.config.Shops[season.Def.ShopId] or {}
	local quests = season.Def.QuestSetId and deps.config.Quests[season.Def.QuestSetId] or {}
	local record = core.area(player, "Progression").Season
	if record == nil or record.Key ~= season.Key then
		local read = Metrics.reader(core, player)
		local start = {}
		for _, q in quests do
			start[q.Metric] = read(q.Metric)
		end
		record = { Key = season.Key, Bought = {}, QuestStart = start, QuestsDone = {}, Earned = 0, Day = 0, DayTokens = 0 }
		core.update(player, "Progression", function(p)
			p.Season = record
			return p
		end)
	end
	return { Season = season, Shop = shop, Quests = quests }, record
end

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil
	end
	local current, record = self:_current(player)
	if current == nil or record == nil then
		return { Active = false }
	end
	local read = Metrics.reader(deps.core, player)
	local shop, quests = {}, {}
	for _, item in current.Shop do
		table.insert(shop, {
			Id = item.Id, DisplayName = item.DisplayName, Cost = item.Cost, Limit = item.Limit,
			Bought = record.Bought[item.Id] or 0, Rewards = item.Rewards,
		})
	end
	for _, q in current.Quests do
		local have = math.max(0, read(q.Metric) - (record.QuestStart[q.Metric] or 0))
		table.insert(quests, {
			Id = q.Id, DisplayName = q.DisplayName, Goal = q.Goal, Have = math.min(have, q.Goal),
			Done = record.QuestsDone[q.Id] == true, Rewards = q.Rewards,
		})
	end
	return {
		Active = true,
		SeasonId = current.Season.Id,
		DisplayName = current.Season.Def.DisplayName,
		CurrencyName = current.Season.Def.CurrencyId or "Event Tokens",
		EndsAt = current.Season.EndsAt,
		Balance = deps.core.get(player, "EventTokens") or 0,
		Earned = record.Earned,
		Shop = shop,
		Quests = quests,
	}
end

function Class.Buy(self: any, player: any, itemId: string): (any?, string?)
	local deps: Deps = self._deps
	local core = deps.core
	if not core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local current, record = self:_current(player)
	if current == nil or record == nil then
		return nil, "no_season"
	end
	local item: any = nil
	for _, candidate in current.Shop do
		if candidate.Id == itemId then
			item = candidate
		end
	end
	if item == nil then
		return nil, "bad_item"
	end
	local bought = record.Bought[item.Id] or 0
	if bought >= item.Limit then
		return nil, "limit"
	end
	if not core.canAfford(player, "EventTokens", item.Cost) then
		return nil, "insufficient"
	end
	local problem = Rewards.check(core, player, item.Rewards)
	if problem then
		return nil, problem
	end
	-- No yields from the checks above to the end of the grant.
	local reason = "SeasonShop:" .. item.Id
	local ok = core.purchase(player, "EventTokens", item.Cost, reason, "Progression", function(p)
		p.Season.Bought[item.Id] = bought + 1
		return p
	end)
	if not ok then
		return nil, "failed"
	end
	return { Id = item.Id, Bought = bought + 1, Granted = Rewards.grant(core, player, item.Rewards, reason) }, nil
end

function Class.Check(self: any, player: any)
	local deps: Deps = self._deps
	local core = deps.core
	local current, record = self:_current(player)
	if current == nil or record == nil then
		return
	end
	local read = Metrics.reader(core, player)
	for _, q in current.Quests do
		local have = read(q.Metric) - (record.QuestStart[q.Metric] or 0)
		if not record.QuestsDone[q.Id] and have >= q.Goal and Rewards.check(core, player, q.Rewards) == nil then
			core.update(player, "Progression", function(p)
				p.Season.QuestsDone[q.Id] = true
				return p
			end)
			local granted = Rewards.grant(core, player, q.Rewards, "Quest:" .. q.Id)
			deps.notify(player, { Type = "Quest", Id = q.Id, DisplayName = q.DisplayName, Granted = granted })
		end
	end
end

function Class.BattleWon(self: any, player: any, pvp: boolean): number
	local deps: Deps = self._deps
	local current = self:_current(player)
	if current == nil then
		return 0
	end
	local battle = deps.config.Battle
	local today = math.floor(deps.core.now() / DAY)
	local amount = 0
	deps.core.update(player, "Progression", function(p)
		local s = p.Season
		if s.Day ~= today then
			s.Day, s.DayTokens = today, 0
		end
		amount = math.min(math.max(0, battle.MaxPerDay - s.DayTokens), if pvp then battle.PvpWin else battle.PveWin)
		s.DayTokens += amount
		return p
	end)
	if amount > 0 and deps.core.add(player, "EventTokens", amount, "Battle:Season") then
		return amount
	end
	return 0
end

function Class.Earned(self: any, player: any, amount: number)
	local deps: Deps = self._deps
	local current = self:_current(player)
	if current == nil or amount <= 0 then
		return
	end
	local total = 0
	deps.core.update(player, "Progression", function(p)
		p.Season.Earned = (p.Season.Earned or 0) + amount
		total = p.Season.Earned
		return p
	end)
	deps.submitEarned(player, current.Season.Key, total)
end

return { new = Class.new, Class = Class }
