--!strict
--[[
	CoreClient
	Owner: Person 1 (Core). Used by Person 3's UI (and any client code). CLIENT-ONLY.

	Talks to Core remotes so UI code never builds payloads itself.

	  CoreClient.Start()                       call once from a LocalScript; fetches the profile
	  CoreClient.Ready: Signal(profile)        fired when the first profile arrives
	  CoreClient.GetProfile() -> table?        cached client view, kept up to date by the server

	  Clicking:
	  CoreClient.Click() -> boolean
	      true = sent. Fires CoreClient.Clicked IMMEDIATELY (use it for instant feedback:
	      sound, button squash, particles). The real reward arrives later on ClickConfirmed.
	      false = too soon (local throttle at the server interval, so normal fast clicking
	      never wastes requests the server would reject).
	  CoreClient.Clicked: Signal()
	  CoreClient.ClickConfirmed: Signal(result)  result = { Seq, Auto, Scrap, Crit, Combo, ComboMultiplier, Overcharged, Charge, Balance }
	      Auto = true (and Seq = 0) for accessibility auto-clicks made by the server.

	  Accessibility auto-click:
	  CoreClient.SetAutoClick(enabled) -> { ok, err? }
	      Saves the AutoClick setting; the server then clicks for the player every
	      profile.Click.AutoClick.IntervalSeconds. It switches itself off after
	      profile.Click.AutoClick.MaxSessionSeconds: watch DataChanged("Settings") and show
	      the toggle as off when Settings.AutoClick becomes false. profile.Click.AutoClick is
	      nil if the feature is disabled in config.

	  Tutorial:
	  CoreClient.IsTutorialDone() -> boolean?   nil until the profile has loaded
	  CoreClient.SetTutorialDone() -> { ok, err? }
	      Call when the player finishes OR skips the tutorial. Saved in Settings.TutorialDone,
	      so it survives rejoining and works on any device.

	  Requests (each yields and returns the server reply table { ok, err?, ... }):
	  CoreClient.OpenMachine(poolId)  CoreClient.GetOdds(poolId)
	  CoreClient.Equip(loadoutIndex, uid)  CoreClient.Unequip(loadoutIndex, category)
	  CoreClient.SetActiveLoadout(index)  CoreClient.CreateLoadout()
	  CoreClient.SetLocked(uid, locked)  CoreClient.SetSetting(id, value)
	  CoreClient.DeleteLoadout(index)                 -> { ok, err? }  ("last_loadout" for the only preset)
	  CoreClient.UpgradeComponent(uid)                -> { ok, Component?, err? }
	  CoreClient.RepairComponent(uid)                 -> { ok, Component?, err? }  raises Condition for Scrap
	  CoreClient.OpenMachines(poolId, count)          -> { ok, Results?, err? }    Results may be shorter than count
	  CoreClient.UpgradeStation(level)                -> { ok, err? }  welding station; progress is in profile.Station
	  CoreClient.GetShop()                            -> { ok, Stock?, Bought?, err? }  parts shop; new stock: CoreClient.ShopRestocked(stock)
	  CoreClient.BuyShopPart(window, index)           -> { ok, Component?, err? }
	  CoreClient.BuyController(window, index)         -> { ok, err? }  Stock.Controllers; owned ones are in profile.Controllers
	  CoreClient.EquipController(id?)                 -> { ok, err? }
	  CoreClient.SalvageComponents({ uid, ... })      -> { ok, Scrap?, Count?, err? }
	  CoreClient.SellComponents({ uid, ... })         -> { ok, Credits?, Count?, err? }
	    Parts with PartMath.sellValue 0 (from the Scrap Heap) are kept, never sold; err "salvage_only" if all are.
	      Up to Config.PartEconomy.Value.MaxBatch parts per call; locked or equipped parts
	      make the whole request fail, so filter them out first.
	  Prices and stat previews: require ReplicatedStorage.Shared.PartMath (upgradeCost,
	  salvageValue, sellValue, conditionLabel, discoveryReward). They are the server's numbers.

	  Updates:
	  CoreClient.DataChanged: Signal(area, snapshot)
	  CoreClient.InventoryChanged: Signal({ Added, Removed })
	  CoreClient.ModifiersChanged: Signal(active)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Signal)
local Net = require(ReplicatedStorage.Remotes.Net)
local ClickConfig = require(ReplicatedStorage.Config.Click)

local CoreClient = {}

CoreClient.Ready = Signal.new()
CoreClient.Clicked = Signal.new()
CoreClient.ClickConfirmed = Signal.new()
CoreClient.DataChanged = Signal.new()
CoreClient.InventoryChanged = Signal.new()
CoreClient.ModifiersChanged = Signal.new()
CoreClient.ShopRestocked = Signal.new()

local profile: any = nil
local started = false
local seq = 0
local lastClickAt = -math.huge

local function invoke(name: string, ...: any): any
	local ok, reply = pcall(function(...)
		return (Net.client(name) :: any):InvokeServer(...)
	end, ...)
	if not ok or type(reply) ~= "table" then
		return { ok = false, err = "network" }
	end
	return reply
end

local function interval(): number
	local fromServer = profile and profile.Click and profile.Click.Interval
	return if type(fromServer) == "number" then fromServer else ClickConfig.MinInterval
end

function CoreClient.GetProfile(): any
	return profile
end

function CoreClient.Click(): boolean
	local now = os.clock()
	if now - lastClickAt < interval() then
		return false
	end
	lastClickAt = now
	seq += 1
	CoreClient.Clicked:Fire()
	;(Net.client("Core_Click") :: any):FireServer(seq)
	return true
end

function CoreClient.OpenMachine(poolId: string)
	return invoke("Core_OpenMachine", poolId)
end
function CoreClient.OpenMachines(poolId: string, count: number)
	return invoke("Core_OpenMachines", poolId, count)
end
function CoreClient.UpgradeStation(level: number)
	return invoke("Core_UpgradeStation", level)
end
function CoreClient.GetShop()
	return invoke("Core_GetShop")
end
function CoreClient.BuyShopPart(window: number, index: number)
	return invoke("Core_BuyShopPart", window, index)
end
function CoreClient.BuyController(window: number, index: number)
	return invoke("Core_BuyController", window, index)
end
function CoreClient.EquipController(id: string?)
	return invoke("Core_EquipController", id)
end
function CoreClient.RepairComponent(uid: string)
	return invoke("Core_RepairComponent", uid)
end
function CoreClient.GetOdds(poolId: string)
	return invoke("Core_GetOdds", poolId)
end
function CoreClient.Equip(loadoutIndex: number, uid: string)
	return invoke("Core_EquipComponent", loadoutIndex, uid)
end
function CoreClient.Unequip(loadoutIndex: number, category: string)
	return invoke("Core_UnequipSlot", loadoutIndex, category)
end
function CoreClient.SetActiveLoadout(index: number)
	return invoke("Core_SetActiveLoadout", index)
end
function CoreClient.CreateLoadout()
	return invoke("Core_CreateLoadout")
end
function CoreClient.DeleteLoadout(index: number)
	return invoke("Core_DeleteLoadout", index)
end
function CoreClient.UpgradeComponent(uid: string)
	return invoke("Core_UpgradeComponent", uid)
end
function CoreClient.SalvageComponents(uids: { string })
	return invoke("Core_SalvageComponents", uids)
end
function CoreClient.SellComponents(uids: { string })
	return invoke("Core_SellComponents", uids)
end
function CoreClient.SetLocked(uid: string, locked: boolean)
	return invoke("Core_SetComponentLocked", uid, locked)
end
function CoreClient.SetSetting(id: string, value: any)
	return invoke("Core_UpdateSetting", id, value)
end
function CoreClient.SetAutoClick(enabled: boolean)
	return invoke("Core_UpdateSetting", "AutoClick", enabled == true)
end
function CoreClient.SetTutorialDone()
	return invoke("Core_UpdateSetting", "TutorialDone", true)
end
function CoreClient.IsTutorialDone(): boolean?
	local profile = CoreClient.GetProfile()
	if profile == nil or profile.Settings == nil then
		return nil
	end
	return profile.Settings.TutorialDone == true
end

function CoreClient.Start()
	assert(RunService:IsClient(), "CoreClient is client-only")
	if started then
		return
	end
	started = true

	-- What the server sends while the profile is still on its way is kept and applied to it, in order. (A profile that
	-- already has a change isn't harmed by getting it again.)
	local early: { () -> () }? = {}
	local function whenReady(apply: () -> ())
		if early then
			table.insert(early, apply)
		else
			apply()
		end
	end

	;(Net.client("Core_ClickResult") :: any).OnClientEvent:Connect(function(result)
		if profile and type(result) == "table" and type(result.Balance) == "number" then
			local currencies = table.clone(profile.Currencies)
			currencies.Scrap = result.Balance
			profile.Currencies = currencies
		end
		CoreClient.ClickConfirmed:Fire(result)
	end)
	;(Net.client("Core_DataChanged") :: any).OnClientEvent:Connect(function(area, snapshot)
		whenReady(function()
			if area == "Limits" then
				-- Not a saved area: updates the profile's MaxLoadouts and Capacity (upgrades, game passes, bought space).
				if type(snapshot) == "table" then
					profile.MaxLoadouts = snapshot.MaxLoadouts
					profile.Capacity = snapshot.Capacity
				end
			else
				profile[area] = snapshot
			end
		end)
		CoreClient.DataChanged:Fire(area, snapshot)
	end)
	;(Net.client("Core_InventoryChanged") :: any).OnClientEvent:Connect(function(delta)
		if type(delta) == "table" then
			whenReady(function()
				local components = table.clone(profile.Components)
				for _, uid in delta.Removed or {} do
					components[uid] = nil
				end
				for _, component in delta.Added or {} do
					components[component.Uid] = component
				end
				profile.Components = components
			end)
		end
		CoreClient.InventoryChanged:Fire(delta)
	end)
	;(Net.client("Core_ModifiersChanged") :: any).OnClientEvent:Connect(function(active)
		if profile then
			profile.EventModifiers = active
		end
		CoreClient.ModifiersChanged:Fire(active)
	end)
	;(Net.client("Core_ShopRestocked") :: any).OnClientEvent:Connect(function(stock)
		CoreClient.ShopRestocked:Fire(stock)
	end)

	task.spawn(function()
		-- Data may still be loading on the server: retry gently.
		for _ = 1, 20 do
			local reply = invoke("Core_GetProfile")
			if reply.ok then
				profile = reply.Profile
				local waiting = early or {}
				early = nil
				for _, apply in waiting do
					apply()
				end
				CoreClient.Ready:Fire(profile)
				return
			end
			task.wait(5)
		end
		warn("[CoreClient] could not load profile")
	end)
end

return CoreClient
