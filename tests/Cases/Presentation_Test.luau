-- The camera drones' flight, the billboards' choice of fight, and the sound list.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local DroneCam = require(ReplicatedStorage.Shared.Combat.DroneCam)
	local Sounds = require(ReplicatedStorage.Config.Sounds)
	local Regions = require(ReplicatedStorage.Config.SoundRegions)
	local SoundKit = require(ReplicatedStorage.Shared.SoundKit)
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
	local expect = t.expect

	t.test("a drone stays above the ropes, inside the ring, and out of the robots", function()
		for _, phase in { 0, 0.3, 0.62, 0.9 } do
			local cam = DroneCam.new(phase)
			for i = 1, 3000 do
				cam:Step(1 / 60, Vector3.new(0, 4.4, 0), { Close = i > 2000 and i < 2400 })
				local flat = (cam.Position * Vector3.new(1, 0, 1)).Magnitude
				expect.truthy(flat > DroneCam.MinRadius and flat < DroneCam.MaxRadius, "radius " .. flat)
				expect.truthy(cam.Position.Y > DroneCam.MinHeight - 0.4 and cam.Position.Y < DroneCam.MaxHeight, "height " .. cam.Position.Y)
			end
		end
	end)

	t.test("its flight is smooth: no jumps, no sudden turns, at any frame rate", function()
		for _, dt in { 1 / 60, 1 / 30, 1 / 12 } do
			local cam = DroneCam.new(0.2)
			local last = cam:GetCFrame()
			for i = 1, math.floor(45 / dt) do
				cam:Step(dt, Vector3.new(math.sin(i * dt) * 2, 4.4, 0))
				local now = cam:GetCFrame()
				expect.truthy((now.Position - last.Position).Magnitude / dt < 9, "speed")
				expect.truthy(math.acos(math.clamp(now.LookVector:Dot(last.LookVector), -1, 1)) / dt < 1, "turning speed")
				last = now
			end
		end
	end)

	t.test("it moves out of another camera's way", function()
		local cam = DroneCam.new(0)
		for _ = 1, 600 do
			cam:Step(1 / 60, Vector3.zero, { Avoid = 0.1 })
		end
		local apart = math.abs((DroneCam.AngleOf(cam.Position) - 0.1 + math.pi) % (2 * math.pi) - math.pi)
		expect.truthy(apart > 0.8, "apart " .. apart)
	end)

	local scripts = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local game_ = scripts and scripts:FindFirstChild("IRONCLASH")
	local board = game_ and game_:FindFirstChild("World") and game_.World:FindFirstChild("LiveBoard")
	if board then
		local LiveBoard = require(board) :: any
		t.test("billboards show different live fights, keep one until it is over, then move on", function()
			local a, b, over = { BattleId = "a" }, { BattleId = "b" }, { BattleId = "c", Winner = "A" }
			expect.equal(LiveBoard.Choose({}, nil, 0, 1), nil)
			expect.equal(LiveBoard.Choose({ over, a, b }, nil, 0, 1), a)
			expect.equal(LiveBoard.Choose({ over, a, b }, nil, 0, 2), b)
			expect.equal(LiveBoard.Choose({ a, b }, "b", 5, 1), b)
			expect.equal(LiveBoard.Choose({ a, b }, "b", 999, 1), a)
			expect.equal(LiveBoard.Choose({ a }, "a", 999, 2), a)
			expect.equal(LiveBoard.Choose({ a }, "gone", 1, 2), a)
		end)
		t.test("billboards name the player, or the robot when nobody owns it", function()
			expect.equal(LiveBoard.Label({ Name = "Robot 1", Owner = "Ada" }), "ADA")
			expect.equal(LiveBoard.Label({ Name = "Sparring Unit" }), "SPARRING UNIT")
		end)
	end

	t.test("every sound has a place in its file and a known name", function()
		for name, r in Regions do
			expect.truthy(Sounds.Sheets[r.Sheet] ~= nil, name .. " sheet")
			expect.truthy(r.Stop > r.Start and r.Start >= 0, name .. " times")
		end
		for name, takes in Sounds.Takes do
			for _, take in takes do
				expect.truthy(Regions[take], name .. " take " .. take)
			end
		end
		for name in Sounds.Fallback do
			expect.truthy(Sounds.Takes[name] or Regions[name], "stand-in for " .. name)
		end
		local P = CombatConfig.Presentation
		for _, list in { P.Sounds, P.CrowdSounds, CombatConfig.AbilitySounds } do
			for _, name in list do
				expect.truthy(SoundKit.Has(name), "fight sound " .. tostring(name))
			end
		end
		for ability in CombatConfig.Abilities do
			expect.truthy(CombatConfig.AbilitySounds[ability], "a sound for " .. ability)
		end
	end)

	t.test("the same take never plays twice in a row", function()
		local last = nil
		for _ = 1, 40 do
			local take = SoundKit._take("Jab")
			expect.truthy(take ~= last, "repeated " .. take)
			last = take
		end
	end)
end