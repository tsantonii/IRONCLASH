--!strict
--[[
	MachineProgressionService
	Owner: Person 4 (Economy and Progression). Rules: Config.MachineProgression.

	Machine unlocks (the rule Core's MachineService asks before every open) and the production line, which
	opens one chosen machine repeatedly. Core still charges, rolls and grants every part.

	  service:IsUnlocked(player, poolId) -> boolean          never yields
	  service:GetState(player) -> { Machines, Production }?
	  service:SetProduction(player, poolId?) -> (Production?, err?)     nil stops it
	      err = "not_loaded" | "bad_pool" | "machine_locked" | "production_locked" | "paid_random"
	  service:Update()                                        call about once a second

	Notices: { Type = "Produced", PoolId, Result } and { Type = "ProductionStopped", PoolId, Reason }.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Upgrades = require(ReplicatedStorage.Config.Upgrades) :: any
local Metrics = require(script.Parent.Metrics)

local Class = {}
Class.__index = Class

export type Deps = {
	core: any,
	config: any, -- Config.MachineProgression
	pools: any, -- Config.LootPools
	clock: () -> number,
	season: (number) -> any?,
	upgradeLevel: (player: any, id: string) -> number,
	passSpeed: (player: any) -> number, -- 1 = normal
	passUnlocks: (player: any) -> boolean,
	notify: (player: any, payload: any) -> (),
}

function Class.new(deps: Deps)
	local order = {}
	for id in deps.config.Machines do
		table.insert(order, id)
	end
	table.sort(order, function(a, b)
		return deps.config.Machines[a].Order < deps.config.Machines[b].Order
	end)
	return setmetatable({ _deps = deps, _order = order, _lines = {} :: { [any]: any } }, Class)
end

function Class._unlock(self: any, read: (string) -> number, poolId: string): (boolean, { any })
	local deps: Deps = self._deps
	local machine = deps.config.Machines[poolId]
	if machine == nil then
		return false, {} -- no decision has been made about this machine: stay closed
	end
	local met, progress = Metrics.requirements(read, machine.Requires)
	if machine.Season and deps.season(deps.core.now()) == nil then
		met = false
	end
	return met, progress
end

function Class.IsUnlocked(self: any, player: any, poolId: string): boolean
	local core = self._deps.core
	if not core.isLoaded(player) then
		return false
	end
	return (self:_unlock(Metrics.reader(core, player), poolId))
end

-- Seconds per open for this player, or nil if they don't have a production line.
function Class.ProductionSeconds(self: any, player: any): number?
	local deps: Deps = self._deps
	local level = deps.upgradeLevel(player, "MachineEfficiency")
	if level == 0 and not deps.passUnlocks(player) then
		return nil
	end
	local P = deps.config.Production
	return math.max(P.MinSeconds, (P.BaseSeconds - Upgrades.value("MachineEfficiency", level)) / math.max(1, deps.passSpeed(player)))
end

function Class._production(self: any, player: any): any
	local line = self._lines[player]
	local seconds = self:ProductionSeconds(player)
	return {
		Unlocked = seconds ~= nil,
		Seconds = seconds,
		PoolId = line and line.PoolId,
		NextIn = line and math.max(0, line.NextAt - self._deps.clock()),
	}
end

function Class.GetState(self: any, player: any): any?
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil
	end
	local read = Metrics.reader(deps.core, player)
	local machines = {}
	for _, id in self._order do
		local pool = deps.pools[id]
		local unlocked, progress = self:_unlock(read, id)
		table.insert(machines, {
			PoolId = id,
			DisplayName = pool.DisplayName,
			Cost = table.clone(pool.Cost),
			Enabled = pool.Enabled ~= false,
			PaidRandom = pool.PaidRandom == true,
			LuckAllowed = pool.LuckAllowed ~= false,
			Unlocked = unlocked,
			Requires = progress,
		})
	end
	return { Machines = machines, Production = self:_production(player) }
end

function Class.SetProduction(self: any, player: any, poolId: string?): (any?, string?)
	local deps: Deps = self._deps
	if not deps.core.isLoaded(player) then
		return nil, "not_loaded"
	end
	if poolId == nil then
		self._lines[player] = nil
		return self:_production(player), nil
	end
	local pool = deps.pools[poolId]
	if pool == nil or pool.Enabled == false then
		return nil, "bad_pool"
	end
	if pool.PaidRandom then
		return nil, "paid_random" -- spending Robux-backed currency is always the player's own click
	end
	if not self:IsUnlocked(player, poolId) then
		return nil, "machine_locked"
	end
	local seconds = self:ProductionSeconds(player)
	if seconds == nil then
		return nil, "production_locked"
	end
	local line = self._lines[player]
	if line == nil or line.PoolId ~= poolId then
		-- A switch keeps the old timer, so switching back and forth is never faster than waiting.
		local now = deps.clock()
		self._lines[player] = { PoolId = poolId, NextAt = if line then math.max(line.NextAt, now) else now + seconds, Busy = line and line.Busy or false }
	end
	return self:_production(player), nil
end

function Class._open(self: any, player: any, line: any)
	local deps: Deps = self._deps
	local ok, result, err = pcall(deps.core.openMachine, player, line.PoolId) -- may yield (serial numbers)
	line.Busy = false
	if not ok then
		deps.core.log(`[Production] {tostring(result)}`)
		result, err = nil, "failed"
	end
	if result then
		deps.notify(player, { Type = "Produced", PoolId = line.PoolId, Result = result })
	elseif self._lines[player] == line then
		self._lines[player] = nil
		deps.notify(player, { Type = "ProductionStopped", PoolId = line.PoolId, Reason = err or "failed" })
	end
end

function Class.Update(self: any)
	local now = self._deps.clock()
	for player, line in table.clone(self._lines) do
		if not self._deps.core.isLoaded(player) then
			self._lines[player] = nil
		elseif not line.Busy and now >= line.NextAt then
			local seconds = self:ProductionSeconds(player)
			if seconds == nil then
				-- The pass that unlocked it ended.
				self._lines[player] = nil
				self._deps.notify(player, { Type = "ProductionStopped", PoolId = line.PoolId, Reason = "production_locked" })
			else
				line.NextAt = now + seconds
				line.Busy = true
				task.spawn(self._open, self, player, line)
			end
		end
	end
end

function Class.Forget(self: any, player: any)
	self._lines[player] = nil
end

return { new = Class.new, Class = Class }
