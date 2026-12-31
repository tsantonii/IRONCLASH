--!strict
--[[
	InventoryService
	Owner: Person 1 (Core)

	The only code that adds or removes owned components (`Inventory` area) and
	records discoveries (`Collection` area). All grants are generated on the server.

	Server API:
	  InventoryService.GetComponents(player) -> { [Uid]: ComponentInstance }?   (read-only)
	  InventoryService.GetComponent(player, uid) -> ComponentInstance?           (read-only)
	  InventoryService.Owns(player, uid) -> boolean
	  InventoryService.Count(player) -> number
	  InventoryService.Capacity(player) -> number   (base + upgrades + live bonus)
	  InventoryService.SetBonusCapacity(player, source, amount) -> (ok, err?)
	      Live extra space from one source, e.g. SetBonusCapacity(p, "Pass:Storage", 500). Not saved: set it
	      while the benefit applies and 0 when it ends. All sources together are capped by
	      Config.Inventory.MaxBonus.Capacity. Losing it never removes parts; the player just can't add more.
	      Errors: "bad_kind", "bad_source", "bad_amount".
	  InventoryService.GrantSpecific(player, definitionId, rarity, source, opts?) -> (ComponentInstance?, isNewOrErr, discoveryReward?)
	      For rewards/events (Person 4, Person 3): a specific definition at a specific rarity.
	      opts = { SourceId: string?, Mutation: string?, Condition: number?, Variant: string?, Tag: string?,
	               Lucky: boolean? }. YIELDS if the item is serialized.
	      Lucky = true rolls it like a machine would: the player's luck, mutation and special-variant boosts
	      (events and weather included) and the season's variant all count. Boss drops use this.
	      discoveryReward = Credits paid because this was the player's first part of that
	      definition at that rarity (0 if not new; see Config.PartEconomy.Discovery).
	  InventoryService.RemoveComponent(player, uid, reason) -> (ok, err?)
	      Refuses locked or equipped components. For anything that destroys a part without paying for it.
	  InventoryService.UpgradeComponent(player, uid) -> (ok, ComponentInstance | err)
	      Raises the part's Level by one for PartMath.upgradeCost Credits. Stats grow by
	      Config.PartEconomy.Upgrade.StatBonusPerLevel per level. Locked and equipped parts can be upgraded.
	  InventoryService.SalvageComponents(player, uids) -> (ok, { Scrap, Count } | err)
	  InventoryService.SellComponents(player, uids) -> (ok, { Credits, Count } | err)
	      Destroy up to PartEconomy.Value.MaxBatch parts for Scrap / Credits (PartMath values).
	      All or nothing: if any part is locked, equipped or not owned, nothing happens.
	      Parts that can't be sold (sellValue 0: from the Scrap Heap) are never destroyed by selling: the rest of
	      the batch is sold and Count says how many. "salvage_only" when none of them can be sold.
	  InventoryService.SetLocked(player, uid, locked) -> (ok, err?)
	  InventoryService.TransferComponent(fromPlayer, toPlayer, uid, reason, opts?) -> (ok, err?)
	      For trading (Person 4). Refuses locked/equipped items and, unless
	      opts.AllowPaidRandom is true, items from paid random sources (check
	      PaidRandomPolicy.IsPaidTradingAllowed for BOTH players before passing it).
	  InventoryService.TakeOut(player, uid, reason, opts?) -> (ok, ComponentInstance | err)
	  InventoryService.PutBack(player, component, reason, opts?) -> (ok, err?)
	      For the player market (Person 4, contracts 15.8). TakeOut removes a part and returns a full plain
	      copy for the caller to keep in the player's own data while it is listed; same checks as Transfer
	      (locked, equipped, paid_item unless opts.AllowPaidRandom). PutBack adds that exact part again: to
	      its seller (unchanged) or, with opts.FromUserId, to a buyer as a "Trade" part (no collection entry,
	      no discovery Credits, the trade hold applies). Never yield. Errors also "duplicate_uid".
	  InventoryService.OnChanged(fn(player, { Added = {ComponentInstance}, Removed = {Uid} }))

	Errors: "not_loaded", "not_owned", "locked", "equipped", "full", "bad_definition",
	        "bad_rarity", "bad_mutation", "bad_condition", "sold_out", "unavailable", "paid_item", "same_player",
	        "max_level", "insufficient", "invalid", "bad_request", "salvage_only"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local Rarities = require(Config.Rarities)
local Mutations = require(Config.Mutations)
local InventoryConfig = require(Config.Inventory)
local CoreUpgrades = require(Config.CoreUpgrades)
local PartEconomy = require(Config.PartEconomy)
local Signal = require(ReplicatedStorage.Shared.Signal)
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
local PartMath = require(ReplicatedStorage.Shared.PartMath)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	factory: any,
	serials: any,
	currency: any, -- CurrencyService instance: discovery rewards, upgrades, salvage, sell
	bonuses: any?, -- LimitBonuses: live extra capacity (game passes)
	modifiers: any?, -- ModifierService: luck and boosts for Lucky grants
	season: any?, -- SeasonState
	isEquipped: (player: any, uid: string) -> boolean,
	unequip: ((player: any, uid: string) -> ())?, -- takes a part off every robot (TakeOut with Unequip)
	now: () -> number,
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
	return setmetatable({ _deps = deps, Changed = Signal.new() }, Class)
end

function Class._components(self: any, player: any): { [string]: any }?
	local inventory = self._deps.data:_peek(player, "Inventory")
	return inventory and inventory.Components
end

function Class.GetComponents(self: any, player: any): { [string]: any }?
	local components = self:_components(player)
	return if components then frozen(components) else nil
end

function Class.GetComponent(self: any, player: any, uid: string): any?
	local components = self:_components(player)
	if components == nil or type(uid) ~= "string" then
		return nil
	end
	local c = components[uid]
	return if c then frozen(c) else nil
end

function Class.Owns(self: any, player: any, uid: string): boolean
	local components = self:_components(player)
	return components ~= nil and type(uid) == "string" and components[uid] ~= nil
end

function Class.Count(self: any, player: any): number
	local components = self:_components(player)
	local n = 0
	if components then
		for _ in components do
			n += 1
		end
	end
	return n
end

function Class.Capacity(self: any, player: any): number
	local upgrades = self._deps.data:_peek(player, "Upgrades")
	local bonus = if self._deps.bonuses then self._deps.bonuses:Get(player, "Capacity") else 0
	return InventoryConfig.BaseCapacity + CoreUpgrades.level(upgrades, "InventorySpace") * CoreUpgrades.InventorySpace.PerLevel + bonus
end

-- Live extra space from `source` (e.g. a game pass). Not saved; set 0 when it ends. See LimitBonuses.
function Class.SetBonusCapacity(self: any, player: any, source: string, amount: number): (boolean, string?)
	return self._deps.bonuses:Set(player, "Capacity", source, amount)
end

function Class.HasSpace(self: any, player: any, count: number?): boolean
	return self:Count(player) + (count or 1) <= self:Capacity(player)
end

-- CORE-INTERNAL: adds an already-generated, validated component. Never yields.
-- Returns (true, isNewDefinition, discoveryReward) or (false, err).
-- discoveryReward: Credits paid for the player's first part of this definition at this rarity.
function Class._insert(self: any, player: any, component: any): (boolean, any, number)
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local ok, reason = ComponentValidator.validate(component)
	if not ok then
		self._deps.log(`[InventoryService] refusing invalid component: {reason}`)
		return false, "invalid", 0
	end
	if not self:HasSpace(player, 1) then
		return false, "full", 0
	end
	if self:Owns(player, component.Uid) then
		return false, "duplicate_uid", 0
	end
	data:Update(player, "Inventory", function(inventory)
		inventory.Components[component.Uid] = component
		return inventory
	end)
	local isNew, isNewRarity = false, false
	local now = self._deps.now()
	-- A part received in a trade was already found by someone else: it adds no collection entry and pays
	-- no discovery Credits, so passing parts between accounts earns nothing.
	if component.Source == "Trade" then
		data:Update(player, "Stats", function(stats)
			stats.ComponentsObtained = (stats.ComponentsObtained or 0) + 1
			return stats
		end)
		self.Changed:Fire(player, { Added = { frozen(component) }, Removed = {} })
		return true, false, 0
	end
	data:Update(player, "Collection", function(collection)
		local entry = collection.Discovered[component.DefinitionId]
		if entry == nil then
			isNew = true
			entry = { FirstAt = now, Count = 0, Rarities = {} }
			collection.Discovered[component.DefinitionId] = entry
		end
		entry.Count += 1
		isNewRarity = entry.Rarities[component.Rarity] ~= true
		entry.Rarities[component.Rarity] = true
		return collection
	end)
	data:Update(player, "Stats", function(stats)
		stats.ComponentsObtained = (stats.ComponentsObtained or 0) + 1
		return stats
	end)
	-- Collection reward: first part of this definition at this rarity pays Credits once.
	local reward = 0
	if isNewRarity and not PartEconomy.Discovery.NoRewardSources[component.Source] then
		local amount = PartMath.discoveryReward(component.Rarity)
		if amount > 0 then
			local paid = self._deps.currency:Add(player, PartEconomy.Discovery.Currency, amount, `Discovery:{component.DefinitionId}:{component.Rarity}`)
			if paid then
				reward = amount
			end
		end
	end
	self.Changed:Fire(player, { Added = { frozen(component) }, Removed = {} })
	return true, isNew, reward
end

function Class.GrantSpecific(
	self: any,
	player: any,
	definitionId: string,
	rarity: string,
	source: string,
	opts: any?
): (any?, any)
	local definition = Components.Definitions[definitionId]
	if type(definitionId) ~= "string" or definition == nil then
		return nil, "bad_definition"
	end
	if not Rarities.isValid(rarity) then
		return nil, "bad_rarity"
	end
	local order = Rarities.Tiers[rarity].Order
	if order < Rarities.Tiers[definition.MinRarity].Order or order > Rarities.Tiers[definition.MaxRarity].Order then
		return nil, "bad_rarity"
	end
	local options = opts or {}
	if options.Mutation ~= nil and not Mutations.isValid(options.Mutation) then
		return nil, "bad_mutation"
	end
	if options.Variant ~= nil and not Components.allowsVariant(definition, options.Variant) then
		return nil, "bad_variant"
	end
	local C = PartEconomy.Condition
	if
		options.Condition ~= nil
		and (type(options.Condition) ~= "number" or options.Condition ~= math.floor(options.Condition) or options.Condition < C.Min or options.Condition > C.Max)
	then
		return nil, "bad_condition"
	end
	if not self._deps.data:IsLoaded(player) then
		return nil, "not_loaded"
	end
	if not self:HasSpace(player, 1) then
		return nil, "full"
	end
	local serial: number? = nil
	if Rarities.Tiers[rarity].Serialized or definition.EditionCap then
		local err
		serial, err = self._deps.serials:Next(definitionId, definition.EditionCap)
		if serial == nil then
			return nil, err
		end
	end
	local lucky = if options.Lucky == true then self._deps.modifiers else nil
	local season = self._deps.season and self._deps.season:Get()
	local component = self._deps.factory:Create(definitionId, rarity, {
		Source = string.sub(tostring(source), 1, 32),
		SourceId = if type(options.SourceId) == "string" then string.sub(options.SourceId, 1, 64) else nil,
		Mutation = options.Mutation,
		Condition = options.Condition,
		Variant = options.Variant,
		Tag = if type(options.Tag) == "string"
			then options.Tag
			elseif definition.Season and season and definition.Season == season.Id then season.Tag
			elseif definition.Limited then "Limited"
			else nil,
		Luck = if lucky then lucky:GetLuck(player) else nil,
		MutationChanceMultiplier = if lucky then lucky:GetMutationChanceMultiplier(player) else nil,
		VariantMultiplier = if lucky then lucky:GetVariantChanceMultiplier(player) else nil,
		EventVariant = if (lucky or options.Variant) and self._deps.season then self._deps.season:EventVariant() else nil,
		Serial = serial,
	})
	local ok, result, reward = self:_insert(player, component)
	if not ok then
		return nil, result
	end
	return frozen(component), result, reward
end

-- Checks shared by Remove and Transfer.
function Class._checkRemovable(self: any, player: any, uid: string): string?
	if not self._deps.data:IsLoaded(player) then
		return "not_loaded"
	end
	local components = self:_components(player)
	local c = components and components[uid]
	if c == nil then
		return "not_owned"
	end
	if c.Locked then
		return "locked"
	end
	if self._deps.isEquipped(player, uid) then
		return "equipped"
	end
	return nil
end

function Class.RemoveComponent(self: any, player: any, uid: string, reason: string): (boolean, string?)
	local err = self:_checkRemovable(player, uid)
	if err then
		return false, err
	end
	self._deps.data:Update(player, "Inventory", function(inventory)
		inventory.Components[uid] = nil
		return inventory
	end)
	self.Changed:Fire(player, { Added = {}, Removed = { uid } })
	return true, nil
end

function Class.SetLocked(self: any, player: any, uid: string, locked: boolean): (boolean, string?)
	if type(locked) ~= "boolean" then
		return false, "bad_request"
	end
	if not self:Owns(player, uid) then
		return false, "not_owned"
	end
	local updated
	self._deps.data:Update(player, "Inventory", function(inventory)
		inventory.Components[uid].Locked = locked
		updated = inventory.Components[uid]
		return inventory
	end)
	self.Changed:Fire(player, { Added = { frozen(updated) }, Removed = {} })
	return true, nil
end

-- SourceId of a part that changes hands: who it came from. A part that can't be sold keeps its machine's name
-- instead, or passing it to a friend (or over the market) and back would make it sellable.
local function tradedSourceId(part: any, fromUserId: number): string
	return if PartMath.salvageOnly(part) then part.SourceId else tostring(fromUserId)
end

function Class.TransferComponent(self: any, from: any, to: any, uid: string, reason: string, opts: any?): (boolean, string?)
	if from == to then
		return false, "same_player"
	end
	local err = self:_checkRemovable(from, uid)
	if err then
		return false, err
	end
	if not self._deps.data:IsLoaded(to) then
		return false, "not_loaded"
	end
	if not self:HasSpace(to, 1) then
		return false, "full"
	end
	local original = self:_components(from)[uid]
	if original.PaidRandom and not (opts and opts.AllowPaidRandom == true) then
		return false, "paid_item"
	end
	local moved = table.clone(original)
	moved.Stats = table.clone(original.Stats)
	moved.RolledStats = table.clone(original.RolledStats)
	moved.Visual = table.clone(original.Visual)
	moved.Source = "Trade"
	moved.SourceId = tradedSourceId(original, from.UserId)
	moved.AcquiredAt = self._deps.now()
	moved.Locked = false

	-- Nothing below yields: remove from A, add to B, restore A if B fails.
	self._deps.data:Update(from, "Inventory", function(inventory)
		inventory.Components[uid] = nil
		return inventory
	end)
	local ok, insertErr = self:_insert(to, moved)
	if not ok then
		self._deps.data:Update(from, "Inventory", function(inventory)
			inventory.Components[uid] = original
			return inventory
		end)
		return false, insertErr
	end
	self.Changed:Fire(from, { Added = {}, Removed = { uid } })
	self._deps.log(`[InventoryService] transfer {uid} {from.UserId} -> {to.UserId} ({reason})`)
	return true, nil
end

local function copyComponent(original: any): any
	local copy = table.clone(original)
	for _, key in { "Stats", "RolledStats", "Visual" } do
		if type(original[key]) == "table" then
			copy[key] = table.clone(original[key])
		end
	end
	return copy
end

-- Removes a part to be held outside the inventory (a market listing) and returns a full plain copy.
-- Never yields. The caller stores the copy in the same player's data before anything can save.
-- opts.Unequip: a part on a robot comes off it instead of being refused. A locked part is always refused.
function Class.TakeOut(self: any, player: any, uid: string, reason: string, opts: any?): (boolean, any)
	local err = self:_checkRemovable(player, uid)
	local unequip = if err == "equipped" and opts and opts.Unequip == true then self._deps.unequip else nil
	if err and not unequip then
		return false, err
	end
	local original = self:_components(player)[uid]
	if original.PaidRandom and not (opts and opts.AllowPaidRandom == true) then
		return false, "paid_item"
	end
	if unequip then
		unequip(player, uid)
	end
	local copy = copyComponent(original)
	self._deps.data:Update(player, "Inventory", function(inventory)
		inventory.Components[uid] = nil
		return inventory
	end)
	self.Changed:Fire(player, { Added = {}, Removed = { uid } })
	self._deps.log(`[InventoryService] take out {uid} from {player.UserId} ({reason})`)
	return true, copy
end

-- Adds back a part taken out with TakeOut. opts.FromUserId: it was bought from that player, so it arrives
-- as a "Trade" part. Validated like any insert. Never yields.
function Class.PutBack(self: any, player: any, component: any, reason: string, opts: any?): (boolean, string?)
	if type(component) ~= "table" or type(component.Uid) ~= "string" then
		return false, "bad_request"
	end
	local part = copyComponent(component)
	part.Locked = false
	if opts and type(opts.FromUserId) == "number" then
		part.Source = "Trade"
		part.SourceId = tradedSourceId(part, opts.FromUserId)
		part.AcquiredAt = self._deps.now()
	end
	local ok, err = self:_insert(player, part)
	if not ok then
		return false, err
	end
	self._deps.log(`[InventoryService] put back {part.Uid} to {player.UserId} ({reason})`)
	return true, nil
end

-- Raises a part's upgrade Level by one, paid in Credits. Never yields.
function Class.UpgradeComponent(self: any, player: any, uid: string): (boolean, any)
	if not self._deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local components = self:_components(player)
	local c = components and type(uid) == "string" and components[uid]
	if not c then
		return false, "not_owned"
	end
	if not ComponentValidator.validate(c) then
		return false, "invalid"
	end
	local cost = PartMath.upgradeCost(c.Rarity, c.Level)
	if cost == nil then
		return false, "max_level"
	end
	local U = PartEconomy.Upgrade
	local updated
	local ok, err = self._deps.currency:Purchase(player, U.Currency, cost, `Upgrade:Part:{c.Rarity}:{c.Level + 1}`, "Inventory", function(inventory)
		local part = inventory.Components[uid]
		local level = part.Level + 1
		local stats = {}
		for stat, rolled in part.RolledStats do
			stats[stat] = PartMath.upgradedStat(rolled, level)
		end
		part.Level = level
		part.Stats = stats
		local valid, reason = ComponentValidator.validate(part)
		assert(valid, `upgrade produced an invalid part: {reason}`)
		updated = part
		return inventory
	end)
	if not ok then
		return false, err
	end
	self.Changed:Fire(player, { Added = { frozen(updated) }, Removed = {} })
	return true, frozen(updated)
end

-- Raises a part's Condition (Config.PartEconomy.Repair), paid in Scrap. Its stats rise exactly as if it
-- had been rolled in the better condition. Never yields.
function Class.RepairComponent(self: any, player: any, uid: string): (boolean, any)
	if not self._deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local components = self:_components(player)
	local c = components and type(uid) == "string" and components[uid]
	if not c then
		return false, "not_owned"
	end
	if not ComponentValidator.validate(c) then
		return false, "invalid"
	end
	local cost = PartMath.repairCost(c.Rarity, c.Condition)
	if cost == nil then
		return false, "max_condition"
	end
	local updated
	local ok, err = self._deps.currency:Purchase(player, PartEconomy.Repair.Currency, cost, `Repair:Part:{c.Rarity}`, "Inventory", function(inventory)
		local part = inventory.Components[uid]
		local condition = PartMath.repairedCondition(part.Condition)
		local ratio = PartMath.conditionMultiplier(condition) / PartMath.conditionMultiplier(part.Condition)
		local rolled, stats = {}, {}
		for stat, value in part.RolledStats do
			-- Repeated rounding must never push a stat past what the best roll could reach.
			local low, high = ComponentValidator.statRange(part.DefinitionId, part.Rarity, part.Mutation, stat, condition)
			rolled[stat] = PartMath.round(math.clamp(value * ratio, low, high))
			stats[stat] = PartMath.upgradedStat(rolled[stat], part.Level)
		end
		part.Condition = condition
		part.RolledStats = rolled
		part.Stats = stats
		local valid, reason = ComponentValidator.validate(part)
		assert(valid, `repair produced an invalid part: {reason}`)
		updated = part
		return inventory
	end)
	if not ok then
		return false, err
	end
	self.Changed:Fire(player, { Added = { frozen(updated) }, Removed = {} })
	return true, frozen(updated)
end

-- Destroys parts and pays `valueOf(part)` of `currency` for each. All or nothing, except that parts worth 0 are
-- left alone. Never yields.
function Class._cashOut(self: any, player: any, uids: any, currency: string, valueOf: (any) -> number, reason: string): (boolean, any)
	if not self._deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	if type(uids) ~= "table" or #uids == 0 or #uids > PartEconomy.Value.MaxBatch then
		return false, "bad_request"
	end
	local seen, list, total = {}, {}, 0
	for _, uid in uids do
		if type(uid) ~= "string" then
			return false, "bad_request"
		end
		if not seen[uid] then
			seen[uid] = true
			local err = self:_checkRemovable(player, uid)
			if err then
				return false, err
			end
			local value = valueOf(self:_components(player)[uid])
			if value > 0 then
				total += value
				table.insert(list, uid)
			end
		end
	end
	if #list == 0 then
		return false, "salvage_only"
	end
	self._deps.data:Update(player, "Inventory", function(inventory)
		for _, uid in list do
			inventory.Components[uid] = nil
		end
		return inventory
	end)
	local paid, err = self._deps.currency:Add(player, currency, total, reason)
	if not paid then
		-- Can't happen for a loaded player with a sane total; logged so support can refund.
		self._deps.log(`[InventoryService] {reason}: removed {#list} part(s) but paying {total} {currency} failed ({tostring(err)})`)
	end
	self.Changed:Fire(player, { Added = {}, Removed = list })
	return true, { Total = total, Count = #list }
end

function Class.SalvageComponents(self: any, player: any, uids: any): (boolean, any)
	local ok, result = self:_cashOut(player, uids, "Scrap", PartMath.salvageValue, "Salvage")
	if not ok then
		return false, result
	end
	return true, { Scrap = result.Total, Count = result.Count }
end

function Class.SellComponents(self: any, player: any, uids: any): (boolean, any)
	local ok, result = self:_cashOut(player, uids, "Credits", PartMath.sellValue, "Sell")
	if not ok then
		return false, result
	end
	return true, { Credits = result.Total, Count = result.Count }
end

-- Moves components that fail validation (bad data, removed definitions, forged values)
-- into Inventory.Quarantine. Nothing is deleted. Called once when a player's data loads.
function Class.ValidateAll(self: any, player: any): number
	local components = self:_components(player)
	if components == nil then
		return 0
	end
	local bad = {}
	for key, c in components do
		local ok, reason = ComponentValidator.validate(c)
		if ok and c.Uid ~= key then
			ok, reason = false, "Uid does not match key"
		end
		if not ok then
			bad[key] = reason
		end
	end
	if next(bad) == nil then
		return 0
	end
	local count = 0
	self._deps.data:Update(player, "Inventory", function(inventory)
		for key, reason in bad do
			inventory.Quarantine[tostring(key)] = { Reason = reason, Data = inventory.Components[key] }
			inventory.Components[key] = nil
			count += 1
		end
		return inventory
	end)
	self._deps.log(`[InventoryService] quarantined {count} invalid component(s) for {tostring(player.Name)}`)
	return count
end

--------------------------------------------------------------------------------

local InventoryService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().inventory
end

function InventoryService.GetComponents(player: Player)
	return shared():GetComponents(player)
end
function InventoryService.GetComponent(player: Player, uid: string)
	return shared():GetComponent(player, uid)
end
function InventoryService.Owns(player: Player, uid: string)
	return shared():Owns(player, uid)
end
function InventoryService.Count(player: Player)
	return shared():Count(player)
end
function InventoryService.Capacity(player: Player)
	return shared():Capacity(player)
end
function InventoryService.SetBonusCapacity(player: Player, source: string, amount: number)
	return shared():SetBonusCapacity(player, source, amount)
end
function InventoryService.GrantSpecific(player: Player, definitionId: string, rarity: string, source: string, opts: any?)
	return shared():GrantSpecific(player, definitionId, rarity, source, opts)
end
function InventoryService.RemoveComponent(player: Player, uid: string, reason: string)
	return shared():RemoveComponent(player, uid, reason)
end
function InventoryService.SetLocked(player: Player, uid: string, locked: boolean)
	return shared():SetLocked(player, uid, locked)
end
function InventoryService.TransferComponent(from: Player, to: Player, uid: string, reason: string, opts: any?)
	return shared():TransferComponent(from, to, uid, reason, opts)
end
function InventoryService.UpgradeComponent(player: Player, uid: string)
	return shared():UpgradeComponent(player, uid)
end
function InventoryService.SalvageComponents(player: Player, uids: { string })
	return shared():SalvageComponents(player, uids)
end
function InventoryService.SellComponents(player: Player, uids: { string })
	return shared():SellComponents(player, uids)
end
function InventoryService.TakeOut(player: Player, uid: string, reason: string, opts: any?)
	return shared():TakeOut(player, uid, reason, opts)
end
function InventoryService.PutBack(player: Player, component: any, reason: string, opts: any?)
	return shared():PutBack(player, component, reason, opts)
end
function InventoryService.OnChanged(fn: (Player, any) -> ())
	return shared().Changed:Connect(fn)
end

return InventoryService
