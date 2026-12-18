# IRONCLASH Project Rules

Every developer (and every AI assistant working for one) follows these rules.

## Git and branches

1. Each developer works only on their own branch:
   - Person 1: `core-systems`
   - Person 2: `combat-systems`
   - Person 3: `world-and-ui`
   - Person 4: `economy-and-progression`
2. Never develop on `main`, never push to `main`, never force-push.
3. Never switch to, commit to, or merge another developer's branch without their permission.
4. Never delete, reset, or discard anyone's work (including your own uncommitted work) without explicit approval.
5. Before pulling, merging, or switching branches, check GitHub Desktop for uncommitted changes. Commit or stash them first.
6. Pull your branch before starting work each session.
7. Commit small and often, with messages that say what changed, e.g. `Add click cooldown to ClickService`.
8. **Commit** saves a change on your computer only. **Push** uploads it to GitHub. Nothing is shared until you push.
9. Work reaches `main` only through a reviewed Pull Request. Person 1 (integration manager) or the project owner approves merges.
10. After `main` changes, merge `main` into your branch (GitHub Desktop: Branch → Update from main) so you stay compatible.

## Code

- Roblox Luau only. Use `--!strict` at the top of new modules where practical.
- Modular and readable: one responsibility per module, no copy-pasted systems.
- **Server-authoritative**: the server decides rewards, currency, inventory, RNG results, and combat outcomes. The client only asks.
- **Never trust the client**: every RemoteEvent/RemoteFunction handler validates the caller, argument types, ranges, ownership, and rate. See `SHARED_CONTRACTS.md`.
- Protect player data and purchases: no duplication paths, no unauthorized inventory changes, no client-supplied amounts.
- Reuse shared modules and `ReplicatedStorage/Config` values instead of hard-coding numbers.
- Don't invent APIs, modules, or data structures that aren't in `SHARED_CONTRACTS.md`. If you need one, propose it there first.
- **Remotes:** declare every remote in `ReplicatedStorage/Remotes/Definitions.luau` and bind it only with `RemoteGuard.Bind`. Never create RemoteEvents in your own code or connect `OnServerEvent` directly.
- **Money and items:** change currencies only through `CurrencyService` and components only through `InventoryService` / `MachineService`. Never write the `Currencies`, `Inventory` or `Collection` data areas yourself.
- **Randomness that gives rewards** comes only from Core's `RngService` / `MachineService` and `Config/LootPools`. Odds must be shown to players from `Core_GetOdds`.
- **Never rename stable ids** (currencies, rarities, categories, stats, mutations, data areas, remote names): saved data depends on them. Add new ones instead.
- Only read/write your own data area, and never yield inside `PlayerDataService.Update`.
- See `documentation/INTEGRATION_GUIDE.md` for how each area plugs into Core.
- No major architecture change without documenting it and telling the team.

## Ownership

| Folder | Owner |
|---|---|
| `src/ServerScriptService/Core`, `src/ReplicatedStorage/Shared`, `src/ReplicatedStorage/Remotes`, shared parts of `src/ReplicatedStorage/Config` | Person 1 |
| `src/ServerScriptService/Combat`, combat Config | Person 2 |
| `src/StarterGui`, `src/StarterPlayer` UI code, `assets/`, Workspace builds in Studio | Person 3 |
| `src/ServerScriptService/Progression`, economy Config | Person 4 |
| `src/ServerScriptService/Services` | Shared; each service lists its owner at the top of the file |

Editing a folder you don't own: coordinate with its owner first.

## Roblox Studio

- Git and Rojo manage **scripts in `src/`**. Rojo overwrites those scripts in Studio, so edit them in files, not in Studio.
- World geometry, models and hand-built UI live in Studio places, not in Git.
- Each developer tests in **their own development place**. Never connect Rojo to the shared/live place.
- Never run two `rojo serve` sessions against the same Studio place.

## Testing and honesty

- Test before calling something done. If it needs a Studio playtest, say exactly what to test.
- Never claim a feature works unless it has been tested.

## Documentation

- Update `SHARED_CONTRACTS.md` when you add or change an interface other people use, and tell the affected developers.
- Add a line to `CHANGELOG.md` for every merged feature.
