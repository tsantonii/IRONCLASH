--!strict
-- The modelled robots stay clean in motion: arms out of the chest and the head, nothing in the floor, planted feet stay
-- where they are, nothing trembles; and a companion walks smoothly. (Shared.Combat.RobotClearance, RobotMotion, World)
-- Measured by tests/ModelProbe, which says more about a robot when something fails here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Combat = ReplicatedStorage.Shared.Combat
local MeshRobots = require(Combat.MeshRobots) :: any
local RobotClearance = require(Combat.RobotClearance) :: any
local RobotRig = require(Combat.RobotRig) :: any
local Probe = require(ServerStorage.UnitTest.ModelProbe) :: any

local FIGHT = { "Idle", "Jab", "Cross", "Heavy", "Block", "Dodge", "Stagger", "KO", "WinFlex" }

return function(t: any)
	local expect = t.expect

	-- The worst depth allowed (a touch, or one moment of a fast move), and how many of the samples may be deeper than 0.12.
	local function clean(visual: any, who: string)
		local rig = Probe.dress(visual)
		local body = Probe.solid(rig)
		Probe.bare(rig)
		task.wait()
		local found, samples = Probe.clips(rig, body, FIGHT, { Every = 10, Seconds = 2.5 })
		local size = rig.Scale
		rig:Destroy()
		for what, f in found do
			if what == "Floor" then
				expect.truthy(f.Worst <= 0.35 * size, `{who} is {f.Worst} under the floor in {f.Move} at {f.At}`)
			elseif not string.find(what, "Torso/Thigh") then
				expect.truthy(f.Worst <= 0.46, `{who}: {what} {f.Worst} deep in {f.Move} at {f.At}`)
				expect.truthy(f.Bad <= samples * 0.12, `{who}: {what} deep in {f.Bad} of {samples} samples`)
			end
		end
		task.wait()
	end

	-- (Not Bastion: Combat_PartMeshes_Test has just had its parts refused, and those are not tried again for ten seconds.)
	for _, line in { "Mk1", "Obsidian", "Apex", "Solar" } do
		t.test(`{line}: no limb goes into another, nothing into the floor`, function()
			if MeshRobots.Supported() then
				clean(Probe.looks(line), line)
			end
		end)
	end

	for _, id in { "TitanPrime", "OmegaBreaker", "JadeEmperor", "Prometheus" } do
		t.test(`{id}: no limb goes into another, nothing into the floor`, function()
			if MeshRobots.Supported() then
				clean({ Character = id }, id)
			end
		end)
	end

	t.test("an arm gives way to a chest that is in its place, and only then", function()
		local shape = {}
		local function box(joint: string, low: Vector3, high: Vector3)
			local v = {}
			for i = 0, 7 do
				v[i + 1] = Vector3.new(if i % 2 == 0 then low.X else high.X, if i // 2 % 2 == 0 then low.Y else high.Y, if i // 4 == 0 then low.Z else high.Z)
			end
			local faces = {}
			for _, q in { { 1, 3, 4, 2 }, { 5, 6, 8, 7 }, { 1, 2, 6, 5 }, { 3, 7, 8, 4 }, { 1, 5, 7, 3 }, { 2, 4, 8, 6 } } do
				table.insert(faces, { q[1], q[2], q[3] })
				table.insert(faces, { q[1], q[3], q[4] })
			end
			RobotClearance.Add(shape, joint, v, faces, false)
		end
		box("Torso", Vector3.new(-1, 0, -0.6), Vector3.new(1, 2, 0.6))
		box("ForearmL", Vector3.new(-0.3, -1.2, -0.3), Vector3.new(0.3, 0, 0.3))
		local c = RobotClearance.new({ shape })
		local joints = { Shoulder = Vector3.new(-1.4, 1.6, 0), Elbow = Vector3.new(0, -1, 0), Neck = Vector3.new(0, 2.1, 0) }
		local free = c:Arm("L", CFrame.Angles(0, 0, -0.5), joints, CFrame.identity, CFrame.identity)
		expect.equal(free, Vector3.zero)
		local across = CFrame.Angles(0, 0, 0.6)
		local turn = c:Arm("L", across, joints, CFrame.identity, CFrame.identity)
		expect.truthy(turn.Magnitude > 0.05, "gives way")
		local elbow = across * joints.Elbow
		local after = CFrame.fromAxisAngle(turn.Unit, turn.Magnitude) * elbow
		expect.truthy(after.X < elbow.X or after.Z < elbow.Z - 0.05, "outwards or to the front")
		expect.truthy(c:Below({ Torso = CFrame.new(0, -0.5, 0) }, 1, 0) > 0.45, "a chest in the floor is noticed")
		expect.equal(c:Below({ Torso = CFrame.new(0, 3, 0) }, 1, 0), 0)
	end)

	t.test("nothing trembles, whatever a robot does", function()
		if not MeshRobots.Supported() then
			return
		end
		local rig = Probe.dress(Probe.looks("Mk1"))
		Probe.bare(rig)
		for name, clip in RobotRig.Animations do
			if string.match(name, "^%u%l+%u?%l*_") and not string.match(name, "^Emote_") and not string.match(name, "^Win_") and not string.match(name, "^KO_") then
				continue -- one boss's own
			end
			rig:Play("Idle", { Fade = 0 })
			rig:Step(1)
			local frames = {}
			rig:Play(name)
			for _ = 1, math.min(math.ceil((clip.Length + 0.3) * 60), 420) do
				rig:Step(1 / 60)
				table.insert(frames, Probe.frame(rig))
			end
			rig:Play("Idle")
			for _ = 1, 30 do
				rig:Step(1 / 60)
				table.insert(frames, Probe.frame(rig))
			end
			-- A leap off the floor pushes a knee about by a tenth of a stud, a floating robot that lands by half of that.
			local shakes = Probe.trembles(frames, if string.match(name, "^Idle") or string.match(name, "^Walk") then 0.08 else 0.16)
			expect.truthy(#shakes == 0, if shakes[1] then `{name}: {shakes[1].Point} at frame {shakes[1].Frame}, {shakes[1].Much}` else "")
			task.wait()
		end
		rig:Destroy()
	end)

	t.test("a planted boot stays where it is, standing and walking", function()
		if not MeshRobots.Supported() then
			return
		end
		for _, speed in { 0, 6, 18 } do
			local rig = Probe.dress(Probe.looks("Obsidian"), { Heavy = true })
			Probe.bare(rig)
			local last: { [string]: Vector3 } = {}
			for i = 1, 240 do
				rig:SetBase(CFrame.new(0, 0, -speed * i / 60))
				rig:Step(1 / 60)
				for _, side in { "L", "R" } do
					local ball = rig._world["Foot" .. side] * Vector3.new(0, -1.2, -0.2)
					local before = last[side]
					if i > 60 and before and ball.Y < 0.02 and before.Y < 0.02 then
						expect.truthy((ball - before).Magnitude < 0.03, `{side} slides {(ball - before).Magnitude} at speed {speed}`)
					end
					last[side] = ball
				end
			end
			rig:Destroy()
		end
	end)

	t.test("a companion speeds up, turns and stops gently, and keeps off the stations", function()
		local Walk = require((StarterPlayer :: any).StarterPlayerScripts.IRONCLASH.World.CompanionWalk) :: any
		local areas = { { At = CFrame.new(12, 0, -20) * CFrame.Angles(0, 0.4, 0), X = 6.8, Z = 6.8 } }
		local c: any = { Placed = false, Position = Vector3.zero, Velocity = Vector3.zero, Offset = Vector3.zero, Facing = Vector3.new(0, 0, -1), Turning = 0, Walks = false }
		local at, look = Vector3.zero, Vector3.new(0, 0, -1)
		local dt = 1 / 60
		local speed: Vector3?, facing: Vector3? = nil, nil
		local turning = 0
		for i = 1, 60 * 14 do
			local now = i * dt
			local go = if now < 1 then Vector3.zero elseif now < 4 then Vector3.new(0, 0, -16) elseif now < 6 then Vector3.new(16, 0, 0) elseif now < 8 then Vector3.new(-24, 0, 0) else Vector3.zero
			at += go * dt
			look = if go.Magnitude > 0 then go.Unit else look
			local before = c.Position
			local placed = c.Placed
			Walk.Follow(c, at, go, look, Vector3.new(-look.Z, 0, look.X), dt, areas)
			if placed then
				local v = (c.Position - before) / dt
				if speed then
					expect.truthy((v - speed).Magnitude / dt < 260, `pushed by {(v - speed).Magnitude / dt} at {now}`)
				end
				local turn = math.asin(math.clamp((facing :: Vector3):Cross(c.Facing).Y, -1, 1)) / dt
				expect.truthy(math.abs(turn - turning) / dt < 220, `turned by {math.abs(turn - turning) / dt} at {now}`)
				speed, turning = v, turn
			end
			facing = c.Facing
			expect.truthy((c.Position - at).Magnitude < 16, "left behind")
		end
		expect.truthy((speed :: Vector3).Magnitude < 0.01, "stands still in the end")
		c.Position = areas[1].At.Position + Vector3.new(1, 0, 0)
		at = c.Position + Vector3.new(9, 0, 0)
		for _ = 1, 240 do
			Walk.Follow(c, at, Vector3.zero, look, Vector3.xAxis, dt, areas)
		end
		expect.truthy((Walk.Clear(c.Position, areas) - c.Position).Magnitude < 0.05, "stands in a station")
	end)
end
