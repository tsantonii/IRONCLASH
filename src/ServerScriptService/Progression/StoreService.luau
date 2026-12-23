--!strict
--[[
	StoreService
	Owner: Person 4 (Economy and Progression). Items: Config.Store.

	Game passes and developer products. The client can only ask to open Roblox's own purchase window; what a
	player owns or paid for always comes from Roblox, on the server.

	  service:GetStore(player) -> { Passes, Products }    yields the first time (policy check)
	  service:Buy(player, kind, key) -> (ok, err?)         opens the purchase window; yields
	      err = "bad_item" | "not_for_sale" | "restricted" | "owned" | "not_loaded" | "boost_full" | "space_full"
	  service:OnReceipt(info) -> boolean                   MarketplaceService.ProcessReceipt; true = PurchaseGranted
	  service:PlayerLoaded(player)                         call when data has loaded, before anything else
	  service:RefreshPasses(player)                        yields; on join, on a timer, after a purchase window closes
	  service:HasPass(player, key), :Modifier(player, kind), :CreditBonus, :ProductionSpeed, :UnlocksProduction   no yields

	Passes are never saved: benefits follow what Roblox says now, so a free trial or refund ends by itself.

	Receipts. Roblox repeats a receipt until it is told "granted", sometimes to two servers, sometimes after it was
	granted. The PurchaseId is saved in Entitlements.Receipts in the same step as the reward, and Core's session
	lock means one server owns that data, so a repeat never pays twice. Roblox is told "granted" only once that
	save is known to be stored:
	  * deps.saveNow(player) -> boolean, if Core offers it (proposed as PlayerDataService.SaveNow, SHARED_CONTRACTS 15.5)
	  * otherwise on a later visit, when the purchase is already in the data as it was loaded. The player has the
	    reward the whole time; only Roblox's confirmation waits. That is a safety net for old receipts: without
	    SaveNow, products are hidden and can't be bought.

	Notice: { Type = "Purchase", Key, DisplayName, Granted }.
]]

local Rewards = require(script.Parent.Rewards)

local ODDS_KINDS = { Luck = true, MutationChance = true }

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Store
	-- { OwnsPass(userId, passId) (yields, may error), PromptPass(player, id), PromptProduct(player, id) }
	market: any,
	getPlayer: (userId: number) -> any?,
	saveNow: ((player: any) -> boolean)?,
	passesChanged: (player: any) -> (),
	notify: (player: any, payload: any) -> (),
}

function Class.new(deps: Deps)
	local byProductId = {}
	for key, product in deps.config.Products do
		if product.Id > 0 then
			byProductId[product.Id] = key
		end
	end
	return setmetatable({
		_deps = deps,
		_byProductId = byProductId,
		_passes = {} :: { [any]: { [string]: boolean } },
		_stored = {} :: { [any]: { [string]: boolean } }, -- PurchaseIds that were in the data when it loaded
	}, Class)
end

-- Does this item change random odds? Then it is a paid random item under Roblox's rules.
local function changesOdds(item: any): boolean
	for _, m in item.Modifiers or {} do
		if ODDS_KINDS[m.Kind] then
			return true
		end
	end
	for _, r in item.Rewards or {} do
		if r.Kind == "Boost" and ODDS_KINDS[r.Modifier] then
			return true
		end
	end
	return false
end

local function sorted(items: any): { string }
	local keys = {}
	for key in items do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return items[a].Order < items[b].Order
	end)
	return keys
end

---------------------------------------------------------------- Passes

function Class.RefreshPasses(self: any, player: any)
	local deps: Deps = self._deps
	local old = self._passes[player] or {}
	local owned, changed = {}, false
	for key, pass in deps.config.Passes do
		if pass.Id > 0 then
			local ok, result = pcall(deps.market.OwnsPass, player.UserId, pass.Id)
			if ok then
				owned[key] = result == true
			else
				owned[key] = old[key] == true -- Roblox didn't answer: keep the last answer, never invent one
				deps.core.log(`[Store] pass check failed for {key}: {tostring(result)}`)
			end
			if owned[key] ~= (old[key] == true) then
				changed = true
			end
		end
	end
	if deps.getPlayer(player.UserId) ~= player then
		return -- left while we asked
	end
	self._passes[player] = owned
	if changed then
		deps.passesChanged(player)
	end
end

function Class.HasPass(self: any, player: any, key: string): boolean
	local owned = self._passes[player]
	return owned ~= nil and owned[key] == true
end

-- (add, multiply) for one Core modifier kind, from every owned pass.
function Class.Modifier(self: any, player: any, kind: string): (number, number)
	local add, mult = 0, 1
	for key, has in self._passes[player] or {} do
		if has then
			for _, m in self._deps.config.Passes[key].Modifiers do
				if m.Kind == kind then
					if m.Mode == "Multiply" then
						mult *= m.Value
					else
						add += m.Value
					end
				end
			end
		end
	end
	return add, mult
end

function Class._passField(self: any, player: any, field: string, combine: (any) -> ())
	for key, has in self._passes[player] or {} do
		local value = self._deps.config.Passes[key][field]
		if has and value ~= nil then
			combine(value)
		end
	end
