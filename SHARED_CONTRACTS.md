# IRONCLASH Shared Contracts

**Status: v0.3.** Sections marked **Implemented** are built and covered by tests in `tests/` (173 passing in Studio). Sections marked *Proposed* still need agreement before anyone codes against them.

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
	Stats: { TotalClicks, CritClicks, ScrapFromClicks, ScrapFromAuto, MachinesOpened, ComponentsObtained, FirstJoin, LastJoin: number },
	Robots: { [string]: any },        -- Person 2
	Progression: { [string]: any },   -- Person 4
	Upgrades: { [UpgradeId]: number },-- Person 4 writes levels; Core reads (Config.CoreUpgrades)
	Tournaments: { [string]: any },   -- Person 4
	Entitlements: { [string]: any },  -- Person 4 (game passes, product receipts)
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
```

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
| `Core_ClickResult` | Event S→C | | `{ Seq, Scrap, Crit, Combo, ComboMultiplier, Overcharged, Charge, Balance }` |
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
- Future accessibility auto-click or server automation must use a separate entry point with its own source tag and rate, never `Core_Click`.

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
-- errors: not_loaded, not_owned, locked, equipped, full, bad_definition, bad_rarity, sold_out, unavailable, paid_item, same_player

-- LoadoutService: five slots, one per category, holding Uids (never copies).
LoadoutService.GetLoadouts(player) / GetActiveLoadout(player) -> { [Category]: ComponentInstance }
LoadoutService.IsComplete(player, index?) / IsEquipped(player, uid) / MaxLoadouts(player)
LoadoutService.Equip(player, index, uid) / Unequip(player, index, category) / SetActive(player, index) / CreateLoadout(player)
-- errors: not_loaded, bad_index, not_owned, invalid_component, bad_category, max_loadouts
```

Saved loadouts: 3 + `LoadoutSlots` upgrades, hard max 8. Inventory: 500 + `InventorySpace` upgrades. On load, invalid components are quarantined and broken loadouts repaired.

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
ModifierService.GetMutationChanceMultiplier(player) / GetAutoScavengePerTick(player)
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
CoreClient.OpenMachine(poolId) / GetOdds(poolId) / Equip(i, uid) / Unequip(i, category)
CoreClient.SetActiveLoadout(i) / CreateLoadout() / SetLocked(uid, locked) / SetSetting(id, value)
CoreClient.DataChanged: Signal(area, snapshot)   CoreClient.InventoryChanged: Signal(delta)   CoreClient.ModifiersChanged: Signal(active)
```

`ProfileView` = `{ Currencies, Components, QuarantinedCount, Loadouts, Collection, Boosts, Settings, Stats, Upgrades, Rng, MaxLoadouts, Capacity, Luck, EventModifiers, Click = { Interval, JitterTolerance } }`.

## 10. Starting gameplay for a player

Start gameplay (tutorials, timers, rewards) only after `player.Presence == Enum.PlayerPresence.Connected`, not on `PlayerAdded`. Core's clicking and auto-scavenging already wait for it.

## 11. Known gaps *(not built yet)*

- Cross-server events (MessagingService) and global announcements.
- Offline auto-scavenge earnings.
- Accessibility auto-click / server automation entry point (design in section 5).
- Admin tools: inspecting/restoring quarantined components, granting currency.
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

> Must be reconciled with §8 before it is accepted: §8 already says weather and events push modifiers into `EventModifierService` (ids `"Weather"` and `"Event:<Name>"`). Person 3 will move `WorldEventService` onto that instead of the separate `GetActiveModifiers()` below.

**Reviewers:** Person 1 (RNG/luck), Person 2 (combat modifiers), Person 4 (scrap, event rewards, event shops).
Section 8 is used by Person 2's robot proposal on `combat-systems`, so this is section 9.

### 13.1 Who decides what

| Decision | Owner |
|---|---|
| Which weather, global events and seasons are active, and when they start and end | **Person 3**: `WorldEventService` (server) |
| What each event *declares* (e.g. "Luck x2", "Golden variants x3") | Person 3 config, `ReplicatedStorage.Config.World`, reviewed by the backend owner each modifier affects |
| Actual odds, luck, scrap amounts and combat numbers | Person 1 (`RngService`), Person 4 (`CurrencyService`), Person 2 (combat): they **read** the modifiers below and apply them |
| Event currencies, shops, quests and rewards | Person 4 |
| Lighting, particles, audio, banners, countdowns, decorations, reveal effects | Person 3 (client) |

`WorldEventService` never changes inventory, currency or odds by itself.

### 13.2 Server interface *(server-only)*

```lua
local WorldEventService = require(game.ServerScriptService.Services.WorldEventService)

