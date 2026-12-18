# IRONCLASH Shared Contracts

**Status: v0.6.** Sections marked **Implemented** are built and covered by tests in `tests/` (245 passing in Studio on main + Core). Sections marked *Proposed* still need agreement before anyone codes against them.

This file is the single source of truth for anything one developer's code relies on from another's. If it's not here, don't depend on it. Propose it here instead.

> **Reconciliation note for Person 2 (v0.3).** The project owner's Core brief fixes the robot at **five component categories** (Skeleton, Systems, Neuroptics, Wiring, Shell) and **ten rarities**. That replaces the four slots (Head/Torso/Arms/Legs), six rarities and four stats proposed on `combat-systems` (commit `ff6e2ba`, section 8 there). Core implements loadouts as references to inventory Uids, exactly as that proposal's design rules asked, and answers its open question: **`LoadoutService.IsEquipped` is the equipped check, and `InventoryService` already refuses to remove or trade equipped parts.** See section 12 for what Person 2's section 8 should become.

## 0. How to change this file

1. Edit it on your own branch and describe the change in your Pull Request.
2. Tag every developer whose area the change touches.
3. Person 1 merges contract changes. Bump the version number at the top and add a line to the change log at the bottom.
4. Never change a stable identifier (currency, rarity, category, stat, mutation, remote name, data area). Add new ones instead; renames break saved data.

---

## 1. Where things live

| Thing | Location | Owner |
|---|---|---|
| Shared modules (Signal, Validate, Probability, ComponentValidator, CoreClient) | `ReplicatedStorage.Shared` | Person 1 |
| Core config (rarities, components, mutations, loot pools, luck, click, currencies, inventory, settings, CoreUpgrades) | `ReplicatedStorage.Config` | Person 1 (balance numbers may be tuned by the area noted in each file) |
| Remote declarations and lookup | `ReplicatedStorage.Remotes.Definitions`, `.Net` | Person 1 (others add entries by PR) |
| Remote instances (created at runtime) | `ReplicatedStorage.IRONCLASH_Remotes` | Server only |
| Core services | `ServerScriptService.Core` | Person 1 |
| Combat services | `ServerScriptService.Combat` | Person 2 |
| Economy/progression services | `ServerScriptService.Progression` | Person 4 |
| UI, world, assets | `StarterGui`, `StarterPlayer`, `assets/` | Person 3 |

Requiring Core services: `require(game.ServerScriptService.Core.<ServiceName>)`. They are usable as soon as they're required (built on first use); `CoreBootstrap` starts the player hooks, remotes and timers.

## 2. Player data **(Implemented: `PlayerDataService`, schema v2)**

### 2.1 Storage rules
- One DataStore entry per player, key `User_<UserId>`. Every write passes `{player.UserId}` (right-to-be-forgotten).
- Only `PlayerDataService` reads or writes it. Everyone else goes through its interface or a Core service.
- Stored value: `{ Data = PlayerData, Session = { Id, Time }? }`. `Session` is the session lock (stale after 5 min).
- Store `PlayerData` live, `PlayerData_Studio` in Studio. Without Studio API access, data is memory-only and nothing is saved (warning printed).
- Unsafe load (still locked, DataStore down, saved by a newer schema) = the player is kicked with a "please rejoin" message, never given blank data that would overwrite their save.
- Autosave every 60 s, save on leave and on shutdown (`BindToClose`). A failed save returns `false` and is logged; it is never reported as saved.
- Migrations run on load (`Schema.Migrations[n]` turns version n into n+1); missing fields are then filled from defaults. Nothing is deleted: data that can't be converted goes to `Inventory.Quarantine`.

### 2.2 Schema v2

```lua
type PlayerData = {
	Version: number,                 -- 2
	Currencies: { Scrap: number, Credits: number, Cores: number, EventTokens: number },  -- whole numbers >= 0
	Inventory: {
		Components: { [Uid]: ComponentInstance },
		Quarantine: { [Uid]: { Reason: string, Data: any } }, -- failed validation; kept, never deleted
	},
	Loadouts: { Active: number, List: { { Slots: { [Category]: Uid } } } },
	Collection: { Discovered: { [DefinitionId]: { FirstAt: number, Count: number, Rarities: { [Rarity]: true } } } },
	Boosts: { Active: { [BoostId]: { Kind: ModifierKind, Value: number, ExpiresAt: number, Source: string } } },
	Rng: { Pity: { [PoolId]: { [Rarity]: number } } },   -- opens since last hit of that rarity
	Settings: { [SettingId]: any },                     -- see Config.Settings
	Stats: {
		TotalClicks, CritClicks, ScrapFromClicks, ScrapFromAuto, ScrapFromOffline, MachinesOpened, ComponentsObtained: number,
		AutoClicks, ScrapFromAutoClicks: number,   -- accessibility auto-clicks (not in TotalClicks)
		FirstJoin, LastJoin: number,   -- LastJoin is set on every load
		LastSeen: number,              -- set on every save (offline earnings)
		OfflinePaidAt: number,         -- LastJoin of the session whose offline earnings were paid
		LastOffline: { Scrap: number, Seconds: number, At: number }?,  -- latest offline payout; At = that session's LastJoin
	},
	Robots: { [string]: any },        -- Person 2
	Progression: { [string]: any },   -- Person 4
	Upgrades: { [UpgradeId]: number },-- Person 4 writes levels; Core reads (Config.CoreUpgrades)
	Tournaments: { [string]: any },   -- Person 4
	Entitlements: { [string]: any },  -- Person 4 (game passes, product receipts)
	Audit: { Admin: { { At, Action, Note, Ok, Detail } } },  -- AdminService; never sent to the client
}
```

