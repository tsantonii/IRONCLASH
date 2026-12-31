--!strict
--[[
	PartShopService
	Owner: Person 1 (Core). Numbers: Config.PartShop.

	The parts shop's stock and sales. Every server has its own stock, rolled when the clock reaches the next
	window (Config.PartShop.RestockSeconds); it is the same for everyone in the server and never saved.

	  GetStock() -> { Window, EndsAt, Offers = { { Index, Component, Price, Special, Premium } },
	                  Controllers = { { Index, Id } } }   read-only; controllers are sold by ControllerService
	  GetBought(player) -> { [index string] = true }     what this player already bought from this stock
	  Buy(player, window, index) -> (ok, componentOrErr)
	      err: "not_loaded" | "restocked" (the stock changed) | "bad_offer" | "bought" | "full" | "insufficient" | "failed"
	  Tick() -> stock?                                   the new stock if it just changed

	A bought part is a copy of the one on show with its own Uid. Nothing here yields, so a player can't
	buy the same offer twice by asking twice at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components)
local LimitedParts = require(Config.LimitedParts)
local PartShop = require(Config.PartShop)
local Rarities = require(Config.Rarities)
local Probability = require(ReplicatedStorage.Shared.Probability)
local Schema = require(script.Parent.PlayerDataService.Schema)
local ControllerService = require(script.Parent.ControllerService)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	factory: any,
	inventory: any,
	currency: any,
	events: any,
	season: any,
	now: () -> number,
	rng: Random,
	uid: () -> string,
	log: (string) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _stock = nil :: any, _bought = {} :: { [number]: { [string]: boolean } } }, Class)
end

-- The lines the machines always sell, sorted so equal seeds give equal stock. Boss parts are never for sale: they
-- only come from beating that boss.
local ORDINARY: { string } = {}
local CONTENDERS: { string } = {}
for id, d in Components.Definitions do
	if d.Contender then
		table.insert(CONTENDERS, id)
	elseif not d.Boss and not d.Season and not d.Limited and d.EditionCap == nil then
		table.insert(ORDINARY, id)
	end
end
table.sort(ORDINARY)
table.sort(CONTENDERS)

local function eligible(ids: { string }, rarity: string): { string }
	local list = {}
	for _, id in ids do
		if Rarities.canHave(Components.Definitions[id], rarity) then
			table.insert(list, id)
		end
	end
	return list
end

-- A boost from global events: 1 = none.
function Class._boost(self: any, kind: string): number
	local add, mult = self._deps.events:Aggregate(kind)
	return math.max(0, (1 + add) * mult)
end

function Class._pickRarity(self: any, weights: { [string]: number }, luck: number): string
	local boosted, order = {}, {}
	for _, rarity in Rarities.Order do
		if weights[rarity] then
			boosted[rarity] = weights[rarity] * (if (PartShop.LuckTiers :: any)[rarity] then luck else 1)
			table.insert(order, rarity)
		end
	end
	return Probability.pick(boosted, order, self._deps.rng)
end

function Class._roll(self: any, slot: any): (any, boolean)
	local deps = self._deps
	local rng = deps.rng
	local luck = math.clamp(self:_boost("ShopLuck"), 1, PartShop.MaxLuck)
	local season = deps.season:Get()
	local special = slot.SpecialChance ~= nil and rng:NextNumber() < slot.SpecialChance * math.min(luck, 2)
	local ids, tag = ORDINARY, nil
	if special then
		local groups = { { Ids = CONTENDERS, Tag = "Contender" }, { Ids = LimitedParts.at(deps.now()).Parts, Tag = "Limited" } }
		if season then
			local seasonal = {}
			for id, d in Components.Definitions do
				if d.Season == season.Id then
					table.insert(seasonal, id)
				end
			end
			table.sort(seasonal)
			if #seasonal > 0 then
				table.insert(groups, { Ids = seasonal, Tag = season.Tag })
			end
		end
		local group = groups[rng:NextInteger(1, #groups)]
		ids, tag = group.Ids, group.Tag
	end
	local rarity = self:_pickRarity(if special then PartShop.Special else slot.Weights, luck)
	local list = eligible(ids, rarity)
	while #list == 0 do -- no such part this good: down to the next one the shop sells
		rarity = Rarities.Order[Rarities.Tiers[rarity].Order - 1]
		list = if PartShop.Price[rarity] then eligible(ids, rarity) else {}
	end
	return deps.factory:Create(list[rng:NextInteger(1, #list)], rarity, {
		Source = PartShop.Source,
		MutationChanceMultiplier = PartShop.MutationMultiplier * self:_boost("MutationChance"),
		VariantMultiplier = PartShop.VariantMultiplier * self:_boost("VariantChance"),
		EventVariant = deps.season:EventVariant(),
		Tag = tag,
	}), special
end

function Class._current(self: any): any
	local now = self._deps.now()
	local window = PartShop.window(now)
	local stock = self._stock
	if stock == nil or stock.Window ~= window then
		local offers = {}
		for i, slot in PartShop.Slots do
			local component, special = self:_roll(slot)
			offers[i] = { Index = i, Component = component, Price = PartShop.price(component, special), Special = special, Premium = slot.Premium == true }
		end
		stock = Schema.frozenCopy({ Window = window, EndsAt = PartShop.endsAt(now), Offers = offers, Controllers = ControllerService.roll(self._deps.rng) })
		self._stock = stock
		self._bought = {}
	end
	return stock
end

function Class.GetStock(self: any): any
	return self:_current()
end

function Class.GetBought(self: any, player: any): { [string]: boolean }
	self:_current()
	return table.clone(self._bought[player.UserId] or {})
end

function Class.Tick(self: any): any?
	local before = self._stock
	local stock = self:_current()
	return if stock ~= before then stock else nil
end

function Class.Buy(self: any, player: any, window: number, index: number): (boolean, any)
	local deps = self._deps
	if not deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local stock = self:_current()
	if window ~= stock.Window then
		return false, "restocked"
	end
	local offer = stock.Offers[index]
	if offer == nil then
		return false, "bad_offer"
	end
	local bought = self._bought[player.UserId]
	if bought and bought[tostring(index)] then
		return false, "bought"
	end
	if not deps.inventory:HasSpace(player, 1) then
		return false, "full"
	end
	local reason = `Shop:{offer.Component.DefinitionId}:{offer.Component.Rarity}`
	local paid, err = deps.currency:Spend(player, PartShop.Currency, offer.Price, reason)
	if not paid then
		return false, err
	end
	local copy = {}
	for key, value in offer.Component do
		copy[key] = if type(value) == "table" then table.clone(value) else value
	end
	copy.Uid = deps.uid()
	copy.AcquiredAt = deps.now()
	local ok, inserted, why = pcall(deps.inventory._insert, deps.inventory, player, copy)
	if not ok or not inserted then
		deps.log(`[PartShopService] refunding {player.Name}: {if ok then why else inserted}`)
		deps.currency:Add(player, PartShop.Currency, offer.Price, "ShopRefund")
		return false, "failed"
	end
	bought = bought or {}
	bought[tostring(index)] = true
	self._bought[player.UserId] = bought
	return true, Schema.frozenCopy(copy)
end

return { new = Class.new, Class = Class }
