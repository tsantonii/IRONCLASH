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

## 8. Robots, slots, rarities and combat stats *(Proposed by Person 2, needs review)*

**Reviewers:** Person 1 (data, inventory), Person 3 (models, inspection UI), Person 4 (rarity in economy, trading, tournaments).
Nothing here is implemented yet. All numbers below are placeholders that will live in `ReplicatedStorage.Config`, not in code.

### 8.1 Design rules

1. **A robot is a set of references, not a copy.** Components stay in `Inventory.Components` (Person 1). A robot only stores component `Uid`s. There is one source of truth for ownership, so equipping can't duplicate anything.
2. **An equipped component can't leave the inventory.** Trading, selling, scrapping or `InventoryService.RemoveComponent` must refuse a component that is equipped. See 8.6.
3. **Stats are always calculated on the server** from component definitions in Config. They are never stored in player data and never accepted from the client.
4. **A robot can fight only when every slot is filled.**

### 8.2 Slots

| Slot | Role in a boxing match |
|---|---|
| `Head` | Defense (resisting hits) |
| `Torso` | Health |
| `Arms` | Power (damage per punch) |
| `Legs` | Speed (how often it attacks) |

Any component can carry any stat, but each slot's components lean toward the stat above. Exactly one component per slot.

### 8.3 Rarities

`Common`, `Uncommon`, `Rare`, `Epic`, `Legendary`, `Mythic`, from lowest to highest.
Each rarity has a stat multiplier in Config (placeholder: 1.0, 1.15, 1.35, 1.6, 2.0, 2.5). Person 4 owns drop odds and prices per rarity. Person 3 owns rarity colours and effects.

### 8.4 Stats

| Stat | Meaning | Placeholder robot base |
|---|---|---|
| `Health` | Hit points at the start of a match | 100 |
| `Power` | Damage per landed punch, before Defense | 10 |
| `Defense` | Reduces incoming damage, with diminishing returns (formula in Combat Config) | 0 |
| `Speed` | Attacks per 10 seconds | 5 |

Only these four for the first version. New stats (crit chance, stamina...) need a contract change.

### 8.5 Data shapes

Component definition (one entry per `DefinitionId` in `ReplicatedStorage.Config`, shared with Person 1's inventory and Person 3's models):

```lua
type SlotName = "Head" | "Torso" | "Arms" | "Legs"
type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"
type StatName = "Health" | "Power" | "Defense" | "Speed"

type ComponentDefinition = {
	Id: string,                          -- same as ComponentInstance.DefinitionId
	DisplayName: string,
	Slot: SlotName,
	Rarity: Rarity,
	Stats: { [StatName]: number },       -- base values, before the rarity multiplier
	ModelRef: string?,                   -- Person 3: name of the model in ReplicatedStorage (TBD)
}
```

The `Robots` sub-table of player data (written only by Combat through `PlayerDataService.Update(player, "Robots", fn)`):

```lua
type Robot = {
	Id: string,                          -- generated on the server (HttpService:GenerateGUID(false))
	Name: string,                        -- player-chosen, filtered with TextService before saving
	Parts: { [SlotName]: string? },      -- component Uids; nil = empty slot
	FightingStyle: string,               -- "Balanced" (default), "Brawler", "Speedster" or "Tank"; see CombatConfig.FightingStyles
	CreatedAt: number,                   -- os.time()
}

type RobotsData = {
	List: { [string]: Robot },           -- keyed by Robot.Id
	ActiveRobotId: string?,              -- the robot used for matches
	MaxRobots: number,                   -- starts at 3 (Config); Person 4 may raise it via upgrades
}
```

Calculated (never saved):

```lua
type RobotStats = { Health: number, Power: number, Defense: number, Speed: number }
-- stat = robot base + sum over parts of (definition.Stats[stat] * rarity multiplier)
```

### 8.6 RobotService interface *(server-only, Person 2)*

One `RobotService` object is created at server start with `RobotService.new({ PlayerData, Inventory, GetDefinition })`, passing Person 1's services and a component definition lookup. Other systems use it like this:

```lua
robotService:GetRobots(player: Player): RobotsData?
robotService:GetStats(player: Player, robotId: string): (RobotStats?, string?)   -- nil + reason if robot missing or incomplete
robotService:GetPowerRating(player: Player, robotId: string): number?          -- one number for leaderboards/matchmaking
robotService:IsComponentEquipped(player: Player, uid: string): boolean
robotService:RefilterNames(player: Player)                                     -- call on join: refilters saved robot names
```

It only uses these from Person 1: `PlayerDataService.WaitForData(player)`, `PlayerDataService.Update(player, "Robots", fn)` and `InventoryService.GetComponents(player)`. A component no longer in the inventory counts as an empty slot, so a robot can't fight with traded-away parts.

Robot names follow Roblox's text rules: filtered with `TextService` before saving, one name submission (create or rename) per player per 60 seconds, and refiltered on join. A name that fails refiltering becomes "Robot".

