--!strict
--[[
	MarketService
	Owner: Person 4 (Economy and Progression)

	The player market across every server: list a part for Cores, buy someone's part even while they're
	offline. Config.Market; how it stays safe is in documentation/ECONOMY.md section 7b.

	  service:Browse(player, filter?) -> (view?, err?)      yields
	  service:List(player, uid, price) -> (listing?, err?)  yields
	  service:Cancel(player, id) -> (ok, err?)              yields
	  service:Buy(player, id, price) -> (part?, err?)       yields; price = the price the player saw
	  service:Settle(player)                                yields; sold, expired, cancelled and waiting
	                                                        listings and purchases are finished here
	  service:Update()                                      about once a second
	  service:Forget(player)

	Where a part is at every moment (one place only, so it can't be copied or lost):
	  - in the seller's inventory, or
	  - in the seller's own data (Progression.Market.Listings[id]) while listed, taken out of the inventory in
	    the same change, or
	  - in the buyer's inventory, after the shared record says "Sold" to that buyer.
	The shared record (deps.store, one per listing) decides between buyer and seller: buying and cancelling
	both change it only while it is "Open", so exactly one of them wins. A buyer's Cores are taken and the
	purchase written to their own data (Market.Pending) before the record is claimed, so a crash at any point
	is finished by Settle on the next server: deliver if the record says Sold to them, else refund.

	deps.store (nil = the market is closed; every call may error):
	  get(id) -> record?                 fresh read, no cache
	  update(id, fn(old) -> new?) -> record?      atomic; fn returning nil changes nothing; returns what is stored
	  indexSet(id, entry, price, seconds)  indexRemove(id)  indexRange(count) -> { entry }   shared browse list
	deps.core: the economy's Core adapter (ProgressionRoot), plus takeOut and putBack (InventoryService).
]]

local Metrics = require(script.Parent.Metrics)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any,
	store: any?,
	saveNow: ((player: any) -> boolean)?,
	notify: (player: any, payload: any) -> (),
	newId: () -> string,
}

function Class.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_busy = {} :: { [any]: boolean },
		_nextSweep = {} :: { [any]: number },
		_cache = nil :: any,
		_cacheAt = -math.huge,
	}, Class)
end

function Class.IsOpen(self: any): boolean
	local d = self._deps
	return d.config.Enabled == true and d.store ~= nil and d.saveNow ~= nil and d.core.takeOut ~= nil and d.core.putBack ~= nil
end

local function market(core: any, player: any): any
	local progression = core.area(player, "Progression")
	local m = progression and progression.Market
	return m or { Listings = {}, Pending = {}, History = {} }
end

