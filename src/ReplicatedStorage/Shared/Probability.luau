--!strict
--[[
	Probability
	Owner: Person 1 (Core)

	The ONLY place that turns weights + luck into probabilities. Both the server
	(RngService, when rolling) and the client (odds display) use these functions,
	so the odds shown to players always match the odds the server rolls with.
	Pure logic: no Roblox services except Random, which is passed in.

	How luck works (see Config.Luck and SHARED_CONTRACTS.md section 6):
	  luck L is clamped to [1, Config.Luck.MaxLuck].
	  Each rarity has a LuckScaling exponent s (Common = 0).
	  adjustedWeight = baseWeight * L ^ s
	  Then all weights are normalised to sum to 1.
	So luck raises rarer tiers relative to common ones, a weight of 0 stays 0
	(luck can never create a rarity a pool doesn't contain), and the result is
	always a valid distribution.
]]

local Probability = {}

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- Clamps a luck value into the allowed range. Bad input (NaN, nil) becomes 1.
function Probability.clampLuck(luck: any, maxLuck: number): number
	if type(luck) ~= "number" or not isFinite(luck) then
		return 1
	end
	return math.clamp(luck, 1, maxLuck)
end

-- Applies luck to rarity weights.
-- weights: { [rarityId]: number }, rarities: Config.Rarities.Tiers, order: list of rarity ids.
function Probability.applyLuck(
	weights: { [string]: number },
	rarities: { [string]: any },
	luck: number,
	maxLuck: number
): { [string]: number }
	local L = Probability.clampLuck(luck, maxLuck)
	local result = {}
	for rarity, weight in weights do
		local tier = rarities[rarity]
		assert(tier ~= nil, `unknown rarity "{rarity}"`)
		assert(type(weight) == "number" and isFinite(weight) and weight >= 0, `bad weight for {rarity}`)
		local scaling = if tier.LuckAffected == false then 0 else (tier.LuckScaling or 0)
		result[rarity] = if weight == 0 then 0 else weight * (L ^ scaling)
	end
	return result
end

-- Normalises weights so they sum to 1. `order` fixes iteration order so results are deterministic.
-- Errors if there is no positive weight (an empty or all-zero table can't be rolled).
function Probability.normalize(weights: { [string]: number }, order: { string }): { [string]: number }
	local total = 0
	for _, key in order do
		local w = weights[key] or 0
		assert(isFinite(w) and w >= 0, `bad weight for {key}`)
		total += w
	end
	assert(total > 0, "weights sum to zero")
	local result = {}
	for _, key in order do
		local w = weights[key]
		if w ~= nil then
			result[key] = w / total
		end
	end
	return result
end

-- Converts probabilities (sum 1) to percentages (sum 100).
function Probability.toPercent(probs: { [string]: number }): { [string]: number }
	local result = {}
	for key, p in probs do
		result[key] = p * 100
	end
	return result
end

-- Picks one key using its weight. `rng` is a Random object (inject a seeded one in tests).
-- Keys with zero weight are never picked.
function Probability.pick(weights: { [string]: number }, order: { string }, rng: Random): string
	local total = 0
	for _, key in order do
		total += weights[key] or 0
	end
	assert(total > 0, "weights sum to zero")
	local roll = rng:NextNumber() * total
	local last: string? = nil
	for _, key in order do
		local w = weights[key] or 0
		if w > 0 then
			last = key
			if roll < w then
				return key
			end
			roll -= w
		end
	end
	-- Floating point leftovers: fall back to the last key with weight.
	return last :: string
end

-- Removes every rarity whose Order is below `minOrder` (used by pity: "at least Epic").
function Probability.atLeast(
	weights: { [string]: number },
	rarities: { [string]: any },
	minOrder: number
): { [string]: number }
	local result = {}
	for rarity, w in weights do
		if rarities[rarity].Order >= minOrder then
			result[rarity] = w
		end
	end
	return result
end

return Probability
