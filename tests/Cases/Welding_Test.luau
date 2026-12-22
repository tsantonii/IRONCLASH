-- Welding stations, opening several at once, repairs and friend luck (the 2026-12-21 feature list).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local Weld = require(ReplicatedStorage.Config.Weld)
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

	------------------------------------------------------------ Stations
	t.test("levels: names, rising bonus and price, a look of their own, and never overpowered", function()
		for i, def in Weld.Levels do
			expect.truthy(type(def.Name) == "string" and def.Name ~= "", "name " .. i)
			if i > 1 then
				local before = Weld.Levels[i - 1]
				expect.truthy(def.Bonus > before.Bonus and def.Cost > (before.Cost or 0) * 1.8, "level " .. i)
				-- Each level takes longer to earn than the one before, even with the better station.
				expect.truthy(def.Cost / (1 + before.Bonus) > (before.Cost or 0) / (1 + (if i > 2 then Weld.Levels[i - 2].Bonus else 0)), "effort " .. i)
			end
		end
		expect.truthy(Weld.Levels[Weld.MaxLevel].Bonus <= 9, "at most ten times the first bench")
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