**Area owners** (only the owner writes an area; the authoritative list is `Schema.AREAS`):

| Area | Written by |
|---|---|
| Currencies | `CurrencyService` only (everyone else calls it) |
| Inventory, Collection | `InventoryService` / `MachineService` |
| Loadouts | `LoadoutService` |
| Boosts | `BoostService` |
| Rng | `MachineService` |
| Settings | `SettingsService` |
| Stats | Core; other areas propose new counters here |
| Robots | Person 2 |
| Progression, Upgrades, Tournaments, Entitlements | Person 4 |
| Audit | `AdminService` |

New fields and areas are added to existing saves automatically on load (`Schema.reconcile`), so v0.4 needed no version bump.

### 2.3 ComponentInstance

```lua
type ComponentInstance = {
	Uid: string,                 -- server-generated GUID
	DefinitionId: string,        -- key in Config.Components.Definitions
	Category: Category,          -- matches the definition
	Rarity: Rarity,              -- within the definition's MinRarity..MaxRarity
	Stats: { [StatId]: number }, -- exactly the category's stats, 2 decimals
	Quality: number,             -- 0..1, average roll quality
	Mutation: Mutation,          -- "None" or a mutation id
	Variant: string,             -- a definition variant id (Person 3 maps to looks)
	Visual: { Seed: number },    -- integer seed for procedural tint/wear (Person 3)
	AcquiredAt: number,          -- os.time()
	Source: string,              -- "Machine" | "Reward" | "Event" | "Trade" | "Admin" | ...
	SourceId: string?,           -- e.g. pool id, or the sender's UserId for trades
	PaidRandom: boolean,         -- came from a paid random source (trading rules)
	Locked: boolean,             -- player lock: can't be removed or traded
	Serial: number?,             -- global serial for Serialized rarities / limited editions
	EditionCap: number?,         -- copy of the definition's cap
}
```

Every instance must pass `Shared.ComponentValidator.validate` (no unknown fields, every stat inside what the generator could roll). Stats = `lerp(Min, Max, quality) × rarity StatMultiplier × mutation multiplier`.

### 2.4 PlayerDataService interface (server)

```lua
PlayerDataService.WaitForData(player): PlayerData?      -- yields; frozen snapshot; nil if left/failed
PlayerDataService.GetArea(player, area): table?         -- non-yielding frozen snapshot of one area
PlayerDataService.IsLoaded(player): boolean
PlayerDataService.Update(player, area, fn)               -- fn(copy) -> new table; must not yield; errors on bad result
PlayerDataService.OnLoaded(fn(player)): Connection
PlayerDataService.OnChanged(fn(player, area)): Connection
PlayerDataService.OnReleasing(fn(player)): Connection   -- before a leaving player's final save; Update still works
```

`OnReleasing` runs when a loaded player leaves or the server shuts down, **before** the final save, at most once per session. Use it to record anything that must not be lost on leave (e.g. a combat forfeit). Don't do it in your own `PlayerRemoving`: Roblox doesn't guarantee that it runs before Core's, and after Core's handler `Update` is refused.
- Handlers run one at a time. Each gets up to 5 seconds (`RELEASE_HOOK_TIMEOUT`).
- An error or timeout is logged and never blocks the save.
- It isn't called for players whose data never loaded.

## 3. Identifiers

