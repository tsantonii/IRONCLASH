--!strict
--[[
	Config.Upgrades
	Owner: Person 4 (Economy and Progression)

	The upgrade shop: what each upgrade costs, when it unlocks and what the next level gives.
	Bought through Progression.UpgradeService, which saves levels in the `Upgrades` area.

	EFFECTS come from two places:
	  * Source = "Core": Person 1's Config.CoreUpgrades holds the max level and per-level value, and Core applies it.
	  * Source = "Progression": the numbers are here and Person 4's services apply them.

	Cost of going from level L to L + 1 = floor(BaseCost * Growth ^ L), in Currency.

	Fields:
	  Order         position in the shop
	  Unit          how Value reads: "Flat" (+3), "Percent" (0.05 = +5%), "Seconds" (-0.6 s)
	  Requires      optional { { Metric, Count } } (metrics: Progression.Metrics), all must be reached
	  MaxLevel, PerLevel   only for Source = "Progression"

	No upgrade may change the click interval (Config.Click, a security value) or robot stats in tournaments.
]]

local CoreUpgrades = require(script.Parent.CoreUpgrades) :: any

local Upgrades = {}

Upgrades.List = {
	ClickPower = {
		Order = 1, Source = "Core", DisplayName = "Click Power", Description = "More Scrap from every click.",
		Currency = "Scrap", BaseCost = 40, Growth = 1.12, Unit = "Flat",
	},
	CritChance = {
		Order = 2, Source = "Core", DisplayName = "Critical Click", Description = "Clicks land a critical more often.",
		Currency = "Scrap", BaseCost = 300, Growth = 1.45, Unit = "Percent",
	},
	CritPower = {
		Order = 3, Source = "Core", DisplayName = "Critical Power", Description = "Critical clicks pay more.",
		Currency = "Credits", BaseCost = 15, Growth = 1.3, Unit = "Percent",
	},
	ComboPower = {
		Order = 4, Source = "Progression", DisplayName = "Combo", Description = "Extra Scrap while a combo of 10 or more is running.",
		Currency = "Scrap", BaseCost = 400, Growth = 1.6, Unit = "Percent", MaxLevel = 10, PerLevel = 0.02,
	},
	OverchargePower = {
		Order = 5, Source = "Progression", DisplayName = "Overcharge", Description = "Extra Scrap while Overcharge is active.",
		Currency = "Credits", BaseCost = 40, Growth = 1.5, Unit = "Percent", MaxLevel = 10, PerLevel = 0.05,
	},
	ClickMultiplier = {
		Order = 6, Source = "Core", DisplayName = "Scrap Magnet", Description = "Multiplies all Scrap from welding.",
		Currency = "Credits", BaseCost = 20, Growth = 1.13, Unit = "Percent",
	},
	AutoScavenge = {
		Order = 7, Source = "Core", DisplayName = "Auto-Scavenger", Description = "Collects Scrap by itself every 5 seconds.",
		Currency = "Scrap", BaseCost = 100, Growth = 1.2, Unit = "Flat",
	},
	Luck = {
		Order = 8, Source = "Core", DisplayName = "Luck", Description = "Better odds for rare parts in every machine that uses luck.",
		Currency = "Credits", BaseCost = 40, Growth = 1.28, Unit = "Percent",
		Requires = { { Metric = "MachinesOpened", Count = 5 } },
	},
	MachineEfficiency = {
		Order = 9, Source = "Progression", DisplayName = "Machine Efficiency",
		Description = "Level 1 unlocks the production line, which opens a machine for you. Each level makes it faster.",
		Currency = "Scrap", BaseCost = 600, Growth = 1.35, Unit = "Seconds", MaxLevel = 20, PerLevel = 0.6,
		Requires = { { Metric = "MachinesOpened", Count = 5 } },
	},
	CreditBonus = {
		Order = 10, Source = "Progression", DisplayName = "Credit Bonus", Description = "More Credits from PvE and PvP battles.",
		Currency = "Credits", BaseCost = 60, Growth = 1.35, Unit = "Percent", MaxLevel = 20, PerLevel = 0.01,
		Requires = { { Metric = "BattleWins", Count = 3 } },
	},
	InventorySpace = {
		Order = 11, Source = "Core", DisplayName = "Storage", Description = "Room for more parts.",
		Currency = "Scrap", BaseCost = 500, Growth = 1.5, Unit = "Flat",
	},
	LoadoutSlots = {
		Order = 12, Source = "Core", DisplayName = "Robot Presets", Description = "Save one more robot.",
		Currency = "Credits", BaseCost = 100, Growth = 2.5, Unit = "Flat",
	},
	CollectionBonus = {
		Order = 13, Source = "Progression", DisplayName = "Collection Bonus",
		Description = "Extra Scrap from welding for every collection entry you have found.",
		Currency = "Cores", BaseCost = 2, Growth = 1.35, Unit = "Percent", MaxLevel = 10, PerLevel = 0.0005,
		Requires = { { Metric = "Finds", Count = 10 } },
	},
} :: { [string]: any }

-- Combo clicks needed before ComboPower counts (Config.Click.Combo.ClicksPerStep).
Upgrades.ComboMinimum = 10

-- The single per-level number in a Core upgrade definition, whatever Core calls it.
local function corePerLevel(def: any): number
	return def.PerLevel or def.ScrapPerLevel or def.ScrapPerTickPerLevel or 0
end

function Upgrades.maxLevel(id: string): number
	local def = Upgrades.List[id]
	if def == nil then
		return 0
	end
	if def.Source == "Core" then
		local core = CoreUpgrades[id]
		return if type(core) == "table" then core.MaxLevel else 0
	end
	return def.MaxLevel
end

-- Safe whole-number level from a saved `Upgrades` area.
function Upgrades.level(saved: any, id: string): number
	local raw = type(saved) == "table" and saved[id]
	if type(raw) ~= "number" or raw ~= raw then
		return 0
	end
	return math.clamp(math.floor(raw), 0, Upgrades.maxLevel(id))
end

-- What the upgrade gives in total at a level.
function Upgrades.value(id: string, level: number): number
	local def = Upgrades.List[id]
	if def == nil then
		return 0
	end
	local per = if def.Source == "Core" then corePerLevel(CoreUpgrades[id]) else def.PerLevel
	return level * per
end

-- Price of the next level, or nil at max level.
function Upgrades.cost(id: string, level: number): number?
	local def = Upgrades.List[id]
	if def == nil or level < 0 or level >= Upgrades.maxLevel(id) then
		return nil
	end
	return math.max(1, math.floor(def.BaseCost * def.Growth ^ level))
end

return Upgrades
