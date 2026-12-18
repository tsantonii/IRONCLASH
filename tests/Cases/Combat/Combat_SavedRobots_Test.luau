-- Saved robots: a queued player with nobody to fight gets a copy of another player's robot.
return function(t)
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
	local CombatConfig = require(game:GetService("ReplicatedStorage").Config.CombatConfig)
	local WAIT = CombatConfig.Pvp.SavedRobotWaitSeconds

	-- owner queues (so a copy is saved) and leaves the queue again.
	local function saveCopy(k, owner, mode)
		assert(k.battles:JoinQueue(owner, mode or "Casual"))
		k.battles:LeaveQueue(owner)
	end

	t.test("a lone player fights a saved robot after the wait, and only they get a result", function()
		local k = K.new({ saved = true })
		local owner, p = k:player(), k:player()
		saveCopy(k, owner)
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += WAIT - 1; k.battles:Update()
		expect.equal(k.battles:IsBusy(p), false)
		k.clock += 1; k.battles:Update()
		local battle = k.battles:GetBattleOf(p)
		expect.truthy(battle ~= nil)
		expect.equal(battle.Players.B, nil)
		expect.equal(battle.Saved.UserId, owner.UserId)
		local packet = k:sentTo(p, "Combat_BattleStarted")[1]
		expect.equal(packet.Fighters.B.Saved, true)
		expect.equal(packet.Fighters.B.OwnerName, owner.Name)
		expect.equal(packet.Fighters.B.UserId, owner.UserId)
		k:finishAll()
		local summary = k:sentTo(p, "Combat_BattleFinished")[1]
		expect.equal(summary.Saved, true)
		expect.equal(#k.finished, 1)
		expect.equal(k.finished[1].player, p)
		expect.equal(k.finished[1].outcome.Saved, true)
		expect.equal(k.finished[1].outcome.OpponentUserId, owner.UserId)
		-- The owner was never in this fight: nothing sent, nothing recorded.
		expect.equal(#k:sentTo(owner, "Combat_BattleStarted"), 0)
		local o = k.robots:GetArea(owner).Pvp
		expect.equal(o.Wins + o.Losses + o.Draws, 0)
		local a = k.robots:GetArea(p).Pvp
		expect.equal(a.Wins + a.Losses + a.Draws, 1)
		expect.equal(k.battles:IsBusy(p), false)
	end)

	t.test("ranked against a saved robot changes only the live player's rating, on normalised stats", function()
		local k = K.new({ saved = true })
		local owner, p = k:player({ quality = 0.6 }), k:player({ quality = 0.6 })
		saveCopy(k, owner, "Ranked")
		assert(k.battles:JoinQueue(p, "Ranked"))
		k.clock += WAIT; k.battles:Update()
		local battle = assert(k.battles:GetBattleOf(p))
		expect.equal(battle.Mode, "Ranked")
		local raw = k.robots:GetFighter(owner)
		expect.truthy(battle.Fighters.B.Stats.MaxHealth ~= raw.Stats.MaxHealth)
		k:finishAll()
		local summary = k:sentTo(p, "Combat_BattleFinished")[1]
		if battle.Winner ~= "Draw" then
			expect.truthy(summary.RatingChange.A ~= 0)
		end
		expect.equal(summary.RatingChange.B, nil)
		expect.equal(type(summary.Division.A), "string")
		expect.equal(k.robots:GetArea(owner).Pvp.Rating, 1000)
		expect.equal(k.robots:GetArea(p).Pvp.Games, 1)
	end)

	t.test("nobody fights their own robot", function()
		local k = K.new({ saved = true })
		local p = k:player()
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += 120; k.battles:Update()
		expect.equal(k.battles:IsBusy(p), false)
		expect.truthy(k.battles:LeaveQueue(p))
	end)

	t.test("beginners are never given a saved robot that's too strong", function()
		local k = K.new({ saved = true })
		local owner = k:player({ rarity = "Legendary", quality = 0.95, line = "Apex" })
		local p = k:player({ rarity = "Common", quality = 0.1 })
		saveCopy(k, owner)
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += 300; k.battles:Update()
		expect.equal(k.battles:IsBusy(p), false)
	end)

	t.test("a live opponent is preferred: two players in the queue fight each other", function()
		local k = K.new({ saved = true })
		local owner, a, b = k:player(), k:player(), k:player()
		saveCopy(k, owner)
		assert(k.battles:JoinQueue(a, "Casual")); assert(k.battles:JoinQueue(b, "Casual"))
		k.battles:Update()
		local battle = assert(k.battles:GetBattleOf(a))
		expect.equal(battle.Saved, nil)
		expect.equal(battle.Players.B, b)
	end)

	t.test("copies are shared between servers through the store", function()
		local store = K.FakeStore()
		local server1, server2 = K.new({ store = store }), K.new({ store = store })
		server2.nextUserId = 500 -- different players in each server
		local owner = server1:player()
		saveCopy(server1, owner)
		local p = server2:player()
		assert(server2.battles:JoinQueue(p, "Casual"))
		server2.clock += WAIT; server2.battles:Update()
		local battle = assert(server2.battles:GetBattleOf(p))
		expect.equal(battle.Saved.UserId, owner.UserId)
	end)

	t.test("if the shared store is down, this server's own copies still work and nothing breaks", function()
		local store = K.FakeStore()
		store.fail = true
		local k = K.new({ store = store })
		local owner, p = k:player(), k:player()
		saveCopy(k, owner)
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += WAIT; k.battles:Update()
		local battle = assert(k.battles:GetBattleOf(p))
		expect.equal(battle.Saved.UserId, owner.UserId)
	end)

	t.test("with no copy that fits, the player keeps waiting and it looks again later", function()
		local k = K.new({ saved = true })
		local p = k:player()
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += WAIT; k.battles:Update()
		expect.equal(k.battles:IsBusy(p), false)
		-- A copy appears; it's found on the next look, not before.
		local owner = k:player()
		saveCopy(k, owner)
		k.clock += 1; k.battles:Update()
		expect.equal(k.battles:IsBusy(p), false)
		k.clock += CombatConfig.Pvp.SavedRobotRetrySeconds; k.battles:Update()
		expect.truthy(k.battles:IsBusy(p))
	end)

	t.test("a copy is saved at most once a minute, and leaving a saved fight is a forfeit loss", function()
		local k = K.new({ saved = true })
		local owner, p = k:player(), k:player()
		saveCopy(k, owner)
		local first = k.saved._local[owner.UserId]
		saveCopy(k, owner)
		expect.equal(k.saved._local[owner.UserId], first)
		assert(k.battles:JoinQueue(p, "Casual"))
		k.clock += WAIT; k.battles:Update()
		expect.truthy(k.battles:IsBusy(p))
		k.battles:RemovePlayer(p)
		expect.equal(k.battles:IsBusy(p), false)
		expect.equal(k.robots:GetArea(p).Pvp.Losses, 1)
		expect.equal(#k.finished, 1)
		expect.equal(k.finished[1].outcome.Forfeit, true)
	end)
end
