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

	Welding stations: with a `station` dependency (the game always has one) clicks only pay while the
	player stands at their own station (StationService.IsWelding). While they stand there the server also
	welds slowly by itself, once every Config.Weld.IdleSeconds, whatever the AutoClick setting says.

	Server API:
	  ClickService.GetEffectiveInterval() -> number
	  ClickService.GetState(player) -> { Combo, Charge, OverchargeActive, AutoClickEndsIn }?   (for UI/debug)

	Accessibility auto-click (AutoTick, run by CoreRoot every Config.Click.AutoClick.IntervalSeconds):
	  * Only for players whose AutoClick setting is on (set through Core_UpdateSetting; no new remote).
	  * The SERVER clicks; the client sends nothing. Same reward math as a manual click
	    (x RewardMultiplier), currency reason "AutoClick", counted in Stats.AutoClicks /
	    ScrapFromAutoClicks, never in TotalClicks.
	  * Shares the manual schedule: an auto click takes a slot like a manual one, so the two
	    together never exceed 1 / interval. A manual click that lands on a slot an auto click
	    just took is rejected but NOT counted as suspicious.
	  * Each session switches itself off after MaxSessionSeconds (the setting is set back to
	    false, which the UI sees); turning it on again starts a new session.
	  * Results are sent on Core_ClickResult with Seq = 0 and Auto = true.
	Other server automation must add its own entry point like this one, never call HandleClick.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClickConfig = require(ReplicatedStorage.Config.Click)
local WeldConfig = require(ReplicatedStorage.Config.Weld)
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
	settings: any?, -- SettingsService instance (needed for auto-click)
	station: any?, -- StationService instance; nil = clicks count anywhere (tests)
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
		-- autoSlot: the nextAllowed value set by the last auto click (to tell its slot apart)
		-- autoSince: when the current auto-click session started (nil = not running)
		st = { nextAllowed = -math.huge, lastSeq = 0, math = ClickMath.newState(), autoSlot = nil, autoSince = nil }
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
	if deps.station and not deps.station:IsWelding(player) then
		return nil, "not_welding" -- walked off the station; normal, so not suspicious
	end

	local now = deps.clock()
	local cfg = self._cfg
	if now < st.nextAllowed - cfg.JitterTolerance then
		-- Losing a slot to the player's own auto-click is expected, not suspicious.
		if st.autoSlot ~= st.nextAllowed then
			deps.suspicion:Record(player, "ClickTooFast")
		end
		return nil, "too_fast"
	end
	st.nextAllowed = math.max(now, st.nextAllowed) + ClickMath.effectiveInterval(cfg)

	local result = self:_reward(player, st, now, 1, false)
	result.Seq = seq
	return result, nil
end

-- Computes and grants the reward for an accepted click (manual or auto). Never yields.
function Class._reward(self: any, player: any, st: any, now: number, rewardMultiplier: number, auto: boolean): any
	local deps: Deps = self._deps
	local cfg = self._cfg
	local mods = table.clone(deps.modifiers:GetClick(player))
	mods.Multiplier *= rewardMultiplier
	local result = ClickMath.reward(st.math, mods, now, deps.rng, cfg)

	if result.Scrap > 0 then
		deps.currency:Add(player, "Scrap", result.Scrap, if auto then "AutoClick" else "Click")
	end
	deps.data:Update(player, "Stats", function(stats)
		if auto then
			stats.AutoClicks = (stats.AutoClicks or 0) + 1
			stats.ScrapFromAutoClicks = (stats.ScrapFromAutoClicks or 0) + result.Scrap
		else
			stats.TotalClicks = (stats.TotalClicks or 0) + 1
			stats.ScrapFromClicks = (stats.ScrapFromClicks or 0) + result.Scrap
			if result.Crit then
				stats.CritClicks = (stats.CritClicks or 0) + 1
			end
		end
		return stats
	end)

	return {
		Seq = 0,
		Auto = auto,
		Scrap = result.Scrap,
		Crit = result.Crit,
		Combo = result.Combo,
		ComboMultiplier = result.ComboMultiplier,
		Overcharged = result.Overcharged,
		Charge = result.Charge,
		Balance = deps.currency:Get(player, "Scrap"),
	}
end

-- One auto-click attempt for one player. Returns (result, nil) when a click was made,
-- otherwise (nil, reason): "disabled", "not_loaded", "not_connected", "off",
-- "session_ended", "slot_taken", "not_welding" (setting on, but not at the station) or "idle_wait"
-- (at the station with the setting off: the slow weld isn't due yet).
function Class.AutoClick(self: any, player: any): (any?, string?)
	local deps: Deps = self._deps
	local auto = self._cfg.AutoClick
	if auto == nil or auto.Enabled ~= true or deps.settings == nil then
		return nil, "disabled"
	end
	if not deps.data:IsLoaded(player) then
		return nil, "not_loaded"
	end
	local settings = deps.settings:Get(player)
	local welding = deps.station ~= nil and deps.station:IsWelding(player)
	local on = settings ~= nil and settings.AutoClick == true
	if not on and not welding then
		local st = self._state[player]
		if st then
			st.autoSince = nil
		end
		return nil, "off"
	end
	if not deps.isConnected(player) then
		return nil, "not_connected"
	end

	local st = self:_stateFor(player)
	local now = deps.clock()
	if not on then
		st.autoSince = nil
		if now - (st.idleAt or -math.huge) < WeldConfig.IdleSeconds - 0.1 then
			return nil, "idle_wait"
		end
	elseif deps.station and not welding then
		return nil, "not_welding"
	elseif st.autoSince == nil then
		st.autoSince = now
	end
	if on and now - st.autoSince >= auto.MaxSessionSeconds then
		st.autoSince = nil
		deps.settings:Set(player, "AutoClick", false)
		return nil, "session_ended"
	end
	if now < st.nextAllowed - self._cfg.JitterTolerance then
		return nil, "slot_taken" -- a manual click just used this slot
	end
	st.nextAllowed = math.max(now, st.nextAllowed) + ClickMath.effectiveInterval(self._cfg)
	st.autoSlot = st.nextAllowed
	st.idleAt = now
	return self:_reward(player, st, now, auto.RewardMultiplier, true), nil
end

-- Runs AutoClick for every player; onResult(player, result) is called for each click made.
function Class.AutoTick(self: any, players: { any }, onResult: ((any, any) -> ())?)
	for _, player in players do
		local result = self:AutoClick(player)
		if result and onResult then
			onResult(player, result)
		end
	end
end

function Class.GetState(self: any, player: any): any?
	local st = self._state[player]
	if st == nil then
		return nil
	end
	local now = self._deps.clock()
	local auto = self._cfg.AutoClick
	return {
		Combo = st.math.combo,
		Charge = st.math.charge,
		OverchargeActive = now < st.math.overchargeUntil,
		AutoClickEndsIn = if st.autoSince and auto then math.max(0, auto.MaxSessionSeconds - (now - st.autoSince)) else nil,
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
