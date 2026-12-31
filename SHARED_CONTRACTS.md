# IRONCLASH Shared Contracts

**Status: v1.4.** Sections marked **Implemented** are built and covered by tests in `tests/` (570 passing in Studio). Sections marked *Proposed* still need agreement before anyone codes against them.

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

## 2. Player data **(Implemented: `PlayerDataService`, schema v3)**

### 2.1 Storage rules
- One DataStore entry per player, key `User_<UserId>`. Every write passes `{player.UserId}` (right-to-be-forgotten).
- Only `PlayerDataService` reads or writes it. Everyone else goes through its interface or a Core service.
- Stored value: `{ Data = PlayerData, Session = { Id, Time }? }`. `Session` is the session lock (stale after 5 min).
- Store `PlayerData` live, `PlayerData_Studio` in Studio. Without Studio API access, data is memory-only and nothing is saved (warning printed).
- Unsafe load (still locked, DataStore down, saved by a newer schema) = the player is kicked with a "please rejoin" message, never given blank data that would overwrite their save.
- Autosave every 60 s, save on leave and on shutdown (`BindToClose`). A failed save returns `false` and is logged; it is never reported as saved.
- Migrations run on load (`Schema.Migrations[n]` turns version n into n+1); missing fields are then filled from defaults. Nothing is deleted: data that can't be converted goes to `Inventory.Quarantine`.

### 2.2 Schema v3

v3 (contracts v0.7) added `Condition`, `Level` and `RolledStats` to every part (section 2.3). v2 saves migrate on load with stats unchanged: `RolledStats = Stats`, `Level = 0`, `Condition = 55` (the neutral condition, multiplier exactly 1). A server still running v2 code refuses v3 data and asks the player to rejoin, so shut down old servers when this ships.

```lua
type PlayerData = {
	Version: number,                 -- 3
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
	Stats: { [StatId]: number }, -- exactly the category's stats, 2 decimals, AFTER upgrades. Combat reads these.
	RolledStats: { [StatId]: number }, -- the roll before upgrades (includes condition); never changes
	Condition: number,           -- whole number 1..100 (100 = best), rolled once; scales RolledStats
	Level: number,               -- upgrade level 0..PartEconomy.Upgrade.MaxLevel (10)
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

Every instance must pass `Shared.ComponentValidator.validate` (no unknown fields, every stat inside what the generator could roll):
- `RolledStats = round(lerp(Min, Max, quality) × rarity StatMultiplier × mutation multiplier × conditionMultiplier(Condition))`
- `Stats = round(RolledStats × (1 + Level × 0.03))`
- `conditionMultiplier(c) = 1 + (c − 55) × 0.0022`: 1% = ×0.881, 55% = ×1.00, 100% = ×1.099.

"Finish" in design notes means `Mutation`; it still rolls as before, independent of condition.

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
| `Core_OpenMachine` | Function | `poolId` | `{ ok, Component?, IsNewDiscovery?, DiscoveryReward?, PityTriggered?, err? }` |
| `Core_GetOdds` | Function | `poolId` | `{ ok, Odds? }` (section 6) |
| `Core_GetProfile` | Function | | `{ ok, Profile }` client view (section 9) |
| `Core_EquipComponent` | Function | `loadoutIndex, uid` | `{ ok, err? }` |
| `Core_UnequipSlot` | Function | `loadoutIndex, category` | `{ ok, err? }` |
| `Core_SetActiveLoadout` | Function | `loadoutIndex` | `{ ok, err? }` |
| `Core_CreateLoadout` | Function | | `{ ok, Index?, err? }` |
| `Core_DeleteLoadout` | Function | `loadoutIndex` | `{ ok, err? }` (`last_loadout` for the only preset) |
| `Core_UpgradeComponent` | Function | `uid` | `{ ok, Component?, err? }` |
| `Core_SalvageComponents` | Function | `{ uid }` (1–50) | `{ ok, Scrap?, Count?, err? }` |
| `Core_SellComponents` | Function | `{ uid }` (1–50) | `{ ok, Credits?, Count?, err? }` |
| `Core_SetComponentLocked` | Function | `uid, locked` | `{ ok, err? }` |
| `Core_UpdateSetting` | Function | `settingId, value` | `{ ok, err? }` |
| `Core_DataChanged` | Event S→C | | `(area, snapshot)` for Currencies, Loadouts, Collection, Boosts, Settings, Stats, Upgrades, Rng (once per frame per area) |
| `Core_InventoryChanged` | Event S→C | | `{ Added = { ComponentInstance }, Removed = { Uid } }` |
| `Core_ModifiersChanged` | Event S→C | | `{ [id]: EventModifier }` |

Robots, Progression, Tournaments and Entitlements are **not** replicated by Core; their owners send what their UI needs.

Person 4's remotes are declared in `Remotes.ProgressionDefinitions` (merged into `Definitions` like combat's). The screens call them through `Shared.ProgressionClient`.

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
- **Luck:** `L = clamp((1 + additive) × multipliers, 1, MaxLuck = 10)`. Additive: Luck upgrades, Luck boosts, collection bonus (+0.005 per discovered definition, max +0.1), event/weather `Add` modifiers, registered sources. Multipliers: event/weather `Multiply` modifiers, registered sources.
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
RngService.GetLuck(player, poolId?): number
MachineService.OpenMachine(player, poolId): (result?, err?)  -- result = { Component, IsNewDiscovery, DiscoveryReward, PityTriggered }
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
InventoryService.GrantSpecific(player, definitionId, rarity, source, opts?): (ComponentInstance?, isNewOrErr, discoveryReward?)
    -- rewards/events; may yield. opts = { SourceId?, Mutation?, Condition? (1..100) }
InventoryService.RemoveComponent(player, uid, reason): (ok, err?)      -- refuses locked/equipped; pays nothing
InventoryService.SetLocked(player, uid, locked): (ok, err?)
InventoryService.TransferComponent(from, to, uid, reason, opts?): (ok, err?)  -- trading; opts.AllowPaidRandom
InventoryService.UpgradeComponent(player, uid): (ok, ComponentInstance | err)   -- +1 Level for Credits (section 7.2)
InventoryService.SalvageComponents(player, { uid }): (ok, { Scrap, Count } | err)    -- all or nothing, max 50
InventoryService.SellComponents(player, { uid }): (ok, { Credits, Count } | err)     -- all or nothing, max 50
InventoryService.OnChanged(fn(player, { Added, Removed }))   -- upgrades arrive as Added with the same Uid
InventoryService.SetBonusCapacity(player, source, amount): (ok, err?)   -- live extra space (game pass); not saved, 0 ends it
-- errors: not_loaded, not_owned, locked, equipped, full, bad_definition, bad_rarity, bad_mutation, bad_condition,
--         sold_out, unavailable, paid_item, same_player, max_level, insufficient, invalid, bad_request

-- LoadoutService: five slots, one per category, holding Uids (never copies).
LoadoutService.GetLoadouts(player) / GetActiveLoadout(player) -> { [Category]: ComponentInstance }
LoadoutService.IsComplete(player, index?) / IsEquipped(player, uid) / MaxLoadouts(player)
LoadoutService.Equip(player, index, uid) / Unequip(player, index, category) / SetActive(player, index) / CreateLoadout(player)
LoadoutService.DeleteLoadout(player, index): (ok, err?)       -- later presets move down one place
LoadoutService.OnLoadoutDeleted(fn(player, deletedIndex))     -- re-key anything stored by loadout index
LoadoutService.SetBonusLoadouts(player, source, amount): (ok, err?)   -- live extra slots (game pass); not saved, 0 ends it
-- Bonuses: each source sets its own whole amount; all sources add up, capped by Config.Inventory.MaxBonus
-- (Capacity 2000, Loadouts 2). Losing one never removes parts or presets. Errors: bad_kind, bad_source, bad_amount.
-- errors: not_loaded, bad_index, not_owned, invalid_component, bad_category, max_loadouts, last_loadout
```

