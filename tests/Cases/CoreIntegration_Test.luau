-- End-to-end tests through the Core remotes (fake remote objects, full Core wiring).
-- Covers: click via remote -> reward event, machine via remote, forged/invalid remote payloads,
-- data migration on load, and save-failure behaviour with the whole Core attached.
return function(t)
	local ServerScriptService = game:GetService("ServerScriptService")
	local TestKit = require(game:GetService("ServerStorage").UnitTest.TestKit)
	local CoreRemotes = require(ServerScriptService.Core.CoreRemotes)
	local Schema = require(ServerScriptService.Core.PlayerDataService.Schema)
	local expect = t.expect

	local function setup()
		local kit = TestKit.new()
		CoreRemotes.bind(kit.s)
		return kit, kit:join()
	end

	-- A click through the remote grants scrap and sends Core_ClickResult back.
	t.test("click remote rewards and replies", function()
		local kit, p = setup()
		kit.remotes.Core_Click.eventHandler(p, 1)
		expect.equal(kit.s.currency:Get(p, "Scrap"), 1)
		local fired = kit.remotes.Core_ClickResult.fired
		expect.equal(#fired, 1)
		expect.equal(fired[1].player, p)
		expect.equal(fired[1].args[1].Seq, 1)
	end)

	-- The client can't choose its reward: extra arguments are rejected outright.
	t.test("click with forged reward argument is rejected", function()
		local kit, p = setup()
		kit.remotes.Core_Click.eventHandler(p, 1, 1000000)
		kit.remotes.Core_Click.eventHandler(p, "1")
		kit.remotes.Core_Click.eventHandler(p, { Scrap = 1e9 })
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		-- The reply remote is created on first send, so "never sent" means it doesn't exist yet.
		local reply = kit.remotes.Core_ClickResult
		expect.equal(if reply then #reply.fired else 0, 0)
	end)

	-- Opening a machine through the remote returns the component, charged on the server.
	t.test("machine remote opens with server-side cost", function()
		local kit, p = setup()
		kit:give(p, "Scrap", 250)
		local reply = kit.remotes.Core_OpenMachine.OnServerInvoke(p, "ScrapHeap")
		expect.truthy(reply.ok)
		expect.truthy(kit.s.inventory:Owns(p, reply.Component.Uid))
		expect.equal(kit.s.currency:Get(p, "Scrap"), 0)
		local again = kit.remotes.Core_OpenMachine.OnServerInvoke(p, "ScrapHeap")
		expect.equal(again.ok, false)
		expect.equal(again.err, "insufficient")
	end)

	-- Equip through the remote validates ownership.
	t.test("equip remote checks ownership", function()
		local kit, p = setup()
		local q = kit:join()
		local theirs = kit:grant(q)
		local reply = kit.remotes.Core_EquipComponent.OnServerInvoke(p, 1, theirs.Uid)
		expect.equal(reply.ok, false)
		expect.equal(reply.err, "not_owned")
		local mine = kit:grant(p)
		expect.truthy(kit.remotes.Core_EquipComponent.OnServerInvoke(p, 1, mine.Uid).ok)
		expect.equal(kit.remotes.Core_EquipComponent.OnServerInvoke(p, 99, mine.Uid).err, "bad_request")
	end)

	-- Settings accept only declared keys and valid values.
	t.test("settings remote validates", function()
		local kit, p = setup()
		local invoke = kit.remotes.Core_UpdateSetting.OnServerInvoke
		expect.truthy(invoke(p, "MusicVolume", 0.3).ok)
		expect.equal(invoke(p, "MusicVolume", 7).err, "bad_value")
		expect.equal(invoke(p, "Admin", true).err, "bad_setting")
		expect.equal(kit.s.settings:Get(p).MusicVolume, 0.3)
	end)

	-- The tutorial flag starts off, saves through the settings remote, and reaches the profile view.
	t.test("tutorial done setting", function()
		local kit, p = setup()
		local invoke = kit.remotes.Core_UpdateSetting.OnServerInvoke
		expect.equal(kit.s.settings:Get(p).TutorialDone, false)
		expect.equal(kit.remotes.Core_GetProfile.OnServerInvoke(p).Profile.Settings.TutorialDone, false)
		expect.equal(invoke(p, "TutorialDone", "yes").err, "bad_value")
		expect.truthy(invoke(p, "TutorialDone", true).ok)
		expect.equal(kit.s.settings:Get(p).TutorialDone, true)
		expect.equal(kit.remotes.Core_GetProfile.OnServerInvoke(p).Profile.Settings.TutorialDone, true)
	end)

	-- The profile view contains what the UI needs.
	t.test("profile remote returns a client view", function()
		local kit, p = setup()
		local reply = kit.remotes.Core_GetProfile.OnServerInvoke(p)
		expect.truthy(reply.ok)
		expect.equal(reply.Profile.Currencies.Scrap, 0)
		expect.equal(reply.Profile.Click.Interval, kit.s.clicks:GetEffectiveInterval())
		expect.truthy(reply.Profile.Loadouts.List[1])
	end)

	-- v1 saves migrate to v2: currencies kept, old-format components quarantined (not deleted).
	t.test("v1 save migrates on load with Core attached", function()
		local kit = TestKit.new()
		local player = TestKit.makePlayer()
		local store = {
			data = {
				["User_" .. player.UserId] = {
					Data = {
						Version = 1,
						Currencies = { Scrap = 77, Credits = 5, Cores = 1 },
						Inventory = { Components = { OLD1 = { Uid = "OLD1", DefinitionId = "Arm_1", AcquiredAt = 1, Source = "Click" } } },
						Robots = {},
						Progression = {},
						Stats = { TotalClicks = 9, FirstJoin = 1, LastJoin = 1 },
					},
				},
			},
		}
		function store:UpdateAsync(key, fn)
			local value = fn(Schema.deepCopy(self.data[key]), nil)
			if value ~= nil then
				self.data[key] = Schema.deepCopy(value)
			end
			return value
		end
		kit.data._deps.store = store
		kit.data:_load(player)
		local data = kit.data:WaitForData(player)
		expect.equal(data.Version, Schema.CURRENT_VERSION)
		expect.equal(data.Currencies.Scrap, 77)
		expect.equal(data.Currencies.EventTokens, 0)
		expect.equal(data.Stats.TotalClicks, 9)
		expect.truthy(data.Inventory.Quarantine.OLD1)
		expect.equal(data.Inventory.Quarantine.OLD1.Data.DefinitionId, "Arm_1")
		expect.equal(next(data.Inventory.Components), nil)
		expect.equal(data.Loadouts.Active, 1)
	end)

	-- If saving fails, the leave save reports failure and nothing pretends it succeeded.
	t.test("save failure is reported, not hidden", function()
		local kit = TestKit.new()
		local player = TestKit.makePlayer()
		local store = { data = {}, failing = false }
		function store:UpdateAsync(key, fn)
			if self.failing then
				error("DataStore down")
			end
			local value = fn(Schema.deepCopy(self.data[key]), nil)
			if value ~= nil then
				self.data[key] = Schema.deepCopy(value)
			end
			return value
		end
		kit.data._deps.store = store
		kit.data:_load(player)
		kit:give(player, "Scrap", 50)
		store.failing = true
		local saved = kit.data:_save(kit.data._profiles[player], false)
		expect.falsy(saved)
		expect.equal(store.data["User_" .. player.UserId].Data.Currencies.Scrap, 0)
		store.failing = false
		expect.truthy(kit.data:_save(kit.data._profiles[player], false))
		expect.equal(store.data["User_" .. player.UserId].Data.Currencies.Scrap, 50)
	end)
end
