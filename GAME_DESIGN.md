# IRONCLASH Game Design

**Status: outline.** Sections marked TBD need decisions from the owning developer or the project owner. Numbers belong in `ReplicatedStorage.Config`, not here.

## Pitch

A Roblox game about collecting robot components, building robots from them, and watching those robots fight in automated boxing matches.

## Core loop

1. **Collect**: click (and later run machines) to earn components and currency.
2. **Build**: assemble robots from owned components; components set the robot's stats.
3. **Fight**: send robots into automated boxing matches against PvE opponents or other players.
4. **Progress**: spend currency on upgrades, machines and luck; complete collections; climb leaderboards and tournaments.

## Currencies

| Currency | Role | Owner |
|---|---|---|
| Scrap | TBD | Person 4 |
| Credits | TBD | Person 4 |
| Cores | TBD (note if it can be bought with Robux: that affects the paid random items rules) | Person 4 |

## Systems by area

### Core (Person 1)
Player data saving/loading, inventory and component ownership, server-authoritative clicking with cooldown and anti-exploit, RNG and luck, remote security, shared config and contracts.

### Combat (Person 2)
Robot assembly, stat calculation, automatic combat simulation, PvE opponents, PvP battles and matchmaking, fighting styles, abilities, animations, battle effects, spectating, combat UI.

### World, UI, Assets and Events (Person 3)
Workshop and arena environments, menus, inventory/collection/inspection/machine interfaces, Blender models for robot components, visual effects, weather, global and seasonal event presentation and cosmetics.

### Economy and Progression (Person 4)
Scrap, Credits and Cores; machine progression and component production; upgrades and luck upgrades; collection rewards; tournaments; leaderboards; trading; gamepasses and developer products; balancing; seasonal event rewards.

## Open questions (TBD)

- Robot structure: which component slots exist (e.g. head/torso/arms/legs), and how many?
- Rarity tiers and their names.
- Stat list (power, speed, health, ...) and how components combine.
- How a boxing match is decided and how long it lasts.
- What each currency is earned from and spent on.
- What machines do and how they unlock.
- Which items can be traded.