WorldEventService.GetActiveModifiers(): Modifiers
-- The final, already-stacked modifiers from the current weather + global events + season.
-- Backends call this when they roll or pay out. Cheap; safe to call per roll.

WorldEventService.GetState(): WorldState      -- read-only snapshot (see 13.4)
WorldEventService.IsSeasonActive(seasonId: string): boolean
WorldEventService.Changed: RBXScriptSignal     -- fires (state) after any start or end
```

```lua
type Modifiers = {
	Luck: number,                              -- multiplier for RngService luck, 1 = no change
	ScrapMultiplier: number,                   -- multiplier for scrap earned, 1 = no change
	RarityWeight: { [string]: number },        -- per rarity, multiplies that rarity's loot weight
	VariantWeight: { [string]: number },       -- per mutation/variant id (Golden, Frozen, ...)
	CombatThemeBoost: { [string]: number },    -- per ability theme (Electric, Frost, Void, ...); Person 2 decides if/how it applies
	CritChanceBonus: number,                   -- added to crit chance if combat has crits (0 = none)
}
```

Missing keys mean "no change" (`1` for multipliers, `0` for bonuses).

### 13.3 Stacking rules

- Each modifier key has a rule in `Config.World.Stacking`: `Multiply` (multiply all sources) or `Highest` (use the biggest one), plus a `Max` cap.
- Defaults: Luck multiplies, capped at x4. Scrap multiplies, capped at x3. Rarity, variant and theme weights use the highest source, capped at x5.
- The UI shows players the **final effective** value (e.g. "Luck x3 (Lucky Hour x2 · Season x1.5)").

### 13.4 Client-visible state

Attributes on `ReplicatedStorage.WorldState` (a Folder the server creates at start). Clients read them and never write them. Times are `workspace:GetServerTimeNow()` seconds.

| Attribute | Type | Meaning |
|---|---|---|
| `WeatherId` | string | Active weather id, `"Clear"` when none |
| `WeatherEndsAt` | number | When it ends |
| `EventsJson` | string | JSON array `[{ Id, StartedAt, EndsAt }]` of active global events |
| `SeasonId` | string | Active seasonal event id, `""` when none |
| `SeasonEndsAt` | number | When the season ends |
| `ModifiersJson` | string | The final `Modifiers` plus a per-source breakdown, for display |
| `HistoryJson` | string | The last 10 finished events and weathers `[{ Id, Kind, StartedAt, EndedAt }]` |

No remotes are needed: this is server → client display data only.

### 13.5 Requests to other owners

- **Person 1:** `RngService.Roll` should multiply luck by `GetActiveModifiers().Luck`, and loot weights by `RarityWeight`/`VariantWeight`, **before** computing the % odds shown to players, so the displayed odds stay exact.
- **Person 1:** mutations/variants (Golden, Frozen, Void, ...) aren't in `ComponentInstance` yet. Proposal: an optional field `Variant: string?`. Person 3 owns how each variant looks.
- **Person 4:** `CurrencyService` applies `ScrapMultiplier` to scrap gains; seasonal currencies, shops and rewards reference a season by its `Id` in `Config.World.Seasons`.
- **Person 2:** decide whether `CombatThemeBoost` and `CritChanceBonus` affect combat numbers or only effects.

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
| 0.2 | 2026-12-17 | PlayerDataService implemented: storage format, Studio store, kick-on-unsafe-load, WaitForData/Update details. |
| 0.3 | 2026-12-17 | Core implemented: schema v2 (migration from v1), five categories, ten rarities, ComponentInstance v2, currencies incl. EventTokens, CurrencyService moved to Core as the validated ledger (Person 4 calls it), RNG/luck/pity/odds, machines, inventory, loadouts, clicking, boosts, event modifiers, RemoteGuard, Core remotes, CoreClient. Supersedes Person 2's slot/rarity/stat proposal (section 12.1). |
