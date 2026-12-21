-- Person 3's world from the 2026-12-18 feature list: one compact floor, ten watch-only rings, nothing
-- overlapping, fight screens, spectators, the giant tree's daily gift, and the movement speed check.
-- The world is built into folders outside the DataModel, so the running place is never touched.
return function(t)
	local expect = t.expect
	local ServerStorage = game:GetService("ServerStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local CollectionService = game:GetService("CollectionService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local builderModule = ServerStorage:FindFirstChild("WorldBuilder")
	if not builderModule then
		t.test("WorldBuilder is in ServerStorage (skipped: not in this place)", function() end)
	else
		local WB = require(builderModule) :: any
		local world = Instance.new("Folder")
		world.Name = "TestWorld"
		local lib = Instance.new("Folder")
		lib.Name = "TestDecor"
		WB.BuildInto(world, lib)

		local function tagged(root: Instance, tag: string): { Instance }
			local out = {}
			for _, d in root:GetDescendants() do
				if CollectionService:HasTag(d, tag) then
					table.insert(out, d)
				end
			end
			return out
		end

		t.test("ten rings with ids 1-10, each with both corner markers", function()
			local rings = tagged(world, "CombatRing")
			expect.equal(#rings, 10)
			local seen = {}
			for _, ring in rings do
				local id = ring:GetAttribute("RingId")
				expect.truthy(type(id) == "number" and id >= 1 and id <= 10 and not seen[id], "ring id " .. tostring(id))
				seen[id] = true
				local markers = {}
				for _, d in ring:GetDescendants() do
					local m = d:GetAttribute("ArenaMarker")
					if m then
						markers[m] = true
					end
				end
				expect.truthy(markers.RedCorner and markers.BlueCorner, "markers in ring " .. id)
				expect.truthy(type(ring:GetAttribute("WatchRadius")) == "number", "watch radius")
			end
		end)

		t.test("rings are for watching only: four tall solid invisible walls round each", function()
			for _, ring in tagged(world, "CombatRing") do
				local walls = 0
				for _, d in ring:GetChildren() do
					if d.Name == "Blocker" and d:IsA("BasePart") then
						walls += 1
						expect.truthy(d.CanCollide and d.Transparency == 1 and d.Size.Y >= 20, "blocker " .. d:GetFullName())
					end
				end
				expect.equal(walls, 4)
			end
		end)

		t.test("rings never overlap each other's watch areas", function()
			local rings = tagged(world, "CombatRing")
			for i = 1, #rings do
				for j = i + 1, #rings do
					local a, b = rings[i] :: Model, rings[j] :: Model
					local d = (a:GetPivot().Position - b:GetPivot().Position).Magnitude
					expect.truthy(d > a:GetAttribute("WatchRadius") + b:GetAttribute("WatchRadius"), "watch areas apart")
				end
			end
		end)

		t.test("one connected floor: no bridge or separate arena", function()
			expect.equal(world:FindFirstChild("ArenaBridge"), nil)
			expect.equal(world:FindFirstChild("Arena"), nil)
			local floors = 0
			for _, d in world.Ground:GetChildren() do
				if d.Name == "Floor" then
					floors += 1
				end
			end
			expect.equal(floors, 1)
		end)

		t.test("nothing sits inside anything else, with or without each season's decorations", function()
			local found = WB.FindOverlaps({ world })
			assert(#found == 0, "overlaps:\n" .. table.concat(found, "\n"))
			for _, set in lib:GetChildren() do
				local withSet = WB.FindOverlaps({ world, set })
				assert(#withSet == 0, set.Name .. " overlaps:\n" .. table.concat(withSet, "\n"))
			end
		end)

		t.test("the overlap check finds two boxes inside each other and ignores touching ones", function()
			local root = Instance.new("Folder")
			local function box(name: string, pos: Vector3)
				local m = Instance.new("Model")
				m.Name = name
				local p = Instance.new("Part")
				p.Size = Vector3.new(4, 4, 4)
				p.CFrame = CFrame.new(pos)
				p.Parent = m
				m.Parent = root
			end
			box("A", Vector3.zero)
			box("B", Vector3.new(4, 0, 0)) -- touching A
			box("C", Vector3.new(0, 0, 2)) -- inside A
			local found = WB.FindOverlaps({ root })
			expect.equal(#found, 1)
			root:Destroy()
		end)

		t.test("a scoreboard for every ring and two billboards", function()
			local screens = tagged(world, "FightScreen")
			local rings, boards = {}, 0
			for _, s in screens do
				if s:GetAttribute("RingId") then
					rings[s:GetAttribute("RingId")] = true
				elseif s:GetAttribute("Billboard") then
					boards += 1
				end
			end
			for i = 1, 10 do
				expect.truthy(rings[i], "scoreboard for ring " .. i)
			end
			expect.equal(boards, 2)
		end)

		t.test("spectator robots belong to a ring and stand on their own spots", function()
			local fans = tagged(world, "Spectator")
			expect.truthy(#fans >= 50, "spectators: " .. #fans)
			for _, fan in fans do
				expect.truthy(type(fan:GetAttribute("RingId")) == "number" and (fan :: Model).PrimaryPart ~= nil, fan:GetFullName())
			end
		end)

		t.test("every prompt opens a screen the UI has, and the giant tree's gift opens Daily", function()
			local known = { Robots = true, Craft = true, Fight = true, Collection = true, Events = true, Daily = true, Settings = true }
			local daily = false
			for _, root in { world, lib } do
				for _, d in root:GetDescendants() do
					if d:IsA("ProximityPrompt") then
						local screen = d:GetAttribute("OpensScreen")
						if screen ~= nil then
							expect.truthy(known[screen], "prompt opens " .. tostring(screen))
						end
						if screen == "Daily" then
							daily = true
							expect.truthy(d:FindFirstAncestor("Winter") ~= nil, "the daily gift is in the Winter set")
						end
					end
				end
			end
			expect.truthy(daily, "daily gift prompt")
			local tree = lib.Winter:FindFirstChild("GiantTree")
			expect.truthy(tree ~= nil, "giant tree")
			local pos = (tree :: Model):GetBoundingBox().Position
			expect.truthy(Vector3.new(pos.X, 0, pos.Z).Magnitude < 40, "near the middle")
		end)

		world:Destroy()
		lib:Destroy()
	end

	---------------------------------------------------------------- Movement
	local Movement = require(ReplicatedStorage.Config.World.Movement)
	local guardModule = ServerScriptService:FindFirstChild("Services") and ServerScriptService.Services:FindFirstChild("MovementGuard")
	if guardModule then
		local Guard = require(guardModule) :: any
		t.test("walking a little faster, sprint faster, and the check allows both", function()
			expect.truthy(Movement.WalkSpeed > 16 and Movement.SprintSpeed > Movement.WalkSpeed, "speeds")
			expect.truthy(Movement.MaxSpeed > Movement.SprintSpeed, "room for lag")
			local strikes, back = Guard.Step(Vector3.zero, Vector3.new(Movement.SprintSpeed * 0.5, 0, 0), 0.5, 0)
			expect.equal(strikes, 0)
			expect.equal(back, false)
		end)
		t.test("falling fast is fine; only moving across the floor counts", function()
			local strikes, back = Guard.Step(Vector3.zero, Vector3.new(0, -200, 0), 0.5, 1)
			expect.equal(strikes, 0)
			expect.equal(back, false)
		end)
		t.test("too fast twice in a row puts the player back", function()
			local far = Vector3.new(Movement.MaxSpeed, 0, 0) -- twice the limit over half a second
			local strikes, back = Guard.Step(Vector3.zero, far, 0.5, 0)
			expect.equal(strikes, 1)
			expect.equal(back, false)
			strikes, back = Guard.Step(Vector3.zero, far, 0.5, strikes)
			expect.equal(back, true)
		end)
	end
end
