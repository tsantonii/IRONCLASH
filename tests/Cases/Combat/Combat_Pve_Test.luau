-- PvE ladder: six tiers built from five parts, gradual difficulty, bosses that feel different.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Combat = game:GetService("ServerScriptService").Combat
	local CombatOpponents = require(ReplicatedStorage.Config.CombatOpponents)
	local Opponents = require(Combat.Opponents)
	local Engine = require(Combat.BattleEngine)
	local expect = t.expect

	t.test("30 levels across the six tiers, each with five parts, a style and rewards", function()
		expect.equal(CombatOpponents.MaxLevel, 30)
		local tiers = {}
		for level = 1, 30 do
			local fighter, cfg = Opponents.Get(level)
			tiers[cfg.Tier] = true
			local n = 0
			for _ in fighter.Parts do n += 1 end
			expect.equal(n, 5)
			expect.truthy(cfg.Rewards.Scrap > 0)
			expect.truthy(fighter.PowerRating > 0)
		end
		for _, id in { "Training", "Street", "Arena", "Elite", "Boss", "Champion" } do expect.truthy(tiers[id]) end
	end)
	t.test("every Boss-tier opponent is a boss with mechanics and a longer time limit", function()
		for level = 21, 25 do
			local fighter, cfg = Opponents.Get(level)
			expect.truthy(cfg.Boss); expect.truthy(#fighter.Mechanics > 0)
			expect.equal(Opponents.MaxDuration(cfg), 75)
		end
		expect.equal(Opponents.MaxDuration(select(2, Opponents.Get(2))), 30)
	end)
	t.test("boss fights last longer than ordinary fights", function()
		local function avg(level, challenger)
			local total = 0
			for seed = 1, 20 do
				local f, cfg = Opponents.Get(level)
				total += Engine.Simulate(Opponents.Get(challenger), f, { Seed = seed, MaxDuration = Opponents.MaxDuration(cfg) }).Duration
			end
			return total / 20
		end
		expect.truthy(avg(21, 20) > avg(19, 18))
		expect.truthy(avg(21, 20) >= 15)
	end)
	t.test("difficulty climbs: each tier's average rating beats the last", function()
		local previous = 0
		for _, tier in CombatOpponents.Tiers do
			local sum = 0
			for level = tier.Levels[1], tier.Levels[2] do sum += Opponents.Get(level).PowerRating end
			local avg = sum / (tier.Levels[2] - tier.Levels[1] + 1)
			expect.truthy(avg > previous); previous = avg
		end
	end)
	t.test("within a tier, the previous opponent rarely beats the next one", function()
		local upsets = 0
		for level = 2, 30 do
			local _, prevCfg = Opponents.Get(level - 1)
			if not prevCfg.Boss then
				local w = 0
				for seed = 1, 20 do
					local f, cfg = Opponents.Get(level)
					if Engine.Simulate(Opponents.Get(level - 1), f, { Seed = seed, MaxDuration = Opponents.MaxDuration(cfg) }).Winner == "A" then w += 1 end
				end
				if w > 12 then upsets += 1 end
			end
		end
		expect.truthy(upsets <= 2)
	end)
	t.test("opponents use the same component formula as player parts", function()
		local part = Opponents.BuildPart({ DefinitionId = "Systems_Mk1", Rarity = "Rare", Quality = 0.5 })
		expect.near(part.Stats.Power, 10 * 1.35, 0.01); expect.near(part.Stats.Energy, 50 * 1.35, 0.01)
	end)
	t.test("invalid levels give nothing; SuggestLevel stays in range", function()
		for _, bad in { 0, 31, 1.5, "3", nil } do expect.equal(Opponents.Get(bad), nil) end
		expect.equal(Opponents.SuggestLevel(0), 1)
		expect.equal(Opponents.SuggestLevel(1e9), 30)
	end)
end