**Deleting a preset** removes it from the list, so presets after it move down one place (3 becomes 2). The active preset stays the same one; if it was the one deleted, the preset now in its place (or the last one) becomes active. The last preset can't be deleted. Anything keyed by loadout index must listen to `OnLoadoutDeleted`, drop `deletedIndex`, and move every higher key down by one. Combat's `Robots` area is keyed this way (section 12.1). Parts that were only in the deleted preset stop being equipped, so they can be sold or traded again.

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

### 7.2 Part economy **(Implemented: `Config.PartEconomy`, `Shared.PartMath`)**

All numbers live in `Config.PartEconomy`; Person 4 may tune them by PR. `Shared.PartMath` holds the formulas, used by both server and UI, so the prices players see are the prices charged.

| What | Rule (shipped numbers) |
|---|---|
| **Condition** | Rolled once per part, 1–100, average of 2 rolls, so most parts land mid-range and 1% / 100% are rare. Labels: Pristine 90+, Good 70+, Used 40+, Worn 15+, Battered below. |
| **Upgrade** | +1 Level for Credits, max 10. Each level adds +3% to every stat (+30% at 10). Cost L→L+1 = `round(25 × rarity factor × 1.45^L)`. Rarity factors run from Common ×1 to Secret ×26. Example: Common 0→1 = 25, Legendary 0→1 = 113. |
| **Salvage** | Destroys parts for **Scrap**: `base[rarity] × condition factor × quality factor × finish bonus`. Base: Common 20 … Secret 25,000. |
| **Sell** | Destroys parts for **Credits**, same factors. Base: Common 4 … Secret 2,000. Also refunds 50% of the Credits spent upgrading the part. |
| **Factors** | condition `0.6 + 0.008 × Condition` (×0.61 at 1%, ×1.40 at 100%); quality `0.9 + 0.2 × Quality`; finish (mutation) ×1.25. |
| **Discovery** | The first part of a definition at a rarity the player hasn't had pays Credits once: Common 3, Epic 20, Legendary 40, Mythic 80, Secret 600, Primordial 1,500 (`Config.PartEconomy.Discovery`). Not for `Admin`/`Test` grants. Trades count. Paid inside the grant; `OpenMachine` returns `DiscoveryReward`; `Collection.Discovered[def].Rarities` is the achievement state. |

```lua
PartMath.conditionMultiplier(c) / conditionLabel(c) / levelMultiplier(level) / upgradedStat(rolled, level)
PartMath.upgradeCost(rarity, level): number?   -- nil at max level
PartMath.upgradeSpent(rarity, level) / salvageValue(component) / sellValue(component) / discoveryReward(rarity)
```

**No money loops.** `ConfigValidator` refuses to start Core if the average roll of a Scrap or Credits machine, at maximum luck and mutation chance, recycles for 60% or more of its cost in the same currency. It also refuses if a Scrap→Credits→Scrap round trip returns 50% or more. Shipped (measured): Scrap Heap salvage ≈ 24%, Foundry sell ≈ 55%, round trip ≈ 20%. Changing a value that trips this fails loudly at startup.

Salvaging and selling skip nothing: a locked, equipped or unowned part in the batch fails the whole request with that error. The UI should leave those out and confirm before destroying Mythic-or-better or serialized parts.

## 8. Event modifiers, boosts and modifier sources **(Implemented)**

```lua
type EventModifier = { Kind: ModifierKind, Mode: "Add" | "Multiply", Value: number, ExpiresAt: number?, Source: string?, Pool: string? }
EventModifierService.Set(id, modifier): (ok, err?)   -- server-wide (this server); same id replaces
EventModifierService.Clear(id)
EventModifierService.GetActive(): { [id]: EventModifier }
EventModifierService.Aggregate(kind, poolId?): (add, mult)
EventModifierService.OnChanged(fn(active))

BoostService.AddTimed(player, boostId, kind, value, seconds, source, opts?): (ok, err?)  -- per player, saved, real-time expiry
BoostService.GetActive(player) / Aggregate(player, kind, poolId?)

ModifierService.GetLuck(player, poolId?): (luck, breakdown)
ModifierService.GetClick(player): { BaseScrap, Multiplier, CritChance, CritMultiplier }
ModifierService.GetMutationChanceMultiplier(player, poolId?) / GetAutoScavengePerTick(player, permanentOnly?)
ModifierService.RegisterSource(name, fn(player, kind, poolId?) -> (add?, mult?))  -- permanent bonuses (game passes); must not yield
```

**One-machine luck (v1.2).** A boost (`opts = { Pool = "Foundry" }`) or event modifier (`Pool = "Foundry"`) with a `Pool` (a `Config.LootPools` id) counts only when that machine is rolled. Only `Luck` and `MutationChance` may have a Pool (`Config.Inventory.PoolModifierKinds`); others are refused with `bad_pool`, as is an unknown pool. Extending a boost id with a different Pool is refused (`pool_mismatch`). Sources get the machine as a third argument (`nil` away from machines), so a pass can return a bonus only for one pool. Machine opens and `Core_GetOdds` use that machine's luck; `GetLuck(player)` without a pool (the profile's `Luck`) leaves one-machine bonuses out. The same caps apply (`ModifierLimits`, `Config.Luck.MaxLuck`).

Limits per kind: `Config.Inventory.ModifierLimits` (e.g. Luck Add ≤ 5, Multiply ≤ 3). Weather (Person 3) uses id `"Weather"`; events use `"Event:<Name>"`.

## 9. Client API **(Implemented: `ReplicatedStorage.Shared.CoreClient`)**

UI code uses this instead of touching remotes:

