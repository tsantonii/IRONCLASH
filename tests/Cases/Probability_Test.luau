-- Tests for ReplicatedStorage.Shared.Probability: normalisation, luck and weighted picks.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Probability = require(ReplicatedStorage.Shared.Probability)
	local Rarities = require(ReplicatedStorage.Config.Rarities)
	local LuckConfig = require(ReplicatedStorage.Config.Luck)
	local expect = t.expect
	local MAX = LuckConfig.MaxLuck

	local function sum(probs)
		local total = 0
		for _, p in probs do
			total += p
		end
		return total
	end

	-- Normalised weights sum to exactly 1 (within float error).
	t.test("normalize sums to 1", function()
		local probs = Probability.normalize(Rarities.DefaultWeights, Rarities.Order)
		expect.near(sum(probs), 1, 1e-9)
	end)

	-- Luck 1 leaves the distribution unchanged.
	t.test("luck 1 does not change odds", function()
		local base = Probability.normalize(Rarities.DefaultWeights, Rarities.Order)
		local lucky = Probability.normalize(Probability.applyLuck(Rarities.DefaultWeights, Rarities.Tiers, 1, MAX), Rarities.Order)
		for _, r in Rarities.Order do
			expect.near(lucky[r], base[r], 1e-12)
		end
	end)

	-- Any luck value (including nonsense) yields a valid distribution.
	t.test("every luck value gives valid probabilities", function()
		for _, luck in { 1, 1.5, 2, 5, 10, 1000, -5, 0, 0 / 0, math.huge } do
			local probs = Probability.normalize(Probability.applyLuck(Rarities.DefaultWeights, Rarities.Tiers, luck, MAX), Rarities.Order)
			expect.near(sum(probs), 1, 1e-9)
			for _, p in probs do
				expect.truthy(p >= 0 and p <= 1 and p == p)
			end
		end
	end)

	-- Luck raises rare tiers and lowers Common.
	t.test("more luck means rarer results", function()
		local base = Probability.normalize(Rarities.DefaultWeights, Rarities.Order)
		local lucky = Probability.normalize(Probability.applyLuck(Rarities.DefaultWeights, Rarities.Tiers, 3, MAX), Rarities.Order)
		expect.truthy(lucky.Common < base.Common)
		expect.truthy(lucky.Legendary > base.Legendary)
		expect.truthy(lucky.Celestial > base.Celestial)
	end)

	-- A rarity with zero weight stays impossible however lucky the player is.
	t.test("zero weight stays zero under luck", function()
		local adjusted = Probability.applyLuck({ Common = 10, Rare = 0 }, Rarities.Tiers, MAX, MAX)
		expect.equal(adjusted.Rare, 0)
	end)

	-- Luck is clamped: above MaxLuck behaves exactly like MaxLuck; NaN like 1.
	t.test("luck is clamped", function()
		expect.equal(Probability.clampLuck(1e9, MAX), MAX)
		expect.equal(Probability.clampLuck(0 / 0, MAX), 1)
		expect.equal(Probability.clampLuck(0.2, MAX), 1)
		expect.equal(Probability.clampLuck("x", MAX), 1)
	end)

	-- Tiers marked LuckAffected = false are not boosted by luck.
	t.test("LuckAffected=false tiers ignore luck", function()
		local adjusted = Probability.applyLuck({ Common = 100, Exclusive = 5 }, Rarities.Tiers, 8, MAX)
		expect.equal(adjusted.Exclusive, 5)
	end)

	-- All-zero weights can't be normalised or rolled.
	t.test("all-zero weights error", function()
		expect.throws(function()
			Probability.normalize({ Common = 0 }, Rarities.Order)
		end)
		expect.throws(function()
			Probability.pick({ Common = 0 }, Rarities.Order, Random.new(1))
		end)
	end)

	-- pick never returns a zero-weight key.
	t.test("pick never returns zero-weight keys", function()
		local rng = Random.new(7)
		for _ = 1, 5000 do
			expect.equal(Probability.pick({ Common = 0, Rare = 3, Epic = 1 }, Rarities.Order, rng) ~= "Common", true)
		end
	end)

	-- pick frequencies match the normalised probabilities.
	t.test("pick frequencies match probabilities", function()
		local weights = { Common = 60, Uncommon = 30, Rare = 10 }
		local probs = Probability.normalize(weights, Rarities.Order)
		local counts = { Common = 0, Uncommon = 0, Rare = 0 }
		local rng = Random.new(42)
		local n = 30000
		for _ = 1, n do
			local k = Probability.pick(weights, Rarities.Order, rng)
			counts[k] += 1
		end
		for k, p in probs do
			expect.near(counts[k] / n, p, 0.015)
		end
	end)
end
