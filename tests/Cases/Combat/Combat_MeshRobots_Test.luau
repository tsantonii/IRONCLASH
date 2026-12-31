-- Modelled bodies (Shared.Combat.MeshRobots, server BodyLibrary): every campaign character has one, the packed data is
-- sound, fits the ordinary combat rig and its animations, and robots fall back to their original look without it.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local EncodingService = game:GetService("EncodingService")
	local Combat = ReplicatedStorage.Shared.Combat
	local ServerCombat = game:GetService("ServerScriptService").Combat
	local MeshRobots = require(Combat.MeshRobots) :: any
	local Index = require(Combat.MeshRobots.Index) :: any
	local BodyLibrary = require(ServerCombat.BodyLibrary) :: any
	local RobotRig = require(Combat.RobotRig) :: any
	local Characters = require(Combat.Characters) :: any
	local Data = require(Combat.RobotAnimations) :: any

	local JOINTS = {}
	for _, spec in Data.Parts do
		JOINTS[spec.Name] = spec
	end

	local function rig(id: string)
		return RobotRig.new({ Character = id }, { Scale = 1, Parent = workspace, Direct = true })
	end
	local function meshes(r: any): number
		local n = 0
		for _, part in r.Model:GetChildren() do
			n += if part:IsA("MeshPart") and string.find(part.Name, "_") then 1 else 0
		end
		return n
	end

	t.test("every campaign level has a modelled body, and every body a character", function()
		local levels = {}
		for id, level in Index do
			expect.truthy(Characters.Get(id) ~= nil, id)
			expect.truthy(ServerCombat.RobotBodies:FindFirstChild(id) ~= nil, id)
			levels[level] = id
		end
		for level = 1, 60 do
			expect.truthy(levels[level] ~= nil, "level " .. level)
		end
		expect.equal(#ServerCombat.RobotBodies:GetChildren(), 60)
	end)

	for id in Index do
		t.test(id .. ": body is sound, within budget and fits the rig", function()
			local source = BodyLibrary.Get(id)
			expect.truthy(source.Triangles >= 5000 and source.Triangles <= 20000, "triangles " .. source.Triangles)
			expect.truthy(#source.Meshes <= 48, "meshes " .. #source.Meshes)
			expect.truthy(buffer.len(source.Data) < 150000, "download")
			for name in JOINTS do
				expect.truthy(typeof(source.Joints[name]) == "Vector3", name)
			end
			for _, leg in { "Hips", "ThighL", "ShinL" } do -- leg lengths belong to the animations
				expect.near(source.Joints[leg].Y, JOINTS[leg].Joint[2], 1e-3)
			end
			for group, look in source.Looks do
				expect.truthy(typeof(look) == "Color3" or MeshRobots.Finishes[look] ~= nil, group)
			end
			local data = EncodingService:DecompressBuffer(source.Data, Enum.CompressionAlgorithm.Zstd)
			local triangles = {}
			for i, chunk in source.Chunks do
				local verts, normals, colors, faces = MeshRobots.Decode(data, chunk.At)
				triangles[i] = #faces
				for _, f in faces do
					if not (verts[f[1]] and verts[f[2]] and verts[f[3]] and normals[f[4]] and normals[f[5]] and normals[f[6]] and colors[f[7]] and colors[f[8]] and colors[f[9]]) then
						error("chunk " .. i .. " points outside its own lists")
					end
				end
			end
			local total, lowest = 0, math.huge
			for _, m in source.Meshes do
				expect.truthy(JOINTS[m.Joint] ~= nil, m.Joint)
				expect.truthy(source.Looks[m.Group] ~= nil, m.Group)
				for _, use in m.Use do
					total += triangles[math.abs(use)]
				end
				if m.Joint == "ShinL" then
					lowest = math.min(lowest, m.Centre.Y - m.Size.Y / 2)
				end
			end
			expect.equal(total, source.Triangles)
			expect.near(lowest, -1.2, 0.03)
		end)
	end

	t.test("the library has nothing for unknown ids", function()
		expect.equal(BodyLibrary.Get("Nobody"), nil)
		expect.equal(BodyLibrary.Get(""), nil)
		expect.equal(MeshRobots.Load("Nobody"), nil)
	end)

	t.test("a modelled robot wears its body on the animated joints", function()
		if not MeshRobots.Supported() then
			return -- this game may not make meshes: covered by the fallback test
		end
		local body = MeshRobots.Load("BlockBoss")
		expect.truthy(body ~= nil)
		local r = rig("BlockBoss")
		r:Play("Jab", { Fade = 0 })
		r:Step(0.1)
		expect.equal(meshes(r), #body.Pieces)
		for _, part in r.Model:GetChildren() do
			expect.truthy(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, part.Name)
		end
		expect.equal(r:GetPart("Torso").Transparency, 1)
		local fist = r.Model:FindFirstChild("ForearmL_armour") :: BasePart
		local before = fist.Position
		r:Step(0.1)
		expect.truthy((fist.Position - before).Magnitude > 0.01, "the fist moves with the punch")
		r:Destroy()
	end)

	t.test("a crouching modelled robot keeps its boots on the floor", function()
		if not MeshRobots.Supported() then
			return
		end
		MeshRobots.Load("BlockBoss") -- its stance used to sink half a stud
		local r = rig("BlockBoss")
		for _, move in { "Idle", "Walk", "Jab", "Block", "Heavy" } do
			r:Play(move, { Fade = 0 })
			for _ = 1, 12 do
				r:Step(0.05)
				for _, name in { "ShinL_metal", "ShinR_metal" } do
					local boot = r.Model:FindFirstChild(name) :: BasePart
					local sole = boot.CFrame * CFrame.new(0, -boot.Size.Y / 2, 0)
					expect.truthy(sole.Y > -0.35, move .. " " .. sole.Y)
				end
			end
		end
		r:Destroy()
	end)

	t.test("a robot shows its original look until its body arrives, and keeps what was added to it", function()
		if not MeshRobots.Supported() then
			return
		end
		local keep = MeshRobots.Keep
		MeshRobots.Keep = 0
		MeshRobots.Load("SparringUnit") -- pushes unused bodies out
		MeshRobots.Keep = keep
		expect.equal(MeshRobots.Get("RustJabber"), nil)
		local r = rig("RustJabber")
		expect.truthy(r:GetPart("Torso").Transparency < 1, "visible at once")
		local glove = Instance.new("Part")
		r:AddPart("ForearmL", glove, CFrame.new())
		local body = MeshRobots.Load("RustJabber")
		task.wait()
		expect.equal(meshes(r), #body.Pieces)
		expect.equal(r:GetPart("Torso").Transparency, 1)
		expect.equal(glove.Parent, r.Model)
		expect.equal(r.Model:FindFirstChild("Gear"), nil)
		r:Step(0.1)
		expect.equal(body.Users, 1)
		r:Destroy()
		task.wait()
		expect.equal(body.Users, 0)
	end)

	t.test("only a few unused bodies stay in memory, worn ones always", function()
		if not MeshRobots.Supported() then
			return
		end
		local keep = MeshRobots.Keep
		MeshRobots.Load("BlockBoss")
		local r = rig("BlockBoss")
		MeshRobots.Keep = 1
		for _, id in { "AlleyCat", "PipeWrench", "NeonViper" } do
			expect.truthy(MeshRobots.Load(id) ~= nil, id)
		end
		MeshRobots.Keep = keep
		expect.truthy(MeshRobots.Get("BlockBoss") ~= nil, "worn")
		expect.truthy(MeshRobots.Get("NeonViper") ~= nil, "newest")
		expect.equal(MeshRobots.Get("AlleyCat"), nil)
		expect.equal(MeshRobots.Load("Mantis", function() return false end), nil) -- nobody wants it any more
		r:Destroy()
	end)

	t.test("in a picture a robot stands in a WorldModel, and waits unseen for its body", function()
		if not MeshRobots.Supported() then
			return
		end
		local keep = MeshRobots.Keep
		MeshRobots.Keep = 0
		MeshRobots.Load("BlockBoss")
		MeshRobots.Load("AlleyCat") -- pushes the others out
		MeshRobots.Keep = keep
		local view = Instance.new("ViewportFrame")
		view.Parent = game:GetService("ReplicatedStorage")
		local r = RobotRig.new({ Character = "PipeWrench" }, { Scale = 1, Parent = view, Direct = true, Wait = true })
		expect.equal(r.Ready, false)
		expect.truthy(r.Model.Parent:IsA("WorldModel"))
		for _, part in r.Model:GetDescendants() do
			expect.truthy(not part:IsA("BasePart") or part.Transparency == 1, part.Name .. " shows blocks")
		end
		local body = MeshRobots.Load("PipeWrench")
		task.wait(0.1)
		expect.equal(r.Ready, true)
		expect.equal(meshes(r), #body.Pieces)
		local fist = r.Model:FindFirstChild("ForearmR_armour") :: BasePart
		local before = fist.Position
		r:Play("Heavy", { Fade = 0 })
		r:Step(0.2)
		expect.truthy((fist.Position - before).Magnitude > 0.1, "it moves")
		local second = RobotRig.new({ Character = "PipeWrench" }, { Scale = 1, Parent = view, Direct = true, Wait = true })
		local third = RobotRig.new({ Character = "PipeWrench" }, { Scale = 1, Parent = view, Direct = true, Wait = true })
		expect.truthy(second.Ready and not third.Ready, "loaded already, but one robot a frame")
		task.wait(0.1)
		expect.equal(third.Ready, true)
		expect.equal(meshes(third), #body.Pieces)
		expect.equal(second.Model.Parent, r.Model.Parent)
		third:Destroy()
		second:Destroy()
		r:Destroy()
		view:Destroy()
	end)

	t.test("a waiting robot shows its original look after all when there is no body to be had", function()
		if not MeshRobots.Supported() then
			return
		end
		local load = MeshRobots.Load
		MeshRobots.Load = function()
			task.wait()
			return nil
		end
		local ok, err = pcall(function()
			local r = RobotRig.new({ Character = "Prometheus" }, { Scale = 1, Parent = workspace, Direct = true, Wait = true })
			expect.equal(r.Ready, false)
			task.wait()
			task.wait()
			expect.equal(r.Ready, true)
			expect.truthy(r:GetPart("Torso").Transparency < 1, "visible")
			expect.truthy(r:GetPart("Torso"):IsDescendantOf(workspace))
			local before = r:GetPart("ForearmR").Position
			r:Play("Heavy", { Fade = 0 })
			r:Step(0.2)
			expect.truthy((r:GetPart("ForearmR").Position - before).Magnitude > 0.1, "it moves")
			r:Destroy()
		end)
		MeshRobots.Load = load
		expect.truthy(ok, tostring(err))
	end)

	t.test("bodies can be made ready ahead of time", function()
		if not MeshRobots.Supported() then
			return
		end
		MeshRobots.Preload({ "Magpie", "NoSuchRobot", "Ronin" })
		local limit = os.clock() + 4
		while not (MeshRobots.Get("Magpie") and MeshRobots.Get("Ronin")) and os.clock() < limit do
			task.wait()
		end
		expect.truthy(MeshRobots.Get("Magpie") ~= nil and MeshRobots.Get("Ronin") ~= nil)
		expect.equal(MeshRobots.Get("NoSuchRobot"), nil)
		expect.truthy(MeshRobots.Load("Magpie") ~= nil)
	end)

	t.test("switched off, robots keep their original look", function()
		MeshRobots.Enabled = false
		local ok, r = pcall(rig, "BlockBoss")
		MeshRobots.Enabled = true
		expect.truthy(ok)
		expect.equal(meshes(r), 0)
		expect.truthy(r:GetPart("Torso").Transparency < 1)
		r:Destroy()
	end)
end
