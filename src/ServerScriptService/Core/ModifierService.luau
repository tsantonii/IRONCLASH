--!strict
--[[
	ModifierService
	Owner: Person 1 (Core)

	The ONE place that combines upgrades, timed boosts, collection progress,
	event/weather modifiers and registered sources into the numbers the server uses.
	No other script should compute luck or click multipliers itself.

	  ModifierService.GetLuck(player, poolId?) -> (luck: number, breakdown)
	      luck = clamp((1 + additive) * multipliers, 1, Config.Luck.MaxLuck)
	      poolId = a machine (Config.LootPools id): adds that machine's own boosts, event modifiers and
	      source bonuses. nil = the luck that applies at every machine. Machines always pass their pool.
	  ModifierService.GetClick(player) -> { BaseScrap, Multiplier, CritChance, CritMultiplier }
	      Multiplier = (1 + additive) * multipliers * (1 + the welding station's Bonus). The station multiplies the
	      whole, so "x5" on its screen means five times the Scrap whatever else the player has.
	  ModifierService.GetMutationChanceMultiplier(player, poolId?) -> number
	  ModifierService.GetAutoScavengePerTick(player, permanentOnly?) -> number (scrap per tick, before rounding)
	      permanentOnly = true leaves out timed boosts and event modifiers.
	  ModifierService.RegisterSource(name, fn(player, kind, poolId?) -> (add: number?, mult: number?))
	      For game passes and other permanent bonuses (Person 4). fn must not yield.
	      poolId is the machine being rolled (nil when not at a machine): return a bonus only for
	      that pool to make a one-machine bonus. Existing two-argument sources keep working.
	      Results are clamped to Config.Inventory.ModifierLimits; errors are ignored and logged.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local LuckConfig = require(Config.Luck)
local ClickConfig = require(Config.Click)
local CoreUpgrades = require(Config.CoreUpgrades)
local InventoryConfig = require(Config.Inventory)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	events: any, -- EventModifierService instance
	boosts: any, -- BoostService instance
	log: (string) -> (),
	clickConfig: any?, -- defaults to Config.Click (must be the same table ClickService uses)
	stationBonus: ((player: any) -> number)?, -- StationService's GetBonus
}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _sources = {} :: { [string]: any } }, Class)
end

function Class.RegisterSource(self: any, name: string, fn: (any, string, string?) -> (number?, number?))
	assert(type(name) == "string" and type(fn) == "function", "RegisterSource(name, fn)")
	self._sources[name] = fn
end

-- Sum of registered sources for a kind: (add, mult), each clamped to the kind's limits.
-- poolId (the machine being rolled, or nil) is passed on so a source can give one machine more.
function Class._sourceTotals(self: any, player: any, kind: string, poolId: string?): (number, number)
	local limits = InventoryConfig.ModifierLimits[kind]
	local add, mult = 0, 1
	for name, fn in self._sources do
		local ok, a, m = pcall(fn, player, kind, poolId)
		if not ok then
			self._deps.log(`[ModifierService] source {name} errored: {tostring(a)}`)
		else
			if isFinite(a) then
				add += math.clamp(a :: number, 0, limits.Add)
			end
			if isFinite(m) then
				mult *= math.clamp(m :: number, 0, limits.Multiply)
			end
		end
	end
	return add, mult
end

function Class._upgrades(self: any, player: any): any
	return self._deps.data:_peek(player, "Upgrades") or {}
end

-- poolId: the machine being rolled. Adds that machine's own boosts, event modifiers and sources;
-- nil gives the luck that applies everywhere.
function Class.GetLuck(self: any, player: any, poolId: string?): (number, { [string]: any })
	local upgrades = self:_upgrades(player)
	local upgradeBonus = CoreUpgrades.level(upgrades, "Luck") * CoreUpgrades.Luck.PerLevel
	local boostBonus = self._deps.boosts:Aggregate(player, "Luck", poolId)

	local discovered = 0
	local collection = self._deps.data:_peek(player, "Collection")
	if collection and type(collection.Discovered) == "table" then
		for _ in collection.Discovered do
			discovered += 1
		end
	end
	local collectionBonus = math.min(discovered * LuckConfig.Collection.PerDiscovery, LuckConfig.Collection.MaxBonus)

	local eventAdd, eventMult = self._deps.events:Aggregate("Luck", poolId)
	local sourceAdd, sourceMult = self:_sourceTotals(player, "Luck", poolId)

	local raw = (1 + upgradeBonus + boostBonus + collectionBonus + eventAdd + sourceAdd) * eventMult * sourceMult
	local luck = math.clamp(if isFinite(raw) then raw else 1, 1, LuckConfig.MaxLuck)
	return luck,
		{
			Upgrades = upgradeBonus,
			Boosts = boostBonus,
			Collection = collectionBonus,
			EventsAdd = eventAdd,
			EventsMultiply = eventMult,
			SourcesAdd = sourceAdd,
			SourcesMultiply = sourceMult,
			Total = luck,
			PoolId = poolId, -- nil = luck everywhere (one-machine bonuses left out)
		}
