--!strict
--[[
	TournamentCombat
	Owner: Person 4 (Economy and Progression). TEMPORARY ADAPTER over Person 2's BattleService.

	Tournaments need to start a fight between two chosen players. Combat has no public call for that yet, so
	this is the one place that reaches into BattleService (its internal _startPvp). The proposed public call is
	BattleService:StartTournamentMatch(a, b, { BestOf }) (SHARED_CONTRACTS 15.4); once it exists it is used
	automatically and the fallback below can go. If neither exists, tournaments stay closed.

	Fights use Mode "Tournament" with the ranked stat normalisation, so money can't buy a win. They never change
	rating. Combat simulates, streams and decides them; spectating works like any other public battle.

	  TournamentCombat.new(getCombat)     getCombat() -> Combat.CombatServices (filled in once combat started)
	  adapter:Available() -> boolean
	  adapter:Fighter(player) -> (fighter?, reason?)    the active robot, real (not normalised) PowerRating
	  adapter:IsBusy(player) -> boolean
	  adapter:Start(a, b, bestOf) -> (battleId?, reason?)
]]

local Adapter = {}
Adapter.__index = Adapter

function Adapter.new(getCombat: () -> any)
	return setmetatable({ _get = getCombat }, Adapter)
end

function Adapter.Available(self: any): boolean
	local combat = self._get()
	local battles = combat and combat.Battles
	return battles ~= nil
		and combat.Robots ~= nil
		and (type(battles.StartTournamentMatch) == "function" or type(battles._startPvp) == "function")
end

function Adapter.Fighter(self: any, player: any): (any?, string?)
	return self._get().Robots:GetFighter(player)
end

function Adapter.IsBusy(self: any, player: any): boolean
	return self._get().Battles:IsBusy(player)
end

function Adapter.Start(self: any, a: any, b: any, bestOf: number): (string?, string?)
	local battles = self._get().Battles
	if battles:IsBusy(a) or battles:IsBusy(b) then
		return nil, "Busy"
	end
	-- Out of matchmaking first, or the queue could start a second battle for the same player.
	battles:LeaveQueue(a)
	battles:LeaveQueue(b)
	local battle, reason
	if type(battles.StartTournamentMatch) == "function" then
		battle, reason = battles:StartTournamentMatch(a, b, { BestOf = bestOf })
	else
		-- Ranked = true only asks for normalised stats here; rating depends on the mode being "Ranked".
		battle, reason = battles:_startPvp("Tournament", a, b, { BestOf = bestOf, Ranked = true })
	end
	return battle and battle.Id, reason
end

return Adapter
