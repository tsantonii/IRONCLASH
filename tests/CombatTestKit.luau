-- CombatTestKit: fakes for combat tests, shaped like Core's interfaces (SHARED_CONTRACTS v0.3 sections
-- 2.4 and 7). Nothing touches DataStores, real players, remotes or the real clock.
--   local kit = CombatTestKit.new()
--   local p = kit:player({ rarity = "Rare", quality = 0.5 })   -- loaded, with a complete loadout
--   kit.clock += 5
local ServerScriptService = game:GetService("ServerScriptService")
local Combat = ServerScriptService.Combat
local RobotService = require(Combat.RobotService)
local BattleService = require(Combat.BattleService)
local SavedRobots = require(Combat.SavedRobots)
local Opponents = require(Combat.Opponents)

local CombatTestKit = {}
CombatTestKit.__index = CombatTestKit

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in pairs(v) do
		c[k] = deepCopy(x)
	end
	return c
end
CombatTestKit.deepCopy = deepCopy

-- A five-part loadout: every category at one rarity and quality, Mk1 or Apex line, with overrides.
function CombatTestKit.parts(rarity: string?, quality: number?, line: string?, overrides: any?)
	local result = {}
	for _, category in { "Skeleton", "Systems", "Neuroptics", "Wiring", "Shell" } do
		local o = overrides and overrides[category] or {}
		local part = Opponents.BuildPart({
			DefinitionId = category .. "_" .. (o.line or line or "Mk1"),
			Rarity = o.rarity or rarity or "Common",
			Quality = o.quality or quality or 0.5,
		})
		part.Uid = category .. "_uid_" .. tostring(math.random(1, 1e9))
		result[category] = part
	end
	return result
end

function CombatTestKit.new(opts: any?)
	opts = opts or {}
	local self = setmetatable({ clock = 1000, seed = 0, sent = {}, broadcasts = {}, rings = {}, finished = {}, data = {}, loadouts = {}, nextUserId = 100 }, CombatTestKit)
	local kit = self
	self.playerData = {
		WaitForData = function(player)
			local d = kit.data[player.UserId]
			return d and deepCopy(d) or nil
		end,
		Update = function(player, area, fn)
			local d = kit.data[player.UserId]
			assert(d, "not loaded")
			-- Like Core, refuse update functions that wait.
			local co = coroutine.create(fn)
			local ok, result = coroutine.resume(co, deepCopy(d[area]))
			if not ok then
				error(result, 0)
			end
			assert(coroutine.status(co) == "dead", "Update fn must not yield")
			assert(type(result) == "table", "Update fn must return a table")
			d[area] = result
		end,
	}
	self.loadoutService = {
		GetLoadouts = function(player)
			local l = kit.loadouts[player.UserId]
			if not l then
				return nil
			end
			local list = {}
			for i, slots in l.List do
				list[i] = { Slots = slots }
			end
			return { Active = l.Active, List = list }
		end,
		GetActiveLoadout = function(player)
			local l = kit.loadouts[player.UserId]
			return l and deepCopy(l.List[l.Active]) or nil
		end,
	}
	self.robots = RobotService.new({
		PlayerData = self.playerData,
		Loadouts = self.loadoutService,
		Now = function()
			return kit.clock
		end,
		FilterName = opts.FilterName or function(_, text)
			if text == "FAIL" then
				return nil
			end
			return (string.gsub(text, "badword", "#######"))
		end,
	})
	-- opts.saved: saved robots on (local only), or opts.store: a fake shared store (see CombatTestKit.FakeStore).
	if opts.saved or opts.store then
		self.saved = SavedRobots.new({ Store = opts.store or false, Now = function()
			return kit.clock
		end })
	end
	self.battles = BattleService.new({
		Robots = self.robots,
		SavedRobots = self.saved,
		OnRatingChanged = opts.onRating,
		Now = function()
			return kit.clock
		end,
		NewSeed = function()
			kit.seed += 1
			return kit.seed
		end,
		Send = function(player, name, payload)
			table.insert(kit.sent, { player = player, name = name, payload = payload })
		end,
		Broadcast = function(name, payload)
			table.insert(kit.broadcasts, { name = name, payload = payload })
		end,
		GetRings = function()
			return kit.rings
		end,
		OnBattleFinished = function(player, outcome)
			table.insert(kit.finished, { player = player, outcome = outcome })
		end,
		GetWorld = function()
			return kit.world or {}
		end,
	})
	return self
end

-- A fake player with loaded data and one complete loadout (or the given parts).
function CombatTestKit:player(opts: any?)
	opts = opts or {}
	self.nextUserId += 1
	local p = { UserId = self.nextUserId, Name = "Player" .. self.nextUserId, Parent = true }
	self.data[p.UserId] = { Robots = opts.robots or {} }
	local parts = opts.parts or CombatTestKit.parts(opts.rarity, opts.quality, opts.line)
	self.loadouts[p.UserId] = { Active = 1, List = { parts } }
	return p
end

function CombatTestKit:sentTo(player: any, name: string): { any }
	local list = {}
	for _, s in self.sent do
		if s.player == player and s.name == name then
			table.insert(list, s.payload)
		end
	end
	return list
end

-- Advances the clock past every battle's end and runs Update.
function CombatTestKit:finishAll()
	self.clock += 1000
	self.battles:Update()
end

-- A fake MemoryStore sorted map shared by several kits ("servers"). fail = true makes every call error.
function CombatTestKit.FakeStore()
	local store = { items = {}, fail = false }
	function store.Set(key, value, sortKey)
		if store.fail then
			error("store down")
		end
		store.items[key] = { value = deepCopy(value), sortKey = sortKey }
	end
	function store.Range(minSort, maxSort, count)
		if store.fail then
			error("store down")
		end
		local list = {}
		for _, item in store.items do
			if item.sortKey > minSort and item.sortKey < maxSort and #list < count then
				table.insert(list, deepCopy(item.value))
			end
		end
		return list
	end
	return store
end

return CombatTestKit
