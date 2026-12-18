-- RobotAssembler: every component category drives its own fight stats; bad input is rejected.
return function(t)
	local Combat = game:GetService("ServerScriptService").Combat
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

	local function build(parts)
		return assert(RobotAssembler.Build(parts))
	end

	-- Raises one stat of one category and returns before/after fight stats.
	local function bump(category, stat, amount)
		local parts = K.parts("Common", 0.5)
		local before = build(parts)
		parts[category].Stats[stat] += amount
		return before, build(parts)
	end

	t.test("Skeleton: Durability raises health only", function()
		local a, b = bump("Skeleton", "Durability", 50)
		expect.truthy(b.MaxHealth > a.MaxHealth); expect.equal(b.Damage, a.Damage); expect.equal(b.AttackInterval, a.AttackInterval)
	end)
	t.test("Skeleton: Weight adds health and punch but slows punches", function()
		local a, b = bump("Skeleton", "Weight", 60)
		expect.truthy(b.MaxHealth > a.MaxHealth); expect.truthy(b.Damage > a.Damage); expect.truthy(b.AttackInterval > a.AttackInterval)
	end)
	t.test("Skeleton: Stability resists stagger", function()
		local a, b = bump("Skeleton", "Stability", 20)
		expect.truthy(b.StaggerResist > a.StaggerResist)
	end)
	t.test("Systems: Power raises damage, Energy the energy pool", function()
		local a, b = bump("Systems", "Power", 10)
		expect.truthy(b.Damage > a.Damage); expect.equal(b.MaxHealth, a.MaxHealth)
		local c, d = bump("Systems", "Energy", 30)
		expect.truthy(d.MaxEnergy > c.MaxEnergy)
	end)
	t.test("Neuroptics: Accuracy, Reaction and CritChance", function()
		local a, b = bump("Neuroptics", "Accuracy", 20)
		expect.truthy(b.HitBonus > a.HitBonus)
		local c, d = bump("Neuroptics", "Reaction", 10)
		expect.truthy(d.Evasion > c.Evasion)
		local e, f = bump("Neuroptics", "CritChance", 5)
		expect.truthy(f.CritChance > e.CritChance)
	end)
	t.test("Wiring: AttackSpeed, Efficiency and AbilityRate", function()
		local a, b = bump("Wiring", "AttackSpeed", 5)
		expect.truthy(b.AttackInterval < a.AttackInterval)
		local c, d = bump("Wiring", "Efficiency", 20)
		expect.truthy(d.EnergyRegen > c.EnergyRegen); expect.truthy(d.CostMultiplier < c.CostMultiplier)
		local e, f = bump("Wiring", "AbilityRate", 5)
		expect.truthy(f.CooldownMultiplier < e.CooldownMultiplier)
	end)
	t.test("Shell: Armor reduces punches, Resistance reduces ability damage", function()
		local a, b = bump("Shell", "Armor", 30)
		expect.truthy(b.ArmorReduction > a.ArmorReduction); expect.equal(b.Resistance, a.Resistance)
		local c, d = bump("Shell", "Resistance", 20)
		expect.truthy(d.Resistance > c.Resistance)
	end)
	t.test("diminishing returns keep reductions and evasion capped", function()
		local parts = K.parts("Secret", 1, "Apex")
		parts.Shell.Stats.Armor = 4999; parts.Shell.Stats.Resistance = 4999; parts.Neuroptics.Stats.Reaction = 4999
		parts.Wiring.Stats.AttackSpeed = 4999; parts.Neuroptics.Stats.CritChance = 4999
		local s = build(parts)
		expect.truthy(s.ArmorReduction <= 0.75); expect.truthy(s.Resistance <= 0.75); expect.truthy(s.Evasion <= 0.3)
		expect.truthy(s.AttackInterval >= 0.45); expect.truthy(s.CritChance <= 0.5)
	end)
	t.test("rejects missing, unknown and invalid parts", function()
		local p = K.parts(); p.Shell = nil
		expect.equal(select(2, RobotAssembler.Build(p)), "MissingCategory:Shell")
		p = K.parts(); p.Tail = p.Skeleton
		expect.equal(select(2, RobotAssembler.Build(p)), "UnknownCategory:Tail")
		p = K.parts(); p.Systems.Stats.Luck = 5
		expect.equal(select(2, RobotAssembler.Build(p)), "UnknownStat:Luck")
		for _, bad in { -1, 0 / 0, math.huge, 1e9, "10" } do
			p = K.parts(); p.Systems.Stats.Power = bad
			expect.equal(select(2, RobotAssembler.Build(p)), "InvalidStatValue:Power")
		end
		expect.equal(select(2, RobotAssembler.Build(nil)), "InvalidInput")
	end)
	t.test("rarity matters but isn't everything: a balanced Rare can out-rate a lopsided Epic", function()
		local rare = build(K.parts("Rare", 0.8))
		local lopsided = K.parts("Epic", 0.5); lopsided.Systems.Stats.Power = 0; lopsided.Wiring.Stats.AttackSpeed = 0
		expect.truthy(RobotAssembler.PowerRating(rare) > RobotAssembler.PowerRating(build(lopsided)))
		expect.truthy(RobotAssembler.PowerRating(build(K.parts("Epic", 0.5))) > RobotAssembler.PowerRating(build(K.parts("Common", 0.5))))
	end)
	t.test("competitive normalisation pulls ratings toward the target without equalising them", function()
		local weak, strong = build(K.parts("Common", 0.2)), build(K.parts("Mythic", 0.9, "Apex"))
		local rw, rs = RobotAssembler.PowerRating(weak), RobotAssembler.PowerRating(strong)
		local nw = RobotAssembler.PowerRating(RobotAssembler.Normalize(weak, 400, 0.7))
		local ns = RobotAssembler.PowerRating(RobotAssembler.Normalize(strong, 400, 0.7))
		expect.truthy(ns / nw < rs / rw); expect.truthy(ns > nw)
		expect.equal(RobotAssembler.Normalize(weak, 400, 0).MaxHealth, weak.MaxHealth)
	end)
end
