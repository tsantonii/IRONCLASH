# Integrating with Core

What each developer needs to build on Core without changing it. Full signatures: [SHARED_CONTRACTS.md](../SHARED_CONTRACTS.md).

## Everyone

```lua
local Core = game:GetService("ServerScriptService").Core
local PlayerDataService = require(Core.PlayerDataService)
local RemoteGuard = require(Core.RemoteGuard)
```

- **Your remotes:** add them to `src/ReplicatedStorage/Remotes/Definitions.luau` in your PR (with `Args` and `Rate`), then bind with `RemoteGuard.Bind("Area_Action", function(player, ...) ... end)`. Never create RemoteEvents yourself and never use `OnServerEvent` directly.
- **Your data:** write only your own area with `PlayerDataService.Update(player, "YourArea", fn)`. `fn` must not yield. Read with `PlayerDataService.GetArea` (non-yielding) or `WaitForData`.
- **Money and items:** never write `Currencies` or `Inventory`. Call `CurrencyService` / `InventoryService`.
- **Timing:** start a player's gameplay when `player.Presence == Enum.PlayerPresence.Connected`.
- **Loaded players:** `PlayerDataService.OnLoaded` only fires for loads after you connect. Script start order isn't guaranteed, so also handle players already loaded:
  ```lua
  PlayerDataService.OnLoaded(setup)
  for _, p in Players:GetPlayers() do
  	if PlayerDataService.IsLoaded(p) then task.spawn(setup, p) end
  end
  ```
- **Leaving players:** to save something when a player leaves (a forfeit, an unfinished run), use `PlayerDataService.OnReleasing(fn(player))`, not your own `PlayerRemoving`. It runs before Core's final save, while `Update` still works. Your own `PlayerRemoving` may run after Core has released the data, and then the write is silently refused.
- **Tests:** add `tests/Cases/<Module>_Test.luau`; `require(game.ServerStorage.UnitTest.TestKit).new()` gives you a full isolated Core with fake players (`kit:join()`), clock (`kit.clock`, `kit.time`) and currency helpers.

## Person 2 — Combat

```lua
local LoadoutService = require(Core.LoadoutService)
if LoadoutService.IsComplete(player) then
	local parts = LoadoutService.GetActiveLoadout(player) -- { Skeleton = ComponentInstance, Systems = ..., ... }
	local power = parts.Systems.Stats.Power
end
```

- Robots are built from loadouts; see SHARED_CONTRACTS 12.1. Store names/fighting styles in your `Robots` area.
- Stats are on each `ComponentInstance.Stats`, already validated. Compute robot stats on the server, never store or accept them.
- Rewards for wins: `CurrencyService.Add(player, "Credits", amount, "Combat:PvEWin")`, items via `InventoryService.GrantSpecific`.
- Forfeits: finish a leaver's battle in `PlayerDataService.OnReleasing`, so the loss is saved:
  ```lua
  PlayerDataService.OnReleasing(function(player) battles:RemovePlayer(player) end)
  ```
  Keep your `PlayerRemoving` call too as a fallback; `_finish` ignores a battle that is already finished.
- Text filtering waits on a web call: filter names **before** calling `Update`, never inside `fn`.
- Presets can be deleted (v0.7). Your `Robots` area is keyed by loadout index, so re-key it when one goes:
  ```lua
  LoadoutService.OnLoadoutDeleted(function(player, deleted)
  	-- one non-yielding Update on "Robots": drop key tostring(deleted), move every key k > deleted to k - 1
  end)
  ```
- `Stats` already include condition and upgrades. `RolledStats`, `Condition` and `Level` are informational for you.

## Person 3 — World, UI, Assets, Events

Client (LocalScript):

```lua
local CoreClient = require(game:GetService("ReplicatedStorage").Shared.CoreClient)
CoreClient.Start()
CoreClient.Ready:Connect(function(profile) --[[ draw currencies, inventory, loadouts ]] end)
button.Activated:Connect(function() CoreClient.Click() end)
CoreClient.Clicked:Connect(function() --[[ instant sound/squash/particles ]] end)
CoreClient.ClickConfirmed:Connect(function(r) --[[ show +r.Scrap, crit, combo, overcharge ]] end)
local reply = CoreClient.GetOdds("Foundry") -- show reply.Odds.Rarities / Items before every open
```

