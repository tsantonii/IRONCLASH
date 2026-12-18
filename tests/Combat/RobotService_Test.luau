--!strict
-- Tests for ServerScriptService.Combat.RobotService, using fake PlayerData and Inventory services
-- shaped like the interfaces in SHARED_CONTRACTS.md section 3. Expected behaviour comes from section 8.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local RobotService = require(ServerScriptService.Combat.RobotService) :: any
	local expect = t.expect

	local DEFINITIONS = {
		head_c = { Id = "head_c", DisplayName = "Head", Slot = "Head", Rarity = "Common", Stats = { Defense = 10 } },
		torso_c = { Id = "torso_c", DisplayName = "Torso", Slot = "Torso", Rarity = "Common", Stats = { Health = 50 } },
		arms_c = { Id = "arms_c", DisplayName = "Arms", Slot = "Arms", Rarity = "Common", Stats = { Power = 5 } },
		arms_r = { Id = "arms_r", DisplayName = "Rare Arms", Slot = "Arms", Rarity = "Rare", Stats = { Power = 10 } },
		legs_c = { Id = "legs_c", DisplayName = "Legs", Slot = "Legs", Rarity = "Common", Stats = { Speed = 5 } },
	}

	-- Builds a fresh service with fake dependencies. Player 1 owns one of each component.
	local function setup()
		local clock = 1000
		local nextId = 0
		local playerData = { [1] = { Robots = {} }, [2] = { Robots = {} } }
		local inventory = {
			[1] = {
				u_head = { Uid = "u_head", DefinitionId = "head_c" },
				u_torso = { Uid = "u_torso", DefinitionId = "torso_c" },
				u_arms = { Uid = "u_arms", DefinitionId = "arms_c" },
				u_arms2 = { Uid = "u_arms2", DefinitionId = "arms_r" },
				u_legs = { Uid = "u_legs", DefinitionId = "legs_c" },
			},
			[2] = {},
		}
		local env: any = {
			p1 = { UserId = 1 },
			p2 = { UserId = 2 },
			playerData = playerData,
			inventory = inventory,
			advance = function(seconds)
				clock += seconds
			end,
		}
		env.service = RobotService.new({
			PlayerData = {
				WaitForData = function(player)
					return playerData[player.UserId]
				end,
				Update = function(player, area, fn)
					local data = playerData[player.UserId]
					data[area] = fn(data[area])
				end,
			},
			Inventory = {
				GetComponents = function(player)
					return inventory[player.UserId]
				end,
			},
			GetDefinition = function(id)
				return DEFINITIONS[id]
			end,
			FilterName = function(_, text)
				if text == "FAIL" then
					return nil
				end
				return (string.gsub(text, "badword", "#######"))
			end,
			Now = function()
				return clock
			end,
			GenerateId = function()
				nextId += 1
				return "robot" .. nextId
			end,
		})
		return env
	end

	-- Creates a robot and returns its id; advances the clock past the name cooldown.
	local function makeRobot(env, name: string?)
		local id = env.service:CreateRobot(env.p1, name or "Bot")
		env.advance(60)
		return id
	end

	local function equipAll(env, robotId)
		for _, uid in { "u_head", "u_torso", "u_arms", "u_legs" } do
			env.service:EquipPart(env.p1, robotId, uid)
		end
	end

	-- A new robot is empty, Balanced, and becomes active if it's the first.
	t.test("creates an empty Balanced robot that becomes active", function()
		local env = setup()
		local id = env.service:CreateRobot(env.p1, "Crusher")
		local robots = env.service:GetRobots(env.p1)
		local robot = robots.List[id]
		expect.equal(robot.Name, "Crusher")
		expect.equal(robot.FightingStyle, "Balanced")
		expect.equal(next(robot.Parts), nil)
		expect.equal(robot.CreatedAt, 1000)
		expect.equal(robots.ActiveRobotId, id)
		expect.equal(robots.MaxRobots, 3)
	end)

	-- Only the first robot becomes active automatically.
	t.test("a second robot does not change the active robot", function()
		local env = setup()
		local first = makeRobot(env)
		makeRobot(env)
		expect.equal(env.service:GetRobots(env.p1).ActiveRobotId, first)
	end)

	-- MaxRobots starts at 3.
	t.test("refuses a robot over the limit", function()
		local env = setup()
		makeRobot(env); makeRobot(env); makeRobot(env)
		local id, reason = env.service:CreateRobot(env.p1, "Fourth")
		expect.equal(id, nil)
		expect.equal(reason, "RobotLimit")
	end)

	-- One name submission per player per 60 seconds.
	t.test("enforces the name cooldown, then allows it after 60 seconds", function()
		local env = setup()
		env.service:CreateRobot(env.p1, "One")
		local id, reason = env.service:CreateRobot(env.p1, "Two")
		expect.equal(id, nil)
		expect.equal(reason, "NameCooldown")
		env.advance(60)
		expect.truthy(env.service:CreateRobot(env.p1, "Two"))
	end)

	-- The cooldown is per player.
	t.test("one player's cooldown does not block another", function()
		local env = setup()
		env.service:CreateRobot(env.p1, "One")
		expect.truthy(env.service:CreateRobot(env.p2, "Other"))
	end)

	-- Bad names are rejected without using up the cooldown.
	t.test("rejects empty, blank, too long and non-string names", function()
		local env = setup()
		for _, bad in { "", "    ", string.rep("a", 21), 42 } do
			local id, reason = env.service:CreateRobot(env.p1, bad)
			expect.equal(id, nil)
			expect.equal(reason, "InvalidName")
		end
		local _, nilReason = env.service:CreateRobot(env.p1, nil)
		expect.equal(nilReason, "InvalidName")
		expect.truthy(env.service:CreateRobot(env.p1, "Fine"))
	end)

	-- Names are saved as the filter returned them, trimmed.
	t.test("saves the filtered, trimmed name", function()
		local env = setup()
		local id = env.service:CreateRobot(env.p1, "  my badword bot  ")
		expect.equal(env.service:GetRobots(env.p1).List[id].Name, "my ####### bot")
	end)

	-- If filtering fails, nothing is created.
	t.test("does not create a robot when filtering fails", function()
		local env = setup()
		local id, reason = env.service:CreateRobot(env.p1, "FAIL")
		expect.equal(id, nil)
		expect.equal(reason, "FilterFailed")
		expect.equal(next(env.service:GetRobots(env.p1).List), nil)
	end)

	-- Renaming filters and respects the cooldown; an unknown robot doesn't use up the cooldown.
	t.test("renames a robot", function()
		local env = setup()
		local id = makeRobot(env)
		local _, unknown = env.service:RenameRobot(env.p1, "nope", "X")
		expect.equal(unknown, "InvalidRobot")
		expect.truthy(env.service:RenameRobot(env.p1, id, "New Name"))
		expect.equal(env.service:GetRobots(env.p1).List[id].Name, "New Name")
		local _, cooldown = env.service:RenameRobot(env.p1, id, "Again")
		expect.equal(cooldown, "NameCooldown")
	end)

	-- Equipping puts the component in the slot its definition says.
	t.test("equips an owned component into its slot", function()
		local env = setup()
		local id = makeRobot(env)
		expect.truthy(env.service:EquipPart(env.p1, id, "u_arms"))
		expect.equal(env.service:GetRobots(env.p1).List[id].Parts.Arms, "u_arms")
	end)

	-- Ownership is checked against the inventory.
	t.test("refuses a component the player doesn't own", function()
		local env = setup()
		local id = makeRobot(env)
		local ok, reason = env.service:EquipPart(env.p1, id, "someone_elses")
		expect.equal(ok, nil)
		expect.equal(reason, "NotOwned")
	end)

	-- Equipping into a filled slot swaps the old component out (it stays owned).
	t.test("equipping into a filled slot replaces the old component", function()
		local env = setup()
		local id = makeRobot(env)
		env.service:EquipPart(env.p1, id, "u_arms")
		env.service:EquipPart(env.p1, id, "u_arms2")
		expect.equal(env.service:GetRobots(env.p1).List[id].Parts.Arms, "u_arms2")
		expect.falsy(env.service:IsComponentEquipped(env.p1, "u_arms"))
		expect.truthy(env.playerData[1] and env.inventory[1].u_arms)
	end)

	-- One component can't be on two robots.
	t.test("refuses a component already equipped on another robot", function()
		local env = setup()
		local a = makeRobot(env)
		local b = makeRobot(env)
		env.service:EquipPart(env.p1, a, "u_legs")
		local ok, reason = env.service:EquipPart(env.p1, b, "u_legs")
		expect.equal(ok, nil)
		expect.equal(reason, "EquippedElsewhere")
	end)

	-- Unequipping empties the slot; unknown slots are rejected.
	t.test("unequips a slot and rejects unknown slots", function()
		local env = setup()
		local id = makeRobot(env)
		env.service:EquipPart(env.p1, id, "u_head")
		expect.truthy(env.service:UnequipPart(env.p1, id, "Head"))
		expect.equal(env.service:GetRobots(env.p1).List[id].Parts.Head, nil)
		local _, reason = env.service:UnequipPart(env.p1, id, "Tail")
		expect.equal(reason, "InvalidSlot")
	end)

	-- The equipped check other systems rely on.
	t.test("IsComponentEquipped reflects equip and unequip", function()
		local env = setup()
		local id = makeRobot(env)
		expect.falsy(env.service:IsComponentEquipped(env.p1, "u_torso"))
		env.service:EquipPart(env.p1, id, "u_torso")
		expect.truthy(env.service:IsComponentEquipped(env.p1, "u_torso"))
		env.service:UnequipPart(env.p1, id, "Torso")
		expect.falsy(env.service:IsComponentEquipped(env.p1, "u_torso"))
	end)

	-- Deleting frees its components and moves the active robot to another one.
	t.test("deleting a robot frees its parts and reassigns the active robot", function()
		local env = setup()
		local a = makeRobot(env)
		local b = makeRobot(env)
		env.service:EquipPart(env.p1, a, "u_head")
		expect.truthy(env.service:DeleteRobot(env.p1, a))
		local robots = env.service:GetRobots(env.p1)
		expect.equal(robots.List[a], nil)
		expect.equal(robots.ActiveRobotId, b)
		expect.falsy(env.service:IsComponentEquipped(env.p1, "u_head"))
		expect.truthy(env.inventory[1].u_head)
	end)

	-- An incomplete robot has no stats; a complete one matches StatCalculator's formula.
	t.test("stats need all four slots, then match the formula", function()
		local env = setup()
		local id = makeRobot(env)
		env.service:EquipPart(env.p1, id, "u_head")
		local none, reason = env.service:GetStats(env.p1, id)
		expect.equal(none, nil)
		expect.truthy(string.find(reason, "MissingSlot", 1, true) ~= nil)
		equipAll(env, id)
		expect.deepEqual(env.service:GetStats(env.p1, id), { Health = 150, Power = 15, Defense = 10, Speed = 10 })
		expect.truthy(env.service:GetPowerRating(env.p1, id) > 0)
	end)

	-- The fighting style changes the final stats; unknown styles are rejected.
	t.test("fighting style is validated and applied to stats", function()
		local env = setup()
		local id = makeRobot(env)
		equipAll(env, id)
		local _, reason = env.service:SetFightingStyle(env.p1, id, "Ninja")
		expect.equal(reason, "InvalidStyle")
		expect.truthy(env.service:SetFightingStyle(env.p1, id, "Brawler"))
		expect.near(env.service:GetStats(env.p1, id).Power, 15 * 1.15)
	end)

	-- A part that left the inventory (traded, removed) counts as an empty slot.
	t.test("a part no longer owned counts as missing", function()
		local env = setup()
		local id = makeRobot(env)
		equipAll(env, id)
		env.inventory[1].u_legs = nil
		local stats, reason = env.service:GetStats(env.p1, id)
		expect.equal(stats, nil)
		expect.equal(reason, "MissingSlot:Legs")
	end)

	-- One player can't touch another player's robot by guessing its id.
	t.test("a player cannot act on another player's robot", function()
		local env = setup()
		local id = makeRobot(env)
		local _, equipReason = env.service:EquipPart(env.p2, id, "u_head")
		expect.equal(equipReason, "NotOwned")
		local _, deleteReason = env.service:DeleteRobot(env.p2, id)
		expect.equal(deleteReason, "InvalidRobot")
		expect.truthy(env.service:GetRobots(env.p1).List[id])
	end)

	-- Wrong types and oversized ids from a remote are rejected before anything else.
	t.test("rejects bad argument types and oversized ids", function()
		local env = setup()
		local id = makeRobot(env)
		local huge = string.rep("x", 1000)
		local _, a = env.service:EquipPart(env.p1, 123, "u_head")
		local _, b = env.service:EquipPart(env.p1, id, { "u_head" })
		local _, c = env.service:SetActiveRobot(env.p1, huge)
		local _, d = env.service:GetStats(env.p1, nil)
		expect.equal(a, "InvalidRobot")
		expect.equal(b, "InvalidComponent")
		expect.equal(c, "InvalidRobot")
		expect.equal(d, "InvalidRobot")
	end)

	-- No loaded data (player left) is reported, not an error.
	t.test("reports NoData when the player's data isn't loaded", function()
		local env = setup()
		env.playerData[1] = nil
		expect.equal(env.service:GetRobots(env.p1), nil)
		local _, reason = env.service:CreateRobot(env.p1, "Bot")
		expect.equal(reason, "NoData")
	end)

	-- Refiltering on join replaces names that no longer pass with the fallback name.
	t.test("RefilterNames replaces names that fail filtering", function()
		local env = setup()
		local good = makeRobot(env, "Good")
		local bad = makeRobot(env, "Temp")
		env.playerData[1].Robots.List[bad].Name = "FAIL"
		env.service:RefilterNames(env.p1)
		local list = env.service:GetRobots(env.p1).List
		expect.equal(list[good].Name, "Good")
		expect.equal(list[bad].Name, "Robot")
	end)
end
