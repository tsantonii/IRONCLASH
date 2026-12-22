--!strict
--[[
	RngService
	Owner: Person 1 (Core)

	Every random outcome that affects inventory comes from here, using the pools
	in Config.LootPools and the math in Shared.Probability (the same math the client
	uses to display odds, so displayed odds always match real odds).

	Server API:
	  RngService.GetOdds(player?, poolId) -> Odds?
	      Odds = {
	          PoolId, Luck,                                  -- luck actually applied (1 if pool ignores luck)
	          Rarities = { [Rarity]: percent },              -- sums to 100
	          Items = { { DefinitionId, Rarity, Percent } }, -- every possible outcome; sums to 100
	          Pity = { { Rarity, Threshold } }?,             -- guarantees, shown to players too
	      }
	      player = nil gives base odds (luck 1).
	  RngService.RollRarity(player, poolId, pityCounters?) -> (rarity, pityTriggered: boolean)
	  RngService.RollDefinition(poolId, rarity) -> definitionId
	  RngService.NextPity(poolId, pityCounters, rolledRarity) -> new pityCounters
	  RngService.GetLuck(player, poolId?) -> number   (ModifierService luck, exposed here for convenience)
	  Odds and rolls for a pool use that pool's luck, one-machine boosts included.

	Machine openings (cost, pity persistence, granting) are done by MachineService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Rarities = require(Config.Rarities)
local Components = require(Config.Components)
local LuckConfig = require(Config.Luck)
local LimitedParts = require(Config.LimitedParts)
local Probability = require(ReplicatedStorage.Shared.Probability)

local Class = {}
Class.__index = Class

export type Deps = {
	modifiers: any, -- ModifierService instance (nil allowed in tests => luck 1)
	rng: Random,
	pools: { [string]: any }, -- Config.LootPools
	now: (() -> number)?, -- for rotating pools
	season: any?, -- SeasonState instance
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps }, Class)
end

function Class._pool(self: any, poolId: string): any
	local pool = self._deps.pools[poolId]
	if type(poolId) ~= "string" or pool == nil then
		error(`RngService: unknown pool "{tostring(poolId)}"`, 3)
	end
	return pool
end

-- poolId: the machine, so its one-machine bonuses count. nil = luck everywhere.
function Class.GetLuck(self: any, player: any, poolId: string?): number
	if player == nil or self._deps.modifiers == nil then
		return 1
	end
	return (self._deps.modifiers:GetLuck(player, poolId))
end

-- Luck-adjusted rarity weights for a pool.
function Class._weights(self: any, pool: any, luck: number): ({ [string]: number }, number)
	local base = pool.RarityWeights or Rarities.DefaultWeights
	local applied = if pool.LuckAllowed == false then 1 else luck
	return Probability.applyLuck(base, Rarities.Tiers, applied, LuckConfig.MaxLuck), Probability.clampLuck(applied, LuckConfig.MaxLuck)
end

-- The entries that can drop right now. Rotating pools (Rotation) offer only the featured limited parts or
-- the running season's parts. If nothing is featured (no season), all are listed so the odds still make
-- sense; MachineService keeps such a machine closed.
function Class._entries(self: any, pool: any): { any }
	local allowed: ((string) -> boolean)? = nil
	if pool.Rotation == "Limited" then
		local parts = LimitedParts.at(if self._deps.now then self._deps.now() else os.time()).Parts
		allowed = function(id)
			return table.find(parts, id) ~= nil
		end
	elseif pool.Rotation == "Season" then
		local season = self._deps.season and self._deps.season:Get()
		if season then
			allowed = function(id)
				local def = Components.Definitions[id]
				return def ~= nil and def.Season == season.Id
			end
		end
	end
	if allowed == nil then
		return pool.Entries
	end
	local entries = {}
	for _, entry in pool.Entries do
		if allowed(entry.DefinitionId) then
			table.insert(entries, entry)
		end
	end
	return if #entries > 0 then entries else pool.Entries
end

-- Entries of the pool that can drop at `rarity`.
function Class._eligible(self: any, pool: any, rarity: string): ({ [string]: number }, { string })
	local order = Rarities.Tiers[rarity].Order
	local weights, ids = {}, {}
	for _, entry in self:_entries(pool) do
		local def = Components.Definitions[entry.DefinitionId]
		if def and order >= Rarities.Tiers[def.MinRarity].Order and order <= Rarities.Tiers[def.MaxRarity].Order and entry.Weight > 0 then
			if weights[entry.DefinitionId] == nil then
				table.insert(ids, entry.DefinitionId)
			end
			weights[entry.DefinitionId] = (weights[entry.DefinitionId] or 0) + entry.Weight
		end
	end
	return weights, ids
end

function Class.GetOdds(self: any, player: any, poolId: string): any
	local pool = self._deps.pools[poolId]
	if type(poolId) ~= "string" or pool == nil then
		return nil
	end
	local weights, luck = self:_weights(pool, self:GetLuck(player, poolId))
	local probs = Probability.normalize(weights, Rarities.Order)
	local items = {}
	for _, rarity in Rarities.Order do
		local p = probs[rarity] or 0
		if p > 0 then
			local entryWeights, ids = self:_eligible(pool, rarity)
			local entryProbs = Probability.normalize(entryWeights, ids)
			for _, id in ids do
				table.insert(items, { DefinitionId = id, Rarity = rarity, Percent = p * entryProbs[id] * 100 })
			end
		end
	end
	return {
		PoolId = poolId,
		Luck = luck,
		Rarities = Probability.toPercent(probs),
		Items = items,
		Pity = pool.Pity,
	}
end

-- Which minimum rarity (Order) is guaranteed on this open, or nil.
function Class._pityFloor(self: any, pool: any, counters: { [string]: number }?): number?
	if pool.Pity == nil or counters == nil then
		return nil
	end
	local floor: number? = nil
	for _, rule in pool.Pity do
		local count = counters[rule.Rarity] or 0
		if type(count) == "number" and count >= rule.Threshold - 1 then
			local order = Rarities.Tiers[rule.Rarity].Order
			if floor == nil or order > floor then
				floor = order
			end
		end
	end
	return floor
end

function Class.RollRarity(self: any, player: any, poolId: string, pityCounters: { [string]: number }?): (string, boolean)
	local pool = self:_pool(poolId)
	local weights = self:_weights(pool, self:GetLuck(player, poolId))
	local floor = self:_pityFloor(pool, pityCounters)
	if floor then
		local guaranteed = Probability.atLeast(weights, Rarities.Tiers, floor)
		local any = false
		for _, w in guaranteed do
			if w > 0 then
				any = true
				break
			end
		end
		if any then
			return Probability.pick(guaranteed, Rarities.Order, self._deps.rng), true
		end
	end
	return Probability.pick(weights, Rarities.Order, self._deps.rng), false
end

function Class.RollDefinition(self: any, poolId: string, rarity: string): string
	local pool = self:_pool(poolId)
	local weights, ids = self:_eligible(pool, rarity)
	assert(#ids > 0, `RngService: pool {poolId} has no definition for {rarity}`)
	return Probability.pick(weights, ids, self._deps.rng)
end

function Class.NextPity(self: any, poolId: string, counters: { [string]: number }?, rolledRarity: string): { [string]: number }
	local pool = self:_pool(poolId)
	local result = {}
	if pool.Pity == nil then
		return result
	end
	local rolledOrder = Rarities.Tiers[rolledRarity].Order
	for _, rule in pool.Pity do
		local old = if counters and type(counters[rule.Rarity]) == "number" then counters[rule.Rarity] else 0
		result[rule.Rarity] = if rolledOrder >= Rarities.Tiers[rule.Rarity].Order then 0 else old + 1
	end
	return result
end

--------------------------------------------------------------------------------

local RngService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().rng
end

function RngService.GetOdds(player: Player?, poolId: string)
	return shared():GetOdds(player, poolId)
end
function RngService.RollRarity(player: Player, poolId: string, pityCounters: { [string]: number }?)
	return shared():RollRarity(player, poolId, pityCounters)
end
function RngService.RollDefinition(poolId: string, rarity: string)
	return shared():RollDefinition(poolId, rarity)
end
function RngService.GetLuck(player: Player, poolId: string?)
	return shared():GetLuck(player, poolId)
end

return RngService
