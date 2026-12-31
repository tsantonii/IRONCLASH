-- Welding stations, opening several at once, repairs and friend luck (the 2026-12-21 feature list).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Weld = require(ReplicatedStorage.Config.Weld)
	local CoreUpgrades = require(ReplicatedStorage.Config.CoreUpgrades)
	local Upgrades = require(ReplicatedStorage.Config.Upgrades)
	local ClickConfig = require(ReplicatedStorage.Config.Click)
	local MachineBatch = require(ReplicatedStorage.Config.MachineBatch)
	local FriendLuck = require(ReplicatedStorage.Config.FriendLuck)
	local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
	local PartMath = require(ReplicatedStorage.Shared.PartMath)
	local ComponentValidator = require(ReplicatedStorage.Shared.ComponentValidator)
	local LootPools = require(ReplicatedStorage.Config.LootPools)
	local FriendBonus = require(ServerScriptService.Core.FriendBonus)
	local expect = t.expect

	local function plain()
		local cfg = TestKit.deepCopy(ClickConfig)
		cfg.Crit.BaseChance = 0
		cfg.Combo.BonusPerStep = 0
		cfg.Overcharge.Threshold = 1e9
		return cfg
	end

	-- A player standing at their station who taps WELD `taps` times a second (0 = just stands there), in steps of a
	-- tenth of a second, until done() says so. Returns the seconds it took. Same server code as the game.
	local function weld(kit, p, taps, done)
		local step, seq, sent = 0, p.LastTap or 0, 0
		while not done() do
			assert(step < 36000, "an hour of welding was not enough")
			if step % 5 == 0 then
				kit.s.clicks:AutoTick({ p })
			end
			if sent < taps * (step + 1) / 10 then
				seq += 1
				sent += 1
				kit.s.clicks:HandleClick(p, seq)
			end
			kit.clock += 0.1
			step += 1
		end
		p.LastTap = seq
		return step / 10
	end
	local function atStation(opts)
		local kit = TestKit.new(opts)
		local p = kit:join()
		kit.s.station:Assign(p)
		kit.s.station:SetWelding(p, true)
		return kit, p
	end
	local function setLevel(kit, p, level)
		kit.data:Update(p, "Station", function(s)
			s.Level = level
			return s
		end)
	end

	------------------------------------------------------------ Stations
	t.test("levels: a name, a new look, and at least 1.5 times the Scrap of the level before", function()
		for i, def in Weld.Levels do
			expect.truthy(type(def.Name) == "string" and def.Name ~= "" and type(def.New) == "string", "name " .. i)
			if i > 1 then
				local before = Weld.Levels[i - 1]
				expect.truthy(1 + def.Bonus >= 1.5 * (1 + before.Bonus), "jump " .. i)
				expect.truthy(def.Cost > (before.Cost or 0) * 2, "price " .. i)
			end
		end
		expect.truthy(1 + Weld.Levels[2].Bonus >= 2, "the first upgrade doubles it")
	end)

	t.test("a weld really pays the level's multiple, whatever else multiplies it", function()
		for _, upgraded in { false, true } do
			local base
			for level, def in Weld.Levels do
				local kit, p = atStation({ requireStation = true, clickConfig = plain() })
				if upgraded then
					kit.data:Update(p, "Upgrades", function(u)
						u.ClickPower, u.ClickMultiplier = CoreUpgrades.ClickPower.MaxLevel, CoreUpgrades.ClickMultiplier.MaxLevel
						return u
					end)
					kit.s.boosts:AddTimed(p, "ShopScrap", "ClickScrap", 1, 60, "Test")
				end
				setLevel(kit, p, level)
				local paid = kit.s.modifiers:GetClick(p)
				base = base or paid.Multiplier
				expect.near(paid.Multiplier, base * (1 + def.Bonus), 1e-6)
				local result = kit.s.clicks:HandleClick(p, 1)
				expect.near(result.Scrap, paid.BaseScrap * paid.Multiplier, 1)
				expect.equal(kit.s.currency:Get(p, "Scrap"), result.Scrap)
			end
		end
	end)

	t.test("the best weld possible stays far below the cap on one click", function()
		local kit, p = atStation({ requireStation = true })
		kit.data:Update(p, "Upgrades", function(u)
			for _, id in { "ClickPower", "ClickMultiplier", "CritPower" } do
				u[id] = CoreUpgrades[id].MaxLevel
			end
			return u
		end)
		setLevel(kit, p, Weld.MaxLevel)
		kit.s.boosts:AddTimed(p, "ShopScrap", "ClickScrap", 1, 60, "Test")
		local click = kit.s.modifiers:GetClick(p)
		local best = click.BaseScrap * click.Multiplier * click.CritMultiplier
			* (1 + ClickConfig.Combo.MaxSteps * ClickConfig.Combo.BonusPerStep) * ClickConfig.Overcharge.Multiplier
		-- Left for the 2x pass, the Combo and Overcharge upgrades and event weekends.
		expect.truthy(best * 20 < ClickConfig.MaxScrapPerClick, "best weld: " .. best)
	end)

	t.test("a new player opens the first machine after about half a minute, and buys station level 2 soon after", function()
		local machine = LootPools.ScrapHeap.Cost.Amount
		for taps, limits in { [3] = { 35, 55 }, [4] = { 28, 45 }, [5] = { 20, 35 } } do
			local kit, p = atStation({ requireStation = true, seed = taps })
			local function has(amount)
				return function()
					return kit.s.currency:Get(p, "Scrap") >= amount
				end
			end
			local first = weld(kit, p, taps, has(machine))
			assert(first >= limits[1] and first <= limits[2], `{taps} taps a second: first machine after {first} s`)
			kit.s.currency:Spend(p, "Scrap", machine, "Test")
			local second = weld(kit, p, taps, has(Weld.Levels[2].Cost))
			assert(second <= 65, `{taps} taps a second: level 2 after {second} s more`)
		end
	end)

	t.test("prices: early levels pay for themselves within minutes, the last ones are long goals", function()
		-- What five taps a second make on the first bench without upgrades, measured over five minutes.
		local kit, p = atStation({ requireStation = true })
		local until_ = kit.clock + 300
		weld(kit, p, 5, function()
			return kit.clock >= until_
		end)
		local bare = kit.s.currency:Get(p, "Scrap") / 300
		for level = 2, 4 do
			local def, before = Weld.Levels[level], Weld.Levels[level - 1]
			local payback = def.Cost / (bare * (def.Bonus - before.Bonus))
			assert(payback >= 15 and payback <= 600, `level {level} pays for itself in {payback} s without any other upgrade`)
		end
		-- Then a player who always buys what pays for itself soonest: Click Power or the next station level.
		local level, power, total, last = 1, 0, 0, 0
		while level < Weld.MaxLevel do
			local income = bare * (1 + power) * (1 + Weld.Levels[level].Bonus)
			local stationCost = Weld.Levels[level + 1].Cost
			local stationPayback = stationCost / (bare * (1 + power) * (Weld.Levels[level + 1].Bonus - Weld.Levels[level].Bonus))
			local powerCost = Upgrades.cost("ClickPower", power)
			if powerCost and powerCost / (income / (1 + power)) < stationPayback then
				total += powerCost / income
				power += 1
			else
				level += 1
				local wait = stationCost / income
				total += wait
				assert(wait > last, `level {level} takes longer to earn than the one before`)
				assert(stationPayback >= 3 and stationPayback <= 4 * 3600, `level {level} pays for itself in {stationPayback} s`)
				last = wait
			end
		end
		assert(last >= 30 * 60, "the last level is a real goal: " .. last)
		assert(total >= 2 * 3600 and total <= 12 * 3600, "hours of welding to the top: " .. total / 3600)
	end)

	t.test("bad saved levels are read safely", function()
		for _, bad in { "x", 0 / 0, -4, {}, false } do
			expect.equal(Weld.level({ Level = bad }), 1)
		end
		expect.equal(Weld.level(nil), 1)
		expect.equal(Weld.level({ Level = 999 }), Weld.MaxLevel)
		expect.equal(Weld.level({ Level = 2, UpgradeEndsAt = 100 }), 3) -- saved while upgrades still took time
		expect.equal(Weld.level({ Level = Weld.MaxLevel, UpgradeEndsAt = 100 }), Weld.MaxLevel)
	end)

	t.test("ten players get ten different stations; an eleventh gets none until one leaves", function()
		local kit = TestKit.new()
		local seen, players = {}, {}
		for i = 1, Weld.Stations do
			players[i] = TestKit.makePlayer()
			local slot = kit.s.station:Assign(players[i])
			expect.equal(slot, i)
			expect.equal(seen[slot], nil)
			seen[slot] = true
			expect.equal(kit.s.station:Assign(players[i]), slot)
		end
		local late = TestKit.makePlayer()
		expect.equal(kit.s.station:Assign(late), nil)
		kit.s.station:Release(players[4])
		expect.equal(kit.s.station:Assign(late), 4)
	end)

	t.test("welding pays only at your own station", function()
		local kit = TestKit.new({ requireStation = true, clickConfig = plain() })
		local p = kit:join()
		kit.s.station:SetWelding(p, true) -- no station yet: ignored
		local result, err = kit.s.clicks:HandleClick(p, 1)
		expect.equal(result, nil)
		expect.equal(err, "not_welding")
		kit.s.station:Assign(p)
		kit.s.station:SetWelding(p, true)
		expect.equal(kit.s.clicks:HandleClick(p, 2).Scrap, ClickConfig.BaseScrap)
		kit.s.station:SetWelding(p, false)
		kit.clock += 10
		result, err = kit.s.clicks:HandleClick(p, 3)
		expect.equal(err, "not_welding")
		expect.equal(kit.s.currency:Get(p, "Scrap"), ClickConfig.BaseScrap)
	end)

	t.test("standing there welds slowly by itself, once per IdleSeconds", function()
		local kit = TestKit.new({ requireStation = true, clickConfig = plain() })
		local p = kit:join()
		kit.s.station:Assign(p)
		expect.equal(kit.s.clicks:AutoClick(p), nil)
		kit.s.station:SetWelding(p, true)
		expect.truthy(kit.s.clicks:AutoClick(p), "first weld")
		kit.clock += Weld.IdleSeconds * 0.5
		local again, why = kit.s.clicks:AutoClick(p)
		expect.equal(again, nil)
		expect.equal(why, "idle_wait")
		kit.clock += Weld.IdleSeconds
		expect.truthy(kit.s.clicks:AutoClick(p), "second weld")
	end)

	t.test("an upgrade is paid and done at once", function()
		local kit = TestKit.new()
		local p = kit:join()
		local st = kit.s.station
		local ok, err = st:Upgrade(p, 1)
		expect.equal(ok, false)
		expect.equal(err, "insufficient")
		kit:give(p, "Scrap", Weld.Levels[2].Cost + 7)
		expect.truthy(st:Upgrade(p, 1))
		expect.equal(kit.s.currency:Get(p, "Scrap"), 7)
		expect.equal(st:GetLevel(p), 2)
		expect.equal(st:GetBonus(p), Weld.Levels[2].Bonus)
		kit:give(p, "Scrap", 1e6)
		ok, err = st:Upgrade(p, 1) -- a double click: still looking at the old level
		expect.equal(err, "stale")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 7 + 1e6)
		expect.truthy(st:Upgrade(p, 2))
		expect.equal(st:GetLevel(p), 3)
	end)

	t.test("an upgrade that was still building when timers went away is finished for free", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Station", function(s)
			s.Level, s.UpgradeEndsAt = 4, kit.time + 9999
			return s
		end)
		expect.equal(kit.s.station:GetLevel(p), 5)
		expect.truthy(kit.s.station:Settle(p))
		expect.equal(kit.data:GetArea(p, "Station").Level, 5)
		expect.equal(kit.data:GetArea(p, "Station").UpgradeEndsAt, nil)
		expect.falsy(kit.s.station:Settle(p))
	end)

	local looks = ServerScriptService:FindFirstChild("Services") and ServerScriptService.Services:FindFirstChild("StationLooks")
	local builder = game:GetService("ServerStorage"):FindFirstChild("WorldBuilder")
	if looks and builder then
		t.test("every level looks different, better equipped, and stays inside its place", function()
			local StationLooks = require(looks) :: any
			expect.equal(#StationLooks.Paint, Weld.MaxLevel)
			local library = Instance.new("Folder")
			;(require(builder) :: any).BuildWeldLibrary(library)
			local count = 0
			for level = 1, Weld.MaxLevel do
				local station = library["WeldStation_" .. Weld.tier(level)]:Clone() :: Model
				StationLooks.Apply(station, level)
				local n = #station:GetDescendants()
				if level ~= 11 then -- the reactor takes the crest's place
					expect.truthy(n >= count, "level " .. level .. " has at least as much as before")
				end
				count = n
				local frame, size = station:GetBoundingBox()
				expect.truthy(size.X < 9.8 and size.Z < 9.8 and frame.Position.Y + size.Y / 2 < 9.8, "size of level " .. level .. ": " .. tostring(size))
				for _, d in station:GetDescendants() do
					if d:IsA("BasePart") then
						expect.truthy(d.Anchored, d.Name .. " is anchored")
					end
				end
			end
			library:Destroy()
		end)
	end

	t.test("the top level can't be passed", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Station", function(s)
			s.Level = Weld.MaxLevel
			return s
		end)
		kit:give(p, "Scrap", 1e6)
		local ok, err = kit.s.station:Upgrade(p, Weld.MaxLevel)
		expect.equal(ok, false)
		expect.equal(err, "max_level")
	end)

	local stationsModule = ServerScriptService:FindFirstChild("Services") and ServerScriptService.Services:FindFirstChild("WeldStations")
	if stationsModule then
		local WeldStations = require(stationsModule) :: any
		t.test("the stand zone is the space in front of the bench", function()
			local z = Weld.StandZone
			expect.truthy(WeldStations.InZone(Vector3.new(0, 3, (z.MinZ + z.MaxZ) / 2)))
			expect.falsy(WeldStations.InZone(Vector3.new(z.HalfX + 0.1, 3, -1)))
			expect.falsy(WeldStations.InZone(Vector3.new(0, 3, z.MaxZ + 0.5)))
			expect.falsy(WeldStations.InZone(Vector3.new(0, 3, z.MinZ - 0.5)))
			expect.falsy(WeldStations.InZone(Vector3.new(0, 30, -1)))
		end)
	end

	------------------------------------------------------------ Opening several
	local poolId, pool
	for id, p in LootPools do
		if type(p) == "table" and p.Enabled and p.Cost and p.Cost.Currency == "Scrap" and (pool == nil or p.Cost.Amount < pool.Cost.Amount) then
			poolId, pool = id, p
		end
	end
	t.test("opening five charges five times and grants five", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit:give(p, "Scrap", pool.Cost.Amount * 6)
		local results, err = kit.s.machines:OpenMany(p, poolId, 5)
		expect.equal(#results, 5)
		expect.equal(err, nil)
		expect.equal(kit.s.currency:Get(p, "Scrap"), pool.Cost.Amount)
	end)
	t.test("it stops when the money runs out, and never opens more than the limit", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit:give(p, "Scrap", pool.Cost.Amount * 3)
		local results, err = kit.s.machines:OpenMany(p, poolId, 5)
		expect.equal(#results, 3)
		expect.equal(err, "insufficient")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		kit:give(p, "Scrap", pool.Cost.Amount * (MachineBatch.Max + 20))
		results = kit.s.machines:OpenMany(p, poolId, 1e9)
		expect.truthy(#results <= MachineBatch.Max, "limit")
	end)

	------------------------------------------------------------ Repairs
	t.test("repairs cost Scrap, raise condition and stats, and stop at the limit", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p, "Shell_Mk1", "Rare")
		local ok, err = kit.s.inventory:RepairComponent(p, c.Uid)
		if PartMath.repairCost(c.Rarity, c.Condition) then
			expect.equal(ok, false)
			expect.equal(err, "insufficient")
		end
		kit:give(p, "Scrap", 1e7)
		local last = kit.s.inventory:GetComponent(p, c.Uid)
		for _ = 1, 40 do
			local cost = PartMath.repairCost(last.Rarity, last.Condition)
			local before = kit.s.currency:Get(p, "Scrap")
			local done, value = kit.s.inventory:RepairComponent(p, c.Uid)
			if cost == nil then
				expect.equal(done, false)
				expect.equal(value, "max_condition")
				break
			end
			assert(done, value)
			expect.equal(kit.s.currency:Get(p, "Scrap"), before - cost)
			expect.truthy(value.Condition > last.Condition and value.Condition <= math.max(PartEconomy.Repair.MaxCondition, last.Condition), "condition")
			for stat, n in value.Stats do
				expect.truthy(n >= last.Stats[stat], stat .. " never drops")
			end
			local valid, reason = ComponentValidator.validate(value)
			assert(valid, reason)
			-- Never a way to make money.
			expect.truthy(PartMath.salvageValue(value) - PartMath.salvageValue(last) < cost, "salvage gain below the price")
			last = value
		end
		expect.equal(select(2, kit.s.inventory:RepairComponent(p, "nope")), "not_owned")
	end)

	------------------------------------------------------------ Friends
	t.test("friends here raise luck for both, up to the cap, and leaving takes it away", function()
		local shown = {}
		local bonus = FriendBonus.new({
			areFriends = function(a, b)
				if a.Broken or b.Broken then
					error("Roblox did not answer")
				end
				return not (a.Stranger or b.Stranger)
			end,
			changed = function(p, n)
				shown[p] = n
			end,
		})
		local a, stranger, broken = {}, { Stranger = true }, { Broken = true }
		bonus:Add(a)
		bonus:Add(stranger)
		bonus:Add(broken)
		expect.equal(bonus:Luck(a), 0)
		local friends = {}
		for i = 1, FriendLuck.MaxFriends + 2 do
			friends[i] = {}
			bonus:Add(friends[i])
			expect.equal(bonus:Count(a), i)
			expect.equal(shown[a], i)
		end
		expect.near(bonus:Luck(a), FriendLuck.MaxFriends * FriendLuck.PerFriend, 1e-9)
		expect.truthy(bonus:Luck(a) <= 0.5, "never overpowered")
		for _, f in friends do
			bonus:Remove(f)
		end
		expect.equal(bonus:Count(a), 0)
		expect.equal(shown[a], 0)
	end)
end