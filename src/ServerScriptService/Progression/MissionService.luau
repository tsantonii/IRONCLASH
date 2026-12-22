--!strict
--[[
	MissionService
	Owner: Person 4 (Economy and Progression). Contents: Config.Missions. Dates: UTC days, weeks from Monday,
	and Person 3's seasons.

	  service:GetState(player) -> { Groups = { Group } }?         nil = data not loaded
	      Group = { Id = "Daily" | "Weekly" | "Event", DisplayName, EndsAt, Missions = { Mission + { Have, Claimed } } }
	      The Event group is only there while a season runs.
	  service:Claim(player, groupId, missionId) -> ({ Group, Id, Granted }?, err?)
	      err = "not_loaded" | "bad_mission" | "not_done" | "claimed" | "full" | "boost_full"
	  service:Check(player)      tells the player when the number of rewards waiting changes
	                             (notice { Type = "Missions", Ready })

	Progress counts from the first time the player is seen in that day, week or season run. Saved in
	Progression.Missions[groupId] = { Key, Start = { [metric] = number }, Claimed = { [missionId] = true } }.
	Always recorded before anything is paid.
]]

local Metrics = require(script.Parent.Metrics)
local Rewards = require(script.Parent.Rewards)

local DAY = 86400

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.Missions
	season: (number) -> any?,
	notify: (player: any, payload: any) -> (),
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _ready = {} :: { [any]: number } }, Class)
end

-- What runs right now: { Id, Key, DisplayName, EndsAt, Missions }.
function Class._groups(self: any): { any }
	local deps: Deps = self._deps
	local now = deps.core.now()
	local day = math.floor(now / DAY)
	local week = math.floor((day + 3) / 7) -- day 0 (1 January 1970) was a Thursday
	local groups = {
		{ Id = "Daily", Key = tostring(day), DisplayName = "Daily missions", EndsAt = (day + 1) * DAY, Missions = deps.config.daily(day) },
		{ Id = "Weekly", Key = tostring(week), DisplayName = "Weekly missions", EndsAt = ((week + 1) * 7 - 3) * DAY, Missions = deps.config.weekly(week) },
	}
	local season = deps.season(now)
	if season then
		table.insert(groups, { Id = "Event", Key = season.Key, DisplayName = season.Def.DisplayName, EndsAt = season.EndsAt, Missions = deps.config.event(season.Id) })
	end
	return groups
end

-- The player's record for a group, started now if this day, week or season is new to them.
function Class._record(self: any, player: any, group: any, read: (string) -> number): any
	local core = self._deps.core
	local saved = core.area(player, "Progression").Missions
	local record = saved and saved[group.Id]
	if record and record.Key == group.Key then
		return record
	end
	record = { Key = group.Key, Start = {}, Claimed = {} }
	for _, mission in group.Missions do
		record.Start[mission.Metric] = read(mission.Metric)
	end
	core.update(player, "Progression", function(p)
		p.Missions = p.Missions or {}
		p.Missions[group.Id] = record
		return p
	end)
	return record
end

local function have(read: (string) -> number, record: any, mission: any): number
	return math.clamp(read(mission.Metric) - (record.Start[mission.Metric] or 0), 0, mission.Goal)
end

function Class.GetState(self: any, player: any): any?
	local core = self._deps.core
	if not core.isLoaded(player) then
		return nil
	end
	local read = Metrics.reader(core, player)
	local groups = {}
	for _, group in self:_groups() do
		local record = self:_record(player, group, read)
		local missions = {}
		for _, mission in group.Missions do
			local view = table.clone(mission)
			view.Have = have(read, record, mission)
			view.Claimed = record.Claimed[mission.Id] == true
			table.insert(missions, view)
		end
		table.insert(groups, { Id = group.Id, DisplayName = group.DisplayName, EndsAt = group.EndsAt, Missions = missions })
	end
	return { Groups = groups }
end

function Class.Claim(self: any, player: any, groupId: string, missionId: string): (any?, string?)
	local core = self._deps.core
	if not core.isLoaded(player) then
		return nil, "not_loaded"
	end
	for _, group in self:_groups() do
		if group.Id ~= groupId then
			continue
		end
		for _, mission in group.Missions do
			if mission.Id ~= missionId then
				continue
			end
			local read = Metrics.reader(core, player)
			local record = self:_record(player, group, read)
			if record.Claimed[mission.Id] then
				return nil, "claimed"
			elseif have(read, record, mission) < mission.Goal then
				return nil, "not_done"
			end
			local problem = Rewards.check(core, player, mission.Rewards)
			if problem then
				return nil, problem
			end
			core.update(player, "Progression", function(p)
				p.Missions[group.Id].Claimed[mission.Id] = true
				return p
			end)
			local granted = Rewards.grant(core, player, mission.Rewards, `Mission:{group.Id}:{mission.Id}`)
			return { Group = group.Id, Id = mission.Id, Granted = granted }, nil
		end
	end
	return nil, "bad_mission"
end

function Class.Check(self: any, player: any)
	local state = self:GetState(player)
	if state == nil then
		return
	end
	local ready = 0
	for _, group in state.Groups do
		for _, mission in group.Missions do
			if not mission.Claimed and mission.Have >= mission.Goal then
				ready += 1
			end
		end
	end
	if self._ready[player] ~= ready then
		self._ready[player] = ready
		self._deps.notify(player, { Type = "Missions", Ready = ready })
	end
end

function Class.Forget(self: any, player: any)
	self._ready[player] = nil
end

return { new = Class.new, Class = Class }
