--!strict
--[[
	BoostService
	Owner: Person 1 (Core). Callers: Person 4 (developer products, rewards, codes).

	Timed, per-player boosts saved in the `Boosts` area. They run on real time
	(os.time), so they keep counting down while the player is offline.

	  BoostService.AddTimed(player, boostId, kind, value, seconds, source, opts?) -> (ok, err?)
	      opts = { Pool: string? }: one machine only (a Config.LootPools id), for Luck / MutationChance.
	             e.g. AddTimed(p, "FoundryLuck", "Luck", 1, 1800, "Store", { Pool = "Foundry" })
	      boostId: your id, e.g. "LuckPotion". Adding the same id again EXTENDS it:
	               ExpiresAt += seconds (capped at now + Config.Inventory.MaxBoostSeconds)
	               and Value becomes the larger of the two. A different kind under the same id is refused.
	      kind: "Luck" | "ClickScrap" | "MutationChance" | "AutoScavenge"  (always additive)
	      value: 0 < value <= Config.Inventory.ModifierLimits[kind].Add
	      The same id with a different Pool is refused ("pool_mismatch").
	  BoostService.GetActive(player) -> { [boostId]: { Kind, Value, ExpiresAt, Source, Pool? } }
	  BoostService.Aggregate(player, kind, poolId?) -> number (sum of active values)
	      poolId = the machine being rolled; one-machine boosts count only there.

	Errors: "not_loaded", "bad_id", "bad_kind", "bad_value", "bad_duration", "bad_pool", "kind_mismatch", "pool_mismatch"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
local EventModifierService = require(script.Parent.EventModifierService)

local Class = {}
Class.__index = Class

function Class.new(deps: { data: any, now: () -> number, pools: { [string]: any }? })
	return setmetatable({ _deps = deps }, Class)
end

function Class.AddTimed(
	self: any,
	player: any,
	boostId: string,
	kind: string,
	value: number,
	seconds: number,
	source: string?,
	opts: { Pool: string? }?
): (boolean, string?)
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	if type(boostId) ~= "string" or #boostId == 0 or #boostId > 40 then
		return false, "bad_id"
	end
	local ok, err = EventModifierService.Class.validateModifier(kind, "Add", value)
	if not ok then
		return false, err
	end
	if opts ~= nil and type(opts) ~= "table" then
		return false, "bad_pool"
	end
	local pool = opts and opts.Pool
	ok, err = EventModifierService.Class.validatePool(kind, pool, self._deps.pools)
	if not ok then
		return false, err
	end
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds > InventoryConfig.MaxBoostSeconds then
		return false, "bad_duration"
	end
	local now = self._deps.now()
	local failure: string? = nil
	data:Update(player, "Boosts", function(boosts)
		local active = boosts.Active
		for id, boost in active do
			if boost.ExpiresAt <= now then
				active[id] = nil
			end
		end
		local existing = active[boostId]
		if existing then
			if existing.Kind ~= kind then
				failure = "kind_mismatch"
				return boosts
			end
			if existing.Pool ~= pool then
				failure = "pool_mismatch"
				return boosts
			end
			existing.ExpiresAt = math.min(existing.ExpiresAt + seconds, now + InventoryConfig.MaxBoostSeconds)
			existing.Value = math.max(existing.Value, value)
		else
			active[boostId] = {
				Kind = kind,
				Value = value,
				ExpiresAt = now + seconds,
				Source = if type(source) == "string" then string.sub(source, 1, 64) else boostId,
				Pool = pool,
			}
		end
		return boosts
	end)
	if failure then
		return false, failure
	end
	return true
end

function Class.GetActive(self: any, player: any): { [string]: any }
	local boosts = self._deps.data:_peek(player, "Boosts")
	local result = {}
	if boosts == nil then
		return result
	end
	local now = self._deps.now()
	for id, boost in boosts.Active do
		if type(boost) == "table" and type(boost.ExpiresAt) == "number" and boost.ExpiresAt > now then
			result[id] = table.freeze(table.clone(boost))
		end
	end
	return result
end

-- poolId: the machine being rolled; nil leaves out every one-machine boost.
function Class.Aggregate(self: any, player: any, kind: string, poolId: string?): number
	local total = 0
	for _, boost in self:GetActive(player) do
		if boost.Kind == kind and type(boost.Value) == "number" and EventModifierService.Class.appliesTo(boost.Pool, poolId) then
			local limit = InventoryConfig.ModifierLimits[kind]
			total += math.clamp(boost.Value, 0, if limit then limit.Add else 0)
		end
	end
	return total
end

--------------------------------------------------------------------------------

local BoostService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().boosts
end

function BoostService.AddTimed(player: Player, boostId: string, kind: string, value: number, seconds: number, source: string?, opts: { Pool: string? }?)
	return shared():AddTimed(player, boostId, kind, value, seconds, source, opts)
end
function BoostService.GetActive(player: Player)
	return shared():GetActive(player)
end
function BoostService.Aggregate(player: Player, kind: string, poolId: string?)
	return shared():Aggregate(player, kind, poolId)
end

return BoostService
