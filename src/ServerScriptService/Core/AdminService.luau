--!strict
--[[
	AdminService
	Owner: Person 1 (Core)

	Support tools for fixing a player's data by hand. SERVER ONLY: there is no
	remote, so no client can call any of this. Use it from other server scripts
	or from the Studio command bar while a server is running, e.g.

	  local Admin = require(game.ServerScriptService.Core.AdminService)
	  Admin.GrantCurrency(game.Players.SomeName, "Scrap", 500, "refund: ticket 42")

	Every call needs a `note` (1-200 characters: who did it and why). Every call,
	successful or not, is recorded in the player's `Audit.Admin` list (saved with
	their data, newest last, capped at MAX_AUDIT) and written to the server log.
	The Audit area is never sent to the client.

	  AdminService.GrantCurrency(player, currency, amount, note) -> (ok, newBalanceOrErr)
	  AdminService.RemoveCurrency(player, currency, amount, note) -> (ok, newBalanceOrErr)
	  AdminService.GrantComponent(player, definitionId, rarity, note, opts?) -> (component?, isNewOrErr)
	      opts = { Mutation: string? }. YIELDS if the item is serialized.
	  AdminService.ListQuarantine(player) -> { { Uid, Reason, Data } }?   (read-only)
	  AdminService.RestoreQuarantined(player, uid, note) -> (ok, err?)
	      Moves a quarantined component back into the inventory, only if it now passes
	      ComponentValidator. Components in an old format (e.g. "v1 component format")
	      can't be restored: grant a replacement with GrantComponent instead.
	  AdminService.GetSuspicion(player) -> { [reason]: count }   (current minute)
	Tester grants (Core.TesterGrants, by UserId) are paid automatically when a listed player's
	data loads: Class:ApplyTesterGrants(player, list) pays each grant whose Key isn't in
	Audit.TesterGrants yet, audits it, and marks the Key so it is paid once per account.
	  AdminService.GetAudit(player) -> { entry }?               (read-only)

	Errors: "bad_note", "not_loaded", "not_found", "invalid", "duplicate_uid", "full",
	        plus anything CurrencyService / InventoryService return.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)

local Class = {}
Class.__index = Class

Class.MAX_AUDIT = 100
Class.MAX_NOTE = 200

export type Deps = {
	data: any,
	inventory: any,
	currency: any,
	suspicion: any,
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

local function validNote(note: any): boolean
	return type(note) == "string" and #note >= 1 and #note <= Class.MAX_NOTE and utf8.len(note) ~= nil
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps }, Class)
end

-- Records one admin action in the player's Audit area and the server log.
function Class._audit(self: any, player: any, action: string, note: any, ok: boolean, detail: string)
	local deps: Deps = self._deps
	local safeNote = if validNote(note) then note else "(missing note)"
	deps.log(`[Admin] {tostring(player and player.Name)} ({tostring(player and player.UserId)}): {action} {detail} -> {if ok then "ok" else "FAILED"} | {safeNote}`)
	if not deps.data:IsLoaded(player) then
		return
	end
	local entry = { At = deps.now(), Action = action, Note = safeNote, Ok = ok, Detail = string.sub(detail, 1, 200) }
	deps.data:Update(player, "Audit", function(audit)
		local list = if type(audit.Admin) == "table" then audit.Admin else {}
		table.insert(list, entry)
		while #list > Class.MAX_AUDIT do
			table.remove(list, 1)
		end
		audit.Admin = list
		return audit
	end)
end

-- Common checks; returns an error code or nil.
function Class._precheck(self: any, player: any, note: any): string?
	if not validNote(note) then
		return "bad_note"
	end
	if not self._deps.data:IsLoaded(player) then
		return "not_loaded"
	end
	return nil
end

function Class.GrantCurrency(self: any, player: any, currency: string, amount: number, note: string): (boolean, any)
	local detail = `{tostring(currency)} +{tostring(amount)}`
	local err = self:_precheck(player, note)
	if err then
		self:_audit(player, "GrantCurrency", note, false, `{detail} ({err})`)
		return false, err
	end
	local ok, result = self._deps.currency:Add(player, currency, amount, "Admin")
	self:_audit(player, "GrantCurrency", note, ok, if ok then detail else `{detail} ({tostring(result)})`)
	return ok, result
end

function Class.RemoveCurrency(self: any, player: any, currency: string, amount: number, note: string): (boolean, any)
	local detail = `{tostring(currency)} -{tostring(amount)}`
	local err = self:_precheck(player, note)
	if err then
		self:_audit(player, "RemoveCurrency", note, false, `{detail} ({err})`)
		return false, err
	end
	local ok, result = self._deps.currency:Spend(player, currency, amount, "Admin")
	self:_audit(player, "RemoveCurrency", note, ok, if ok then detail else `{detail} ({tostring(result)})`)
	return ok, result
end

