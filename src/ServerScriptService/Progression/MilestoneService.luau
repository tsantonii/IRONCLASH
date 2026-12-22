--!strict
--[[
	MilestoneService
	Owner: Person 4 (Economy and Progression). Goals: Config.Milestones. Titles: Config.Titles.

	Grants each one-time goal as soon as its metric is reached, tracks mutations and variants for the
	collection, and holds the player's unlocked titles and cosmetics.

	  service:Check(player)                      grants whatever is due; call when data changed
	  service:Track(player, component)           remembers a new part's mutation and variant
	  service:GetState(player) -> { Milestones, Goals, Collection, Unlocks, Title }?
	      Goals = the closest unfinished milestone per group: there is always something to aim for
	  service:GetLuck(player) -> number          permanent luck from milestones (no yields)
	  service:EquipTitle(player, id?) -> (ok, err?)   err = "not_loaded" | "not_owned"; nil takes it off
	  service:RefreshTitle(player)               publishes the worn title again (join, pass changes)

	Saved in Progression: Milestones, Mutations, Variants, Unlocks (all { [id] = true }) and Title.
	Notice: { Type = "Milestone", Id, DisplayName, Granted, Luck? }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage.Config
local Components = require(Config.Components) :: any
local Mutations = require(Config.Mutations) :: any
local Rarities = require(Config.Rarities) :: any
local Titles = require(Config.Titles) :: any
local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	milestones: { any }, -- Config.Milestones
	ownsPass: (player: any, key: string) -> boolean,
	setTitle: (player: any, text: string?, rarity: string?) -> (),
	notify: (player: any, payload: any) -> (),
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
	return setmetatable({ _deps = deps, _luck = {} :: { [any]: number } }, Class)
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

function Class.Check(self: any, player: any)
	local deps: Deps = self._deps
	local core = deps.core
	-- A reward can finish another milestone (a kit adds finds), so look again until nothing is due.
	for _ = 1, #deps.milestones + 1 do
		if not core.isLoaded(player) then
			return
		end
		local read = Metrics.reader(core, player)
		local done = core.area(player, "Progression").Milestones or {}
		local granted = false
		for _, m in deps.milestones do
			if not done[m.Id] and read(m.Metric) >= m.Goal and Rewards.check(core, player, m.Rewards) == nil then
				core.update(player, "Progression", function(p)
					p.Milestones = p.Milestones or {}
					p.Milestones[m.Id] = true
					return p
				end)
				self._luck[player] = nil
				local paid = Rewards.grant(core, player, m.Rewards, "Milestone:" .. m.Id)
				deps.notify(player, { Type = "Milestone", Id = m.Id, DisplayName = m.DisplayName, Granted = paid, Luck = m.Luck })
				granted = true
				break -- data changed: read it again
			end
		end
		if not granted then
			return
		end
	end
end

function Class.GetLuck(self: any, player: any): number
	local cached = self._luck[player]
	if cached then
		return cached
	end
	local p = self._deps.core.area(player, "Progression")
	if p == nil then
		return 0
	end
	local total = 0
	for _, m in self._deps.milestones do
		if m.Luck and p.Milestones and p.Milestones[m.Id] then
			total += m.Luck
		end
	end
	self._luck[player] = total
	return total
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
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil
	end
	local p = deps.core.area(player, "Progression")
	local read = Metrics.reader(deps.core, player)
	local milestones, goals, closest = {}, {}, {} :: { [string]: any }
	for _, m in deps.milestones do
		local done = p.Milestones ~= nil and p.Milestones[m.Id] == true
		local have = read(m.Metric)
		local item = {
			Id = m.Id, Group = m.Group, DisplayName = m.DisplayName, Metric = m.Metric, Goal = m.Goal,
			Have = math.min(have, m.Goal), Done = done, Luck = m.Luck, Rewards = m.Rewards,
			-- Reached but not paid: the inventory is full. It is paid by itself once there is room.
			Waiting = not done and have >= m.Goal,
		}
		table.insert(milestones, item)
		if not done then
			local share = have / m.Goal
			if closest[m.Group] == nil or share > closest[m.Group].Share then
				closest[m.Group] = { Share = share, Item = item }
			end
		end
	end
	for _, group in { "Starter", "Collection", "Battle" } do
		if closest[group] then
			table.insert(goals, closest[group].Item)
		end
	end
	local unlocks = {}
	for id, def in Titles do
		unlocks[id] = { Kind = def.Kind, DisplayName = def.DisplayName, Owned = self:_owns(player, p, id), Pass = def.Pass, Rarity = def.Rarity }
	end
	return {
		Milestones = milestones,
		Goals = goals,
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

-- Call when a data area changes.
function Class.Invalidate(self: any, player: any, area: string)
	if area == "Progression" then
		self._luck[player] = nil
	end
end

function Class.Forget(self: any, player: any)
	self._luck[player] = nil
end

return { new = Class.new, Class = Class, TOTAL_FINDS = TOTAL_FINDS }
