-- Modelled bodies (Shared.Combat.MeshRobots): the packed data is sound, fits the ordinary combat rig and its
-- animations, and robots without a body (or with the feature off) look as they always did.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local EncodingService = game:GetService("EncodingService")
	local Combat = ReplicatedStorage.Shared.Combat
	local MeshRobots = require(Combat.MeshRobots) :: any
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

	for _, module in Combat.MeshRobots:GetChildren() do
		local id = module.Name
		local source = (require :: any)(module)

		t.test(id .. ": belongs to a character and keeps to the budget", function()
			expect.truthy(Characters.Get(id) ~= nil, id)
			expect.truthy(source.Triangles <= 14000, "triangles " .. source.Triangles)
			expect.truthy(#source.Meshes <= 44, "meshes " .. #source.Meshes)
			expect.truthy(#source.Data < 199000)
		end)

		t.test(id .. ": fits the combat rig, feet on the ground", function()
			local lowest = math.huge
			for name in JOINTS do
				expect.truthy(typeof(source.Joints[name]) == "Vector3", name)
			end
			for _, leg in { "Hips", "ThighL", "ShinL" } do -- leg lengths belong to the animations
				expect.near(source.Joints[leg].Y, JOINTS[leg].Joint[2], 1e-3)
			end
			for _, m in source.Meshes do
				expect.truthy(JOINTS[m.Joint] ~= nil, m.Joint)
				if m.Joint == "ShinL" then
					lowest = math.min(lowest, m.Centre.Y - m.Size.Y / 2)
				end
			end
			expect.near(lowest, -1.2, 0.02)
		end)

		t.test(id .. ": every mesh unpacks to whole triangles", function()
			local data = EncodingService:DecompressBuffer(EncodingService:Base64Decode(buffer.fromstring(source.Data)), Enum.CompressionAlgorithm.Zstd)
			local total = 0
			for _, m in source.Meshes do
				local verts, normals, colors, faces = MeshRobots.Decode(data, m.At)
				total += #faces
				for _, f in faces do
					if not (verts[f[1]] and verts[f[2]] and verts[f[3]] and normals[f[4]] and normals[f[5]] and normals[f[6]] and colors[f[7]] and colors[f[8]] and colors[f[9]]) then
						error(m.Joint .. " " .. m.Group .. " points outside its own lists")
					end
				end
			end
			expect.equal(total, source.Triangles)
		end)
	end

	t.test("a modelled robot wears its body on the animated joints", function()
		if not MeshRobots.Supported() then
			return -- this game may not make meshes: covered by the fallback test
		end
		local body = MeshRobots.Load("BlockBoss")
		expect.truthy(body ~= nil)
		local r = rig("BlockBoss")
		r:Play("Jab", { Fade = 0 })
		r:Step(0.1)
		local worn = 0
		for _, part in r.Model:GetChildren() do
			if part:IsA("MeshPart") then
				worn += 1
				expect.truthy(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, part.Name)
			end
		end
		expect.equal(worn, #body.Pieces)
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

	t.test("switched off, or without a body, robots keep their original look", function()
		local function meshes(id: string): number
			local r = rig(id)
			local n = 0
			for _, part in r.Model:GetChildren() do
				n += if part:IsA("MeshPart") and string.find(part.Name, "_") then 1 else 0
			end
			local seen = r:GetPart("Torso").Transparency < 1
			r:Destroy()
			expect.truthy(seen, id .. " shows its own body")
			return n
		end
		expect.equal(meshes("SparringUnit"), 0)
		MeshRobots.Enabled = false
		local ok, result = pcall(meshes, "BlockBoss")
		MeshRobots.Enabled = true
		expect.equal(ok and result, 0)
	end)
end
