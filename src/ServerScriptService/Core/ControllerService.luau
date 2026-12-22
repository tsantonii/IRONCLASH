--!strict
--[[
	ControllerService
	Owner: Person 1 (Core). Written by Person 2. What there is: Config.Controllers.

	Sells and equips controllers. The shop's stock (PartShopService) carries the offers of this restock in
	Stock.Controllers = { { Index, Id } }; they are the same for everyone in the server.

	  ControllerService.roll(rng) -> { { Index, Id } }      Config.Controllers.Offers different ones
	  Buy(player, window, index) -> (ok, err?)
	      err: "not_loaded" | "restocked" | "bad_offer" | "owned" | "insufficient" | "failed"
	      The first one bought is equipped at once.
	  Equip(player, id?) -> (ok, err?)                      nil takes it off. err: "not_loaded" | "not_owned"

	Saved in the `Controllers` area: { Owned = { [id] = true }, Equipped = id? }. Nothing here yields.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Controllers = require(ReplicatedStorage.Config.Controllers)
local Probability = require(ReplicatedStorage.Shared.Probability)

local Class = {}
Class.__index = Class

function Class.new(deps: { data: any, currency: any, shop: any })
	return setmetatable({ _deps = deps }, Class)
end

local function roll(rng: Random): { any }
	local weights, order = {}, {}
	for _, id in Controllers.Order do
		weights[id] = Controllers.List[id].Weight
		table.insert(order, id)
	end
	local offers = {}
	for i = 1, Controllers.Offers do
		local id = Probability.pick(weights, order, rng)
		weights[id] = nil
		table.remove(order, table.find(order, id) :: number)
		offers[i] = { Id = id }
	end
	-- Weakest first, so the counter reads left to right.
	table.sort(offers, function(a, b)
		return Controllers.List[a.Id].Buff < Controllers.List[b.Id].Buff
	end)
	for i, offer in offers do
		(offer :: any).Index = i
	end
	return offers
end

function Class.Buy(self: any, player: any, window: number, index: number): (boolean, string?)
	local deps = self._deps
	if not deps.data:IsLoaded(player) then
		return false, "not_loaded"
	end
	local stock = deps.shop:GetStock()
	if window ~= stock.Window then
		return false, "restocked"
	end
	local offer = stock.Controllers[index]
	if offer == nil then
		return false, "bad_offer"
	end
	local id = offer.Id
	if deps.data:GetArea(player, "Controllers").Owned[id] then
		return false, "owned"
	end
	local ok, err = deps.currency:Purchase(player, Controllers.Currency, Controllers.List[id].Price, `Controller:{id}`, "Controllers", function(area)
		area.Owned[id] = true
		area.Equipped = area.Equipped or id
		return area
	end)
	if not ok then
		return false, if err == "insufficient" or err == "not_loaded" then err else "failed"
	end
	return true, nil
end

function Class.Equip(self: any, player: any, id: string?): (boolean, string?)
	local data = self._deps.data
	if not data:IsLoaded(player) then
		return false, "not_loaded"
	end
	if id ~= nil and not (Controllers.List[id] and data:GetArea(player, "Controllers").Owned[id]) then
		return false, "not_owned"
	end
	data:Update(player, "Controllers", function(area)
		area.Equipped = id
		return area
	end)
	return true, nil
end

return { new = Class.new, Class = Class, roll = roll }