end

function Class.CreditBonus(self: any, player: any): number
	local total = 0
	self:_passField(player, "CreditBonus", function(v)
		total += v
	end)
	return total
end

function Class.ProductionSpeed(self: any, player: any): number
	local speed = 1
	self:_passField(player, "Production", function(v)
		speed *= v
	end)
	return speed
end

function Class.UnlocksProduction(self: any, player: any): boolean
	local unlocked = false
	self:_passField(player, "UnlocksProduction", function(v)
		unlocked = unlocked or v == true
	end)
	return unlocked
end

---------------------------------------------------------------- Shop

-- Why this item can't be bought by this player right now, or nil. May yield (policy).
function Class._problem(self: any, player: any, kind: string, key: string, item: any): string?
	local core = self._deps.core
	if item.Id <= 0 or (kind == "Product" and self._deps.saveNow == nil) then
		return "not_for_sale"
	end
	if kind == "Pass" and self:HasPass(player, key) then
		return "owned"
	end
	if changesOdds(item) and core.isRestricted(player) then
		return "restricted"
	end
	if kind == "Product" then
		return Rewards.check(core, player, item.Rewards) -- never sell boost time that couldn't be given
	end
	return nil
end

function Class.GetStore(self: any, player: any): any
	local config = self._deps.config
	local function list(kind: string, items: any): { any }
		local result = {}
		for _, key in sorted(items) do
			local item = items[key]
			local problem = self:_problem(player, kind, key, item)
			-- Items that don't exist or may not be offered to this player aren't shown at all.
			if problem ~= "not_for_sale" and problem ~= "restricted" then
				table.insert(result, {
					Key = key, Id = item.Id, DisplayName = item.DisplayName, Description = item.Description,
					Owned = kind == "Pass" and self:HasPass(player, key), Blocked = if problem ~= "owned" then problem else nil,
					ChangesOdds = changesOdds(item),
				})
			end
		end
		return result
	end
	return { Passes = list("Pass", config.Passes), Products = list("Product", config.Products) }
end

function Class.Buy(self: any, player: any, kind: string, key: string): (boolean, string?)
	local deps: Deps = self._deps
	local items = if kind == "Pass" then deps.config.Passes elseif kind == "Product" then deps.config.Products else nil
	local item = items and items[key]
	if item == nil then
		return false, "bad_item"
	end
	local problem = self:_problem(player, kind, key, item)
	if problem then
		return false, problem
	end
	if kind == "Pass" then
		deps.market.PromptPass(player, item.Id)
	else
		deps.market.PromptProduct(player, item.Id)
	end
	return true, nil
end

---------------------------------------------------------------- Receipts

function Class.PlayerLoaded(self: any, player: any)
	if self._stored[player] then
		return -- only the first look is proof: later receipts are in memory, maybe not saved yet
	end
	local stored = {}
	for _, receipt in (self._deps.core.area(player, "Entitlements") or {}).Receipts or {} do
		stored[receipt.Id] = true
	end
	self._stored[player] = stored
	Rewards.applySpace(self._deps.core, player)
end

local function findReceipt(receipts: any, purchaseId: string): boolean
	for _, receipt in receipts or {} do
		if receipt.Id == purchaseId then
			return true
		end
	end
	return false
end

function Class.OnReceipt(self: any, info: any): boolean
	local deps: Deps = self._deps
	local core = deps.core
	local key = self._byProductId[info.ProductId]
	if key == nil then
		core.log(`[Store] receipt for unknown product {tostring(info.ProductId)}; not granted`)
		return false
	end
	local player = deps.getPlayer(info.PlayerId)
	if player == nil or not core.isLoaded(player) or self._stored[player] == nil then
		return false -- Roblox asks again when they are back
	end
	local purchaseId = tostring(info.PurchaseId)
	if self._stored[player][purchaseId] then
		return true -- granted and saved on an earlier visit
	end

	if not findReceipt(core.area(player, "Entitlements").Receipts, purchaseId) then
		local product = deps.config.Products[key]
		local problem = Rewards.check(core, player, product.Rewards)
		if problem then
			core.log(`[Store] {key} for {player.UserId} waits: {problem}`)
			return false
		end
		-- Record and reward in one go; nothing here yields, so two callbacks can't both get this far.
		core.update(player, "Entitlements", function(e)
			e.Receipts = e.Receipts or {}
			table.insert(e.Receipts, { Id = purchaseId, Key = key, At = core.now() })
			while #e.Receipts > deps.config.MaxReceipts do
				table.remove(e.Receipts, 1)
			end
			return e
		end)
		local granted = Rewards.grant(core, player, product.Rewards, "Store:" .. key)
		deps.notify(player, { Type = "Purchase", Key = key, DisplayName = product.DisplayName, Granted = granted })
	end

	if deps.saveNow then
		local ok, saved = pcall(deps.saveNow, player)
		return ok and saved == true
	end
	return false
end

function Class.Forget(self: any, player: any)
	self._passes[player] = nil
	self._stored[player] = nil
end

return { new = Class.new, Class = Class, changesOdds = changesOdds }