end

function Class.GetClick(self: any, player: any): { BaseScrap: number, Multiplier: number, CritChance: number, CritMultiplier: number }
	local ClickConfig = self._deps.clickConfig or ClickConfig
	local upgrades = self:_upgrades(player)
	local base = ClickConfig.BaseScrap +CoreUpgrades.level(upgrades, "ClickPower") * CoreUpgrades.ClickPower.ScrapPerLevel

	local eventAdd, eventMult = self._deps.events:Aggregate("ClickScrap")
	local sourceAdd, sourceMult = self:_sourceTotals(player, "ClickScrap")
	local station = if self._deps.stationBonus then self._deps.stationBonus(player) else 0
	local multiplier = (
		1
		+ CoreUpgrades.level(upgrades, "ClickMultiplier") * CoreUpgrades.ClickMultiplier.PerLevel
		+ self._deps.boosts:Aggregate(player, "ClickScrap")
		+ eventAdd
		+ sourceAdd
	)
		* eventMult
		* sourceMult
		* (1 + station)

	local critChance = math.min(
		ClickConfig.Crit.BaseChance + CoreUpgrades.level(upgrades, "CritChance") * CoreUpgrades.CritChance.PerLevel,
		ClickConfig.Crit.MaxChance
	)
	local critMultiplier = ClickConfig.Crit.BaseMultiplier + CoreUpgrades.level(upgrades, "CritPower") * CoreUpgrades.CritPower.PerLevel

	return {
		BaseScrap = base,
		Multiplier = if isFinite(multiplier) and multiplier > 0 then multiplier else 1,
		CritChance = critChance,
		CritMultiplier = critMultiplier,
	}
end

function Class.GetMutationChanceMultiplier(self: any, player: any, poolId: string?): number
	local eventAdd, eventMult = self._deps.events:Aggregate("MutationChance", poolId)
	local sourceAdd, sourceMult = self:_sourceTotals(player, "MutationChance", poolId)
	local m = (1 + self._deps.boosts:Aggregate(player, "MutationChance", poolId) + eventAdd + sourceAdd) * eventMult * sourceMult
	return if isFinite(m) and m > 0 then m else 1
end

-- How much more likely special variants are (season looks, Chrome, Neon...): seasonal weather and events.
function Class.GetVariantChanceMultiplier(self: any, player: any, poolId: string?): number
	local eventAdd, eventMult = self._deps.events:Aggregate("VariantChance", poolId)
	local sourceAdd, sourceMult = self:_sourceTotals(player, "VariantChance", poolId)
	local m = (1 + self._deps.boosts:Aggregate(player, "VariantChance", poolId) + eventAdd + sourceAdd) * eventMult * sourceMult
	return if isFinite(m) and m > 0 then m else 1
end

-- permanentOnly: leave out timed boosts and event modifiers (used for offline earnings,
-- so a boost or event active at join time can't multiply hours of absence).
function Class.GetAutoScavengePerTick(self: any, player: any, permanentOnly: boolean?): number
	local level = CoreUpgrades.level(self:_upgrades(player), "AutoScavenge")
	if level == 0 then
		return 0
	end
	local eventAdd, eventMult, boostAdd = 0, 1, 0
	if permanentOnly ~= true then
		eventAdd, eventMult = self._deps.events:Aggregate("AutoScavenge")
		boostAdd = self._deps.boosts:Aggregate(player, "AutoScavenge")
	end
	local sourceAdd, sourceMult = self:_sourceTotals(player, "AutoScavenge")
	local mult = (1 + boostAdd + eventAdd + sourceAdd) * eventMult * sourceMult
	local perTick = level * CoreUpgrades.AutoScavenge.ScrapPerTickPerLevel * mult
	return if isFinite(perTick) and perTick > 0 then perTick else 0
end

--------------------------------------------------------------------------------

local ModifierService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().modifiers
end

function ModifierService.GetLuck(player: Player, poolId: string?)
	return shared():GetLuck(player, poolId)
end
function ModifierService.GetClick(player: Player)
	return shared():GetClick(player)
end
function ModifierService.GetMutationChanceMultiplier(player: Player, poolId: string?)
	return shared():GetMutationChanceMultiplier(player, poolId)
end
function ModifierService.GetVariantChanceMultiplier(player: Player, poolId: string?)
	return shared():GetVariantChanceMultiplier(player, poolId)
end
function ModifierService.GetAutoScavengePerTick(player: Player, permanentOnly: boolean?)
	return shared():GetAutoScavengePerTick(player, permanentOnly)
end
function ModifierService.RegisterSource(name: string, fn: (Player, string, string?) -> (number?, number?))
	shared():RegisterSource(name, fn)
end

return ModifierService
