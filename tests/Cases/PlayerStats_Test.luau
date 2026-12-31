-- Public player stats, their boards, and controllers (2026-12-21).
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local ProgressionTestKit = require(UnitTest.ProgressionTestKit)
	local TestKit = require(UnitTest.TestKit)
	local CombatTestKit = require(UnitTest.CombatTestKit)
	local Controllers = require(ReplicatedStorage.Config.Controllers)
	local Rarities = require(ReplicatedStorage.Config.Rarities) :: any
	local PlayerStats = require(ReplicatedStorage.Config.PlayerStats)
	local PlayerStatsService = require(ServerScriptService.Progression.PlayerStatsService)
	local RobotAssembler = require(ServerScriptService.Combat.RobotAssembler)
	local Schema = require(ServerScriptService.Core.PlayerDataService.Schema)
	local expect = t.expect

	-- A stats service on the economy kit with a fake store and Roblox's name lookup.
	local function service(kit, down: boolean?)
		local saved, reads = {}, { n = 0 }
		local names = { offline_ace = 77, never_played = 78 }
		local s = PlayerStatsService.new({
			core = kit.core, config = PlayerStats,
			fighter = function(p)
				return (kit.combat:Fighter(p))
			end,
			getPlayer = function(id)
				return kit.players[id]
			end,
			players = function()
				local list = {}
				for _, p in kit.players do
					table.insert(list, p)
				end
				return list
			end,
			userIdOf = function(name)
				return names[name] or error("User not found")
			end,
			store = if down then nil else {
				Get = function(id)
					reads.n += 1
					return saved[id]
				end,
				Set = function(id, card)
					assert(Schema.isStorable(card))
					saved[id] = TestKit.deepCopy(card)
				end,
			},
			submitSlow = function(p)
				kit.eco.Boards:SubmitAllTime(p, true)
			end,
		})
		return s, saved, reads
	end

	t.test("a card shows fights, win rates' numbers, net worth and the robot", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "Credits", 1000); kit:give(p, "Scrap", 500); kit:give(p, "Cores", 2)
		kit:set(p, "Robots", function(r)
			r.Pvp = { Rating = 1350, Peak = 1400, Games = 12, Wins = 8, Losses = 4, Draws = 1 }
		end)
		kit.eco:BattleFinished(p, { BattleId = "1", Mode = "Pve", Won = false, Draw = false, Level = 3 })
		kit.eco:BattleFinished(p, { BattleId = "2", Mode = "Pve", Won = false, Draw = true, Level = 3 })
		local card = assert(service(kit):View(p))
		expect.equal(card.Pvp.Wins, 8); expect.equal(card.Pvp.Losses, 4)
		expect.equal(card.Pve.Losses, 1) -- a draw is no loss
		expect.equal(card.NetWorth, 1000 + 2 * PlayerStats.Worth.Cores) -- Scrap counts for nothing
		expect.equal(card.Rating, nil); expect.equal(card.Division, nil)
		expect.equal(card.Power, 100)
		local component = kit.base:grant(p, "Shell_Mk1", "Rare")
		expect.truthy(service(kit):View(p).NetWorth > card.NetWorth)
		expect.equal(service(kit):View(p).BestPart.DefinitionId, component.DefinitionId)
		expect.truthy(Schema.isStorable(service(kit):View(p)))
		expect.equal(service(kit):View(p).Settings, nil)
	end)

	t.test("anyone can be looked up: in the server, offline, or not at all", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		p.Name, p.DisplayName = "RobotFan", "Fan"
		local s, saved, reads = service(kit)
		expect.equal(s:Find("robotfan").UserId, p.UserId)
		expect.equal(s:Find("ROBOT").UserId, p.UserId) -- the start is enough in this server
		expect.equal(select(2, s:Find("x")), "bad_name")
		expect.equal(select(2, s:Find("drop table; --")), "bad_name")
		expect.equal(select(2, s:Find("nobody_here")), "no_player")
		expect.equal(select(2, s:Find("never_played")), "no_stats")
		s:Save(p)
		saved[77] = TestKit.deepCopy(saved[p.UserId]); saved[77].Name = "offline_ace"
		local card = assert(s:Find("@offline_ace"))
		expect.equal(card.Online, false)
		local before = reads.n
		s:Get(77)
		expect.equal(reads.n, before) -- remembered for a while
		kit.base.time += PlayerStats.CacheSeconds
		s:Get(77)
		expect.equal(reads.n, before + 1)
		-- After leaving, the saved card answers.
		local id = p.UserId
		s:Save(p); kit:leave(p)
		expect.equal(assert(s:Get(id)).Online, false)
		expect.equal(select(2, service(kit, true):Get(id)), "unavailable")
	end)

	t.test("play time, best power and net worth reach their boards once a minute", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		kit:give(p, "Credits", 700)
		kit:tick(2); kit.eco.Boards:Flush()
		local config = kit.configs.Leaderboards.Boards
		expect.falsy(kit.boards[config.NetWorth.Store])
		kit.eco.Stats:Minute(p); kit.eco.Stats:Minute(p)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[config.NetWorth.Store][p.UserId], 700)
		expect.equal(kit.boards[config.PlayTime.Store][p.UserId], 2)
		expect.equal(kit.boards[config.Power.Store][p.UserId], 100)
		-- A board nobody has read yet is read next when somebody opens it.
		expect.equal(kit.eco.Boards:Get("PlayTime").UpdatedAt, nil)
		kit.eco.Boards:RefreshNext()
		expect.equal(kit.eco.Boards:Get("PlayTime").Entries[1].Value, 2)
	end)

	t.test("a mountain of Scrap or Scrap Heap parts adds nothing to net worth, and a saved record never drops", function()
		local kit = ProgressionTestKit.new()
		local p = kit:join()
		local store = kit.configs.Leaderboards.Boards.NetWorth.Store
		-- A record from when Scrap still counted, in the shared store and in the player's own save.
		kit.boards[store] = { [p.UserId] = 90000 }
		kit:set(p, "Progression", function(x)
			x.Boards = { NetWorth = 90000 }
		end)
		kit:give(p, "Scrap", 1e12)
		kit:give(p, "Credits", 700)
		local opened = assert(kit.s.machines:OpenMachine(p, "ScrapHeap"))
		expect.equal(service(kit):View(p).NetWorth, 700 + opened.DiscoveryReward)
		kit.eco.Stats:Minute(p)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[store][p.UserId], 90000)
		kit:give(p, "Credits", 100000) -- and can still be beaten
		kit.eco.Stats:Minute(p)
		kit.eco.Boards:Flush()
		expect.equal(kit.boards[store][p.UserId], 100700 + opened.DiscoveryReward)
	end)

	t.test("hit sparks never repeat a style and grow with the punch", function()
		local HitSparks = require(ReplicatedStorage.Shared.Combat.HitSparks)
		local rng = Random.new(3)
		local last, seen, sizes = nil, {}, { 0, 0 }
		for i = 1, 400 do
			local look = HitSparks.roll(rng, last, i % 2)
			expect.truthy(look.Style ~= last)
			expect.truthy(HitSparks.Styles[look.Style])
			last = look.Style
			seen[look.Style] = true
			sizes[i % 2 + 1] += look.Size * look.Amount
		end
		local styles = 0
		for _ in seen do
			styles += 1
		end
		expect.equal(styles, #HitSparks.Styles)
		expect.truthy(sizes[2] > sizes[1] * 2)
	end)

	t.test("special looks' auras come before the parts line's, and every aura builds", function()
		local PartAura = require(ReplicatedStorage.Shared.PartAura)
		local list = PartAura.effects({ DefinitionId = "Shell_Winter", Variant = "Gilded", Mutation = "Molten" })
		expect.equal(table.concat(list, ","), "Molten,Gilded,Winter")
		expect.equal(#PartAura.effects({ DefinitionId = "Shell_Mk1", Variant = "Standard", Mutation = "None" }), 0)
		expect.equal(#PartAura.effects(nil), 0)
		for id, effect in PartAura.Effects do
			local part = Instance.new("Part")
			PartAura.attach({ Torso = part }, { Shell = { DefinitionId = "Shell_Mk1", Variant = id } }, 1, 1)
			local n, rate = 0, 0
			for _, d in part:GetChildren() do
				if d:IsA("ParticleEmitter") then
					n += 1
					rate += d.Rate
				end
			end
			expect.equal(n, #effect.Emit)
			expect.truthy(rate <= 45.01)
			part:Destroy()
		end
	end)

	---------------------------------------------------------------- Controllers

	t.test("controllers start at 15% and rise gently with rarity and price", function()
		local last: any = nil
		for i, id in Controllers.Order do
			local c = Controllers.List[id]
			expect.truthy(Rarities.Tiers[c.Rarity])
			if last then
				expect.truthy(c.Buff > last.Buff and c.Price > last.Price and c.Weight < last.Weight)
				expect.truthy(Rarities.Tiers[c.Rarity].Order > Rarities.Tiers[last.Rarity].Order)
			else
				expect.equal(c.Buff, 0.15)
			end
			last = c
			expect.truthy(i <= 8)
		end
		expect.truthy(last.Buff <= 0.25)
		local n = 0
		for _ in Controllers.List do
			n += 1
		end
		expect.equal(n, #Controllers.Order)
	end)

	t.test("every restock sells three different ones; buying, owning and equipping", function()
		local kit = TestKit.new({ seed = 5 })
		local p = kit:join()
		local stock = kit.s.shop:GetStock()
		expect.equal(#stock.Controllers, 3)
		expect.truthy(stock.Controllers[1].Id ~= stock.Controllers[2].Id and stock.Controllers[2].Id ~= stock.Controllers[3].Id)
		local c = kit.s.controllers
		expect.equal(select(2, c:Buy(p, stock.Window, 1)), "insufficient")
		kit:give(p, "Credits", 1000000)
		expect.equal(select(2, c:Buy(p, stock.Window - 1, 1)), "restocked")
		expect.equal(select(2, c:Buy(p, stock.Window, 9)), "bad_offer")
		local first, second = stock.Controllers[1].Id, stock.Controllers[2].Id
		expect.truthy(c:Buy(p, stock.Window, 1))
		expect.equal(kit.s.currency:Get(p, "Credits"), 1000000 - Controllers.List[first].Price)
		expect.equal(select(2, c:Buy(p, stock.Window, 1)), "owned")
		expect.equal(kit.data:GetArea(p, "Controllers").Equipped, first)
		expect.truthy(c:Buy(p, stock.Window, 2))
		expect.equal(kit.data:GetArea(p, "Controllers").Equipped, first) -- buying another doesn't swap it
		expect.truthy(c:Equip(p, second))
		expect.equal(select(2, c:Equip(p, "Nope")), "not_owned")
		expect.equal(select(2, c:Equip(p, stock.Controllers[3].Id)), "not_owned")
		expect.truthy(c:Equip(p, nil))
		expect.equal(kit.data:GetArea(p, "Controllers").Equipped, nil)
	end)

	t.test("the buff reaches every fight stat but weight, and only when owned", function()
		local kit = CombatTestKit.new()
		local p = kit:player({ rarity = "Rare" })
		local plain = assert(kit.robots:GetFighter(p))
		kit.data[p.UserId].Controllers = { Owned = {}, Equipped = "StarlightConsole" }
		expect.equal(kit.robots:GetFighter(p).PowerRating, plain.PowerRating)
		kit.data[p.UserId].Controllers.Owned.ScrapPad = true
		kit.data[p.UserId].Controllers.Equipped = "ScrapPad"
		local buffed = assert(kit.robots:GetFighter(p))
		expect.near(buffed.Stats.Raw.Power, plain.Stats.Raw.Power * 1.15, 1e-6)
		expect.near(buffed.Stats.Weight, plain.Stats.Weight, 1e-6)
		local worst = 0
		for _, rarity in { "Common", "Legendary", "Celestial" } do
			local parts = CombatTestKit.parts(rarity, 0.5, if rarity == "Common" then "Mk1" else "Apex")
			local base = RobotAssembler.PowerRating(assert(RobotAssembler.Build(parts)))
			for _, buff in { 0.15, 0.25 } do
				local ratio = RobotAssembler.PowerRating(assert(RobotAssembler.Build(parts, buff))) / base
				print(string.format("[controllers] %s +%d%%: power x%.3f", rarity, buff * 100, ratio))
				worst = math.max(worst, ratio)
			end
		end
		expect.truthy(worst < 1.45)
	end)
end
