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
| Golden Atmosphere | Scrap from welding x1.5 |
| Void Distortion | Luck +0.5 |
| Lucky Hour | Luck x2 |
| Golden Rush | Auto-scavenge scrap x2 |
| Scrap Frenzy | Scrap from welding x2, auto-scavenge scrap x2 |
| Legendary Hour | Luck +1 |
| Overdrive Storm | Scrap from welding x1.5, mutation chance x1.5 |
| Nuclear Surge | Mutation chance x3 |
| Celestial Alignment (rare) | Luck x3 |
| Winter season | Luck +0.1 |
| April / Halloween seasons | Mutation chance x1.5 / x1.25 |

At most two global events run at once. Core caps total luck at `Config.Luck.MaxLuck`.

*Critical Chaos* is switched off: Core has no crit-chance event modifier yet, and the game shouldn't advertise a boost that does nothing.

Players see only modifiers Core accepted: as small icons at the bottom left of the screen (`UI/EffectIcons`: weather, events, season, luck, friends and boosts; hover or tap one to read what it does and how long it lasts), and in the Events screen under "All boosts and history". `UI/Lib/WorldState.Effect` has the words for both. A unit test checks that every shipped value fits Core's limits.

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
| `RequestOpenMachine(machineId)` | `CoreClient.OpenMachine`. Returns the component the server granted, whether it's a new discovery, and the discovery reward |
| `RequestDeleteRobot`, `RequestLock`, `RequestUpgrade`, `RequestRecycle("Salvage"/"Sell", uids)` | `CoreClient` preset and part calls. Recycle sends batches of `PartEconomy.Value.MaxBatch` |
| `Changed` | `"Currencies"`, `"Inventory"`, `"Robots"`, `"Collection"`, `"Settings"`, `"Ready"` |

Notes:
- **Robot fight stats are not shown.** Combat (Person 2) computes them. The Robots screen lists the equipped parts' own server-rolled stats.
- **Looks:** an item shows its mutation (Overclocked, Galvanized, Corrupted, Prismatic, Glitched) if it has one, otherwise a non-standard finish (Weathered, Chrome). Styles are in `Theme.Variants`.
- **Opening is blocked until the odds have loaded,** so a player always sees the odds before buying.
- Core error codes are turned into player text in `GameData.ErrorText`.

### Fight screen

`UI/Screens/Fight.luau` (the big **FIGHT** button, key **G**) is the menu for Person 2's combat. It only calls `Shared.Combat.CombatNet` (contract §12) and draws what the server sends back; the server decides every fight and unlock.

| Tab | What it does | CombatNet calls |
|---|---|---|
| Campaign | The 60 opponents from `Config.CombatOpponents`, one tier at a time. Cleared levels show Rematch, the next one is highlighted, later ones are locked | `StartPve(level)` |
| PvP | The Casual queue with a search timer, and challenges to other players in the server: how long (single, best of 3, best of 5), then one of eight game modes, then who | `JoinQueue`, `LeaveQueue`, `Challenge` |
| Watch | Public fights on the server | `ListBattles`, `Spectate`, `StopSpectating` |
| Setup | Robot name and fighting style for the active robot (abilities come from its parts) | `RenameRobot`, `SetStyle` |

- The line at the top right shows the active robot's power, or that parts are missing; the big button then goes to the Robots screen.
- Combat error codes are turned into player text in the screen's `errorText`.
- If the combat modules aren't in the place, the screen says fights aren't available instead of erroring.
- What a win pays is shown from `Config.BattleRewards`; the server (Person 4) pays it.
- The HUD (currencies, icons, buttons, WELD) hides itself while Person 2's `CombatHUD` is on screen, for both fighting and watching.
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

The Craft screen (once called Machines) shows the odds `GetMachines()` returns. Its footnote promises those are the exact odds, so **the backend must send the real ones**, as Roblox's paid random item policy requires.

## The world