```lua
CoreClient.Start()                      -- once, from a LocalScript
CoreClient.Ready: Signal(profile)       CoreClient.GetProfile(): ProfileView?
CoreClient.Click(): boolean             -- fires CoreClient.Clicked immediately for feedback
CoreClient.Clicked: Signal()            CoreClient.ClickConfirmed: Signal(ClickResult)
CoreClient.SetAutoClick(enabled)        -- accessibility auto-click (see section 5)
CoreClient.SetTutorialDone()            -- saves Settings.TutorialDone = true (finished or skipped)
CoreClient.IsTutorialDone() -> boolean?  -- nil until the profile has loaded
CoreClient.OpenMachine(poolId) / GetOdds(poolId) / Equip(i, uid) / Unequip(i, category)
CoreClient.SetActiveLoadout(i) / CreateLoadout() / DeleteLoadout(i) / SetLocked(uid, locked) / SetSetting(id, value)
CoreClient.UpgradeComponent(uid) / SalvageComponents({ uid }) / SellComponents({ uid })   -- prices: Shared.PartMath
CoreClient.DataChanged: Signal(area, snapshot)   CoreClient.InventoryChanged: Signal(delta)   CoreClient.ModifiersChanged: Signal(active)
```

`ProfileView` = `{ Currencies, Components, QuarantinedCount, Loadouts, Collection, Boosts, Settings, Stats, Upgrades, Rng, MaxLoadouts, Capacity, Luck, EventModifiers, Click = { Interval, JitterTolerance, AutoClick = { IntervalSeconds, MaxSessionSeconds }? } }`. `MaxLoadouts` and `Capacity` stay current: when upgrades or live bonuses change them, the server sends `Core_DataChanged("Limits", { MaxLoadouts, Capacity })` and `CoreClient` updates the profile.

## 10. Starting gameplay for a player

Start gameplay (tutorials, timers, rewards) only after `player.Presence == Enum.PlayerPresence.Connected`, not on `PlayerAdded`. Core's clicking and auto-scavenging already wait for it.

## 11. Known gaps *(not built yet)*

- Cross-server events (MessagingService) and global announcements.
- An in-game admin panel (the server API in section 7.1 exists; a panel needs an allowlisted remote).
- Duplicate protection beyond pity (e.g. "no duplicate until set complete").
- Converting v1 components out of quarantine (no v1 components were ever granted in production).

### 11a. Welding stations, repairs, batches, friends luck **(Implemented, v1.4)**

- **Station** (`Core.StationService`, `Config.Weld`): saved in `PlayerData.Station = { Level }`, owned by Core. `Core_UpgradeStation(level)` buys the next level for Scrap and is done at once (v1.6; an old `UpgradeEndsAt` counts as finished). The bonus is added to the click multiplier. `Services/WeldStations` places the stations and tells Core who is standing at one; only then is click Scrap paid.
- **Repair**: `Core_RepairComponent(uid)` raises Condition by `PartEconomy.Repair.Points` for Scrap, up to `MaxCondition`. ConfigValidator refuses prices that would make repair and salvage pay for itself.
- **Batch opening**: `Core_OpenMachines(poolId, count)` (at most `MachineBatch.Max`) opens one after the other with the normal checks and pity, and stops with `err` when money or space runs out.
- **Friends luck**: `Core.FriendBonus`, `Config.FriendLuck`; counted by the server, added like other luck.
- **Sound**: play everything through `Shared.SoundKit.Play(name)`; names are in `Config.Sounds`.

### 11b. Looks, boss parts, missions, styles, companions **(Implemented by Person 2 across areas, v1.5: each owner please review your part)**

- **Parts** (Persons 1, 3): every definition has its own model in `Shared.PartShapes`, drawn by `Shared.PartModels` with rarity, variant, mutation and wear (Condition). `UI/Components/PartIcon` shows the same models in menus. A new definition needs a `PartShapes` entry (tested).
- **Where parts come from** (Person 1): definitions may carry `Season`, `Boss` or `Limited`. `Config.LimitedParts` rotates the Limited Press by the clock, `EventCrate` drops the running season's parts, and components may carry `Tag` ("Winter 2026"). New rarities Relic (bosses) and Seasonal. `GrantSpecific` opts gain `Variant`, `Tag`, `Lucky`.
- **Boss drops** (Person 4): `Config.BossDrops`, paid by `BattleRewardService`; any campaign win can drop a part, by chance and luck, none is certain (`Progression.BossFirst` in older saves is no longer used). A boss drops only its own two parts. Sent as `Drop` or `DropFull` in the `BattleReward` notice. New counter and metric `BossWins`.
- **Styles** (Person 2): `Robots.Styles = { Unlocked, SinceNew }`; `Combat_GetStyles()`, `Combat_RollStyle()`; `Combat_SetStyle` answers `StyleLocked` for a style not rolled yet. The five first styles stay free.
- **2x** (Person 2): `Combat_SetSpeed(fast)`; the server moves `EndsAt`, event `Combat_BattleSpeed`. In PvP both players must ask for it. Replaces Skip.
- **Companions** (Person 3): the server sets player attributes `Showcase` (JSON: looks of the active robot) and `Fighting`; `World/Companions` draws the robots on each client, `UI/RobotInspect` opens their parts.
- **Friends** (Persons 1, 4): `FriendLuck.CurrencyPerFriend` adds to welding Scrap and battle Credits as well as luck.

No schema change: all new saved tables are optional.

### 11c. Parts shop, new tiers, crowd sound **(Implemented by Person 2 across areas, v1.6: each owner please review your part)**

- **Parts shop** (Persons 1, 4): `Core.PartShopService`, numbers in `Config.PartShop`. Six parts per server, new ones every 5 minutes by the clock, same for everyone there, never saved. `Core_GetShop()` -> `{ ok, Stock = { Window, EndsAt, Offers }, Bought }`, `Core_BuyShopPart(window, index)` -> `{ ok, Component?, err? }` (`restocked`, `bad_offer`, `bought`, `full`, `insufficient`), event `Core_ShopRestocked(stock)` to everyone. The part shown is the part sold, so it is not a paid random item. Bought parts have Source `Shop`. `UI/Screens/Shop` sells (the stall on the map is gone since v1.16).
- **Rarities** (Person 1): Exotic (after Legendary), Ascendant (after Seasonal) and Primordial (after Secret, serialized). `Order` numbers moved; ids did not, so saves are unaffected. Never store `Order`.
- **Mutations** (Person 1): Molten, Cryogenic, Voltaic, Irradiated, Voidtouched, Radiant.
- **Modifier kind `ShopLuck`** (Persons 1, 3): makes Legendary-or-better parts likelier in a restock. Global events only.
- **Weather and events** (Person 3): six of each; particle kinds `Rain`, `Meteors` and a real `Dust`.
- **Abilities** (Person 2): NaniteRepair, LifeSiphon, RocketBarrage, PhaseShift, SeismicSlam, BerserkProtocol. The `Combat_SetAbilities` list now comes from `CombatConfig.Abilities`.
- **Sound** (Person 3): `Config.Sounds.Playlists`, `Crowd` and `Library` use free Creator Store ids. Settings `Crowd` and `CrowdVolume`; `SoundKit` group `Crowd`.
- **Stations** (Person 3): twelve levels, each with its own look from `Services/StationLooks`.

No schema change.

### 11d. Public stats, monthly gifts, controllers, reveal scenes, hit sparks **(Implemented by Person 2 across areas, v1.7: each owner please review your part)**

