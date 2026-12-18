-- RobotService on top of (fake) Core loadouts: names, styles, abilities, fighters, saved data.
return function(t)
	local Combat = game:GetService("ServerScriptService").Combat
	local RobotService = require(Combat.RobotService)
	local expect = t.expect

	local function kit()
		local p = script.Parent
		while p do
			local k = p:FindFirstChild("CombatTestKit")
			if k then return require(k) end
			p = p.Parent
		end
		error("CombatTestKit not found")
	end
	local K = kit()

	t.test("a new player gets a default robot for their loadout", function()
		local k = K.new(); local p = k:player()
		local f = assert(k.robots:GetFighter(p))
		expect.equal(f.Name, "Robot 1"); expect.equal(f.Style, "Aggressor"); expect.equal(#f.Abilities, 0)
		expect.truthy(f.PowerRating > 0); expect.equal(f.LoadoutIndex, 1)
		expect.equal(f.Visual.Shell.Rarity, "Common")
	end)
	t.test("an incomplete loadout can't fight", function()
		local k = K.new(); local p = k:player()
		k.loadouts[p.UserId].List[1].Wiring = nil
		local f, reason = k.robots:GetFighter(p)
		expect.equal(f, nil); expect.equal(reason, "Incomplete:MissingCategory:Wiring")
	end)
	t.test("renames are filtered, trimmed and limited to one per minute", function()
		local k = K.new(); local p = k:player()
		expect.truthy(k.robots:Rename(p, 1, "  my badword bot "))
		expect.equal(k.robots:GetRobot(p, 1).Name, "my ####### bot")
		expect.equal(select(2, k.robots:Rename(p, 1, "Again")), "NameCooldown")
		k.clock += 60
		expect.equal(select(2, k.robots:Rename(p, 1, "FAIL")), "FilterFailed")
		k.clock += 60
		for _, bad in { "", "   ", string.rep("x", 21), 5 } do expect.equal(select(2, k.robots:Rename(p, 1, bad)), "InvalidName") end
	end)
	t.test("only existing loadouts can be changed", function()
		local k = K.new(); local p = k:player()
		for _, bad in { 2, 0, 1.5, "1", nil } do expect.equal(select(2, k.robots:SetStyle(p, bad, "Tank")), "InvalidRobot") end
	end)
	t.test("styles are validated and used in fights", function()
		local k = K.new(); local p = k:player()
		expect.equal(select(2, k.robots:SetStyle(p, 1, "Ninja")), "InvalidStyle")
		expect.truthy(k.robots:SetStyle(p, 1, "Berserker"))
		expect.equal(k.robots:GetFighter(p).Style, "Berserker")
	end)
	t.test("abilities: at most two, no duplicates, known ids, unlock check respected", function()
		local k = K.new(); local p = k:player()
		expect.truthy(k.robots:SetAbilities(p, 1, { "Overdrive", "EmpBurst" }))
		expect.deepEqual(k.robots:GetFighter(p).Abilities, { "Overdrive", "EmpBurst" })
		expect.equal(select(2, k.robots:SetAbilities(p, 1, { "Overdrive", "Overdrive" })), "InvalidAbilities")
		expect.equal(select(2, k.robots:SetAbilities(p, 1, { "A", "B", "C" })), "InvalidAbilities")
		expect.equal(select(2, k.robots:SetAbilities(p, 1, { "Laser" })), "InvalidAbilities")
		k.robots:SetAbilityUnlockCheck(function(_, id) return id ~= "EmpBurst" end)
		expect.equal(select(2, k.robots:SetAbilities(p, 1, { "EmpBurst" })), "AbilityLocked")
		expect.deepEqual(k.robots:GetFighter(p).Abilities, { "Overdrive" }) -- a now-locked ability is dropped
	end)
	t.test("robots follow the active loadout", function()
		local k = K.new(); local p = k:player()
		k.loadouts[p.UserId].List[2] = K.parts("Epic", 0.5)
		k.robots:SetStyle(p, 2, "Technical")
		expect.equal(k.robots:GetFighter(p).Style, "Aggressor")
		k.loadouts[p.UserId].Active = 2
		local f = k.robots:GetFighter(p)
		expect.equal(f.Style, "Technical"); expect.equal(f.Name, "Robot 2")
	end)
	t.test("ranked normalisation changes stats but not the displayed rating", function()
		local k = K.new(); local p = k:player({ rarity = "Mythic", quality = 1, line = "Apex" })
		local raw, norm = k.robots:GetFighter(p), k.robots:GetFighter(p, { Normalize = true })
		expect.equal(raw.PowerRating, norm.PowerRating); expect.truthy(norm.Stats.MaxHealth < raw.Stats.MaxHealth)
	end)
	t.test("saved data is repaired, never trusted", function()
		local area = RobotService.Normalize({ Robots = { ["1"] = { Name = 5, Style = "Ninja", Abilities = { "Laser", "Overdrive", "Overdrive", "EmpBurst", "TitanPunch" } } }, Pve = "x", Extra = 1 })
		local r = area.Robots["1"]
		expect.equal(r.Style, "Aggressor"); expect.equal(r.Name, "Robot 1"); expect.deepEqual(r.Abilities, { "Overdrive", "EmpBurst" })
		expect.equal(area.Pve.Cleared, 0); expect.equal(area.Pvp.Rating, 1000); expect.equal(area.Extra, 1)
	end)
	t.test("refiltering on join replaces names that now fail", function()
		local k = K.new(); local p = k:player()
		k.robots:Rename(p, 1, "Okay")
		k.data[p.UserId].Robots.Robots["1"].Name = "FAIL"
		k.robots:RefilterNames(p)
		expect.equal(k.robots:GetRobot(p, 1).Name, "Robot 1")
	end)
	t.test("refiltering works with a filter that waits on the web, like Roblox's", function()
		local k = K.new({ FilterName = function(_, text)
			task.wait() -- the real filter is a web call
			return (string.gsub(text, "badword", "#######"))
		end })
		local p = k:player()
		k.robots:Rename(p, 1, "Okay")
		k.data[p.UserId].Robots.Robots["1"].Name = "my badword bot" -- saved before a filter update
		k.robots:RefilterNames(p)
		expect.equal(k.robots:GetRobot(p, 1).Name, "my ####### bot")
	end)
	t.test("a player whose data isn't loaded gets NotLoaded, not an error", function()
		local k = K.new(); local p = k:player()
		k.data[p.UserId] = nil; k.loadouts[p.UserId] = nil
		expect.equal(select(2, k.robots:GetFighter(p)), "NotLoaded")
		expect.equal(select(2, k.robots:SetStyle(p, 1, "Tank")), "NotLoaded")
		expect.equal(k.robots:GetProfile(p), nil)
	end)
end
