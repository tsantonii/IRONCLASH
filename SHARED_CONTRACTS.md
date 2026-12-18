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
	Robots: RobotsData,            -- Person 2, see section 8 (proposal)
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

## 8. Combat (Person 2) *(Proposed, built on Core contract v0.3 in PR #5)*

**Reviewers:** Person 1 (Core), Person 3 (arena, UI, sounds), Person 4 (rewards, ranked seasons).
This replaces the earlier four-slot robot proposal. Combat now uses Core's five component categories, rarities and rolled stats as they are. It follows v0.3 section 12.1: a robot is a loadout plus combat data. Full details are in `documentation/COMBAT.md`.

### 8.1 What combat uses from Core
- `LoadoutService.GetLoadouts` / `GetActiveLoadout` / `IsComplete`: the active loadout's five `ComponentInstance`s are the robot. Equipping stays in Core (`Core_EquipComponent`).
- `PlayerDataService.WaitForData` / `Update(player, "Robots", fn)` / `OnLoaded`: combat owns the `Robots` area.
- `RemoteGuard.Bind` / `Fire`: every combat remote is bound through it.
- `Config.Components` / `Config.Rarities`: read directly. Combat keeps a temporary copy (`CoreConfigFixture`) only until core-systems is merged.

### 8.2 The `Robots` data area (owned by Combat)
```
Robots = {
  Version = 1,
  Robots = { ["<loadout index>"] = { Name: string, Style: string, Abilities: { string } } },
  Pve = { Cleared: number },                       -- highest PvE level beaten (1-30)
  Pvp = { Rating, Peak, Games, Wins, Losses, Draws },
}
```
Saved data is repaired on read, never trusted.

### 8.3 Remotes to add to `Remotes.Definitions`
The exact definitions are in `ServerScriptService.Combat.CombatRemotes.Definitions`. Copy them into `Remotes.Definitions`; combat stays idle until they're declared.
- Client functions: `Combat_GetProfile`, `Combat_RenameRobot`, `Combat_SetStyle`, `Combat_SetAbilities`, `Combat_StartPve`, `Combat_JoinQueue`, `Combat_LeaveQueue`, `Combat_Challenge`, `Combat_RespondChallenge`, `Combat_ListBattles`, `Combat_Spectate`, `Combat_StopSpectating`.
- Server events: `Combat_BattleStarted`, `Combat_BattleFinished`, `Combat_ChallengeReceived`, `Combat_ChallengeAnswered`, `Combat_ProfileChanged`.

### 8.4 Hooks for other systems
- Rewards (Person 4): `CombatServices.Battles:SetOnFinished(fn(player, outcome))`. The outcome includes `Won`, `Draw`, `Mode`, `Level`, `Boss`, `FirstClear`, `DeclaredRewards` (PvE) and `Ranked`, `Division`, `Forfeit` (PvP). Combat grants nothing itself.
- Ability unlocks (Person 4): `CombatServices.Robots:SetAbilityUnlockCheck(fn(player, abilityId) -> boolean)`. All abilities are unlocked until this is set.
- Arena (Person 3): parts with attribute `ArenaMarker` = `RedCorner`, `BlueCorner`, `RedEntrance`, `BlueEntrance`. World events: `WorldEventService.GetActiveModifiers()` (`CombatThemeBoost`, `CritChanceBonus`).
- Presentation (Person 3): `Shared.Combat.CombatPresenter.Crowd` and `.Moment` BindableEvents, and sound ids in `CombatConfig.Presentation.Sounds` and `CombatConfig.AbilitySounds`.

### 8.5 Open questions
- Person 1: should `Core_EquipComponent` refuse to change a loadout while its robot is in a battle? Combat snapshots stats when the battle starts, so it is safe either way.
- Person 4: are the reward amounts in `Config.CombatOpponents` (Scrap, Credits) right? Combat only declares them.
- Person 3: arena marker names and the sound list.

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
| 0.1-combat | 2026-12-17 | Person 2: section 8 rewritten to build combat on Core v0.3 (five categories, loadouts, `Robots` area); the four-slot proposal is withdrawn. |
