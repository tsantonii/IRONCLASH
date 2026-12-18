# Core Architecture (Person 1)

How the Core foundation is built, why, and what is still missing. Interfaces are in [SHARED_CONTRACTS.md](../SHARED_CONTRACTS.md); this file explains the inside.

## Module map

```
ReplicatedStorage
  Config/            data only, no logic (except tiny lookup helpers)
    Rarities  Components  Mutations  LootPools  Luck  Click  Currencies
    Inventory  CoreUpgrades  Settings
  Shared/            pure modules usable on client and server
    Signal           tiny event
    Validate         remote argument validation
    Probability      luck + normalisation + weighted pick (the only odds math)
    ComponentValidator  "could this component legitimately exist?"
    CoreClient       client API for UI (Person 3)
  Remotes/
    Definitions      every remote, its args and rate limit
    Net              create (server) / find (client) remote instances

ServerScriptService/Core
  CoreBootstrap.server   calls CoreRoot.start()
  CoreRoot               composition root: builds and wires every service
  CoreRemotes            binds Core remotes, replicates data to clients
  ConfigValidator        refuses to start on a broken config
  PlayerDataService/     DataStore, session lock, schema + migrations
  RemoteGuard  RateLimiter  SuspicionLog      security layer
  CurrencyService                             validated ledger
  EventModifierService  BoostService  ModifierService   modifier stack
  RngService  ComponentFactory  SerialService  PaidRandomPolicy  MachineService
  InventoryService  LoadoutService  SettingsService
  ClickService/ (ClickMath)  AutoScavengeService (online ticks + offline earnings)
  AdminService           server-only support tools, audited
```

## Design rules

1. **Server decides, client asks.** No remote accepts an amount, price, stat, rarity or result. Clicks send only a sequence number; machines send only a pool id.
2. **One writer per data area.** `Schema.AREAS` lists the owner of every area. Core areas are written only by their service.
3. **One place for each calculation.** Odds: `Shared.Probability`. Luck and multipliers: `ModifierService`. Click reward: `ClickMath`. Stat bounds: `ComponentValidator`. Nobody re-implements these.
4. **Dependency injection everywhere.** Each service is `Class.new(deps)`; tests build a whole isolated Core with fake data, clock, RNG, remotes and policy (`tests/TestKit.luau`). The module-level functions (`CurrencyService.Add(...)`) forward to the shared instance built by `CoreRoot.get()`.
5. **Fail closed.** Unsafe data load → kick, not blank data. Policy lookup fails → treat as restricted. Invalid component → quarantine. Bad config → Core does not start.
6. **No yields inside money/item changes.** `PlayerDataService.Update` refuses functions that yield. Machine opening does all yielding work (policy lookup, serial number) first, re-checks, then charges and grants with no yields in between, so concurrent requests can't double-spend.

## Request flows

**Click.** `CoreClient.Click()` (local throttle at the server interval, instant `Clicked` signal) → `Core_Click(seq)` → `RemoteGuard` (flood bucket 20 / 15 per s, arg check) → `ClickService.HandleClick`: loaded + connected → seq > last → `os.clock()` schedule check → `ClickMath.reward` with `ModifierService.GetClick` → `CurrencyService.Add` + Stats → `Core_ClickResult`. A rejected click costs a table lookup and a counter increment.

**Machine.** `Core_OpenMachine(poolId)` (Exclusive: one in flight per player) → `MachineService.OpenMachine`: pool/enabled/loaded → unlock check (Person 4) → paid-random policy → space → afford → `RngService.RollRarity` (luck + pity) → `RollDefinition` → serial (DataStore counter, yields) → `ComponentFactory.Create` (validated) → Spend → insert → pity → stats.

**Join.** `PlayerDataService` loads (lock, migrate, reconcile) → `Loaded` → `LoadoutService.Repair` + `InventoryService.ValidateAll` (quarantine) → `AutoScavengeService.GrantOffline` → client calls `Core_GetProfile` → afterwards `Core_DataChanged` / `Core_InventoryChanged` keep it current.

**Leave.** `PlayerRemoving` (or `BindToClose`) → `PlayerDataService._release`:
1. Runs the `OnReleasing` handlers, one at a time with a 5 s limit each, while `Update` still works (combat records forfeits here).
2. Marks the player as left, so no more updates are accepted.
3. Does the final save and drops the session lock.

Runs once even when both `PlayerRemoving` and `BindToClose` fire.

## Why the click check works this way

A plain "reject if less than 0.12 s since the last accepted click" rejects real players: network jitter can deliver two clicks sent 0.12 s apart only 0.09 s apart. Core instead keeps a schedule: each accepted click books the next slot one interval after the previous slot, and a click may arrive up to `JitterTolerance` (0.03 s) before its slot. Early packets are fine, but every accept still advances the schedule by a full interval, so the long-run maximum is exactly 1 / interval. The live Studio check: 3.3 s of client clicking → 25 sent, 25 accepted; 100 raw remote calls in one frame → 1 accepted.

## Accessibility auto-click

For players who can't click repeatedly. The `AutoClick` setting turns it on, and a server loop (`ClickService.AutoTick`, every `AutoClick.IntervalSeconds`) clicks for them. Design choices:

