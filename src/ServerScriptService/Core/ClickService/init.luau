--!strict
--[[
	ClickService
	Owner: Person 1 (Core)

	Server-authoritative manual clicking.

	Flow for remote Core_Click(seq):
	  RemoteGuard: flood rate limit + payload validation (cheap)
	  ClickService.HandleClick:
	    1. data loaded and player.Presence == Connected, else ignored
	    2. seq must be greater than the last seq seen (drops duplicated/replayed requests)
	    3. interval check on the SERVER clock (os.clock). Client timestamps are never used.
	       Accepted if now >= nextAllowed - JitterTolerance; then
	       nextAllowed = max(now, nextAllowed) + interval.
	       => sustained maximum is exactly 1 / interval clicks per second.
	    4. rejected: counted in SuspicionLog, nothing else (no reward, no reply, no data writes)
	    5. accepted: reward computed by ClickMath from ModifierService values; Scrap granted
	       through CurrencyService; result sent back with Core_ClickResult.

	The interval is Config.Click.MinInterval clamped to [SecurityFloor, SecurityCeiling].
	No upgrade, boost or purchase changes it.

	Server API:
	  ClickService.GetEffectiveInterval() -> number
	  ClickService.GetState(player) -> { Combo, Charge, OverchargeActive }?   (for UI/debug)

	Future (designed for, not built): accessibility auto-click and server-run automation
	must call a separate entry point with its own source tag and their own lower rate,
	never HandleClick, so they are never confused with manual clicks in stats or logs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClickConfig = require(ReplicatedStorage.Config.Click)
local ClickMath = require(script.ClickMath)

local Class = {}
Class.__index = Class

export type Deps = {
	data: any,
	currency: any,
	modifiers: any,
	suspicion: any,
	clock: () -> number,
	rng: Random,
	isConnected: (player: any) -> boolean,
	config: any?, -- defaults to Config.Click (tests pass their own)
}

function Class.new(deps: Deps)
	return setmetatable({
		_deps = deps,
		_cfg = deps.config or ClickConfig,
		_state = {} :: { [any]: any },
	}, Class)
end

function Class.GetEffectiveInterval(self: any): number
	return ClickMath.effectiveInterval(self._cfg)
end

function Class._stateFor(self: any, player: any): any
	local st = self._state[player]
	if st == nil then
		st = { nextAllowed = -math.huge, lastSeq = 0, math = ClickMath.newState() }
		self._state[player] = st
	end
	return st
end

-- Returns (result, nil) for an accepted click or (nil, reason) for a rejected one.
function Class.HandleClick(self: any, player: any, seq: any): (any?, string?)
	local deps: Deps = self._deps
	if not deps.data:IsLoaded(player) then
		return nil, "not_loaded"
	end
	if not deps.isConnected(player) then
		return nil, "not_connected"
	end
	local st = self:_stateFor(player)
	if type(seq) ~= "number" or seq ~= math.floor(seq) or seq < 1 then
		deps.suspicion:Record(player, "ClickBadSeq")
		return nil, "bad_seq"
	end
	if seq <= st.lastSeq then
		deps.suspicion:Record(player, "ClickDuplicate")
		return nil, "duplicate"
	end
	st.lastSeq = seq

	local now = deps.clock()
	local cfg = self._cfg
	if now < st.nextAllowed - cfg.JitterTolerance then
		deps.suspicion:Record(player, "ClickTooFast")
		return nil, "too_fast"
	end
	st.nextAllowed = math.max(now, st.nextAllowed) + ClickMath.effectiveInterval(cfg)

	local mods = deps.modifiers:GetClick(player)
	local result = ClickMath.reward(st.math, mods, now, deps.rng, cfg)

	if result.Scrap > 0 then
		deps.currency:Add(player, "Scrap", result.Scrap, "Click")
	end
	deps.data:Update(player, "Stats", function(stats)
		stats.TotalClicks = (stats.TotalClicks or 0) + 1
		stats.ScrapFromClicks = (stats.ScrapFromClicks or 0) + result.Scrap
		if result.Crit then
			stats.CritClicks = (stats.CritClicks or 0) + 1
		end
		return stats
	end)

	return {
		Seq = seq,
		Scrap = result.Scrap,
		Crit = result.Crit,
		Combo = result.Combo,
		ComboMultiplier = result.ComboMultiplier,
		Overcharged = result.Overcharged,
		Charge = result.Charge,
		Balance = deps.currency:Get(player, "Scrap"),
	},
		nil
end

function Class.GetState(self: any, player: any): any?
	local st = self._state[player]
	if st == nil then
		return nil
	end
	return {
		Combo = st.math.combo,
		Charge = st.math.charge,
		OverchargeActive = self._deps.clock() < st.math.overchargeUntil,
	}
end

function Class.Forget(self: any, player: any)
	self._state[player] = nil
end

--------------------------------------------------------------------------------

local ClickService = { new = Class.new, Class = Class }

local function shared()
	return (require(script.Parent.CoreRoot) :: any).get().clicks
end

function ClickService.GetEffectiveInterval(): number
	return shared():GetEffectiveInterval()
end
function ClickService.GetState(player: Player)
	return shared():GetState(player)
end

return ClickService