| Kind | Values (stable) |
|---|---|
| Category | `Skeleton`, `Systems`, `Neuroptics`, `Wiring`, `Shell` |
| Stats | Skeleton: `Durability`, `Weight`, `Stability` · Systems: `Power`, `Energy` · Neuroptics: `Accuracy`, `Reaction`, `CritChance` · Wiring: `AttackSpeed`, `Efficiency`, `AbilityRate` · Shell: `Armor`, `Resistance` |
| Rarity (low→high) | `Common`, `Uncommon`, `Rare`, `Epic`, `Legendary`, `Mythic`, `Divine`, `Celestial`, `Secret`, `Exclusive` |
| Mutation | `None`, `Overclocked`, `Galvanized`, `Corrupted`, `Prismatic`, `Glitched` |
| Currency | `Scrap`, `Credits`, `Cores`, `EventTokens` |
| Modifier kind | `Luck`, `ClickScrap`, `MutationChance`, `AutoScavenge` |
| Core upgrade ids | `ClickPower`, `ClickMultiplier`, `CritChance`, `CritPower`, `Luck`, `AutoScavenge`, `LoadoutSlots`, `InventorySpace` |
| Loot pools | `ScrapHeap`, `Foundry`, `CoreVault`, `EventCrate` (placeholder content) |

Combat meaning of each stat is Person 2's call (section 12).

## 4. Remotes **(Implemented: `Remotes.Definitions`, `Remotes.Net`, `Core.RemoteGuard`)**

- Every remote is declared in `ReplicatedStorage.Remotes.Definitions` with `Kind`, `From`, `Args` and `Rate`. Add yours there by PR. Naming: `Area_Action`.
- The server creates all declared remotes at startup in `ReplicatedStorage.IRONCLASH_Remotes`. Clients find them with `Net.client(name)`.
- Bind client→server handlers **only** with `RemoteGuard.Bind(name, handler)`. Before your handler runs it has checked the caller is a Player, the rate limit, argument count/types/sizes/ranges, and (if `Exclusive`) that no earlier request from that player is still running. Handler errors are contained.
- Your handler must still check **ownership** and must never accept amounts, prices, stats, damage, rarity, or results from the client. Clients send intent only.
- RemoteFunctions are client→server only. Rejected calls return `{ ok = false, err = "rate_limited" | "bad_request" | "busy" | "server_error" }`.
- Send to clients with `RemoteGuard.Fire(player, name, ...)` / `RemoteGuard.FireAll(name, ...)`.
- Rejections are counted in the `SuspicionLog` for analysis. Nothing is kicked or banned automatically.

### 4.1 Core remotes

| Remote | Kind | Client sends | Server replies / sends |
|---|---|---|---|
| `Core_Click` | Event C→S | `seq: integer` (strictly increasing; duplicate guard only) | `Core_ClickResult` on accepted clicks only |
| `Core_ClickResult` | Event S→C | | `{ Seq, Auto, Scrap, Crit, Combo, ComboMultiplier, Overcharged, Charge, Balance }` (auto-clicks: `Seq = 0`, `Auto = true`) |
| `Core_OpenMachine` | Function | `poolId` | `{ ok, Component?, IsNewDiscovery?, PityTriggered?, err? }` |
| `Core_GetOdds` | Function | `poolId` | `{ ok, Odds? }` (section 6) |
| `Core_GetProfile` | Function | | `{ ok, Profile }` client view (section 9) |
| `Core_EquipComponent` | Function | `loadoutIndex, uid` | `{ ok, err? }` |
| `Core_UnequipSlot` | Function | `loadoutIndex, category` | `{ ok, err? }` |
| `Core_SetActiveLoadout` | Function | `loadoutIndex` | `{ ok, err? }` |
| `Core_CreateLoadout` | Function | | `{ ok, Index?, err? }` |
| `Core_SetComponentLocked` | Function | `uid, locked` | `{ ok, err? }` |
| `Core_UpdateSetting` | Function | `settingId, value` | `{ ok, err? }` |
| `Core_DataChanged` | Event S→C | | `(area, snapshot)` for Currencies, Loadouts, Collection, Boosts, Settings, Stats, Upgrades, Rng (once per frame per area) |
| `Core_InventoryChanged` | Event S→C | | `{ Added = { ComponentInstance }, Removed = { Uid } }` |
| `Core_ModifiersChanged` | Event S→C | | `{ [id]: EventModifier }` |

Robots, Progression, Tournaments and Entitlements are **not** replicated by Core; their owners send what their UI needs.

## 5. Clicking **(Implemented: `Core.ClickService`)**

