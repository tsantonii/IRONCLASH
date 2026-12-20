--!strict
--[[
	EventModifierService
	Owner: Person 1 (Core). Callers: Person 3 (weather, seasonal events), Person 4 (event rewards, admin events).

	Server-wide modifiers (affect every player in THIS server) such as
	"Thunderstorm: +0.5 luck" or "Double Scrap Weekend: x2 click scrap".

	  EventModifierService.Set(id, modifier) -> (ok, err?)
	      id: unique string you choose, e.g. "Weather" or "Event:Halloween". Setting the same id replaces it.
	      modifier = {
	          Kind: "Luck" | "ClickScrap" | "MutationChance" | "AutoScavenge",
	          Mode: "Add" | "Multiply",
	          Value: number,           -- Add: 0 < Value <= limit.Add ; Multiply: 0 < Value <= limit.Multiply
	          ExpiresAt: number?,      -- os.time(); nil = until cleared
	          Source: string?,         -- for logs/UI, e.g. "Weather:Thunderstorm"
	          Pool: string?,           -- one machine only (a Config.LootPools id), for Luck / MutationChance
	      }
	      Limits: Config.Inventory.ModifierLimits. Errors: bad_id, bad_modifier, bad_kind, bad_mode, bad_value,
	      bad_pool, bad_expiry.
	  EventModifierService.Clear(id)
	  EventModifierService.GetActive(): { [id]: modifier }   (expired ones removed)
	  EventModifierService.Aggregate(kind, poolId?): (add: number, mult: number)
	      poolId = the machine being rolled; one-machine modifiers count only there.
	  EventModifierService.OnChanged(fn(active))

	Cross-server (global) events: not handled here yet; see SHARED_CONTRACTS.md "Known gaps".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
local Signal = require(ReplicatedStorage.Shared.Signal)

local Class = {}
Class.__index = Class

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Class.new(deps: { now: () -> number, pools: { [string]: any }? })
	return setmetatable({ _deps = deps, _active = {} :: { [string]: any }, Changed = Signal.new() }, Class)
end

-- Shared validation of a modifier's Pool (one machine only). nil = every machine.
function Class.validatePool(kind: string, pool: any, pools: { [string]: any }?): (boolean, string?)
	if pool == nil then
		return true
	end
	if type(pool) ~= "string" or table.find(InventoryConfig.PoolModifierKinds, kind) == nil then
		return false, "bad_pool"
	end
	if pools ~= nil and pools[pool] == nil then
		return false, "bad_pool"
	end
	return true
end

-- True if a modifier for `modifierPool` applies when rolling in `poolId` (nil = not at a machine).
function Class.appliesTo(modifierPool: any, poolId: string?): boolean
	return modifierPool == nil or (poolId ~= nil and modifierPool == poolId)
end

-- Shared validation for event modifiers and timed boosts.
function Class.validateModifier(kind: any, mode: any, value: any): (boolean, string?)
	if type(kind) ~= "string" or table.find(InventoryConfig.ModifierKinds, kind) == nil then
		return false, "bad_kind"
	end
	if mode ~= "Add" and mode ~= "Multiply" then
		return false, "bad_mode"
	end
	local limit = InventoryConfig.ModifierLimits[kind][mode]
	if not isFinite(value) or value <= 0 or value > limit then
		return false, "bad_value"
	end
	return true
end

function Class.Set(self: any, id: string, modifier: any): (boolean, string?)
	if type(id) ~= "string" or #id == 0 or #id > 40 then
		return false, "bad_id"
	end
	if type(modifier) ~= "table" then
		return false, "bad_modifier"
	end
	local ok, err = Class.validateModifier(modifier.Kind, modifier.Mode, modifier.Value)
	if not ok then
		return false, err
	end
	ok, err = Class.validatePool(modifier.Kind, modifier.Pool, self._deps.pools)
	if not ok then
		return false, err
	end
	if modifier.ExpiresAt ~= nil and (not isFinite(modifier.ExpiresAt) or modifier.ExpiresAt <= self._deps.now()) then
		return false, "bad_expiry"
	end
	self._active[id] = table.freeze({
		Kind = modifier.Kind,
		Mode = modifier.Mode,
		Value = modifier.Value,
		Pool = modifier.Pool,
		ExpiresAt = modifier.ExpiresAt,
		Source = if type(modifier.Source) == "string" then string.sub(modifier.Source, 1, 64) else id,
	})
	self.Changed:Fire(self:GetActive())
	return true
end

function Class.Clear(self: any, id: string)
	if self._active[id] ~= nil then
		self._active[id] = nil
		self.Changed:Fire(self:GetActive())
	end
end

function Class.GetActive(self: any): { [string]: any }
	local now = self._deps.now()
	local result = {}
	for id, modifier in self._active do
		if modifier.ExpiresAt ~= nil and modifier.ExpiresAt <= now then
			self._active[id] = nil
		else
			result[id] = modifier
		end
	end
	return table.freeze(result)
end

-- poolId: the machine being rolled; nil leaves out every one-machine modifier.
function Class.Aggregate(self: any, kind: string, poolId: string?): (number, number)
	local add, mult = 0, 1
	for _, modifier in self:GetActive() do
		if modifier.Kind == kind and Class.appliesTo(modifier.Pool, poolId) then
			if modifier.Mode == "Add" then
				add += modifier.Value
			else
				mult *= modifier.Value
			end
		end
	end
	return add, mult
end

--------------------------------------------------------------------------------

local EventModifierService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().events
end

function EventModifierService.Set(id: string, modifier: any)
	return shared():Set(id, modifier)
end
function EventModifierService.Clear(id: string)
	shared():Clear(id)
end
function EventModifierService.GetActive()
	return shared():GetActive()
end
function EventModifierService.Aggregate(kind: string, poolId: string?)
	return shared():Aggregate(kind, poolId)
end
function EventModifierService.OnChanged(fn: (any) -> ())
	return shared().Changed:Connect(fn)
end

return EventModifierService
