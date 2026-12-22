--!strict
--[[
	LoadoutService
	Owner: Person 1 (Core). Combat (Person 2) READS loadouts to build robots and stats.

	A loadout has exactly five slots, one per category (Skeleton, Systems,
	Neuroptics, Wiring, Shell). Slots hold component Uids that point into the
	inventory: equipping never copies or moves a component, so it can't duplicate one.
	The same component may sit in several saved loadouts (they are presets).

	Server API:
	  LoadoutService.GetLoadouts(player) -> { Active: number, List: { { Slots = { [Category]: Uid } } } }?
	  LoadoutService.GetActiveLoadout(player) -> { [Category]: ComponentInstance }?   (resolved, read-only)
	  LoadoutService.IsComplete(player, index?) -> boolean   (all five slots filled; default = active)
	  LoadoutService.IsEquipped(player, uid) -> boolean       (in ANY saved loadout)
	  LoadoutService.MaxLoadouts(player) -> number   (base + upgrades + live bonus, at most Config.Inventory.MaxLoadouts)
	  LoadoutService.SetBonusLoadouts(player, source, amount) -> (ok, err?)
	      Live extra slots from one source, e.g. SetBonusLoadouts(p, "Pass:ExtraLoadouts", 2). Not saved: set it
	      while the benefit applies and 0 when it ends. All sources together are capped by
	      Config.Inventory.MaxBonus.Loadouts. Losing it never deletes presets; the player just can't create more.
	      Errors: "bad_kind", "bad_source", "bad_amount".
	  LoadoutService.Equip(player, index, uid) -> (ok, err?)
	  LoadoutService.Unequip(player, index, category) -> (ok, err?)
	  LoadoutService.UnequipEverywhere(player, uid) -> number   (takes a part off every preset; how many had it)
	  LoadoutService.SetActive(player, index) -> (ok, err?)
	  LoadoutService.CreateLoadout(player) -> (index?, err?)
	  LoadoutService.DeleteLoadout(player, index) -> (ok, err?)
	      Removes a saved preset. Later presets move down one place (index 3 becomes 2).
	      The last remaining preset can't be deleted. The active preset stays the same one
	      if it survives; if it was deleted, the preset now at that place (or the last one) becomes active.
	  LoadoutService.OnLoadoutDeleted(fn(player, deletedIndex)): Connection
	      Fired after a delete. Anything keyed by loadout index (Combat's Robots area) must
	      drop deletedIndex and move every key above it down by one. Must not yield.

	Errors: "not_loaded", "bad_index", "not_owned", "invalid_component", "bad_category", "max_loadouts",
	        "last_loadout"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local InventoryConfig = require(Config.Inventory)
local CoreUpgrades = require(Config.CoreUpgrades)
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
local Signal = require(ReplicatedStorage.Shared.Signal)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	inventory: any, -- InventoryService instance (set after construction by CoreRoot)
	bonuses: any?, -- LimitBonuses: live extra loadout slots (game passes)
}

local function isIndex(n: any): boolean
	return type(n) == "number" and n == math.floor(n) and n >= 1
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, Deleted = Signal.new() }, Class)
end

function Class._loadouts(self: any, player: any): any
	return self._deps.data:_peek(player, "Loadouts")
end

function Class.MaxLoadouts(self: any, player: any): number
	local upgrades = self._deps.data:_peek(player, "Upgrades")
	local bonus = if self._deps.bonuses then self._deps.bonuses:Get(player, "Loadouts") else 0
	local n = InventoryConfig.BaseLoadouts + CoreUpgrades.level(upgrades, "LoadoutSlots") * CoreUpgrades.LoadoutSlots.PerLevel + bonus
	return math.min(n, InventoryConfig.MaxLoadouts)
end

-- Live extra loadout slots from `source` (e.g. a game pass). Not saved; set 0 when it ends. See LimitBonuses.
function Class.SetBonusLoadouts(self: any, player: any, source: string, amount: number): (boolean, string?)
	return self._deps.bonuses:Set(player, "Loadouts", source, amount)
end

function Class.GetLoadouts(self: any, player: any): any
	return self._deps.data:GetArea(player, "Loadouts")
end

function Class.IsEquipped(self: any, player: any, uid: string): boolean
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false
	end
	for _, loadout in loadouts.List do
		for _, slotUid in loadout.Slots do
			if slotUid == uid then
				return true
			end
		end
	end
	return false
end

function Class.GetActiveLoadout(self: any, player: any): { [string]: any }?
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return nil
	end
	local loadout = loadouts.List[loadouts.Active]
	local result = {}
	if loadout then
		for category, uid in loadout.Slots do
			-- Skip slots whose component is gone (e.g. quarantined): never hand Combat a missing part.
			local component = self._deps.inventory:GetComponent(player, uid)
			if component and component.Category == category then
				result[category] = component
			end
		end
	end
	return table.freeze(result)
end

function Class.IsComplete(self: any, player: any, index: number?): boolean
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false
	end
	local loadout = loadouts.List[index or loadouts.Active]
	if loadout == nil then
		return false
	end
	for _, category in Components.Categories do
		local uid = loadout.Slots[category]
		local component = uid and self._deps.inventory:GetComponent(player, uid)
		if component == nil or component.Category ~= category then
			return false
		end
	end
	return true
end

function Class.Equip(self: any, player: any, index: number, uid: string): (boolean, string?)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false, "not_loaded"
	end
	if not isIndex(index) or loadouts.List[index] == nil then
		return false, "bad_index"
	end
	local component = self._deps.inventory:GetComponent(player, uid)
	if component == nil then
		return false, "not_owned"
	end
	-- Defence in depth: never equip something that couldn't legitimately exist.
	local valid = ComponentValidator.validate(component)
	if not valid or not Components.isCategory(component.Category) then
		return false, "invalid_component"
	end
	self._deps.data:Update(player, "Loadouts", function(l)
		l.List[index].Slots[component.Category] = uid
		return l
	end)
	return true, nil