**Needs agreement with Person 1 and Person 4:** `InventoryService.RemoveComponent` and trading must call `RobotService.IsComponentEquipped` and refuse if it returns true. The other option is an `EquippedIn: string?` field on `ComponentInstance`, which would change Person 1's type. Person 2 prefers the function because it keeps ownership data in one place.

### 8.7 Remotes *(Proposed)*

Client → server. The client sends intent only. Every handler checks types, that the robot and component belong to the caller, that the component's `Slot` matches, and a per-player rate limit.

| Remote | Arguments | Server does |
|---|---|---|
| `Combat_CreateRobot` | `name: string` | Creates an empty robot if under `MaxRobots` |
| `Combat_RenameRobot` | `robotId: string, name: string` | Filters and saves the name |
| `Combat_DeleteRobot` | `robotId: string` | Deletes the robot; its components stay in the inventory |
| `Combat_EquipPart` | `robotId: string, componentUid: string` | Puts the component in its slot; any component already there goes back to the inventory (stays owned, just unequipped) |
| `Combat_UnequipPart` | `robotId: string, slot: string` | Empties the slot |
| `Combat_SetActiveRobot` | `robotId: string` | Sets `ActiveRobotId` |
| `Combat_SetFightingStyle` | `robotId: string, styleId: string` | Sets the robot's fighting style |
| `Combat_StartPveMatch` | `level: number` | Fights the active robot against that PvE level (see 8.8) |

Server → client:
- `Combat_RobotsUpdated(robots: RobotsData, stats: { [robotId]: RobotStats })`. Sent on join and after every change, so the UI (Person 3) never has to calculate stats itself.
- `Combat_MatchStarted(info: MatchInfo)`. Sent to each player in a fight (see 8.8).

A failed request gets a short error code back (for example `NameCooldown`, `NotOwned`, `Busy`) that the UI can turn into a message. The full list is in `documentation/COMBAT.md`.

### 8.8 Matches *(Proposed)*

The server simulates the whole fight at once from a seed it picks. Clients only receive the result and play it back over time with `ReplicatedStorage.Shared.Combat.MatchPlayback` (Hit, Miss, KO and End steps, health, speed and skip). `ReplicatedStorage.Shared.Combat` is Combat's folder for code both sides use.

```lua
type MatchEvent = {
	Time: number,                        -- match seconds
	Attacker: "A" | "B",
	Missed: boolean,                     -- a miss deals 0 damage
	Damage: number,
	TargetHealth: number,                -- after this punch, never below 0
}

type MatchResult = {
	Winner: "A" | "B" | "Draw",
	EndReason: "KO" | "Decision" | "Draw",
	Duration: number,
	Events: { MatchEvent },
	StartHealth: { A: number, B: number },
	FinalHealth: { A: number, B: number },
}

type MatchInfo = {                       -- what each player receives
	MatchId: string,
	Mode: "Pve" | "Pvp",
	YourSide: "A" | "B",
	Opponent: { DisplayName: string, PowerRating: number, Level: number?, UserId: number? },
	Result: MatchResult,
}

type MatchOutcome = {                    -- what Person 4 receives for rewards, once per player per fight
	MatchId: string,
	Mode: "Pve" | "Pvp",
	Won: boolean,
	Draw: boolean,
	EndReason: string,
	PveLevel: number?,
	OpponentUserId: number?,
}
```

`MatchService` (server-only, Person 2) is created with `MatchService.new({ Robots = robotService, OnMatchFinished = fn })`:

```lua
matchService:StartPveMatch(player, level): (MatchInfo?, string?)
matchService:StartPvpMatch(playerA, playerB): (MatchInfo?, MatchInfo? | string?)
matchService:IsBusy(player): boolean     -- true while the player's last fight is still playing back
```

A player can't start another fight until their last one has played back, plus 3 seconds, so skipping fights doesn't farm rewards faster. `OnMatchFinished(player, outcome)` is where Person 4 gives rewards. An error there is logged and doesn't break the fight.

### 8.9 Open questions for reviewers

- Person 1: does the "equipped check" in 8.6 work for you, or do you prefer the `EquippedIn` field?
- Person 1: where do component definitions live, and who owns that config module? `RobotService` only needs a `GetDefinition(definitionId)` lookup.
- Person 4: which PvE levels can a player fight? `MatchService` allows 1 to 50 and leaves unlocking to progression. Does `MatchOutcome` have what rewards need?
- Everyone: how do two players agree to a PvP fight, with a challenge or a queue? Whatever does it calls `StartPvpMatch`.
- Person 3: is `ModelRef` (a model name in ReplicatedStorage) a good way to link a definition to its model?
- Person 4: can Robux-bought currency buy components of every rarity? (That affects the paid random items rules in section 6.)
- Everyone: are four slots and four stats enough for launch?

---

## Change log

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-17 | First draft by Person 1. |