- **Public stats** (Persons 1, 4): `Progression.PlayerStatsService`, numbers in `Config.PlayerStats`. `Progression_GetPlayerStats(userId)` and `Progression_FindPlayer(username)` return the same public card, for players here or away. Cards of players elsewhere come from the DataStore `PublicStats_v1`, so a player who has not joined since this update has none (`no_stats`).
- **Boards** (Person 4): NetWorth, Power, Victories and PlayTime added to `Config.Leaderboards`.
- **Controllers** (Persons 1, 2): `Core.ControllerService`, `Config.Controllers`. Three offers per restock beside the parts. `Core_BuyController(window, index)`, `Core_EquipController(id?)`. New save field `Controllers = { Owned, Equipped? }`, filled in from defaults; no version change.
- **Reveals** (Person 3): `UI/RevealScenes` has a scene per rarity; Mythic and up get a flash teaser first.
- **Part effects** (Persons 2, 3): `Shared.PartAura`, used by `RobotRig` from Detail 0.5 up. At most 4 effects and 45 particles a second per robot.
- **Hit sparks** (Person 2): `Shared.Combat.HitSparks`, used by the main fight and the fights in the rings.
- **Sound** (Person 3): calmer hub and fight playlists; loudness evened out in `Config.Sounds`.

### 11e. Cosmetics **(Implemented by Person 1 across areas, v1.8: each owner please review your part)**

- **Cosmetics** (Persons 3, 4): `Config.Cosmetics` (ids `Emote_*`, `KO_*`, `Win_*`), `Progression.CosmeticService`. `Progression_GetCosmetics()`, `Progression_EquipCosmetic(id)`, `Progression_SetEmoteSlot(slot, id?)`, `Progression_OpenCosmeticCrate(id)`, `Progression_Emote(id)`, `Progression_StopEmote()`. The dance on now is the player attribute `Emote` (`id:count`). **A cosmetic never changes a fight, a price, luck or a stat.**
- **Fights** (Person 2): a fighter in the battle packet may carry `Look = { KO?, Victory? }`: how that player's opponent goes down, and their cutscene. Unknown ids fall back to the classic ones. `CombatConfig.Battle.KoSeconds` (1.5) is the knockout's share of `OutroSeconds` (now 6.4); the cutscene gets the rest. Motions: `Shared.Combat.CosmeticAnimations`; props, light and camera: `Shared.Combat.CutsceneFx`.

No schema change: the new saved tables in `Progression` are optional.

### 11f. Abilities on parts, sixty levels, market filters, flying screens **(Implemented by Person 2 across areas, v1.9: each owner please review your part)**

- **Abilities belong to parts** (Person 2). Players no longer pick them. `CombatConfig.PartAbilities[definitionId]` gives every Systems and Neuroptics part its own ability (23, in `CombatConfig.Abilities`) and every Wiring part its own passive (9, in `CombatConfig.Passives`, logic in `Combat.Passives`). Shells and skeletons have none. **A new Systems, Neuroptics or Wiring part needs a line there** (`Combat_Abilities_Test` checks). `CombatConfig.AbilitiesOf(parts)` reads a robot's.
  - Removed: `Combat_SetAbilities`, `CombatNet.SetAbilities`, `RobotService:SetAbilities` and `SetAbilityUnlockCheck`. An `Abilities` list in older saves is ignored, never deleted. Battle packet fighters gained `Passive`. A `Burn` event's `Ability` can be a passive's id.
  - UI: `Components/PartAbility` shows a part's ability.
- **Campaign** (Person 2): 60 levels in 12 tiers. Looks, moves and lines are in `Shared.Combat.Characters` and `RobotGear`; `BattleRewards.FirstClearCores` (Person 4) covers levels 35 to 60.
- **Market** (Persons 1 and 4): a part on a robot can be listed and comes off every robot in the same change; a locked part is always refused. Core: `LoadoutService.UnequipEverywhere(player, uid)` and `InventoryService.TakeOut(..., { Unequip = true })`. Filters and sorting run on the client (`UI/Lib/PartFilter`, `UI/Components/FilterPanel`) over the 200 cheapest listings the server reads.
- **World** (Person 3): flying fight screens (four since v1.16) (`World/FlyingScreens`), rarity-coloured robot names, quieter steps. The HUD's station button and the "no friends" chip are gone.

### 11g. Timing circles, challenge modes, no ranked **(Implemented by Person 1 across areas, v1.10: each owner please review your part)**

- **Ranked is gone** (Person 2): no ratings, divisions, `Combat_GetLeaderboard`, `RankedLeaderboard` boards or Global board. `Combat_JoinQueue` takes `"Casual"` only. Old saves keep `Pvp.Rating`, `Peak` and `Games`; no new feature should use them.
- **Challenges** (Persons 2, 3): `Combat_Challenge(userId, bestOf 1|3|5, private, rule)`; `rule` is a `CombatConfig.ChallengeRules` id. Errors `InvalidBestOf`, `InvalidRule`. Challenges, battle packets, `ListBattles` and the feed carry `Rule`.
- **Timing circles** (Person 2): `Combat_HitCircle(kind, beat)` -> `{ ok, Value = { Applied }, err? }`. Events `Combat_BattleUpdate(update)` (the fight's own players and spectators) and `Combat_FeedUpdate(update)` (everyone) carry the changed rest of a fight; join it on with `Shared.Combat.BattlePatch`. **A battle packet can now change after it was sent**, so anything that keeps one must apply updates.
- **Result card** (Person 3): `Shared.Combat.VictoryCard`. Rewards on it come from the `BattleReward` notice.
- **Smaller collection rewards** (Person 4): first finds, collection milestones, collection luck and the Collection Bonus upgrade; numbers in `Config`. Rewards already paid stay paid.
- **Map** (Person 3): the Showcase station (`InspectionBay`) is removed.


### 11h. Next fight, versus screen, best parts **(Implemented by Person 1 across areas, v1.11: each owner please review your part)**

- **RobotMath** (Person 2): `Shared.Combat.RobotMath` has the stat formulas and `PowerRating`. `RobotAssembler` uses it, so menus and the server always agree. Results worked out on a client are for showing only.
- **Result card** (Persons 2 and 3): `info.Next = { Text, Busy, Run, Auto, Seconds, SetAuto }` adds a next-fight button and the auto switch. It uses the existing `Combat_StartPve` and `Combat_JoinQueue`; the server checks them as before.
- **Versus screen** (Person 2): `Shared.Combat.VersusIntro` replaces `SpiralWipe`. `CombatConfig.Battle.IntroSeconds` is 3.6.
- **BestParts** (Person 1): `Shared.BestParts`, client side; it equips through `Core_EquipComponent`. No new remotes or save fields.

### 11i. Modelled campaign robots **(Implemented by Person 2, v1.12)**

- `Combat_GetBody(characterId) -> { ok, Value = body, err? }`: a campaign robot's modelled body, about 80 KB, fetched by `Shared.Combat.MeshRobots` when that robot is first shown. Looks only. Others don't call it: `RobotRig.new({ Character = id }, ...)` does everything.
- `RobotRig.ViewScale` (1 or more): how many times further back a picture's camera must stand to fit this robot. It can change once, when the body arrives. `PartIcon.robot` (Person 3, please review) and `VersusIntro` use it.
- No change to fights, stats, saves or character ids. See documentation/ROBOT_MODELS.md.
- v1.13: `Combat_GetBody` also takes a component's DefinitionId (players' parts are modelled too) and allows bursts of 60, 15 a second. `PartIcon` (Person 3, please review) and `World/Companions` show these models; how they are called is unchanged.

