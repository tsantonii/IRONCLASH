--!strict
--[[
	PartMath
	Owner: Person 1 (Core). Safe on client and server.

	The formulas for part condition, upgrades, salvage/sell values and discovery
	rewards (numbers in Config.PartEconomy). The server uses exactly these, so a UI
	that calls them shows players the real numbers.

	  PartMath.conditionMultiplier(condition) -> number      stat multiplier for a condition (1..100)
	  PartMath.conditionLabel(condition) -> string           "Pristine", "Good", "Used", "Worn", "Battered"
	  PartMath.levelMultiplier(level) -> number              stat multiplier for an upgrade level
	  PartMath.upgradedStat(rolled, level) -> number         a stat after upgrades, rounded like saved stats
	  PartMath.upgradeCost(rarity, level) -> number?         Credits to go from level to level + 1 (nil at max)
	  PartMath.upgradeSpent(rarity, level) -> number         Credits spent reaching `level` from 0
	  PartMath.repairCost(rarity, condition) -> number?      Scrap for one repair (nil when it can't get better)
	  PartMath.repairedCondition(condition) -> number        the condition after one repair
	  PartMath.salvageValue(component) -> number             Scrap for salvaging it
	  PartMath.salvageOnly(component) -> boolean             true = from a machine whose parts aren't bought back (Scrap Heap)
	  PartMath.sellValue(component) -> number                Credits for selling it (includes the upgrade refund);
	                                                         0 = it can't be sold, only salvaged
	  PartMath.discoveryReward(rarity) -> number             Credits for a first find at that rarity
	  PartMath.round(x) -> number                            stat rounding (Components.STAT_DECIMALS)
]]

local Config = script.Parent.Parent.Config
local PartEconomy = require(Config.PartEconomy)
local Components = require(Config.Components)
local LootPools = require(Config.LootPools) :: any

local PartMath = {}

local SCALE = 10 ^ Components.STAT_DECIMALS

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function PartMath.round(x: number): number
	return math.floor(x * SCALE + 0.5) / SCALE
end

function PartMath.conditionMultiplier(condition: number): number
	local C = PartEconomy.Condition
	return 1 + (condition - C.Neutral) * C.PerPoint
end

function PartMath.conditionLabel(condition: number): string
	for _, label in PartEconomy.Condition.Labels do
		if condition >= label.Min then
			return label.Name
		end
	end
	local labels = PartEconomy.Condition.Labels
	return labels[#labels].Name
end

function PartMath.levelMultiplier(level: number): number
	return 1 + level * PartEconomy.Upgrade.StatBonusPerLevel
end

function PartMath.upgradedStat(rolled: number, level: number): number
	return PartMath.round(rolled * PartMath.levelMultiplier(level))
end

function PartMath.upgradeCost(rarity: string, level: number): number?
	local U = PartEconomy.Upgrade
	if level >= U.MaxLevel then
		return nil
	end
	local mult = U.RarityCost[rarity] or 1
	return math.max(1, math.floor(U.BaseCost * mult * U.CostGrowth ^ level + 0.5))
end

function PartMath.upgradeSpent(rarity: string, level: number): number
	local total = 0
	for l = 0, math.min(level, PartEconomy.Upgrade.MaxLevel) - 1 do
		total += PartMath.upgradeCost(rarity, l) or 0
	end
	return total
end

function PartMath.repairedCondition(condition: number): number
	local R = PartEconomy.Repair
	return math.max(condition, math.min(condition + R.Points, R.MaxCondition))
end

function PartMath.repairCost(rarity: string, condition: number): number?
	local R = PartEconomy.Repair
	if condition >= R.MaxCondition then
		return nil
	end
	local base = PartEconomy.Value.Salvage[rarity] or 0
	return math.max(1, math.floor(base * R.CostFactor * (0.5 + condition / 100) + 0.5))
end

-- Value multiplier from a part's condition, roll quality and mutation (finish).
function PartMath.valueFactor(component: any): number
	local V = PartEconomy.Value
	local condition = if isFinite(component.Condition) then component.Condition else PartEconomy.Condition.Neutral
	local quality = if isFinite(component.Quality) then component.Quality else 0.5
	local mutation = if component.Mutation ~= nil and component.Mutation ~= "None" then V.MutationBonus else 1
	return (V.ConditionBase + V.ConditionPerPercent * condition) * (V.QualityBase + V.QualitySpan * quality) * mutation
end

function PartMath.salvageValue(component: any): number
	local base = PartEconomy.Value.Salvage[component.Rarity] or 0
	return math.max(1, math.floor(base * PartMath.valueFactor(component) + 0.5))
end

-- SourceId names the machine a part came from, and a trade keeps it for these parts (InventoryService).
function PartMath.salvageOnly(component: any): boolean
	local pool = LootPools[component.SourceId or ""]
	return pool ~= nil and pool.SalvageOnly == true
end

function PartMath.sellValue(component: any): number
	local base = PartEconomy.Value.Sell[component.Rarity] or 0
	local level = if isFinite(component.Level) then component.Level else 0
	local refund = math.floor(PartMath.upgradeSpent(component.Rarity, level) * PartEconomy.Value.UpgradeRefund)
	if PartMath.salvageOnly(component) then
		return refund -- Credits spent on upgrades still come back
	end
	return math.max(1, math.floor(base * PartMath.valueFactor(component) + 0.5)) + refund
end

function PartMath.discoveryReward(rarity: string): number
	return PartEconomy.Discovery.Reward[rarity] or 0
end

return PartMath
