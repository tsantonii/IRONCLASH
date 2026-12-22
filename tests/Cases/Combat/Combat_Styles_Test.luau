-- Rolling fighting styles, the 2x speed button, moving around the ring, and unique part models.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local StyleService = require(game:GetService("ServerScriptService").Combat.StyleService)
	local StyleRolls = require(ReplicatedStorage.Config.StyleRolls)
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig)
	local FightMotion = require(ReplicatedStorage.Shared.Combat.FightMotion)
	local PartModels = require(ReplicatedStorage.Shared.PartModels)
	local Components = require(ReplicatedStorage.Config.Components)
	local parent = script.Parent
	while parent and not parent:FindFirstChild("CombatTestKit") do parent = parent.Parent end
	local K = require(parent.CombatTestKit)

	local function styles(k, credits)
		local bank = { credits = credits }
		local service = StyleService.new({ Robots = k.robots, Rng = Random.new(5), Currency = {
			CanAfford = function(_, _, n) return bank.credits >= n end,
			Add = function(_, _, n) bank.credits += n; return true end,
			Purchase = function(player, _, n, _, area, fn)
				if bank.credits < n then return false end
				k.playerData.Update(player, area, fn)
				bank.credits -= n
				return true
			end,
		} })
		return service, bank
	end

	t.test("the shown odds add up to 100, with or without a guaranteed new style", function()
		for _, onlyNew in { false, true } do
			local sum = 0
			for _, o in StyleService.Odds({ Southpaw = true }, onlyNew) do sum += o.Percent end
			expect.truthy(math.abs(sum - 100) < 1e-6)
		end
		for _, o in StyleService.Odds({ Southpaw = true }, true) do expect.truthy(o.Style ~= "Southpaw") end
	end)
	t.test("rolling charges, unlocks, refunds repeats and ends with every style", function()
		local k = K.new(); local p = k:player()
		local service, bank = styles(k, 100000)
		local expected, rolls, repeats = bank.credits, 0, 0
		while not service:GetState(p).Complete do
			local r = assert(service:Roll(p))
			rolls += 1
			expected += -StyleRolls.Cost + (if r.New then 0 else StyleRolls.Refund)
			repeats = if r.New then 0 else repeats + 1
			expect.truthy(repeats <= StyleRolls.GuaranteedNew)
			assert(rolls < 200)
		end
		expect.equal(bank.credits, expected)
		local _, err = service:Roll(p)
		expect.equal(err, "Complete"); expect.equal(bank.credits, expected)
	end)
	t.test("no money, no roll; a locked style can't be used until it is rolled", function()
		local k = K.new(); local p = k:player()
		local _, err = (styles(k, StyleRolls.Cost - 1)):Roll(p)
		expect.equal(err, "insufficient")
		local ok, locked = k.robots:SetStyle(p, 1, "Grandmaster")
		expect.equal(ok, nil); expect.equal(locked, "StyleLocked")
		expect.truthy(k.robots:SetStyle(p, 1, "Technical"))
		local got = assert((styles(k, 100000)):Roll(p))
		expect.truthy(k.robots:SetStyle(p, 1, got.Style))
	end)

	t.test("2x halves what is left of a fight and can be switched back", function()
		local k = K.new(); local p = k:player()
		local battle = assert(k.battles:StartPve(p, 1))
		k.clock += 4
		local left = battle.EndsAt - k.clock
		expect.truthy(k.battles:SetSpeed(p, true))
		expect.truthy(math.abs((battle.EndsAt - k.clock) - left / CombatConfig.Battle.FastSpeed) < 0.01)
		expect.truthy(k.battles:SetSpeed(p, false))
		expect.truthy(math.abs((battle.EndsAt - k.clock) - left) < 0.01)
	end)

	t.test("robots cover ground, stay in the ring and apart, the same on every client", function()
		local k = K.new(); local p = k:player()
		assert(k.battles:StartPve(p, 1))
		local packet = k:sentTo(p, "Combat_BattleStarted")[1]
		local gap = CombatConfig.Presentation.FightGap * CombatConfig.Presentation.RigScale
		local one, two = FightMotion.new(packet, gap), FightMotion.new(packet, gap)
		local far, last = 0, nil
		for i = 0, 100 do
			local a, b = one:Track(i * 0.1)
			local same = two:Track(i * 0.1)
			expect.truthy((a - same).Magnitude < 1e-4)
			expect.truthy((a - b).Magnitude > 2)
			for _, at in { a, b } do
				expect.truthy(math.abs(at.X) < 13 and math.abs(at.Z) < 13)
			end
			if last then far += (a - last).Magnitude end
			last = a
		end
		expect.truthy(far > 10)
	end)

	t.test("every part has its own model", function()
		local seen = {}
		for id in Components.Definitions do
			expect.truthy(PartModels.has(id))
			local pieces = {}
			for _, piece in PartModels.pieces({ DefinitionId = id, Rarity = "Rare", Condition = 100, Seed = 1 }, 1) do
				table.insert(pieces, piece.Joint .. piece.Shape .. tostring(piece.Size) .. tostring(piece.Offset))
			end
			local text = table.concat(pieces, "|")
			expect.equal(seen[text], nil)
			seen[text] = id
		end
	end)
end
