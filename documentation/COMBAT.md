# Combat Systems

Owner: Person 2 (`combat-systems`). Built against the **proposed** robot contract in `SHARED_CONTRACTS.md` section 8 (PR tsantonii/IRONCLASH#4). If review changes the contract, these modules change with it.

## What exists

| Module | Location in Studio | What it does |
|---|---|---|
| `CombatConfig` | `ReplicatedStorage.Config.CombatConfig` | Slots, rarities and multipliers, base stats, match rules. All numbers are placeholders for balancing. |
| `CombatTypes` | `ServerScriptService.Combat.CombatTypes` | Luau types from the contract (`RobotStats`, `ComponentDefinition`, `MatchResult`...). |
| `StatCalculator` | `ServerScriptService.Combat.StatCalculator` | Robot stats from the component in each slot, damage reduction, attack rate, power rating. |
| `MatchSimulator` | `ServerScriptService.Combat.MatchSimulator` | Runs a whole automatic match from two stat blocks and a seed. Returns the winner and a time-ordered punch log. |

Both logic modules are **pure**: no player data, DataStores, remotes or real-time waiting. They don't depend on Person 1's services yet, so they can be tested now and wired in later by `RobotService` and the match service.

## Rules in short

- **Stats:** `stat = base + sum(component stat x rarity multiplier)`. A robot needs all four slots filled.
- **Attack rate:** `Speed / 10` punches per second, clamped to 0.1 to 4.
- **Damage:** `Power x (1 - Defense / (Defense + 50)) x random(0.9 to 1.1)`, at least 1.
- **Match:** KO when health hits 0. After 60 simulated seconds, the higher fraction of health left wins by decision; equal is a draw.
- **Deterministic:** same stats and seed give the same match, so matches can be replayed for spectating and checked for disputes.
- **Power rating:** `sqrt(effective health x damage per second) x 10`, for leaderboards and matchmaking.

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

Unit tests are in `tests/Combat/` (26 cases). They use the built-in harness format from the `rbx-unit-test` Roblox skill: each file returns `function(t)` using `t.test` and `t.expect`.

`tests/` is not in `default.project.json`, so Rojo doesn't sync it. To run the tests, either:
- copy the case modules into `ServerStorage.UnitTest.Cases` in your dev place and run them with the harness, or
- ask Person 1 to map `tests/` to `ServerStorage.UnitTest.Cases` in `default.project.json` (proposed; not done, since that file is Person 1's).

Last run: 2026-12-18, 26 passed, 0 failed (run in Studio, Edit mode).

## Not built yet

- `RobotService` (assembly, equip and unequip, remotes): waits for the contract review and Person 1's `PlayerDataService` and `InventoryService`.
- Match service, PvE opponents, matchmaking, fighting styles, abilities, animations, effects, spectating, combat UI.
