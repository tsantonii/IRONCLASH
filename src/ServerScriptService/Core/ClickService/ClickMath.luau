--!strict
--[[
	ClickMath
	Owner: Person 1 (Core)

	Pure reward math for one ACCEPTED click: combo, overcharge, crit, fractional carry.
	No Roblox services; time and randomness are passed in so it can be unit tested.
]]

local ClickMath = {}

export type State = {
	combo: number,
	lastAcceptedAt: number?,
	charge: number,
	overchargeUntil: number,
	carry: number,
}

export type Modifiers = {
	BaseScrap: number,
	Multiplier: number,
	CritChance: number,
	CritMultiplier: number,
}

export type Result = {
	Scrap: number,
	Crit: boolean,
	Combo: number,
	ComboMultiplier: number,
	Overcharged: boolean,
	Charge: number,
}

function ClickMath.newState(): State
	return { combo = 0, lastAcceptedAt = nil, charge = 0, overchargeUntil = -math.huge, carry = 0 }
end

-- The interval the server actually enforces: Config value clamped to the security range.
function ClickMath.effectiveInterval(cfg: any): number
	local v = cfg.MinInterval
	if type(v) ~= "number" or v ~= v then
		v = cfg.SecurityCeiling
	end
	return math.clamp(v, cfg.SecurityFloor, cfg.SecurityCeiling)
end

-- Updates `state` for an accepted click at time `now` and returns the reward.
function ClickMath.reward(state: State, mods: Modifiers, now: number, rng: Random, cfg: any): Result
	local idle = if state.lastAcceptedAt then now - state.lastAcceptedAt else math.huge
	state.lastAcceptedAt = now

	-- Combo
	if idle <= cfg.Combo.WindowSeconds then
		state.combo += 1
	else
		state.combo = 1
	end
	local steps = math.min(math.floor(state.combo / cfg.Combo.ClicksPerStep), cfg.Combo.MaxSteps)
	local comboMultiplier = 1 + steps * cfg.Combo.BonusPerStep

	-- Overcharge
	local overcharged = now < state.overchargeUntil
	if not overcharged then
		if idle ~= math.huge and idle > cfg.Combo.WindowSeconds then
			state.charge = math.max(0, state.charge - (idle - cfg.Combo.WindowSeconds) * cfg.Overcharge.DrainPerIdleSecond)
		end
		state.charge += 1
		if state.charge >= cfg.Overcharge.Threshold then
			state.charge = 0
			state.overchargeUntil = now + cfg.Overcharge.DurationSeconds
			overcharged = true
		end
	end

	-- Crit
	local crit = rng:NextNumber() < mods.CritChance

	local total = mods.BaseScrap
		* mods.Multiplier
		* comboMultiplier
		* (if overcharged then cfg.Overcharge.Multiplier else 1)
		* (if crit then mods.CritMultiplier else 1)
	if total ~= total or total < 0 then
		total = 0
	end
	total += state.carry
	local amount = math.floor(total)
	state.carry = total - amount
	if amount > cfg.MaxScrapPerClick then
		amount = cfg.MaxScrapPerClick
		state.carry = 0
	end

	return {
		Scrap = amount,
		Crit = crit,
		Combo = state.combo,
		ComboMultiplier = comboMultiplier,
		Overcharged = overcharged,
		Charge = state.charge,
	}
end

return ClickMath
