-- Every campaign character stands, taunts, hits hard and wins in its own way (Shared.Combat.CharacterAnimations), on the
-- fight's timing, with its feet where they belong.
return function(t)
	local expect = t.expect
	local Combat = game:GetService("ReplicatedStorage").Shared.Combat
	local CharacterAnimations = require(Combat.CharacterAnimations) :: any
	local Index = require(Combat.MeshRobots.Index) :: any
	local Characters = require(Combat.Characters) :: any
	local RobotRig = require(Combat.RobotRig) :: any
	local anims = CharacterAnimations.Build(require(Combat.RobotAnimations))
	local MOVES = { "Idle", "Taunt", "Heavy", "Victory" }

	t.test("all 60 have the four moves, and nobody else", function()
		for id in Index do
			expect.truthy(CharacterAnimations.Moves[id] ~= nil, id)
			for _, move in MOVES do
				expect.truthy(anims[CharacterAnimations.Moves[id][move]] ~= nil, id .. " " .. move)
			end
		end
		for id in CharacterAnimations.Moves do
			expect.truthy(Index[id] ~= nil, id)
		end
	end)

	t.test("times: the big hit lands at 0.4 s of 0.8, taunts end by 1.5 s, keys go forward", function()
		for id, moves in CharacterAnimations.Moves do
			local heavy, taunt = anims[moves.Heavy], anims[moves.Taunt]
			expect.near(heavy.Length, 0.8, 1e-3)
			expect.truthy(table.find(heavy.Times, 0.4) ~= nil, id)
			expect.truthy(taunt.Length <= 1.5, id .. " taunt " .. taunt.Length)
			expect.truthy(anims[moves.Idle].Loop and anims[moves.Victory].Loop, id)
			expect.truthy(not heavy.Loop and not taunt.Loop and not heavy.Hold and not taunt.Hold, id)
			for _, move in MOVES do
				local times = anims[moves[move]].Times
				for i = 2, #times do
					expect.truthy(times[i] > times[i - 1], id .. " " .. move)
				end
			end
		end
	end)

	-- How far apart two moves are on average, in degrees per joint.
	local function apart(a: string, b: string): number
		local sum, n = 0, 0
		local pa, pb = { Rot = {}, Root = Vector3.zero }, { Rot = {}, Root = Vector3.zero }
		for i = 0, 7 do
			RobotRig.Sample(a, i / 8 * RobotRig.Length(a), pa)
			RobotRig.Sample(b, i / 8 * RobotRig.Length(b), pb)
			for joint, cf in pa.Rot do
				local _, angle = cf:ToObjectSpace(pb.Rot[joint]):ToAxisAngle()
				sum += math.deg(math.abs(angle))
				n += 1
			end
		end
		return sum / n
	end

	for _, move in MOVES do
		t.test("no two characters share a " .. move, function()
			local names = {}
			for _, moves in CharacterAnimations.Moves do
				table.insert(names, moves[move])
			end
			for i = 1, #names do
				for j = i + 1, #names do
					expect.truthy(apart(names[i], names[j]) > 4, `{names[i]} and {names[j]}: {apart(names[i], names[j])}`)
				end
			end
		end)
	end

	t.test("robots play their own moves, and the shared ones where they have none", function()
		for id in Index do
			local r = RobotRig.new({ Character = id }, { Scale = 1, Parent = workspace, Direct = true })
			for _, move in { "Idle", "Taunt", "Heavy", "Victory", "Walk", "Jab", "KO" } do
				r:Play(move, { Fade = 0 })
				r:Step(0.1)
			end
			expect.equal(r._moves.Idle, id .. "_Idle")
			expect.equal(r._moves.Jab, Characters.Get(id).Moves.Jab)
			expect.near(r:MoveLength("Heavy"), 0.8, 1e-3)
			r:Destroy()
		end
	end)
end