`tools/WorldBuilder.luau` builds `Workspace.IRONCLASH_World`: one round, connected floor (radius 176) with a fence, and no bridge.
- **Hub** in the middle: an open plaza with a flat IRONCLASH emblem, lines from it to the ten welding places, painted paths to the ten rings, and lamps, benches and planters set evenly round it. There are no shop stations and no statue: every screen opens from the HUD. The giant Christmas tree stands at the back.
- **Ten fight rings** around the edge, one per player in a 10-player server. Each has a canvas, ropes, two floodlight towers, a hanging four-sided scoreboard, a name sign and a bleacher with 7 robot spectators.
- **Rings are for watching only:** four invisible solid walls (26 studs tall) just outside the ropes. Walking up to a ring spectates its fight.
- **Detail:** crate stacks and barrels, steaming floor vents, cables between the floodlights and on the floor, oil stains.
- **City** (`buildBackdrop`): works, towers and high-rises in three rows round the fence, a giant robot under construction behind the tree, and an elevated train that `World/SkyTrain` drives round (parked with Reduce effects). Scenery only: no collisions, shadows or rays, about 1,100 parts.
- **Two billboards** between the hub and the rings.
- **Winter set:** the giant tree (near the middle) with fairy lights and gifts, two small trees and snow robots by the spawn, candy canes, garlands, rope lights and candy canes at every ring, small trees between the rings, snow on roofs, drifts along the fence. `DecorationService` puts it out only during the Winter season.
- **Halloween set:** pumpkins at the lamp posts and tombstones between the rings.

Prompts have an `OpensScreen` attribute naming the UI screen they open (no attribute: "Coming soon").

Hooks for other owners:
- **Rings (Person 2):** Models tagged `CombatRing` with `RingId` 1–10 and `WatchRadius`, holding `ArenaMarker` parts (`RedCorner`, `BlueCorner`, `RedEntrance`, `BlueEntrance`).
- **Fight screens:** parts tagged `FightScreen`. A ring scoreboard has `RingId`; the billboards have `Billboard = true`. `World/FightScreens` draws them from Person 2's `BattleFeed`, and the billboards also show the weather and its boost.
- **Spectators:** Models tagged `Spectator` with `RingId`. `World/Crowd` animates them on the client: a gentle sway when the ring is empty, eased hops and waving during a fight, and both arms up at the end. Each robot has its own timing and only moves up and down on its own spot.
- `WeatherAccent` tag on lights and neon parts, which the weather presenter recolours.

**No clipping.** `tests/WorldAudit` looks at every part for pieces inside each other, flickering faces and floating or buried pieces; `World_Layout_Test` runs it on the plain, Winter and Halloween maps and on every welding station level. `WorldBuilder.FindOverlaps(roots)` lists objects (Models) whose boxes sit inside each other; `Build()` checks the world on its own and with each season's set, and warns about each one. Flat dressing (floor, fence, cables, stains, bulbs, snow caps) isn't checked. `tests/Cases/World_Layout_Test` checks the rings, walls, screens, prompts and that there are no overlaps.

**Max Players must be 10:** set it on the Creator Dashboard (the place → Max Players). Scripts can't.

### Welding stations, drones and live billboards

- `WorldBuilder` makes ten `WeldSlots` around the spawn and the station models in `ServerStorage.IRONCLASH_WeldStations` (four basic stations; `Services/StationLooks` dresses them so all twelve levels look different). `Services/WeldStations` gives each player a slot, the hood and the torch; `World/WeldFx` draws the arc, sparks and sign on each client.
- `World/RingFights` replays nearby fights in their rings and flies two drones per ring (`Shared/Combat/DroneCam`, springs only, stays above the ropes). `World/LiveBoard` shows the active drone's picture on both billboards; with no fight on, the champion warms up.
- `World/CrowdSound` plays the crowd.
- `World/ShadowBoxer` draws the boxer that warms up on the billboards.
- Everything calms down with "Reduce effects".

## Screens and navigation

