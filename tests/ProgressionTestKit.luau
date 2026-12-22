-- ProgressionTestKit: Person 4's whole economy on top of TestKit's isolated Core, with fake combat,
-- leaderboards, Robux store and joint saving. Nothing touches DataStores, real players or the real clock.
--
--   local kit = ProgressionTestKit.new({ configs = { Trading = {...} }, season = "Winter", saveNow = fn, noCommit = true })
--   local p = kit:join()                  -- loaded fake player, known to the economy
--   kit.eco.Upgrades:Buy(p, "ClickPower", 0)
--   kit:tick(5)                           -- 5 seconds pass, one Tick per second
--   kit:notices(p, "Milestone")           -- notices of one type sent to p
--   kit.combat                            -- .battles (started), :finish(i, winnerSide | "Draw")
--   kit.boards[storeName][userId]         -- shared leaderboard contents
--   kit.passes[userId][passId] = true     -- what "Roblox" says the player owns
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestKit = require(script.Parent.TestKit)
local Progression = ServerScriptService.Progression
local ProgressionRoot = require(Progression.ProgressionRoot)
local SeasonClock = require(Progression.SeasonClock)
local Scheduler = require(ServerScriptService.Services.WorldEventService.Scheduler)
local Seasons = require(ReplicatedStorage.Config.World.Seasons)

local Kit = {}
Kit.__index = Kit

local function methods(service, names)
	local t = {}
	for field, method in names do
		t[field] = function(...)
			return service[method](service, ...)
		end
	end
	return t
end

