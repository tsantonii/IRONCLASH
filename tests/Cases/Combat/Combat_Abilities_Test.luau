-- Abilities that belong to parts: the mapping, passives in the engine, and the new active abilities.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Combat = game:GetService("ServerScriptService").Combat
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
	local Components = require(ReplicatedStorage.Config.Components)
	local Engine = require(Combat.BattleEngine)
	local RobotAssembler = require(Combat.RobotAssembler)
	local K = require(game:GetService("ServerStorage").UnitTest.CombatTestKit)
	local expect = t.expect

	local BASE = assert(RobotAssembler.Build(K.parts("Rare", 0.5)))
	local LONG = table.clone(BASE)
	LONG.MaxHealth *= 6
	local function fighter(abilities, passive, stats, style)
		return { Name = "R", Stats = stats or BASE, Style = style or "Technical", Abilities = abilities or {}, Passive = passive }
	end
	local function many(a, b, n, duration)
		local list = {}
		for seed = 1, n do
			table.insert(list, Engine.Simulate(a, b, { Seed = seed, MaxDuration = duration }))
		end
		return list
	end
	local function wins(a, b, n)
		local w = 0
		for _, r in many(a, b, n) do w += if r.Winner == "A" then 1 else 0 end
		task.wait()
		return w
	end
	local function count(results, pred)
		local c = 0
		for _, r in results do for _, e in r.Events do if pred(e) then c += 1 end end end
		return c
	end

	t.test("every Systems, Neuroptics and Wiring part has its own; shells and skeletons have none", function()
		local used = {}
		for id, definition in Components.Definitions do
			local ability = CombatConfig.PartAbilities[id]
			if definition.Category == "Shell" or definition.Category == "Skeleton" then
				expect.equal(ability, nil, id)
			else
				local pool = if definition.Category == "Wiring" then CombatConfig.Passives else CombatConfig.Abilities
				expect.truthy(ability and pool[ability], id .. " needs an entry in PartAbilities")
				expect.equal(used[ability], nil, ability .. " is on two parts")
				used[ability] = id
			end
		end
		for id in CombatConfig.PartAbilities do expect.truthy(Components.Definitions[id], id) end
		for id in CombatConfig.Abilities do expect.truthy(used[id], id .. " can't be found on any part") end
		for id in CombatConfig.Passives do expect.truthy(used[id], id .. " can't be found on any part") end
	end)
	t.test("a robot fights with its parts' abilities, whatever its save says", function()
		local k = K.new()
		local p = k:player({ robots = { Robots = { ["1"] = { Name = "Old", Style = "Aggressor", Abilities = { "EmpBurst", "PhaseShift" } } } } })
		local f = assert(k.robots:GetFighter(p))
		expect.deepEqual(f.Abilities, { "TitanPunch", "Counterstrike" }); expect.equal(f.Passive, "SteadyCurrent")
	end)
	t.test("the new abilities fire, and none decides a fight by itself", function()
		for _, id in { "TurboFlurry", "OmegaCrush", "CryoLock", "TidalCrash", "Springload", "HawkeyeShot", "RoyalDecree", "Nightmare", "Malfunction" } do
			local results = many(fighter({ id }), fighter({ "Overdrive" }), 20)
			expect.truthy(count(results, function(e) return e.Type == "Ability" and e.Ability == id end) > 0, id)
			local w = wins(fighter({ id }), fighter({ "Overdrive" }), 200)
			expect.truthy(w > 40 and w < 160, id .. " won " .. w .. " of 200 against Overdrive")
		end
	end)
	t.test("passives help, but only a little", function()
		for id in CombatConfig.Passives do
			local w = wins(fighter({ "Overdrive" }, id), fighter({ "Overdrive" }), 300)
			expect.truthy(w > 135 and w < 225, id .. " won " .. w .. " of 300")
		end
	end)
	t.test("Hawkeye Shot always lands as a critical hit", function()
		for _, r in many(fighter({ "HawkeyeShot" }), fighter(nil, nil, nil, "Defensive"), 20) do
			for _, e in r.Events do
				if e.Type == "Attack" and e.Ability == "HawkeyeShot" then expect.equal(e.Result, "Hit"); expect.truthy(e.Crit) end
			end
		end
	end)
	t.test("Static Armor and Chain Lightning do damage of their own", function()
		for _, id in { "StaticArmor", "ChainLightning" } do
			expect.truthy(count(many(fighter(nil, id), fighter(), 10), function(e) return e.Type == "Burn" and e.Actor == "A" and e.Ability == id and e.Damage > 0 end) > 0, id)
		end
	end)
	t.test("Regrowth and Bloodcurrent repair, never past full health", function()
		for _, id in { "Regrowth", "Bloodcurrent" } do
			local healed = 0
			for _, r in many(fighter(nil, id, LONG), fighter(nil, nil, LONG), 5, 30) do
				local last = r.StartHealth.A
				for _, e in r.Events do
					if e.Health.A > last then healed += 1 end
					expect.truthy(e.Health.A <= r.StartHealth.A + 0.01); last = e.Health.A
				end
			end
			expect.truthy(healed > 0, id)
		end
	end)
	t.test("an unknown passive is refused, and passives stay deterministic", function()
		expect.throws(function() Engine.Simulate(fighter(nil, "Laser"), fighter(), { Seed = 1 }) end)
		local a, b = fighter({ "Malfunction" }, "ChainLightning"), fighter({ "Nightmare" }, "StaticArmor")
		expect.deepEqual(Engine.Simulate(a, b, { Seed = 9 }), Engine.Simulate(a, b, { Seed = 9 }))
	end)
end
