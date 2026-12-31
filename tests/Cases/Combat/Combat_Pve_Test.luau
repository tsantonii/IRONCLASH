-- PvE ladder: six tiers built from five parts, gradual difficulty, bosses that feel different.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Combat = game:GetService("ServerScriptService").Combat
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
	local CombatOpponents = require(ReplicatedStorage.Config.CombatOpponents)
	local Characters = require(ReplicatedStorage.Shared.Combat.Characters)
	local RobotGear = require(ReplicatedStorage.Shared.Combat.RobotGear)
	local PartModels = require(ReplicatedStorage.Shared.PartModels)
	local Data = require(ReplicatedStorage.Shared.Combat.RobotAnimations)
	local Opponents = require(Combat.Opponents)
	local Engine = require(Combat.BattleEngine)
	local expect = t.expect

	local MAX = CombatOpponents.MaxLevel

	t.test("60 levels across twelve tiers, each with five parts, a style and rewards", function()
		expect.equal(MAX, 60); expect.equal(#CombatOpponents.Tiers, 12)
		local tiers, nextLevel = {}, 1
		for _, tier in CombatOpponents.Tiers do
			expect.equal(tier.Levels[1], nextLevel); nextLevel = tier.Levels[2] + 1
		end
		expect.equal(nextLevel, MAX + 1)
		for level = 1, MAX do
			local fighter, cfg = Opponents.Get(level)
			tiers[cfg.Tier] = true
			local n = 0
			for _ in fighter.Parts do n += 1 end
			expect.equal(n, 5)
			expect.truthy(cfg.Rewards.Scrap > 0)
			expect.truthy(fighter.PowerRating > 0)
			expect.truthy(CombatConfig.Styles[cfg.Style], cfg.Style)
			for _, id in cfg.Abilities do expect.truthy(CombatConfig.Abilities[id], id) end
			for _, id in cfg.Mechanics do expect.truthy(CombatConfig.Mechanics[id], id) end
			expect.equal(fighter.Visual.Character, cfg.Character)
		end
		for _, tier in CombatOpponents.Tiers do expect.truthy(tiers[tier.Id]) end
	end)
	t.test("every opponent is its own character: real gear, real parts, real animations, no two alike", function()
		local seen, lines = {}, {}
		for level = 1, MAX do
			local cfg = CombatOpponents.Get(level)
			local c = Characters.Get(cfg.Character)
			expect.truthy(c, cfg.DisplayName .. " has no character")
			for _, gear in c.Gear do expect.truthy(RobotGear.has(gear), gear); expect.truthy(#RobotGear.pieces(gear) > 0) end
			for base, id in c.Moves do
				expect.truthy(Data.Animations[id], id)
				-- A swapped punch must still land on time: its impact frame is one of its keys.
				local contact = ({ Jab = 4, Cross = 5, Heavy = 12 })[base]
				if contact then
					local found = false
					for _, time in Data.Animations[id].Times do found = found or math.abs(time - contact / 30) < 1e-3 end
					expect.truthy(found, id .. " has no key at its impact")
				end
				local plain = Data.Animations[base]
				if plain then expect.equal(Data.Animations[id].Loop, plain.Loop) end
			end
			local moves = {}
			for base, id in c.Moves do table.insert(moves, base .. id) end
			table.sort(moves)
			local gear = table.concat(c.Gear, " ")
			expect.falsy(seen[gear], gear); expect.falsy(seen[table.concat(moves, " ")], cfg.DisplayName .. " moves like another")
			expect.falsy(lines[c.Line])
			seen[gear], seen[table.concat(moves, " ")], lines[c.Line] = true, true, true
			for _, category in CombatConfig.Categories do
				local look = Characters.visual(cfg)[category]
				expect.truthy(PartModels.has(look.DefinitionId), look.DefinitionId)
				expect.equal(string.match(look.DefinitionId, "^%a+"), category)
			end
		end
	end)
	t.test("every fifth opponent is a boss with mechanics and a longer time limit, and nobody else", function()
		for level = 1, 60 do
			local fighter, cfg = Opponents.Get(level)
			expect.equal(cfg.Boss, level % 5 == 0)
			expect.equal(Opponents.MaxDuration(cfg), if cfg.Boss then 75 else 30)
			if cfg.Boss then expect.truthy(#fighter.Mechanics > 0) end
		end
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
		for level = 2, MAX do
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
		expect.truthy(upsets <= 4)
	end)
	t.test("opponents use the same component formula as player parts", function()
		local part = Opponents.BuildPart({ DefinitionId = "Systems_Mk1", Rarity = "Rare", Quality = 0.5 })
		expect.near(part.Stats.Power, 10 * 1.35, 0.01); expect.near(part.Stats.Energy, 50 * 1.35, 0.01)
	end)
	t.test("invalid levels give nothing; SuggestLevel stays in range", function()
		for _, bad in { 0, MAX + 1, 1.5, "3", nil } do expect.equal(Opponents.Get(bad), nil) end
		expect.equal(Opponents.SuggestLevel(0), 1)
		expect.equal(Opponents.SuggestLevel(1e9), MAX)
	end)
end