- Server keeps the authoritative schedule per player on `os.clock()`. Client timestamps are never read.
- Interval = `Config.Click.MinInterval` (0.12 s ≈ 8.3/s) clamped to `[SecurityFloor 0.10, SecurityCeiling 0.16]`. **Nothing a player buys or earns changes it.**
- Accept if `now >= nextAllowed - JitterTolerance (0.03)`, then `nextAllowed = max(now, nextAllowed) + interval`. Early packets from network jitter are accepted, but the sustained maximum stays exactly `1 / interval`.
- Rejected clicks: no reward, no reply, no data writes; counted in SuspicionLog only.
- Only players with `Presence == Connected` can click (pre-roll ads).
- Reward (server only): `(BaseScrap + ClickPower) × Multiplier × combo × overcharge × crit`, fractions carried to the next click. Multiplier = `1 + ClickMultiplier upgrades + ClickScrap boosts + ClickScrap event adds`, × event/source multipliers (all via `ModifierService`).
- Auto-scavenging is a separate server timer (`AutoScavengeService`), tagged `AutoScavenge`, never counted as clicks.
- **Offline earnings** are paid once when a player's data loads: `floor(permanent per-tick rate × min(LastJoin − LastSeen, 8 h) / TickSeconds × 0.5)`, only if they were away at least 60 s (`Config.Click.AutoScavenge.Offline`). The permanent rate leaves out timed boosts and events. Currency reason `OfflineScavenge`. UI: show "while you were away" when `Stats.LastOffline.At == Stats.LastJoin`.
- **Accessibility auto-click** (`Config.Click.AutoClick`): the player turns on the `AutoClick` setting (`CoreClient.SetAutoClick(true)`, through `Core_UpdateSetting`; no extra remote). The **server** then clicks for them every 0.5 s with the same reward math (× `RewardMultiplier`, default 1), currency reason `AutoClick`, counted in `Stats.AutoClicks` and never in `TotalClicks`. It shares the manual schedule, so manual + auto together never exceed `1 / interval`, and a manual click that loses its slot to an auto-click is not logged as suspicious. Each session switches itself off after 30 minutes (`Settings.AutoClick` goes back to `false`, which the UI sees), and one tap turns it on again. `ConfigValidator` refuses an auto-click interval faster than `SecurityCeiling`.
- Any other server automation must add its own entry point like auto-click, with its own source tag; never call `HandleClick` or fire `Core_Click`.

```lua
ClickService.GetEffectiveInterval(): number
ClickService.GetState(player): { Combo, Charge, OverchargeActive }?
```

## 6. RNG, luck and paid random items **(Implemented: `RngService`, `MachineService`, `Shared.Probability`)**

- All random outcomes that affect inventory come from `RngService` / `MachineService` on the server, from pools in `Config.LootPools`. No other script rolls rewards.
- **Luck:** `L = clamp((1 + additive) × multipliers, 1, MaxLuck = 10)`. Additive: Luck upgrades, Luck boosts, collection bonus (+0.01 per discovered definition, max +0.25), event/weather `Add` modifiers, registered sources. Multipliers: event/weather `Multiply` modifiers, registered sources.
- **How luck changes odds:** `weight' = weight × L ^ LuckScaling(rarity)` then normalise to 100%. Common has scaling 0; rarer tiers grow faster. A weight of 0 stays 0 (luck can never add a rarity a pool lacks). `Exclusive` ignores luck. Pools with `LuckAllowed = false` ignore luck.
- **Rolling:** rarity first, then a definition among the pool's entries that can drop at that rarity. `ConfigValidator` refuses to start Core if any rarity with weight has no eligible definition.
- **Pity:** pool rule `{ Rarity, Threshold }`: after `Threshold - 1` opens without at least that rarity, the next open is guaranteed at least that rarity. Counters persist in `Rng.Pity`.
- **Mutations:** chance `min(0.5, 0.05 × (1 + 0.25 × (L - 1)) × MutationChance multiplier)`.
- **Displayed odds = rolled odds:** client and server both use `Shared.Probability`; `RngService.GetOdds` returns exactly what the next roll uses (tested to match 40,000 real rolls).
- **Paid random items:** pools whose cost currency is `RobuxPurchasable` must be `PaidRandom = true` (validated at startup). `MachineService` checks `PolicyService.ArePaidRandomItemsRestricted` on the server, **fail-closed**. Components from paid pools carry `PaidRandom = true`; `TransferComponent` refuses them unless the caller checked `IsPaidItemTradingAllowed`.

```lua
type Odds = {
	PoolId: string, Luck: number,
	Rarities: { [Rarity]: number },                                    -- percent, sums to 100
	Items: { { DefinitionId: string, Rarity: Rarity, Percent: number } }, -- every outcome, sums to 100
	Pity: { { Rarity: Rarity, Threshold: number } }?,
}
RngService.GetOdds(player?, poolId): Odds?
RngService.GetLuck(player): number
MachineService.OpenMachine(player, poolId): (result?, err?)  -- result = { Component, IsNewDiscovery, PityTriggered }
MachineService.SetUnlockCheck(fn(player, poolId) -> boolean)   -- Person 4; must not yield
PaidRandomPolicy.IsRestricted(player): boolean                 -- yields first call; fail-closed
PaidRandomPolicy.IsPaidTradingAllowed(player): boolean
```