- **The server clicks, not the client.** Nothing new to forge: the only client input is a validated boolean setting, through the existing `Core_UpdateSetting`.
- **One shared schedule.** An auto-click takes a slot exactly like a manual click, so manual + auto together can never beat `1 / interval`. In a unit test, 10 s of manual spam plus auto-click accepted 84 clicks, the same maximum as manual alone; the spammer's clicks took every slot, so auto-click added nothing.
- **Fair, not stronger.** Same reward math as manual clicking (combo and crits included), at most at a quarter of the manual rate (0.5 s vs 0.12 s). `RewardMultiplier` (0 to 1) can lower it.
- **No false suspicion.** A manual click that lands on a slot the player's own auto-click just took is rejected without a SuspicionLog entry.
- **Not an AFK farm.** Each session ends after 30 minutes and sets the setting back to `false`; one tap turns it on again. Players who aren't `Connected` (still loading, pre-roll ad) aren't clicked for.
- **Separate stats.** `Stats.AutoClicks` / `ScrapFromAutoClicks`, currency reason `AutoClick`, so analytics and leaderboards can tell auto from manual.

Live Studio check through real remotes: auto-click on for 4 s → 8 auto-clicks (exactly 2/s), 0 after turning it off, 0 counted as manual clicks.

## Offline earnings

Every save stamps `Stats.LastSeen`; every load stamps `Stats.LastJoin`. On load, `GrantOffline` pays for `LastJoin − LastSeen` (at least 60 s, at most 8 h) at half the permanent auto-scavenge rate. Design choices:

- **Permanent rate only.** A boost or event active at the moment of joining must not multiply hours of absence, so `GetAutoScavengePerTick(player, true)` leaves them out.
- **Paid once per session.** `Stats.OfflinePaidAt = LastJoin` is written before the scrap, and nothing in between yields.
- **Safe after a crash.** If a server crashes, `LastSeen` is the last autosave (≤ 60 s old), so the gap can include up to a minute the player was online. Their online earnings from that minute were lost in the crash anyway, so they aren't paid twice.
- **Clock skew or bad data pays nothing.** A negative or non-numeric gap is ignored.

## Support tools

`AdminService` has no remote. Staff use it from the Studio command bar on a running server or from other server scripts. Every action needs a note and is recorded in the player's `Audit.Admin` (last 100 entries, never replicated). Restoring from quarantine re-runs `ComponentValidator` and moves the item in a single `Update`. Old v1-format items can't be restored; grant a replacement instead.

## Tests

`tests/Cases/*_Test.luau`, run in Studio Play (server): `require(game.ServerStorage.UnitTest.RunUnitTest)()`. 264 tests on main + Core, all passing on 2026-12-18 (`PartEconomy_Test` covers condition, upgrades, salvage/sell, discovery rewards, deleting presets and the schema v3 migration). `tests/TestKit.luau` builds an isolated Core for tests.

## Incomplete features

- Cross-server global events (MessagingService) and announcements.
- In-game admin panel (the server-side `AdminService` exists; a panel needs a remote with a server-side allowlist).
- Advanced duplicate protection beyond pity.
- Real component definitions, balance numbers, rarity colours and models (placeholders now).
- Text filtering: Core stores no player-written text. Anyone adding names (robots) must filter with TextService.

## Known risks

| Risk | Impact | Mitigation / next step |
|---|---|---|
| Whole-area copies on every `Update` (Inventory deep-copies the whole component map per grant) | Server CPU with very large inventories | Capacity 500 (+upgrades). If inventories grow past ~5,000, add a targeted inventory write API. |
| Inventory replication sends deltas, but `Core_GetProfile` sends the whole inventory | Join payload size for big inventories | Page the inventory if it grows large. |
| Serial numbers: a grant that fails after taking a serial leaves a gap | Cosmetic (missing #) | Acceptable; serials are never reused. |
| Event modifiers are per server | Players in different servers see different events | Add MessagingService sync when global events are designed. |
| `Cores` assumed Robux-purchasable | If wrong, CoreVault is needlessly restricted in some regions | Person 4 to confirm in `Config.Currencies`. |
| DataStore budget: every machine open with a serialized result makes one extra DataStore call | Throttling during big events | Only Secret/Exclusive/limited items are serialized. |
| Combat contract conflict with `combat-systems` proposal | Person 2 may have built on 4 slots | Reconciliation in SHARED_CONTRACTS section 12.1; needs Person 2's agreement before merging. |
| Session lock across two *real* servers not yet observed (see "Real DataStore save test" below: the second server was simulated in one process) | Edge cases in production | Before launch, join one account on two live test servers and confirm the second is kicked. |

## Real DataStore save test (2026-12-18)

Run in the published place (Studio API access on) against a separate store, `IRONCLASH_SaveTest`, with made-up negative UserIds. Live player data (`PlayerData`, `PlayerData_Studio`) was not touched, and every test key was deleted afterwards.

The load/save/lock/release code was copied unchanged from `PlayerDataService`. To fit the test harness, `Update`/`GetArea` and `Schema` were trimmed copies with the same rules.

| Check | Result |
|---|---|
| New player gets default data and a session lock in the real store | Pass |
| Update + save is written to the store, and `Stats.LastSeen` is stamped | Pass |
| Leaving saves and removes the lock | Pass |
| A different server loads the saved data, and `LastJoin - LastSeen` gives the offline gap | Pass |
| A second server is refused while the lock is held (player kicked, store unchanged) | Pass |
| A stale lock (crashed server, older than 5 minutes) is taken over and missing fields are filled | Pass |
| Losing the lock stops saving and kicks the player, and the other server's data is not overwritten | Pass |
| v1 data is migrated, with old components moved to Quarantine | Pass |
| Data from a newer version is refused and left untouched | Pass |
| Burst: 20 players load, update, autosave and leave at the same time | 20/20 correct, 2.3 s, no throttling or retries, UpdateAsync budget still above 2,500 |
