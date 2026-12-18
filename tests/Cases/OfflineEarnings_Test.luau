-- Tests for offline auto-scavenge earnings (AutoScavengeService.GrantOffline).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Schema = require(ServerScriptService.Core.PlayerDataService.Schema)
	local ClickConfig = require(ReplicatedStorage.Config.Click)
	local CoreUpgrades = require(ReplicatedStorage.Config.CoreUpgrades)
	local expect = t.expect

	local Auto = ClickConfig.AutoScavenge
	local Offline = Auto.Offline

	-- Expected payout for `level` AutoScavenge levels over `seconds` (permanent rate only).
	local function expected(level, seconds)
		local perTick = level * CoreUpgrades.AutoScavenge.ScrapPerTickPerLevel
		return math.floor(perTick * (math.min(seconds, Offline.MaxSeconds) / Auto.TickSeconds) * Offline.RateMultiplier)
	end

	-- A player with `level` AutoScavenge levels who was away `away` seconds before this join.
	local function setup(level, away)
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.AutoScavenge = level
			return u
		end)
		kit.data:Update(p, "Stats", function(s)
			s.LastJoin = kit.time
			s.LastSeen = kit.time - away
			s.OfflinePaidAt = 0
			return s
		end)
		return kit, p
	end

	t.test("config is sane", function()
		expect.truthy(Offline.Enabled)
		expect.truthy(Offline.RateMultiplier > 0 and Offline.RateMultiplier <= 1)
		expect.truthy(Offline.MaxSeconds >= Offline.MinSeconds)
	end)

	-- A brand-new player was never away, so they get nothing.
	t.test("new player gets nothing", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		expect.equal(kit.data:GetArea(p, "Stats").LastOffline, nil)
	end)

	-- One hour away pays the permanent rate times the offline multiplier.
	t.test("pays for time away", function()
		local kit, p = setup(2, 3600)
		local paid, seconds = kit.s.auto:GrantOffline(p)
		expect.equal(seconds, 3600)
		expect.equal(paid, expected(2, 3600))
		expect.truthy(paid > 0)
		expect.equal(kit.s.currency:Get(p, "Scrap"), paid)
		local stats = kit.data:GetArea(p, "Stats")
		expect.equal(stats.ScrapFromOffline, paid)
		expect.equal(stats.LastOffline.Scrap, paid)
		expect.equal(stats.LastOffline.Seconds, 3600)
		expect.equal(stats.LastOffline.At, stats.LastJoin)
		-- Offline income is not counted as online auto-scavenge or clicks.
		expect.equal(stats.ScrapFromAuto, 0)
		expect.equal(stats.TotalClicks, 0)
	end)

	-- Long absences are capped at MaxSeconds.
	t.test("caps long absences", function()
		local kit, p = setup(2, Offline.MaxSeconds * 10)
		local paid, seconds = kit.s.auto:GrantOffline(p)
		expect.equal(seconds, Offline.MaxSeconds)
		expect.equal(paid, expected(2, Offline.MaxSeconds))
	end)

	-- Short absences (e.g. a quick rejoin) pay nothing.
	t.test("short absence pays nothing", function()
		local kit, p = setup(10, Offline.MinSeconds - 1)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
	end)

	-- Calling it again in the same session never pays twice.
	t.test("pays at most once per session", function()
		local kit, p = setup(2, 3600)
		local first = kit.s.auto:GrantOffline(p)
		expect.truthy(first > 0)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
		expect.equal(kit.s.currency:Get(p, "Scrap"), first)
	end)

	-- Without the upgrade there is no auto-scavenge income, online or offline.
	t.test("no upgrade, no offline earnings", function()
		local kit, p = setup(0, 3600)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
	end)

	-- A boost or event active when the player joins can't multiply hours of absence.
	t.test("boosts and events are ignored", function()
		local kit, p = setup(2, 3600)
		kit.s.boosts:AddTimed(p, "Rush", "AutoScavenge", 5, 600, "Test")
		kit.s.events:Set("Storm", { Kind = "AutoScavenge", Mode = "Multiply", Value = 5 })
		expect.equal(kit.s.auto:GrantOffline(p), expected(2, 3600))
		-- ...but they still apply to online ticks.
		expect.truthy(kit.s.modifiers:GetAutoScavengePerTick(p) > kit.s.modifiers:GetAutoScavengePerTick(p, true))
	end)

	-- A last-seen time after the join time (clock skew between servers) pays nothing.
	t.test("clock skew pays nothing", function()
		local kit, p = setup(2, -500)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
	end)

	-- Corrupted timestamps never pay or error.
	t.test("bad timestamps pay nothing", function()
		local kit, p = setup(2, 3600)
		kit.data:Update(p, "Stats", function(s)
			s.LastSeen = "yesterday"
			return s
		end)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
	end)

	-- Disabled in config: nothing is paid.
	t.test("disabled config pays nothing", function()
		local config = TestKit.deepCopy(ClickConfig)
		config.AutoScavenge.Offline.Enabled = false
		local kit = TestKit.new({ clickConfig = config })
		local p = kit:join()
		kit.data:Update(p, "Upgrades", function(u)
			u.AutoScavenge = 2
			return u
		end)
		kit.data:Update(p, "Stats", function(s)
			s.LastSeen = kit.time - 3600
			return s
		end)
		expect.equal(kit.s.auto:GrantOffline(p), 0)
	end)

	-- Full flow: leaving saves LastSeen; rejoining an hour later pays automatically.
	t.test("leave and rejoin pays through a real save", function()
		local kit = TestKit.new()
		local player = TestKit.makePlayer()
		local store = { data = {} }
		function store:UpdateAsync(key, fn)
			local value = fn(Schema.deepCopy(self.data[key]), nil)
			if value ~= nil then
				self.data[key] = Schema.deepCopy(value)
			end
			return value
		end
		kit.data._deps.store = store
		kit.data:_load(player)
		expect.equal(kit.s.currency:Get(player, "Scrap"), 0) -- first join: nothing
		kit.data:Update(player, "Upgrades", function(u)
			u.AutoScavenge = 3
			return u
		end)
		kit.time += 100
		kit.data:_release(player)
		local saved = store.data["User_" .. player.UserId].Data
		expect.equal(saved.Stats.LastSeen, kit.time)

		kit.time += 3600
		kit.data:_load(player)
		expect.equal(kit.s.currency:Get(player, "Scrap"), expected(3, 3600))
		expect.equal(kit.data:GetArea(player, "Stats").LastOffline.Seconds, 3600)

		-- An autosave in this session doesn't cause a second payout.
		kit.data:_save(kit.data._profiles[player], false)
		kit.s.auto:GrantOffline(player)
		expect.equal(kit.s.currency:Get(player, "Scrap"), expected(3, 3600))
	end)
end
