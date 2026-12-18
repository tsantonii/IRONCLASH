# World, UI and events: how it fits together

Owner: Person 3 (World, UI and Events), branch `world-and-ui`.
Contract: `SHARED_CONTRACTS.md` §13 (proposed), built on Person 1's §8 `EventModifierService`.

This explains what Person 3's code does, what it needs from the other owners, and how to connect your backend to it.

## What lives where

| Piece | Path | Runs on |
|---|---|---|
| Weather, global events, seasons: config | `src/ReplicatedStorage/Config/World/` | both |
| Theme: colours, fonts, rarities, variants, reveal tiers | `Config/World/Theme.luau` | both |
| WorldEventService (scheduler and modifiers) | `src/ServerScriptService/Services/WorldEventService/` | server |
| Season decorations | `WorldEventService/DecorationService.luau` | server |
| Start-up | `Services/WorldBootstrap.server.luau` | server |
| UI | `src/StarterPlayer/StarterPlayerScripts/UI/` | client |
| Weather visuals and ambience | `StarterPlayerScripts/World/WeatherPresenter.luau` | client |
| Hub and Arena builder | `tools/WorldBuilder.luau` | Studio, Edit mode |
| Scheduler tests | `tests/Cases/WorldScheduler_Test.luau` | Studio |

## WorldEventService (server)

```lua
local WorldEventService = require(ServerScriptService.Services.WorldEventService)

WorldEventService.GetState()            -- weather, events, season, history
WorldEventService.IsSeasonActive("Winter")
WorldEventService.GetAppliedModifiers() -- what it pushed to Core, by id (debugging)
WorldEventService.Changed:Connect(function(state) end)
```

**Boosts go through Person 1's Core.** Each weather, event and season lists its boosts in Core's format:

```lua
Modifiers = { { Kind = "Luck", Mode = "Multiply", Value = 2 } }
```

- `Kind` is one of `Luck`, `ClickScrap`, `MutationChance`, `AutoScavenge`.
- `Value` must fit `Config.Inventory.ModifierLimits`.

While a source is active, `WorldEventService` pushes each modifier into `EventModifierService`, and it clears them when the source ends. Ids are `Weather:<n>`, `Event:<Id>:<n>` and `Season:<Id>:<n>`. Core validates, stacks and applies them, so luck, scrap and mutation odds already include world boosts. **Other areas don't read WorldEventService for boosts.**

| Source | Boost |
|---|---|
| Electrical Storm | Mutation chance x1.5 |
| Blizzard | Luck +0.25 |
| Radiation Leak | Mutation chance x2 |
| Golden Atmosphere | Click scrap x1.5 |
| Void Distortion | Luck +0.5 |
| Lucky Hour | Luck x2 |
| Golden Rush | Auto-scavenge scrap x2 |
| Scrap Frenzy | Click scrap x2, auto-scavenge scrap x2 |
| Legendary Hour | Luck +1 |
| Overdrive Storm | Click scrap x1.5, mutation chance x1.5 |
| Nuclear Surge | Mutation chance x3 |
| Celestial Alignment (rare) | Luck x3 |
| Winter season | Luck +0.1 |
| April / Halloween seasons | Mutation chance x1.5 / x1.25 |

At most two global events run at once. Core caps total luck at `Config.Luck.MaxLuck`.

*Critical Chaos* is switched off: Core has no crit-chance event modifier yet, and the game shouldn't advertise a boost that does nothing.

Players see only modifiers Core accepted: the HUD luck chip, and the Events screen's "World boosts" list with each source. A unit test checks that every shipped value fits Core's limits.

**Person 3 never grants rewards.** The service only tells Core which modifiers are active.

### Live ops and testing

Server code can call `WorldEventService.StartEvent(id)` and `WorldEventService.SetWeather(id, seconds)`.

From the Studio command bar, set to **Server** during a playtest:

```lua
game.ServerStorage.WorldEventAdmin:Invoke("StartEvent", "LuckyHour")
game.ServerStorage.WorldEventAdmin:Invoke("SetWeather", "Blizzard", 300)
game.ServerStorage.WorldEventAdmin:Invoke("GetModifiers")
```

