--!strict
-- Tests for ServerScriptService.Combat.PveOpponents.
-- Expected values come from CombatConfig.Pve: level 1 = 80 Health, 8 Power, 0 Defense, 4 Speed, Balanced style.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local PveOpponents = require(ServerScriptService.Combat.PveOpponents) :: any
	local expect = t.expect

	-- Level 1 is the configured start stats with the Balanced style.
	t.test("level 1 uses the start stats and Balanced style", function()
		local opponent = PveOpponents.Get(1)
		expect.equal(opponent.Id, "pve_1")
		expect.equal(opponent.DisplayName, "Scrap Bot")
		expect.equal(opponent.FightingStyle, "Balanced")
		expect.deepEqual(opponent.Stats, { Health = 80, Power = 8, Defense = 0, Speed = 4 })
	end)

	-- Level 2: Health 80 x 1.12 = 89.6, Power 8 x 1.1 = 8.8, then Brawler (Power x1.15, Speed x0.9).
	t.test("level 2 grows the stats and applies Brawler", function()
		local opponent = PveOpponents.Get(2)
		expect.equal(opponent.FightingStyle, "Brawler")
		expect.near(opponent.Stats.Health, 89.6)
		expect.near(opponent.Stats.Power, 8.8 * 1.15)
		expect.near(opponent.Stats.Defense, 3)
		expect.near(opponent.Stats.Speed, 4.6 * 0.9)
	end)

	-- Names repeat after the 10-name list with "Mk 2".
	t.test("names repeat with a Mk number after the list runs out", function()
		expect.equal(PveOpponents.Get(10).DisplayName, "Titan Core")
		expect.equal(PveOpponents.Get(11).DisplayName, "Scrap Bot Mk 2")
		expect.equal(PveOpponents.Get(21).DisplayName, "Scrap Bot Mk 3")
	end)

	-- Each level must be at least as strong as the one before, or the ladder feels broken.
	t.test("power rating never drops from one level to the next", function()
		local previous = 0
		for level = 1, 50 do
			local rating = PveOpponents.Get(level).PowerRating
			if rating < previous then
				error(string.format("level %d rating %d is below level %d rating %d", level, rating, level - 1, previous))
			end
			previous = rating
		end
	end)

	-- Same level, same opponent.
	t.test("is deterministic", function()
		expect.deepEqual(PveOpponents.Get(17), PveOpponents.Get(17))
	end)

	-- Levels outside 1..50 or not whole numbers are rejected.
	t.test("rejects invalid levels", function()
		for _, bad in { 0, 51, -1, 1.5, 0 / 0, "3" } do
			local opponent, reason = PveOpponents.Get(bad :: any)
			expect.equal(opponent, nil)
			expect.equal(reason, "InvalidLevel")
		end
	end)

	-- A robot as strong as level 10's opponent gets level 10 or higher suggested.
	t.test("suggests the highest level at or below the robot's rating", function()
		local rating10 = PveOpponents.Get(10).PowerRating
		local suggested = PveOpponents.SuggestLevel(rating10)
		expect.truthy(suggested >= 10)
		expect.truthy(PveOpponents.Get(suggested).PowerRating <= rating10)
	end)

	-- A very weak robot still gets level 1; a huge one gets the max level.
	t.test("suggestion stays within 1 and 50", function()
		expect.equal(PveOpponents.SuggestLevel(0), 1)
		expect.equal(PveOpponents.SuggestLevel(1e12), 50)
	end)
end
