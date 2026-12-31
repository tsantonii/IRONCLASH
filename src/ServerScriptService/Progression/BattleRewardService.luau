--!strict
--[[
	BattleRewardService
	Owner: Person 4 (Economy and Progression). Numbers: Config.BattleRewards.

	Pays for finished battles. Combat (Person 2) decides who won; this decides what it is worth.

	  service:OnBattle(player, outcome)     outcome: what Combat's SetOnFinished reports

	Saved in Progression:
	  Counters = { PveWins, PveLosses, PvpWins, BossWins, Streak, BestStreak }
	  PvpDay   = { Day, Paid, Opponents = { [userId] = paid battles today } }
	  BossDay  = { Day, Cores }: Cores paid today for beating bosses again
  FirstFight = true: the tutorial fight was paid
	Notice: { Type = "BattleReward", BattleId, Rewards = { [currency] = amount }, Limited = true? }.
	Limited means a daily PvP limit was reached, so nothing was paid.

	Bosses can drop their own part (Config.BossDrops): Drop = the component in the notice, or DropFull = true when
	the inventory had no room. The first drop of each boss is certain and stays waiting until it was really given:
	Progression.BossFirst = { [level] = true }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Upgrades = require(ReplicatedStorage.Config.Upgrades) :: any

local DAY = 86400

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.BattleRewards
	bossDrops: any, -- Config.BossDrops
	friendBonus: (player: any) -> number, -- extra Credits for friends in the server, as a share
	upgradeLevel: (player: any, id: string) -> number,
	passCreditBonus: (player: any) -> number,
	addPoints: (player: any, points: number) -> (), -- weekly board
	seasonBattle: (player: any, pvp: boolean) -> number, -- pays Event Tokens, returns how many
	notify: (player: any, payload: any) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _last = {} :: { [any]: string } }, Class)
end

function Class.CreditMultiplier(self: any, player: any): number
	local deps: Deps = self._deps
	return 1 + Upgrades.value("CreditBonus", deps.upgradeLevel(player, "CreditBonus")) + deps.passCreditBonus(player) + deps.friendBonus(player)
end

