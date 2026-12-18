# IRONCLASH Shared Contracts

**Status: DRAFT v0.1, proposed by Person 1. Nothing here is implemented yet.**
Every section marked *Proposed* needs a thumbs-up from the developers it affects before code is written against it.

This file is the single source of truth for anything one developer's code relies on from another's. If it's not here, don't depend on it. Propose it here instead.

## 0. How to change this file

1. Edit it on your own branch and describe the change in your Pull Request.
2. Tag every developer whose area the change touches.
3. Person 1 merges contract changes. Bump the version number at the top and add a line to the change log at the bottom.

---

## 1. Where things live *(Proposed)*

| Thing | Location | Owner |
|---|---|---|
| Shared modules (types, utilities) | `ReplicatedStorage.Shared` | Person 1 |
| Tunable data (component definitions, prices, odds, cooldowns) | `ReplicatedStorage.Config` | Each area owns its own config module |
| Remote definitions | `ReplicatedStorage.Remotes` | Person 1 |
| Core services (data, inventory, clicking, RNG) | `ServerScriptService.Core` | Person 1 |
| Combat services | `ServerScriptService.Combat` | Person 2 |
| Economy/progression services | `ServerScriptService.Progression` | Person 4 |

## 2. Player data *(Proposed)*

### Storage rules
- One DataStore entry per player, key `User_<UserId>` (e.g. `User_12345`). Never names or random IDs.
  This key format lets Roblox delete a player's data automatically for right-to-be-forgotten requests.
- Pass `{player.UserId}` as the user-ID list on every write.
- Only `PlayerDataService` (Person 1) reads or writes the DataStore. Everyone else goes through its interface.
- Data is versioned (`Version` field) and migrated on load when the schema changes.
- Session locking prevents two servers from writing the same player at once (protects against duplication).

### Schema v1 (top level)

```lua
type PlayerData = {
	Version: number,               -- schema version, starts at 1
	Currencies: {                  -- values written only through CurrencyService (Person 4)
		Scrap: number,
		Credits: number,
		Cores: number,
	},
	Inventory: {
		Components: { [string]: ComponentInstance },  -- keyed by ComponentInstance.Uid
	},
	Robots: { [string]: any },     -- TBD by Person 2 (robot assembly)
	Progression: { [string]: any },-- TBD by Person 4 (machines, upgrades, collection)
	Stats: {
		TotalClicks: number,
		FirstJoin: number,         -- os.time()
		LastJoin: number,
	},
}
```

Each area owns its own sub-table and proposes its fields here before using them.

### Component instance *(Proposed)*

```lua
type ComponentInstance = {
	Uid: string,           -- unique, generated on the server only (HttpService:GenerateGUID(false))
	DefinitionId: string,  -- key into ReplicatedStorage.Config component definitions
	AcquiredAt: number,    -- os.time()
	Source: string,        -- how it was obtained, e.g. "Click", "Machine", "Trade", "Event"
}
```

Component **definitions** (name, slot, rarity, stats, model reference) live in `ReplicatedStorage.Config`.
Slots, rarities and stat names are TBD with Person 2 (stats) and Person 3 (visuals).

## 3. Core service interfaces *(Proposed, server-only)*

These are the functions other areas may call. Signatures may change until v1.0.

```lua
-- PlayerDataService (Person 1)
PlayerDataService.WaitForData(player: Player): PlayerData?        -- nil if the player left
PlayerDataService.Update(player: Player, area: string, fn: (any) -> any)
-- 'area' is the sub-table name ("Robots", "Progression", ...). Only the owning area updates it.

-- InventoryService (Person 1)
InventoryService.GrantComponent(player: Player, definitionId: string, source: string): ComponentInstance?
InventoryService.RemoveComponent(player: Player, uid: string, reason: string): boolean
InventoryService.GetComponents(player: Player): { [string]: ComponentInstance }

-- RngService (Person 1)
RngService.Roll(player: Player, tableId: string): string           -- returns a result id; applies the player's luck
RngService.GetOdds(player: Player, tableId: string): { [string]: number }  -- exact % per outcome, summing to 100
```

Currency mutation goes through **CurrencyService (Person 4)**, which stores values via `PlayerDataService`.

## 4. Remotes *(Proposed)*

