--!strict
--[[
	PaidRandomPolicy
	Owner: Person 1 (Core). Used by MachineService; Person 4 uses it for trading and shop UI rules.

	Wraps PolicyService:GetPolicyInfoForPlayerAsync with caching and FAIL-CLOSED
	behaviour: if the policy can't be read, the player is treated as restricted
	(no paid random items, no trading of paid items) until a later call succeeds.

	  PaidRandomPolicy.IsRestricted(player) -> boolean     -- ArePaidRandomItemsRestricted
	  PaidRandomPolicy.IsPaidTradingAllowed(player) -> boolean  -- IsPaidItemTradingAllowed
	Both YIELD on the first call per player.
]]

local Class = {}
Class.__index = Class

export type Deps = {
	getPolicy: (player: any) -> any, -- PolicyService:GetPolicyInfoForPlayerAsync in the game
	log: (string) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _cache = {} :: { [any]: any } }, Class)
end

function Class._info(self: any, player: any): any?
	local cached = self._cache[player]
	if cached then
		return cached
	end
	local ok, info = pcall(self._deps.getPolicy, player)
	if not ok or type(info) ~= "table" then
		self._deps.log(`[PaidRandomPolicy] policy lookup failed for {tostring(player.Name)}: {tostring(info)}`)
		return nil
	end
	self._cache[player] = info
	return info
end

function Class.IsRestricted(self: any, player: any): boolean
	local info = self:_info(player)
	if info == nil then
		return true -- fail closed
	end
	return info.ArePaidRandomItemsRestricted ~= false
end

function Class.IsPaidTradingAllowed(self: any, player: any): boolean
	local info = self:_info(player)
	if info == nil then
		return false -- fail closed
	end
	return info.IsPaidItemTradingAllowed == true
end

function Class.Forget(self: any, player: any)
	self._cache[player] = nil
end

--------------------------------------------------------------------------------

local PaidRandomPolicy = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().policy
end

function PaidRandomPolicy.IsRestricted(player: Player): boolean
	return shared():IsRestricted(player)
end
function PaidRandomPolicy.IsPaidTradingAllowed(player: Player): boolean
	return shared():IsPaidTradingAllowed(player)
end

return PaidRandomPolicy
