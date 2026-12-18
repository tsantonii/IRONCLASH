--!strict
--[[
	Schema
	Owner: Person 1 (Core)

	The shape of saved player data, its defaults, and migrations between versions.
	Pure logic: no Roblox services, so it can be unit tested.

	To change the schema:
	  1. Bump CURRENT_VERSION.
	  2. Add Migrations[oldVersion] that turns oldVersion data into oldVersion + 1 data.
	  3. Update Schema.default() and SHARED_CONTRACTS.md.
]]

local Schema = {}

Schema.CURRENT_VERSION = 1

-- Top-level sub-tables that PlayerDataService.Update may replace.
-- Each one is owned by one area (see SHARED_CONTRACTS.md).
Schema.AREAS = {
	Currencies = true, -- Person 4 (via CurrencyService)
	Inventory = true, -- Person 1 (via InventoryService)
	Robots = true, -- Person 2
	Progression = true, -- Person 4
	Stats = true, -- Person 1
}

-- Fresh data for a brand-new player. `now` is os.time() at creation.
function Schema.default(now: number): { [string]: any }
	return {
		Version = Schema.CURRENT_VERSION,
		Currencies = {
			Scrap = 0,
			Credits = 0,
			Cores = 0,
		},
		Inventory = {
			Components = {},
		},
		Robots = {},
		Progression = {},
		Stats = {
			TotalClicks = 0,
			FirstJoin = now,
			LastJoin = now,
		},
	}
end

-- Migrations[n] upgrades version-n data to version n + 1, returning the new table.
Schema.Migrations = {} :: { [number]: (data: { [string]: any }) -> { [string]: any } }

-- Returns a deep copy of a plain-data value.
function Schema.deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[Schema.deepCopy(k)] = Schema.deepCopy(v)
	end
	return copy :: any
end

-- Returns a deep copy that cannot be modified (table.freeze at every level).
function Schema.frozenCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = Schema.frozenCopy(v)
	end
	return table.freeze(copy) :: any
end

-- Fills in any keys that exist in `template` but are missing from `data`, recursively.
-- Never overwrites existing values and never removes extra keys. Mutates and returns `data`.
function Schema.reconcile(data: { [string]: any }, template: { [string]: any }): { [string]: any }
	for key, templateValue in template do
		local current = data[key]
		if current == nil then
			data[key] = Schema.deepCopy(templateValue)
		elseif type(current) == "table" and type(templateValue) == "table" then
			Schema.reconcile(current, templateValue)
		end
	end
	return data
end

-- Upgrades `data` to CURRENT_VERSION using Migrations.
-- Returns (data, nil) on success or (nil, errorMessage) if it can't be upgraded safely.
function Schema.migrate(data: { [string]: any }): ({ [string]: any }?, string?)
	local version = data.Version
	if type(version) ~= "number" then
		return nil, "data has no Version"
	end
	if version > Schema.CURRENT_VERSION then
		-- Written by a newer server. Loading it here could drop fields on save.
		return nil, `data version {version} is newer than this server's {Schema.CURRENT_VERSION}`
	end
	local current = data
	while current.Version < Schema.CURRENT_VERSION do
		local step = Schema.Migrations[current.Version]
		if not step then
			return nil, `no migration from version {current.Version}`
		end
		local fromVersion = current.Version
		current = step(current)
		if type(current) ~= "table" or current.Version ~= fromVersion + 1 then
			return nil, `migration from version {fromVersion} did not produce version {fromVersion + 1}`
		end
	end
	return current, nil
end

-- True if `value` can be saved to a DataStore as-is:
-- only nil/boolean/number/string/tables, finite numbers, string keys
-- (or 1..n array keys), and no cycles.
function Schema.isStorable(value: any): (boolean, string?)
	local seen = {}
	local function check(v: any, path: string): (boolean, string?)
		local t = type(v)
		if t == "nil" or t == "boolean" or t == "string" then
			return true
		elseif t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				return false, `{path} is not a finite number`
			end
			return true
		elseif t == "table" then
			if seen[v] then
				return false, `{path} contains a cycle`
			end
			seen[v] = true
			local count = 0
			local hasStringKey, hasNumberKey = false, false
			for k, child in v do
				count += 1
				if type(k) == "string" then
					hasStringKey = true
				elseif type(k) == "number" then
					hasNumberKey = true
				else
					return false, `{path} has a {type(k)} key`
				end
				local ok, err = check(child, `{path}.{tostring(k)}`)
				if not ok then
					return false, err
				end
			end
			if hasNumberKey then
				if hasStringKey then
					return false, `{path} mixes string and number keys`
				end
				if #v ~= count then
					return false, `{path} is a sparse array`
				end
			end
			seen[v] = nil
			return true
		else
			return false, `{path} is a {t}`
		end
	end
	return check(value, "data")
end

return Schema