- All RemoteEvents/RemoteFunctions are declared in one module in `ReplicatedStorage.Remotes`. The server creates them at startup; nobody creates remotes anywhere else.
- Naming: `Area_Action`, e.g. `Core_Click`, `Combat_RequestMatch`, `Economy_BuyUpgrade`.
- Every server handler must:
  1. Check argument types and ranges (reject anything unexpected).
  2. Check the player owns what they reference (component Uid, robot, machine).
  3. Apply a per-player rate limit.
  4. Never accept amounts, prices, rewards or results from the client. The client sends intent ("I clicked", "buy upgrade X"); the server works out the result.
- Prefer RemoteEvents. Use RemoteFunctions only for client→server requests that need a reply, never server→client.

## 5. Clicking *(Proposed)*

- `Core_Click` is fired by the client; the server applies a minimum interval per player (value in Config) and ignores clicks faster than that.
- Rewards from a click are decided on the server by Person 4's economy rules.

## 6. RNG, luck and paid random items *(Proposed)*

- All random outcomes that affect inventory or currency come from `RngService` on the server.
- Every loot table is defined in Config with explicit weights, so exact % odds can always be shown to players, including after luck boosts.
- **Paid random items rule:** anything random bought with Robux, or with a currency that can be bought with Robux (including luck boosts), must:
  - check `PolicyService:GetPolicyInfoForPlayerAsync(player).ArePaidRandomItemsRestricted` on the server and offer restricted players a non-random alternative,
  - show every outcome's % odds before purchase.
- Trading items that came from paid random sources is allowed only where `IsPaidItemTradingAllowed` is true.

## 7. Starting gameplay for a player *(Proposed)*

Start a player's gameplay (tutorials, timers, rewards) only after `player.Presence == Enum.PlayerPresence.Connected`, not on `PlayerAdded`. Mobile players may be watching a pre-roll ad until then.

## 9. World events, weather and seasons *(Proposed by Person 3, needs review)*

**Reviewers:** Person 1 (RNG/luck), Person 2 (combat modifiers), Person 4 (scrap, event rewards, event shops).
Section 8 is used by Person 2's robot proposal on `combat-systems`, so this is section 9.

### 9.1 Who decides what

| Decision | Owner |
|---|---|
| Which weather, global events and seasons are active, and when they start and end | **Person 3**: `WorldEventService` (server) |
| What each event *declares* (e.g. "Luck x2", "Golden variants x3") | Person 3 config, `ReplicatedStorage.Config.World`, reviewed by the backend owner each modifier affects |
| Actual odds, luck, scrap amounts and combat numbers | Person 1 (`RngService`), Person 4 (`CurrencyService`), Person 2 (combat): they **read** the modifiers below and apply them |
| Event currencies, shops, quests and rewards | Person 4 |
| Lighting, particles, audio, banners, countdowns, decorations, reveal effects | Person 3 (client) |

`WorldEventService` never changes inventory, currency or odds by itself.

### 9.2 Server interface *(server-only)*

```lua
local WorldEventService = require(game.ServerScriptService.Services.WorldEventService)

WorldEventService.GetActiveModifiers(): Modifiers
-- The final, already-stacked modifiers from the current weather + global events + season.
-- Backends call this when they roll or pay out. Cheap; safe to call per roll.

WorldEventService.GetState(): WorldState      -- read-only snapshot (see 9.4)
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

### 9.3 Stacking rules

- Each modifier key has a rule in `Config.World.Stacking`: `Multiply` (multiply all sources) or `Highest` (use the biggest one), plus a `Max` cap.
- Defaults: Luck multiplies, capped at x4. Scrap multiplies, capped at x3. Rarity, variant and theme weights use the highest source, capped at x5.
- The UI shows players the **final effective** value (e.g. "Luck x3 (Lucky Hour x2 · Season x1.5)").

### 9.4 Client-visible state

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

### 9.5 Requests to other owners

- **Person 1:** `RngService.Roll` should multiply luck by `GetActiveModifiers().Luck`, and loot weights by `RarityWeight`/`VariantWeight`, **before** computing the % odds shown to players, so the displayed odds stay exact.
- **Person 1:** mutations/variants (Golden, Frozen, Void, ...) aren't in `ComponentInstance` yet. Proposal: an optional field `Variant: string?`. Person 3 owns how each variant looks.
- **Person 4:** `CurrencyService` applies `ScrapMultiplier` to scrap gains; seasonal currencies, shops and rewards reference a season by its `Id` in `Config.World.Seasons`.
- **Person 2:** decide whether `CombatThemeBoost` and `CritChanceBonus` affect combat numbers or only effects.

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
