# IRONCLASH Game Design

**Status: outline.** Sections marked TBD need decisions from the owning developer or the project owner. Numbers belong in `ReplicatedStorage.Config`, not here.

## Pitch

A Roblox game about collecting robot components, building robots from them, and watching those robots fight in automated boxing matches.

## Core loop

1. **Collect**: click (and later run machines) to earn components and currency.
2. **Build**: assemble robots from owned components; components set the robot's stats.
3. **Fight**: send robots into automated boxing matches against PvE opponents or other players.
4. **Progress**: spend currency on upgrades, machines and luck; complete collections; climb leaderboards and tournaments.

## Robots and components

A robot is built from exactly **five component categories**, one of each:

| Category | Role | Stats rolled |
|---|---|---|
| Skeleton | Frame, weight, structural durability | Durability, Weight, Stability |
| Systems | Motors, power, damage, signature systems | Power, Energy |
| Neuroptics | Targeting, accuracy, reactions, crits | Accuracy, Reaction, CritChance |
| Wiring | Attack speed, energy efficiency, ability frequency | AttackSpeed, Efficiency, AbilityRate |
| Shell | Armor, defense, resistance, appearance | Armor, Resistance |

Every component copy is unique: it rolls its own rarity, stats (quality within a range × rarity multiplier), optional mutation and visual variant, and gets a unique id. The rarest tiers and limited editions also get a global serial number (#12 of 1000).

**Rarities** (low → high): Common, Uncommon, Rare, Epic, Legendary, Mythic, Divine, Celestial, Secret, Exclusive. Exclusive is event/limited only and never affected by luck.

**Mutations:** Overclocked, Galvanized, Corrupted, Prismatic, Glitched. Each changes some stats and has its own look.

Players save several **loadouts** (3 to start, more via upgrades) and pick one as active.

## Clicking and luck

- Clicking earns Scrap. The server accepts up to ~8 clicks per second (0.12 s interval); faster clicks simply don't count. Crits, combos (steady clicking) and Overcharge (a meter that fills while clicking, then doubles rewards for 5 s) add excitement.
- Auto-scavenging is a separate upgrade that earns Scrap over time.
- **Luck** makes rarer results more likely without ever making impossible ones possible. It comes from upgrades, potions (timed boosts), collection progress, weather and events. The exact % odds, including the player's current luck, are shown before every machine opening.
- Some machines have **pity**: e.g. a guaranteed Legendary-or-better at least every 50 opens.

## Currencies

| Currency | Role | Owner |
|---|---|---|
| Scrap | Earned by clicking and auto-scavenging; spent on basic machines and upgrades | Person 4 |
| Credits | Mid-tier currency (e.g. combat rewards); spent on better machines | Person 4 |
| Cores | Premium currency, assumed buyable with Robux (paid random item rules apply) | Person 4 |
| EventTokens | Earned during events; spent on event machines | Person 4 |

## Systems by area

### Core (Person 1)
Player data saving/loading, inventory and component ownership, loadouts, server-authoritative clicking with cooldown and anti-exploit, auto-scavenging, RNG, luck, pity and machine openings, currency validation, boosts and event modifiers, remote security, shared config and contracts. Built: see [documentation/CORE_ARCHITECTURE.md](documentation/CORE_ARCHITECTURE.md).

### Combat (Person 2)
Robot assembly, stat calculation, automatic combat simulation, PvE opponents, PvP battles and matchmaking, fighting styles, abilities, animations, battle effects, spectating, combat UI.

### World, UI, Assets and Events (Person 3)
Workshop and arena environments, menus, inventory/collection/inspection/machine interfaces, Blender models for robot components, visual effects, weather, global and seasonal event presentation and cosmetics.

### Economy and Progression (Person 4)
Scrap, Credits and Cores; machine progression and component production; upgrades and luck upgrades; collection rewards; tournaments; leaderboards; trading; gamepasses and developer products; balancing; seasonal event rewards.

## Open questions (TBD)

- How component stats combine into fight stats (Person 2; see SHARED_CONTRACTS 12.1).
- How a boxing match is decided and how long it lasts.
- What each currency is earned from and spent on.
- What machines do and how they unlock.
- Which items can be traded.
