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
	  InventoryService.Capacity(player) -> number
	  InventoryService.GrantSpecific(player, definitionId, rarity, source, opts?) -> (ComponentInstance?, isNewOrErr)
	      For rewards/events (Person 4, Person 3): a specific definition at a specific rarity.
	      opts = { SourceId: string?, Mutation: string? }. YIELDS if the item is serialized.
	  InventoryService.RemoveComponent(player, uid, reason) -> (ok, err?)
	      Refuses locked or equipped components. For selling/scrapping (Person 4).
	  InventoryService.SetLocked(player, uid, locked) -> (ok, err?)
	  InventoryService.TransferComponent(fromPlayer, toPlayer, uid, reason, opts?) -> (ok, err?)
	      For trading (Person 4). Refuses locked/equipped items and, unless
	      opts.AllowPaidRandom is true, items from paid random sources (check
	      PaidRandomPolicy.IsPaidTradingAllowed for BOTH players before passing it).
	  InventoryService.OnChanged(fn(player, { Added = {ComponentInstance}, Removed = {Uid} }))

	Errors: "not_loaded", "not_owned", "locked", "equipped", "full", "bad_definition",
	        "bad_rarity", "bad_mutation", "sold_out", "unavailable", "paid_item", "same_player"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local Rarities = require(Config.Rarities)
local Mutations = require(Config.Mutations)
local InventoryConfig = require(Config.Inventory)
local CoreUpgrades = require(Config.CoreUpgrades)
local Signal = require(ReplicatedStorage.Shared.Signal)
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	factory: any,
	serials: any,
	isEquipped: (player: any, uid: string) -> boolean,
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
	return InventoryConfig.BaseCapacity + CoreUpgrades.level(upgrades, "InventorySpace") * CoreUpgrades.InventorySpace.PerLevel
end

function Class.HasSpace(self: any, player: any, count: number?): boolean
	return self:Count(player) + (count or 1) <= self:Capacity(player)
end

-- CORE-INTERNAL: adds an already-generated, validated component. Never yields.
-- Returns (true, isNewDiscovery) or (false, err).
function Class._insert(self: any, player: any, component: any): (boolean, any)
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local ok, reason = ComponentValidator.validate(component)
	if not ok then
		self._deps.log(`[InventoryService] refusing invalid component: {reason}`)
		return false, "invalid"
	end
	if not self:HasSpace(player, 1) then
		return false, "full"
	end
	if self:Owns(player, component.Uid) then
		return false, "duplicate_uid"
	end
	data:Update(player, "Inventory", function(inventory)
		inventory.Components[component.Uid] = component
		return inventory
	end)
	local isNew = false
	local now = self._deps.now()
	data:Update(player, "Collection", function(collection)
		local entry = collection.Discovered[component.DefinitionId]
		if entry == nil then
			isNew = true
			entry = { FirstAt = now, Count = 0, Rarities = {} }
			collection.Discovered[component.DefinitionId] = entry
		end
		entry.Count += 1
		entry.Rarities[component.Rarity] = true
		return collection
	end)
	data:Update(player, "Stats", function(stats)
		stats.ComponentsObtained = (stats.ComponentsObtained or 0) + 1
		return stats
	end)
	self.Changed:Fire(player, { Added = { frozen(component) }, Removed = {} })
	return true, isNew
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
	local component = self._deps.factory:Create(definitionId, rarity, {
		Source = string.sub(tostring(source), 1, 32),
		SourceId = if type(options.SourceId) == "string" then string.sub(options.SourceId, 1, 64) else nil,
		Mutation = options.Mutation,
		Serial = serial,
	})
	local ok, result = self:_insert(player, component)
	if not ok then
		return nil, result
	end
	return frozen(component), result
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
	moved.Visual = table.clone(original.Visual)
	moved.Source = "Trade"
	moved.SourceId = tostring(from.UserId)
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
function InventoryService.OnChanged(fn: (Player, any) -> ())
	return shared().Changed:Connect(fn)
end

return InventoryService