function Class.GrantComponent(self: any, player: any, definitionId: string, rarity: string, note: string, opts: any?): (any?, any)
	local detail = `{tostring(definitionId)} {tostring(rarity)}`
	local err = self:_precheck(player, note)
	if err then
		self:_audit(player, "GrantComponent", note, false, `{detail} ({err})`)
		return nil, err
	end
	local mutation = if type(opts) == "table" then opts.Mutation else nil
	local component, result = self._deps.inventory:GrantSpecific(player, definitionId, rarity, "Admin", { Mutation = mutation })
	if component then
		self:_audit(player, "GrantComponent", note, true, `{detail} uid={component.Uid}`)
	else
		self:_audit(player, "GrantComponent", note, false, `{detail} ({tostring(result)})`)
	end
	return component, result
end

-- Pays the one-time grants in `list` that this account hasn't received. Returns how many were paid.
function Class.ApplyTesterGrants(self: any, player: any, list: { any }?): number
	if type(list) ~= "table" or not self._deps.data:IsLoaded(player) then
		return 0
	end
	local paid = 0
	for _, grant in list do
		local audit = self._deps.data:_peek(player, "Audit")
		local done = audit and type(audit.TesterGrants) == "table" and audit.TesterGrants[grant.Key] == true
		if not done and type(grant.Key) == "string" then
			-- Mark first, so a failure can't lead to a double payment on a retry.
			self._deps.data:Update(player, "Audit", function(a)
				a.TesterGrants = if type(a.TesterGrants) == "table" then a.TesterGrants else {}
				a.TesterGrants[grant.Key] = true
				return a
			end)
			local ok = self:GrantCurrency(player, grant.Currency, grant.Amount, `{grant.Note} [{grant.Key}]`)
			if ok then
				paid += 1
			end
		end
	end
	return paid
end

function Class.ListQuarantine(self: any, player: any): { any }?
	local inventory = self._deps.data:_peek(player, "Inventory")
	if inventory == nil then
		return nil
	end
	local list = {}
	for uid, entry in inventory.Quarantine do
		table.insert(list, frozen({ Uid = uid, Reason = entry.Reason, Data = entry.Data }))
	end
	table.sort(list, function(a, b)
		return a.Uid < b.Uid
	end)
	return table.freeze(list)
end

function Class.RestoreQuarantined(self: any, player: any, uid: string, note: string): (boolean, string?)
	local detail = `uid={tostring(uid)}`
	local function fail(code: string): (boolean, string?)
		self:_audit(player, "RestoreQuarantined", note, false, `{detail} ({code})`)
		return false, code
	end
	local err = self:_precheck(player, note)
	if err then
		return fail(err)
	end
	local inventory = self._deps.data:_peek(player, "Inventory")
	local entry = if type(uid) == "string" then inventory.Quarantine[uid] else nil
	if entry == nil then
		return fail("not_found")
	end
	local component = entry.Data
	local valid = ComponentValidator.validate(component)
	if not valid or component.Uid ~= uid then
		return fail("invalid")
	end
	if inventory.Components[uid] ~= nil then
		return fail("duplicate_uid")
	end
	if not self._deps.inventory:HasSpace(player, 1) then
		return fail("full")
	end
	-- One Update moves it, so it is never in both places or neither.
	self._deps.data:Update(player, "Inventory", function(inv)
		inv.Components[uid] = inv.Quarantine[uid].Data
		inv.Quarantine[uid] = nil
		return inv
	end)
	self._deps.inventory.Changed:Fire(player, { Added = { frozen(self._deps.data:_peek(player, "Inventory").Components[uid]) }, Removed = {} })
	self:_audit(player, "RestoreQuarantined", note, true, detail)
	return true, nil
end

function Class.GetSuspicion(self: any, player: any): { [string]: number }
	return self._deps.suspicion:GetCounts(player)
end

function Class.GetAudit(self: any, player: any): { any }?
	local audit = self._deps.data:_peek(player, "Audit")
	if audit == nil then
		return nil
	end
	return frozen(audit.Admin or {})
end

--------------------------------------------------------------------------------

local AdminService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().admin
end

function AdminService.GrantCurrency(player: Player, currency: string, amount: number, note: string)
	return shared():GrantCurrency(player, currency, amount, note)
end
function AdminService.RemoveCurrency(player: Player, currency: string, amount: number, note: string)
	return shared():RemoveCurrency(player, currency, amount, note)
end
function AdminService.GrantComponent(player: Player, definitionId: string, rarity: string, note: string, opts: any?)
	return shared():GrantComponent(player, definitionId, rarity, note, opts)
end
function AdminService.ListQuarantine(player: Player)
	return shared():ListQuarantine(player)
end
function AdminService.RestoreQuarantined(player: Player, uid: string, note: string)
	return shared():RestoreQuarantined(player, uid, note)
end
function AdminService.GetSuspicion(player: Player)
	return shared():GetSuspicion(player)
end
function AdminService.GetAudit(player: Player)
	return shared():GetAudit(player)
end

return AdminService
