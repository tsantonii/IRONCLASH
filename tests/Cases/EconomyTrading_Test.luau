-- Person 4: trading. The rule under test above all: parts are never copied and never lost.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ProgressionTestKit = require(game:GetService("ServerStorage").UnitTest.ProgressionTestKit)
	local Trading = require(ReplicatedStorage.Config.Trading)
	local expect = t.expect

	local function setup(opts)
		opts = opts or {}
		opts.configs = { Trading = ProgressionTestKit.with(Trading, { Enabled = opts.enabled ~= false }) }
		local kit = ProgressionTestKit.new(opts)
		local function trader()
			local p = kit:join()
			kit:set(p, "Stats", function(s)
				s.MachinesOpened = 25
			end)
			return p
		end
		return kit, trader(), trader(), trader
	end
	local function open(kit, a, b)
		local ok, err = kit.eco.Trades:Invite(a, b)
		assert(ok, err)
		ok, err = kit.eco.Trades:Respond(b, a.UserId, true)
		assert(ok, err)
	end
	local function confirmBoth(kit, a, b)
		local revision = kit.eco.Trades:GetView(a).Revision
		assert(kit.eco.Trades:Confirm(a, revision))
		assert(kit.eco.Trades:Confirm(b, revision))
	end
	-- Every uid must exist exactly once across all players.
	local function owners(players, kit, uid)
		local n = 0
		for _, p in players do
			if kit.s.inventory:Owns(p, uid) then
				n += 1
			end
		end
		return n
	end
	local function closed(kit, p)
		local list = kit:notices(p, "TradeClosed")
		return #list > 0 and list[#list].Reason or nil
	end

	t.test("trading ships open, and the switch still closes it", function()
		expect.equal(Trading.Enabled, true)
		local kit = ProgressionTestKit.new({ configs = { Trading = ProgressionTestKit.with(Trading, { Enabled = false }) } })
		expect.equal(select(2, kit.eco.Trades:Invite(kit:join(), kit:join())), "disabled")
	end)

	t.test("trading stays closed without a joint save, even when enabled", function()
		local kit, a, b = setup({ noCommit = true })
		expect.falsy(kit.eco.Trades:IsOpen())
		expect.equal(select(2, kit.eco.Trades:Invite(a, b)), "disabled")
	end)

	t.test("a finished trade swaps the parts, once each, and records it for both", function()
		local kit, a, b = setup()
		local x, y = kit.base:grant(a), kit.base:grant(b, "Shell_Mk1", "Rare")
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		kit.eco.Trades:SetItem(b, y.Uid, true)
		confirmBoth(kit, a, b)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
		kit:tick(5)
		expect.truthy(kit.s.inventory:Owns(b, x.Uid) and kit.s.inventory:Owns(a, y.Uid))
		expect.equal(owners({ a, b }, kit, x.Uid), 1)
		expect.equal(owners({ a, b }, kit, y.Uid), 1)
		expect.equal(closed(kit, a), "completed")
		local history = kit.core.area(a, "Progression").Trades.History[1]
		expect.equal(history.With, b.UserId)
		expect.equal(history.Gave[1].Uid, x.Uid)
		expect.equal(history.Got[1].Uid, y.Uid)
	end)

	t.test("changing an offer clears both confirmations", function()
		local kit, a, b = setup()
		local x, y = kit.base:grant(a), kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(4)
		kit.eco.Trades:SetItem(a, y.Uid, true)
		kit.eco.Trades:SetItem(a, x.Uid, false)
		local view = kit.eco.Trades:GetView(b)
		expect.falsy(view.MyConfirmed or view.TheirConfirmed or view.ReviewEndsAt)
		kit:tick(10)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid) and kit.s.inventory:Owns(a, y.Uid))
	end)

	t.test("confirming an older version of the trade is refused", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		local seen = kit.eco.Trades:GetView(b).Revision
		kit.eco.Trades:SetItem(a, x.Uid, true)
		expect.equal(select(2, kit.eco.Trades:Confirm(b, seen)), "stale")
	end)

	t.test("one confirmation is never enough", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		local revision = kit.eco.Trades:GetView(b).Revision
		kit.eco.Trades:Confirm(b, revision)
		kit.eco.Trades:Confirm(b, revision)
		kit:tick(20)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
	end)

	t.test("cancelling during the countdown moves nothing", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(4)
		expect.truthy(kit.eco.Trades:Cancel(b))
		kit:tick(10)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
		expect.equal(kit.eco.Trades:GetView(a), nil)
	end)

	t.test("leaving during the countdown moves nothing", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:leave(b)
		kit:tick(10)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
		expect.equal(closed(kit, a), "left")
	end)

	t.test("a part sold after both confirmed cancels the whole trade", function()
		local kit, a, b = setup()
		local x, y, z = kit.base:grant(a), kit.base:grant(a), kit.base:grant(b)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		kit.eco.Trades:SetItem(a, y.Uid, true)
		kit.eco.Trades:SetItem(b, z.Uid, true)
		confirmBoth(kit, a, b)
		assert(kit.s.inventory:RemoveComponent(a, y.Uid, "Test"))
		kit:tick(6)
		expect.equal(closed(kit, b), "not_owned")
		expect.truthy(kit.s.inventory:Owns(a, x.Uid) and kit.s.inventory:Owns(b, z.Uid))
	end)

	t.test("a transfer that fails halfway puts everything back", function()
		local kit, a, b = setup()
		local x, y = kit.base:grant(a), kit.base:grant(b)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		kit.eco.Trades:SetItem(b, y.Uid, true)
		confirmBoth(kit, a, b)
		local real = kit.core.transfer
		kit.core.transfer = function(from, to, uid, reason, opts)
			if uid == y.Uid then
				return false, "full"
			end
			return real(from, to, uid, reason, opts)
		end
		kit:tick(6)
		expect.truthy(kit.s.inventory:Owns(a, x.Uid) and kit.s.inventory:Owns(b, y.Uid))
		expect.equal(owners({ a, b }, kit, x.Uid), 1)
		expect.equal(kit.core.area(a, "Progression").Trades, nil)
	end)

	t.test("a joint save that runs the swap twice still swaps once", function()
		local kit, a, b = setup({ commitTogether = function(_, _, apply)
			local ok = apply()
			apply()
			return ok
		end })
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(10)
		expect.equal(kit.core.area(a, "Progression").Trades.Count, 1)
		expect.truthy(kit.s.inventory:Owns(b, x.Uid))
	end)

	t.test("a joint save that errors closes the trade", function()
		local kit, a, b = setup({ commitTogether = function()
			error("store down")
		end })
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(6)
		expect.equal(closed(kit, a), "failed")
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
	end)

	t.test("nothing can be changed while the swap is being saved", function()
		local finish
		local kit, a, b = setup({ commitTogether = function(_, _, apply)
			local thread = coroutine.running()
			finish = function()
				task.spawn(thread)
			end
			coroutine.yield()
			return apply()
		end })
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(5)
		expect.equal(select(2, kit.eco.Trades:SetItem(a, x.Uid, false)), "committing")
		expect.equal(select(2, kit.eco.Trades:Cancel(b)), "committing")
		kit:tick(5)
		finish()
		expect.truthy(kit.s.inventory:Owns(b, x.Uid))
		expect.equal(kit.core.area(a, "Progression").Trades.Count, 1)
	end)

	t.test("only owned, unlocked parts can be offered", function()
		local kit, a, b = setup()
		local theirs, locked = kit.base:grant(b), kit.base:grant(a)
		kit.s.inventory:SetLocked(a, locked.Uid, true)
		open(kit, a, b)
		expect.equal(select(2, kit.eco.Trades:SetItem(a, theirs.Uid, true)), "not_owned")
		expect.equal(select(2, kit.eco.Trades:SetItem(a, "made-up", true)), "not_owned")
		expect.equal(select(2, kit.eco.Trades:SetItem(a, locked.Uid, true)), "locked")
	end)

	t.test("offering the same part twice counts once", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		expect.equal(#kit.eco.Trades:GetView(a).Mine, 1)
	end)

	t.test("a part from a trade can't be passed on until the hold ends", function()
		local kit, a, b, trader = setup()
		local c = trader()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit:tick(6)
		open(kit, b, c)
		expect.equal(select(2, kit.eco.Trades:SetItem(b, x.Uid, true)), "held")
		kit.base.time += 86400
		expect.truthy(kit.eco.Trades:SetItem(b, x.Uid, true))
	end)

	t.test("a trade that doesn't fit the receiver's inventory moves nothing", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		confirmBoth(kit, a, b)
		kit.core.capacity = function()
			return 0
		end
		kit:tick(6)
		expect.equal(closed(kit, a), "full")
		expect.truthy(kit.s.inventory:Owns(a, x.Uid))
	end)

	t.test("new accounts and new players can't trade", function()
		local kit, a, b = setup()
		a.AccountAge = 1
		expect.equal(select(2, kit.eco.Trades:Invite(a, b)), "locked_feature")
		expect.equal(select(2, kit.eco.Trades:Invite(b, a)), "bad_target")
		expect.equal(select(2, kit.eco.Trades:Invite(kit:join(), b)), "locked_feature")
	end)

	t.test("a player can't trade with themselves or be in two trades", function()
		local kit, a, b, trader = setup()
		expect.equal(select(2, kit.eco.Trades:Invite(a, a)), "bad_target")
		open(kit, a, b)
		expect.equal(select(2, kit.eco.Trades:Invite(trader(), a)), "busy")
	end)

	t.test("an invitation can't be accepted by someone else, twice, or late", function()
		local kit, a, b, trader = setup()
		local c = trader()
		kit.eco.Trades:Invite(a, b)
		expect.equal(select(2, kit.eco.Trades:Respond(c, a.UserId, true)), "no_invite")
		kit.eco.Trades:Respond(b, a.UserId, false)
		expect.equal(select(2, kit.eco.Trades:Respond(b, a.UserId, true)), "no_invite")
		expect.equal(select(2, kit.eco.Trades:Invite(a, b)), "cooldown")
		kit:tick(10)
		kit.eco.Trades:Invite(a, b)
		kit.base.time += 31
		expect.equal(select(2, kit.eco.Trades:Respond(b, a.UserId, true)), "no_invite")
	end)

	t.test("the daily limit stops further trades", function()
		local kit, a, b = setup()
		kit:set(a, "Progression", function(p)
			p.Trades = { Day = math.floor(kit.base.time / 86400), Count = 20, History = {} }
		end)
		expect.equal(select(2, kit.eco.Trades:Invite(a, b)), "daily_limit")
	end)

	t.test("an empty trade can't be confirmed, and an idle one closes", function()
		local kit, a, b = setup()
		open(kit, a, b)
		expect.equal(select(2, kit.eco.Trades:Confirm(a, 1)), "empty")
		kit:tick(181)
		expect.equal(closed(kit, a), "idle")
	end)

	t.test("a one-sided trade is flagged for the warning", function()
		local kit, a, b = setup()
		local x = kit.base:grant(a)
		open(kit, a, b)
		kit.eco.Trades:SetItem(a, x.Uid, true)
		expect.truthy(kit.eco.Trades:GetView(a).OneSided)
	end)
end
