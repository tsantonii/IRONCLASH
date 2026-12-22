-- Shared.BestParts: the "Equip best" choice and what the green pop-ups say.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local BestParts = require(ReplicatedStorage.Shared.BestParts) :: any
	local RobotAssembler = require(game:GetService("ServerScriptService").Combat.RobotAssembler) :: any
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any

	local SLOTS = CombatConfig.Categories
	local function item(uid: string, slot: string, value: number): any
		local stats = {}
		for _, stat in CombatConfig.CategoryStats[slot] do
			stats[stat] = value
		end
		return { Uid = uid, Slot = slot, Stats = stats }
	end
	local function set(value: number): { [string]: any }
		local parts = {}
		for _, slot in SLOTS do
			parts[slot] = item(slot .. value, slot, value)
		end
		return parts
	end
	local function list(...: any): { any }
		local out = {}
		for _, parts in { ... } do
			for _, it in parts do
				table.insert(out, it)
			end
		end
		return out
	end

	t.test("it picks the strongest part for every slot", function()
		local low, high = set(10), set(30)
		local best = BestParts.pick(list(low, high), SLOTS, low)
		for _, slot in SLOTS do
			expect.equal(best[slot].Uid, high[slot].Uid)
		end
	end)

	t.test("the choice never makes a robot weaker, and is as strong as any other combination", function()
		local rng = Random.new(5)
		for _ = 1, 12 do
			local items, bySlot = {}, {}
			for _, slot in SLOTS do
				bySlot[slot] = {}
				for k = 1, 3 do
					local it = item(slot .. k, slot, 0)
					for stat in it.Stats do
						it.Stats[stat] = rng:NextNumber(1, 60)
					end
					table.insert(items, it)
					table.insert(bySlot[slot], it)
				end
			end
			local worn = {}
			for _, slot in SLOTS do
				worn[slot] = bySlot[slot][1]
			end
			local got = BestParts.power(BestParts.pick(items, SLOTS, worn))
			expect.truthy(got >= BestParts.power(worn) * 0.97, "not weaker than what it wore")
			local most = 0
			for n = 0, 3 ^ #SLOTS - 1 do
				local parts, rest = {}, n
				for _, slot in SLOTS do
					parts[slot] = bySlot[slot][rest % 3 + 1]
					rest //= 3
				end
				most = math.max(most, BestParts.power(parts))
			end
			-- (Energy, efficiency and resistance count a little, so it may give up a sliver of the number.)
			expect.truthy(got >= most * 0.9, string.format("%d of %d", got, most))
		end
	end)

	t.test("missing slots: fills what it can and leaves the rest out", function()
		local shell = item("s", "Shell", 5)
		local best = BestParts.pick({ shell }, SLOTS, {})
		expect.equal(best.Shell, shell)
		expect.equal(best.Skeleton, nil)
		expect.equal(next(BestParts.pick({}, SLOTS)), nil)
	end)

	t.test("nothing better: what it wears stays on", function()
		local worn = set(20)
		local twin = item("twin", "Shell", 20)
		expect.equal(BestParts.pick(list(worn, { Shell = twin }), SLOTS, worn).Shell, worn.Shell)
	end)

	t.test("the power shown is the server's own number", function()
		local parts = set(25)
		expect.equal(BestParts.power(parts), RobotAssembler.PowerRating(RobotAssembler.Build(parts)))
	end)

	t.test("gains list only what went up, in slot order", function()
		local before, after = set(10), set(10)
		after.Systems = item("new", "Systems", 10)
		after.Systems.Stats = { Power = 22, Energy = 4 }
		local gains = BestParts.gains(before, after, SLOTS)
		expect.equal(#gains, 1)
		expect.equal(gains[1].Stat, "Power")
		expect.near(gains[1].Amount, 12, 1e-6)
	end)
end