--!strict
--[[
	LimitBonuses
	Owner: Person 1 (Core). Written by Person 4 (game passes) through the services' SetBonus calls.

	Live extra inventory space and loadout slots on top of upgrades, e.g. from a game pass.
	Nothing is saved: the owner sets a bonus while the benefit applies and sets 0 when it ends
	(a free trial or refund), and everything is forgotten when the player leaves.

	Each source (e.g. "Pass:ExtraLoadouts") sets its own amount; amounts from all sources add up,
	and the total is capped by Config.Inventory.MaxBonus. Losing a bonus never removes anything:
	a player over the limit keeps every part and preset but can't add more until under it again.

	bonuses:Set(player, kind, source, amount) -> (ok, err?)   kind = "Capacity" | "Loadouts"
	bonuses:Get(player, kind) -> number                       capped total
	bonuses:Forget(player)
	bonuses.Changed (player, kind)                            only when the capped total changes

	Errors: "bad_kind", "bad_source", "bad_amount"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InventoryConfig = require(ReplicatedStorage.Config.Inventory)
local Signal = require(ReplicatedStorage.Shared.Signal)

local Class = {}
Class.__index = Class

function Class.new()
	return setmetatable({
		_byPlayer = {} :: { [any]: { [string]: { [string]: number } } },
		Changed = Signal.new(),
	}, Class)
end

function Class.Get(self: any, player: any, kind: string): number
	local cap = InventoryConfig.MaxBonus[kind]
	local kinds = self._byPlayer[player]
	if cap == nil or kinds == nil or kinds[kind] == nil then
		return 0
	end
	local total = 0
	for _, amount in kinds[kind] do
		total += amount
	end
	return math.min(total, cap)
end

function Class.Set(self: any, player: any, kind: string, source: string, amount: number): (boolean, string?)
	if InventoryConfig.MaxBonus[kind] == nil then
		return false, "bad_kind"
	end
	if type(source) ~= "string" or source == "" or #source > 64 then
		return false, "bad_source"
	end
	if type(amount) ~= "number" or amount ~= math.floor(amount) or amount < 0 or amount > InventoryConfig.MaxBonus[kind] then
		return false, "bad_amount"
	end
	local before = self:Get(player, kind)
	local kinds = self._byPlayer[player]
	if kinds == nil then
		if amount == 0 then
			return true, nil
		end
		kinds = {}
		self._byPlayer[player] = kinds
	end
	local sources = kinds[kind]
	if sources == nil then
		sources = {}
		kinds[kind] = sources
	end
	sources[source] = if amount > 0 then amount else nil
	if self:Get(player, kind) ~= before then
		self.Changed:Fire(player, kind)
	end
	return true, nil
end

function Class.Forget(self: any, player: any)
	self._byPlayer[player] = nil
end

return Class