OpenMachine errors: `bad_pool`, `disabled`, `not_loaded`, `machine_locked`, `restricted`, `full`, `insufficient`, `sold_out`, `unavailable`.

## 7. Currency, inventory and loadouts **(Implemented)**

```lua
-- CurrencyService: the only writer of Currencies. Amounts: whole, > 0, <= MaxTransaction. Balances 0..MaxBalance.
CurrencyService.Get(player, currency): number?
CurrencyService.CanAfford(player, currency, amount): boolean
CurrencyService.Add(player, currency, amount, reason): (ok, newBalanceOrErr)
CurrencyService.Spend(player, currency, amount, reason): (ok, newBalanceOrErr)
CurrencyService.Purchase(player, currency, cost, reason, area, applyFn): (ok, err?)  -- charges only if applyFn succeeds
CurrencyService.OnChanged(fn(player, currency, delta, newBalance, reason))
-- errors: not_loaded, bad_currency, bad_amount, insufficient, apply_failed, bad_area

-- InventoryService: the only writer of Inventory and Collection.
InventoryService.GetComponents(player) / GetComponent(player, uid) / Owns(player, uid) / Count(player) / Capacity(player)
InventoryService.GrantSpecific(player, definitionId, rarity, source, opts?): (ComponentInstance?, isNewOrErr)  -- rewards/events; may yield
InventoryService.RemoveComponent(player, uid, reason): (ok, err?)      -- refuses locked/equipped
InventoryService.SetLocked(player, uid, locked): (ok, err?)
InventoryService.TransferComponent(from, to, uid, reason, opts?): (ok, err?)  -- trading; opts.AllowPaidRandom
InventoryService.OnChanged(fn(player, { Added, Removed }))
-- errors: not_loaded, not_owned, locked, equipped, full, bad_definition, bad_rarity, bad_mutation, sold_out, unavailable, paid_item, same_player

-- LoadoutService: five slots, one per category, holding Uids (never copies).
LoadoutService.GetLoadouts(player) / GetActiveLoadout(player) -> { [Category]: ComponentInstance }
LoadoutService.IsComplete(player, index?) / IsEquipped(player, uid) / MaxLoadouts(player)
LoadoutService.Equip(player, index, uid) / Unequip(player, index, category) / SetActive(player, index) / CreateLoadout(player)
-- errors: not_loaded, bad_index, not_owned, invalid_component, bad_category, max_loadouts
```

Saved loadouts: 3 + `LoadoutSlots` upgrades, hard max 8. Inventory: 500 + `InventorySpace` upgrades. On load, invalid components are quarantined and broken loadouts repaired.

### 7.1 Support tools **(Implemented: `AdminService`, server only, no remote)**

```lua
-- Every call needs a note (1-200 chars: who and why). Every call, ok or not, is saved in Audit.Admin (last 100) and logged.
AdminService.GrantCurrency(player, currency, amount, note) / RemoveCurrency(player, currency, amount, note): (ok, newBalanceOrErr)
AdminService.GrantComponent(player, definitionId, rarity, note, opts?): (ComponentInstance?, isNewOrErr)  -- opts.Mutation; Source "Admin"
AdminService.ListQuarantine(player): { { Uid, Reason, Data } }?
AdminService.RestoreQuarantined(player, uid, note): (ok, err?)   -- only if it now passes ComponentValidator
AdminService.GetSuspicion(player): { [reason]: count }            -- current minute
AdminService.GetAudit(player): { entry }?
-- errors: bad_note, not_loaded, not_found, invalid, duplicate_uid, full, plus Currency/Inventory errors
```

Any future admin panel must check the caller on the server before calling these; do not expose them through a remote without an allowlist.

## 8. Event modifiers, boosts and modifier sources **(Implemented)**

```lua
type EventModifier = { Kind: ModifierKind, Mode: "Add" | "Multiply", Value: number, ExpiresAt: number?, Source: string? }
EventModifierService.Set(id, modifier): (ok, err?)   -- server-wide (this server); same id replaces
EventModifierService.Clear(id)
EventModifierService.GetActive(): { [id]: EventModifier }
EventModifierService.Aggregate(kind): (add, mult)
EventModifierService.OnChanged(fn(active))

BoostService.AddTimed(player, boostId, kind, value, seconds, source): (ok, err?)  -- per player, saved, real-time expiry
BoostService.GetActive(player) / Aggregate(player, kind)

ModifierService.GetLuck(player): (luck, breakdown)
ModifierService.GetClick(player): { BaseScrap, Multiplier, CritChance, CritMultiplier }
ModifierService.GetMutationChanceMultiplier(player) / GetAutoScavengePerTick(player, permanentOnly?)
ModifierService.RegisterSource(name, fn(player, kind) -> (add?, mult?))  -- permanent bonuses (game passes); must not yield
```

