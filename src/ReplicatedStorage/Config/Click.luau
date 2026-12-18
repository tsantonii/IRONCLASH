--!strict
--[[
	Click
	Owner: Person 1 (Core). Reward balance numbers may be tuned by Person 4 via a PR.

	Security values (MinInterval, SecurityFloor, JitterTolerance) are enforced by
	ClickService on the server. Nothing a player buys can lower the effective
	interval below SecurityFloor.
]]

local Click = {}

-- Seconds between accepted clicks. Tune between 0.10 and 0.16. 0.12 s ~= 8.3 clicks/s.
Click.MinInterval = 0.12
-- Hard limits the effective interval is clamped into, whatever MinInterval says.
Click.SecurityFloor = 0.10
Click.SecurityCeiling = 0.16
-- A click may arrive up to this many seconds early (network jitter bunches packets).
-- It can't raise the sustained rate: each accepted click schedules the next one a full
-- interval after the previous slot, so the long-run maximum stays 1 / interval.
Click.JitterTolerance = 0.03

-- Rewards
Click.BaseScrap = 1
Click.MaxScrapPerClick = 1e9 -- sanity cap on a single click's reward

Click.Crit = {
	BaseChance = 0.05,
	MaxChance = 0.5,
	BaseMultiplier = 3,
}

-- Combo: consecutive accepted clicks no more than WindowSeconds apart.
Click.Combo = {
	WindowSeconds = 0.6,
	ClicksPerStep = 10, -- every 10 combo clicks = one step
	BonusPerStep = 0.05, -- +5% per step
	MaxSteps = 10, -- max +50%
}

-- Overcharge: every accepted click adds 1 charge. At Threshold, Overcharge is active
-- for DurationSeconds (reward x Multiplier). Charge drains while idle.
Click.Overcharge = {
	Threshold = 100,
	DurationSeconds = 5,
	Multiplier = 2,
	DrainPerIdleSecond = 20,
}

-- Accessibility auto-click: for players who can't click repeatedly. Turned on with the
-- AutoClick setting; the SERVER then clicks for them at IntervalSeconds. It shares the manual
-- click schedule, so manual + auto clicks together can never exceed 1 / MinInterval.
Click.AutoClick = {
	Enabled = true,
	IntervalSeconds = 0.5, -- 2 clicks/s; must be >= SecurityCeiling (slower than manual max)
	RewardMultiplier = 1, -- reward per auto click relative to a manual click (0..1)
	MaxSessionSeconds = 30 * 60, -- switches itself off after this long; one tap turns it back on
}

-- Suspicious behaviour logging (never bans).
Click.Suspicion = {
	RejectsPerMinuteToLog = 300, -- ~5 rejected clicks per second sustained for a minute
}

-- Auto-scavenging: a separate, server-driven income. No remote is involved.
Click.AutoScavenge = {
	TickSeconds = 5,
	-- Offline earnings, paid once when the player joins, for the time since their last save.
	-- Uses only permanent bonuses (upgrade level, game passes); timed boosts and events don't count.
	Offline = {
		Enabled = true,
		RateMultiplier = 0.5, -- fraction of the online auto-scavenge rate
		MinSeconds = 60, -- shorter absences pay nothing
		MaxSeconds = 8 * 3600, -- longest absence that pays
	},
}

return Click