-- The boss's own part, if this win drops one. Returns the component, or nil and "full" when there was no room.
function Class._bossDrop(self: any, player: any, level: number): (any?, string?)
	local deps: Deps = self._deps
	local core, drops = deps.core, deps.bossDrops
	local definitionId = drops.part(level)
	if definitionId == nil then
		return nil, nil
	end
	local key = tostring(level)
	local first = not (core.area(player, "Progression").BossFirst or {})[key]
	if not first and core.rng:NextNumber() >= drops.chance(core.luck(player)) then
		return nil, nil
	end
	local weights, total = drops.weights(level), 0
	local order = {}
	for rarity, weight in weights do
		total += weight
		table.insert(order, rarity)
	end
	table.sort(order)
	local at, rarity = core.rng:NextNumber() * total, order[#order]
	for _, id in order do
		at -= weights[id]
		if at < 0 then
			rarity = id
			break
		end
	end
	local component, err = core.grantPart(player, definitionId, rarity, "Boss", { SourceId = "Boss:" .. key, Lucky = true })
	if component == nil then
		if err ~= "full" then
			core.log(`[BattleRewards] boss {key} drop failed: {tostring(err)}`)
		end
		return nil, err
	end
	if first then
		core.update(player, "Progression", function(p)
			p.BossFirst = p.BossFirst or {}
			p.BossFirst[key] = true
			return p
		end)
	end
	return component, nil
end

-- Whole Credits after bonuses. The tiny nudge stops 8 * 1.25 landing on 9.999.
function Class._credits(self: any, player: any, base: number): number
	return math.floor(base * self:CreditMultiplier(player) + 1e-6)
end

function Class._count(self: any, player: any, fn: (counters: any) -> ())
	self._deps.core.update(player, "Progression", function(p)
		p.Counters = p.Counters or {}
		fn(p.Counters)
		return p
	end)
end

-- Takes one of today's paid PvP battles. False when a daily limit is reached.
function Class._takePvpSlot(self: any, player: any, opponentId: string): boolean
	local deps: Deps = self._deps
	local limits = deps.config.Pvp
	local today = math.floor(deps.core.now() / DAY)
	local allowed = false
	deps.core.update(player, "Progression", function(p)
		local day = p.PvpDay
		if type(day) ~= "table" or day.Day ~= today then
			day = { Day = today, Paid = 0, Opponents = {} }
		end
		local against = day.Opponents[opponentId] or 0
		if day.Paid < limits.MaxPerDay and against < limits.MaxPerOpponentPerDay then
			day.Paid += 1
			day.Opponents[opponentId] = against + 1
			allowed = true
		end
		p.PvpDay = day
		return p
	end)
	return allowed
end

-- Cores for beating a boss again, up to the daily limit.
function Class._bossCores(self: any, player: any): number
	local deps: Deps = self._deps
	local config = deps.config.Pve
	local today = math.floor(deps.core.now() / DAY)
	local amount = 0
	deps.core.update(player, "Progression", function(p)
		local day = p.BossDay
		if type(day) ~= "table" or day.Day ~= today then
			day = { Day = today, Cores = 0 }
		end
		amount = math.clamp(config.RepeatBossCoresPerDay - day.Cores, 0, config.RepeatBossCores)
		day.Cores += amount
		p.BossDay = day
		return p
	end)
	return amount
end

function Class._pve(self: any, player: any, outcome: any): { [string]: number }
	local config = self._deps.config.Pve
	local declared = outcome.DeclaredRewards or {}
	local mult = if outcome.FirstClear then config.FirstClearMultiplier else 1
	self:_count(player, function(c)
		c.PveWins = (c.PveWins or 0) + 1
		if outcome.Boss then
			c.BossWins = (c.BossWins or 0) + 1
		end
	end)
	local cores = 0
	if outcome.FirstClear then
		cores = config.FirstClearCores[tostring(outcome.Level)] or 0
	elseif outcome.Boss then
		cores = self:_bossCores(player)
	end
	return {
		Scrap = math.floor((declared.Scrap or 0) * mult),
		Credits = self:_credits(player, (declared.Credits or 0) * mult + config.WinCredits),
		Cores = cores,
	}
end

-- Returns what to pay and the weekly points, or nil if this battle pays nothing.
function Class._pvp(self: any, player: any, outcome: any): (any?, number)
	if outcome.Forfeit and not outcome.Won then
		-- Walked out: no pay, and the streak ends.
		self:_count(player, function(c)
			c.Streak = 0
		end)
		return nil, 0
	end
	if not self:_takePvpSlot(player, tostring(outcome.OpponentUserId)) then
		self._deps.notify(player, { Type = "BattleReward", BattleId = outcome.BattleId, Rewards = {}, Limited = true })
		return nil, 0
	end
	local rates = self._deps.config.Pvp[outcome.Mode]
	local result = if outcome.Won then "Win" elseif outcome.Draw then "Draw" else "Loss"
	self:_count(player, function(c)
		if outcome.Won then
			c.PvpWins = (c.PvpWins or 0) + 1
			c.Streak = (c.Streak or 0) + 1
			c.BestStreak = math.max(c.BestStreak or 0, c.Streak)
		elseif not outcome.Draw then
			c.Streak = 0
		end
	end)
	return { Credits = self:_credits(player, rates[result]) }, rates[result .. "Points"]
end

-- The tutorial fight's reward, or nil when this account already had it.
function Class._firstFight(self: any, player: any): { [string]: number }?
	local core = self._deps.core
	if core.area(player, "Progression").FirstFight then
		return nil
	end
	core.update(player, "Progression", function(p)
		p.FirstFight = true
		return p
	end)
	return table.clone(self._deps.config.Tutorial)
end

function Class.OnBattle(self: any, player: any, outcome: any)
	local deps: Deps = self._deps
	local core = deps.core
	if type(outcome) ~= "table" or not core.isLoaded(player) then
		return
	end
	-- Combat reports each battle once per player; paying must not depend on that.
	if outcome.BattleId ~= nil then
		if self._last[player] == outcome.BattleId then
			return
		end
		self._last[player] = outcome.BattleId
	end

	local pay: any, points = nil, 0
	if outcome.Mode == "Pve" then
		if outcome.Won then
			pay = self:_pve(player, outcome)
		elseif not outcome.Draw then
			self:_count(player, function(c)
				c.PveLosses = (c.PveLosses or 0) + 1
			end)
		end
	elseif outcome.Mode == "Casual" then
		pay, points = self:_pvp(player, outcome)
	elseif outcome.Mode == "Tutorial" and outcome.Won then
		pay = self:_firstFight(player)
	end
	-- Every other mode (Private, Challenge, anything new) pays nothing until someone decides it should.
	if pay == nil then
		return
	end

	local paid: { [string]: number } = {}
	for currency, amount in pay do
		if amount > 0 and core.add(player, currency, amount, "Battle:" .. outcome.Mode) then
			paid[currency] = amount
		end
	end
	if outcome.Won and outcome.Mode ~= "Tutorial" then
		local tokens = deps.seasonBattle(player, outcome.Mode ~= "Pve")
		if tokens > 0 then
			paid.EventTokens = tokens
		end
	end
	if points > 0 then
		deps.addPoints(player, points)
	end
	local drop, dropErr = nil, nil
	if outcome.Mode == "Pve" and outcome.Won and outcome.Boss then
		drop, dropErr = self:_bossDrop(player, outcome.Level)
	end
	deps.notify(player, {
		Type = "BattleReward", BattleId = outcome.BattleId, Rewards = paid,
		Drop = drop, DropFull = if dropErr == "full" then true else nil,
	})
end

function Class.Forget(self: any, player: any)
	self._last[player] = nil
end

return { new = Class.new, Class = Class }