`WorldEventAdmin` sits in ServerStorage, so clients can neither see nor call it.

### How clients find out

The server writes attributes on `ReplicatedStorage.WorldState`:
- `WeatherId`, `WeatherStartedAt`, `WeatherEndsAt`
- `EventsJson`, `SeasonId`, `SeasonEndsAt`
- `ModifiersJson` (per Core kind: total Add, total Multiply, and each source)
- `HistoryJson`

Times use `workspace:GetServerTimeNow()`. This data is for display only and grants nothing.

## Client UI and Core data

Every screen reads and writes game data **only** through `UI/Lib/GameData.luau`, which wraps Person 1's `CoreClient` (contract §9). There is no mock any more: Studio runs the real Core with memory-only data. `UIMain` calls `GameData.Start()` once, after its listeners are connected.

The UI never decides an outcome. It sends a request and draws what the server sends back.

| GameData function | Comes from (owner) |
|---|---|
| `GetSlots()` | `Config.Components.Categories`: Skeleton, Systems, Neuroptics, Wiring, Shell (Person 1) |
| `GetDefinitions()`, `GetDefinition(id)` | `Config.Components.Definitions` (Person 1) |
| `GetInventory()` | `profile.Components`. Each copy has its own rarity, rolled stats, mutation and variant |
| `GetDiscovered()` | `profile.Collection.Discovered` |
| `GetRobots()` | `profile.Loadouts`: a robot is a saved loadout, shown as "Robot 1", "Robot 2"... Names and fighting styles are Person 2's (contract §12.1) |
| `GetCurrencies()`, `GetCapacity()`, `GetMaxRobots()` | profile view |
| `GetMachines()` | enabled `Config.LootPools` (prices: Person 4) |
| `GetOdds(machineId)` | `CoreClient.GetOdds`: the server's exact odds for the next open, luck included |
| `RequestClick()` | `CoreClient.Click`. The popup shows `ClickConfirmed`'s real payout |
| `RequestEquip`, `RequestUnequip`, `RequestSetActiveRobot`, `RequestNewRobot` | `CoreClient` loadout calls |
| `RequestOpenMachine(machineId)` | `CoreClient.OpenMachine`. Returns the component the server granted |
| `Changed` | `"Currencies"`, `"Inventory"`, `"Robots"`, `"Collection"`, `"Ready"` |

Notes:
- **Robot fight stats are not shown.** Combat (Person 2) computes them. The Robots screen lists the equipped parts' own server-rolled stats.
- **Looks:** an item shows its mutation (Overclocked, Galvanized, Corrupted, Prismatic, Glitched) if it has one, otherwise a non-standard finish (Weathered, Chrome). Styles are in `Theme.Variants`.
- **Opening is blocked until the odds have loaded,** so a player always sees the odds before buying.
- Core error codes are turned into player text in `GameData.ErrorText`.

### Fight screen

