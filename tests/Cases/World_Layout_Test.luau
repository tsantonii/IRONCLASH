-- Person 3's world: one compact floor with a clear middle, ten watch-only rings, nothing overlapping, flickering or
-- hanging in the air (tests/WorldAudit), fight screens, spectators, the welding stations, and the movement speed check.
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
		local Audit = require(script.Parent.Parent:WaitForChild("WorldAudit")) :: any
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

		t.test("the city stands all round, outside the fence, and is only scenery", function()
			local city = world.Backdrop
			local parts, seen = 0, {}
			for _, d in city:GetDescendants() do
				if not d:IsA("BasePart") then
					continue
				end
				parts += 1
				expect.truthy(not d.CanCollide and not d.CanQuery and not d.CastShadow, d.Name .. " is scenery")
				if d.Name ~= "CityGround" then
					local flat = d.Position * Vector3.new(1, 0, 1)
					local near = d.Size.X / 2 * math.abs(d.CFrame.RightVector:Dot(flat.Unit)) + d.Size.Y / 2 * math.abs(d.CFrame.UpVector:Dot(flat.Unit)) + d.Size.Z / 2 * math.abs(d.CFrame.LookVector:Dot(flat.Unit))
					expect.truthy(flat.Magnitude - near > WB.Layout.FenceRadius, d.Name .. " is outside the fence")
				end
				if d.Name == "Building" then
					seen[math.floor(math.deg(math.atan2(d.Position.Z, d.Position.X)) % 360 / 15)] = true
				end
			end
			expect.truthy(parts > 400 and parts < 1300, parts .. " parts")
			for i = 0, 23 do
				expect.truthy(seen[i], "a building towards " .. i * 15 .. " degrees")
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

		t.test("no snow sticks into a screen", function()
			local boards = tagged(world, "FightScreen")
			expect.equal(#boards, 14)
			local snow = 0
			for _, d in lib:GetDescendants() do
				if d:IsA("BasePart") and d.Material == Enum.Material.Snow then
					snow += 1
					for _, b in boards do
						expect.falsy(Audit.PartsMeet(b, d, 0), d.Name .. " touches " .. b:GetFullName())
					end
				end
			end
			expect.truthy(snow > 100, "snow found")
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

		t.test("a screen for every ring and four flying ones, evenly spaced and off the ground", function()
			local screens = tagged(world, "FightScreen")
			local rings, boards, angles = {}, 0, {}
			for _, s in screens do
				if s:GetAttribute("RingId") then
					rings[s:GetAttribute("RingId")] = true
				elseif s:GetAttribute("Billboard") then
					boards += 1
					local m = s.Parent :: Model
					table.insert(angles, math.deg(math.atan2(s.Position.Z, s.Position.X)))
					local blades = 0
					for _, p in m:GetChildren() do
						if p:IsA("BasePart") then
							expect.truthy(p.Position.Y > 18, p.Name .. " hangs low")
							if p:GetAttribute("Spin") then blades += 1 end
						end
					end
					expect.equal(blades, 8)
				end
			end
			for i = 1, 10 do
				expect.truthy(rings[i], "screen for ring " .. i)
			end
			expect.equal(boards, 4)
			table.sort(angles)
			for i = 2, 4 do expect.near(angles[i] - angles[i - 1], 90, 0.5) end
		end)

		t.test("spectator robots belong to a ring and stand on their own spots", function()
			local fans = tagged(world, "Spectator")
			expect.truthy(#fans >= 50, "spectators: " .. #fans)
			for _, fan in fans do
				expect.truthy(type(fan:GetAttribute("RingId")) == "number" and (fan :: Model).PrimaryPart ~= nil, fan:GetFullName())
			end
		end)

		t.test("the world has no shops or prompts of its own: every screen opens from the HUD", function()
			for _, name in { "Stations", "Props", "Detail", "Podium", "Lamps" } do
				expect.equal(world:FindFirstChild(name), nil)
			end
			expect.equal(#tagged(world, "ChampionStatue") + #tagged(world, "PartsShop"), 0)
			for _, root in { world, lib } do
				for _, d in root:GetDescendants() do
					expect.falsy(d:IsA("ProximityPrompt"), d:GetFullName())
				end
			end
		end)

		-- Everything a player could bump into, as seen from above the floor.
		local function solids(roots: { Instance }): { BasePart }
			local out = {}
			for _, root in roots do
				for _, d in root:GetDescendants() do
					if d:IsA("BasePart") and (d.CanCollide or d.Transparency < 0.95) and d.Name ~= "SnowField" then
						table.insert(out, d)
					end
				end
			end
			return out
		end

		t.test("the middle is flat and clear, and nothing stands between the spawn, the stations and the rings", function()
			local L = WB.Layout
			-- A stamp the size of a player, moved over the inner floor, up to the stations.
			local probe = Instance.new("Part")
			local all = solids({ world, lib.Winter, lib.Halloween })
			for r = 0, L.WeldRadius - 7, 3 do
				for a = 0, 345, 15 do
					probe.Size = Vector3.new(4, 5, 4)
					local at = CFrame.Angles(0, math.rad(a), 0) * CFrame.new(r, L.Ground + 0.5 + 2.6, 0)
					probe.CFrame = CFrame.new(at.Position)
					for _, p in all do
						if (p.Position - at.Position).Magnitude < p.Size.Magnitude / 2 + 6 then
							expect.falsy(Audit.PartsMeet(probe, p, 0), p:GetFullName() .. " stands in the middle")
						end
					end
				end
			end
			-- Straight lines at eye height: from the spawn to each station, and from the middle to each ring.
			local eye = Vector3.new(L.Spawn.X, L.Ground + 5, L.Spawn.Z)
			local function clear(from: Vector3, to: Vector3, what: string)
				probe.Size = Vector3.new(0.4, 0.4, (to - from).Magnitude)
				probe.CFrame = CFrame.lookAt((from + to) / 2, to)
				for _, p in all do
					if p.Name ~= "Floor" and p.Transparency < 0.95 then
						expect.falsy(Audit.PartsMeet(probe, p, 0), p:GetFullName() .. " hides " .. what)
					end
				end
			end
			for _, slot in world.WeldSlots:GetChildren() do
				clear(eye, slot.Position * Vector3.new(1, 0, 1) + Vector3.new(0, 4, 0), slot.Name)
			end
			for _, ring in tagged(world, "CombatRing") do
				local pivot = (ring :: Model):GetPivot()
				clear(Vector3.new(0, 6, 0), (pivot * CFrame.new(0, 6, -20)).Position, ring.Name)
			end
			probe:Destroy()
		end)

		-- The four flying screens hang in the air on purpose.
		local flying = {}
		for _, m in world.Billboards:GetChildren() do
			flying[m] = true
		end
		local function audit(what: string, roots: { Instance }, allowed: { [string]: boolean }?)
			local found = Audit.Run(roots, { Flying = flying })
			for kind, list in found do
				local bad = {}
				for _, line in list do
					local name = string.match(line, "%.(%w+) %(") or ""
					if not (allowed and allowed[name]) then
						table.insert(bad, line)
					end
				end
				assert(#bad == 0, what .. ": " .. kind .. " " .. #bad .. "\n" .. table.concat(bad, "\n", 1, math.min(#bad, 12)))
			end
		end

		t.test("part by part: no flickering faces, nothing sunk into another thing, nothing in the air", function()
			audit("plain", { world })
			for _, set in lib:GetChildren() do
				audit(set.Name, { world, set })
			end
		end)

		t.test("part by part: a welding station of every level in its place", function()
			local Weld = require(ReplicatedStorage.Config.Weld) :: any
			local services = ServerScriptService:FindFirstChild("Services")
			local looks = services and services:FindFirstChild("StationLooks")
			if not looks then
				return
			end
			-- The reactor and the star above the two best stations float on purpose.
			local floats = { Ring = true, ReactorCore = true, ReactorShell = true, StarRay = true }
			local library = Instance.new("Folder")
			WB.BuildWeldLibrary(library)
			local places = world.WeldSlots:GetChildren()
			for first = 1, Weld.MaxLevel, #places do
				local stations = Instance.new("Folder")
				for i, place in places do
					local level = math.min(first + i - 1, Weld.MaxLevel)
					local one = library["WeldStation_" .. Weld.tier(level)]:Clone();
					(require(looks) :: any).Apply(one, level)
					one.Name = "Level" .. level
					one:PivotTo(place.CFrame)
					one.Parent = stations
				end
				audit("stations", { world, lib.Winter, stations }, floats)
				stations:Destroy()
			end
			library:Destroy()
		end)

		t.test("the audit finds each kind of fault", function()
			local root = Instance.new("Folder")
			local function box(name: string, pos: Vector3, size: Vector3, color: Color3)
				local m = Instance.new("Model")
				m.Name = name
				local p = Instance.new("Part")
				p.Size, p.Position, p.Color = size, pos, color
				p.Parent = m
				m.Parent = root
			end
			box("Floor", Vector3.new(0, -0.5, 0), Vector3.new(200, 1, 200), Color3.new(1, 1, 1))
			box("A", Vector3.new(0, 1, 0), Vector3.new(2, 2, 2), Color3.new(1, 0, 0))
			box("B", Vector3.new(1.5, 1, 0), Vector3.new(2, 2, 2), Color3.new(0, 0, 1)) -- in A, and level with it
			box("C", Vector3.new(20, 5, 0), Vector3.new(2, 2, 2), Color3.new(0, 0, 1))
			local found = Audit.Run({ root })
			root:Destroy()
			expect.equal(#found.Sunk, 1)
			expect.truthy(#found.Flicker >= 1, "flicker")
			expect.equal(#found.Floating, 1)
		end)

		t.test("the train runs clear of the city all the way round", function()
			local L = WB.Layout
			local train = tagged(world, "SkyTrain")[1]
			local car = Instance.new("Part")
			car.Size = Vector3.new(17.4, 6.4, 5.4)
			local near = {}
			for _, d in world.Backdrop:GetDescendants() do
				if d:IsA("BasePart") and not d:IsDescendantOf(train) and d.Name ~= "CityGround" then
					local flat = (d.Position * Vector3.new(1, 0, 1)).Magnitude
					if math.abs(flat - L.TrainRadius) < d.Size.Magnitude / 2 + 12 then
						table.insert(near, d)
					end
				end
			end
			for a = 0, 358, 2 do
				car.CFrame = CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, L.TrainHeight + 4.6, L.TrainRadius)
				for _, d in near do
					expect.falsy(Audit.PartsMeet(car, d, 0), "the train hits " .. d.Name .. " at " .. a)
				end
			end
			car:Destroy()
		end)

		t.test("the flying screens never drift into anything", function()
			local others = solids({ world, lib.Winter })
			for m in flying do
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") then
						for _, o in others do
							-- (they move up to 1.6 studs: World/FlyingScreens.Drift)
							if not o:IsDescendantOf(m) and (o.Position - p.Position).Magnitude < (o.Size.Magnitude + p.Size.Magnitude) / 2 + 2 then
								expect.falsy(Audit.PartsMeet(p, o, -1.6), p.Name .. " can touch " .. o:GetFullName())
							end
						end
					end
				end
			end
		end)

		t.test("the giant tree stands at the far side, straight ahead from the spawn", function()
			local tree = lib.Winter:FindFirstChild("GiantTree")
			expect.truthy(tree ~= nil, "giant tree")
			local pos = (tree :: Model):GetPivot().Position
			expect.truthy(math.abs(pos.X) < 0.1 and pos.Z < -WB.Layout.WeldRadius, "behind the stations")
		end)

		t.test("ten welding places round the middle, with room for every station", function()
			local Weld = require(ReplicatedStorage.Config.Weld)
			local slots = {}
			for _, p in world.WeldSlots:GetChildren() do
				local id = p:GetAttribute("WeldSlot")
				expect.equal(slots[id], nil)
				slots[id] = p
			end
			local stations = Instance.new("Folder")
			local library = Instance.new("Folder")
			WB.BuildWeldLibrary(library)
			for i = 1, Weld.Stations do
				local slot = slots[i] :: BasePart
				expect.truthy(slot ~= nil, "slot " .. i)
				local flat = slot.Position * Vector3.new(1, 0, 1)
				expect.truthy(math.abs(flat.Magnitude - WB.Layout.WeldRadius) < 0.1, "on the circle")
				expect.truthy(slot.CFrame.LookVector:Dot(-flat.Unit) > 0.99, "faces the middle")
				for j = 1, i - 1 do
					expect.truthy((slots[j].Position - slot.Position).Magnitude > 9, "room between stations")
				end
				local one = library["WeldStation_4"]:Clone()
				local looks = ServerScriptService:FindFirstChild("Services") and ServerScriptService.Services:FindFirstChild("StationLooks")
				if looks then
					(require(looks) :: any).Apply(one, Weld.MaxLevel) -- the biggest one
				end
				one:PivotTo(slot.CFrame)
				one.Name = "Station" .. i
				one.Parent = stations
			end
			local found = WB.FindOverlaps({ world, lib.Winter, stations })
			stations:Destroy()
			assert(#found == 0, "overlaps:\n" .. table.concat(found, "\n"))
			for tier = 1, 4 do
				local station = library["WeldStation_" .. tier]
				for _, name in { "WeldPoint", "GripR", "GripL" } do
					expect.truthy(station:FindFirstChild(name, true), name .. " in look " .. tier)
				end
			end
			library:Destroy()
		end)

		t.test("glowing trims are dimmed", function()
			for _, d in world:GetDescendants() do
				if d:IsA("BasePart") and d.Material == Enum.Material.Neon and CollectionService:HasTag(d, "WeatherAccent") then
					local glow = d:GetAttribute("Glow")
					expect.truthy(type(glow) == "number" and glow > 0 and glow <= 0.8, d:GetFullName() .. " glow " .. tostring(glow))
				end
			end
		end)

		t.test("a drone's flight round a ring never touches anything", function()
			local DroneCam = require(ReplicatedStorage.Shared.Combat.DroneCam)
			local boxes = {}
			local ring = tagged(world, "CombatRing")[1] :: Model
			local frame = ring:GetPivot() * CFrame.new(0, 3.3, 0)
			for _, d in ring:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 1 then
					table.insert(boxes, d)
				end
			end
			for _, phase in { 0.12, 0.62 } do
				local cam = DroneCam.new(phase)
				for _ = 1, 600 do
					cam:Step(0.1, Vector3.new(0, 4.4, 0))
					local at = frame * cam.Position
					for _, b in boxes do
						local p = b.CFrame:PointToObjectSpace(at)
						local h = b.Size / 2 + Vector3.one * 0.9
						expect.falsy(math.abs(p.X) < h.X and math.abs(p.Y) < h.Y and math.abs(p.Z) < h.Z, "drone hits " .. b.Name)
					end
				end
			end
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