### 11k. Bought inventory space **(Implemented by Person 1 for Person 4, v1.14)**

- Reward kind `InventorySpace` (`{ Kind, Amount }`): that much more room for parts, forever. Saved in `Entitlements.InventorySpace`, applied with `InventoryService.SetBonusCapacity(player, "Store:InventorySpace", total)` when data loads and when it is bought. At most `Config.Inventory.MaxBonus.Capacity` in all; past that, buying answers `space_full`.
- `CoreClient` keeps changes that arrive before the profile and applies them to it. Before, they were lost.

### 11l. Fight animation overhaul **(Implemented by Person 2, v1.15)**

- Looks only, on each player's own machine: when blows land, how long moves take, damage, results and `OutroSeconds` are unchanged. See documentation/FIGHT_ANIMATIONS.md.
- **New saved setting** `CameraShake` (number 0..1, default 1) in `Config.Settings` (Person 1, please review), with a row in the Settings screen (Person 3, please review). Old saves get the default.
- `Shared.Combat.FightChoreography` picks the knock-out and the victory from the `BattleId`, so the fight, the ring and the billboards show the same one. `World/FightStage` (Person 3, please review) uses it, and `FightDamage`, the armour that breaks off.
- `RobotRig` gains `Surface`, `PutOn`, `TakeOff`, `SetLight`, `ClipOf`; nothing that was there changed. `CutsceneFx.new` takes `Sound` and `Grade` as well. `Config.Sounds.Library` layers may have a delay as their fourth number (`SoundKit`, Person 3, please review).
- Later the same day: robots have ankles. Modelled shins are split into `ShinL/R` and `FootL/R` pieces when they are built (`MeshRobots`, `PartMeshes`), and `RobotRig` walks by itself from the way its base moves: `SetStride` stays but does nothing. `World/Companions` and `World/Dances` (Person 3, please review) use this; players' own characters keep their soles on the floor in dances too. Part ids `Extra_*` in `PartBodies` now include the wounds `FightDamage` shows.

### 11m. A simpler game **(Implemented by Person 1 across areas, v1.16: each owner please review your part)**

- **Removed** (Person 4): the Achievement Book, daily, weekly and monthly gifts, missions, milestones, season goals, weekly leaderboard prizes, and every remote that belonged to them. Their old save fields stay in the profile and are never read. Players keep what they earned; titles only the book gave are retired, and its four cosmetics are now in the crates.
- **Titles** (Person 4): `Progression.TitleService` replaces `MilestoneService`. `Progression_GetTitles()`, `Progression_EquipTitle(id?)`; picked on your own card in Players.
- **Welding levels** (Person 1): a level now multiplies ALL Scrap from welding, on top of every other bonus: x1, 2, 4, 7, 12, 20, 35, 60, 100, 170, 280, 450 (`Config.Weld`).
- **Scrap Heap parts can only be salvaged** (Persons 1, 4): `LootPools.<id>.SalvageOnly`; the part remembers its machine in `SourceId`. `PartMath.salvageOnly(component)`; `sellValue` is 0 (or half the Credits spent on upgrading it) and selling answers `salvage_only`. The game never pays Credits for Scrap. Players may still trade them or sell them to each other on the market; the part stays salvage-only.
- **First fight** (Person 4): the tutorial fight pays `BattleRewards.Tutorial` once. New optional field `Progression.FirstFight`.
- **Map** (Person 3): the shop stations, the stall and the statue are gone. Screens open from the HUD only. Each player's own welding station stays. Rebuild the map with WorldBuilder.
- **Events and boosts** (Person 3): icons at the bottom left (`UI/EffectIcons`) replace the bars and chips.
- **Screens** (Person 3): one style for all, in `documentation/UI_STYLE.md`. New shared pieces: `CurrencyIcon.price` and `line`, `Components/ActionButton`, `PartGrid`, `PartPanel`, `Toast`, `Lib/ScreenKit`.
- **Welding by holding** (Persons 1, 3): holding WELD sends the normal `Core_Click` every 0.16 s. The server's limits are unchanged.
- **Robots** (Person 2): see documentation/FIGHT_ANIMATIONS.md for how arms, bodies and feet are kept out of each other. Looks only.

No schema version change: all new saved fields are optional.

## 12. Proposals awaiting agreement *(Proposed)*

**12.1 Person 2 — robots on top of loadouts.** Suggested replacement for `combat-systems` section 8:
- A robot = one saved loadout (`LoadoutService`) + Person 2's own `Robots` data (name, fighting style) keyed by loadout index. Combat reads parts with `LoadoutService.GetActiveLoadout` and checks `IsComplete`. Since v0.7 presets can be deleted: re-key `Robots` in `LoadoutService.OnLoadoutDeleted` (section 7).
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
    Robots = { ["<loadout index>"] = { Name: string, Style: StyleId } },  -- abilities come from the parts (11e)
    Pve = { Cleared: number },                                  -- highest PvE level beaten, 0..60
    Pvp = { Wins, Losses, Draws: number, Rating, Peak, Games: number },  -- the last three are left from ranked; nothing uses them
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
  - Challenge game modes: `Classic`, `FairFight`, `SuddenDeath`, `Marathon`, `PowerSurge`, `FistsOnly`, `CritChaos`, `RobotSwap`.