Limits per kind: `Config.Inventory.ModifierLimits` (e.g. Luck Add ≤ 5, Multiply ≤ 3). Weather (Person 3) uses id `"Weather"`; events use `"Event:<Name>"`.

## 9. Client API **(Implemented: `ReplicatedStorage.Shared.CoreClient`)**

UI code uses this instead of touching remotes:

```lua
CoreClient.Start()                      -- once, from a LocalScript
CoreClient.Ready: Signal(profile)       CoreClient.GetProfile(): ProfileView?
CoreClient.Click(): boolean             -- fires CoreClient.Clicked immediately for feedback
CoreClient.Clicked: Signal()            CoreClient.ClickConfirmed: Signal(ClickResult)
CoreClient.SetAutoClick(enabled)        -- accessibility auto-click (see section 5)
CoreClient.OpenMachine(poolId) / GetOdds(poolId) / Equip(i, uid) / Unequip(i, category)
CoreClient.SetActiveLoadout(i) / CreateLoadout() / SetLocked(uid, locked) / SetSetting(id, value)
CoreClient.DataChanged: Signal(area, snapshot)   CoreClient.InventoryChanged: Signal(delta)   CoreClient.ModifiersChanged: Signal(active)
```

`ProfileView` = `{ Currencies, Components, QuarantinedCount, Loadouts, Collection, Boosts, Settings, Stats, Upgrades, Rng, MaxLoadouts, Capacity, Luck, EventModifiers, Click = { Interval, JitterTolerance, AutoClick = { IntervalSeconds, MaxSessionSeconds }? } }`.

## 10. Starting gameplay for a player

Start gameplay (tutorials, timers, rewards) only after `player.Presence == Enum.PlayerPresence.Connected`, not on `PlayerAdded`. Core's clicking and auto-scavenging already wait for it.

## 11. Known gaps *(not built yet)*

- Cross-server events (MessagingService) and global announcements.
- An in-game admin panel (the server API in section 7.1 exists; a panel needs an allowlisted remote).
- Duplicate protection beyond pity (e.g. "no duplicate until set complete").
- Converting v1 components out of quarantine (no v1 components were ever granted in production).

## 12. Proposals awaiting agreement *(Proposed)*

**12.1 Person 2 — robots on top of loadouts.** Suggested replacement for `combat-systems` section 8:
- A robot = one saved loadout (`LoadoutService`) + Person 2's own `Robots` data (name, fighting style) keyed by loadout index. Combat reads parts with `LoadoutService.GetActiveLoadout` and checks `IsComplete`.
- Stat mapping is Person 2's: e.g. Health from Skeleton `Durability`, damage from Systems `Power`, speed from Wiring `AttackSpeed`, defence from Shell `Armor`. Combat computes and never stores stats.
- Robot creation/rename remotes stay Person 2's (`Combat_*`); equip/unequip use Core's `Core_EquipComponent` / `Core_UnequipSlot`.

**12.2 Person 4 — economy.** Prices in `Config.LootPools.*.Cost` and upgrade costs are yours to tune by PR. Confirm whether `Cores` is Robux-purchasable (currently assumed **yes**, making `CoreVault` a paid random item).

**12.3 Person 3 — visuals.** Rarity colours (`Config.Rarities.*.Color`) are placeholders. Map `Variant`, `Mutation` and `Visual.Seed` to looks; propose `ModelRef` values on definitions.

## 13. World events, weather and seasons *(Proposed by Person 3, needs review)*

**Reviewers:** Person 1 (Core modifiers), Person 4 (event rewards, seasonal shops), Person 2 (combat ideas in 13.5).

Boosts from weather, events and seasons go through Core's `EventModifierService` (section 8). This section only adds what Person 3 owns on top: which ones are active, when, and how they look.

### 13.1 Who decides what

| Decision | Owner |
|---|---|
| Which weather, global events and seasons are active, and when they start and end | **Person 3**: `WorldEventService` (server) |
| What each one grants, as Core modifiers (`Luck`, `ClickScrap`, `MutationChance`, `AutoScavenge`) | Person 3 config in `ReplicatedStorage.Config.World`; values must fit `Config.Inventory.ModifierLimits` |
| Validating, stacking and applying those modifiers | **Person 1**: `EventModifierService`, `ModifierService` (section 8) |
| Event currencies, shops, quests and rewards | Person 4 |
| Lighting, particles, audio, banners, countdowns, decorations, reveal effects | Person 3 (client) |

`WorldEventService` never changes inventory, currency or odds itself. It only calls `EventModifierService.Set` and `Clear`.

### 13.2 How modifiers reach Core

