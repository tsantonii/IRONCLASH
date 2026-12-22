-- BattleEngine: determinism, fairness, styles, abilities, mechanics, time-outs and invalid input.
return function(t)
	local Combat = game:GetService("ServerScriptService").Combat
	local Engine = require(Combat.BattleEngine)
	local RobotAssembler = require(Combat.RobotAssembler)
	local expect = t.expect

	local function kit()
		local p = script.Parent
		while p do
			local k = p:FindFirstChild("CombatTestKit")
			if k then return require(k) end
			p = p.Parent
		end
		error("CombatTestKit not found")
	end
	local K = kit()

	local BASE = assert(RobotAssembler.Build(K.parts("Rare", 0.5)))
	local function fighter(style, abilities, stats, mechanics)
		return { Name = style, Stats = stats or BASE, Style = style or "Aggressor", Abilities = abilities or {}, Mechanics = mechanics }
	end
	local function scaled(mult)
		local s = table.clone(BASE); s.MaxHealth *= mult; s.Damage *= mult
		return s
	end
	-- Runs n fights and returns the results.
	local function many(a, b, n, opts)
		local list = {}
		for seed = 1, n do
			local o = opts and table.clone(opts) or {}
			o.Seed = seed
			table.insert(list, Engine.Simulate(a, b, o))
		end
		return list
	end
	local function count(results, side, pred)
		local c = 0
		for _, r in results do
			for _, e in r.Events do
				if (side == nil or e.Actor == side) and pred(e) then c += 1 end
			end
		end
		return c
	end

	t.test("is deterministic for the same seed and differs across seeds", function()
		local a, b = fighter("Technical", { "Counterstrike" }), fighter("Heavyweight", { "TitanPunch" })
		expect.deepEqual(Engine.Simulate(a, b, { Seed = 7 }), Engine.Simulate(a, b, { Seed = 7 }))
		local durations = {}
		for _, r in many(a, b, 10) do durations[r.Duration] = true end
		local distinct = 0
		for _ in durations do distinct += 1 end
		expect.truthy(distinct > 3)
	end)
	t.test("mirror matches are fair", function()
		local wins = 0
		for _, r in many(fighter("Aggressor"), fighter("Aggressor"), 200) do if r.Winner == "A" then wins += 1 end end
		expect.truthy(wins > 70 and wins < 130)
	end)
	t.test("a stronger robot usually wins, but upsets happen", function()
		local wins = 0
		for _, r in many(fighter("Aggressor", nil, scaled(1.15)), fighter("Aggressor"), 200) do if r.Winner == "A" then wins += 1 end end
		expect.truthy(wins > 120); expect.truthy(wins < 200)
		local crushing = 0
		for _, r in many(fighter("Aggressor", nil, scaled(3)), fighter("Aggressor"), 50) do if r.Winner == "A" then crushing += 1 end end
		expect.equal(crushing, 50)
	end)
	t.test("standard fights last roughly 10 to 20 seconds", function()
		local total = 0
		local results = many(fighter("Aggressor", { "Overdrive" }), fighter("Technical", { "Counterstrike" }), 50)
		for _, r in results do total += r.Duration end
		local avg = total / #results
		expect.truthy(avg >= 8 and avg <= 20)
	end)
	t.test("Aggressor throws combo jabs and punches more often than Heavyweight", function()
		local agg = many(fighter("Aggressor"), fighter("Defensive"), 40)
		local heavy = many(fighter("Heavyweight"), fighter("Defensive"), 40)
		expect.truthy(count(agg, "A", function(e) return e.Kind == "Combo" end) > 0)
		local function perSecond(results)
			local attacks, time = 0, 0
			for _, r in results do time += r.Duration end
			attacks = count(results, "A", function(e) return e.Type == "Attack" and e.Kind == "Normal" end)
			return attacks / time
		end
		expect.truthy(perSecond(agg) > perSecond(heavy) * 1.3)
	end)
	t.test("Heavyweight hits harder and staggers more", function()
		local function avgHit(style)
			local results = many(fighter(style), fighter("Aggressor"), 40)
			local dmg, hits, staggers = 0, 0, 0
			for _, r in results do
				for _, e in r.Events do
					if e.Actor == "A" and e.Type == "Attack" and e.Kind == "Normal" and e.Result == "Hit" then
						dmg += e.Damage; hits += 1
						if e.Stagger then staggers += 1 end
					end
				end
			end
			return dmg / hits, staggers / hits
		end
		local hd, hs = avgHit("Heavyweight")
		local ad, as = avgHit("Aggressor")
		expect.truthy(hd > ad * 1.3); expect.truthy(hs > as)
	end)
	t.test("Technical dodges and counters after dodging", function()
		local tech = many(fighter("Aggressor"), fighter("Technical"), 60)
		local agg = many(fighter("Aggressor"), fighter("Aggressor"), 60)
		local dodges = count(tech, "A", function(e) return e.Result == "Dodge" end)
		expect.truthy(dodges > count(agg, "A", function(e) return e.Result == "Dodge" end))
		expect.truthy(count(tech, "B", function(e) return e.Kind == "Counter" end) > 0)
	end)
	t.test("Defensive blocks, and blocked punches deal less", function()
		local results = many(fighter("Aggressor"), fighter("Defensive"), 60)
		local blocked, blockDmg, hitDmg, hits = 0, 0, 0, 0
		for _, r in results do
			for _, e in r.Events do
				if e.Actor == "A" and e.Kind == "Normal" and not e.Crit then
					if e.Result == "Block" then blocked += 1; blockDmg += e.Damage elseif e.Result == "Hit" then hits += 1; hitDmg += e.Damage end
				end
			end
		end
		expect.truthy(blocked > 0); expect.truthy(blockDmg / blocked < hitDmg / hits * 0.6)
		expect.truthy(count(results, "B", function(e) return e.Kind == "Counter" end) > 0)
	end)
	t.test("Berserker hits harder at low health", function()
		local early, late, ne, nl = 0, 0, 0, 0
		for _, r in many(fighter("Berserker"), fighter("Aggressor"), 80) do
			for _, e in r.Events do
				if e.Actor == "A" and e.Kind == "Normal" and e.Result == "Hit" and not e.Crit then
					local frac = e.Health.A / r.StartHealth.A
					if frac > 0.85 then early += e.Damage; ne += 1 elseif frac < 0.35 then late += e.Damage; nl += 1 end
				end
			end
		end
		expect.truthy(ne > 0 and nl > 0); expect.truthy(late / nl > early / ne * 1.25)
	end)
	t.test("every ability fires and does something", function()
		local function abilityEvents(results, id)
			return count(results, "A", function(e) return e.Type == "Ability" and e.Ability == id end)
		end
		for _, id in { "Overdrive", "TitanPunch", "EmpBurst", "ReinforcedGuard", "AdrenalineSurge", "Counterstrike", "InfernoDrive", "CriticalProtocol",
			"NaniteRepair", "LifeSiphon", "RocketBarrage", "PhaseShift", "SeismicSlam", "BerserkProtocol" } do
			local results = many(fighter("Technical", { id }), fighter("Defensive", { "Overdrive" }), 30)
			expect.truthy(abilityEvents(results, id) > 0)
		end
		local titan = many(fighter("Aggressor", { "TitanPunch" }), fighter("Aggressor"), 20)
		expect.truthy(count(titan, "A", function(e) return e.Kind == "Titan" and e.Result == "Hit" and e.Stagger end) > 0)
		local inferno = many(fighter("Aggressor", { "InfernoDrive" }), fighter("Aggressor"), 20)
		expect.truthy(count(inferno, "A", function(e) return e.Type == "Burn" end) > 0)
		local rockets = many(fighter("Aggressor", { "RocketBarrage" }), fighter("Aggressor"), 20)
		expect.truthy(count(rockets, "A", function(e) return e.Type == "Burn" end) > 0)
		local slam = many(fighter("Aggressor", { "SeismicSlam" }), fighter("Aggressor"), 20)
		expect.truthy(count(slam, "A", function(e) return e.Ability == "SeismicSlam" and e.Type == "Attack" and e.Stagger end) > 0)
	end)
	t.test("no new ability decides a fight by itself", function()
		for _, id in { "NaniteRepair", "LifeSiphon", "RocketBarrage", "PhaseShift", "SeismicSlam", "BerserkProtocol" } do
			local wins = 0
			for _, r in many(fighter("Technical", { id }), fighter("Technical", { "Overdrive" }), 200) do
				wins += if r.Winner == "A" then 1 else 0
			end
			task.wait() -- let tests with timers run in between
			expect.truthy(wins > 40 and wins < 160, id .. " won " .. wins .. " of 200 against Overdrive")
		end
	end)
	t.test("Overdrive makes punches faster", function()
		local s = table.clone(BASE); s.MaxHealth *= 20
		local with = many(fighter("Aggressor", { "Overdrive" }, s), fighter("Defensive", nil, s), 10, { MaxDuration = 30 })
		local without = many(fighter("Aggressor", nil, s), fighter("Defensive", nil, s), 10, { MaxDuration = 30 })
		local function punches(r) return count(r, "A", function(e) return e.Kind == "Normal" end) end
		expect.truthy(punches(with) > punches(without) * 1.1)
	end)
	t.test("EMP Burst stops the opponent's abilities for a while", function()
		local s = table.clone(BASE); s.MaxHealth *= 20
		local results = many(fighter("Aggressor", { "EmpBurst" }, s), fighter("Aggressor", { "Overdrive" }, s), 10, { MaxDuration = 30 })
		for _, r in results do
			local disabledUntil = -1
			for _, e in r.Events do
				if e.Type == "Ability" and e.Actor == "A" and e.Ability == "EmpBurst" then disabledUntil = e.T + 4 * (1 - s.Resistance) - 0.06 end
				if e.Type == "Ability" and e.Actor == "B" then expect.truthy(e.T >= disabledUntil) end
			end
		end
	end)
	t.test("Reinforced Guard reduces damage taken", function()
		local s = table.clone(BASE); s.MaxHealth *= 4
		local guarded = many(fighter("Aggressor", nil, s), fighter("Aggressor", { "ReinforcedGuard" }, s), 10, { MaxDuration = 30 })
		local plain = many(fighter("Aggressor", nil, s), fighter("Aggressor", nil, s), 10, { MaxDuration = 30 })
		local function taken(results) local d = 0; for _, r in results do d += r.Totals.A.Damage end; return d end
		expect.truthy(taken(guarded) < taken(plain))
	end)
	t.test("Adrenaline Surge fires at most once and only at low health", function()
		for _, r in many(fighter("Aggressor", { "AdrenalineSurge" }), fighter("Aggressor", nil, scaled(1.2)), 30) do
			local uses = 0
			for _, e in r.Events do
				if e.Type == "Ability" and e.Ability == "AdrenalineSurge" then
					uses += 1
					expect.truthy(e.Health.A / r.StartHealth.A < 0.4 + 0.1) -- healed a little after firing
				end
			end
			expect.truthy(uses <= 1)
		end
	end)
	t.test("Counterstrike only fires right after a dodge or block", function()
		for _, r in many(fighter("Defensive", { "Counterstrike" }), fighter("Aggressor"), 30) do
			for i, e in r.Events do
				if e.Type == "Ability" and e.Ability == "Counterstrike" then
					local prev = r.Events[i - 1]
					local defended = prev and prev.Actor == "B" and (prev.Result == "Block" or prev.Result == "Dodge")
					local afterStyleCounter = prev and prev.Actor == "A" and prev.Kind == "Counter"
					expect.truthy(defended or afterStyleCounter)
				end
			end
		end
	end)
	t.test("Critical Protocol raises the crit rate", function()
		local s = table.clone(BASE); s.MaxHealth *= 20
		local function critRate(abilities)
			local crits, hits = 0, 0
			for _, r in many(fighter("Aggressor", abilities, s), fighter("Aggressor", nil, s), 10, { MaxDuration = 30 }) do
				for _, e in r.Events do
					if e.Actor == "A" and e.Result == "Hit" then hits += 1; if e.Crit then crits += 1 end end
				end
			end
			return crits / hits
		end
		expect.truthy(critRate({ "CriticalProtocol" }) > critRate(nil) + 0.05)
	end)
	t.test("boss mechanics trigger: Enrage, Second Wind, Armored Phase, Overcharged", function()
		local s = table.clone(BASE); s.MaxHealth *= 6
		local hitter = table.clone(BASE); hitter.MaxHealth *= 6; hitter.Damage *= 4
		local results = many(fighter("Defensive", nil, s, { "Enrage", "SecondWind", "ArmoredPhase" }), fighter("Aggressor", nil, hitter), 10, { MaxDuration = 60 })
		expect.truthy(count(results, "A", function(e) return e.Mechanic == "Enrage" and e.T >= 20 end) > 0)
		expect.truthy(count(results, "A", function(e) return e.Mechanic == "ArmoredPhase" end) > 0)
		local wind = 0
		for _, r in results do
			local n = 0
			for _, e in r.Events do if e.Mechanic == "SecondWind" then n += 1 end end
			expect.truthy(n <= 1); wind += n
		end
		expect.truthy(wind > 0)
		local over = Engine.Simulate(fighter("Aggressor", { "InfernoDrive" }, nil, { "Overcharged" }), fighter("Aggressor"), { Seed = 1 })
		expect.truthy(over.Events[1].Energy.A >= over.MaxEnergy.A - 1)
	end)
	t.test("time-out: higher health fraction wins, identical health is decided by damage or a draw", function()
		local tank = table.clone(BASE); tank.MaxHealth = 1e6
		local r = Engine.Simulate(fighter("Aggressor", nil, tank), fighter("Aggressor", nil, tank), { Seed = 3, MaxDuration = 10 })
		expect.equal(r.EndReason, "Decision"); expect.near(r.Duration, 10)
		local harmless = table.clone(BASE); harmless.Damage = 0; harmless.MaxHealth = 1e6; harmless.ArmorReduction = 0.75
		local d = Engine.Simulate(fighter("Aggressor", nil, harmless), fighter("Aggressor", nil, harmless), { Seed = 1, MaxDuration = 5 })
		expect.truthy(d.Winner == "Draw" or d.EndReason == "Decision")
	end)
	t.test("the event log is consistent with the result", function()
		for _, r in many(fighter("Berserker", { "InfernoDrive", "AdrenalineSurge" }), fighter("Technical", { "EmpBurst", "Counterstrike" }), 30) do
			local last = 0
			for _, e in r.Events do
				expect.truthy(e.T >= last); last = e.T
				expect.truthy(e.Health.A >= 0 and e.Health.B >= 0)
				if e.Type == "Attack" and (e.Result == "Miss" or e.Result == "Dodge") then expect.equal(e.Damage, 0) end
			end
			local final = r.Events[#r.Events]
			expect.deepEqual(final.Health, r.FinalHealth)
			if r.EndReason == "KO" then expect.equal(final.Type, "KO"); expect.equal(r.FinalHealth[final.Target], 0) end
		end
	end)
	t.test("world modifiers: crit bonus and theme boost apply, and are capped", function()
		local function critRate(world)
			local crits, hits = 0, 0
			for _, r in many(fighter("Aggressor"), fighter("Aggressor"), 40, { World = world }) do
				for _, e in r.Events do if e.Result == "Hit" then hits += 1; if e.Crit then crits += 1 end end end
			end
			return crits / hits
		end
		expect.truthy(critRate({ CritChanceBonus = 0.2 }) > critRate({}) + 0.1)
		expect.truthy(critRate({ CritChanceBonus = 99 }) < critRate({ CritChanceBonus = 0.25 }) + 0.1)
		local function infernoDamage(world)
			local d = 0
			for _, r in many(fighter("Aggressor", { "InfernoDrive" }), fighter("Aggressor"), 30, { World = world }) do
				for _, e in r.Events do if e.Kind == "Inferno" and e.Result == "Hit" then d += e.Damage end end
			end
			return d
		end
		expect.truthy(infernoDamage({ CombatThemeBoost = { Fire = 2 } }) > infernoDamage({}) * 1.3)
	end)
	t.test("rejects invalid fighters and options", function()
		local good = fighter("Aggressor")
		expect.throws(function() Engine.Simulate(good, good, {}) end)
		expect.throws(function() Engine.Simulate(good, good, { Seed = 1.5 }) end)
		expect.throws(function() Engine.Simulate(fighter("Ninja"), good, { Seed = 1 }) end)
		expect.throws(function() Engine.Simulate(fighter("Aggressor", { "Laser" }), good, { Seed = 1 }) end)
		expect.throws(function() Engine.Simulate(fighter("Aggressor", { "Overdrive", "Overdrive" }), good, { Seed = 1 }) end)
		expect.throws(function() Engine.Simulate(fighter("Aggressor", { "Overdrive", "TitanPunch", "EmpBurst" }), good, { Seed = 1 }) end)
		local nan = table.clone(BASE); nan.Damage = 0 / 0
		expect.throws(function() Engine.Simulate(fighter("Aggressor", nil, nan), good, { Seed = 1 }) end)
		expect.throws(function() Engine.Simulate(good, good, { Seed = 1, MaxDuration = 1e9 }) end)
	end)
	t.test("simulation is cheap: 500 fights well under a second", function()
		local start = os.clock()
		many(fighter("Aggressor", { "Overdrive", "CriticalProtocol" }), fighter("Technical", { "EmpBurst", "Counterstrike" }), 500)
		expect.truthy(os.clock() - start < 1)
	end)
end
