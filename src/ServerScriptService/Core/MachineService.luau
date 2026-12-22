--!strict
--[[
	MachineService
	Owner: Person 1 (Core). Machine unlocks/progression: Person 4 (via SetUnlockCheck). Machine visuals: Person 3.

	Opens a machine (loot pool) for a player, entirely on the server:
	  1. pool exists and is enabled; player data loaded
	  2. unlock check (Person 4's rule) passes
	  3. paid random pools: PolicyService restriction check (fail closed)
	  4. inventory has space and the player can afford Cost
	  5. roll rarity (luck + pity), definition, stats, mutation, variant, serial
	  6. charge, grant, update pity and stats, with no yields in between

	Server API:
	  MachineService.OpenMachine(player, poolId) -> (result?, err?)
	      result = { Component, IsNewDiscovery: boolean, DiscoveryReward: number, PityTriggered: boolean }
	      DiscoveryReward: Credits already paid for the player's first find of this part at this rarity.
	      err = "bad_pool" | "disabled" | "not_loaded" | "machine_locked" | "restricted"
	            | "full" | "insufficient" | "sold_out" | "unavailable"
	  MachineService.OpenMany(player, poolId, count) -> (results, err?)
	      Opens up to count, one after the other, each with its own full checks, odds and pity. Stops at the
	      first failure: results holds what was opened (and paid for), err why it stopped (nil = all of them).
	  MachineService.SetUnlockCheck(fn(player, poolId) -> boolean)   (Person 4; must not yield)

	Client: remote Core_OpenMachine(poolId). The client never sends cost, rarity or results.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rarities = require(ReplicatedStorage.Config.Rarities)
local Components = require(ReplicatedStorage.Config.Components)
local MachineBatch = require(ReplicatedStorage.Config.MachineBatch)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	pools: { [string]: any },
	rng: any, -- RngService instance
	factory: any,
	inventory: any,
	currency: any,
	serials: any,
	policy: any,
	modifiers: any,
	season: any?, -- SeasonState instance
	log: (string) -> (),
}

local function frozen(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = frozen(v)
	end
	return table.freeze(copy)
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _unlockCheck = nil :: any }, Class)
end

function Class.SetUnlockCheck(self: any, fn: (any, string) -> boolean)
	assert(type(fn) == "function", "SetUnlockCheck(fn)")
	self._unlockCheck = fn
end

function Class.OpenMachine(self: any, player: any, poolId: string): (any?, string?)
	local deps: Deps = self._deps
	local pool = if type(poolId) == "string" then deps.pools[poolId] else nil
	if pool == nil then
		return nil, "bad_pool"
	end
	if pool.Enabled == false then
		return nil, "disabled"
	end
	local season = deps.season and deps.season:Get()
	if pool.Rotation == "Season" and season == nil then
		return nil, "disabled"
	end
	if not deps.data:IsLoaded(player) then
		return nil, "not_loaded"
	end
	if self._unlockCheck then
		local ok, unlocked = pcall(self._unlockCheck, player, poolId)
		if not ok then
			deps.log(`[MachineService] unlock check errored: {tostring(unlocked)}`)
			return nil, "machine_locked"
		end
		if unlocked ~= true then
			return nil, "machine_locked"
		end
	end
	if pool.PaidRandom and deps.policy:IsRestricted(player) then -- may yield (first call)
		return nil, "restricted"
	end
	local cost = pool.Cost
	if not deps.inventory:HasSpace(player, 1) then
		return nil, "full"
	end
	if not deps.currency:CanAfford(player, cost.Currency, cost.Amount) then
		return nil, "insufficient"
	end

	local rngArea = deps.data:_peek(player, "Rng")
	local pityCounters = rngArea and rngArea.Pity[poolId]
	local rarity, pityTriggered = deps.rng:RollRarity(player, poolId, pityCounters)
	local definitionId = deps.rng:RollDefinition(poolId, rarity)
	local definition = Components.Definitions[definitionId]

	local serial: number? = nil
	if Rarities.Tiers[rarity].Serialized or definition.EditionCap then
		local err
		serial, err = deps.serials:Next(definitionId, definition.EditionCap) -- yields
		if serial == nil then
			return nil, err
		end
		if not deps.data:IsLoaded(player) then
			return nil, "not_loaded"
		end
	end

	local component = deps.factory:Create(definitionId, rarity, {
		Source = "Machine",
		SourceId = poolId,
		PaidRandom = pool.PaidRandom == true,
		Luck = deps.modifiers:GetLuck(player, poolId),
		MutationChanceMultiplier = deps.modifiers:GetMutationChanceMultiplier(player, poolId),
		VariantMultiplier = deps.modifiers:GetVariantChanceMultiplier(player, poolId),
		EventVariant = deps.season and deps.season:EventVariant(),
		Tag = if definition.Season and season then season.Tag elseif definition.Limited then "Limited" else nil,
		Serial = serial,
	})

	---------------------------------------------------------------- no yields below
	local spent, spendErr = deps.currency:Spend(player, cost.Currency, cost.Amount, "Machine:" .. poolId)
	if not spent then
		return nil, spendErr
	end
	local inserted, insertResult, discoveryReward = deps.inventory:_insert(player, component)
	if not inserted then
		deps.currency:Add(player, cost.Currency, cost.Amount, "Refund:Machine:" .. poolId)
		return nil, insertResult
	end
	local nextPity = deps.rng:NextPity(poolId, pityCounters, rarity)
	deps.data:Update(player, "Rng", function(r)
		r.Pity[poolId] = nextPity
		return r
	end)
	deps.data:Update(player, "Stats", function(stats)
		stats.MachinesOpened = (stats.MachinesOpened or 0) + 1
		return stats
	end)
	return {
		Component = frozen(component),
		IsNewDiscovery = insertResult,
		DiscoveryReward = discoveryReward, -- Credits for a first find at this rarity (0 if not new)
		PityTriggered = pityTriggered,
	}, nil
end

function Class.OpenMany(self: any, player: any, poolId: string, count: number): ({ any }, string?)
	local results = {}
	for _ = 1, math.clamp(math.floor(count), 1, MachineBatch.Max) do
		local opened, err = self:OpenMachine(player, poolId)
		if opened == nil then
			return results, err
		end
		table.insert(results, opened)
	end
	return results, nil
end

--------------------------------------------------------------------------------

local MachineService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().machines
end

function MachineService.OpenMachine(player: Player, poolId: string)
	return shared():OpenMachine(player, poolId)
end
function MachineService.SetUnlockCheck(fn: (Player, string) -> boolean)
	shared():SetUnlockCheck(fn)
end

return MachineService