- Each active source pushes every modifier in its config to `EventModifierService.Set(id, modifier)`, with these ids:
  - weather: `"Weather:<n>"`
  - global event: `"Event:<EventId>:<n>"`
  - season: `"Season:<SeasonId>:<n>"`

  `<n>` is the modifier's position in that source's list. One id holds one modifier, so a source with two modifiers uses two ids.
- Each modifier gets `ExpiresAt` = the source's end time + 15 s, so Core drops it even if the world loop stalls. When a source ends, `WorldEventService` clears its ids.
- `WorldEventService` only touches ids it created. Other areas' modifiers are left alone.
- A modifier outside Core's limits is skipped and logged, never sent. A unit test checks that every shipped config fits.
- Players see only the modifiers Core accepted.

### 13.3 Server interface *(server-only)*

```lua
local WorldEventService = require(game.ServerScriptService.Services.WorldEventService)
WorldEventService.GetState(): WorldState            -- read-only snapshot (see 13.4)
WorldEventService.IsSeasonActive(seasonId: string): boolean
WorldEventService.GetAppliedModifiers()             -- what it has pushed to Core, by id (for debugging)
WorldEventService.Changed: RBXScriptSignal           -- fires (state) after any start or end
```

To apply boosts, read Core (`ModifierService.GetLuck`, `GetClick`, and so on), not `WorldEventService`.

### 13.4 Client-visible state

Attributes on `ReplicatedStorage.WorldState` (a Folder the server creates at start). Clients read them and never write them. Times are `workspace:GetServerTimeNow()` seconds.

| Attribute | Type | Meaning |
|---|---|---|
| `WeatherId` | string | Active weather id, `"Clear"` when none |
| `WeatherStartedAt`, `WeatherEndsAt` | number | When it started and ends |
| `EventsJson` | string | JSON array `[{ Id, StartedAt, EndsAt }]` of active global events |
| `SeasonId` | string | Active seasonal event id, `""` when none |
| `SeasonEndsAt` | number | When the season ends |
| `ModifiersJson` | string | Per Core kind: `{ Add, Multiply, Sources = [{ Source, Mode, Value }] }`. World boosts only, for display |
| `HistoryJson` | string | The last 10 finished events and weathers `[{ Id, Kind, StartedAt, EndedAt }]` |

No remotes are needed: this is server-to-client display data only.

### 13.5 Requests to other owners

- **Person 1:** please confirm the id scheme in 13.2. Section 8 currently says `"Weather"` and `"Event:<Name>"`; a numbered suffix is needed because one id holds one modifier.
- **Person 1 / Person 2:** there is no crit-chance event modifier, so the *Critical Chaos* event is switched off. Add a kind (for example `CritChance`) if you want it back.
- **Person 1:** Core's mutations are `Overclocked`, `Galvanized`, `Corrupted`, `Prismatic` and `Glitched`. Person 3 maps them, and `Variant`, to visuals (12.3). Events can raise mutation chance overall, but cannot target one mutation. Add per-mutation weights if you want themed events like "Prismatic Rush".
- **Person 4:** seasonal currencies, shops and rewards reference a season by its `Id` in `Config.World.Seasons`. Check `WorldEventService.IsSeasonActive(id)` on the server before selling or granting.

## 14. Combat (Person 2) *(Proposed on `combat-systems`, PR #4; built as 12.1 suggests)*

**Reviewers:** Person 1 (Core use, remotes), Person 3 (arena, sounds, UI), Person 4 (rewards, unlocks). Full details: `documentation/COMBAT.md`.

- **Robots.** A robot is a saved loadout plus combat's own data, keyed by loadout index. Combat reads parts with `LoadoutService.GetActiveLoadout` and `IsComplete`, computes stats every battle (never stored), and leaves equipping to `Core_EquipComponent` / `Core_UnequipSlot`. A battle snapshots the stats when it starts, so changing parts mid-battle has no effect on it.
- **`Robots` area** (written only by `Combat.RobotService` through `PlayerDataService.Update`; repaired on read):
  ```lua
  Robots = {
    Version = 1,
    Robots = { ["<loadout index>"] = { Name: string, Style: StyleId, Abilities: { AbilityId } } },  -- up to 2 abilities
    Pve = { Cleared: number },                                  -- highest PvE level beaten, 0..30
    Pvp = { Rating, Peak, Games, Wins, Losses, Draws: number },
  }
  ```
- **Stat meaning:**
  - Skeleton: Durability is health; Weight adds health and punch but slows punches; Stability resists stagger.
  - Systems: Power is damage; Energy is the ability energy pool.
  - Neuroptics: Accuracy is hit chance, Reaction is evasion, CritChance is crit chance.
  - Wiring: AttackSpeed is punch speed; Efficiency covers energy regen and cost; AbilityRate is cooldowns.
  - Shell: Armor reduces punch damage; Resistance reduces ability damage and effects.
  - Formulas live in `Config.CombatConfig`.