- **Remotes.** Declared in `Remotes.CombatDefinitions` and merged into `Remotes.Definitions`, all `Combat_*`. Client functions return `{ ok, Value?, err? }`. The server sends `Combat_BattleStarted` (the whole battle, once), `Combat_BattleFinished`, `Combat_ChallengeReceived`, `Combat_ChallengeAnswered` and `Combat_ProfileChanged`. Clients use `Shared.Combat.CombatNet`.
  - Battle packet fighters (`Fighters.A` / `.B`): `Name, Style, Abilities, Passive, Mechanics, PowerRating, Visual, CooldownMultiplier`. PvP adds `UserId, OwnerName` (the player's display name; robots often share a name). A saved robot also has `Saved = true` (the battle has `Players.A` only). PvE's opponent adds `Level, Tier, Boss, Color`.
  - Battle summary (`Combat_BattleFinished`): `BattleId, Mode, Winner ("A"|"B"|"Draw"), Reason ("Normal"|"Forfeit"|"Cancelled")`. `Cancelled` (the player left a campaign fight; sent to spectators and the feed only) has no `Winner`. PvE adds `Level, FirstClear`; PvP adds `Saved = true` against a saved robot.
  - `Combat_Challenge` takes the target's `UserId`. It may be negative in Studio tests; the server checks that the player is in the game.
- **Hooks** (server, `Combat.CombatServices`):
  ```lua
  CombatServices.Battles:SetOnFinished(fn(player, outcome))   -- Person 4 grants rewards; combat grants nothing
  -- outcome: { BattleId, Mode, Won, Draw, Level?, Tier?, Boss?, FirstClear?, DeclaredRewards? = { Scrap, Credits },
  --            OpponentUserId?, Forfeit?, Saved? }   -- Saved: fought a copy of OpponentUserId's robot
  ```
- **Person 3.**
  - Arena markers are parts with attribute `ArenaMarker` = `RedCorner` / `BlueCorner` / `RedEntrance` / `BlueEntrance`.
  - Arena: combat uses the `RedCorner` / `BlueCorner` markers on the `WorldBuilder` ring.
  - World modifiers (optional): if `WorldEventService.GetActiveModifiers()` exists, combat reads `CombatThemeBoost` and `CritChanceBonus` (0 to 0.25) from it. It doesn't exist yet (13.5), so combat uses none.
  - `Shared.Combat.CombatPresenter.Crowd` and `.Moment` signals are available.
  - Sound ids go in `CombatConfig.Presentation.Sounds` and `CombatConfig.AbilitySounds`. Combat mutes them when the `SoundEffects` setting is off, and drops camera shake, slow motion and the banner pop when `ReducedMotion` is on.
  - Deleted presets: combat listens to `LoadoutService.OnLoadoutDeleted` and moves robot names and styles down with the presets (one non-yielding update).
  - Tutorial fight: `CombatNet.StartTutorial()` (`Combat_StartTutorial`, returns the battle id) starts a short (about 20 s), easy fight against a Training Dummy that the player always wins, even with an unfinished robot. It is private and gives no progress or rewards. Its `Combat_BattleFinished` summary has `Tutorial = true`, and combat's client then calls `CoreClient.SetTutorialDone()`.
  - Battle feed for TVs and billboards: `Shared.Combat.BattleFeed` (client). It is started by combat's client; screens call `BattleFeed.GetLive()` when they redraw: `{ { BattleId, Mode, BestOf, RingId?, Game, Phase, Winner?, Forfeit, Saved, A = { Name, Owner?, Health, MaxHealth }, B = {...} } }`, and can listen to `BattleFeed.Changed`. The server sends each public battle once to everyone when it starts (`Combat_FeedStarted`, a spectator packet) and when it ends (`Combat_FeedFinished`, the summary); health is replayed locally. `Combat_GetFeed` returns battles already running, for players who just joined.
  - Rings (Person 3 places them): a `Model` tagged `CombatRing` with a number attribute `RingId`, containing that ring's `ArenaMarker` parts. Each battle gets the lowest free ring (`RingId` in its packet) and plays there. A player within `CombatConfig.Rings.WatchRadius` (35 studs, or the ring's `WatchRadius` attribute) of a ring with a live public fight spectates it; walking away gives the normal camera back. With no tagged rings, fights play at the nearest arena markers as before.

## 15. Economy and progression (Person 4) *(Built on `economy-and-progression`, needs review)*

**Reviewers:** Person 1 (15.5, remotes), Person 2 (15.4), Person 3 (screens). Numbers, screens and data: `documentation/ECONOMY.md`.

### 15.1 What it uses

Core through its public APIs only. It sets `MachineService.SetUnlockCheck` and `CombatServices.Battles:SetOnFinished` (one handler each, so nobody else may set them), registers one `ModifierService` source named `"Progression"`, and owns `MarketplaceService.ProcessReceipt` for the whole game.

### 15.2 Server API

```lua
local Economy = require(game.ServerScriptService.Progression.ProgressionServices).Economy  -- nil until started
Economy.Tournaments:SetNextType("Special")     -- the next registration is this Config.Tournaments type
Economy.Boards:AddPoints(player, points)        -- weekly board
Economy.Store:HasPass(player, "VipWorkshop")    -- never yields
```

### 15.3 Remotes

All `Progression_*`, declared in `Remotes.ProgressionDefinitions`, used through `Shared.ProgressionClient`. The worn title is the player attribute `Title`.

### 15.4 Request to Person 2

A public call to start a fight between two chosen players:
```lua
BattleService:StartTournamentMatch(a, b, { BestOf = 1 | 3 }): (battle?, reason?)
-- Mode "Tournament", evened-out stats, both removed from the queue, spectatable
```
Until it exists, `Progression.TournamentCombat` calls the private `_startPvp`, and only there. Please tell Person 4 before changing `_startPvp`.

**Built by Person 2** (`combat-team-tasks`): `BattleService:StartTournamentMatch(a, b, { BestOf })` exists as described. It also refuses `InvalidBestOf`, `InvalidTarget` (same player twice) and `Busy`. Its outcome has `Mode = "Tournament"`. `Progression.TournamentCombat` already prefers it, so no change is needed there.

### 15.5 Requests to Person 1

| Request | Why | Until then |
|---|---|---|
| `PlayerDataService.SaveNow(player): boolean` (yields; true = stored) | Roblox must only be told "granted" once a purchase is saved | Developer products are hidden |
| `PlayerDataService.SaveTogether(a, b, apply): (boolean, string?)`. `apply()` never yields and returns ok, err; store both players or restore both | Two separate saves can copy or destroy a traded part if the server crashes between them | Trading refuses to run |
| Traded parts: skip discovery Credits and collection entries? (`NoRewardSources` has no `"Trade"`) | Passing a part between accounts pays each of them | A received part can't be traded again for 24 h |
| Extra loadouts and inventory space from a game pass | `MaxLoadouts` and `Capacity` read only upgrades | Those passes aren't offered |
| Luck for a single machine | Modifier sources don't know the pool | Not offered |
| Rerolling or refining a part | Stats are Core's | Those tokens aren't offered |

**Person 1's answers (v1.0):**

- **`SaveNow`: built.** `PlayerDataService.SaveNow(player): boolean` saves now and yields. It returns true only once the data is known to be stored. It returns false if the player isn't loaded, the save failed or the lock was lost, and always false in memory-only mode (Studio without API access), where nothing is ever stored. While a `SaveTogether` for that player is running, it waits for it to finish first.
- **`SaveTogether`: built.** `PlayerDataService.SaveTogether(a, b, apply): (boolean, string?)`.
  - `apply()` runs first. It must not yield, and it returns true, or false and a reason having changed nothing.
  - Then both players are stored with the change, or both are put back. Only what `apply()` changed is undone: anything else that happens while the writes are out (a click, a purchase) is kept.
  - Errors: `"same_player"`, `"not_loaded"`, `"apply_yielded"`, `"failed"` (apply errored), `"unavailable"` (no transaction store), `"save_failed"`, or apply's own reason.
  - Crash-safe at every step. Each player's record is first written with the new data AND the data from before (`Pending`). Then one key in the `PlayerDataTx` store (`PlayerDataTx_Studio` in Studio) is set to `"committed"`; that single write is when the trade happens. A server that later loads a record carrying `Pending` looks that key up. If it isn't `"committed"`, the server marks it `"aborted"` and loads the data from before. Both players always land on the same side.
  - If the outcome can't be written either way, both players are kicked without saving, and their next load settles it.
  - Crash tests: `tests/Cases/PlayerDataJoint_Test.luau` kills the server after the first write, before the commit and after the commit.
