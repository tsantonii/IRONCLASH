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
| `RequestOpenMachine(machineId)` | `CoreClient.OpenMachine`. Returns the component the server granted, whether it's a new discovery, and the discovery reward |
| `RequestDeleteRobot`, `RequestLock`, `RequestUpgrade`, `RequestRecycle("Salvage"/"Sell", uids)` | `CoreClient` preset and part calls. Recycle sends batches of `PartEconomy.Value.MaxBatch` |
| `Changed` | `"Currencies"`, `"Inventory"`, `"Robots"`, `"Collection"`, `"Settings"`, `"Ready"` |

Notes:
- **Robot fight stats are not shown.** Combat (Person 2) computes them. The Robots screen lists the equipped parts' own server-rolled stats.
- **Looks:** an item shows its mutation (Overclocked, Galvanized, Corrupted, Prismatic, Glitched) if it has one, otherwise a non-standard finish (Weathered, Chrome). Styles are in `Theme.Variants`.
- **Opening is blocked until the odds have loaded,** so a player always sees the odds before buying.
- Core error codes are turned into player text in `GameData.ErrorText`.

### Fight screen

`UI/Screens/Fight.luau` (nav button **Fight**, key **G**, and the Fights station) is the menu for Person 2's combat. It only calls `Shared.Combat.CombatNet` (contract §12) and draws what the server sends back; the server decides every fight and unlock.

| Tab | What it does | CombatNet calls |
|---|---|---|
| Campaign | The 60 opponents from `Config.CombatOpponents`, one tier at a time. Cleared levels show Rematch, the next one is highlighted, later ones are locked | `StartPve(level)` |
| PvP | The Casual queue with a search timer, and challenges to other players in the server: how long (single, best of 3, best of 5), then one of eight game modes, then who | `JoinQueue`, `LeaveQueue`, `Challenge` |
| Watch | Public fights on the server | `ListBattles`, `Spectate`, `StopSpectating` |
| Setup | Robot name and fighting style for the active robot (abilities come from its parts) | `RenameRobot`, `SetStyle` |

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

The Craft screen (once called Machines) shows the odds `GetMachines()` returns. Its footnote promises those are the exact odds, so **the backend must send the real ones**, as Roblox's paid random item policy requires.

## The world

`tools/WorldBuilder.luau` builds `Workspace.IRONCLASH_World`: one round, connected floor (radius 176) with a fence, and no bridge.
- **Hub** in the middle: the champion robot under a lit canopy, a lamp-post ring, and 8 stations facing the centre (Fights, Upgrades, Collection, Events, Trading, Robots, Storage, Craft) plus the parts shop. The gap at the back of the hub is for the giant Christmas tree.
- **Ten fight rings** around the edge, one per player in a 10-player server. Each has a canvas, ropes, two floodlight towers, a hanging four-sided scoreboard, a name sign and a bleacher with 7 robot spectators.
- **Rings are for watching only:** four invisible solid walls (26 studs tall) just outside the ropes. Walking up to a ring spectates its fight.
- **Detail:** crate stacks and barrels, steaming floor vents, cables between the floodlights and on the floor, oil stains.
- **City** (`buildBackdrop`): works, towers and high-rises in three rows round the fence, a giant robot under construction behind the tree, and an elevated train that `World/SkyTrain` drives round (parked with Reduce effects). Scenery only: no collisions, shadows or rays, about 1,100 parts.
- **Two billboards** between the hub and the rings.
- **Winter set:** the giant tree (near the middle) with fairy lights and the Daily Gift stand, gifts, two small trees and snow robots by the spawn, candy canes, garlands, rope lights and candy canes at every ring, small trees between the rings, snow on roofs, drifts along the fence. `DecorationService` puts it out only during the Winter season.
- **Halloween set:** pumpkins at the lamp posts and tombstones between the rings.

Prompts have an `OpensScreen` attribute naming the UI screen they open (no attribute: "Coming soon").

Hooks for other owners:
- **Rings (Person 2):** Models tagged `CombatRing` with `RingId` 1–10 and `WatchRadius`, holding `ArenaMarker` parts (`RedCorner`, `BlueCorner`, `RedEntrance`, `BlueEntrance`).
- **Fight screens:** parts tagged `FightScreen`. A ring scoreboard has `RingId`; the billboards have `Billboard = true`. `World/FightScreens` draws them from Person 2's `BattleFeed`, and the billboards also show the weather and its boost.
- **Spectators:** Models tagged `Spectator` with `RingId`. `World/Crowd` animates them on the client: a gentle sway when the ring is empty, eased hops and waving during a fight, and both arms up at the end. Each robot has its own timing and only moves up and down on its own spot.
- `WeatherAccent` tag on lights and neon parts, which the weather presenter recolours.

