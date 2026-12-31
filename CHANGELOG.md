# Changelog

Newest first. One line per merged change: date, branch, what changed.

## Unreleased

- 2026-12-31 · `shared-place-sync` · Edits that existed only in the shared Studio place, merged with main (their owners please review):
  - **Part drops:** any campaign win can drop a part, by chance and luck. Each boss has two parts only it drops; they are no longer certain on the first win.
  - **Campaign:** every fifth robot is a boss, and nobody else. Each level's strength is set in `CombatOpponents.Power`.
  - **Station offer:** a card at the welding station for the 2x Scrap pass, VIP or the Scrap Boost.
  - The Fight screen shows the drop chance and a boss's own parts. 793 tests passing.
- 2026-12-31 · `core-systems` · The owner's "simpler and cleaner" list, built by Person 1 across the areas (each owner please review your part):
  - **Removed:** the Achievement Book, daily, weekly and monthly gifts, missions and milestones. Everything already earned stays.
  - **Tutorial:** seven short steps in about two minutes, with a ring round the button to press. The first fight explains the circles and pays 300 Scrap.
  - **Welding:** every station level multiplies all Scrap from welding, from x1 to x450. Hold WELD instead of tapping. Scrap Heap parts can be salvaged but not sold for Credits.
  - **Map:** the shop stations, the stall and the robot statue are gone; an open plaza with the IRONCLASH emblem instead. About a quarter fewer pieces. Rebuild the map with WorldBuilder to see it.
  - **Screens:** every screen fills the window, shows your balances, and says less. A part's Equip, Upgrade, Repair, Sell, Salvage and Lock are always visible. Every price shows its currency's picture.
  - **Events and boosts:** small icons at the bottom left; hover or tap one to read what it does.
  - **Robots:** arms, bodies and feet keep out of each other and out of the floor, and move more smoothly. Your robot walks beside you instead of in front of the camera.
  - Includes Person 2's `animation-overhaul` branch. SHARED_CONTRACTS v1.16. 793 tests passing.
- 2026-12-23 · `core-systems` · The owner's third list, built by Person 1 across the areas (each owner please review your part):
  - **Robots:** a "+" by the part count opens a pop-up for +50 inventory space (49 Robux; "Coming soon" until the product exists). Bulk sell and salvage pick by any of the 15 rarities.
  - **World:** a full city round the arena with a giant robot under construction and a moving train.
  - **Fix:** changes sent while a player's profile was still loading no longer get lost.
  - SHARED_CONTRACTS v1.14. 743 tests passing.
- 2026-12-22 · `core-systems` · The owner's second list, built by Person 1 across the areas (each owner please review your part):
  - **Fights:** a versus screen replaces the spiral. After a win: "Next" button and an "Auto next fight" switch (campaign and casual).
  - **Robots:** "Equip best" puts on your strongest parts; what got better pops up in green.
  - **Welding:** the WELD button shows heat, combo and Overcharge, and answers every press.
  - **World:** snow no longer pokes through the flying screens, scoreboards or the IRONCLASH sign; brighter colors, painted paths and a light polish on metal and stone.
  - SHARED_CONTRACTS v1.11. 673 tests passing.
- 2026-12-21 · `core-systems` · New main screen, designed by a teammate in the shared place and copied from there: colored buttons down both sides and a big FIGHT button. Combined with Book and the emote button. 661 tests passing.
- 2026-12-21 · `core-systems` · The owner's fight and map list, built by Person 1 across the areas (each owner please review your part):
  - **Fights:** timing circles (2x speed every 2 s, +20 stamina every 4 s), a spiral into every fight, a new victory card, no more dialogue.
  - **PvP:** ranked removed; challenges have single, best of 3 and best of 5, and eight game modes.
  - **Collection** rewards, luck and milestones scaled down.
  - **World:** the Showcase is gone; the parts shop stands there with a stock yard and a repair yard.
  - **UI:** price icons no longer cover the words on buttons and cards.
  - SHARED_CONTRACTS v1.10. 661 tests passing.
