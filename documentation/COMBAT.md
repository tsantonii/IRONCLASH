# Combat Systems

Owner: Person 2 (`combat-systems`). Built against the **proposed** robot contract in `SHARED_CONTRACTS.md` section 8 (PR tsantonii/IRONCLASH#4). If review changes the contract, these modules change with it.

## What exists

| Module | Location in Studio | What it does |
|---|---|---|
| `CombatConfig` | `ReplicatedStorage.Config.CombatConfig` | Slots, rarities and multipliers, base stats, match rules. All numbers are placeholders for balancing. |
| `CombatTypes` | `ServerScriptService.Combat.CombatTypes` | Luau types from the contract (`RobotStats`, `ComponentDefinition`, `MatchResult`...). |
| `StatCalculator` | `ServerScriptService.Combat.StatCalculator` | Robot stats from the component in each slot, damage reduction, attack rate, power rating. |
| `MatchSimulator` | `ServerScriptService.Combat.MatchSimulator` | Runs a whole automatic match from two stat blocks and a seed. Returns the winner and a time-ordered punch log. |
| `PveOpponents` | `ServerScriptService.Combat.PveOpponents` | The computer opponent for each PvE level (1 to 50), and a suggested level for a robot's power rating. |
| `MatchPlayback` | `ReplicatedStorage.Shared.Combat.MatchPlayback` | Plays a finished match back over time as Hit, Miss, KO and End steps, with health, speed control and skip. Shared, so player screens can use it for animations and health bars. |
| `MatchService` | `ServerScriptService.Combat.MatchService` | Starts fights: a player's active robot against a PvE level, or two players against each other. Picks the seed on the server, keeps a player busy until their fight has played back, and reports each outcome for rewards. |
| `RobotService` | `ServerScriptService.Combat.RobotService` | A player's robots: create, rename, delete, equip and unequip parts, active robot, fighting style, stats, power rating, "is this component equipped?". |

### RobotService and Person 1's services

`RobotService` is built against the **proposed** interfaces in `SHARED_CONTRACTS.md` section 3. Person 1's services don't exist yet, so it receives them through `RobotService.new(deps)` instead of requiring them:

```lua
local robotService = RobotService.new({
	PlayerData = PlayerDataService,        -- uses WaitForData(player) and Update(player, "Robots", fn)
	Inventory = InventoryService,          -- uses GetComponents(player)
	GetDefinition = function(definitionId) -- looks up a ComponentDefinition in ReplicatedStorage.Config
		return ComponentDefinitions[definitionId]
	end,
	-- Optional: FilterName (defaults to TextService), Now (os.time), GenerateId (GUID)
})
```

When Person 1's services land, wiring is this one call in a server Script, plus remote handlers for the `Combat_*` remotes in section 8.7. Every `RobotService` function already checks argument types, lengths and ownership, so handlers only need a per-player rate limit.

Robot names follow Roblox's text rules: filtered with `TextService` before saving, one name submission (create or rename) per player per 60 seconds, and `RefilterNames(player)` to call when a player joins.

Every function returns a result or `nil, "ErrorCode"`. Codes: `NoData`, `RobotLimit`, `InvalidName`, `NameCooldown`, `FilterFailed`, `InvalidRobot`, `InvalidComponent`, `NotOwned`, `UnknownComponent`, `EquippedElsewhere`, `InvalidSlot`, `InvalidStyle`, plus `StatCalculator` reasons from `GetStats`.

The logic modules are **pure**: no player data, DataStores, remotes or real-time waiting. They don't depend on Person 1's services yet, so they can be tested now and wired in later by `RobotService` and the match service.

## Rules in short

- **Stats:** `stat = base + sum(component stat x rarity multiplier)`. A robot needs all four slots filled.
- **Attack rate:** `Speed / 10` punches per second, clamped to 0.1 to 4.
- **Misses:** each punch misses with `10% + 1% per point the target's Speed is above the attacker's`, kept between 5% and 30%. A miss deals 0 damage and is logged with `Missed = true` so animations can show a dodge.
- **Damage (hits):** `Power x (1 - Defense / (Defense + 50)) x random(0.9 to 1.1)`, at least 1.
- **Match:** KO when health hits 0. After 60 simulated seconds, the higher fraction of health left wins by decision; equal is a draw.
- **Deterministic:** same stats and seed give the same match, so matches can be replayed for spectating and checked for disputes.
- **Power rating:** `sqrt(effective health x damage per second) x 10`, for leaderboards and matchmaking.
- **Fighting styles:** multiply a robot's final stats. `Balanced` (no change, the default), `Brawler` (Power x1.15, Speed x0.9), `Speedster` (Speed x1.2, Power x0.9), `Tank` (Health x1.1, Defense x1.25, Speed x0.85). Use `StatCalculator.ApplyStyle(stats, styleId)` after `Calculate`.
- **PvE opponents:** level 1 is 80 Health, 8 Power, 0 Defense, 4 Speed. Each level multiplies Health by 1.12 and Power by 1.1, and adds 3 Defense and 0.6 Speed. Styles cycle Balanced, Brawler, Speedster, Tank. Names cycle through 10 names, then repeat as "Mk 2", "Mk 3". Rewards per level are Person 4's.

## Balance notes (for review, not decided)

Measured in Studio on 2026-12-18 with a starter robot (four Common parts, rating 308), 100 matches per level:

| PvE level (rating) | Before misses | With misses |
|---|---|---|
| 4 (281) | 100% wins | 98% wins |
| 5 (342) | 0% wins | 7% wins |
| 6 (414) | 0% wins | 0% wins |

- Misses add some upsets near even fights, but a rating gap of about 10% still decides most matches. To make close fights more of a coin flip, raise `MissChance` or `DamageVariance` in `CombatConfig.Match`.
- `SuggestLevel` suggests level 4 for this robot, which matches the results.
- PvE ratings: level 1 is 160, level 10 is 793, level 30 is 12,838, level 50 is 154,937. Growth is exponential, so the late levels depend on how strong Person 4's economy makes components.

## Example

```lua
local StatCalculator = require(ServerScriptService.Combat.StatCalculator)
local MatchSimulator = require(ServerScriptService.Combat.MatchSimulator)

local stats, reason = StatCalculator.Calculate({ Head = headDef, Torso = torsoDef, Arms = armsDef, Legs = legsDef })
if not stats then
	warn("Robot can't fight:", reason) -- e.g. "MissingSlot:Legs"
end

local seed = Random.new():NextInteger(1, 2^31 - 1) -- always picked on the server
local result = MatchSimulator.Simulate(statsA, statsB, seed)
-- result.Winner = "A" | "B" | "Draw", result.EndReason, result.Duration, result.Events, result.FinalHealth
```

## Tests

Unit tests are in `tests/Combat/` (93 cases). `RobotService_Test` uses fake PlayerData and Inventory services shaped like the contract. They use the built-in harness format from the `rbx-unit-test` Roblox skill: each file returns `function(t)` using `t.test` and `t.expect`.

`tests/` is not in `default.project.json`, so Rojo doesn't sync it. To run the tests, either:
- copy the case modules into `ServerStorage.UnitTest.Cases` in your dev place and run them with the harness, or
- ask Person 1 to map `tests/` to `ServerStorage.UnitTest.Cases` in `default.project.json` (proposed; not done, since that file is Person 1's).

Run them in a **Play** session (server side). In Edit mode, Studio keeps serving the first version of a module it loaded, so after Rojo syncs a change, Edit-mode requires can return stale code.

Last run: 2026-12-18, 93 passed, 0 failed, all six files in one Studio Play session (server), with the code synced by Rojo. MatchPlayback was also loaded and played on the client side of a playtest. The real `TextService` filter was checked too: "Iron Crusher" came back unchanged.

## Not built yet

- Wiring `RobotService` to Person 1's real `PlayerDataService` and `InventoryService`, and the `Combat_*` remote handlers (Person 1 owns the remotes module).
- Wiring `MatchService`: a server Script that creates it with the real `RobotService`, plus handlers for the start-fight remotes. `OnMatchFinished` is where Person 4's rewards plug in.
- Which PvE levels a player has unlocked (a progression rule), and how players agree to a PvP fight (challenge or queue).
- Abilities, animations, effects, spectating and the combat UI. `MatchPlayback` is ready for the animation and UI side.

## Contract additions

These were added to `SHARED_CONTRACTS.md` section 8 in PR #4 (commit c19760b) and await review:

- The fighting style ids (`Balanced`, `Brawler`, `Speedster`, `Tank`) for `Robot.FightingStyle`.
- A `Combat_SetFightingStyle(robotId, styleId)` remote, which section 8.7 doesn't list yet.
- `RobotService.RefilterNames(player)`, to be called on join.
- `Combat_StartPveMatch(level)` and a PvP start remote, returning `MatchInfo`; and the `MatchOutcome` that `OnMatchFinished` gives Person 4.
- `MatchResult.StartHealth` (added so health bars know each robot's full health), and `ReplicatedStorage.Shared.Combat` as Combat's shared folder.
