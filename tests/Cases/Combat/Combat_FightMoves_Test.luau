--!strict
-- The fight moves made in Blender, which finish a fight gets, and how a robot falls apart. (Shared.Combat)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Combat = ReplicatedStorage.Shared.Combat
local RobotRig = require(Combat.RobotRig) :: any
local FightChoreography = require(Combat.FightChoreography) :: any
local FightDamage = require(Combat.FightDamage) :: any
local CutsceneFx = require(Combat.CutsceneFx) :: any
require(Combat.BossScenes)
local CombatConfig = require(ReplicatedStorage.Config.CombatConfig) :: any

local BOSSES = { "DrillSergeant", "BlockBoss", "ArenaWarden", "IronRegent", "OmegaBreaker", "TheChampion", "LadyLodestone", "TheRingmaster", "JadeEmperor", "TyrantRex", "BlackSun", "IroncladZero" }

return function(t: any)
	local expect = t.expect
	t.test("the blows still land when they always did, and take as long", function()
		local strike = { Jab = 4 / 30, Cross = 5 / 30, Heavy = 12 / 30, Titan = 16 / 30 }
		local length = { Jab = 0.3667, Cross = 0.4, Heavy = 0.7333, Titan = 1, Dodge = 0.4667, Block = 0.4333, Hit = 0.3, Stagger = 0.6 }
		for name, at in strike do
			expect.truthy(math.abs(RobotRig.Strikes[name] - at) < 0.002, name .. " lands at " .. RobotRig.Strikes[name])
		end
		for name, seconds in length do
			expect.truthy(math.abs(RobotRig.Length(name) - seconds) < 0.01, name .. " takes " .. RobotRig.Length(name))
		end
	end)

	t.test("the finish fits in the time the server gives it", function()
		local total = FightChoreography.KoSeconds + FightChoreography.WinSeconds
		expect.truthy(total <= CombatConfig.Battle.OutroSeconds + 0.1, "takes " .. total)
	end)

	t.test("every way to end a fight exists, and the same fight always ends the same way", function()
		for _, swing in { "Jab", "JabHook", "CrossUppercut", "Heavy", "HeavySpin", "HeavyKick", "Titan", "Burn", "JabClaw", "Odd" } do
			for i = 1, 24 do
				local o = { Swing = swing, Heavy = i % 2 == 0, Own = i % 3 == 0, Seed = "b" .. i }
				local clip = FightChoreography.Ko(o)
				expect.truthy(RobotRig.Animations[clip] and RobotRig.Animations[clip].Down, swing .. " -> " .. clip)
				expect.equal(FightChoreography.Ko(o), clip)
				expect.truthy(RobotRig.Animations[FightChoreography.Win({ Seed = "b" .. i })])
			end
		end
		expect.equal(FightChoreography.Ko({ Look = "KO_Timber", Own = true, Boss = true, Seed = "x" }), "KO_Timber")
		expect.equal(FightChoreography.Ko({ Own = true, Boss = true, Swing = "Jab", Seed = "x" }), "KO")
		expect.equal(FightChoreography.Ko({ Look = "Nothing", Seed = "x" }), "KO")
		expect.equal(FightChoreography.Win({ Look = "Win_Disco", Seed = "x" }), "Win_Disco")
	end)

	t.test("every boss has a knock-out and a victory of its own, with scenery that cleans up", function()
		local folder = Instance.new("Folder")
		for _, id in BOSSES do
			local rig = RobotRig.new({ Character = id }, { Parent = folder, Detail = 0.5 })
			expect.equal(rig:ClipOf("KO"), id .. "_KO")
			expect.equal(FightChoreography.Win({ Character = id, Seed = "x" }), id .. "_Win")
			for _, kind in { "_KO", "_Win" } do
				local scene = CutsceneFx.new(id .. kind, { Parent = folder, Rig = rig })
				expect.truthy(scene, id .. kind)
				for _ = 1, 45 do
					scene:Step(0.1)
					scene:Camera()
				end
				scene:Destroy()
			end
			rig:Destroy()
		end
		expect.equal(#folder:GetChildren(), 0)
		folder:Destroy()
	end)

	t.test("a robot falls apart as its health goes, and is whole again for the next fight", function()
		local last = 0
		for share = 100, 0, -1 do
			local stage = FightDamage.StageAt(share / 100)
			expect.truthy(stage >= last)
			last = stage
		end
		expect.equal(FightDamage.StageAt(1), 0)
		expect.equal(last, #FightDamage.Stages)
		local folder = Instance.new("Folder")
		local rig = RobotRig.new({ Character = "BlockBoss" }, { Parent = folder, Detail = 1 })
		local function pieces(): number
			local n = 0
			for _, part in rig.Model:GetDescendants() do
				if part:IsA("BasePart") and part.Transparency < 1 then
					n += 1
				end
			end
			return n
		end
		local whole = pieces()
		local damage = FightDamage.new(rig, { Folder = folder })
		for share = 10, 1, -1 do
			damage:Set(share / 10, rig:GetChest(), Vector3.new(0, 0, 1))
			for _ = 1, 20 do
				rig:Step(1 / 30)
				damage:Step(1 / 30)
			end
		end
		expect.truthy(rig.Model:FindFirstChild("Damage"), "it shows")
		damage:Set(1) -- healed: what came off stays off
		expect.truthy(rig.Model:FindFirstChild("Damage"))
		damage:Reset()
		rig:Step(1 / 30)
		expect.equal(rig.Model:FindFirstChild("Damage"), nil)
		expect.equal(pieces(), whole)
		damage:Destroy()
		rig:Destroy()
		expect.equal(#folder:GetChildren(), 0)
		folder:Destroy()
	end)

	t.test("dances still loop on the same beat", function()
		local beats = { Emote_Floss = true, Emote_Disco = 4.4, Emote_Robot = 4.4, Emote_Headbang = 1.52, Emote_Dab = 4.3 }
		for id, seconds in beats do
			if type(seconds) == "number" then
				expect.truthy(math.abs(RobotRig.Length(id) - seconds) < 0.01, id .. " " .. RobotRig.Length(id))
			end
			expect.truthy(RobotRig.Animations[id].Loop, id)
		end
	end)
end