`UI/Screens/Fight.luau` (nav button **Fight**, key **G**, the Fights station and the arena's Fight Terminal) is the menu for Person 2's combat. It only calls `Shared.Combat.CombatNet` (contract §12) and draws what the server sends back; the server decides every fight, unlock and rating.

| Tab | What it does | CombatNet calls |
|---|---|---|
| Campaign | The 30 opponents from `Config.CombatOpponents`, grouped by tier. Cleared levels show Rematch, the next one is highlighted, later ones are locked | `StartPve(level)` |
| PvP | Division and rating, casual and ranked queues with a search timer, and challenges to other players in the server (single or best of three) | `JoinQueue`, `LeaveQueue`, `Challenge` |
| Watch | Public fights on the server | `ListBattles`, `Spectate`, `StopSpectating` |
| Setup | Robot name, fighting style and up to two abilities for the active robot | `RenameRobot`, `SetStyle`, `SetAbilities` |

- The top card shows the active robot's power, or a warning if it is missing parts, with a button to the Robots screen.
- Combat error codes are turned into player text in the screen's `errorText`.
- If the combat modules aren't in the place, the screen says fights aren't available instead of erroring.
- Reward amounts are not shown: Person 4 pays them.
- The HUD (currencies, event bar, nav, FORGE) hides itself while Person 2's `CombatHUD` is on screen, for both fighting and watching.
- Challenge invitations still use Person 2's own prompt in `CombatClient`.

### Rarity reveal rule

`Reveal.Play(item)` shows **exactly** the item the server returned. The suspense step is the same neutral capsule shake for every outcome. There are no fake-outs and no "almost won" animations, so what is shown always matches the roll.

Reveal size depends on `Theme.Rarities[rarity].Tier` (1–6):

| Tier | Rarities |
|---|---|
| 1 | Common |
| 2 | Uncommon, Rare |
| 3 | Epic |
| 4 | Legendary, Mythic |
| 5 | Divine, Celestial |
| 6 | Secret, Exclusive |

An unknown rarity falls back to Common, so a backend that adds a rarity can't break the UI.

The Machines screen shows the odds `GetMachines()` returns. Its footnote promises those are the exact odds, so **the backend must send the real ones**, as Roblox's paid random item policy requires.

## World stations

`tools/WorldBuilder.luau` builds `Workspace.IRONCLASH_World`:
- **Workshop hub:** the champion robot on a pedestal under a lit canopy, walkways to the spawn and the arena gate, lamp posts, workshop crates and barrels, and 9 evenly spaced stations: Fights, Upgrades, Collection, Events, Trading, Showcase, Assembly, Storage, Capsules. Each station has a roof, lit edges and a bit of dressing.
- **Bridge** to the Arena, with lamp posts.
- **Arena:** ring with canvas, stands with seats and a robot crowd, an outer wall, 4 big screens, light rig, red and blue robot entrances, and a Fight Terminal at the entrance that opens the Fight screen.
- **Backdrop:** factory buildings with lit windows around the edge of the map.
- **Winter set** (Frostforge Festival): a festival tree with gifts and a smaller tree by the spawn, a tree at the arena entrance, two snow robots, candy canes along the walkway, light garlands between the lamp posts and over the arena gate, lights on the centre display, and snow on roofs and lamps.
- **Halloween set:** pumpkins at the lamp posts and tombstones between stations.

Station consoles have a ProximityPrompt. The prompt's `OpensScreen` attribute names the UI screen it opens; if there's no attribute, it shows "Coming soon".

Hooks for other owners:
- `ArenaMarker` attribute on parts: `RedCorner`, `BlueCorner`, `RedEntrance`, `BlueEntrance`. Person 2 can spawn fighters there.
- `ArenaScreen` attribute (1–4) on the big screens, for match broadcasts.
- `WeatherAccent` tag on lights and neon parts, which the weather presenter recolours.

Run it in Studio **Edit mode** from the command bar:

```lua
require(game.ServerStorage.WorldBuilder).Build()
```

By default it only replaces its own two folders, `Workspace.IRONCLASH_World` and `ServerStorage.IRONCLASH_SeasonDecor`, and touches nothing else. Two options change the rest of the place, so use them only in your own dev place or with the team's OK:
- `Build({ RemoveDefaults = true })` also deletes the template `Baseplate` and the default `SpawnLocation`.
- `Build({ SetLighting = true })` also sets place-wide Lighting and adds Bloom. Set Lighting → Technology to **Future** by hand; scripts can't set it.

### Putting the world into the shared place

Do this **after** PR #3 is merged into `main`, so the stations' screens and world events exist there too, and with Person 1's agreement:
1. Person 1 syncs `main` into the shared place as usual.
2. One person (only one, so two copies are never built at once) runs `Build()` in Edit mode, checks the hub and arena, then decides with the team whether to also run `RemoveDefaults` and `SetLighting`.
3. Team Create saves it to Roblox automatically. Rerunning `Build()` replaces only the builder's own folders, so hand edits made inside `IRONCLASH_World` are lost on a rerun: make lasting changes in `tools/WorldBuilder.luau` instead.

## Not built yet (waiting on backends)

These screens need data or remotes that no one has defined yet:
- upgrades, tournaments, leaderboards
- trading, the seasonal shop, social inspection of other players' robots

The stations for them are already in the hub and say "Coming soon". Build each screen once its backend contract is in `SHARED_CONTRACTS.md`.
