-- Tests for ServerScriptService.Core.PlayerDataService.Schema.
-- Covers defaults, reconcile, migrate, isStorable and frozenCopy.
return function(t)
	local Schema = require(game:GetService("ServerScriptService").Core.PlayerDataService.Schema)
	local expect = t.expect

	-- New players start at the current schema version with zero currencies.
	t.test("default data is current version with zero currencies", function()
		local data = Schema.default(1000)
		expect.equal(data.Version, Schema.CURRENT_VERSION)
		expect.equal(data.Currencies.Scrap, 0)
		expect.equal(data.Currencies.Credits, 0)
		expect.equal(data.Currencies.Cores, 0)
		expect.equal(data.Stats.FirstJoin, 1000)
	end)

	-- Offline earnings and the admin audit trail have defaults that existing saves pick up.
	t.test("default has LastSeen and an Audit area", function()
		local data = Schema.default(1000)
		expect.equal(data.Stats.LastSeen, 1000)
		expect.equal(data.Stats.OfflinePaidAt, 0)
		expect.equal(type(data.Audit.Admin), "table")
		local old = { Version = Schema.CURRENT_VERSION, Stats = { FirstJoin = 5, LastJoin = 5 } }
		Schema.reconcile(old, Schema.default(2000))
		expect.equal(old.Stats.LastSeen, 2000)
		expect.equal(type(old.Audit.Admin), "table")
		expect.truthy(Schema.isStorable(Schema.default(1)))
	end)

	-- Progress of systems that no longer exist stays in the save, untouched.
	t.test("old daily gift, mission, milestone and achievement data loads and is kept", function()
		local progression = {
			DailyRewards = { LastDay = 20000, Streak = 3, Total = 9 }, Missions = { Daily = { Period = 20000 } },
			Achievements = { KO50 = true }, Milestones = { FirstBuild = true }, Seen = { Shops = { FightClub = true } },
			Weekly = { Week = 2900, Points = 10, Due = { { Week = 2899, Points = 50 } } },
		}
		local old = { Version = Schema.CURRENT_VERSION, Progression = Schema.deepCopy(progression) }
		local data = assert(Schema.migrate(old))
		Schema.reconcile(data, Schema.default(1))
		expect.deepEqual(data.Progression, progression)
		expect.truthy(Schema.isStorable(data))
	end)

	-- Each call returns an independent table.
	t.test("default returns a fresh table each time", function()
		local a = Schema.default(1)
		local b = Schema.default(1)
		a.Currencies.Scrap = 5
		expect.equal(b.Currencies.Scrap, 0)
	end)

	-- Every top-level area in the default data is an allowed Update area.
	t.test("every default area is listed in AREAS", function()
		for key in Schema.default(1) do
			if key ~= "Version" then
				expect.truthy(Schema.AREAS[key])
			end
		end
	end)

	-- Missing nested keys are filled in from the template.
	t.test("reconcile fills missing nested keys", function()
		local data = { Version = 1, Currencies = { Scrap = 7 } }
		Schema.reconcile(data, Schema.default(1))
		expect.equal(data.Currencies.Scrap, 7)
		expect.equal(data.Currencies.Credits, 0)
		expect.truthy(data.Inventory and data.Inventory.Components)
	end)

	-- Existing values, including falsy ones, are never overwritten.
	t.test("reconcile never overwrites existing values", function()
		local data = Schema.default(1)
		data.Currencies.Scrap = 99
		data.Stats.FirstJoin = 5
		Schema.reconcile(data, Schema.default(2000))
		expect.equal(data.Currencies.Scrap, 99)
		expect.equal(data.Stats.FirstJoin, 5)
	end)

	-- Keys not in the template are kept.
	t.test("reconcile keeps extra keys", function()
		local data = Schema.default(1)
		data.Robots.R1 = { Name = "Bolt" }
		Schema.reconcile(data, Schema.default(1))
		expect.equal(data.Robots.R1.Name, "Bolt")
	end)

	-- Data already at the current version is returned unchanged.
	t.test("migrate leaves current-version data alone", function()
		local data = Schema.default(1)
		local result, err = Schema.migrate(data)
		expect.equal(err, nil)
		expect.equal(result.Version, Schema.CURRENT_VERSION)
	end)

	-- Data written by a newer server is refused so it can't be downgraded.
	t.test("migrate refuses data from a newer version", function()
		local data = Schema.default(1)
		data.Version = Schema.CURRENT_VERSION + 1
		local result, err = Schema.migrate(data)
		expect.equal(result, nil)
		expect.truthy(err)
	end)

	-- Data without a version number is refused.
	t.test("migrate refuses data without Version", function()
		local result, err = Schema.migrate({ Currencies = {} })
		expect.equal(result, nil)
		expect.truthy(err)
	end)

	-- Old data runs through each migration step in order.
	t.test("migrate runs migration steps in order", function()
		local savedVersion = Schema.CURRENT_VERSION
		local savedMigrations = Schema.Migrations
		local ok, err = pcall(function()
			Schema.CURRENT_VERSION = 3
			Schema.Migrations = {
				[1] = function(d) d.Version = 2; d.Steps = { "1to2" }; return d end,
				[2] = function(d) d.Version = 3; table.insert(d.Steps, "2to3"); return d end,
			}
			local result, migrateErr = Schema.migrate({ Version = 1 })
			expect.equal(migrateErr, nil)
			expect.equal(result.Version, 3)
			expect.deepEqual(result.Steps, { "1to2", "2to3" })
		end)
		Schema.CURRENT_VERSION = savedVersion
		Schema.Migrations = savedMigrations
		if not ok then error(err, 0) end
	end)

	-- A missing migration step is an error, not silent data loss.
	t.test("migrate fails when a step is missing", function()
		local savedVersion = Schema.CURRENT_VERSION
		local savedMigrations = Schema.Migrations
		local ok, err = pcall(function()
			Schema.CURRENT_VERSION = 2
			Schema.Migrations = {}
			local result, migrateErr = Schema.migrate({ Version = 1 })
			expect.equal(result, nil)
			expect.truthy(migrateErr)
		end)
		Schema.CURRENT_VERSION = savedVersion
		Schema.Migrations = savedMigrations
		if not ok then error(err, 0) end
	end)

	-- Default data can be saved.
	t.test("isStorable accepts default data", function()
		expect.truthy((Schema.isStorable(Schema.default(1))))
	end)

	-- Functions can't be saved.
	t.test("isStorable rejects functions", function()
		expect.falsy((Schema.isStorable({ f = function() end })))
	end)

	-- Roblox types such as Vector3 can't be saved.
	t.test("isStorable rejects Roblox values", function()
		expect.falsy((Schema.isStorable({ v = Vector3.new(1, 2, 3) })))
	end)

	-- NaN and infinity can't be saved.
	t.test("isStorable rejects NaN and infinity", function()
		expect.falsy((Schema.isStorable({ n = 0 / 0 })))
		expect.falsy((Schema.isStorable({ n = math.huge })))
	end)

	-- Tables mixing array and dictionary keys can't be saved reliably.
	t.test("isStorable rejects mixed keys", function()
		expect.falsy((Schema.isStorable({ 1, 2, x = 3 })))
	end)

	-- Arrays with holes can't be saved reliably.
	t.test("isStorable rejects sparse arrays", function()
		expect.falsy((Schema.isStorable({ [1] = "a", [3] = "c" })))
	end)

	-- Self-referencing tables can't be saved.
	t.test("isStorable rejects cycles", function()
		local a = {}
		a.self = a
		expect.falsy((Schema.isStorable(a)))
	end)

	-- frozenCopy is read-only at every level and leaves the original editable.
	t.test("frozenCopy is deeply frozen and separate", function()
		local original = Schema.default(1)
		local copy = Schema.frozenCopy(original)
		expect.truthy(table.isfrozen(copy))
		expect.truthy(table.isfrozen(copy.Currencies))
		expect.throws(function() copy.Currencies.Scrap = 5 end)
		original.Currencies.Scrap = 5
		expect.equal(copy.Currencies.Scrap, 0)
	end)
end
