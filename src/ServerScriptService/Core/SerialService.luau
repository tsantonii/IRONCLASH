--!strict
--[[
	SerialService
	Owner: Person 1 (Core). Server-only, used by MachineService and InventoryService.

	Hands out global serial numbers (#1, #2, ...) for Serialized rarities and
	limited editions (definition.EditionCap), shared across ALL servers through a
	DataStore counter per definition (key "Serial_<DefinitionId>", store "Serials").

	  serials:Next(definitionId, cap?) -> (serial: number?, err: string?)
	      err = "sold_out" when the cap is reached, "unavailable" when the DataStore failed.
	      YIELDS (DataStore call). Never call it inside PlayerDataService.Update.

	If a grant fails after a serial was taken, that serial is simply never used
	(a gap), which is safe: serials are never handed out twice.
	Without DataStores (Studio without API access) serials are per-server and in memory.
]]

local Class = {}
Class.__index = Class

export type Deps = {
	store: any?, -- DataStore with UpdateAsync, or nil for memory-only
	wait: (number) -> (),
	log: (string) -> (),
	attempts: number,
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _memory = {} :: { [string]: number } }, Class)
end

function Class.Next(self: any, definitionId: string, cap: number?): (number?, string?)
	local key = "Serial_" .. definitionId
	local deps: Deps = self._deps
	if deps.store == nil then
		local n = self._memory[key] or 0
		if cap and n >= cap then
			return nil, "sold_out"
		end
		self._memory[key] = n + 1
		return n + 1, nil
	end
	for attempt = 1, deps.attempts do
		local soldOut = false
		local result: number? = nil
		local ok, err = pcall(function()
			deps.store:UpdateAsync(key, function(old: any)
				local n = if type(old) == "number" then old else 0
				if cap and n >= cap then
					soldOut = true
					return nil
				end
				result = n + 1
				return n + 1
			end)
		end)
		if ok then
			if soldOut then
				return nil, "sold_out"
			end
			return result, nil
		end
		deps.log(`[SerialService] {key} attempt {attempt} failed: {tostring(err)}`)
		if attempt < deps.attempts then
			deps.wait(1)
		end
	end
	return nil, "unavailable"
end

return Class