**No overlaps.** `WorldBuilder.FindOverlaps(roots)` lists objects (Models) whose boxes sit inside each other; `Build()` checks the world on its own and with each season's set, and warns about each one. Flat dressing (floor, fence, cables, stains, bulbs, snow caps) isn't checked. `tests/Cases/World_Layout_Test` checks the rings, walls, screens, prompts and that there are no overlaps.

**Max Players must be 10:** set it on the Creator Dashboard (the place → Max Players). Scripts can't.

### Welding stations, drones and live billboards

- `WorldBuilder` makes ten `WeldSlots` around the spawn and the station models in `ServerStorage.IRONCLASH_WeldStations` (four basic stations; `Services/StationLooks` dresses them so all twelve levels look different). `Services/WeldStations` gives each player a slot, the hood and the torch; `World/WeldFx` draws the arc, sparks and sign on each client.
- `World/RingFights` replays nearby fights in their rings and flies two drones per ring (`Shared/Combat/DroneCam`, springs only, stays above the ropes). `World/LiveBoard` shows the active drone's picture on both billboards; with no fight on, the champion warms up.
- `Services/ShopStall` builds the parts shop where the Showcase used to be, between Trading and Robots, with a stock yard and a repair yard on its sides; `World/ShopStall` shows the stock, the dealer and the countdown. `World/CrowdSound` plays the crowd.
- `World/ChampionStatue`: any part tagged `ChampionStatue` (attribute `Scale`) gets the shadow-boxing champion.
- Everything calms down with "Reduce effects".

## Screens and navigation

- **Snow never goes on or beside a screen or title sign** (`cap` in `WorldBuilder`; a layout test checks it). Metal and polished stone reflect a little by default (`SHINE` in `WorldBuilder`).
- **WELD button:** `UI/WeldMeter` shows heat (Overcharge at full), combo and what each press paid. All numbers come from `ClickConfirmed`.
- **Equip best** (Robots screen): `Shared.BestParts` picks the parts, the normal equip request puts them on, `Components/StatPop` shows what went up.
- **HUD:** five big buttons, Robots, Craft, Fight, Collection, Events (right column on desktop, bottom row on touch), and a small gear for Settings at the top right. Every screen uses the same window and close button, and switching screens slides the new one in.
- **Robots** (`UI/Screens/Robots`) is the old Inventory and Robots screens in one: parts on the left (filters, level and condition on each card, a "+" by the count that sells space (`Components/SpacePopup`), picking by rarity to salvage or sell with PartMath totals; locked and equipped parts can't be picked, Mythic-or-better and serialized parts ask twice), presets and slots on the right (Delete is confirmed and disabled for the last preset), and the selected part's condition, level, stats, Equip, Upgrade with its cost, and Lock. Confirmations use `UI/Lib/Dialog`.
- **Craft** (`UI/Screens/Craft`, the old Machines screen). Only the names players see changed; remotes and pool ids are the same. A first find at a new rarity pops up "Collection reward!" when `DiscoveryReward > 0`.
- **Collection:** tap a part line to see its achievements: each rarity earned, or the Credits still waiting.
- **Daily Gift** (`UI/Screens/Daily`): Person 4's seven-day calendar, opened by the giant tree's gift and by the HUD's "Daily gift ready" chip.
- **Players** (`UI/Screens/Players`, key P): stats card, search by username, leaderboards. Clicking another player (`World/PlayerClick`) opens their card.
- **Gifts:** the Daily screen now shows this week's seven gifts and a bar with the month's five.
- **Shop:** a Controllers tab beside Parts, with the ones you own.
- **Icons:** `UI/Components/CurrencyIcon` draws and animates the three currencies; use it instead of emoji.
- **Weather chip:** always shows the weather with its boost.

## Tutorial

`UI/Tutorial` runs once per account: press FORGE, craft a part, equip it, then the first fight (`CombatNet.StartTutorial`). Every step has **Skip tutorial**. It waits for `player.Presence == Connected` and shows only when `CoreClient.IsTutorialDone()` is false; finishing or skipping calls `CoreClient.SetTutorialDone()`. A pulsing ring points at the button for each step.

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

Do this **after** PR #3 is merged into `main`, so the stations' screens and world events exist there too, and with Person 1's agreement:
1. Person 1 syncs `main` into the shared place as usual.
2. One person (only one, so two copies are never built at once) runs `Build()` in Edit mode, checks the hub and arena, then decides with the team whether to also run `RemoveDefaults` and `SetLighting`.
3. Team Create saves it to Roblox automatically. Rerunning `Build()` replaces only the builder's own folders, so hand edits made inside `IRONCLASH_World` are lost on a rerun: make lasting changes in `tools/WorldBuilder.luau` instead.

## Not built yet (waiting on backends)

These screens need data or remotes that no one has defined yet:
- upgrades, tournaments, leaderboards
- trading, the seasonal shop, social inspection of other players' robots

The stations for them are already in the hub and say "Coming soon". Build each screen once its backend contract is in `SHARED_CONTRACTS.md`.
