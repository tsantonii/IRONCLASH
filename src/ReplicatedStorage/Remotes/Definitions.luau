--!strict
--[[
	Remote Definitions
	Owner: Person 1 (Core). Other areas ADD their remotes here through a PR (see SHARED_CONTRACTS.md section 4).

	Every remote in the game is declared here. Nobody creates RemoteEvents/RemoteFunctions anywhere else.
	The server creates the instances (Net.server) and binds handlers through Core's RemoteGuard,
	which enforces Args and Rate before your handler runs.

	Fields:
	  Kind       "Event" (RemoteEvent) | "Function" (RemoteFunction, client -> server only)
	  From       "Client" (client sends) | "Server" (server sends, Events only)
	  Args       list of Shared.Validate arg specs (client -> server only). Extra args are rejected.
	  Rate       { Capacity, PerSecond }: per-player token bucket (client -> server only)
	  Exclusive  true = drop a request while the same player's previous one is still running
	             (use for handlers that yield, e.g. ones that touch DataStores)

	Naming: Area_Action.
]]

local Components = require(script.Parent.Parent.Config.Components)
local Inventory = require(script.Parent.Parent.Config.Inventory)
local PartEconomy = require(script.Parent.Parent.Config.PartEconomy)

local MachineBatch = require(script.Parent.Parent.Config.MachineBatch)
local PartShop = require(script.Parent.Parent.Config.PartShop)
local Controllers = require(script.Parent.Parent.Config.Controllers)
local Weld = require(script.Parent.Parent.Config.Weld)

local UID = { Type = "string", MaxLength = 64 }
local UID_LIST = { Type = "list", Of = UID, MaxItems = PartEconomy.Value.MaxBatch }
local LOADOUT_INDEX = { Type = "integer", Min = 1, Max = Inventory.MaxLoadouts }
local POOL_ID = { Type = "string", MaxLength = 40 }