local function count(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

-- Changes Progression.Market. Never yields.
local function edit(core: any, player: any, fn: (any) -> ())
	core.update(player, "Progression", function(p)
		local m = p.Market or {}
		m.Listings = m.Listings or {}
		m.Pending = m.Pending or {}
		m.History = m.History or {}
		fn(m)
		p.Market = m
		return p
	end)
end

local function remember(self: any, m: any, entry: any)
	table.insert(m.History, 1, entry)
	while #m.History > self._deps.config.HistorySize do
		table.remove(m.History)
	end
end

local function call(fn: (...any) -> any, ...: any): (boolean, any)
	return pcall(fn, ...)
end

-- Why this player can't use the market right now, or nil. May yield (policy, first call).
function Class._playerProblem(self: any, player: any): string?
	local core, config = self._deps.core, self._deps.config
	if not self:IsOpen() then
		return "unavailable"
	end
	if not core.isLoaded(player) then
		return "not_loaded"
	end
	if (player.AccountAge or 0) < config.MinAccountAgeDays or not Metrics.requirements(Metrics.reader(core, player), config.Requires) then
		return "locked_feature"
	end
	if not core.isPaidTradingAllowed(player) then
		return "restricted"
	end
	return nil
end

-- Written where a listing never arrived, so a late write (it only creates) can't list the part after all.
local function tombstone(id: string, player: any): any
	return { Id = id, SellerId = player.UserId, State = "Cancelled" }
end

local function payout(config: any, price: number): number
	return price - math.floor(price * config.FeePercent / 100)
end

-- What a buyer sees of a listing: the whole part, so stats, level and condition are visible.
local function entryOf(record: any): any
	return {
		Id = record.Id, SellerId = record.SellerId, SellerName = record.SellerName, Price = record.Price,
		ExpiresAt = record.ExpiresAt, Part = record.Part,
	}
end

---------------------------------------------------------------- Browse

function Class.Browse(self: any, player: any, filter: any?): (any?, string?)
	local problem = self:_playerProblem(player)
	if problem then
		return nil, problem
	end
	local core, config = self._deps.core, self._deps.config
	local now = core.now()
	if self._cache == nil or now - self._cacheAt >= config.BrowseCacheSeconds then
		local ok, list = call(self._deps.store.indexRange, config.BrowseCount)
		if ok and type(list) == "table" then
			self._cache, self._cacheAt = list, now
		elseif self._cache == nil then
			return nil, "unavailable"
		end
	end
	local rarity = type(filter) == "table" and filter.Rarity or nil
	local slot = type(filter) == "table" and filter.Slot or nil
	local listings = {}
	for _, e in self._cache do
		if type(e) == "table" and type(e.Part) == "table" and (e.ExpiresAt or 0) > now and e.SellerId ~= player.UserId then
			if (rarity == nil or e.Part.Rarity == rarity) and (slot == nil or e.Part.Slot == slot) then
				table.insert(listings, e)
			end
		end
	end
	table.sort(listings, function(a, b)
		return if a.Price ~= b.Price then a.Price < b.Price else tostring(a.Id) < tostring(b.Id)
	end)
	return { Listings = listings, Mine = self:GetMine(player), FeePercent = config.FeePercent, Currency = config.Currency }, nil
end

-- The player's own listings, purchases waiting to settle and history, from their own data. Never yields.
function Class.GetMine(self: any, player: any): any
	local m = market(self._deps.core, player)
	local listings = {}
	for id, l in m.Listings do
		table.insert(listings, {
			Id = id, Price = l.Price, ExpiresAt = l.ExpiresAt, Part = l.Part, State = l.State or "Open",
			Payout = payout(self._deps.config, l.Price),
		})
	end
	table.sort(listings, function(a, b)
		return (a.ExpiresAt or 0) < (b.ExpiresAt or 0)
	end)
	return { Listings = listings, Pending = count(m.Pending), History = m.History, Max = self._deps.config.MaxListings }
end

---------------------------------------------------------------- Selling

function Class.List(self: any, player: any, uid: string, price: number): (any?, string?)
	local core, config = self._deps.core, self._deps.config
	if type(uid) ~= "string" or type(price) ~= "number" or price ~= math.floor(price) then
		return nil, "bad_request"
	end
	if price < config.MinPrice or price > config.MaxPrice then
		return nil, "bad_price"
	end
	if self._busy[player] then
		return nil, "busy"
	end
	local problem = self:_playerProblem(player)
	if problem then
		return nil, problem
	end
	if count(market(core, player).Listings) >= config.MaxListings then
		return nil, "too_many"
	end
	local part = core.component(player, uid)
	if part == nil then
		return nil, "not_owned"
	elseif part.Source == "Trade" and core.now() < (part.AcquiredAt or 0) + config.HoldSeconds then
		return nil, "held"
	end

	self._busy[player] = true
	local id = self._deps.newId()
	local now = core.now()
	local listing = { Price = price, ListedAt = now, ExpiresAt = now + config.ListingSeconds }
	-- One change, no yield: off any robot, out of the inventory and into the seller's own data.
	-- A locked part is refused ("locked").
	local ok, copy = core.takeOut(player, uid, "Market:" .. id, { AllowPaidRandom = true, Unequip = true })
	if not ok then
		self._busy[player] = nil
		return nil, copy
	end
	listing.Part = copy
	edit(core, player, function(m)
		m.Listings[id] = listing
	end)
	-- Stored before anyone can buy it: otherwise a crash could bring the part back to the inventory while
	-- the listing still sells.
	if not self._deps.saveNow(player) then
		self:_restore(player, id)
		self._busy[player] = nil
		return nil, "save_failed"
	end
	local record = {
		Id = id, SellerId = player.UserId, SellerName = player.DisplayName or player.Name, Part = copy,
		Price = price, ListedAt = now, ExpiresAt = listing.ExpiresAt, State = "Open",
	}
	local written, stored = call(self._deps.store.update, id, function(old)
		return if old == nil then record else nil
	end)
	if not written or type(stored) ~= "table" or stored.SellerId ~= player.UserId then
		-- Maybe written, maybe not. Close it for good before giving the part back; no answer = Settle later.
		local closed, final = call(self._deps.store.update, id, function(old)
			if old == nil then
				return tombstone(id, player)
			elseif type(old) == "table" and old.State == "Open" and old.SellerId == player.UserId then
				old.State = "Cancelled"
				return old
			end
			return nil
		end)
		if closed and type(final) == "table" and final.State == "Cancelled" and final.SellerId == player.UserId then
			self:_restore(player, id)
			self._deps.saveNow(player)
		end
		self._busy[player] = nil
		return nil, "unavailable"
	end
	pcall(self._deps.store.indexSet, id, entryOf(record), price, config.ListingSeconds)
	self._cache = nil
	self._busy[player] = nil
	return { Id = id, Price = price, ExpiresAt = listing.ExpiresAt, Payout = payout(config, price) }, nil
end

-- Puts a listed part back in its seller's inventory. Never yields. Returns false when there's no room.
function Class._restore(self: any, player: any, id: string): boolean
	local core = self._deps.core
	local listing = market(core, player).Listings[id]
	if listing == nil then
		return true
	end
	local ok = core.putBack(player, listing.Part, "MarketReturn:" .. id)
	if not ok then
		edit(core, player, function(m)
			if m.Listings[id] then
				m.Listings[id].State = "Returning"
			end
		end)
		return false
	end
	edit(core, player, function(m)
		m.Listings[id] = nil
	end)
	return true
end

function Class.Cancel(self: any, player: any, id: string): (boolean, string?)
	local core = self._deps.core
	if type(id) ~= "string" then
		return false, "bad_request"
	end
	if not core.isLoaded(player) then
		return false, "not_loaded"
	end
	if market(core, player).Listings[id] == nil then
		return false, "not_listed"
	end
	if self._busy[player] then
		return false, "busy"
	end
	if self._deps.store == nil then
		return false, "unavailable"
	end
	self._busy[player] = true
	local ok, record = call(self._deps.store.update, id, function(old)
		if old == nil then
			return tombstone(id, player) -- never written: make sure a late write can't list it now
		elseif type(old) == "table" and old.State == "Open" then
			old.State = "Cancelled"
			return old
		end
		return nil
	end)
	self._busy[player] = nil
	if not ok then
		return false, "unavailable"
	end
	pcall(self._deps.store.indexRemove, id)
	self._cache = nil
	if type(record) ~= "table" or record.SellerId ~= player.UserId then
		return false, "unavailable"
	elseif record.State == "Sold" then
		self:_settleListing(player, id, record)
		return false, "sold"
	end
	-- Cancelled (or never written): the part comes back.
	if not self:_restore(player, id) then
		self._deps.saveNow(player)
		return false, "full"
	end
	self._deps.saveNow(player)
	return true, nil
end

-- Finishes one of the seller's listings from its shared record. Never yields except the final save.
function Class._settleListing(self: any, player: any, id: string, record: any?)
	local core, config = self._deps.core, self._deps.config
	local listing = market(core, player).Listings[id]
	if listing == nil then
		return
	end
	local now = core.now()
	if type(record) == "table" and record.State == "Sold" then
		local amount = payout(config, listing.Price)
		-- Paid and forgotten in one change: a listing can only be paid once.
		local paid = core.add(player, config.Currency, amount, "Market:Sale")
		if not paid then
			return
		end
		edit(core, player, function(m)
			m.Listings[id] = nil
			remember(self, m, { Kind = "Sold", At = now, Part = listing.Part, Price = listing.Price, Got = amount, With = record.BuyerName })
		end)
		self._deps.saveNow(player)
		self._deps.notify(player, { Type = "MarketSold", Part = listing.Part, Price = listing.Price, Got = amount, Buyer = record.BuyerName })
	elseif type(record) == "table" and record.State == "Cancelled" then
		if self:_restore(player, id) then
			self._deps.saveNow(player)
			self._deps.notify(player, { Type = "MarketReturned", Part = listing.Part })
		end
	end
end

---------------------------------------------------------------- Buying

function Class.Buy(self: any, player: any, id: string, price: number): (any?, string?)
	local core, config = self._deps.core, self._deps.config
	if type(id) ~= "string" or type(price) ~= "number" then
		return nil, "bad_request"
	end
	if self._busy[player] then
		return nil, "busy"
	end
	local problem = self:_playerProblem(player)
	if problem then
		return nil, problem
	end
	local m = market(core, player)
	if count(m.Pending) >= config.MaxPending then
		return nil, "busy"
	end
	if core.count(player) >= core.capacity(player) then
		return nil, "full"
	end
	self._busy[player] = true
	local function done(...: any): ...any
		self._busy[player] = nil
		return ...
	end
	local read, record = call(self._deps.store.get, id)
	if not read then
		return done(nil, "unavailable")
	end
	local now = core.now()
	if type(record) ~= "table" or record.State ~= "Open" or now >= (record.ExpiresAt or 0) then
		pcall(self._deps.store.indexRemove, id)
		self._cache = nil
		return done(nil, "sold_out")
	end
	if record.SellerId == player.UserId then
		return done(nil, "own_listing")
	end
	if record.Price ~= price then
		return done(nil, "stale")
	end
	-- Pay first and store it, then claim. Settle finishes it if anything stops halfway.
	local spent = core.spend(player, config.Currency, price, "Market:Buy")
	if not spent then
		return done(nil, "insufficient")
	end
	edit(core, player, function(market_)
		market_.Pending[id] = { Price = price, At = now }
	end)
	if not self._deps.saveNow(player) then
		self:_refund(player, id)
		return done(nil, "save_failed")
	end
	local claimed, final = call(self._deps.store.update, id, function(old)
		if type(old) == "table" and old.State == "Open" and now < (old.ExpiresAt or 0) and old.Price == price then
			old.State = "Sold"
			old.BuyerId = player.UserId
			old.BuyerName = player.DisplayName or player.Name
			old.SoldAt = now
			return old
		end
		return nil
	end)
	if not claimed then
		return done(nil, "pending") -- the Cores are held; Settle delivers or refunds
	end
	pcall(self._deps.store.indexRemove, id)
	self._cache = nil
	if type(final) == "table" and final.State == "Sold" and final.BuyerId == player.UserId then
		if self:_deliver(player, id, final) then
			return done(final.Part, nil)
		end
		return done(nil, "full") -- bought: it arrives once there is room
	end
	self:_refund(player, id)
	return done(nil, "sold_out")
end

-- Gives a bought part and closes the purchase in one change. Never yields except the save.
function Class._deliver(self: any, player: any, id: string, record: any): boolean
	local core = self._deps.core
	local pending = market(core, player).Pending[id]
	if pending == nil then
		return true
	end
	local ok = core.putBack(player, record.Part, "Market:" .. id, { FromUserId = record.SellerId })
	if not ok then
		return false
	end
	edit(core, player, function(m)
		m.Pending[id] = nil
		remember(self, m, { Kind = "Bought", At = core.now(), Part = record.Part, Price = pending.Price, With = record.SellerName })
	end)
	self._deps.saveNow(player)
	return true
end

-- Gives the held Cores back and closes the purchase in one change.
function Class._refund(self: any, player: any, id: string)
	local core, config = self._deps.core, self._deps.config
	local pending = market(core, player).Pending[id]
	if pending == nil then
		return
	end
	if not core.add(player, config.Currency, pending.Price, "Market:Refund") then
		return
	end
	edit(core, player, function(m)
		m.Pending[id] = nil
	end)
	self._deps.saveNow(player)
end

---------------------------------------------------------------- Settling

function Class.Settle(self: any, player: any)
	local core, config = self._deps.core, self._deps.config
	if self._busy[player] or self._deps.store == nil or not core.isLoaded(player) then
		return
	end
	local m = market(core, player)
	if next(m.Listings) == nil and next(m.Pending) == nil then
		return
	end
	self._busy[player] = true
	local ok, err = pcall(function()
		local now = core.now()
		for id, listing in m.Listings do
			local read, record = call(self._deps.store.get, id)
			if read then
				if type(record) == "table" and record.State == "Open" and now >= (record.ExpiresAt or 0) then
					local changed, final = call(self._deps.store.update, id, function(old)
						if type(old) == "table" and old.State == "Open" and now >= (old.ExpiresAt or 0) then
							old.State = "Cancelled"
							return old
						end
						return nil
					end)
					record = if changed then final else nil
					pcall(self._deps.store.indexRemove, id)
					if not changed then
						continue
					end
				end
				if record == nil then
					if now < (listing.ListedAt or 0) + config.SettleAfterSeconds then
						continue -- may still be on its way to the store
					end
					local changed, final = call(self._deps.store.update, id, function(old)
						return if old == nil then tombstone(id, player) else nil
					end)
					if not changed then
						continue
					end
					record = final
				end
				if type(record) ~= "table" or record.SellerId ~= player.UserId then
					continue -- not this player's record: never touch it
				end
				self:_settleListing(player, id, record)
			end
		end
		for id, pending in m.Pending do
			local read, record = call(self._deps.store.get, id)
			if read then
				if type(record) == "table" and record.State == "Sold" and record.BuyerId == player.UserId then
					self:_deliver(player, id, record)
				elseif now >= (pending.At or 0) + config.SettleAfterSeconds then
					self:_refund(player, id)
				end
			end
		end
	end)
	self._busy[player] = nil
	if not ok then
		core.log(`[Market] settle failed for {player.UserId}: {tostring(err)}`)
	end
end

function Class.Update(self: any)
	if self._deps.store == nil then
		return
	end
	local core = self._deps.core
	local now = core.now()
	for player, at in self._nextSweep do
		if now >= at then
			self._nextSweep[player] = now + self._deps.config.SweepSeconds
			task.spawn(self.Settle, self, player)
		end
	end
end

-- Starts settling for a player whose data is loaded.
function Class.Track(self: any, player: any)
	self._nextSweep[player] = self._deps.core.now()
end

function Class.Forget(self: any, player: any)
	self._nextSweep[player] = nil
	self._busy[player] = nil
end

return { new = Class.new, Class = Class }
