--!strict
--[[
	TitleService
	Owner: Person 4 (Economy and Progression). Titles: Config.Titles.

	The titles a player owns and wears, and what they have found for the collection.

	  service:GetTitles(player) -> { Worn = id?, Titles = { { Id, DisplayName, Rarity? } } }?    the ones they own, by name
	  service:EquipTitle(player, id?) -> (ok, err?)   err = "not_loaded" | "not_owned"; nil takes it off
	  service:RefreshTitle(player)               publishes the worn title again (join, pass changes)
	  service:Track(player, component)           remembers a new part's mutation and variant
	  service:GetState(player) -> { Unlocks, Title, Collection }?     every title, and the collection's numbers

	Saved in Progression: Unlocks, Mutations, Variants (all { [id] = true }) and Title.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Mutations = require(Config.Mutations) :: any
local Rarities = require(Config.Rarities) :: any
local Titles = require(Config.Titles) :: any
local Metrics = require(script.Parent.Metrics)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	ownsPass: (player: any, key: string) -> boolean,
	setTitle: (player: any, text: string?, rarity: string?) -> (),
}

-- Sources that don't count as the player's own find.
local NOT_FOUND = { Trade = true, Admin = true, Test = true }

-- Every collection entry a player can find without a limited edition.
local TOTAL_FINDS = 0
for _, def in Components.Definitions do
	if not def.EditionCap then
		for _, rarity in Rarities.Order do
			TOTAL_FINDS += if Rarities.canHave(def, rarity) then 1 else 0
		end
	end
end

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps }, Class)
end

function Class.Track(self: any, player: any, component: any)
	local core = self._deps.core
	if NOT_FOUND[component.Source] or not core.isLoaded(player) then
		return
	end
	local p = core.area(player, "Progression")
	local mutated = component.Mutation ~= nil and component.Mutation ~= Mutations.NONE
	local mutation = mutated and `{component.DefinitionId}:{component.Mutation}`
	local variant = component.Variant and `{component.DefinitionId}:{component.Variant}`
	local newMutation = mutation and not (p.Mutations and p.Mutations[mutation])
	local newVariant = variant and not (p.Variants and p.Variants[variant])
	if newMutation or newVariant then
		core.update(player, "Progression", function(progression)
			if mutation then
				progression.Mutations = progression.Mutations or {}
				progression.Mutations[mutation] = true
			end
			if variant then
				progression.Variants = progression.Variants or {}
				progression.Variants[variant] = true
			end
			return progression
		end)
	end
end

function Class._owns(self: any, player: any, progression: any, id: string): boolean
	local def = Titles[id]
	if def == nil then
		return false
	end
	if def.Pass then
		return self._deps.ownsPass(player, def.Pass)
	end
	return progression.Unlocks ~= nil and progression.Unlocks[id] == true
end

function Class.GetTitles(self: any, player: any): any?
	local core = self._deps.core
	if not core.isLoaded(player) then
		return nil
	end
	local p = core.area(player, "Progression")
	local list, worn = {}, nil
	for id, def in Titles do
		if def.Kind == "Title" and self:_owns(player, p, id) then
			table.insert(list, { Id = id, DisplayName = def.DisplayName, Rarity = def.Rarity })
			if p.Title == id then
				worn = id
			end
		end
	end
	table.sort(list, function(a, b)
		return a.DisplayName < b.DisplayName
	end)
	return { Worn = worn, Titles = list }
end

function Class.EquipTitle(self: any, player: any, id: string?): (boolean, string?)
	local core = self._deps.core
	if not core.isLoaded(player) then
		return false, "not_loaded"
	end
	if id ~= nil and not (Titles[id] and Titles[id].Kind == "Title" and self:_owns(player, core.area(player, "Progression"), id)) then
		return false, "not_owned"
	end
	core.update(player, "Progression", function(p)
		p.Title = id
		return p
	end)
	self:RefreshTitle(player)
	return true, nil
end

function Class.RefreshTitle(self: any, player: any)
	local p = self._deps.core.area(player, "Progression")
	if p == nil then
		return
	end
	local id = p.Title
	local def = if id and self:_owns(player, p, id) then Titles[id] else nil
	self._deps.setTitle(player, def and def.DisplayName, def and def.Rarity)
end

function Class.GetState(self: any, player: any): any?
	local core = self._deps.core
	if not core.isLoaded(player) then
		return nil
	end
	local p = core.area(player, "Progression")
	local read = Metrics.reader(core, player)
	local unlocks = {}
	for id, def in Titles do
		unlocks[id] = { Kind = def.Kind, DisplayName = def.DisplayName, Owned = self:_owns(player, p, id), Pass = def.Pass, Rarity = def.Rarity }
	end
	return {
		Unlocks = unlocks,
		Title = p.Title,
		Collection = {
			Finds = read("Finds"),
			TotalFinds = TOTAL_FINDS,
			RareFinds = read("RareFinds"),
			MutationFinds = read("MutationFinds"),
			Mutations = p.Mutations or {},
			Variants = p.Variants or {},
		},
	}
end

return { new = Class.new, Class = Class }
