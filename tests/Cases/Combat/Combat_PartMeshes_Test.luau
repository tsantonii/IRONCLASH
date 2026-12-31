-- Players' modelled robots (Shared.PartMeshes, server PartBodies): every part has a sound model within its budget, any mix
-- and finish makes a whole robot, and nothing but looks is involved.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local EncodingService = game:GetService("EncodingService")
	local Combat = ReplicatedStorage.Shared.Combat
	local ServerCombat = game:GetService("ServerScriptService").Combat
	local MeshRobots = require(Combat.MeshRobots) :: any
	local PartIndex = require(Combat.MeshRobots.PartIndex) :: any
	local PartMeshes = require(ReplicatedStorage.Shared.PartMeshes) :: any
	local BodyLibrary = require(ServerCombat.BodyLibrary) :: any
	local RobotRig = require(Combat.RobotRig) :: any
	local Components = require(ReplicatedStorage.Config.Components) :: any
	local Data = require(Combat.RobotAnimations) :: any

	local JOINTS = {}
	for _, spec in Data.Parts do
		JOINTS[spec.Name] = true
	end
	JOINTS.FootL, JOINTS.FootR = true, true -- the boots, cut from their shins
	local GROUPS = { paint = true, base = true, fixed = true, accent = true, glow = true, ice = true, lit = true, patch = true }
	local LIMIT = { Skeleton = 6500, Systems = 3200, Neuroptics = 1800, Wiring = 5200, Shell = 4600, Frame = 5200, WiringStand = 1000, Extra = 960 } -- (the wounds of FightDamage are the big ones)
	local CATEGORIES = { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" }
	local COUNT = { Skeleton = 18, Systems = 12, Neuroptics = 11, Wiring = 9, Shell = 24 }

	local function set(line: string, more: any?): any
		local looks = {}
		for _, category in CATEGORIES do
			local id = category .. "_" .. line
			looks[category] = { DefinitionId = if PartIndex[id] then id else category .. "_Mk1", Rarity = "Epic", Condition = 90, Seed = 5 }
			for key, value in more or {} do
				looks[category][key] = value
			end
		end
		return looks
	end

	t.test("all 74 parts have a model, and every part in the game does", function()
		local seen = {}
		for id in PartIndex do
			local category = string.match(id, "^(%a+)")
			seen[category] = (seen[category] or 0) + 1
			expect.truthy(ServerCombat.PartBodies:FindFirstChild(id) ~= nil, id)
		end
		for category, count in COUNT do
			expect.equal(seen[category], count)
		end
		for id in Components.Definitions do
			expect.truthy(PartIndex[id] ~= nil, id)
		end
	end)

	for _, category in { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell", "Frame", "WiringStand", "Extra" } do
		t.test(category .. " models are sound and within budget", function()
			for id, own in PartIndex do
				if string.match(id, "^(%a+)") ~= category then
					continue
				end
				expect.truthy(MeshRobots.Finishes[own.Finish] ~= nil, id)
				expect.truthy(typeof(own.Paint) == "Color3" and typeof(own.Base) == "Color3", id)
				if COUNT[category] then
					expect.equal(#own.Anchors, 4)
				end
				for _, section in { "", "_Lite", "_Crack", "_Patch" } do
					local source = BodyLibrary.Get(id .. section)
					if source == nil then
						expect.truthy(section ~= "" and (section ~= "_Lite" or category == "Extra"), id .. section)
						continue
					end
					expect.truthy(source.Triangles > 0 and source.Triangles <= LIMIT[category], `{id}{section}: {source.Triangles} triangles`)
					expect.truthy(#source.Meshes <= 32, `{id}{section}: {#source.Meshes} meshes`)
					expect.truthy(#id + #section <= 32, id)
					local data = EncodingService:DecompressBuffer(source.Data, Enum.CompressionAlgorithm.Zstd)
					local triangles, total = {}, 0
					for i, chunk in source.Chunks do
						local verts, normals, colors, faces = MeshRobots.Decode(data, chunk.At)
						triangles[i] = #faces
						for _, f in faces do
							if not (verts[f[1]] and verts[f[2]] and verts[f[3]] and normals[f[4]] and normals[f[5]] and normals[f[6]] and colors[f[7]] and colors[f[8]] and colors[f[9]]) then
								error(`{id}{section}: chunk {i} points outside its own lists`)
							end
						end
					end
					for _, m in source.Meshes do
						expect.truthy(JOINTS[m.Joint] and GROUPS[m.Group], `{id}{section}: {m.Joint} {m.Group}`)
						for _, use in m.Use do
							total += triangles[math.abs(use)]
						end
					end
					expect.equal(total, source.Triangles)
				end
			end
		end)
	end

	t.test("Systems add nothing that looks like a hand: fists belong to the frame", function()
		for id in PartIndex do
			if string.match(id, "^Systems_") then
				for _, m in BodyLibrary.Get(id).Meshes do
					if string.match(m.Joint, "^Forearm") and (m.Group == "paint" or m.Group == "base" or m.Group == "fixed") then -- crystals and icicles may point further
						expect.truthy(m.Centre.Y - m.Size.Y / 2 > -0.95, `{id}: {m.Joint}_{m.Group} reaches {m.Centre.Y - m.Size.Y / 2}`)
					end
				end
			end
		end
	end)

	t.test("every variant and mutation changes a part, and none throws", function()
		local own = PartIndex.Shell_Apex
		local plain = PartMeshes.style({ DefinitionId = "Shell_Apex", Rarity = "Rare", Condition = 75, Seed = 1 }, own)
		for kind, list in { Variant = PartMeshes.Variants, Mutation = PartMeshes.Mutations } do
			for name in list do
				local s = PartMeshes.style({ DefinitionId = "Shell_Apex", Rarity = "Rare", Condition = 75, Seed = 1, [kind] = name }, own)
				local more = 0
				more += if s.Groups.paint.Color ~= plain.Groups.paint.Color then 1 else 0
				more += if s.Groups.paint.Material ~= plain.Groups.paint.Material then 1 else 0
				more += if math.abs(s.Groups.paint.Reflectance - plain.Groups.paint.Reflectance) > 0.02 then 1 else 0
				more += if s.Glow ~= plain.Glow then 1 else 0
				more += (if s.Crack then 1 else 0) + (if s.Patch then 1 else 0) + #s.Grow + (if s.Prism then 1 else 0)
				expect.truthy(more >= 2, name .. " is more than a new colour")
				for _, g in s.Grow do
					expect.truthy(PartIndex["Extra_" .. g.Kind] ~= nil, g.Kind)
				end
			end
		end
	end)

	t.test("a part nobody modelled uses its category's plain one; nonsense makes nothing", function()
		expect.equal(PartMeshes.request({ Shell = { DefinitionId = "NoSuchPart" } }, false), nil)
		expect.equal(PartMeshes.request({}, false), nil)
		expect.equal(BodyLibrary.Get("Shell_Mk1_Full"), nil)
		expect.equal(BodyLibrary.Get("Shell_Mk1_Nope"), nil)
		expect.equal(BodyLibrary.Get("Nope_Lite"), nil)
	end)

	local function wear(looks: any, options: any?): any
		local request = PartMeshes.request(looks, options ~= nil and options.Detail ~= nil)
		expect.truthy(PartMeshes.load(request))
		local more = { Scale = 1, Parent = workspace, Direct = true }
		for key, value in options or {} do
			more[key] = value
		end
		return RobotRig.new(looks, more), request
	end

	t.test("a player's robot wears its parts on the animated joints", function()
		if not MeshRobots.Supported() then
			return
		end
		local r = wear(set("Apex", { Variant = "Frozen" }))
		local meshes = 0
		for _, part in r.Model:GetDescendants() do
			if part:IsA("BasePart") then
				meshes += if part:IsA("MeshPart") then 1 else 0
				expect.truthy(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch, part.Name)
			end
		end
		expect.truthy(meshes > 60 and meshes < 260, "meshes " .. meshes)
		expect.equal(r:GetPart("Torso").Transparency, 1)
		local fist = r.Model:FindFirstChild("ForearmL_fixed") :: BasePart
		r:Step(0.1)
		local before = fist.Position
		r:Play("Jab", { Fade = 0 })
		r:Step(0.15)
		expect.truthy((fist.Position - before).Magnitude > 0.05, "the fist moves with the punch")
		r:Destroy()
	end)

	t.test("a robot that has moved already keeps moving when its parts arrive", function()
		if not MeshRobots.Supported() then
			return
		end
		task.wait(0.6)
		MeshRobots.Clear()
		for _, line in { "Mk1", "Bastion", "Ivy" } do -- looks built from blocks have more or fewer pieces than the models
			local r = RobotRig.new(set(line, { Variant = "Infernal" }), { Scale = 1, Parent = workspace, Detail = 0.8 })
			r:Step(0.1)
			expect.truthy(r.Model:FindFirstChildWhichIsA("MeshPart") == nil, "blocks first")
			local stop = os.clock() + 8
			while r.Model:FindFirstChildWhichIsA("MeshPart") == nil and os.clock() < stop do
				task.wait()
			end
			r:SetBase(CFrame.new(500, 0, 0))
			r:Step(0.1)
			for _, part in r.Model:GetChildren() do
				expect.truthy(not part:IsA("BasePart") or (part.Position - Vector3.new(500, 3, 0)).Magnitude < 8, line .. " " .. part.Name)
			end
			r:Destroy()
		end
	end)

	t.test("random mixes with random finishes: whole robots, no part far from its joint", function()
		if not MeshRobots.Supported() then
			return
		end
		local random = Random.new(12)
		local byCategory, finishes = {}, {}
		for id in PartIndex do
			local category = string.match(id, "^(%a+)")
			byCategory[category] = byCategory[category] or {}
			table.insert(byCategory[category], id)
		end
		for kind, list in { Variant = PartMeshes.Variants, Mutation = PartMeshes.Mutations } do
			for name in list do
				table.insert(finishes, { kind, name })
			end
		end
		for _ = 1, 10 do
			local looks = {}
			for _, category in CATEGORIES do
				local ids, finish = byCategory[category], finishes[random:NextInteger(1, #finishes)]
				looks[category] = { DefinitionId = ids[random:NextInteger(1, #ids)], Rarity = "Rare", Condition = random:NextInteger(1, 100), Seed = random:NextInteger(1, 999), [finish[1]] = finish[2] }
			end
			local request = PartMeshes.request(looks, true)
			expect.truthy(PartMeshes.load(request))
			local joints = {}
			for _, piece in PartMeshes.pieces(request) do
				joints[piece.Joint] = true
				expect.truthy(JOINTS[piece.Joint], piece.Joint)
				expect.truthy(piece.Offset.Position.Magnitude < 3.4, piece.Joint .. " " .. piece.Offset.Position.Magnitude)
				piece.Part:Destroy()
			end
			for joint in JOINTS do
				expect.truthy(joints[joint], joint)
			end
		end
	end)

	t.test("in a picture a player's robot waits for its parts, then shows them", function()
		if not MeshRobots.Supported() then
			return
		end
		task.wait(0.6) -- the loader lets go of what earlier tests asked for
		MeshRobots.Clear()
		expect.equal(MeshRobots.Get("Shell_Bastion"), nil)
		local view = Instance.new("ViewportFrame")
		view.Parent = ReplicatedStorage
		local r = RobotRig.new(set("Bastion"), { Scale = 1, Parent = view, Direct = true, Wait = true })
		expect.equal(r.Ready, false)
		local limit = os.clock() + 8
		while not r.Ready and os.clock() < limit do
			task.wait()
		end
		expect.equal(r.Ready, true)
		expect.truthy(r.Model:FindFirstChildWhichIsA("MeshPart") ~= nil)
		r:Destroy()
		view:Destroy()
	end)

	t.test("parts that no robot wears any more leave when room is needed", function()
		if not MeshRobots.Supported() then
			return
		end
		local r = wear(set("Vector"), { Detail = 0.5 })
		expect.truthy(MeshRobots.Get("Shell_Vector_Lite").Users >= 1)
		task.wait(0.7) -- the loader lets go of them
		MeshRobots.Clear()
		expect.truthy(MeshRobots.Get("Shell_Vector_Lite") ~= nil, "worn")
		r:Destroy()
		task.wait()
		local limit = MeshRobots.Limit
		MeshRobots.Limit = 200
		local patch = MeshRobots.Load("Systems_Omega_Patch")
		local gone = MeshRobots.Get("Shell_Vector_Lite") == nil
		local again = MeshRobots.Load("Shell_Vector_Lite", nil, true)
		MeshRobots.Limit = limit -- before anything can fail: every later test needs the room
		expect.truthy(patch ~= nil, "fits once the others are gone")
		expect.truthy(gone, "the others left")
		expect.equal(again, nil)
	end)

	t.test("when room runs short a humble robot gives way, and a full model becomes a light one", function()
		if not MeshRobots.Supported() then
			return
		end
		task.wait(0.6)
		MeshRobots.Clear()
		local limit, hooks = MeshRobots.Limit, MeshRobots.OnShort
		local humble = wear(set("Solar"), { Detail = 0.5, Humble = true })
		task.wait(0.6)
		MeshRobots.Limit = 11000 -- a light robot and most of another, never a full one
		local asked = 0
		MeshRobots.OnShort = { function(): boolean -- (the real ones belong to the lobby)
			asked += 1
			if asked == 1 then
				humble:Destroy()
			end
			return asked == 1
		end }
		local r = RobotRig.new(set("Bastion"), { Scale = 1, Parent = workspace, Direct = true })
		local stop = os.clock() + 8
		while r.Model:FindFirstChildWhichIsA("MeshPart") == nil and not r.Short and os.clock() < stop do
			task.wait()
		end
		MeshRobots.Limit, MeshRobots.OnShort = limit, hooks
		expect.truthy(asked >= 1, "asked")
		expect.truthy(r.Model:FindFirstChildWhichIsA("MeshPart") ~= nil, "dressed")
		expect.truthy(MeshRobots.Get("Shell_Bastion_Lite") ~= nil, "light")
		r:Destroy()
	end)

	t.test("switched off, players' robots keep the look built from blocks", function()
		MeshRobots.Enabled = false
		local ok, r = pcall(RobotRig.new, set("Apex"), { Scale = 1, Parent = workspace, Direct = true, Wait = true })
		MeshRobots.Enabled = true
		expect.truthy(ok)
		expect.equal(r.Ready, true)
		expect.equal(r.Model:FindFirstChildWhichIsA("MeshPart"), nil)
		r:Destroy()
	end)
end
