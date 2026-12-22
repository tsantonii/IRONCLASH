-- How the cosmetics look: every id has a motion of the right kind, every special knock-out and victory scene has
-- effects that build, run and clean up, and the shops around the plaza have their own dressing.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Cosmetics = require(ReplicatedStorage.Config.Cosmetics) :: any
	local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any
	local Combat = ReplicatedStorage.Shared.Combat
	local RobotRig = require(Combat.RobotRig) :: any
	local CutsceneFx = require(Combat.CutsceneFx) :: any

	t.test("every cosmetic has its own motion, and unknown ids fall back to the classic ones", function()
		for id, entry in Cosmetics.List do
			if entry.Kind == "Emote" then
				expect.truthy(RobotRig.Animations[id] ~= nil, id)
			elseif entry.Kind == "KO" and id ~= "KO_Classic" then
				expect.equal(CutsceneFx.KoAnim(id), id)
			elseif entry.Kind == "Victory" then
				expect.equal(CutsceneFx.VictoryAnim(id), id)
			end
		end
		for _, bad in { "nope", 5, "Emote_Dab", false } do
			expect.equal(CutsceneFx.KoAnim(bad), "KO")
			expect.equal(CutsceneFx.VictoryAnim(bad), "Victory")
		end
		expect.equal(CutsceneFx.KoAnim(nil), "KO")
	end)

	t.test("the knock-out and the victory scene fit in the time after a fight", function()
		local battle = CombatConfig.Battle
		local scene = battle.OutroSeconds - battle.KoSeconds
		expect.truthy(scene >= 4.5 and scene <= 5.5, "about five seconds: " .. scene)
		for id, entry in Cosmetics.List do
			if entry.Kind == "Victory" then
				expect.truthy(RobotRig.Length(id) <= 5.01, id .. " " .. RobotRig.Length(id))
			end
		end
	end)

	t.test("every special scene builds, runs to the end and cleans up", function()
		for id, entry in Cosmetics.List do
			if entry.Kind == "Emote" or id == "KO_Classic" then
				expect.equal(CutsceneFx.new(id, {}), nil)
				continue
			end
			local folder = Instance.new("Folder")
			local rig = RobotRig.new(nil, { Scale = 1, Parent = folder })
			rig:SetBase(CFrame.new(0, 10, 0))
			rig:Play(if entry.Kind == "KO" then CutsceneFx.KoAnim(id) else CutsceneFx.VictoryAnim(id), { Fade = 0 })
			local scene = CutsceneFx.new(id, { Parent = folder, Rig = rig, Calm = true })
			expect.truthy(scene ~= nil, id .. " has effects")
			for _ = 1, 65 do
				rig:Step(0.1)
				scene:Step(0.1)
				if entry.Kind == "Victory" then
					local angle, distance, height = scene:Camera()
					expect.truthy(angle ~= nil and distance > 5 and height ~= nil, id .. " camera")
				end
			end
			expect.equal(rig:IsDown(), entry.Kind == "KO")
			expect.truthy(#scene.Folder:GetDescendants() < 400, id .. " stays light")
			scene:Destroy()
			expect.equal(folder:FindFirstChild("Cutscene"), nil)
			rig:Destroy()
			folder:Destroy()
		end
	end)

	local builder = ServerStorage:FindFirstChild("WorldBuilder")
	if builder then
		t.test("every shop is dressed for what it does", function()
			local world, lib = Instance.new("Folder"), Instance.new("Folder")
			;(require(builder) :: any).BuildInto(world, lib)
			local signature = {
				FightClub = "PunchBag", UpgradeStation = "Workbench", CollectionHall = "BookCover", EventBoard = "Calendar", TradingPlaza = "ScaleBeam",
				InspectionBay = "Turntable", AssemblyStation = "Conveyor", ComponentStorage = "ForkliftBody", CraftStation = "Anvil",
			}
			for name, prop in signature do
				local shop = world:FindFirstChild(name, true)
				expect.truthy(shop ~= nil and shop:FindFirstChild(prop) ~= nil, name .. " has its " .. prop)
			end
			world:Destroy()
			lib:Destroy()
		end)
	end
end