- Show odds (`Core_GetOdds`) before every machine open, including luck. Show pity rules too.
- Weather/events (server): `EventModifierService.Set("Weather", { Kind = "Luck", Mode = "Add", Value = 0.25, Source = "Weather:Thunderstorm" })`, and `Clear("Weather")` when it ends. Add `Pool = "Foundry"` to a Luck or MutationChance modifier to boost one machine only. Clients get `Core_ModifiersChanged`.
- Visuals: `Rarity`, `Mutation`, `Variant`, `Visual.Seed` on each component; colour placeholders in `Config.Rarities`.
- Tutorial: after `CoreClient.Ready`, start the tutorial only if `CoreClient.IsTutorialDone()` is false. Call `CoreClient.SetTutorialDone()` when the player finishes it or presses Skip. The flag is saved (`profile.Settings.TutorialDone`), so the tutorial never repeats on rejoin or on another device. Don't add it to the Settings screen.
- Accessibility auto-click toggle: show it only if `profile.Click.AutoClick` exists. `CoreClient.SetAutoClick(true/false)`. It switches itself off after `profile.Click.AutoClick.MaxSessionSeconds`, so keep the toggle in sync with `profile.Settings.AutoClick` (updated through `DataChanged("Settings")`). Auto-click results arrive on `ClickConfirmed` with `result.Auto == true`; show the same numbers as a manual click. Put the toggle where a player using a switch or keyboard can reach it easily.
- Parts (v0.7): show `Condition` as a percentage with `PartMath.conditionLabel`, and `Level` with an Upgrade button priced by `PartMath.upgradeCost(rarity, level)` (nil = max level). Salvage/Sell take up to 50 uids; show the `PartMath.salvageValue` / `sellValue` total first, leave out locked and equipped parts (one bad uid fails the whole request), and confirm twice for Mythic-or-better or serialized parts. Delete presets with `CoreClient.DeleteLoadout(i)` (refused for the last one). When `OpenMachine` replies with `DiscoveryReward > 0`, show the achievement and the Credits.
  ```lua
  local PartMath = require(game:GetService("ReplicatedStorage").Shared.PartMath)
  local cost = PartMath.upgradeCost(part.Rarity, part.Level)
  if cost and confirm(`Upgrade for {cost} Credits?`) then CoreClient.UpgradeComponent(part.Uid) end
  ```
- "While you were away" popup: in `Ready`, if `profile.Stats.LastOffline` exists and `profile.Stats.LastOffline.At == profile.Stats.LastJoin`, show `LastOffline.Scrap` earned over `LastOffline.Seconds`. The scrap is already in the balance; don't add it again.

## Support staff

Fix a player's data from the Studio command bar while connected to a running server (server context), or from a server script. Every call needs a note saying who and why, and is saved in the player's audit trail:

```lua
local Admin = require(game.ServerScriptService.Core.AdminService)
local p = game.Players.SomePlayer
Admin.GrantCurrency(p, "Scrap", 500, "Alex: refund for ticket 42")
Admin.ListQuarantine(p)                          -- items held back because they failed validation
Admin.RestoreQuarantined(p, "<uid>", "Alex: verified legit")
Admin.GrantComponent(p, "Shell_Mk1", "Epic", "Alex: replacement for lost item")
Admin.GetAudit(p)                                -- what staff have done to this player
```

## Person 4 — Economy and Progression

```lua
local CurrencyService = require(Core.CurrencyService)
local ok, err = CurrencyService.Purchase(player, "Scrap", price, "Upgrade:ClickPower", "Upgrades", function(u)
	u.ClickPower = (u.ClickPower or 0) + 1
	return u
end) -- charges only if the upgrade applied
```

- Upgrade effects Core uses are in `Config.CoreUpgrades` (ids and per-level effects); you own prices, max-level checks in your shop, and the purchase flow. Core clamps levels anyway.
- Timed boosts from products/codes: `BoostService.AddTimed(player, "LuckPotion", "Luck", 0.5, 900, "Product:LuckPotion")`. One machine only: add `{ Pool = "Foundry" }` as the last argument (Luck and MutationChance only).
- Permanent bonuses (game passes): `ModifierService.RegisterSource("GamePasses", function(player, kind, poolId) ... return add, mult end)` (must not yield; cache ownership yourself). `poolId` is the machine being rolled (nil elsewhere): return a bonus only when it matches to make a one-machine pass.
- Machine unlocks: `MachineService.SetUnlockCheck(function(player, poolId) return ... end)`.
- Machine prices: `Config.LootPools.*.Cost` (PR to Person 1; `ConfigValidator` runs on start).
- Trading: before `InventoryService.TransferComponent(a, b, uid, "Trade", { AllowPaidRandom = ... })`, check `PaidRandomPolicy.IsPaidTradingAllowed` for both players.
- Selling/salvaging parts is built into Core (`InventoryService.SellComponents` / `SalvageComponents`, values in `Config.PartEconomy`, yours to tune). `ConfigValidator` refuses values that would let players profit from buying and recycling parts.
- Daily rewards are built: `Progression/DailyRewardService` (started by `ProgressionBootstrap`), rewards in `Config.DailyRewards`, saved in `Progression.DailyRewards = { LastDay, Streak, Total }`. It's yours to tune and extend. Remotes `Progression_GetDailyReward` / `Progression_ClaimDailyReward` (in `Remotes.ProgressionDefinitions`). Other server code reaches it through `Progression.ProgressionServices.DailyRewards`.
- Person 3's tree UI uses `Shared.DailyRewardsClient`: `Get()` for the calendar (`Rewards`, `Day`, `Streak`, `CanClaim`, `NextClaimAt`), `Claim()` on the prompt. On `err == "full"`, ask the player to make room (nothing was used up). Count down with `workspace:GetServerTimeNow()`.
- Developer product receipts: record in your `Entitlements` area inside `ProcessReceipt`, return `PurchaseGranted` only after the grant succeeded.
- Analytics: `CurrencyService.OnChanged` gives every change with its reason.
