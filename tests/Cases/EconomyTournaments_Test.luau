-- Person 4: tournaments from registration to prizes, with combat faked.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local TournamentCombat = require(ServerScriptService.Progression.TournamentCombat)
	local Tournaments = require(ReplicatedStorage.Config.Tournaments)
	local expect = t.expect

	-- A kit with registration open for one type.
	local function setup(typeId, changes)
		local all = { Rotation = { typeId or "Standard" } }
		for k, v in changes or {} do
			all[k] = v
		end
		local kit = ProgressionTestKit.new({ configs = { Tournaments = ProgressionTestKit.with(Tournaments, all) } })
		kit.base.time = math.floor(kit.base.time / 300) * 300 + 299
		kit:tick(1)
		return kit
	end
	local function enter(kit, count, credits)
		local players = {}
		for i = 1, count do
			players[i] = kit:join()
			if credits then
				kit:give(players[i], "Credits", credits)
			end
			local ok, err = kit.eco.Tournaments:Join(players[i])
			assert(ok, err)
		end
		return players
	end
	local function draw(kit)
		kit:tick(121) -- registration closes, and the first battles start
	end
	-- Plays every battle, always won by side A, until nothing is running. Returns the champion.
	local function playOut(kit)
		local done, champion = 0, nil
		for _ = 1, 200 do
			while done < #kit.combat.battles do
				done += 1
				champion = kit.combat.battles[done].A
				kit.combat:finish(done, "A")
			end
			kit:tick(1)
			if #kit.eco.Tournaments:GetView().Running == 0 then
				return champion
			end
		end
		error("the tournament never finished")
	end

	-- Registration

	t.test("a registration opens every five minutes and closes after two", function()
		local kit = setup()
		local first = kit.eco.Tournaments:GetView().Registration
		expect.truthy(first)
		expect.equal(first.ClosesAt, kit.base.time + 120)
		kit:tick(121)
		expect.equal(kit.eco.Tournaments:GetView().Registration, nil)
		kit:tick(179)
		expect.truthy(kit.eco.Tournaments:GetView().Registration.Id ~= first.Id)
	end)

	t.test("a player can't enter twice", function()
		local kit = setup()
		local p = enter(kit, 1)[1]
		local _, err = kit.eco.Tournaments:Join(p)
		expect.equal(err, "already_entered")
	end)

	t.test("a player in a running bracket can't enter the next one", function()
		local kit = setup()
		local players = enter(kit, 2)
		draw(kit)
		kit:tick(179)
		local _, err = kit.eco.Tournaments:Join(players[1])
		expect.equal(err, "already_entered")
	end)

	t.test("a full tournament refuses the next player", function()
		local kit = setup(nil, { MaxEntrants = 2 })
		enter(kit, 2)
		local _, err = kit.eco.Tournaments:Join(kit:join())
		expect.equal(err, "full")
	end)

	t.test("entry needs a complete robot that fits the rules", function()
		local kit = setup("Heavyweight")
		local p = kit:join()
		kit:give(p, "Credits", 100)
		kit.combat.fighters[p] = false
		expect.equal(select(2, kit.eco.Tournaments:Join(p)), "no_robot")
		kit.combat.fighters[p] = { Style = "Balanced", PowerRating = 1, Visual = {} }
		expect.equal(select(2, kit.eco.Tournaments:Join(p)), "rule_style")
		kit.combat.fighters[p] = { Style = "Heavyweight", PowerRating = 1, Visual = {} }
		expect.truthy(kit.eco.Tournaments:Join(p))
	end)

	t.test("power, mutation and rarity rules are checked", function()
		local function try(typeId, fighter)
			local kit = setup(typeId)
			local p = kit:join()
			kit:give(p, "Credits", 100)
			kit.combat.fighters[p] = fighter
			return select(2, kit.eco.Tournaments:Join(p))
		end
		local epic, common = { Rarity = "Epic", Mutation = "None" }, { Rarity = "Common", Mutation = "Glitched" }
		expect.equal(try("Restricted", { PowerRating = 701, Visual = {} }), "rule_power")
		expect.equal(try("Restricted", { PowerRating = 700, Visual = {} }), nil)
		expect.equal(try("Mutation", { PowerRating = 1, Visual = { common, epic } }), "rule_mutations")
		expect.equal(try("Mutation", { PowerRating = 1, Visual = { common, common } }), nil)
		expect.equal(try("RareParts", { PowerRating = 1, Visual = { epic, epic, common } }), "rule_rarity")
		expect.equal(try("RareParts", { PowerRating = 1, Visual = { epic, epic, epic } }), nil)
	end)

	t.test("the seasonal slot is a Standard cup outside seasons", function()
		expect.equal(setup("Seasonal").eco.Tournaments:GetView().Registration.TournamentType, "Standard")
	end)

	t.test("too few entrants cancels without charging", function()
		local kit = setup("Heavyweight", { Types = { Heavyweight = { DisplayName = "x", Fee = 20, Rules = {} }, Standard = Tournaments.Types.Standard } })
		local p = enter(kit, 1, 50)[1]
		draw(kit)
		expect.equal(kit:balance(p, "Credits"), 50)
		expect.equal(#kit.eco.Tournaments:GetView().Running, 0)
	end)

	t.test("someone who can no longer pay is dropped at the draw", function()
		local kit = setup("Heavyweight", { Types = { Heavyweight = { DisplayName = "x", Fee = 20, Rules = {} }, Standard = Tournaments.Types.Standard } })
		local players = enter(kit, 3, 50)
		kit.s.currency:Spend(players[1], "Credits", 40, "Test")
		draw(kit)
		expect.equal(#kit:notices(players[1], "TournamentDropped"), 1)
		expect.equal(kit:balance(players[1], "Credits"), 10)
		expect.equal(kit.eco.Tournaments:GetView().Running[1].Entrants, 2)
	end)

	t.test("a fee that fails at the last moment cancels and refunds instead of hanging", function()
		local kit = setup("Heavyweight", { Types = { Heavyweight = { DisplayName = "x", Fee = 20, Rules = {} }, Standard = Tournaments.Types.Standard } })
		local players = enter(kit, 2, 20)
		local real = kit.core.spend
		kit.core.spend = function(p, ...)
			return p ~= players[1] and real(p, ...)
		end
		draw(kit)
		expect.equal(kit:balance(players[2], "Credits"), 20)
		expect.equal(#kit.eco.Tournaments:GetView().Running, 0)
	end)

	-- Brackets

	t.test("brackets of every size from 2 to 16 finish with one champion", function()
		for count = 2, 16 do
			local kit = setup()
			local players = enter(kit, count)
			draw(kit)
			local champion = playOut(kit)
			expect.equal(#kit.combat.battles, count - 1)
			local places = { 0, 0, 0 }
			for _, p in players do
				local prizes = kit:notices(p, "TournamentPrize")
				expect.equal(#prizes, 1)
				if prizes[1].Place then
					places[prizes[1].Place] += 1
				end
				expect.equal(prizes[1].Place == 1, p == champion)
			end
			expect.equal(places[1], 1)
			expect.equal(places[2], 1)
		end
	end)

	t.test("prizes never pay out more than fees and sponsor money", function()
		for count = 2, 16 do
			local kit = setup("Heavyweight", { Types = { Heavyweight = { DisplayName = "x", Fee = 20, Rules = {} }, Standard = Tournaments.Types.Standard } })
			local players = enter(kit, count, 20)
			draw(kit)
			playOut(kit)
			local total = 0
			for _, p in players do
				total += kit:notices(p, "TournamentPrize")[1].Rewards.Credits
			end
			expect.truthy(total <= math.floor(20 * count * 0.9) + 15 * count)
		end
	end)

	t.test("championships, Cores and points need enough entrants", function()
		local small, big = setup(), setup()
		enter(small, 3)
		enter(big, 4)
		draw(small)
		draw(big)
		local a, b = playOut(small), playOut(big)
		expect.equal(small.eco.Tournaments:GetPlayer(a).Wins, 0)
		expect.equal(small:balance(a, "Cores"), 0)
		expect.equal(big.eco.Tournaments:GetPlayer(b).Wins, 1)
		expect.truthy(big:balance(b, "Cores") >= 1)
		expect.equal(big.eco.Boards:PlayerWeek(b).Points, 30)
	end)

	t.test("sponsor money stops after the daily limit", function()
		local kit = setup(nil, { MaxSponsoredPerDay = 0 })
		enter(kit, 4)
		draw(kit)
		expect.equal(kit:notices(playOut(kit), "TournamentPrize")[1].Rewards.Credits, 0)
	end)

	t.test("tournament battles never pay as normal battles", function()
		local kit = setup()
		enter(kit, 2)
		draw(kit)
		local champion = playOut(kit)
		expect.equal(#kit:notices(champion, "BattleReward"), 0)
	end)

	t.test("reports about unknown battles change nothing", function()
		local kit = setup()
		local players = enter(kit, 2)
		draw(kit)
		expect.truthy(kit.eco.Tournaments:OnOutcome(players[1], { Mode = "Tournament", BattleId = "fake", Won = true }))
		expect.truthy(kit.eco.Tournaments:OnOutcome(kit:join(), { Mode = "Tournament", BattleId = "battle1", Won = true }))
		expect.equal(#kit.eco.Tournaments:GetView().Running, 1)
	end)

	-- Trouble

	t.test("someone who isn't ready in time loses the match", function()
		local kit = setup()
		local players = enter(kit, 2)
		kit.combat.busy[players[1]] = true
		draw(kit)
		expect.equal(#kit.combat.battles, 0)
		kit:tick(60)
		expect.equal(kit:notices(players[2], "TournamentPrize")[1].Place, 1)
	end)

	t.test("when nobody is ready the tournament still ends", function()
		local kit = setup()
		local players = enter(kit, 4)
		for _, p in players do
			kit.combat.busy[p] = true
		end
		draw(kit)
		kit:tick(70)
		expect.equal(#kit.eco.Tournaments:GetView().Running, 0)
		expect.equal(kit.eco.Tournaments:GetView().History[1].Champion, nil)
	end)

	t.test("a player who leaves between matches gives the other a walkover", function()
		local kit = setup()
		enter(kit, 4)
		draw(kit)
		kit.combat:finish(1, "A")
		kit.combat:finish(2, "A")
		local gone, stays = kit.combat.battles[1].A, kit.combat.battles[2].A
		kit:leave(gone)
		kit:tick(8)
		expect.equal(#kit.combat.battles, 2)
		expect.equal(kit:notices(stays, "TournamentPrize")[1].Place, 1)
	end)

	t.test("leaving before the draw is free and removes the entry", function()
		local kit = setup()
		local p = enter(kit, 1)[1]
		kit:leave(p)
		expect.equal(#kit.eco.Tournaments:GetView().Registration.Entrants, 0)
	end)

	t.test("a draw is replayed, and a coin decides after too many", function()
		local kit = setup()
		enter(kit, 2)
		draw(kit)
		for i = 1, 3 do
			expect.equal(#kit.combat.battles, i)
			kit.combat:finish(i, "Draw")
			kit:tick(1)
		end
		expect.equal(#kit.combat.battles, 3)
		expect.truthy(kit.eco.Tournaments:GetView().History[1].Champion)
	end)

	t.test("a battle that never reports back is decided after the time limit", function()
		local kit = setup()
		enter(kit, 2)
		draw(kit)
		kit:tick(300)
		expect.equal(#kit.eco.Tournaments:GetView().Running, 0)
	end)

	t.test("a server shutdown gives unfinished entrants their fee back, once", function()
		local kit = setup("Heavyweight", { Types = { Heavyweight = { DisplayName = "x", Fee = 20, Rules = {} }, Standard = Tournaments.Types.Standard } })
		local p = enter(kit, 2, 20)[1]
		draw(kit)
		expect.equal(kit:balance(p, "Credits"), 0)
		kit.eco.Tournaments:RefundUnfinished(p)
		kit.eco.Tournaments:RefundUnfinished(p)
		expect.equal(kit:balance(p, "Credits"), 20)
	end)

	t.test("nothing opens while combat is unavailable", function()
		local kit = ProgressionTestKit.new()
		kit.combat.available = false
		kit:tick(400)
		expect.equal(kit.eco.Tournaments:GetView().Registration, nil)
		expect.falsy(kit.eco.Tournaments:GetView().Enabled)
	end)

	t.test("a special event cup replaces the next registration only", function()
		local kit = setup()
		kit.eco.Tournaments:SetNextType("Special")
		kit:tick(300)
		expect.equal(kit.eco.Tournaments:GetView().Registration.TournamentType, "Special")
		kit:tick(300)
		expect.equal(kit.eco.Tournaments:GetView().Registration.TournamentType, "Standard")
	end)

	-- The real combat system

	t.test("the power-limited cup fits real starter robots and keeps strong ones out", function()
		local CombatTestKit = require(game:GetService("ServerStorage").UnitTest.CombatTestKit)
		local TournamentService = require(ServerScriptService.Progression.TournamentService)
		local kit = CombatTestKit.new()
		local rules = Tournaments.Types.Restricted.Rules
		for rarity, problem in { Common = false, Uncommon = false, Epic = "rule_power" } do
			local fighter = kit.robots:GetFighter(kit:player({ rarity = rarity }))
			expect.equal(TournamentService.ruleProblem(rules, fighter) or false, problem)
		end
	end)

	t.test("the combat adapter runs a real tournament battle and reports its mode", function()
		local CombatTestKit = require(game:GetService("ServerStorage").UnitTest.CombatTestKit)
		local kit = CombatTestKit.new()
		local a, b = kit:player(), kit:player()
		local adapter = TournamentCombat.new(function()
			return { Battles = kit.battles, Robots = kit.robots }
		end)
		expect.truthy(adapter:Available())
		expect.truthy(adapter:Fighter(a).PowerRating)
		local battleId, reason = adapter:Start(a, b, 1)
		assert(battleId, reason)
		expect.truthy(adapter:IsBusy(a))
		expect.equal(select(2, adapter:Start(a, b, 1)), "Busy")
		kit:finishAll()
		local outcomes = 0
		for _, finished in kit.finished do
			local outcome = finished.outcome or finished.Outcome or finished[2] or finished
			if outcome.Mode == "Tournament" and outcome.BattleId == battleId then
				outcomes += 1
			end
		end
		expect.equal(outcomes, 2)
	end)
end