local function fakeCombat(kit)
	local combat = { battles = {}, busy = {}, fighters = {}, available = true, startError = nil }
	function combat:Available()
		return self.available
	end
	function combat:Fighter(player)
		local f = self.fighters[player]
		if f == false then
			return nil, "Incomplete"
		end
		return f or { Style = "Balanced", PowerRating = 100, Visual = {} }
	end
	function combat:IsBusy(player)
		return self.busy[player] == true
	end
	function combat:Start(a, b)
		if self.startError then
			return nil, self.startError
		end
		local id = "battle" .. (#self.battles + 1)
		table.insert(self.battles, { Id = id, A = a, B = b })
		self.busy[a], self.busy[b] = true, true
		return id
	end
	-- winner: "A", "B" or "Draw"; forfeit = that side walked out. Reports to both players, like combat does.
	function combat:finish(index, winner, forfeit)
		local battle = self.battles[index]
		for side, player in { A = battle.A, B = battle.B } do
			kit.eco:BattleFinished(player, {
				BattleId = battle.Id, Mode = "Tournament", Won = winner == side, Draw = winner == "Draw", Forfeit = forfeit == true,
			})
			self.busy[player] = nil
		end
	end
	return combat
end

-- The market's shared store, in memory. kit.marketFail.get / .update = true makes those calls error;
-- .afterWrite = true makes update store the change and then error (the answer is lost on the way back).
local function fakeMarketStore(self)
	self.marketRecords, self.marketIndex, self.marketFail = {}, {}, {}
	local function copy(v)
		return if type(v) == "table" then TestKit.deepCopy(v) else v
	end
	return {
		get = function(id)
			assert(not self.marketFail.get, "store down")
			return copy(self.marketRecords[id])
		end,
		update = function(id, fn)
			assert(not self.marketFail.update, "store down")
			local new = fn(copy(self.marketRecords[id]))
			if new ~= nil then
				self.marketRecords[id] = copy(new)
			end
			if self.marketFail.afterWrite then
				self.marketFail.afterWrite = false -- once: the next request gets its answer
				error("answer lost")
			end
			return copy(self.marketRecords[id])
		end,
		indexSet = function(id, entry, price)
			self.marketIndex[id] = { value = copy(entry), price = price }
		end,
		indexRemove = function(id)
			self.marketIndex[id] = nil
		end,
		indexRange = function(count)
			assert(not self.marketFail.index, "index down")
			local list = {}
			for _, item in self.marketIndex do
				table.insert(list, item)
			end
			table.sort(list, function(a, b)
				return a.price < b.price
			end)
			local values = {}
			for i = 1, math.min(count, #list) do
				values[i] = copy(list[i].value)
			end
			return values
		end,
	}
end

function Kit.new(opts)
	opts = opts or {}
	local base = TestKit.new({ seed = opts.seed or 1, getPolicy = opts.getPolicy })
	local self = setmetatable({
		base = base, s = base.s, data = base.data, players = {}, sent = {}, broadcasts = {}, boards = {}, boardsDown = false,
		passes = {}, prompts = {}, ids = 0, titles = {},
	}, Kit)

	local core = { rng = Random.new(opts.seed or 1), now = function()
		return base.time
	end, log = function(m)
		table.insert(base.logs, m)
	end }
	for _, part in {
		methods(base.data, { isLoaded = "IsLoaded", area = "GetArea", update = "Update" }),
		methods(base.s.currency, { get = "Get", add = "Add", spend = "Spend", canAfford = "CanAfford", purchase = "Purchase" }),
		methods(base.s.inventory, {
			components = "GetComponents", component = "GetComponent", count = "Count", capacity = "Capacity",
			grantPart = "GrantSpecific", transfer = "TransferComponent", takeOut = "TakeOut", putBack = "PutBack",
		}),
		methods(base.s.loadouts, { isEquipped = "IsEquipped" }),
		methods(base.s.boosts, { boosts = "GetActive", addBoost = "AddTimed" }),
		methods(base.s.modifiers, { luck = "GetLuck" }),
		methods(base.s.clicks, { clickState = "GetState" }),
		methods(base.s.machines, { openMachine = "OpenMachine" }),
		methods(base.s.policy, { isRestricted = "IsRestricted", isPaidTradingAllowed = "IsPaidTradingAllowed" }),
	} do
		for name, fn in part do
			core[name] = fn
		end
	end
	self.core = core
	self.combat = fakeCombat(self)

	local configs = ProgressionRoot.configs()
	for name, value in opts.configs or {} do
		configs[name] = value
	end
	self.configs = configs

	local realSeason = SeasonClock.new(Scheduler, Seasons)
	self.season = opts.season -- a season id forced on, "date" for the real calendar, or nil for none
	local function season(now)
		if self.season == "date" then
			return realSeason(now)
		elseif self.season then
			return { Id = self.season, Key = self.season .. "Test" .. (self.seasonRun or 1), EndsAt = now + 1000, Def = Seasons.Get(self.season) }
		end
		return nil
	end

	self.eco = ProgressionRoot.build({
		core = core,
		configs = configs,
		clock = function()
			return base.clock
		end,
		season = season,
		send = function(player, name, payload)
			table.insert(self.sent, { player = player, name = name, payload = payload })
		end,
		broadcast = function(name, payload)
			table.insert(self.broadcasts, { name = name, payload = payload })
		end,
		setTitle = function(player, text)
			self.titles[player] = text
		end,
		getPlayer = function(userId)
			return self.players[userId]
		end,
		boardStore = function(name)
			self.boards[name] = self.boards[name] or {}
			local board = self.boards[name]
			return {
				Raise = function(userId, value)
					assert(not self.boardsDown, "boards down")
					board[userId] = math.max(board[userId] or 0, value)
				end,
				Top = function(count)
					assert(not self.boardsDown, "boards down")
					local list = {}
					for userId, value in board do
						table.insert(list, { UserId = userId, Value = value })
					end
					table.sort(list, function(a, b)
						return a.Value > b.Value
					end)
					for i = #list, count + 1, -1 do
						table.remove(list, i)
					end
					return list
				end,
			}
		end,
		getNames = function(userIds)
			local names = {}
			for _, id in userIds do
				names[id] = "Name" .. id
			end
			return names
		end,
		rankedBoard = function()
			return self.ranked
		end,
		combat = self.combat,
		market = {
			OwnsPass = function(userId, passId)
				assert(not self.marketDown, "Roblox is down")
				return self.passes[userId] ~= nil and self.passes[userId][passId] == true
			end,
			PromptPass = function(player, id)
				table.insert(self.prompts, { player = player, kind = "Pass", id = id })
			end,
			PromptProduct = function(player, id)
				table.insert(self.prompts, { player = player, kind = "Product", id = id })
			end,
		},
		saveNow = opts.saveNow,
		commitTogether = if opts.noCommit then nil else opts.commitTogether or function(_, _, apply)
			return apply()
		end,
		newId = function()
			self.ids += 1
			return "id" .. self.ids
		end,
		marketStore = if opts.noMarket then nil else fakeMarketStore(self),
	})

	base.s.machines:SetUnlockCheck(function(player, poolId)
		return self.eco.Machines:IsUnlocked(player, poolId)
	end)
	base.s.modifiers:RegisterSource("Progression", function(player, kind)
		return self.eco:Modifier(player, kind)
	end)
	base.data.Changed:Connect(function(player, area)
		self.eco:DataChanged(player, area)
	end)
	base.s.currency.Changed:Connect(function(...)
		self.eco:CurrencyChanged(...)
	end)
	base.s.inventory.Changed:Connect(function(player, change)
		self.eco:InventoryChanged(player, change)
	end)
	return self
end

function Kit:join()
	local player = TestKit.makePlayer()
	player.AccountAge = 100
	self.base:join(player)
	self.players[player.UserId] = player
	self.eco:PlayerLoaded(player)
	return player
end

-- Leaves like the real game: releasing handlers, then unloaded.
function Kit:leave(player)
	self.eco:PlayerReleasing(player)
	self.data:_release(player)
	self.players[player.UserId] = nil
	self.eco:Forget(player)
end

function Kit:tick(seconds)
	for _ = 1, seconds or 1 do
		self.base.time += 1
		self.base.clock += 1
		self.eco:Tick()
	end
end

function Kit:give(player, currency, amount)
	self.base:give(player, currency, amount)
end

function Kit:balance(player, currency)
	return self.s.currency:Get(player, currency)
end

function Kit:set(player, area, fn)
	self.data:Update(player, area, function(a)
		fn(a)
		return a
	end)
end

function Kit:notices(player, noticeType)
	local list = {}
	for _, s in self.sent do
		if s.player == player and s.name == "Progression_Notice" and (noticeType == nil or s.payload.Type == noticeType) then
			table.insert(list, s.payload)
		end
	end
	return list
end

-- A copy of a shipped config with changes on top (one level deep).
function Kit.with(config, changes)
	local copy = TestKit.deepCopy(config)
	for k, v in changes do
		copy[k] = v
	end
	return copy
end

return Kit
