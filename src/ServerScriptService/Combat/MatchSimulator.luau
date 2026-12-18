--!strict
-- MatchSimulator
-- Owner: Person 2 (Combat)
-- Simulates an automatic boxing match between two robots on the server and returns the
-- result plus a time-ordered list of punches (for animations and spectating later).
--
-- It is deterministic: the same two stat blocks and the same seed always give the same match,
-- so a match can be replayed or checked. It doesn't wait in real time; it computes the whole
-- match at once.
--
-- How a match works:
--   * Each robot punches every 1 / AttacksPerSecond(Speed) seconds, starting one interval in.
--   * Each punch first rolls StatCalculator.MissChance (faster targets dodge more). A miss deals 0 damage
--     but is still logged, so animations can show it.
--   * A hit deals max(MinDamage, Power * (1 - target's DamageReduction) * random(1 +/- DamageVariance)).
--   * Health reaching 0 is a KO. If both punch at the same moment, a seeded coin flip decides who goes first.
--   * At MaxDuration, the robot with the higher fraction of its health left wins by decision;
--     equal fractions are a draw.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
local CombatTypes = require(script.Parent.CombatTypes)
local StatCalculator = require(script.Parent.StatCalculator)

type RobotStats = CombatTypes.RobotStats
type MatchEvent = CombatTypes.MatchEvent
type MatchResult = CombatTypes.MatchResult
type Side = CombatTypes.Side

local MatchSimulator = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function validateStats(stats: any, label: string)
	if type(stats) ~= "table" then
		error(string.format("MatchSimulator: robot %s stats must be a table", label), 3)
	end
	for _, statName in CombatConfig.StatNames do
		if not isFiniteNumber(stats[statName]) or stats[statName] < 0 then
			error(string.format("MatchSimulator: robot %s has an invalid %s", label, statName), 3)
		end
	end
	if stats.Health <= 0 then
		error(string.format("MatchSimulator: robot %s must start with Health above 0", label), 3)
	end
end

local function round2(value: number): number
	return math.floor(value * 100 + 0.5) / 100
end

--[[
	Runs a full match.
	statsA, statsB: each robot's stats (from StatCalculator.Calculate).
	seed: integer that fixes all randomness in the match. The caller picks it on the server.
	Errors on invalid input; that is a server bug, never player input.
]]
function MatchSimulator.Simulate(statsA: RobotStats, statsB: RobotStats, seed: number): MatchResult
	validateStats(statsA, "A")
	validateStats(statsB, "B")
	if not isFiniteNumber(seed) or seed ~= math.floor(seed) then
		error("MatchSimulator: seed must be an integer", 2)
	end

	local match = CombatConfig.Match
	local rng = Random.new(seed)

	local stats: { [Side]: RobotStats } = { A = statsA, B = statsB }
	local health: { [Side]: number } = { A = statsA.Health, B = statsB.Health }
	local interval: { [Side]: number } = {
		A = 1 / StatCalculator.AttacksPerSecond(statsA.Speed),
		B = 1 / StatCalculator.AttacksPerSecond(statsB.Speed),
	}
	local nextAttack: { [Side]: number } = { A = interval.A, B = interval.B }

	local events: { MatchEvent } = {}
	local winner: Side | "Draw" = "Draw"
	local endReason: "KO" | "Decision" | "Draw" = "Draw"
	local duration = match.MaxDuration

	while math.min(nextAttack.A, nextAttack.B) <= match.MaxDuration do
		local attacker: Side
		if nextAttack.A < nextAttack.B then
			attacker = "A"
		elseif nextAttack.B < nextAttack.A then
			attacker = "B"
		else
			attacker = if rng:NextNumber() < 0.5 then "A" else "B"
		end
		local target: Side = if attacker == "A" then "B" else "A"
		local now = nextAttack[attacker]

		local missed = rng:NextNumber() < StatCalculator.MissChance(stats[attacker].Speed, stats[target].Speed)
		local damage = 0
		if not missed then
			local variance = 1 + rng:NextNumber(-match.DamageVariance, match.DamageVariance)
			local rawDamage = stats[attacker].Power * (1 - StatCalculator.DamageReduction(stats[target].Defense)) * variance
			damage = round2(math.max(match.MinDamage, rawDamage))
			health[target] = math.max(0, round2(health[target] - damage))
		end
		table.insert(events, {
			Time = round2(now),
			Attacker = attacker,
			Missed = missed,
			Damage = damage,
			TargetHealth = health[target],
		})

		if health[target] <= 0 then
			winner = attacker
			endReason = "KO"
			duration = round2(now)
			break
		end

		nextAttack[attacker] = now + interval[attacker]
	end

	if endReason ~= "KO" then
		local fractionA = health.A / statsA.Health
		local fractionB = health.B / statsB.Health
		if fractionA > fractionB then
			winner, endReason = "A", "Decision"
		elseif fractionB > fractionA then
			winner, endReason = "B", "Decision"
		else
			winner, endReason = "Draw", "Draw"
		end
	end

	return {
		Winner = winner,
		EndReason = endReason,
		Duration = duration,
		Events = events,
		StartHealth = { A = statsA.Health, B = statsB.Health },
		FinalHealth = { A = health.A, B = health.B },
	}
end

return MatchSimulator
