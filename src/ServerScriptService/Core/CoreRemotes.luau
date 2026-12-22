--!strict
--[[
	CoreRemotes
	Owner: Person 1 (Core)

	Binds Core's client -> server remotes to the services (through RemoteGuard)
	and replicates Core data to each player's client:
	  * Core_DataChanged(area, snapshot) for REPLICATED_AREAS, coalesced to once per frame per area,
	    plus area "Limits" = { MaxLoadouts, Capacity } when upgrades or live bonuses change them
	  * Core_InventoryChanged({ Added, Removed }) from InventoryService
	  * Core_ModifiersChanged(active) from EventModifierService

	Robots, Progression, Tournaments and Entitlements are NOT replicated here:
	their owners send what their UI needs (they may hold values players shouldn't see).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClickConfig = require(ReplicatedStorage.Config.Click)

local CoreRemotes = {}

CoreRemotes.REPLICATED_AREAS = {
	Currencies = true,
	Loadouts = true,
	Collection = true,
	Boosts = true,
	Settings = true,
	Stats = true,
	Upgrades = true,
	Station = true,
	Controllers = true,
	Rng = true,
}

local function result(ok: boolean, err: string?)
	return { ok = ok, err = err }
end

-- The player's current limits (upgrades + live bonuses).
function CoreRemotes.limitsView(s: any, player: any): any
	return { MaxLoadouts = s.loadouts:MaxLoadouts(player), Capacity = s.inventory:Capacity(player) }
end

-- Everything the client needs on join, read-only. `s` = services table from CoreRoot.
function CoreRemotes.profileView(s: any, player: any): any?
	local data = s.data
	if not data:IsLoaded(player) then
		return nil
	end
	local inventory = data:GetArea(player, "Inventory")
	local quarantined = 0
	for _ in inventory.Quarantine do
		quarantined += 1
	end
	local luck = s.modifiers:GetLuck(player)
	return {
		Currencies = data:GetArea(player, "Currencies"),
		Components = inventory.Components,
		QuarantinedCount = quarantined,
		Loadouts = data:GetArea(player, "Loadouts"),
		Collection = data:GetArea(player, "Collection"),
		Boosts = data:GetArea(player, "Boosts"),
		Settings = s.settings:Get(player),
		Stats = data:GetArea(player, "Stats"),
		Upgrades = data:GetArea(player, "Upgrades"),
		Station = data:GetArea(player, "Station"),
		Controllers = data:GetArea(player, "Controllers"),
		Rng = data:GetArea(player, "Rng"),
		MaxLoadouts = s.loadouts:MaxLoadouts(player),
		Capacity = s.inventory:Capacity(player),
		Luck = luck,
		EventModifiers = s.events:GetActive(),
		Click = {
			Interval = s.clicks:GetEffectiveInterval(),
			JitterTolerance = ClickConfig.JitterTolerance,
			-- Accessibility auto-click (turn on with the AutoClick setting); nil if disabled in config.
			AutoClick = if ClickConfig.AutoClick and ClickConfig.AutoClick.Enabled
				then {
					IntervalSeconds = ClickConfig.AutoClick.IntervalSeconds,
					MaxSessionSeconds = ClickConfig.AutoClick.MaxSessionSeconds,
				}
				else nil,
		},
	}
end

function CoreRemotes.bind(s: any)
	local guard = s.remoteGuard

	guard:Bind("Core_Click", function(player, seq)
		local clickResult = s.clicks:HandleClick(player, seq)
		if clickResult then
			guard:Fire(player, "Core_ClickResult", clickResult)
		end
	end)

	guard:Bind("Core_OpenMachine", function(player, poolId)
		local opened, err = s.machines:OpenMachine(player, poolId)
		if opened == nil then
			return result(false, err)
		end
		return {
			ok = true,
			Component = opened.Component,
			IsNewDiscovery = opened.IsNewDiscovery,
			DiscoveryReward = opened.DiscoveryReward,
			PityTriggered = opened.PityTriggered,
		}
	end)

	guard:Bind("Core_OpenMachines", function(player, poolId, count)
		local opened, err = s.machines:OpenMany(player, poolId, count)
		if #opened == 0 then
			return result(false, err)
		end
		local list = {}
		for i, one in opened do
			list[i] = { Component = one.Component, IsNewDiscovery = one.IsNewDiscovery, DiscoveryReward = one.DiscoveryReward }
		end
		return { ok = true, Results = list, err = err }
	end)

	guard:Bind("Core_UpgradeStation", function(player, level)
		return result(s.station:Upgrade(player, level))
	end)

	guard:Bind("Core_GetShop", function(player)
		return { ok = true, Stock = s.shop:GetStock(), Bought = s.shop:GetBought(player) }
	end)

	guard:Bind("Core_BuyShopPart", function(player, window, index)
		local ok, value = s.shop:Buy(player, window, index)
		if not ok then
			return result(false, value)
		end
		return { ok = true, Component = value }
	end)

	guard:Bind("Core_BuyController", function(player, window, index)
		return result(s.controllers:Buy(player, window, index))
	end)

	guard:Bind("Core_EquipController", function(player, id)
		return result(s.controllers:Equip(player, id))
	end)

	guard:Bind("Core_RepairComponent", function(player, uid)
		local ok, value = s.inventory:RepairComponent(player, uid)
		if not ok then
			return result(false, value)
		end
		return { ok = true, Component = value }
	end)

	guard:Bind("Core_GetOdds", function(player, poolId)
		local odds = s.rng:GetOdds(player, poolId)
		if odds == nil then
			return result(false, "bad_pool")
		end
		return { ok = true, Odds = odds }
	end)

	guard:Bind("Core_GetProfile", function(player)
		local view = CoreRemotes.profileView(s, player)
		if view == nil then
			return result(false, "not_loaded")
		end
		return { ok = true, Profile = view }
	end)

	guard:Bind("Core_EquipComponent", function(player, index, uid)
		return result(s.loadouts:Equip(player, index, uid))
	end)

	guard:Bind("Core_UnequipSlot", function(player, index, category)
		return result(s.loadouts:Unequip(player, index, category))
	end)

	guard:Bind("Core_SetActiveLoadout", function(player, index)
		return result(s.loadouts:SetActive(player, index))
	end)

	guard:Bind("Core_CreateLoadout", function(player)
		local index, err = s.loadouts:CreateLoadout(player)
		return { ok = index ~= nil, Index = index, err = err }
	end)

	guard:Bind("Core_DeleteLoadout", function(player, index)
		return result(s.loadouts:DeleteLoadout(player, index))
	end)

	guard:Bind("Core_UpgradeComponent", function(player, uid)
		local ok, value = s.inventory:UpgradeComponent(player, uid)
		if not ok then
			return result(false, value)
		end
		return { ok = true, Component = value }
	end)

	guard:Bind("Core_SalvageComponents", function(player, uids)
		local ok, value = s.inventory:SalvageComponents(player, uids)
		if not ok then
			return result(false, value)
		end
		return { ok = true, Scrap = value.Scrap, Count = value.Count }
	end)

	guard:Bind("Core_SellComponents", function(player, uids)
		local ok, value = s.inventory:SellComponents(player, uids)
		if not ok then
			return result(false, value)
		end
		return { ok = true, Credits = value.Credits, Count = value.Count }
	end)

	guard:Bind("Core_SetComponentLocked", function(player, uid, locked)
		return result(s.inventory:SetLocked(player, uid, locked))
	end)

	guard:Bind("Core_UpdateSetting", function(player, id, value)
		return result(s.settings:Set(player, id, value))
	end)
end

-- Server -> client replication.
function CoreRemotes.replicate(s: any)
	local guard = s.remoteGuard
	local pending: { [any]: { [string]: boolean } } = {}

	local function flush(player: any)
		local areas = pending[player]
		pending[player] = nil
		if areas == nil or not s.data:IsLoaded(player) then
			return
		end
		for area in areas do
			local snapshot = if area == "Settings"
				then s.settings:Get(player)
				elseif area == "Limits" then CoreRemotes.limitsView(s, player)
				else s.data:GetArea(player, area)
			guard:Fire(player, "Core_DataChanged", area, snapshot)
		end
	end

	local function queue(player: any, area: string)
		local areas = pending[player]
		if areas == nil then
			areas = {}
			pending[player] = areas
			task.defer(flush, player)
		end
		areas[area] = true
	end

	-- "Limits" is not a saved area: { MaxLoadouts, Capacity }, sent when upgrades or live bonuses change them.
	s.bonuses.Changed:Connect(function(player)
		queue(player, "Limits")
	end)

	s.data.Changed:Connect(function(player, area)
		if not CoreRemotes.REPLICATED_AREAS[area] then
			return
		end
		queue(player, area)
		if area == "Upgrades" then
			queue(player, "Limits")
		end
	end)

	s.inventory.Changed:Connect(function(player, delta)
		if s.data:IsLoaded(player) then
			guard:Fire(player, "Core_InventoryChanged", delta)
		end
	end)

	s.events.Changed:Connect(function(active)
		guard:FireAll("Core_ModifiersChanged", active)
	end)
end

return CoreRemotes
