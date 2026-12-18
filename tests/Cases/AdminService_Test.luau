-- Tests for AdminService: support actions, quarantine restore and the audit trail.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local CoreRemotes = require(ServerScriptService.Core.CoreRemotes)
	local AdminClass = require(ServerScriptService.Core.AdminService).Class
	local expect = t.expect

	local NOTE = "support: ticket 1"

	-- Moves an owned component into quarantine, as ValidateAll would.
	local function quarantine(kit, p, uid, reason)
		kit.data:Update(p, "Inventory", function(inv)
			inv.Quarantine[uid] = { Reason = reason or "test", Data = inv.Components[uid] }
			inv.Components[uid] = nil
			return inv
		end)
	end

	local function lastAudit(kit, p)
		local list = kit.s.admin:GetAudit(p)
		return list[#list]
	end

	t.test("tester grants pay listed accounts once", function()
		local tester = TestKit.makePlayer()
		local grants = { [tester.UserId] = { { Key = "k1", Currency = "Scrap", Amount = 5000, Note = "tester" } } }
		local kit = TestKit.new({ testerGrants = grants })
		kit:join(tester)
		expect.equal(kit.s.currency:Get(tester, "Scrap"), 5000)
		local entry = lastAudit(kit, tester)
		expect.equal(entry.Action, "GrantCurrency")
		expect.equal(entry.Ok, true)
		expect.equal(entry.Note, "tester [k1]")
		-- Applying again (as on the next join with saved data) pays nothing.
		expect.equal(kit.s.admin:ApplyTesterGrants(tester, grants[tester.UserId]), 0)
		expect.equal(kit.s.currency:Get(tester, "Scrap"), 5000)
		-- A new Key is paid once.
		table.insert(grants[tester.UserId], { Key = "k2", Currency = "Scrap", Amount = 100, Note = "more" })
		expect.equal(kit.s.admin:ApplyTesterGrants(tester, grants[tester.UserId]), 1)
		expect.equal(kit.s.currency:Get(tester, "Scrap"), 5100)
		-- Anyone else gets nothing.
		local other = kit:join()
		expect.equal(kit.s.currency:Get(other, "Scrap"), 0)
	end)

	t.test("shipped tester grants are well formed", function()
		local list = require(ServerScriptService.Core.TesterGrants)
		local keys = {}
		local count = 0
		for userId, grants in list do
			expect.truthy(type(userId) == "number" and userId > 0)
			for _, g in grants do
				count += 1
				expect.truthy(type(g.Key) == "string" and keys[g.Key] == nil)
				keys[g.Key] = true
				expect.truthy(g.Currency == "Scrap" or g.Currency == "Credits" or g.Currency == "Cores" or g.Currency == "EventTokens")
				expect.truthy(type(g.Amount) == "number" and g.Amount > 0 and g.Amount <= 100000)
				expect.truthy(type(g.Note) == "string" and #g.Note > 0)
			end
		end
		expect.truthy(count <= 10) -- a short list of team testers, not a giveaway
	end)

	t.test("grant and remove currency are audited", function()
		local kit = TestKit.new()
		local p = kit:join()
		local ok, balance = kit.s.admin:GrantCurrency(p, "Scrap", 500, NOTE)
		expect.truthy(ok)
		expect.equal(balance, 500)
		local entry = lastAudit(kit, p)
		expect.equal(entry.Action, "GrantCurrency")
		expect.equal(entry.Note, NOTE)
		expect.equal(entry.Ok, true)
		expect.equal(entry.At, kit.time)

		expect.truthy(kit.s.admin:RemoveCurrency(p, "Scrap", 200, NOTE))
		expect.equal(kit.s.currency:Get(p, "Scrap"), 300)
		local failed, err = kit.s.admin:RemoveCurrency(p, "Scrap", 1000, NOTE)
		expect.falsy(failed)
		expect.equal(err, "insufficient")
		expect.equal(lastAudit(kit, p).Ok, false)
		expect.equal(kit.s.currency:Get(p, "Scrap"), 300)
	end)

	-- Every action needs a real note; refusals are still audited.
	t.test("note is required", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Scrap", 5, nil)), "bad_note")
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Scrap", 5, "")), "bad_note")
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Scrap", 5, string.rep("x", AdminClass.MAX_NOTE + 1))), "bad_note")
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		expect.equal(#kit.s.admin:GetAudit(p), 3)
		expect.equal(lastAudit(kit, p).Note, "(missing note)")
	end)

	-- Currency validation still applies to admins.
	t.test("invalid currency requests are refused", function()
		local kit = TestKit.new()
		local p = kit:join()
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Gold", 5, NOTE)), "bad_currency")
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Scrap", -5, NOTE)), "bad_amount")
		expect.equal(select(2, kit.s.admin:GrantCurrency(p, "Scrap", 0.5, NOTE)), "bad_amount")
	end)

	t.test("grant component", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit.s.admin:GrantComponent(p, "Shell_Mk1", "Rare", NOTE, { Mutation = "Galvanized" })
		expect.truthy(c)
		expect.equal(c.Source, "Admin")
		expect.equal(c.Mutation, "Galvanized")
		expect.truthy(kit.s.inventory:Owns(p, c.Uid))
		expect.truthy(string.find(lastAudit(kit, p).Detail, c.Uid, 1, true))
		expect.equal(select(2, kit.s.admin:GrantComponent(p, "Nope", "Rare", NOTE)), "bad_definition")
		expect.equal(select(2, kit.s.admin:GrantComponent(p, "Shell_Mk1", "Rare", NOTE, { Mutation = "Bogus" })), "bad_mutation")
		expect.equal(kit.s.inventory:Count(p), 1)
	end)

	t.test("restore a valid quarantined component", function()
		local kit = TestKit.new()
		CoreRemotes.replicate(kit.s)
		local p = kit:join()
		local c = kit:grant(p)
		quarantine(kit, p, c.Uid)
		expect.falsy(kit.s.inventory:Owns(p, c.Uid))
		local list = kit.s.admin:ListQuarantine(p)
		expect.equal(#list, 1)
		expect.equal(list[1].Uid, c.Uid)

		local before = #(kit.remotes.Core_InventoryChanged and kit.remotes.Core_InventoryChanged.fired or {})
		expect.truthy(kit.s.admin:RestoreQuarantined(p, c.Uid, NOTE))
		expect.truthy(kit.s.inventory:Owns(p, c.Uid))
		expect.equal(#kit.s.admin:ListQuarantine(p), 0)
		expect.equal(#kit.remotes.Core_InventoryChanged.fired, before + 1)
		-- Restoring is not a new discovery or a new obtain.
		expect.equal(kit.data:GetArea(p, "Stats").ComponentsObtained, 1)
		expect.equal(select(2, kit.s.admin:RestoreQuarantined(p, c.Uid, NOTE)), "not_found")
	end)

	-- Old-format or tampered components stay in quarantine.
	t.test("invalid quarantined components can't be restored", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.data:Update(p, "Inventory", function(inv)
			inv.Quarantine.OLD1 = { Reason = "v1 component format", Data = { Uid = "OLD1", DefinitionId = "Arm_1" } }
			return inv
		end)
		expect.equal(select(2, kit.s.admin:RestoreQuarantined(p, "OLD1", NOTE)), "invalid")

		local c = kit:grant(p)
		quarantine(kit, p, c.Uid)
		kit.data:Update(p, "Inventory", function(inv)
			for stat in inv.Quarantine[c.Uid].Data.Stats do
				inv.Quarantine[c.Uid].Data.Stats[stat] = 1e9 -- forged stat
			end
			return inv
		end)
		expect.equal(select(2, kit.s.admin:RestoreQuarantined(p, c.Uid, NOTE)), "invalid")
		expect.equal(#kit.s.admin:ListQuarantine(p), 2)
		expect.equal(kit.s.inventory:Count(p), 0)
	end)

	t.test("restore refuses duplicate uid and full inventory", function()
		local kit = TestKit.new()
		local p = kit:join()
		local c = kit:grant(p)
		-- Same uid in both places (bad data): refused, nothing overwritten.
		kit.data:Update(p, "Inventory", function(inv)
			inv.Quarantine[c.Uid] = { Reason = "test", Data = table.clone(inv.Components[c.Uid]) }
			return inv
		end)
		expect.equal(select(2, kit.s.admin:RestoreQuarantined(p, c.Uid, NOTE)), "duplicate_uid")

		local kit2 = TestKit.new()
		local q = kit2:join()
		local d = kit2:grant(q)
		quarantine(kit2, q, d.Uid)
		kit2.s.inventory.HasSpace = function()
			return false
		end
		expect.equal(select(2, kit2.s.admin:RestoreQuarantined(q, d.Uid, NOTE)), "full")
		expect.equal(#kit2.s.admin:ListQuarantine(q), 1)
	end)

	-- The audit list is capped so it can't grow forever.
	t.test("audit is capped", function()
		local kit = TestKit.new()
		local p = kit:join()
		for i = 1, AdminClass.MAX_AUDIT + 15 do
			kit.s.admin:GrantCurrency(p, "Scrap", 1, "n" .. i)
		end
		local list = kit.s.admin:GetAudit(p)
		expect.equal(#list, AdminClass.MAX_AUDIT)
		expect.equal(list[#list].Note, "n" .. (AdminClass.MAX_AUDIT + 15))
		expect.equal(list[1].Note, "n16")
	end)

	-- Players never receive the audit trail.
	t.test("audit is not sent to the client", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.admin:GrantCurrency(p, "Scrap", 1, NOTE)
		expect.equal(CoreRemotes.REPLICATED_AREAS.Audit, nil)
		local view = CoreRemotes.profileView(kit.s, p)
		expect.equal(view.Audit, nil)
	end)

	-- Actions on a player whose data isn't loaded fail cleanly.
	t.test("not loaded", function()
		local kit = TestKit.new()
		local stranger = TestKit.makePlayer()
		expect.equal(select(2, kit.s.admin:GrantCurrency(stranger, "Scrap", 1, NOTE)), "not_loaded")
		expect.equal(kit.s.admin:GetAudit(stranger), nil)
		expect.equal(kit.s.admin:ListQuarantine(stranger), nil)
	end)

	t.test("suspicion counts are readable", function()
		local kit = TestKit.new()
		local p = kit:join()
		kit.s.suspicion:Record(p, "ClickTooFast")
		kit.s.suspicion:Record(p, "ClickTooFast")
		expect.equal(kit.s.admin:GetSuspicion(p).ClickTooFast, 2)
	end)
end