end

function Class.Unequip(self: any, player: any, index: number, category: string): (boolean, string?)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false, "not_loaded"
	end
	if not isIndex(index) or loadouts.List[index] == nil then
		return false, "bad_index"
	end
	if not Components.isCategory(category) then
		return false, "bad_category"
	end
	self._deps.data:Update(player, "Loadouts", function(l)
		l.List[index].Slots[category] = nil
		return l
	end)
	return true, nil
end

-- For a part that is about to leave the inventory (a market listing). One change; never yields.
function Class.UnequipEverywhere(self: any, player: any, uid: string): number
	if not self:IsEquipped(player, uid) then
		return 0
	end
	local count = 0
	self._deps.data:Update(player, "Loadouts", function(l)
		for _, loadout in l.List do
			for category, slotUid in loadout.Slots do
				if slotUid == uid then
					loadout.Slots[category] = nil
					count += 1
				end
			end
		end
		return l
	end)
	return count
end

function Class.SetActive(self: any, player: any, index: number): (boolean, string?)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false, "not_loaded"
	end
	if not isIndex(index) or loadouts.List[index] == nil then
		return false, "bad_index"
	end
	self._deps.data:Update(player, "Loadouts", function(l)
		l.Active = index
		return l
	end)
	return true, nil
end

function Class.CreateLoadout(self: any, player: any): (number?, string?)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return nil, "not_loaded"
	end
	if #loadouts.List >= self:MaxLoadouts(player) then
		return nil, "max_loadouts"
	end
	local newIndex = #loadouts.List + 1
	self._deps.data:Update(player, "Loadouts", function(l)
		table.insert(l.List, { Slots = {} })
		return l
	end)
	return newIndex, nil
end

function Class.DeleteLoadout(self: any, player: any, index: number): (boolean, string?)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return false, "not_loaded"
	end
	if not isIndex(index) or loadouts.List[index] == nil then
		return false, "bad_index"
	end
	if #loadouts.List <= 1 then
		return false, "last_loadout"
	end
	self._deps.data:Update(player, "Loadouts", function(l)
		table.remove(l.List, index)
		if l.Active > index then
			l.Active -= 1 -- same preset, one place lower
		elseif l.Active == index then
			l.Active = math.min(index, #l.List)
		end
		return l
	end)
	self.Deleted:Fire(player, index)
	return true, nil
end

-- Repairs a loaded Loadouts area: valid Active index, at least one loadout,
-- slots only for known categories. Called once on load. Never touches the inventory.
function Class.Repair(self: any, player: any)
	local loadouts = self:_loadouts(player)
	if loadouts == nil then
		return
	end
	local needs = type(loadouts.List) ~= "table" or #loadouts.List == 0 or not isIndex(loadouts.Active) or loadouts.List[loadouts.Active] == nil
	if not needs then
		for _, loadout in loadouts.List do
			if type(loadout) ~= "table" or type(loadout.Slots) ~= "table" then
				needs = true
				break
			end
			for category, uid in loadout.Slots do
				if not Components.isCategory(category) or type(uid) ~= "string" then
					needs = true
				end
			end
		end
	end
	if not needs then
		return
	end
	self._deps.data:Update(player, "Loadouts", function(l)
		local list = {}
		if type(l.List) == "table" then
			for _, loadout in l.List do
				local slots = {}
				if type(loadout) == "table" and type(loadout.Slots) == "table" then
					for category, uid in loadout.Slots do
						if Components.isCategory(category) and type(uid) == "string" then
							slots[category] = uid
						end
					end
				end
				table.insert(list, { Slots = slots })
			end
		end
		if #list == 0 then
			list = { { Slots = {} } }
		end
		local active = if isIndex(l.Active) and list[l.Active] then l.Active else 1
		return { Active = active, List = list }
	end)
end

--------------------------------------------------------------------------------

local LoadoutService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().loadouts
end

function LoadoutService.GetLoadouts(player: Player)
	return shared():GetLoadouts(player)
end
function LoadoutService.GetActiveLoadout(player: Player)
	return shared():GetActiveLoadout(player)
end
function LoadoutService.IsComplete(player: Player, index: number?)
	return shared():IsComplete(player, index)
end
function LoadoutService.IsEquipped(player: Player, uid: string)
	return shared():IsEquipped(player, uid)
end
function LoadoutService.MaxLoadouts(player: Player)
	return shared():MaxLoadouts(player)
end
function LoadoutService.SetBonusLoadouts(player: Player, source: string, amount: number)
	return shared():SetBonusLoadouts(player, source, amount)
end
function LoadoutService.Equip(player: Player, index: number, uid: string)
	return shared():Equip(player, index, uid)
end
function LoadoutService.Unequip(player: Player, index: number, category: string)
	return shared():Unequip(player, index, category)
end
function LoadoutService.UnequipEverywhere(player: Player, uid: string)
	return shared():UnequipEverywhere(player, uid)
end
function LoadoutService.SetActive(player: Player, index: number)
	return shared():SetActive(player, index)
end
function LoadoutService.CreateLoadout(player: Player)
	return shared():CreateLoadout(player)
end
function LoadoutService.DeleteLoadout(player: Player, index: number)
	return shared():DeleteLoadout(player, index)
end
function LoadoutService.OnLoadoutDeleted(fn: (Player, number) -> ())
	return shared().Deleted:Connect(fn)
end

return LoadoutService
