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

Schema.CURRENT_VERSION = 3

-- Condition given to parts made before conditions existed (v2 saves). Must be the
-- condition whose stat multiplier is exactly 1 (Config.PartEconomy.Condition.Neutral),
-- so migrated stats don't change. ConfigValidator checks the two match.
Schema.LEGACY_CONDITION = 55

-- Top-level sub-tables that PlayerDataService.Update may replace, and who writes each one.
-- Only the owner (through the named service) changes an area. See SHARED_CONTRACTS.md section 2.
Schema.AREAS = {
	Currencies = "Person 1 via CurrencyService (everyone else calls CurrencyService)",
	Inventory = "Person 1 via InventoryService",
	Loadouts = "Person 1 via LoadoutService",
	Collection = "Person 1 via InventoryService",
	Boosts = "Person 1 via BoostService",
	Rng = "Person 1 via MachineService (pity counters)",
	Settings = "Person 1 via SettingsService",
	Stats = "Person 1 (other areas propose new counters)",
	Robots = "Person 2",
	Progression = "Person 4",
	Station = "Person 1 via StationService (welding station)",
	Controllers = "Person 1 via ControllerService (robot controllers)",
	Upgrades = "Person 4 (via CurrencyService.Purchase); Core reads levels",
	Tournaments = "Person 4",
	Entitlements = "Person 4 (game passes, developer product receipts)",
	Audit = "Person 1 via AdminService (support actions; never sent to the client)",
}

-- Fresh data for a brand-new player. `now` is os.time() at creation.
function Schema.default(now: number): { [string]: any }
	return {
		Version = Schema.CURRENT_VERSION,
		Currencies = {
			Scrap = 0,
			Credits = 0,
			Cores = 0,
			EventTokens = 0,
		},
		Inventory = {
			Components = {}, -- [Uid] = ComponentInstance
			Quarantine = {}, -- [Uid] = { Reason, Data }: components that failed validation, kept for support
		},
		Loadouts = {
			Active = 1,
			List = { { Slots = {} } }, -- Slots: [Category] = component Uid
		},
		Collection = {
			Discovered = {}, -- [DefinitionId] = { FirstAt, Count, Rarities = { [Rarity] = true } }
		},
		Boosts = {
			Active = {}, -- [BoostId] = { Kind, Value, ExpiresAt, Source }
		},
		Rng = {
			Pity = {}, -- [PoolId] = { [Rarity] = opens since last hit }
		},
		Settings = {}, -- [SettingId] = value; defaults come from Config.Settings
		Stats = {
			TotalClicks = 0,
			CritClicks = 0,
			ScrapFromClicks = 0,
			ScrapFromAuto = 0,
			MachinesOpened = 0,
			ComponentsObtained = 0,
			ScrapFromOffline = 0,
			AutoClicks = 0, -- accessibility auto-clicks (never counted in TotalClicks)
			ScrapFromAutoClicks = 0,
			FirstJoin = now,
			LastJoin = now, -- set on every load
			LastSeen = now, -- set on every save; offline earnings use LastJoin - LastSeen
			OfflinePaidAt = 0, -- LastJoin of the session whose offline earnings were paid
			-- LastOffline = { Scrap, Seconds, At }: the latest offline payout (At = that session's LastJoin)
		},
		Robots = {},
		-- Older saves also hold DailyRewards, Missions, Achievements, Milestones, Seen, Weekly.Due and Season.QuestStart/QuestsDone:
		-- unused since those systems were removed, and left alone.
		Progression = {},
		Station = { Level = 1 }, -- { Level }: the welding station (Config.Weld)
		Controllers = { Owned = {} }, -- { Owned = { [id] = true }, Equipped = id? } (Config.Controllers)
		Upgrades = {}, -- [UpgradeId] = level
		Tournaments = {},
		Entitlements = {},
		Audit = {
			Admin = {}, -- list of { At, Action, Note, Ok, Detail }, newest last, capped by AdminService
			TesterGrants = {}, -- [grant Key] = true once paid (AdminService.ApplyTesterGrants)
		},
	}
end

-- Migrations[n] upgrades version-n data to version n + 1, returning the new table.
-- Missing areas/fields are filled by reconcile() after migration, so a step only
-- needs to handle data whose MEANING changed.
Schema.Migrations = {} :: { [number]: (data: { [string]: any }) -> { [string]: any } }

-- v1 -> v2: ComponentInstance gained rarity, rolled stats, mutation etc.
-- v1 components can't be converted safely, so they are moved to Inventory.Quarantine
-- (kept, never deleted) for a later conversion or support review.
Schema.Migrations[1] = function(data)
	local inventory = if type(data.Inventory) == "table" then data.Inventory else {}
	local oldComponents = if type(inventory.Components) == "table" then inventory.Components else {}
	local quarantine = {}
	for uid, component in oldComponents do
		quarantine[tostring(uid)] = { Reason = "v1 component format", Data = component }
	end
	data.Inventory = { Components = {}, Quarantine = quarantine }
	data.Version = 2
	return data
end

-- v2 -> v3: parts gained Condition, upgrade Level and RolledStats (the roll before upgrades).
-- Existing parts keep their exact stats: RolledStats = Stats, Level 0, the neutral condition.
-- Anything that isn't a part-shaped table is left alone; InventoryService.ValidateAll
-- quarantines it on load, as before.
Schema.Migrations[2] = function(data)
	local inventory = data.Inventory
	if type(inventory) == "table" and type(inventory.Components) == "table" then
		for _, component in inventory.Components do
			if type(component) == "table" and type(component.Stats) == "table" then
				if component.RolledStats == nil then
					local rolled = {}
					for stat, value in component.Stats do
						rolled[stat] = value
					end
					component.RolledStats = rolled
				end
				if component.Condition == nil then
					component.Condition = Schema.LEGACY_CONDITION
				end
				if component.Level == nil then
					component.Level = 0
				end
			end
		end
	end
	data.Version = 3
	return data
end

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
