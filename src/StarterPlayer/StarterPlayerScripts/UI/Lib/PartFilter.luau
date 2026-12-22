--!strict
--[[
	PartFilter
	Owner: Person 4 (Economy and Progression), for the Market screen. Pure logic: no UI, no server.

	Narrows down and orders a list of parts. An entry is a part plus what the list knows about it:
	  { Item = GameData.Item, Price?, ExpiresAt?, Robots = { "Robot 1" }?, SellerName? }
	A state is what the player picked (PartFilter.new). Every filter is optional and they all have to match;
	several rarities can be on at once. Every sort ends with the same tie-breaks, so a list never jumps around.

	  PartFilter.new(sort) -> State
	  PartFilter.apply(entries, state) -> entries        a new list
	  PartFilter.active(state) -> number                 how many filters are on (sorting isn't one)
	  PartFilter.clear(state)                            everything off; keeps the sort
	  PartFilter.strength(item) -> number                1 = a perfect Common roll of that part, more = better
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Components = require(ReplicatedStorage.Config.Components)
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local Rarities = require(ReplicatedStorage.Config.Rarities) :: any

local PartFilter = {}

export type State = {
	Sort: string,
	Search: string,
	Slot: string?,
	Rarities: { [string]: boolean }, -- empty = all
	Finish: string?, -- a PartFilter.Finishes id
	MinLevel: number,
	MinCondition: number,
	MinPrice: number?,
	MaxPrice: number?,
	Status: string?, -- a PartFilter.Statuses id
}

PartFilter.Finishes = {
	{ Id = "Plain", Text = "Plain" },
	{ Id = "Mutated", Text = "Mutated" },
	{ Id = "Finish", Text = "Special finish" },
	{ Id = "Tagged", Text = "Season / limited" },
	{ Id = "Serial", Text = "Numbered" },
}
PartFilter.Statuses = {
	{ Id = "Free", Text = "Free to sell" },
	{ Id = "Robot", Text = "On a robot" },
	{ Id = "Locked", Text = "Locked" },
}
PartFilter.Sorts = {
	Cheapest = "Lowest price",
	Priciest = "Highest price",
	Newest = "Newest",
	Ending = "Ending soon",
	Rarest = "Rarest",
	Strongest = "Strongest",
	Level = "Highest level",
	Condition = "Best condition",
	Name = "Name A–Z",
}

function PartFilter.new(sort: string): State
	return { Sort = sort, Search = "", Slot = nil, Rarities = {}, Finish = nil, MinLevel = 0, MinCondition = 0, MinPrice = nil, MaxPrice = nil, Status = nil }
end

function PartFilter.clear(state: State)
	for key, value in PartFilter.new(state.Sort) :: any do
		(state :: any)[key] = value
	end
	state.Slot, state.Finish, state.Status, state.MinPrice, state.MaxPrice = nil, nil, nil, nil, nil
end

function PartFilter.active(state: State): number
	local n = 0
	for _, on in {
		state.Search ~= "", state.Slot ~= nil, next(state.Rarities) ~= nil, state.Finish ~= nil, state.MinLevel > 0,
		state.MinCondition > 0, state.MinPrice ~= nil, state.MaxPrice ~= nil, state.Status ~= nil,
	} do
		n += if on then 1 else 0
	end
	return n
end

function PartFilter.strength(item: any): number
	local definition = Components.Definitions[item.DefinitionId]
	local total, count = 0, 0
	for stat, range in definition and definition.BaseStats or {} do
		local value = item.Stats[stat]
		if type(value) == "number" and range[2] > 0 then
			total += value / range[2]
			count += 1
		end
	end
	return if count > 0 then total / count else 0
end

-- Everything the search box looks at: the part's name, kind, rarity, finish, ability and seller.
local function words(entry: any): string
	local item = entry.Item
	local id = CombatConfig.PartAbilities[item.DefinitionId]
	local ability = id and (CombatConfig.Abilities[id] or CombatConfig.Passives[id])
	return string.lower(table.concat({
		item.DisplayName, item.Slot, item.Rarity, item.Mutation, item.Variant, item.Tag or "",
		if ability then ability.DisplayName else "", entry.SellerName or "",
	}, " "))
end

local function finishMatches(item: any, finish: string): boolean
	local mutated, special = item.Mutation ~= "None", item.Variant ~= "Standard"
	if finish == "Plain" then
		return not mutated and not special
	elseif finish == "Mutated" then
		return mutated
	elseif finish == "Finish" then
		return special
	elseif finish == "Tagged" then
		return item.Tag ~= nil
	end
	return item.Serial ~= nil
end

local function matches(entry: any, state: State): boolean
	local item = entry.Item
	if state.Slot and item.Slot ~= state.Slot or next(state.Rarities) and not state.Rarities[item.Rarity] then
		return false
	end
	if item.Level < state.MinLevel or item.Condition < state.MinCondition then
		return false
	end
	if state.Finish and not finishMatches(item, state.Finish) then
		return false
	end
	if entry.Price and (state.MinPrice and entry.Price < state.MinPrice or state.MaxPrice and entry.Price > state.MaxPrice) then
		return false
	end
	if state.Status then
		local onRobot = entry.Robots ~= nil and #entry.Robots > 0
		local is = if state.Status == "Locked" then item.Locked elseif state.Status == "Robot" then onRobot else not item.Locked and not onRobot
		if not is then
			return false
		end
	end
	if state.Search ~= "" then
		local text = words(entry)
		for word in string.gmatch(string.lower(state.Search), "%S+") do -- every word has to be there, in any order
			if not string.find(text, word, 1, true) then
				return false
			end
		end
	end
	return true
end

-- What each sort compares, biggest first (so "lowest" ones are negated).
local KEYS: { [string]: (any) -> any } = {
	Cheapest = function(e) return -(e.Price or 0) end,
	Priciest = function(e) return e.Price or 0 end,
	Newest = function(e) return e.ExpiresAt or e.Item.AcquiredAt end, -- every listing lasts equally long
	Ending = function(e) return -(e.ExpiresAt or 0) end,
	Rarest = function(e) return Rarities.Tiers[e.Item.Rarity] and Rarities.Tiers[e.Item.Rarity].Order or 0 end,
	Strongest = function(e) return PartFilter.strength(e.Item) end,
	Level = function(e) return e.Item.Level end,
	Condition = function(e) return e.Item.Condition end,
}

function PartFilter.apply(entries: { any }, state: State): { any }
	local list = {}
	local key = KEYS[state.Sort]
	local first, second = {} :: { [any]: any }, {} :: { [any]: number }
	for _, entry in entries do
		if matches(entry, state) then
			table.insert(list, entry)
			first[entry] = if key then key(entry) else 0
			second[entry] = PartFilter.strength(entry.Item)
		end
	end
	table.sort(list, function(a, b)
		if first[a] ~= first[b] then
			return first[a] > first[b]
		elseif state.Sort == "Name" and a.Item.DisplayName ~= b.Item.DisplayName then
			return a.Item.DisplayName < b.Item.DisplayName
		elseif second[a] ~= second[b] then
			return second[a] > second[b]
		end
		return tostring(a.Id or a.Item.Uid) < tostring(b.Id or b.Item.Uid)
	end)
	return list
end

return PartFilter
