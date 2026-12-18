-- Tests for ServerScriptService.Core.ClickService: server-side cooldown, spam, duplicates and rewards.
-- Uses a fake clock, so "time" only moves when a test advances kit.clock.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local ClickConfig = require(ReplicatedStorage.Config.Click)
	local expect = t.expect

	-- Click config with crits and combos switched off unless a test turns them on.
	local function plainConfig(overrides)
		local cfg = TestKit.deepCopy(ClickConfig)
		cfg.Crit.BaseChance = 0
		cfg.Combo.BonusPerStep = 0
		cfg.Overcharge.Threshold = 1e9
		for k, v in overrides or {} do
			cfg[k] = v
		end
		return cfg
	end

	local function setup(cfg)
		local kit = TestKit.new({ clickConfig = cfg or plainConfig() })
		local p = kit:join()
		local state = { seq = 0 }
		local function click(player)
			player = player or p
			state[player] = (state[player] or 0) + 1
			return kit.s.clicks:HandleClick(player, state[player])
		end
		return kit, p, click
	end

	-- The first click is accepted and grants server-calculated scrap.
	t.test("first click is accepted and rewarded", function()
		local kit, p, click = setup()
		local result = click()
		expect.truthy(result)
		expect.equal(result.Scrap, ClickConfig.BaseScrap)
		expect.equal(kit.s.currency:Get(p, "Scrap"), ClickConfig.BaseScrap)
		expect.equal(kit.data:GetArea(p, "Stats").TotalClicks, 1)
	end)

	-- A click well inside the interval is rejected with no reward.
	t.test("too-fast click is rejected", function()
		local kit, p, click = setup()
		click()
		kit.clock += 0.05
		local result, reason = click()
		expect.equal(result, nil)
		expect.equal(reason, "too_fast")
		expect.equal(kit.s.currency:Get(p, "Scrap"), ClickConfig.BaseScrap)
	end)

	-- A click exactly one interval later is accepted.
	t.test("click after the interval is accepted", function()
		local kit, _, click = setup()
		click()
		kit.clock += 0.12
		expect.truthy(click())
	end)

	-- 100 requests in the same instant give exactly one reward.
	t.test("burst of 100 simultaneous clicks rewards once", function()
		local kit, p, click = setup()
		local accepted = 0
		for _ = 1, 100 do
			if click() then
				accepted += 1
			end
		end
		expect.equal(accepted, 1)
		expect.equal(kit.s.currency:Get(p, "Scrap"), ClickConfig.BaseScrap)
	end)

	-- Spamming every 10 ms for 10 s can't beat 1 / interval clicks per second.
	t.test("sustained spam is capped at 1/interval", function()
		local kit, _, click = setup()
		local accepted = 0
		for _ = 1, 1000 do
			if click() then
				accepted += 1
			end
			kit.clock += 0.01
		end
		local maxAllowed = math.floor(10 / 0.12) + 2
		expect.truthy(accepted <= maxAllowed)
		expect.truthy(accepted >= maxAllowed - 3)
	end)

	-- Legitimate fast clicking (8 per second) is never rejected.
	t.test("8 clicks per second are all accepted", function()
		local kit, _, click = setup()
		for _ = 1, 80 do
			expect.truthy(click())
			kit.clock += 0.125
		end
	end)

	-- Network jitter: an early packet after a late one is still accepted.
	t.test("jittered clicks averaging the interval are accepted", function()
		local kit, _, click = setup()
		expect.truthy(click())
		kit.clock += 0.14
		expect.truthy(click())
		kit.clock += 0.10 -- early by 0.02, within JitterTolerance
		expect.truthy(click())
	end)

	-- Repeated or older sequence numbers are dropped as duplicates.
	t.test("duplicate and replayed seq are rejected", function()
		local kit, p = setup()
		expect.truthy(kit.s.clicks:HandleClick(p, 1))
		kit.clock += 1
		local r1, why1 = kit.s.clicks:HandleClick(p, 1)
		expect.equal(r1, nil)
		expect.equal(why1, "duplicate")
		expect.equal(select(2, kit.s.clicks:HandleClick(p, 0)), "bad_seq")
		expect.truthy(kit.s.clicks:HandleClick(p, 5))
	end)

	-- Rejected clicks write no data at all.
	t.test("rejected clicks don't touch data", function()
		local kit, p, click = setup()
		click()
		local writes = 0
		local conn = kit.data.Changed:Connect(function()
			writes += 1
		end)
		for _ = 1, 50 do
			click()
		end
		conn:Disconnect()
		expect.equal(writes, 0)
	end)

	-- The interval can't be configured below the security floor.
	t.test("interval is clamped to the security floor", function()
		local kit, _, click = setup(plainConfig({ MinInterval = 0.01 }))
		expect.equal(kit.s.clicks:GetEffectiveInterval(), ClickConfig.SecurityFloor)
		click()
		kit.clock += 0.05
		expect.equal(click(), nil)
	end)

	-- Upgrades raise rewards but never shorten the interval.
	t.test("upgrades don't change the interval", function()
		local kit, p, click = setup()
		kit.data:Update(p, "Upgrades", function(u)
			u.ClickPower = 100
			u.ClickMultiplier = 50
			return u
		end)
		local before = kit.s.clicks:GetEffectiveInterval()
		expect.truthy(click().Scrap > ClickConfig.BaseScrap)
		kit.clock += 0.05
		expect.equal(click(), nil)
		expect.equal(kit.s.clicks:GetEffectiveInterval(), before)
	end)

	-- Each player has their own cooldown.
	t.test("players are rate limited independently", function()
		local kit, p, click = setup()
		local q = kit:join()
		expect.truthy(click(p))
		expect.truthy(click(q))
		expect.equal(click(p), nil)
		expect.equal(click(q), nil)
	end)

	-- Many simulated players clicking at once each get exactly their own rewards.
	t.test("multiple simulated players", function()
		local kit = TestKit.new({ clickConfig = plainConfig() })
		local players = {}
		for i = 1, 10 do
			players[i] = kit:join()
		end
		for round = 1, 20 do
			for _, pl in players do
				kit.s.clicks:HandleClick(pl, round * 2) -- accepted
				kit.s.clicks:HandleClick(pl, round * 2 + 1) -- same instant: rejected
			end
			kit.clock += 0.12
		end
		for _, pl in players do
			expect.equal(kit.s.currency:Get(pl, "Scrap"), 20 * ClickConfig.BaseScrap)
		end
	end)

	-- Players still loading (pre-roll ad) can't click.
	t.test("player not connected yet is ignored", function()
		local kit, p = setup()
		p.Presence = "Loading"
		local r, why = kit.s.clicks:HandleClick(p, 1)
		expect.equal(r, nil)
		expect.equal(why, "not_connected")
	end)

	-- Spam is logged for analysis but the player is never kicked.
	t.test("spam is logged, never punished", function()
		local cfg = plainConfig()
		cfg.Suspicion = { RejectsPerMinuteToLog = 10 }
		local kit, p, click = setup(cfg)
		for _ = 1, 50 do
			click()
		end
		expect.truthy(kit.s.suspicion:GetCounts(p).ClickTooFast >= 49)
		expect.truthy(#kit.logs >= 1)
		expect.equal(p.kicked, nil)
	end)

	-- Guaranteed crits multiply the reward by the crit multiplier.
	t.test("crit multiplies reward", function()
		local cfg = plainConfig()
		cfg.Crit.BaseChance = 1
		cfg.Crit.MaxChance = 1
		local _, _, click = setup(cfg)
		local result = click()
		expect.truthy(result.Crit)
		expect.equal(result.Scrap, ClickConfig.BaseScrap * cfg.Crit.BaseMultiplier)
	end)

	-- Combo builds while clicking steadily and resets after a pause.
	t.test("combo builds and resets", function()
		local cfg = plainConfig()
		cfg.Combo.BonusPerStep = 0.5
		cfg.Combo.ClicksPerStep = 2
		local kit, _, click = setup(cfg)
		local last
		for _ = 1, 4 do
			last = click()
			kit.clock += 0.12
		end
		expect.equal(last.Combo, 4)
		expect.equal(last.ComboMultiplier, 2)
		kit.clock += 5
		expect.equal(click().Combo, 1)
	end)

	-- Fractional rewards accumulate instead of being lost.
	t.test("fractional rewards carry over", function()
		local kit, p, click = setup()
		kit.data:Update(p, "Upgrades", function(u)
			u.ClickMultiplier = 1 -- x1.05
			return u
		end)
		for _ = 1, 30 do
			click()
			kit.clock += 0.12
		end
		expect.equal(kit.s.currency:Get(p, "Scrap"), 31) -- 30 * 1.05 = 31.5
	end)

	-- Overcharge activates at the threshold and doubles rewards.
	t.test("overcharge activates at threshold", function()
		local cfg = plainConfig()
		cfg.Overcharge.Threshold = 3
		local kit, _, click = setup(cfg)
		click()
		kit.clock += 0.12
		click()
		kit.clock += 0.12
		local third = click()
		expect.truthy(third.Overcharged)
		expect.equal(third.Scrap, ClickConfig.BaseScrap * cfg.Overcharge.Multiplier)
	end)
end
