--!strict
--[[
	GameData (client adapter)
	Owner: Person 3 (World, UI and Events)

	The ONLY place UI reads player data from and sends requests through.
	It wraps Person 1's CoreClient (SHARED_CONTRACTS.md section 9) and turns
	Core's data into the shapes the screens draw. Nothing here decides an
	outcome: every request is sent to the server, and the UI shows what the
	server sends back.

	Mapping to Core:
	  slots        Config.Components.Categories (five)
	  items        profile.Components (each copy has its own Rarity, Stats, Mutation, Variant)
	  robots       profile.Loadouts.List (a robot = a saved loadout; names and fighting
	               style are Person 2's, so robots are shown as "Robot 1", "Robot 2", ...)
	  discovered   profile.Collection.Discovered
	  machines     Config.LootPools (enabled pools); odds from CoreClient.GetOdds
	  robot stats  not shown: combat (Person 2) computes them. The UI lists the
	               equipped parts' own stats instead.

	GameData.Start() must be called once (UIMain does it).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CoreClient = require(ReplicatedStorage.Shared.CoreClient)
local Components = require(ReplicatedStorage.Config.Components)
local LootPools = require(ReplicatedStorage.Config.LootPools)
local Currencies = require(ReplicatedStorage.Config.Currencies)
local PartEconomy = require(ReplicatedStorage.Config.PartEconomy)
local MachineBatch = require(ReplicatedStorage.Config.MachineBatch)
local Weld = require(ReplicatedStorage.Config.Weld)

local GameData = {}

local changed = Instance.new("BindableEvent")
-- what: "Currencies" | "Inventory" | "Robots" | "Collection" | "Station" | "Shop" | "Controllers" | "Settings" | "Ready"
GameData.Changed = changed.Event
-- Fired with Core's ClickResult { Scrap, Crit, Combo, Auto, ... } once the server has paid a click.
GameData.ClickConfirmed = CoreClient.ClickConfirmed

export type Definition = { Id: string, DisplayName: string, Slot: string, ModelRef: string?, Season: string?, Boss: number?, Contender: number?, Limited: boolean?, MinRarity: string, MaxRarity: string }
export type Item = {
	Uid: string,
	DefinitionId: string,
	DisplayName: string,
	Slot: string,
	Rarity: string,
	Stats: { [string]: number },
	Mutation: string, -- "None" or a Config.Mutations id
	Variant: string, -- a definition variant id, e.g. "Standard"
	Look: string?, -- the style the UI highlights: the mutation if any, else a non-standard variant
	Serial: number?,
	EditionCap: number?,
	Locked: boolean,
	AcquiredAt: number,
	Condition: number, -- 1..100 (PartMath.conditionLabel)
	Level: number, -- upgrade level, 0..Config.PartEconomy.Upgrade.MaxLevel
	Raw: any, -- Core's component, for PartMath prices
	Tag: string?, -- where it is from: "Winter 2026", "Limited"
	Model: any, -- what its picture shows (Components.PartIcon)
}
export type Robot = { Id: number, Name: string, Parts: { [string]: string }, Active: boolean }
export type Machine = {
	Id: string,
	DisplayName: string,
	Price: { Currency: string, Amount: number },
	PaidRandom: boolean,
	Rotation: string?, -- "Limited" or "Season": its parts change with time
	Entries: { { DefinitionId: string, Weight: number } },
}
export type OddsRow = { DefinitionId: string, Rarity: string, Percent: number }
export type Odds = { Luck: number, Items: { OddsRow }, Pity: { { Rarity: string, Threshold: number } }? }

-- Player-facing text for Core's error codes (SHARED_CONTRACTS.md sections 6 and 7).
local ERRORS = {
	insufficient = "Not enough %s",
	full = "Inventory full",
	restricted = "Not available for your account",
	machine_locked = "Locked",
	disabled = "Closed right now",
	sold_out = "Sold out",
	not_loaded = "Still loading, try again",
	network = "Couldn't reach the server",
	max_loadouts = "No free robot slots",
	not_owned = "You don't own that part",
	invalid_component = "That part can't be used",
	last_loadout = "You need at least one robot",
	locked = "That part is locked",
	equipped = "Take it off your robot first",
	max_level = "Already at max level",
	restocked = "The shop just restocked, take another look",
	bought = "You already bought that one",
	bad_offer = "That isn't for sale any more",
	owned = "You already own that one",
	stale = "That just changed, try again",
	max_condition = "Repairs can't improve it any further",
	not_welding = "Stand at your welding station",
	nothing = "Nothing to open",
	not_done = "That isn't finished yet",
	claimed = "You already claimed that",
	Complete = "You have every style",
	NotLoaded = "Still loading, try again",
	rate_limited = "One moment, try again",
	busy = "One moment, try again",
	cooldown = "One moment, try again",
	complete = "You have everything in there",
	bad_item = "That isn't available",
	salvage_only = "Scrap Heap parts can only be salvaged",
}

function GameData.ErrorText(err: string?, currency: string?): string
	local template = err and ERRORS[err] or "Something went wrong"
	-- The currency as its picture and name (CurrencyIcon.line; CurrencyIcon.plain makes it words only).
	local name = if currency and Currencies.Info[currency] then "{" .. currency .. "}" else currency or ""
	return (string.format(template, name))
end

----------------------------------------------------------------------
-- Reads
----------------------------------------------------------------------

local DEFINITIONS: { [string]: Definition } = {}
for id, d in Components.Definitions do
	DEFINITIONS[id] = {
		Id = id, DisplayName = d.DisplayName, Slot = d.Category, ModelRef = d.ModelRef,
		Season = d.Season, Boss = d.Boss, Contender = d.Contender, Limited = d.Limited, MinRarity = d.MinRarity, MaxRarity = d.MaxRarity,
	}
end

function GameData.IsReady(): boolean
	return CoreClient.GetProfile() ~= nil
end

function GameData.GetSlots(): { string }
	return Components.Categories
end

function GameData.GetDefinition(id: string): Definition?
	return DEFINITIONS[id]
end

function GameData.GetDefinitions(): { [string]: Definition }
	return DEFINITIONS
end

local function toItem(c: any): Item?
	local def = DEFINITIONS[c.DefinitionId]
	if not def then
		return nil
	end
	local mutation = if type(c.Mutation) == "string" then c.Mutation else "None"
	local variant = if type(c.Variant) == "string" then c.Variant else "Standard"
	return {
		Uid = c.Uid,
		DefinitionId = c.DefinitionId,
		DisplayName = def.DisplayName,
		Slot = def.Slot,
		Rarity = c.Rarity,
		Stats = c.Stats or {},
		Mutation = mutation,
		Variant = variant,
		Look = if mutation ~= "None" then mutation elseif variant ~= "Standard" then variant else nil,
		Serial = c.Serial,
		EditionCap = c.EditionCap,
		Locked = c.Locked == true,
		AcquiredAt = c.AcquiredAt or 0,
		Condition = if type(c.Condition) == "number" then c.Condition else 50,
		Level = if type(c.Level) == "number" then c.Level else 0,
		Raw = c,
		Tag = if type(c.Tag) == "string" then c.Tag else nil,
		Model = {
			DefinitionId = c.DefinitionId,
			Rarity = c.Rarity,
			Variant = variant,
			Mutation = mutation,
			Seed = type(c.Visual) == "table" and c.Visual.Seed or nil,
			Condition = c.Condition,
		},
	}
end
GameData.ToItem = toItem

function GameData.GetInventory(): { [string]: Item }
	local profile = CoreClient.GetProfile()
	local items = {}
	if profile then
		for uid, c in profile.Components do
			local item = toItem(c)
			if item then
				items[uid] = item
			end
		end
	end
	return items
end

function GameData.GetCapacity(): (number, number)
	local profile = CoreClient.GetProfile()
	if not profile then
		return 0, 0
	end
	local n = 0
	for _ in profile.Components do
		n += 1
	end
	return n, profile.Capacity or 0
end

function GameData.GetRobots(): { Robot }
	local profile = CoreClient.GetProfile()
	local robots = {}
	if profile and profile.Loadouts then
		for i, loadout in profile.Loadouts.List do
			table.insert(robots, {
				Id = i,
				Name = "Robot " .. i,
				Parts = loadout.Slots or {},
				Active = profile.Loadouts.Active == i,
			})
		end
	end
	return robots
end

function GameData.GetMaxRobots(): number
	local profile = CoreClient.GetProfile()
	return profile and profile.MaxLoadouts or 0
end

function GameData.GetCurrencies(): { [string]: number }
	local profile = CoreClient.GetProfile()
	return profile and profile.Currencies or { Scrap = 0, Credits = 0, Cores = 0 }
end

-- The player's welding station.
function GameData.GetStation(): { Level: number }
	local profile = CoreClient.GetProfile()
	return { Level = Weld.level(profile and profile.Station) }
end

-- The parts shop's stock (Core_GetShop), or nil until the server has sent it.
local shop: any = nil
local shopBought: { [string]: boolean } = {}
function GameData.GetShop(): any
	return shop
end

function GameData.IsShopBought(index: number): boolean
	return shopBought[tostring(index)] == true
end

-- The player's controllers: { Owned = { [id] = true }, Equipped = id? } (Config.Controllers).
function GameData.GetControllers(): { Owned: { [string]: boolean }, Equipped: string? }
	local profile = CoreClient.GetProfile()
	return profile and profile.Controllers or { Owned = {} }
end

-- How many capsules the player could open right now: money, free space and the most one request may ask for.
function GameData.GetMaxOpens(machine: Machine): number
	local used, capacity = GameData.GetCapacity()
	local money = GameData.GetCurrencies()[machine.Price.Currency] or 0
	local affordable = if machine.Price.Amount > 0 then math.floor(money / machine.Price.Amount) else MachineBatch.Max
	return math.clamp(math.min(affordable, capacity - used), 0, MachineBatch.Max)
end

-- Definition ids the player has ever owned, with the best rarity found.
function GameData.GetDiscovered(): { [string]: { Count: number, Rarities: { [string]: boolean } } }
	local profile = CoreClient.GetProfile()
	return profile and profile.Collection and profile.Collection.Discovered or {}
end

function GameData.IsEquipped(uid: string): boolean
	for _, robot in GameData.GetRobots() do
		for _, partUid in robot.Parts do
			if partUid == uid then
				return true
			end
		end
	end
	return false
end

-- The active robot as RobotRig draws it: { [slot] = Model }.
function GameData.GetActiveVisual(): any
	local inventory = GameData.GetInventory()
	local visual = {}
	for _, robot in GameData.GetRobots() do
		if robot.Active then
			for slot, uid in robot.Parts do
				visual[slot] = inventory[uid] and inventory[uid].Model
			end
		end
	end
	return visual
end

local CURRENCY_ORDER = { Scrap = 1, Credits = 2, Cores = 3, EventTokens = 4 }

function GameData.GetMachines(): { Machine }
	local machines = {}
	for id, pool in LootPools do
		if type(pool) == "table" and pool.Enabled and pool.Cost then
			table.insert(machines, {
				Id = id,
				DisplayName = pool.DisplayName,
				Price = { Currency = pool.Cost.Currency, Amount = pool.Cost.Amount },
				PaidRandom = pool.PaidRandom == true,
				Rotation = pool.Rotation,
				Entries = pool.Entries,
			})
		end
	end
	table.sort(machines, function(a, b)
		local ca, cb = CURRENCY_ORDER[a.Price.Currency] or 99, CURRENCY_ORDER[b.Price.Currency] or 99
		if ca ~= cb then
			return ca < cb
		end
		return a.Price.Amount < b.Price.Amount
	end)
	return machines
end

-- Yields. The server's odds for this player right now (luck included); exactly what the next open uses.
function GameData.GetOdds(machineId: string): Odds?
	local reply = CoreClient.GetOdds(machineId)
	if not reply.ok or type(reply.Odds) ~= "table" then
		return nil
	end
	local rows = table.clone(reply.Odds.Items or {})
	return { Luck = reply.Odds.Luck or 1, Items = rows, Pity = reply.Odds.Pity }
end

----------------------------------------------------------------------
-- Requests (intent only; the server decides the outcome)
----------------------------------------------------------------------

function GameData.RequestClick(): boolean
	return CoreClient.Click()
end

-- Yields. Returns ok, err.
function GameData.RequestEquip(robotId: number, uid: string): (boolean, string?)
	local reply = CoreClient.Equip(robotId, uid)
	return reply.ok == true, reply.err
end

function GameData.RequestUnequip(robotId: number, slot: string): (boolean, string?)
	local reply = CoreClient.Unequip(robotId, slot)
	return reply.ok == true, reply.err
end

function GameData.RequestSetActiveRobot(robotId: number): (boolean, string?)
	local reply = CoreClient.SetActiveLoadout(robotId)
	return reply.ok == true, reply.err
end

function GameData.RequestNewRobot(): (boolean, string?)
	local reply = CoreClient.CreateLoadout()
	return reply.ok == true, reply.err
end

function GameData.RequestDeleteRobot(robotId: number): (boolean, string?)
	local reply = CoreClient.DeleteLoadout(robotId)
	return reply.ok == true, reply.err
end

function GameData.RequestLock(uid: string, locked: boolean): (boolean, string?)
	local reply = CoreClient.SetLocked(uid, locked)
	return reply.ok == true, reply.err
end

function GameData.RequestUpgrade(uid: string): (boolean, string?)
	local reply = CoreClient.UpgradeComponent(uid)
	return reply.ok == true, reply.err
end

-- Raises a part's condition for Scrap (PartMath.repairCost).
function GameData.RequestRepair(uid: string): (boolean, string?)
	local reply = CoreClient.RepairComponent(uid)
	return reply.ok == true, reply.err
end

-- Buys the station's next level. `level` is the one the player is looking at.
function GameData.RequestUpgradeStation(level: number): (boolean, string?)
	local reply = CoreClient.UpgradeStation(level)
	return reply.ok == true, reply.err
end

-- Buys one of the shop's parts. `window` is the stock the player is looking at.
function GameData.RequestBuyShopPart(window: number, index: number): (boolean, string?)
	local reply = CoreClient.BuyShopPart(window, index)
	if (reply.ok or reply.err == "bought") and shop and shop.Window == window then
		shopBought[tostring(index)] = true
		changed:Fire("Shop")
	end
	return reply.ok == true, reply.err
end

-- Buys one of the shop's controllers; the first one is equipped at once.
function GameData.RequestBuyController(window: number, index: number): (boolean, string?)
	local reply = CoreClient.BuyController(window, index)
	return reply.ok == true, reply.err
end

function GameData.RequestEquipController(id: string?): (boolean, string?)
	local reply = CoreClient.EquipController(id)
	return reply.ok == true, reply.err
end

-- Salvage ("Salvage") or sell ("Sell") parts, in batches the server accepts. Returns ok, total paid, err.
function GameData.RequestRecycle(kind: string, uids: { string }): (boolean, number, string?)
	local batch = PartEconomy.Value.MaxBatch or 50
	local total = 0
	for i = 1, #uids, batch do
		local chunk = table.move(uids, i, math.min(i + batch - 1, #uids), 1, {})
		local reply
		for _ = 1, 4 do -- a big clear-out can outrun the server's request limit: wait and go on
			reply = if kind == "Sell" then CoreClient.SellComponents(chunk) else CoreClient.SalvageComponents(chunk)
			if reply.ok or reply.err ~= "rate_limited" then
				break
			end
			task.wait(1.2)
		end
		if not reply.ok then
			return false, total, reply.err
		end
		total += (if kind == "Sell" then reply.Credits else reply.Scrap) or 0
	end
	return true, total, nil
end

-- Yields until the server answers. On success returns the component the server ACTUALLY granted.
function GameData.RequestOpenMachine(machineId: string): (boolean, Item?, string?, boolean?, number?)
	local reply = CoreClient.OpenMachine(machineId)
	if not reply.ok then
		return false, nil, reply.err, nil, nil
	end
	return true, toItem(reply.Component), nil, reply.IsNewDiscovery == true, tonumber(reply.DiscoveryReward) or 0
end

-- Opens several at once. Returns what the server granted (it may stop early, then err says why).
function GameData.RequestOpenMachines(machineId: string, count: number): ({ Item }, number, string?)
	local reply = CoreClient.OpenMachines(machineId, count)
	local items, reward = {}, 0
	if reply.ok and type(reply.Results) == "table" then
		for _, one in reply.Results do
			local item = toItem(one.Component)
			if item then
				table.insert(items, item)
			end
			reward += tonumber(one.DiscoveryReward) or 0
		end
	end
	return items, reward, reply.err
end

----------------------------------------------------------------------

local started = false
function GameData.Start()
	if started then
		return
	end
	started = true
	CoreClient.Ready:Connect(function()
		changed:Fire("Ready")
		changed:Fire("Currencies")
		changed:Fire("Inventory")
		changed:Fire("Robots")
	end)
	CoreClient.ClickConfirmed:Connect(function()
		changed:Fire("Currencies")
	end)
	CoreClient.ShopRestocked:Connect(function(stock)
		shop, shopBought = stock, {}
		changed:Fire("Shop")
		changed:Fire("ShopRestocked")
	end)
	task.spawn(function()
		while shop == nil do
			local reply = CoreClient.GetShop()
			if reply.ok and shop == nil then
				shop, shopBought = reply.Stock, reply.Bought or {}
				changed:Fire("Shop")
			elseif not reply.ok then
				task.wait(3)
			end
		end
	end)
	CoreClient.InventoryChanged:Connect(function()
		changed:Fire("Inventory")
	end)
	CoreClient.DataChanged:Connect(function(area)
		if area == "Currencies" then
			changed:Fire("Currencies")
		elseif area == "Limits" then
			changed:Fire("Inventory") -- room for more parts
		elseif area == "Loadouts" then
			changed:Fire("Robots")
		elseif area == "Collection" then
			changed:Fire("Collection")
		elseif area == "Station" then
			changed:Fire("Station")
		elseif area == "Controllers" then
			changed:Fire("Controllers")
		elseif area == "Settings" then
			changed:Fire("Settings")
		end
	end)
	CoreClient.Start()
end

return GameData
