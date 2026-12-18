# Combat integration review (Person 1 → Person 2)

Branch reviewed: `origin/combat-systems` at `ff35151` (already includes main and PR #7). Review only: nothing on the combat branch was changed.

## Verdict

Combat is built the way SHARED_CONTRACTS 12.1 suggested, and it fits Core. **Two bugs need fixing before merging into main** (one is Core's to fix, one combat's). Everything else is ready.

All **326/326** unit tests pass on main + combat (run in Studio, 2026-12-18).

## What matches Core

- **Slots and stats.** Combat's 5 categories and stat ids match `Config.Components` exactly, and `CombatBootstrap` asserts this at startup. The strongest possible part (Secret Apex, mutated) is about 800, well under combat's `MaxStatValue` of 5000.
- **Robots on loadouts.**
  - Parts are read with `LoadoutService.GetActiveLoadout`, and equipping is left to `Core_Equip*`.
  - Stats are computed for each battle and never stored.
  - Only `RobotService` writes the `Robots` area.
- **Remotes.**
  - Every `Combat_*` remote is declared in Core's format and bound through `RemoteGuard`, with rate limits and type checks.
  - Every arg type used (`integer`, `enum`, `Optional`, `MaxLength`) is supported by `Shared.Validate`.
  - The 6-line merge in `Remotes/Definitions.luau` (with a duplicate-name assert) is approved.
- **Security.**
  - Clients send intent only, and the server checks the loadout index.
  - PvE level is limited to `Cleared + 1`, and you can't challenge yourself.
  - Busy checks run on every action, and private battles are hidden from spectators.
  - Robot names are filtered with TextService and rate limited.
- **Rewards.** Combat grants nothing and reports `DeclaredRewards` to Person 4 through `SetOnFinished`. Good.

## Must fix

### 1. Robot names are never re-filtered on join (combat)

`RobotService:RefilterNames` calls the text filter **inside** `PlayerDataService.Update`. `TextService:FilterStringAsync` is a web call that waits, and Core refuses update functions that wait ("must not yield"). The error is caught by `_update`, which only warns, so the saved names stay unfiltered.

Reproduced on Core's real `PlayerDataService`: the name "BadWord" stayed "BadWord" after `RefilterNames`. The unit tests miss it because their fake filter doesn't wait.

**Fix:**
1. Read the area first.
2. Filter each name outside `Update`.
3. Apply the results in one non-waiting `Update`.

### 2. Leaving a ranked match can skip the loss (Core + combat)

When a player leaves mid-PvP, combat's `PlayerRemoving` handler calls `_finish`, which records the leaver's loss. Core's `PlayerDataService` also handles `PlayerRemoving` and releases the data. Roblox doesn't guarantee which handler runs first. If Core's runs first, the loss update is refused and silently dropped, so **leaving dodges ranked losses**.

Reproduced on Core's real `PlayerDataService`: after release, `RecordPvp` raised nothing and saved nothing.

**Fix (Person 1):** Core will add a hook that runs before a player's final save, e.g. `PlayerDataService.OnReleasing(fn(player))`. Combat then records forfeits there instead of in its own `PlayerRemoving`. Combat's change is one line in `CombatBootstrap`.

## Nice to have

- Bump SHARED_CONTRACTS to v0.6 when section 14 merges (Person 1 does this).
- `Combat_Challenge` takes a UserId up to 2^53, which is fine because `GetPlayerByUserId` returns nil for unknown ids.
