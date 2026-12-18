--!strict
--[[
	CoreUpgrades
	Owner: Person 1 (Core) for EFFECTS. Prices, unlock order and purchase flow: Person 4.

	Levels live in player data `Upgrades` = { [UpgradeId] = level } (written by Person 4
	through CurrencyService.Purchase). Core reads them here. Levels are clamped to
	[0, MaxLevel] and floored, so bad data can never create impossible values.

	No upgrade may change the click interval. That is a security value (Config.Click).
]]

local CoreUpgrades = {
	ClickPower = { MaxLevel = 100, ScrapPerLevel = 1 }, -- + base scrap per click
	ClickMultiplier = { MaxLevel = 50, PerLevel = 0.05 }, -- + x0.05 click reward per level
	CritChance = { MaxLevel = 20, PerLevel = 0.01 }, -- + 1% crit chance per level
	CritPower = { MaxLevel = 20, PerLevel = 0.1 }, -- + x0.1 crit multiplier per level
	Luck = { MaxLevel = 25, PerLevel = 0.04 }, -- + 0.04 additive luck per level
	AutoScavenge = { MaxLevel = 50, ScrapPerTickPerLevel = 1 }, -- scrap per auto tick
	LoadoutSlots = { MaxLevel = 4, PerLevel = 1 }, -- extra saved loadouts
	InventorySpace = { MaxLevel = 20, PerLevel = 100 }, -- extra component capacity
}

-- Returns a safe integer level for an upgrade from a (possibly bad) stored value.
function CoreUpgrades.level(upgrades: any, id: string): number
	local def = CoreUpgrades[id]
	if type(def) ~= "table" or type(upgrades) ~= "table" then
		return 0
	end
	local raw = upgrades[id]
	if type(raw) ~= "number" or raw ~= raw then
		return 0
	end
	return math.clamp(math.floor(raw), 0, def.MaxLevel)
end

return CoreUpgrades