- **Traded parts: no first-find rewards.** A part with `Source = "Trade"` adds no `Collection` entry and pays no discovery Credits (`"Trade"` is also in `NoRewardSources`). It still counts in `Stats.ComponentsObtained`. Person 4 may drop the 24 h hold if it was only there for this.
- **Extra loadouts and inventory space: built (v1.1).** `LoadoutService.SetBonusLoadouts(player, source, amount)` and `InventoryService.SetBonusCapacity(player, source, amount)` (section 7.1 list above). Call them with your pass key as the source while Roblox says the player owns the pass, and with 0 when it doesn't; Core forgets them when the player leaves. Totals are capped by `Config.Inventory.MaxBonus` (2 presets, 2000 parts). `Config.Inventory.MaxLoadouts` rose from 8 to 10 so 3 base + 4 upgrades + 2 bonus fits.
- **Luck for a single machine: built (v1.2).** Give a boost or event modifier a `Pool`, or return a bonus from your source only when its third argument is that pool (section 8, "One-machine luck"). E.g. a "Foundry Luck" product: `Rewards` → `BoostService.AddTimed(player, "ShopFoundryLuck", "Luck", 1, 1800, "Store", { Pool = "Foundry" })`. It still changes random odds, so it is a paid random item like Luck Boost.
- **Still open:** rerolling or refining parts. Proposed in 15.7; built once Person 4 agrees the rules.

### 15.6 Answers

- **12.2:** yes, `Cores` will be sold for Robux, so `CoreVault` stays a paid random item.
- **Machines now have unlocks:** Foundry after 5 machines, Core Vault after PvE level 10 (`Config.MachineProgression`). A pool missing from that file is locked.

### 15.7 Rerolling and refining parts *(Proposed by Person 1, needs Person 4's answers)*

