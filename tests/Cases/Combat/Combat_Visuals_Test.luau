-- Blender-exported animation data and the robot rig built from it.
return function(t)
	local Shared = game:GetService("ReplicatedStorage").Shared.Combat
	local Data = require(Shared.RobotAnimations)
	local RobotRig = require(Shared.RobotRig)
	local expect = t.expect

	local REQUIRED = { "Idle", "Walk", "Jab", "Cross", "Heavy", "Titan", "Dodge", "Block", "Hit", "Stagger", "KO", "Victory", "Defeat", "Charge" }

	t.test("every combat animation is exported, keyed for every part, with unit rotations", function()
		local names = {}
		for _, p in Data.Parts do names[p.Name] = true end
		for _, id in REQUIRED do
			local anim = Data.Animations[id]
			expect.truthy(anim ~= nil)
			local n = #anim.Times
			expect.truthy(n >= 2); expect.equal(#anim.Root, n)
			for i = 2, n do expect.truthy(anim.Times[i] > anim.Times[i - 1]) end
			for name in names do
				local keys = anim.Tracks[name]
				expect.equal(#keys, n)
				for _, q in keys do expect.near(q[1] ^ 2 + q[2] ^ 2 + q[3] ^ 2 + q[4] ^ 2, 1, 1e-3) end
			end
		end
	end)
	t.test("loops and held poses are set right", function()
		for _, id in { "Idle", "Walk", "Victory" } do expect.truthy(Data.Animations[id].Loop) end
		for _, id in { "Jab", "KO", "Defeat", "Titan" } do expect.falsy(Data.Animations[id].Loop) end
	end)
	t.test("parts are listed parents first, and every decoration has a real parent", function()
		local seen = {}
		for _, p in Data.Parts do
			if p.Parent then expect.truthy(seen[p.Parent]) end
			seen[p.Name] = true
		end
		for _, d in Data.Decor do expect.truthy(seen[d.Parent]) end
	end)
	t.test("the rig builds one part per body part and decoration, plays everything and cleans up", function()
		local rig = RobotRig.new({ Shell = { Rarity = "Epic" }, Wiring = { Rarity = "Rare" } }, { Parent = workspace })
		expect.equal(#rig.Model:GetChildren(), #Data.Parts + #Data.Decor)
		expect.truthy(rig:GetPart("Shell") == nil and rig:GetPart("Torso") ~= nil)
		for _, id in REQUIRED do
			rig:Play(id)
			for _ = 1, 20 do rig:Step(1 / 15) end
		end
		expect.equal(rig:Playing(), "Idle") -- the last one-shot (Charge) has returned to Idle
		rig:Play("KO"); for _ = 1, 60 do rig:Step(1 / 15) end
		expect.equal(rig:Playing(), "KO") -- held
		local model = rig.Model
		rig:Destroy()
		expect.equal(model.Parent, nil)
	end)
	t.test("rarity shows on the robot: the Shell takes the shell component's rarity colour", function()
		local common = RobotRig.new({ Shell = { Rarity = "Common" } }, { Parent = workspace })
		local epic = RobotRig.new({ Shell = { Rarity = "Epic" } }, { Parent = workspace })
		expect.truthy(common.Model.ChestPlate.Color ~= epic.Model.ChestPlate.Color)
		local tinted = RobotRig.new(nil, { Tint = Color3.new(1, 0, 0), Parent = workspace })
		expect.equal(tinted.Model.ChestPlate.Color, Color3.new(1, 0, 0))
		common:Destroy(); epic:Destroy(); tinted:Destroy()
	end)
end