- 2026-12-21 · `combat-campaign` · The owner's campaign, abilities and market list, built by Person 2 across the areas:
  - **Campaign:** 30 more fights (60 in all) with unique character designs, moves and lines; 33 new Blender animations.
  - **Abilities** belong to parts now: 23 abilities on Systems and Neuroptics, 9 passives on Wiring. No more picking in Setup.
  - **Market:** filters and sorting on Browse, Sell and My listings; locked and in-use marks; parts on a robot can be listed, locked ones can't.
  - **Parts:** sell or salvage many at once.
  - **World:** six flying fight screens, robot names in their rarest part's colours, softer footsteps.
  - SHARED_CONTRACTS v1.9. 629 tests passing.
- 2026-12-21 · `core-systems` · The owner's achievements and cosmetics list, built by Person 1 across the areas (each owner please review your part):
  - **Achievement Book** (J, or the book in the Collection shop): 39 one-time quests in four chapters, from Easy to Legendary, paying Scrap, Credits, Cores, parts, cosmetics and 30 new titles ("Mr. Fist of Fury"). Titles show over your head.
  - **Emotes** (V, D-pad down or the dancer button): 19 dances your character and your robot do together, the dab and the whip and nae nae included. **KO finishers** (12) and **victory cutscenes** (11, about five seconds). Only for show: nothing here changes a fight.
  - **Craft, Cosmetics tab:** three crates for Credits with exact odds, duplicate refunds and a guaranteed new one, and the wardrobe with your own robot performing.
  - **Robux packs** (Person 4): Dance Floor, Finisher and Showstopper, three named exclusives each. Hidden until their passes exist (`Id = 0` in `Config.Store`).
  - **Shops in the hub:** every shop has its own floor, wall, props and roof landmark that fit its title. Rebuild the map with WorldBuilder to see them.
  - SHARED_CONTRACTS v1.8.

- 2026-12-21 · `combat-stats-rewards` · The owner's stats, gifts and effects list, built by Person 2 across the areas:
  - **Player stats:** click a player or search any username; win rates, net worth, robot and more. Four new leaderboards.
  - **Gifts:** a weekly row and a monthly bar, starting over every Monday and on the 1st.
  - **Controllers** in the 5-minute shop: eight, 15% to 25% on fight stats.
  - **Looks:** animated currency icons, a reveal scene per rarity, a flash teaser from Mythic up, effects on special parts, varied sparks when punches land.
  - **Sound:** calmer music, evened-out effects, softer footsteps.
  - SHARED_CONTRACTS v1.7. 630 tests passing in Studio.

- 2026-12-21 · `core-systems` · Fixes from a test with four players in one server (Person 1, in Person 2's and 3's areas): leaving a campaign fight now ends it on everyone's billboards and rings (it stayed LIVE forever); a forfeit stops the fight where it is and the player who stayed celebrates (it jumped to the simulated result, so a winner could see their robot knocked out); billboards name the players instead of "ROBOT 1 vs ROBOT 1"; the status chips no longer cover the Scrap counter on narrow screens.

