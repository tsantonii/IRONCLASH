--!strict
--[[
	AutoScavengeService
	Owner: Person 1 (Core)

	Passive scrap income, completely separate from manual clicking:
	driven by a server timer, no remote, recorded as "AutoScavenge" in currency
	reasons and in Stats.ScrapFromAuto (never as clicks).

	Every Config.Click.AutoScavenge.TickSeconds, each loaded and connected player
	gets ModifierService.GetAutoScavengePerTick(player) scrap (fractions carried over).
	Players with no AutoScavenge upgrade get nothing. Offline earnings are not implemented.
]]

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	currency: any,
	modifiers: any,
	isConnected: (player: any) -> boolean,
}

function Class.new(deps: Deps)
	return setmetatable({ _deps = deps, _carry = {} :: { [any]: number } }, Class)
end

function Class.Tick(self: any, players: { any })
	local deps: Deps = self._deps
	for _, player in players do
		if deps.data:IsLoaded(player) and deps.isConnected(player) then
			local perTick = deps.modifiers:GetAutoScavengePerTick(player)
			if perTick > 0 then
				local total = perTick + (self._carry[player] or 0)
				local amount = math.floor(total)
				self._carry[player] = total - amount
				if amount > 0 then
					local ok = deps.currency:Add(player, "Scrap", amount, "AutoScavenge")
					if ok then
						deps.data:Update(player, "Stats", function(stats)
							stats.ScrapFromAuto = (stats.ScrapFromAuto or 0) + amount
							return stats
						end)
					end
				end
			end
		end
	end
end

function Class.Forget(self: any, player: any)
	self._carry[player] = nil
end

return Class