Two ways to improve a part you already own, as asked in 15.5. Core would build and own both (stats are Core's). Person 4 decides prices, where the currency comes from, and whether to offer them at all. Numbers below are starting points; every one lives in `Config.PartEconomy` and can change without code.

**Ground rules (proposed as fixed):**

1. **Nothing beyond a perfect roll.** Rerolling and refining only move a stat within the range a lucky machine roll can already give. A free player can get the same part by opening machines, so PvP stays fair (ECONOMY.md: "No pass raises robot stats").
2. **Never paid for with Robux, directly or through Cores.** Cores are sold for Robux (15.6), and rerolling is random, so paying with Cores would make it a paid random item (region checks, unlisted products, shown odds). Paying with Credits and Scrap, which are only earned in play, avoids that. No developer product or pass may sell rerolls, refines or their currency.
3. **What never changes:** `Uid`, `DefinitionId`, `Rarity`, `Mutation`, `Variant`, `Serial`, `Condition`, `Level`, `Source`, `PaidRandom`, `Visual`. Only the stat rolls move. Condition stays the part's wear, not something you can buy back.
4. **No profit loop.** Core's `ConfigValidator` refuses prices where a refine costs less than the salvage or sell value it adds, so refining then selling can never make money.
5. **Locked parts are refused** (a lock means "don't touch"). Equipped parts are allowed, like upgrades; Person 2 to confirm battles read stats when a match starts.

**Reroll** (random, keep the better one):

```lua
InventoryService.RerollComponent(player, uid): (ok, { Old: ComponentInstance, New: ComponentInstance } | err)
InventoryService.ResolveReroll(player, uid, keep: "New" | "Old"): (ok, ComponentInstance | err)
-- errors: not_loaded, not_owned, locked, pending (a reroll already waits for an answer),
--         no_pending, max_rerolls, insufficient, bad_request
```

- Rolls every stat's quality again, exactly as a machine does (uniform 0–1 per stat), and shows the result next to the old one. The cost is paid when rolling. The player then keeps either version; nothing else is possible in between.
- An unanswered reroll is kept in memory only. If the player leaves or the server stops, the old version stays. So a reroll can never lose a part, and leaving can't be used to dodge the cost.
- The odds are simple and shown before paying: "each stat is rolled again anywhere in its range, every value equally likely".
- Cost: Credits, rising with each reroll of the same part. Proposed: `round(RerollBase × rarity factor × RerollGrowth ^ Rerolls)` with `RerollBase = 40` and `RerollGrowth = 1.5`, the same rarity factors as upgrades. `MaxRerolls` per part = 10.

**Refine** (no luck, one stat at a time):

```lua
InventoryService.RefineComponent(player, uid, stat): (ok, ComponentInstance | err)
-- errors: not_loaded, not_owned, locked, bad_stat, max_refines, perfect (stat already at the top), insufficient
```

- Raises one stat's quality by `RefineStep = 0.1` (a tenth of its range), up to 1.0, the perfect roll.
- Cost: Credits plus Scrap, rising with each refine of the same part. Proposed: `round(RefineBase × rarity factor × RefineGrowth ^ Refines)` Credits with `RefineBase = 60` and `RefineGrowth = 1.6`, plus `RefineScrap = 500 × rarity factor`. `MaxRefines` per part = 5, so refining alone can't max a weak part.

**Data changes (schema v4, migrates on load):**

- Parts gain `StatQuality = { [StatId]: 0..1 }`, `Rerolls = 0` and `Refines = 0`. Today only the average `Quality` is saved, so refine has nothing per stat to raise.
- Old parts get `StatQuality` worked back from `RolledStats`. This is exact enough, because the roll is a straight line between Min and Max. Every stat stays the same on load.
- `RolledStats` stops being "never changes": reroll and refine rewrite it with the same formula (section 2.3), then `Stats` follows the part's `Level` as now. `Quality` stays the average of `StatQuality`, so salvage and sell values follow.

**Remotes and client:** `Core_RerollComponent(uid)`, `Core_ResolveReroll(uid, keep)` and `Core_RefineComponent(uid, stat)`, rate-limited like upgrades. `CoreClient` gets the matching calls, and the reroll prices come from `Shared.PartMath` so the screen shows them before paying. Screens are Person 3's.

**Questions for Person 4:**

1. Credits and Scrap as above, or a separate earned currency (e.g. "Tune-Up Kits" from milestones and the season shop)? A separate one is easier to balance, but it's one more thing to show.
2. Are the starting prices and limits roughly right for your economy (Credits from battles vs. upgrade costs)?
3. Reroll with "keep old or new" (proposed), or always replace (cheaper, but harsher)?
4. Should reroll and refine unlock with progression (e.g. after a milestone), through `MachineService.SetUnlockCheck`-style hooks?
5. Anything you want left out of the first version?

When the answers are in, Core builds it with tests, raises the schema to v4 and marks this section **Implemented**.

---

### 15.8 Player market: `TakeOut` / `PutBack` *(Built by Person 4 in Core's InventoryService, needs Person 1's review)*

The market (ECONOMY.md 7b) sells a part while its seller is offline, on any server. That needs a part to leave the inventory without being destroyed and to come back exactly as it was, which no existing function did (`GrantSpecific` makes a new part; `TransferComponent` needs both players on one server). Person 4 added two small functions, written like `TransferComponent` and using its checks, so Person 1 please review them in the PR:

```lua
InventoryService.TakeOut(player, uid, reason, opts?) -> (ok, ComponentInstance | err)
    -- Same refusals as TransferComponent: not_loaded, not_owned, locked, equipped, paid_item (unless
    -- opts.AllowPaidRandom). Removes the part and returns a full plain copy. Never yields.
InventoryService.PutBack(player, component, reason, opts?) -> (ok, err?)
    -- Adds that exact part through _insert (validated, space, duplicate_uid). opts.FromUserId = bought
    -- from that player: arrives as Source "Trade" (no collection entry, no discovery Credits, trade hold).
```

- The caller stores the copy in the **same player's** data (`Progression.Market.Listings`) in the same change, with no yield in between, so a part is always in exactly one saved place.
- The market only opens when both functions exist (`core.takeOut`/`putBack` in ProgressionBootstrap). If Person 1 would rather own a different shape, the market only calls these two.
- Tests: `EconomyMarket_Test` (Core functions at the end, plus crash and race tests for the market).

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
| 0.7 | 2026-12-18 | Schema v3. Parts gain `Condition` (1–100), upgrade `Level` and `RolledStats`; v2 parts migrate unchanged. Part upgrades, salvage (Scrap), sell (Credits), discovery rewards and deleting loadout presets (section 7, 7.2). `Core_DeleteLoadout`, `Core_UpgradeComponent`, `Core_SalvageComponents`, `Core_SellComponents`. `LoadoutService.OnLoadoutDeleted` for combat's `Robots` keys. `Shared.PartMath`, `Config.PartEconomy`, list remote arguments. |
| 0.8 | 2026-12-18 | `Settings.TutorialDone` (boolean, default false) for the tutorial; `CoreClient.SetTutorialDone` / `IsTutorialDone`. No schema change. |
| 0.9 | 2026-12-18 | Daily rewards (Person 4's area, first version by Person 1): `Progression_GetDailyReward` / `Progression_ClaimDailyReward` via `Remotes.ProgressionDefinitions`; data in `Progression.DailyRewards`. No schema change. |
| 0.9 + economy | 2026-12-18 | Person 4 adds section 15 (economy API, remotes, requests for `SaveNow`, `SaveTogether` and `StartTournamentMatch`). No schema change. Version number left for Person 1 to bump on merge. |
| 0.8 + combat | 2026-12-18 | Person 2: deleted presets re-key `Robots`; tutorial fight (`Combat_StartTutorial`); battle feed (`Combat_FeedStarted`, `Combat_FeedFinished`, `Combat_GetFeed`, `Shared.Combat.BattleFeed`); rings (`CombatRing` tag, `RingId`). Section 14. Version number left for Person 1. |
| 1.0 | 2026-12-20 | Takes in "0.9 + economy" and "0.8 + combat". Answers 15.5: `PlayerDataService.SaveNow` and `SaveTogether` (crash-safe joint save, new `PlayerDataTx` store, saved records may carry `Pending` until their next save); traded parts add no collection entry and pay no discovery Credits. No schema change. |
| 1.1 | 2026-12-20 | Live limit bonuses for game passes: `InventoryService.SetBonusCapacity`, `LoadoutService.SetBonusLoadouts`, `Config.Inventory.MaxBonus`; `MaxLoadouts` hard cap 8 → 10. `Core_DataChanged("Limits", …)` keeps the client's `MaxLoadouts` / `Capacity` current. No schema change. |
| 1.2 | 2026-12-20 | One-machine luck: boosts (`AddTimed` opts `{ Pool }`) and event modifiers (`Pool`) for one `Config.LootPools` id; `poolId` argument on `GetLuck`, `GetMutationChanceMultiplier`, `Aggregate`, and as the third argument to sources. Machine opens and odds use the machine's luck. Saved boosts may carry `Pool`. No schema version change. |
| 1.3 | 2026-12-20 | Section 15.7 *proposed*: rerolling and refining parts (rules, API, schema v4 plan, questions for Person 4). Nothing built yet. |
| 1.5 | 2026-12-21 | Section 11b: unique part models and pictures, boss and limited and season parts, item tags, missions, rollable styles, 2x fights, companions, friends currency bonus. No schema change. |
| 1.6 | 2026-12-21 | Section 11c: parts shop, three rarities, six mutations, `ShopLuck`, weather, events, abilities, crowd sound setting; station upgrades are instant (11a). No schema change. |
| 1.7 | 2026-12-21 | Section 11d: public stats and four boards, weekly and monthly gifts, controllers, reveal scenes, part effects, hit sparks. New save field `Controllers`, no version change. |
| 1.8 | 2026-12-21 | Section 11e: Achievement Book, emotes, KO finishers, victory cutscenes, cosmetic crates and packs, `Look` in the battle packet, shops dressed by title. No schema change. |
| 1.9 | 2026-12-21 | Section 11f: abilities belong to parts (`Combat_SetAbilities` removed), passives, 60 campaign levels, market filters and listing equipped parts, flying screens. No save change. |
| 1.10 | 2026-12-21 | Section 11g: ranked removed, eight challenge modes and best of five, timing circles (`Combat_HitCircle`, `Combat_BattleUpdate`, `Combat_FeedUpdate`), smaller collection rewards, Showcase replaced by the parts shop. No schema change. |
| 1.11 | 2026-12-22 | Section 11h: next fight on the result card, versus screen instead of the spiral, `RobotMath` and `BestParts` shared modules. No new remotes, no schema change. |
| 1.12 | 2026-12-22 | Section 11i: modelled bodies for all 60 campaign robots, one new remote (`Combat_GetBody`), `RobotRig.ViewScale`. No schema change. |
| 1.13 | 2026-12-22 | Section 11i: modelled meshes for players' 74 parts, served by `Combat_GetBody`. No new remote, no schema change. |
| 1.14 | 2026-12-23 | Section 11k: `InventorySpace` rewards (store product), early client updates kept until the profile arrives. New optional field `Entitlements.InventorySpace`, no version change. |
$1
| 1.16 | 2026-12-31 | Section 11m: achievements, gifts, missions and milestones removed, welding levels multiply all welding Scrap, Scrap Heap parts salvage-only, map without stations, effect icons, new screens and tutorial. Remotes removed, none changed; new optional field `Progression.FirstFight`. |
