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

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
