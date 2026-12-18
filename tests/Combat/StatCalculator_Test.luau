--!strict
-- Tests for ServerScriptService.Combat.StatCalculator.
-- Expected values come from the contract in SHARED_CONTRACTS.md section 8 and CombatConfig,
-- not from running the code.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local StatCalculator = require(ServerScriptService.Combat.StatCalculator) :: any
	local expect = t.expect

	-- A complete all-Common robot. Each call builds fresh tables.
	local function commonRobot()
		return {
			Head = { Id = "head1", DisplayName = "Head", Slot = "Head", Rarity = "Common", Stats = { Defense = 10 } },
			Torso = { Id = "torso1", DisplayName = "Torso", Slot = "Torso", Rarity = "Common", Stats = { Health = 50 } },
			Arms = { Id = "arms1", DisplayName = "Arms", Slot = "Arms", Rarity = "Common", Stats = { Power = 5 } },
			Legs = { Id = "legs1", DisplayName = "Legs", Slot = "Legs", Rarity = "Common", Stats = { Speed = 5 } },
		}
	end

	-- Base stats (100/10/0/5) plus Common parts at x1.0.
	t.test("adds Common component stats to the base stats", function()
		local stats = StatCalculator.Calculate(commonRobot())
		expect.deepEqual(stats, { Health = 150, Power = 15, Defense = 10, Speed = 10 })
	end)

	-- Legendary multiplies the component's stats by 2.0: 100 + 50 * 2.
	t.test("applies the rarity multiplier", function()
		local robot = commonRobot()
		robot.Torso.Rarity = "Legendary"
		local stats = StatCalculator.Calculate(robot)
		expect.near(stats.Health, 200)
	end)

	-- A component may carry several stats; all of them count.
	t.test("counts every stat on a component", function()
		local robot = commonRobot()
		robot.Arms.Stats = { Power = 5, Speed = 2 }
		local stats = StatCalculator.Calculate(robot)
		expect.near(stats.Power, 15)
		expect.near(stats.Speed, 12)
	end)

	-- A robot can fight only with every slot filled.
	t.test("returns nil and MissingSlot when a slot is empty", function()
		local robot = commonRobot()
		robot.Legs = nil :: any
		local stats, reason = StatCalculator.Calculate(robot)
		expect.equal(stats, nil)
		expect.equal(reason, "MissingSlot:Legs")
	end)

	-- A component in the wrong slot is rejected.
	t.test("returns WrongSlot when a component is in the wrong slot", function()
		local robot = commonRobot()
		robot.Head = robot.Arms
		local stats, reason = StatCalculator.Calculate(robot)
		expect.equal(stats, nil)
		expect.equal(reason, "WrongSlot:Head")
	end)

	-- Slots outside the contract are rejected.
	t.test("returns UnknownSlot for an extra slot", function()
		local robot: any = commonRobot()
		robot.Tail = { Id = "x", DisplayName = "x", Slot = "Tail", Rarity = "Common", Stats = {} }
		local stats, reason = StatCalculator.Calculate(robot)
		expect.equal(stats, nil)
		expect.equal(reason, "UnknownSlot:Tail")
	end)

	-- Rarities outside the contract are rejected.
	t.test("returns UnknownRarity for an unknown rarity", function()
		local robot: any = commonRobot()
		robot.Head.Rarity = "Godly"
		local _, reason = StatCalculator.Calculate(robot)
		expect.equal(reason, "UnknownRarity:Godly")
	end)

	-- Stats outside the four contract stats are rejected.
	t.test("returns UnknownStat for an unknown stat", function()
		local robot: any = commonRobot()
		robot.Head.Stats = { Luck = 5 }
		local _, reason = StatCalculator.Calculate(robot)
		expect.equal(reason, "UnknownStat:Luck")
	end)

	-- Negative values can't lower a robot below its base.
	t.test("rejects a negative stat value", function()
		local robot = commonRobot()
		robot.Head.Stats = { Defense = -5 }
		local stats, reason = StatCalculator.Calculate(robot)
		expect.equal(stats, nil)
		expect.equal(reason, "InvalidStatValue:Defense")
	end)

	-- NaN and infinity must never reach a match.
	t.test("rejects NaN and infinite stat values", function()
		local robotNaN = commonRobot()
		robotNaN.Torso.Stats = { Health = 0 / 0 }
		local _, reasonNaN = StatCalculator.Calculate(robotNaN)
		expect.equal(reasonNaN, "InvalidStatValue:Health")

		local robotInf = commonRobot()
		robotInf.Torso.Stats = { Health = math.huge }
		local _, reasonInf = StatCalculator.Calculate(robotInf)
		expect.equal(reasonInf, "InvalidStatValue:Health")
	end)

	-- Non-table input fails cleanly instead of erroring.
	t.test("returns InvalidInput for non-table input", function()
		local stats, reason = StatCalculator.Calculate(nil :: any)
		expect.equal(stats, nil)
		expect.equal(reason, "InvalidInput")
	end)

	-- Calculating must not change the definitions it was given.
	t.test("does not modify its input", function()
		local robot = commonRobot()
		StatCalculator.Calculate(robot)
		expect.deepEqual(robot, commonRobot())
	end)

	-- Reduction = Defense / (Defense + 50).
	t.test("damage reduction is 0 at 0, half at 50 and below 1 for huge Defense", function()
		expect.equal(StatCalculator.DamageReduction(0), 0)
		expect.near(StatCalculator.DamageReduction(50), 0.5)
		expect.truthy(StatCalculator.DamageReduction(1e9) < 1)
	end)

	-- Speed / 10, clamped to 0.1 .. 4 attacks per second.
	t.test("attacks per second follows Speed and is clamped", function()
		expect.near(StatCalculator.AttacksPerSecond(10), 1)
		expect.near(StatCalculator.AttacksPerSecond(0), 0.1)
		expect.near(StatCalculator.AttacksPerSecond(1000), 4)
	end)

	-- Base robot: effective health 100, damage per second 10 * 0.5 = 5, sqrt(500) * 10 = 223.6 -> 224.
	t.test("power rating of a base robot is 224", function()
		expect.equal(StatCalculator.PowerRating({ Health = 100, Power = 10, Defense = 0, Speed = 5 }), 224)
	end)

	-- Miss chance: 10% at equal Speed, +1% per point the target is faster, kept within 5% to 30%.
	t.test("miss chance follows the speed difference and is clamped", function()
		expect.near(StatCalculator.MissChance(10, 10), 0.1)
		expect.near(StatCalculator.MissChance(10, 15), 0.15)
		expect.near(StatCalculator.MissChance(15, 10), 0.05)
		expect.near(StatCalculator.MissChance(10, 100), 0.3)
		expect.near(StatCalculator.MissChance(100, 10), 0.05)
	end)

	-- Balanced (and no style) leaves stats unchanged.
	t.test("Balanced and nil style leave stats unchanged", function()
		local stats = { Health = 100, Power = 10, Defense = 20, Speed = 5 }
		expect.deepEqual(StatCalculator.ApplyStyle(stats, "Balanced"), stats)
		expect.deepEqual(StatCalculator.ApplyStyle(stats, nil), stats)
	end)

	-- Brawler: Power x1.15, Speed x0.9.
	t.test("Brawler raises Power and lowers Speed", function()
		local styled = StatCalculator.ApplyStyle({ Health = 100, Power = 10, Defense = 20, Speed = 5 }, "Brawler")
		expect.near(styled.Power, 11.5)
		expect.near(styled.Speed, 4.5)
		expect.near(styled.Health, 100)
		expect.near(styled.Defense, 20)
	end)

	-- Tank: Health x1.1, Defense x1.25, Speed x0.85.
	t.test("Tank raises Health and Defense and lowers Speed", function()
		local styled = StatCalculator.ApplyStyle({ Health = 100, Power = 10, Defense = 20, Speed = 10 }, "Tank")
		expect.near(styled.Health, 110)
		expect.near(styled.Defense, 25)
		expect.near(styled.Speed, 8.5)
	end)

	-- Unknown styles are rejected, not silently treated as Balanced.
	t.test("returns UnknownStyle for a style that doesn't exist", function()
		local styled, reason = StatCalculator.ApplyStyle({ Health = 100, Power = 10, Defense = 0, Speed = 5 }, "Ninja")
		expect.equal(styled, nil)
		expect.equal(reason, "UnknownStyle:Ninja")
	end)

	-- Applying a style returns new stats and leaves the input alone.
	t.test("ApplyStyle does not modify its input", function()
		local stats = { Health = 100, Power = 10, Defense = 20, Speed = 5 }
		StatCalculator.ApplyStyle(stats, "Speedster")
		expect.deepEqual(stats, { Health = 100, Power = 10, Defense = 20, Speed = 5 })
	end)

	-- More of any stat never lowers the rating.
	t.test("a stronger robot has a higher power rating", function()
		local weak = { Health = 100, Power = 10, Defense = 0, Speed = 5 }
		local strong = { Health = 150, Power = 15, Defense = 10, Speed = 10 }
		expect.truthy(StatCalculator.PowerRating(strong) > StatCalculator.PowerRating(weak))
	end)
end