local Definitions = {
	---------------------------------------------------------------- Core: clicking
	-- seq: client click counter, strictly increasing. Used ONLY to drop duplicates, never for timing.
	Core_Click = {
		Kind = "Event",
		From = "Client",
		Args = { { Type = "integer", Min = 1, Max = 2 ^ 31 - 1 } },
		Rate = { Capacity = 20, PerSecond = 15 }, -- flood guard; the real limit is ClickService's interval
	},
	-- (result: ClickResult) sent after each ACCEPTED click. Rejected clicks get no reply.
	-- Accessibility auto-clicks (made by the server) arrive here too, with Seq = 0 and Auto = true.
	Core_ClickResult = { Kind = "Event", From = "Server" },

	---------------------------------------------------------------- Core: machines and odds
	-- (poolId) -> { ok = true, Component, IsNewDiscovery, DiscoveryReward } | { ok = false, err }
	Core_OpenMachine = {
		Kind = "Function",
		From = "Client",
		Args = { POOL_ID },
		Rate = { Capacity = 3, PerSecond = 2 },
		Exclusive = true,
	},
	-- (poolId, count) -> { ok = true, Results = { { Component, IsNewDiscovery, DiscoveryReward } }, err? } | { ok = false, err }
	-- Opens up to count machines one after the other; err says why it stopped early (e.g. out of money).
	Core_OpenMachines = {
		Kind = "Function",
		From = "Client",
		Args = { POOL_ID, { Type = "integer", Min = 1, Max = MachineBatch.Max } },
		Rate = { Capacity = 2, PerSecond = 0.5 },
		Exclusive = true,
	},
	-- (level the player is looking at) -> { ok, err? }   buys the welding station's next level (Scrap)
	Core_UpgradeStation = {
		Kind = "Function",
		From = "Client",
		Args = { { Type = "integer", Min = 1, Max = Weld.MaxLevel } },
		Rate = { Capacity = 4, PerSecond = 1 },
	},
	-- () -> { ok = true, Stock = { Window, EndsAt, Offers = { { Index, Component, Price, Special, Premium } } }, Bought = { [index string] = true } }
	Core_GetShop = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 4, PerSecond = 0.5 } },
	-- (window the player is looking at, offer index) -> { ok, Component?, err? }   buys a part from the parts shop (Credits)
	Core_BuyShopPart = {
		Kind = "Function",
		From = "Client",
		Args = { { Type = "integer", Min = 0, Max = 2 ^ 31 - 1 }, { Type = "integer", Min = 1, Max = #PartShop.Slots } },
		Rate = { Capacity = 4, PerSecond = 2 },
	},
	-- (window the player is looking at, offer index in Stock.Controllers) -> { ok, err? }   buys a controller (Credits)
	Core_BuyController = {
		Kind = "Function",
		From = "Client",
		Args = { { Type = "integer", Min = 0, Max = 2 ^ 31 - 1 }, { Type = "integer", Min = 1, Max = Controllers.Offers } },
		Rate = { Capacity = 4, PerSecond = 2 },
	},
	-- (controller id, or nothing to take it off) -> { ok, err? }
	Core_EquipController = {
		Kind = "Function",
		From = "Client",
		Args = { { Type = "enum", Values = Controllers.Order, Optional = true } },
		Rate = { Capacity = 6, PerSecond = 3 },
	},
	-- (Stock) to everyone when the parts shop gets new parts
	Core_ShopRestocked = { Kind = "Event", From = "Server" },
	-- (poolId) -> { ok = true, Odds } | { ok = false, err }   (odds include the caller's luck)
	Core_GetOdds = { Kind = "Function", From = "Client", Args = { POOL_ID }, Rate = { Capacity = 5, PerSecond = 2 } },

	---------------------------------------------------------------- Core: profile and inventory
	-- () -> { ok = true, Profile } : full client view, used once on join
	Core_GetProfile = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.2 } },
	-- (loadoutIndex, componentUid) -> { ok, err? }
	Core_EquipComponent = {
		Kind = "Function",
		From = "Client",
		Args = { LOADOUT_INDEX, UID },
		Rate = { Capacity = 10, PerSecond = 5 },
	},
	-- (loadoutIndex, category) -> { ok, err? }
	Core_UnequipSlot = {
		Kind = "Function",
		From = "Client",
		Args = { LOADOUT_INDEX, { Type = "enum", Values = Components.Categories } },
		Rate = { Capacity = 10, PerSecond = 5 },
	},
	-- (loadoutIndex) -> { ok, err? }
	Core_SetActiveLoadout = { Kind = "Function", From = "Client", Args = { LOADOUT_INDEX }, Rate = { Capacity = 5, PerSecond = 2 } },
	-- () -> { ok, Index?, err? }
	Core_CreateLoadout = { Kind = "Function", From = "Client", Args = {}, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (loadoutIndex) -> { ok, err? }   err "last_loadout" if it's the only preset
	Core_DeleteLoadout = { Kind = "Function", From = "Client", Args = { LOADOUT_INDEX }, Rate = { Capacity = 3, PerSecond = 0.5 } },
	-- (componentUid) -> { ok, Component?, err? }   +1 upgrade level for Credits
	Core_UpgradeComponent = { Kind = "Function", From = "Client", Args = { UID }, Rate = { Capacity = 10, PerSecond = 4 } },
	-- (componentUid) -> { ok, Component?, err? }   raises a part's condition for Scrap
	Core_RepairComponent = { Kind = "Function", From = "Client", Args = { UID }, Rate = { Capacity = 10, PerSecond = 4 } },
	-- ({ componentUid }) -> { ok, Scrap?, Count?, err? }   destroys the parts for Scrap
	Core_SalvageComponents = { Kind = "Function", From = "Client", Args = { UID_LIST }, Rate = { Capacity = 4, PerSecond = 1 } },
	-- ({ componentUid }) -> { ok, Credits?, Count?, err? }   destroys the parts for Credits
	Core_SellComponents = { Kind = "Function", From = "Client", Args = { UID_LIST }, Rate = { Capacity = 4, PerSecond = 1 } },
	-- (componentUid, locked) -> { ok, err? }   locked components can't be removed/traded
	Core_SetComponentLocked = {
		Kind = "Function",
		From = "Client",
		Args = { UID, { Type = "boolean" } },
		Rate = { Capacity = 10, PerSecond = 5 },
	},
	-- (settingId, value) -> { ok, err? }
	Core_UpdateSetting = {
		Kind = "Function",
		From = "Client",
		Args = { { Type = "string", MaxLength = 32 }, { Type = "primitive", MaxLength = 32 } },
		Rate = { Capacity = 10, PerSecond = 3 },
	},

	---------------------------------------------------------------- Core: server -> client
	-- (area: string, snapshot: table) after an area changes (coalesced per frame)
	Core_DataChanged = { Kind = "Event", From = "Server" },
	-- ({ Added = { ComponentInstance }, Removed = { Uid } })
	Core_InventoryChanged = { Kind = "Event", From = "Server" },
	-- (modifiers: { [id]: EventModifier }) when global event/weather modifiers change
	Core_ModifiersChanged = { Kind = "Event", From = "Server" },
}

-- Person 2 (Combat): combat's remotes, declared in Remotes.CombatDefinitions.
for name, definition in require(script.Parent.CombatDefinitions) :: any do
	assert(Definitions[name] == nil, "duplicate remote name: " .. name)
	Definitions[name] = definition
end

-- Person 4 (Economy and Progression): declared in Remotes.ProgressionDefinitions.
for name, definition in require(script.Parent.ProgressionDefinitions) :: any do
	assert(Definitions[name] == nil, "duplicate remote name: " .. name)
	Definitions[name] = definition
end

return Definitions
