-- Tests for the accessibility auto-click (ClickService.AutoClick / AutoTick).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local ClickConfig = require(ReplicatedStorage.Config.Click)
	local CoreRemotes = require(ServerScriptService.Core.CoreRemotes)
	local ConfigValidator = require(ServerScriptService.Core.ConfigValidator)
	local expect = t.expect

	-- Click config with crits off, so rewards are exact.
	local function config(edit)
		local c = TestKit.deepCopy(ClickConfig)
		c.Crit.BaseChance = 0
		c.Crit.MaxChance = 0
		if edit then
			edit(c)
		end
		return c
	end

	local function setup(edit)
		local cfg = config(edit)
		local kit = TestKit.new({ clickConfig = cfg })
		local p = kit:join()
		return kit, p, cfg
	end

	local function enable(kit, p)
		local ok, err = kit.s.settings:Set(p, "AutoClick", true)
		assert(ok, err)
	end

	t.test("off by default", function()
		local kit, p = setup()
		expect.equal(kit.s.settings:Get(p).AutoClick, false)
		local result, reason = kit.s.clicks:AutoClick(p)
		expect.equal(result, nil)
		expect.equal(reason, "off")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
	end)

	t.test("server clicks when turned on", function()
		local kit, p = setup()
		local reasons = {}
		kit.s.currency.Changed:Connect(function(_, _, _, _, reason)
			table.insert(reasons, reason)
		end)
		enable(kit, p)
		local result = kit.s.clicks:AutoClick(p)
		expect.truthy(result)
		expect.equal(result.Auto, true)
		expect.equal(result.Seq, 0)
		expect.equal(result.Scrap, 1)
		expect.equal(result.Balance, 1)
		expect.equal(reasons[1], "AutoClick")
		local stats = kit.data:GetArea(p, "Stats")
		expect.equal(stats.AutoClicks, 1)
		expect.equal(stats.ScrapFromAutoClicks, 1)
		expect.equal(stats.TotalClicks, 0) -- never counted as manual clicks
	end)

	-- Calling it more often than the interval never clicks more often.
	t.test("extra ticks in the same slot do nothing", function()
		local kit, p = setup()
		enable(kit, p)
		expect.truthy(kit.s.clicks:AutoClick(p))
		for _ = 1, 50 do
			local result, reason = kit.s.clicks:AutoClick(p)
			expect.equal(result, nil)
			expect.equal(reason, "slot_taken")
		end
		expect.equal(kit.data:GetArea(p, "Stats").AutoClicks, 1)
	end)

	-- At the configured interval it clicks every tick: 60 s at 0.5 s = 120 clicks.
	t.test("clicks once per tick at the configured rate", function()
		local kit, p, cfg = setup()
		enable(kit, p)
		local ticks = math.floor(60 / cfg.AutoClick.IntervalSeconds)
		for _ = 1, ticks do
			kit.s.clicks:AutoClick(p)
			kit.clock += cfg.AutoClick.IntervalSeconds
		end
		expect.equal(kit.data:GetArea(p, "Stats").AutoClicks, ticks)
	end)

	-- Manual and auto clicks share one schedule, so together they can't beat the manual maximum.
	t.test("manual plus auto never exceeds the click rate", function()
		local kit, p, cfg = setup()
		enable(kit, p)
		local seq = 0
		local seconds = 10
		local step = 0.01
		local nextAuto = kit.clock
		local start = kit.clock
		while kit.clock - start < seconds do
			seq += 1
			kit.s.clicks:HandleClick(p, seq) -- spamming far faster than allowed
			if kit.clock >= nextAuto then
				kit.s.clicks:AutoClick(p)
				nextAuto += cfg.AutoClick.IntervalSeconds
			end
			kit.clock += step
		end
		local stats = kit.data:GetArea(p, "Stats")
		local accepted = stats.TotalClicks + stats.AutoClicks
		local interval = kit.s.clicks:GetEffectiveInterval()
		expect.truthy(accepted <= math.floor(seconds / interval) + 1)
		-- Manual spam takes every slot as it opens, so auto-click adds nothing on top.
		expect.equal(stats.AutoClicks, 0)
	end)

	-- Slower manual clicking and auto-click both get through, and each is counted separately.
	t.test("slow manual clicks and auto-click mix", function()
		local kit, p, cfg = setup()
		enable(kit, p)
		local seq = 0
		for tick = 1, 20 do
			expect.truthy(kit.s.clicks:AutoClick(p))
			if tick % 2 == 0 then
				kit.clock += 0.2 -- well after the auto click's slot
				seq += 1
				expect.truthy(kit.s.clicks:HandleClick(p, seq))
				kit.clock += cfg.AutoClick.IntervalSeconds - 0.2
			else
				kit.clock += cfg.AutoClick.IntervalSeconds
			end
		end
		local stats = kit.data:GetArea(p, "Stats")
		expect.equal(stats.AutoClicks, 20)
		expect.equal(stats.TotalClicks, 10)
		expect.equal(kit.s.suspicion:GetCounts(p).ClickTooFast, nil)
	end)

	-- A manual click that lands on a slot the auto-click just took is rejected, but not suspicious.
	t.test("losing a slot to auto-click is not suspicious", function()
		local kit, p = setup()
		enable(kit, p)
		expect.truthy(kit.s.clicks:AutoClick(p))
		kit.clock += 0.01
		local result, reason = kit.s.clicks:HandleClick(p, 1)
		expect.equal(result, nil)
		expect.equal(reason, "too_fast")
		expect.equal(kit.s.suspicion:GetCounts(p).ClickTooFast, nil)
		-- Ordinary manual spam is still counted.
		kit.clock += 1
		expect.truthy(kit.s.clicks:HandleClick(p, 2))
		kit.s.clicks:HandleClick(p, 3)
		expect.equal(kit.s.suspicion:GetCounts(p).ClickTooFast, 1)
	end)

	-- After MaxSessionSeconds it switches itself off; turning it on again starts a new session.
	t.test("session switches itself off", function()
		local kit, p, cfg = setup()
		enable(kit, p)
		expect.truthy(kit.s.clicks:AutoClick(p))
		expect.equal(kit.s.clicks:GetState(p).AutoClickEndsIn, cfg.AutoClick.MaxSessionSeconds)
		kit.clock += cfg.AutoClick.MaxSessionSeconds
		local result, reason = kit.s.clicks:AutoClick(p)
		expect.equal(result, nil)
		expect.equal(reason, "session_ended")
		expect.equal(kit.s.settings:Get(p).AutoClick, false)
		expect.equal(select(2, kit.s.clicks:AutoClick(p)), "off")
		expect.equal(kit.s.clicks:GetState(p).AutoClickEndsIn, nil)

		enable(kit, p)
		expect.truthy(kit.s.clicks:AutoClick(p))
		kit.clock += cfg.AutoClick.MaxSessionSeconds - 1
		expect.truthy(kit.s.clicks:AutoClick(p))
	end)

	-- Turning it off stops it at once and resets the session.
	t.test("turning it off stops clicking", function()
		local kit, p, cfg = setup()
		enable(kit, p)
		expect.truthy(kit.s.clicks:AutoClick(p))
		kit.s.settings:Set(p, "AutoClick", false)
		kit.clock += cfg.AutoClick.IntervalSeconds
		expect.equal(select(2, kit.s.clicks:AutoClick(p)), "off")
		expect.equal(kit.data:GetArea(p, "Stats").AutoClicks, 1)
	end)

	-- Players still loading (e.g. watching a pre-roll ad) aren't clicked for.
	t.test("not connected yet: no clicks", function()
		local kit, p = setup()
		enable(kit, p)
		p.Presence = "Loading"
		expect.equal(select(2, kit.s.clicks:AutoClick(p)), "not_connected")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
	end)

	t.test("disabled in config: no clicks", function()
		local kit, p = setup(function(c)
			c.AutoClick.Enabled = false
		end)
		enable(kit, p)
		expect.equal(select(2, kit.s.clicks:AutoClick(p)), "disabled")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
	end)

	-- RewardMultiplier scales the reward (fractions carry over like manual clicks).
	t.test("reward multiplier applies", function()
		local kit, p, cfg = setup(function(c)
			c.AutoClick.RewardMultiplier = 0.5
			c.Combo.MaxSteps = 0 -- no combo bonus, for an exact total
		end)
		enable(kit, p)
		for _ = 1, 10 do
			expect.truthy(kit.s.clicks:AutoClick(p))
			kit.clock += cfg.AutoClick.IntervalSeconds
		end
		expect.equal(kit.s.currency:Get(p, "Scrap"), 5)
	end)

	-- AutoTick clicks only for players who turned it on, and reports each result.
	t.test("AutoTick reports results per player", function()
		local kit, p = setup()
		local q = kit:join()
		enable(kit, p)
		local got = {}
		kit.s.clicks:AutoTick({ p, q }, function(player, result)
			table.insert(got, { player = player, result = result })
		end)
		expect.equal(#got, 1)
		expect.equal(got[1].player, p)
		expect.equal(got[1].result.Auto, true)
		expect.equal(kit.s.currency:Get(q, "Scrap"), 0)
	end)

	-- The client learns the auto-click settings from its profile.
	t.test("profile tells the client about auto-click", function()
		local kit, p = setup()
		local view = CoreRemotes.profileView(kit.s, p)
		expect.equal(view.Click.AutoClick.IntervalSeconds, ClickConfig.AutoClick.IntervalSeconds)
		expect.equal(view.Click.AutoClick.MaxSessionSeconds, ClickConfig.AutoClick.MaxSessionSeconds)
		expect.equal(view.Settings.AutoClick, false)
	end)

	-- Auto-click can never be configured faster than manual clicking.
	t.test("config refuses a fast auto-click", function()
		local c = TestKit.deepCopy(ConfigValidator.defaults())
		c.Click.AutoClick.IntervalSeconds = 0.05
		local problems = ConfigValidator.check(c)
		local found = false
		for _, problem in problems do
			if string.find(problem, "AutoClick", 1, true) then
				found = true
			end
		end
		expect.truthy(found)
		expect.equal(#ConfigValidator.check(), 0)
	end)
end