- 2026-12-21 · `economy-and-progression` · Shop, market and trading in the game (Person 4): a **Robux Store** screen (HUD button, "+" on Cores, live prices), polite **store pop-ups** (first after 4 minutes, at most every 15, 4 per session), a **player market across servers** priced in Cores with a 10% fee (`MarketService`, crash-safe, ECONOMY 7b), and the **trade screen**; trading switched on (live two-account test still to do before publishing). Core: `InventoryService.TakeOut` / `PutBack` for the market (contracts 15.8, needs Person 1's review). The hub's Trading Plaza opens the Market.
- 2026-12-21 · `combat-heavy-shop` · The owner's shop and atmosphere list, built by Person 2 across the areas:
  - **Parts shop** in the hub: six real parts with their own condition, mutation and look, new every 5 minutes, announced to the server. Rarer parts cost more.
  - **Welding stations:** upgrades are instant, twelve levels, better and dearer, and every level has its own look.
  - **Follower robot:** bigger than the player, walks like a heavy machine, with footsteps you can hear.
  - **New:** 3 rarities (Exotic, Ascendant, Primordial), 6 mutations, 6 weathers, 6 global events, 6 fight abilities.
  - **Sound:** background music and a cheering crowd, each with its own switch and volume in Settings.
  - SHARED_CONTRACTS v1.6.

- 2026-12-21 · `economy-and-progression` · Robux store on sale (Person 4): 5 passes and 5 developer products created on the dashboard (49–99 Robux, Cores packs 25–449), ids in `Config.Store`, table in ECONOMY section 8. 2x Luck exists but stays off sale (it would be listed publicly without the paid-random check).

- 2026-12-21 · `core-systems` · The owner's welding, winter and presentation list, built by Person 1 across the areas:
  - **Scrap comes from a welding station.** Ten evenly spaced slots around the spawn; a station appears with its player and leaves with them. Standing there welds slowly, WELD goes faster. Ten levels (+0% to +175% Scrap) that cost Scrap and 30 seconds to 4 hours. Scrap clicks away from the station are refused by the server.
  - **Scrap keeps its use:** repair a part's condition (+5% each, up to 90%).
  - **Craft:** Open has no prompt, Open 5x, and Max (up to 50, asks first).
  - **Friends luck:** +0.05 per Roblox friend in the server, up to 5.
  - **Presentation:** a bronze champion that shadow-boxes, camera drones that film the fights, billboards with the live drone picture, faded ropes during fights, softer neon and weather light, new trees, snowmen and ground snow.
  - **Sound:** our own effects and music (`tools/audio/make_sounds.py`), Music and Sound effects sliders. The five files in `assets/audio` still have to be uploaded and their ids put in `Config/Sounds.luau`; until then effects use stand-ins and music is silent.
  - Roblox's player list is hidden: it covered the Settings button. SHARED_CONTRACTS v1.4. 570 tests passing in Studio.

- 2026-12-20 · `core-systems` · The owner's 2026-12-18 world and UI list, built by Person 1 for Person 3's area: one connected floor with ten watch-only rings (one per player), fight scoreboards and billboards fed by BattleFeed, animated robot crowds, more gritty detail, a giant Christmas tree with the Daily Gift calendar, an overlap check in WorldBuilder; one Robots screen for parts and presets (delete, upgrade, lock, salvage, sell), Machines renamed Craft, collection achievements, a simpler HUD, a skippable tutorial, walk 18 / sprint 26 with a server speed check. Max Players 10 is still to be set on the Creator Dashboard.

- 2026-12-20 · `core-systems` · Proposal only: rerolling and refining parts (SHARED_CONTRACTS 15.7, v1.3) for Person 4 to answer. No code changes.

- 2026-12-20 · `core-systems` · Luck for one machine (Person 4's request, contracts 15.5): boosts and event modifiers can name a machine (`Pool`), and modifier sources are told which machine is being rolled. Machine opens and the odds panel use that machine's luck; luck shown elsewhere leaves one-machine bonuses out. Only Luck and MutationChance can be limited to a machine. SHARED_CONTRACTS v1.2. 537 tests passing in Studio.

- 2026-12-20 · `core-systems` · Game-pass hooks for more space (Person 4's request, contracts 15.5): `InventoryService.SetBonusCapacity` and `LoadoutService.SetBonusLoadouts` add live, unsaved extra parts space and robot presets on top of upgrades (capped by `Config.Inventory.MaxBonus`; losing one never removes anything). Preset hard cap 8 → 10. The client's preset and space limits now update live after upgrades too. SHARED_CONTRACTS v1.1. 531 tests passing in Studio.

- 2026-12-20 · `core-systems` · Saves for purchases and trades (Person 4's requests, contracts 15.5):
  - `PlayerDataService.SaveNow(player)`: saves now, true only once stored.
  - `PlayerDataService.SaveTogether(a, b, apply)`: changes two players and stores both or neither, safe against a server crash at any point (new `PlayerDataTx` store). A failed joint save undoes only what the trade changed and updates the client's inventory.
  - Traded parts no longer add collection entries or pay discovery Credits.
  - Trading stays switched off (`Config.Trading.Enabled = false`) until the checks in `documentation/ECONOMY.md` pass. SHARED_CONTRACTS v1.0. 525 tests passing in Studio.

- 2026-12-18 · `economy-and-progression` · Economy and progression (Person 4):
  - 13 upgrades, machine unlocks and a production line, battle rewards, 21 milestones with titles and luck.
  - Tournaments every five minutes, weekly, season, ranked and all-time leaderboards with weekly prizes, seasonal shops and quests.
  - Trading is built but switched off until Core can save two players together. The Robux store is built but empty: no passes or products exist yet.
  - **Changes for players:** the Foundry now unlocks after 5 machines and the Core Vault after PvE level 10.
  - `Shared.ProgressionClient` for Person 3's screens, `documentation/ECONOMY.md`, SHARED_CONTRACTS section 15 with requests to Persons 1 and 2.

- 2026-12-18 · `progression-daily-rewards` · Daily rewards at the giant tree (Person 4's area, first version by Person 1): `Progression/DailyRewardService` + `ProgressionBootstrap`, `Config.DailyRewards` (Default set, plus `WinterAdvent` picked automatically during the Winter season), `Shared.DailyRewardsClient`, remotes `Progression_GetDailyReward` / `Progression_ClaimDailyReward`. One claim per UTC day, 7-day streak that resets after a missed day, a failed claim (full inventory) uses nothing up. SHARED_CONTRACTS v0.9. 382 tests passing in Studio, plus a live client claim.

- 2026-12-18 · `core-systems` · `documentation/LAUNCH_CHECKLIST.md`: what to check before, during and after every public publish (open items, tests, syncing the place safely, dashboard settings, shutting down old servers, never rolling back past schema v3).

- 2026-12-18 · `core-systems` · Tester grants: `Core/TesterGrants` (server-only) lists one-time currency gifts by UserId, paid when the tester's data loads, audited, and marked in `Audit.TesterGrants` so each is paid once per account. First entry: 5,000 Scrap for Person 1's test account. Remove entries before launch if unwanted.

- 2026-12-18 · `core-systems` · Saved "tutorial done" flag: `Settings.TutorialDone` (default false), `CoreClient.SetTutorialDone()` and `CoreClient.IsTutorialDone()`, so the tutorial never repeats after a player finishes or skips it. No schema change. SHARED_CONTRACTS v0.8.

- 2026-12-18 · `core-systems` · Part condition, upgrades, salvage/sell, discovery rewards, deleting presets:
  - Every rolled part gets a condition from 1% to 100% that scales its stats (×0.88 to ×1.10). Most parts land mid-range. Finishes (mutations) roll as before.
  - Parts can be upgraded with Credits, up to level 10 (+3% stats per level); rarer parts cost more.
  - Parts can be salvaged for Scrap or sold for Credits, in batches of up to 50. Value scales with rarity, condition, roll quality and finish; selling refunds half the upgrade spend. Locked and equipped parts are protected.
  - Collection achievements: the first part of a line at a new rarity pays Credits once, more for rarer finds.
  - Robot presets (loadouts) can be deleted; combat re-keys robot names through `LoadoutService.OnLoadoutDeleted`.
  - Schema v3: existing parts migrate with their stats unchanged. ConfigValidator now refuses part values that would let players make money by buying and recycling parts.
  - SHARED_CONTRACTS v0.7. 264 tests passing in Studio, and 351 on a test copy merged with combat. Teammate task list for the rest of the feature list: `documentation/TEAM_TASKS_2026-12-18.md`.

- 2026-12-18 · `core-systems` · `PlayerDataService.OnReleasing(fn)`:
  - Handlers run before a leaving player's final save, while `Update` still works, so leave-time results (combat forfeits) are never lost to `PlayerRemoving` ordering.
  - Each handler runs once, has a 5 s limit, and can't block the save if it errors.
  - Combat integration review added (`documentation/reviews/`).
  - SHARED_CONTRACTS v0.6. 245 tests passing in Studio, plus 326 on a combat test copy.

- 2026-12-18 · `core-systems` · Real DataStore save test in the published place (separate `IRONCLASH_SaveTest` store, test keys deleted afterwards): 9/9 checks passed (save, load, lock, release, stale-lock takeover, lock loss, migration, newer-version refusal) and a 20-player burst with no throttling. Results are in CORE_ARCHITECTURE. Studio API access is now on for the experience.

- 2026-12-18 · `world-fight-menu` · Fight menu and map polish:
  - Fight screen (Campaign, PvP, Watch, Setup) on Person 2's `CombatNet`; nav button and G key, Fights station and arena Fight Terminal. The HUD hides while a fight is on screen.
  - Map: robot no longer inside the centre pillar; stations evenly spaced with roofs and dressing; walkways, lamp posts and props; arena seats, crowd, outer wall and lit tunnel frames; factory backdrop. Tournaments station replaced by Fights.
  - Winter set: real pine trees with ornaments and stars, gifts, snow robots, candy canes, light garlands, snow on roofs. Halloween items moved to the new layout.
  - Tested in a private copy of main + combat: 326/326 unit tests, and a level-1 fight started from the menu, won and saved.

- 2026-12-17 · `world-and-ui` · World, UI and live events:
  - WorldEventService: weather, global events and seasons; boosts go through Core's EventModifierService; `WorldState` attributes; unit tests.
  - Client UI: HUD, inventory, assembly, collection, machines with exact odds and tiered rarity reveal, events screen, settings, announcer. Runs on Person 1's CoreClient: real inventory, five-slot robots (loadouts), collection, machines with server odds.
  - Weather visuals and ambience.
  - `tools/WorldBuilder.luau`: Workshop hub, Arena, Winter and Halloween decoration sets.
  - Docs: `WORLD_UI_INTEGRATION.md`, `SEASONAL_EVENTS.md`, `PERFORMANCE.md`. Contract §13 proposed.

- 2026-12-17 · `world-and-ui` · Blender → Roblox asset pipeline doc (`documentation/BLENDER_PIPELINE.md`): naming via `ModelRef`, scale, sockets per slot, export and import steps.

- 2026-12-17 · `core-systems` · Accessibility auto-click: the `AutoClick` setting makes the server click for the player every 0.5 s (same reward math, shared rate limit with manual clicks, switches itself off after 30 min, separate `AutoClicks` stats). `CoreClient.SetAutoClick`, `ClickResult.Auto`. SHARED_CONTRACTS v0.5. 213 unit tests passing in Studio, plus a live client check.
- 2026-12-17 · `core-systems` · Offline auto-scavenge earnings: paid on join for time since the last save (60 s to 8 h, half the permanent rate; boosts and events excluded; at most once per session). `AdminService` support tools: grant/remove currency, grant components, list and restore quarantined components, read suspicion counts; every action needs a note and is saved in a new `Audit` area that clients never receive. `GrantSpecific` now refuses an unknown mutation before using up a serial number. SHARED_CONTRACTS v0.4. 198 unit tests passing in Studio.

- 2026-12-17 · `core-systems` · Core foundation: schema v2 (v1 migration; old components quarantined, never deleted), five component categories, ten rarities, mutations, variants, serials/limited editions; RNG with luck, pity and exact displayed odds (`Shared.Probability`); MachineService with PolicyService paid-random checks (fail-closed); Currency/Inventory/Loadout/Boost/EventModifier/Modifier/Settings services; server-authoritative clicking (0.12 s schedule with jitter tolerance, combo, crit, overcharge) and auto-scavenging; RemoteGuard (rate limits, payload validation, exclusive requests) with SuspicionLog; remote Definitions/Net; CoreClient for UI; startup ConfigValidator. SHARED_CONTRACTS v0.3, INTEGRATION_GUIDE, CORE_ARCHITECTURE. 173 unit tests passing in Studio, plus a live client check through real remotes.

- 2026-12-17 · `core-systems` · PlayerDataService: saves player data under `User_<UserId>` with session locking, schema versioning/migrations, autosave every 60s, save on leave and shutdown, kick instead of blank data on unsafe load, memory-only mode in Studio without API access. 48 unit tests in `tests/` (all passing in Studio).

- 2026-12-17 · `core-systems` · Project skeleton: folder structure, Rojo project (`default.project.json`), Rokit toolchain (`rokit.toml`, Rojo 7.8.0), setup script, and starter docs (README, PROJECT_RULES, SHARED_CONTRACTS draft v0.1, GAME_DESIGN outline, Studio workflow).
