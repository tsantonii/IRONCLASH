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

## Client UI and the temporary data mock

Every screen reads and writes game data **only** through `UI/Lib/GameData.luau`. The backends don't exist yet, so that file is a **temporary mock**:
- It only runs in Studio (`RunService:IsStudio()`).
- In a live server it returns empty data and refuses every request.
- While the mock is in use, the HUD shows "MOCK DATA".

To connect a real backend, replace the body of each GameData function. The screens don't change.

| GameData function | Replace with (owner) |
|---|---|
| `GetSlots()` | slot list from the component contract (Person 2) |
| `GetDefinitions()`, `GetDefinition(id)` | component definitions (Person 2) |
| `GetInventory()`, `GetDiscovered()` | player data replica (Person 1) |
| `GetRobots()`, `IsEquipped(uid)` | robot builds (Person 2 / Person 1) |
| `GetRobotStats(robotId)` | stat calculation (Person 2) |
| `GetCurrencies()` | currencies (Person 4) |
| `GetMachines()` | machine list, price and **exact odds** (Person 4) |
| `RequestClick()` | click remote (Person 4) |
| `RequestEquip(robotId, slot, uid)`, `RequestUnequip(...)` | assembly remote (Person 2) |
| `RequestOpenMachine(machineId)` | open-machine remote (Person 4); must return the item the server rolled |
| `Changed` | fire whenever the replicated data changes |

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
- **Workshop hub:** central collection display and 9 stations (Assembly, Storage, Capsules, Upgrades, Collection, Events, Tournaments, Trading, Showcase).
- **Bridge** to the Arena.
- **Arena:** ring, stands, 4 big screens, light rig, red and blue robot entrances.

Station consoles have a ProximityPrompt. The prompt's `OpensScreen` attribute names the UI screen it opens; if there's no attribute, it shows "Coming soon".

Hooks for other owners:
- `ArenaMarker` attribute on parts: `RedCorner`, `BlueCorner`, `RedEntrance`, `BlueEntrance`. Person 2 can spawn fighters there.
- `ArenaScreen` attribute (1–4) on the big screens, for match broadcasts.
- `WeatherAccent` tag on lights and neon parts, which the weather presenter recolours.

Run it in Studio **Edit mode** from the command bar:

```lua
require(game.ServerStorage.WorldBuilder).Build()
```

It replaces `IRONCLASH_World` and `ServerStorage.IRONCLASH_SeasonDecor`, so only run it in the shared place with Person 1's agreement. Once it has run, set Lighting → Technology to **Future** by hand; scripts can't set it.

## Not built yet (waiting on backends)

These screens need data or remotes that no one has defined yet:
- upgrades, tournaments, leaderboards, match results, PvP matchmaking
- trading, the seasonal shop, social inspection of other players' robots

The stations for them are already in the hub and say "Coming soon". Build each screen once its backend contract is in `SHARED_CONTRACTS.md`.