- **Stable ids.**
  - Styles: `Aggressor`, `Heavyweight`, `Technical`, `Defensive`, `Berserker`.
  - Abilities: `Overdrive`, `TitanPunch`, `EmpBurst`, `ReinforcedGuard`, `AdrenalineSurge`, `Counterstrike`, `InfernoDrive`, `CriticalProtocol`.
  - PvP divisions: `Bronze`, `Silver`, `Gold`, `Platinum`, `Diamond`, `Champion`.
- **Remotes.** Declared in `Remotes.CombatDefinitions` and merged into `Remotes.Definitions`, all `Combat_*`. Client functions return `{ ok, Value?, err? }`. The server sends `Combat_BattleStarted` (the whole battle, once), `Combat_BattleFinished`, `Combat_ChallengeReceived`, `Combat_ChallengeAnswered` and `Combat_ProfileChanged`. Clients use `Shared.Combat.CombatNet`.
  - Battle packet fighters (`Fighters.A` / `.B`): `Name, Style, Abilities, Mechanics, PowerRating, Visual, CooldownMultiplier`. PvP adds `UserId, OwnerName` (the player's display name; robots often share a name). PvE's opponent adds `Level, Tier, Boss, Color`.
  - Battle summary (`Combat_BattleFinished`): `BattleId, Mode, Winner ("A"|"B"|"Draw"), Reason ("Normal"|"Forfeit")`. PvE adds `Level, FirstClear`; PvP adds `RatingChange = { A?, B? }` and `Division = { A?, B? }` (ranked only).
  - `Combat_Challenge` takes the target's `UserId`. It may be negative in Studio tests; the server checks that the player is in the game.
- **Hooks** (server, `Combat.CombatServices`):
  ```lua
  CombatServices.Battles:SetOnFinished(fn(player, outcome))   -- Person 4 grants rewards; combat grants nothing
  -- outcome: { BattleId, Mode, Won, Draw, Level?, Tier?, Boss?, FirstClear?, DeclaredRewards? = { Scrap, Credits },
  --            Ranked?, Division?, OpponentUserId?, Forfeit? }
  CombatServices.Robots:SetAbilityUnlockCheck(fn(player, abilityId) -> boolean)  -- Person 4; default: all unlocked
  ```
- **Person 3.**
  - Arena markers are parts with attribute `ArenaMarker` = `RedCorner` / `BlueCorner` / `RedEntrance` / `BlueEntrance`.
  - Arena: combat uses the `RedCorner` / `BlueCorner` markers on the `WorldBuilder` ring.
  - World modifiers (optional): if `WorldEventService.GetActiveModifiers()` exists, combat reads `CombatThemeBoost` and `CritChanceBonus` (0 to 0.25) from it. It doesn't exist yet (13.5), so combat uses none.
  - `Shared.Combat.CombatPresenter.Crowd` and `.Moment` signals are available.
  - Sound ids go in `CombatConfig.Presentation.Sounds` and `CombatConfig.AbilitySounds`.

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
| 0.2 | 2026-12-17 | PlayerDataService implemented: storage format, Studio store, kick-on-unsafe-load, WaitForData/Update details. |
| 0.3 | 2026-12-17 | Core implemented: schema v2 (migration from v1), five categories, ten rarities, ComponentInstance v2, currencies incl. EventTokens, CurrencyService moved to Core as the validated ledger (Person 4 calls it), RNG/luck/pity/odds, machines, inventory, loadouts, clicking, boosts, event modifiers, RemoteGuard, Core remotes, CoreClient. Supersedes Person 2's slot/rarity/stat proposal (section 12.1). |
| 0.4 | 2026-12-17 | Offline auto-scavenge earnings (Stats.LastSeen/OfflinePaidAt/LastOffline/ScrapFromOffline). AdminService support tools and the Audit area. GrantSpecific returns `bad_mutation`. `GetAutoScavengePerTick(player, permanentOnly?)`. |
| 0.5 | 2026-12-17 | Accessibility auto-click: `AutoClick` setting, `Config.Click.AutoClick`, `ClickResult.Auto`, `Stats.AutoClicks` / `ScrapFromAutoClicks`, `CoreClient.SetAutoClick`, `ProfileView.Click.AutoClick`. |
| 0.5 + combat | 2026-12-17 | Person 2 proposes section 14 (combat on loadouts, the `Robots` area, `Combat_*` remotes, hooks). Version number left for Person 1 to bump on merge. |
| 0.6 | 2026-12-18 | `PlayerDataService.OnReleasing(fn)`: runs before a leaving player's final save, so leave-time results (combat forfeits) are never lost. |
