--!strict
--[[
	UpgradeService
	Owner: Person 4 (Economy and Progression). Prices and effects: Config.Upgrades.

	  service:GetShop(player) -> { item }?       sorted for the UI; nil until data has loaded
	      item = { Id, DisplayName, Description, Unit, Level, MaxLevel, Value, NextValue?, Currency, Cost?,
	               Unlocked, Requires, CanAfford }
	  service:Buy(player, id, currentLevel) -> ({ Id, Level }?, err?)
	      currentLevel is the level the player was looking at. It is only compared, never trusted: a double
	      click or a stale screen can't buy a second, dearer level by accident.
	      err = "not_loaded" | "bad_upgrade" | "stale" | "max_level" | "locked" | "insufficient" | "failed"
	  service:Level(player, id) -> number
	  service:ClickMultiplier(player) / :ClickBonus(player)   for the ClickScrap modifier source (no yields)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Upgrades = require(ReplicatedStorage.Config.Upgrades) :: any
local Metrics = require(script.Parent.Metrics)

local Class = {}
Class.__index = Class

function Class.new(core: any)
	local order = {}
	for id in Upgrades.List do
		table.insert(order, id)
	end
	table.sort(order, function(a, b)
		return Upgrades.List[a].Order < Upgrades.List[b].Order
	end)
	return setmetatable({
		_core = core,
		_order = order,
		_cache = {} :: { [any]: any }, -- [player] = { Upgrades?, Finds? }; read on every click, so not re-copied each time
	}, Class)
end

function Class._cached(self: any, player: any): any
	local c = self._cache[player]
	if c == nil then
		c = {}
		self._cache[player] = c
	end
	return c
end

-- Call when a data area changes.
function Class.Invalidate(self: any, player: any, area: string)
	local c = self._cache[player]
	if c then
		if area == "Upgrades" then
			c.Upgrades = nil
		elseif area == "Collection" then
			c.Finds = nil
		end
	end
end

function Class.Forget(self: any, player: any)
	self._cache[player] = nil
end

function Class.Level(self: any, player: any, id: string): number
	local c = self:_cached(player)
	if c.Upgrades == nil then
		local saved = self._core.area(player, "Upgrades")
		if saved == nil then
			return 0 -- not loaded yet: don't remember that
		end
		c.Upgrades = saved
	end
	return Upgrades.level(c.Upgrades, id)
end

-- Combo and Overcharge: multiplies click Scrap while they run (Core reports their state).
function Class.ClickMultiplier(self: any, player: any): number
	local combo, overcharge = self:Level(player, "ComboPower"), self:Level(player, "OverchargePower")
	if combo == 0 and overcharge == 0 then
		return 1
	end
	local state = self._core.clickState(player)
	local mult = 1
	if state then
		if state.Combo >= Upgrades.ComboMinimum then
			mult *= 1 + Upgrades.value("ComboPower", combo)
		end
		if state.OverchargeActive then
			mult *= 1 + Upgrades.value("OverchargePower", overcharge)
		end
	end
	return mult
end

-- Collection Bonus: additive click Scrap per collection entry found.
function Class.ClickBonus(self: any, player: any): number
	local level = self:Level(player, "CollectionBonus")
	if level == 0 then
		return 0
	end
	local c = self:_cached(player)
	if c.Finds == nil then
		c.Finds = Metrics.reader(self._core, player)("Finds")
	end
	return Upgrades.value("CollectionBonus", level) * c.Finds
end

function Class.GetShop(self: any, player: any): { any }?
	local core = self._core
	if not core.isLoaded(player) then
		return nil
	end
	local read = Metrics.reader(core, player)
	local saved = core.area(player, "Upgrades")
	local shop = {}
	for _, id in self._order do
		local def = Upgrades.List[id]
		local level = Upgrades.level(saved, id)
		local cost = Upgrades.cost(id, level)
		local unlocked, progress = Metrics.requirements(read, def.Requires)
		table.insert(shop, {
			Id = id,
			DisplayName = def.DisplayName,
			Description = def.Description,
			Unit = def.Unit,
			Level = level,
			MaxLevel = Upgrades.maxLevel(id),
			Value = Upgrades.value(id, level),
			NextValue = if cost then Upgrades.value(id, level + 1) else nil,
			Currency = def.Currency,
			Cost = cost,
			Unlocked = unlocked,
			Requires = progress,
			CanAfford = cost ~= nil and core.canAfford(player, def.Currency, cost),
		})
	end
	return shop
end

function Class.Buy(self: any, player: any, id: string, currentLevel: number): (any?, string?)
	local core = self._core
	if not core.isLoaded(player) then
		return nil, "not_loaded"
	end
	local def = if type(id) == "string" then Upgrades.List[id] else nil
	if def == nil then
		return nil, "bad_upgrade"
	end
	local level = Upgrades.level(core.area(player, "Upgrades"), id)
	if currentLevel ~= level then
		return nil, "stale"
	end
	local cost = Upgrades.cost(id, level)
	if cost == nil then
		return nil, "max_level"
	end
	if not Metrics.requirements(Metrics.reader(core, player), def.Requires) then
		return nil, "locked"
	end
	local ok, err = core.purchase(player, def.Currency, cost, "Upgrade:" .. id, "Upgrades", function(upgrades)
		upgrades[id] = level + 1
		return upgrades
	end)
	if not ok then
		return nil, if err == "insufficient" or err == "not_loaded" then err else "failed"
	end
	return { Id = id, Level = level + 1 }, nil
end

return { new = Class.new, Class = Class }