- **Snow never goes on or beside a screen or title sign** (`cap` in `WorldBuilder`; a layout test checks it). Metal and polished stone reflect a little by default (`SHINE` in `WorldBuilder`).
- **WELD button:** hold it to weld on and on (every 0.16 s, inside the server's click limit), or tap a little faster. `UI/WeldMeter` shows heat (Overcharge at full), combo and what each press paid. All numbers come from `ClickConfirmed`.
- **Equip best** (Robots screen): `Shared.BestParts` picks the parts, the normal equip request puts them on, `Components/StatPop` shows what went up.
- **Style:** `documentation/UI_STYLE.md` has the rules for every screen: a window that fills the screen with the balances in its title bar, few words, buttons at least 44 high that never scroll away, and a currency's picture wherever an amount or its name is shown.
- **HUD** (`UI/Hud`): currencies top left; Robots, Craft, Shop, Market and six small buttons at the right (two rows at the top on touch); FIGHT at the bottom, with "Go weld" beside it. At the station: WELD in the middle with "Upgrade station" and its price. Keys: G Fight, X Shop, V dance. No screen opens from a place on the map except your own welding station.
- **Robots** (`UI/Screens/Robots`): parts on the left (`Components/PartGrid`: tabs per slot, sorting, a "+" by the count that sells space). On the right the robot (`RobotsBench`) or the part you tapped (`Components/PartPanel`), with Equip, Upgrade, Repair, Sell, Salvage and Lock in a bar that is always visible (`Components/ActionButton`: a button that can't be used says why). "Sell many" (`RobotsBulk`) picks by rarity. Locked and equipped parts can't be picked; Scrap Heap parts can only be salvaged; Mythic-or-better and serialized parts ask twice.
- **Craft** (`UI/Screens/Craft`, with `CraftMachine`, `CraftStyles` and `CraftCosmetics`): a row of machines, what is inside, the exact odds, and Open, Open 5x and Max. A locked machine says what unlocks it. Only the names players see changed; remotes and pool ids are the same. A first find at a new rarity pops up "Collection reward!" when `DiscoveryReward > 0`.
- **Collection:** tap a part line to see its rewards: each rarity earned, or the Credits still waiting.
- **Players** (`UI/Screens/Players`): stats card, search by username, leaderboards. Clicking another player (`World/PlayerClick`) opens their card.
- **Shop:** a Controllers tab beside Parts, with the ones you own.
- **Icons:** `UI/Components/CurrencyIcon` draws the currencies: `price(button, id)` for a price button, `line(props, "You get {Credits:1200}")` for a sentence. Use it instead of emoji. An icon never turns edge-on: it is always readable.

## Tutorial

`UI/Tutorial` runs once per account, in seven short steps: walk to the station, weld, craft a part, equip it, fight (`CombatNet.StartTutorial`), take the reward (300 Scrap, once: `Config.BattleRewards.Tutorial`), upgrade the station. It takes about two minutes. Each step is worked out from what the player already has, so nothing is asked twice and rejoining goes on where it was. A gold ring points at the button, inside screens too; during the first fight a line says what the circles do. **Skip** is always there. It waits for `player.Presence == Connected` and shows only when `CoreClient.IsTutorialDone()` is false; finishing or skipping calls `CoreClient.SetTutorialDone()`.

## Movement

Walk speed 18; hold Shift (or the gamepad's left stick) to sprint at 26; touch players get a Sprint toggle (`World/Sprint`). Speeds are in `Config.World.Movement`. On the server, `Services/MovementGuard` measures each character's real speed across the floor every half second; two readings in a row above 39 studs/s put the character back where it last was at a normal speed, and the server logs it. A single jump in position (a respawn, or a game script moving the character) is never punished.
Run it in Studio **Edit mode** from the command bar:

```lua
require(game.ServerStorage.WorldBuilder).Build()
```

By default it only replaces its own two folders, `Workspace.IRONCLASH_World` and `ServerStorage.IRONCLASH_SeasonDecor`, and touches nothing else. Two options change the rest of the place, so use them only in your own dev place or with the team's OK:
- `Build({ RemoveDefaults = true })` also deletes the template `Baseplate` and the default `SpawnLocation`.
- `Build({ SetLighting = true })` also sets place-wide Lighting and adds Bloom. Set Lighting → Technology to **Future** by hand; scripts can't set it.

### Putting the world into the shared place

Do this **after** PR #3 is merged into `main`, so the screens and world events exist there too, and with Person 1's agreement:
1. Person 1 syncs `main` into the shared place as usual.
2. One person (only one, so two copies are never built at once) runs `Build()` in Edit mode, checks the hub and arena, then decides with the team whether to also run `RemoveDefaults` and `SetLighting`.
3. Team Create saves it to Roblox automatically. Rerunning `Build()` replaces only the builder's own folders, so hand edits made inside `IRONCLASH_World` are lost on a rerun: make lasting changes in `tools/WorldBuilder.luau` instead.

