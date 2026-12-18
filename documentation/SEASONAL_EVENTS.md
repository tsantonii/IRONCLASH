# Seasonal events

Owner of the framework and presentation: Person 3. Owner of seasonal rewards, shops, currencies and quests: Person 4.

All seasons are configured in `src/ReplicatedStorage/Config/World/Seasons.luau`. The server switches seasons automatically by UTC date; nobody has to flip a switch on the day.

## Calendar

| Id | Name | Dates (UTC) | Priority |
|---|---|---|---|
| Winter | Frostforge Festival | 1 Dec – 6 Jan (includes New Year) | 10 |
| Valentines | Spark of Affection | 7 – 21 Feb | 10 |
| Spring | Overgrowth | 20 Mar – 30 Apr | 5 |
| AprilEvent | Malfunction Day | 1 – 3 Apr (overrides Spring) | 20 |
| Summer | Neon Heatwave | 20 Jun – 31 Aug | 5 |
| Halloween | Haunted Foundry | 10 Oct – 3 Nov | 10 |
| Anniversary | template in the file | set `Year` for a one-time run | — |

When two windows overlap, the season with the higher `Priority` wins.

## What a season changes

**Person 3 (presentation, done):**
- Season chip and welcome banner in the HUD, plus a season card with countdown on the Events screen.
- Lighting override, used whenever the weather is Clear.
- Season particles.
- A decoration set: the server clones `ServerStorage.IRONCLASH_SeasonDecor.<DecorationSet>` into the world when the season starts, and removes it when the season ends. Winter and Halloween sets are built by `tools/WorldBuilder.luau`.
- Small boosts through `Modifiers` in Core's format (for example Winter: Luck +0.1). WorldEventService pushes them into Core's EventModifierService, which applies them.

**Person 4 (backend, reference ids only):**
- Each season entry names `CurrencyId`, `ShopId`, `MachineId`, `QuestSetId`, `LoginRewardsId`, `LeaderboardId`, `TournamentId` and `BossId`.
- These are **ids only**. Person 4 defines what they contain and checks `WorldEventService.IsSeasonActive(id)` on the server before selling or granting anything.

## Content plans

**Frostforge Festival (Winter):**
- Snowy workshop, a frost tree with gifts, and string lights around the hub.
- Gifts currency, Gift Forge machine, Advent-style daily login rewards.
- Frost Titan boss and Winter Cup tournament.
- Season boost: Luck +0.1. (Frozen-themed parts would need per-mutation odds in Core.)
- New Year's countdown falls inside this window (1–6 Jan).

**Haunted Foundry (Halloween):**
- Pumpkins and tombstones around the hub, purple fog.
- Season boost: mutation chance x1.25. Candy-style currency and a haunted machine (Person 4).

**Neon Heatwave (Summer):**
- Bright, warm lighting.
- Shells currency, Tidal Press machine, Summer Slam tournament.
- No world boost yet; possible later: click scrap x1.25.

**Overgrowth (Spring):**
- Green lighting and pollen particles.
- Seeds currency, Spring challenges.

**Spark of Affection (Valentine's):**
- Pink accents and Hearts currency.
- Duo/co-op quest ideas for Person 4.

**Malfunction Day (April):**
- A short, harmless "glitch" theme: mutation chance x1.5 and odd lighting.
- Nothing may ever mislead players about odds or rewards.

## Return policy

Every season has `ReturnPolicy`:
- **Returning:** the season comes back every year. Its cosmetics can come back too, but Person 4 should give each year's items a year-stamped name or variant, so early players keep something special.
- **Exclusive:** the content never comes back (for example the Anniversary set with a `Year`). The UI says this on the season card, so players know before they spend.

## Adding a new season

1. Add an entry to `Seasons.luau` with:
   - `Id`, `DisplayName`, `Start`, `End`, `Priority`, `ReturnPolicy`
   - `Palette`, `LightingOverride`, `Particle`, `DecorationSet`, `Modifiers`
   - the Person 4 reference ids
2. Optionally build a decoration model named after `DecorationSet` under `ServerStorage.IRONCLASH_SeasonDecor`. You can add a `buildXDecor` function to `tools/WorldBuilder.luau` so it stays in code.
3. Add a test case in `tests/Cases/WorldScheduler_Test.luau` if the dates wrap a year or overlap another season.
4. Tell Person 4 the reference ids so they can create the shop, currency and quests.
