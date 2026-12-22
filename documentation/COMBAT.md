# Combat Systems

Owner: Person 2 (`combat-systems`). Built on Person 1's Core (merged to `main` in tsantonii/IRONCLASH#5 and #6). The integration points are in `SHARED_CONTRACTS.md` section 14.

Fights are **automatic**. The server simulates the whole battle from both robots' stats and a server seed, and sends the result to the clients. Clients only play it back. Nothing a client sends can change who wins.

## How a battle works

1. A player starts PvE, joins a queue, or accepts a challenge (all through validated remotes).
2. `BattleService` builds both fighters from the active loadouts (`RobotService` and `RobotAssembler`) and runs `BattleEngine.Simulate` with a server seed. For best of three, it runs up to three games.
3. Players and spectators get the whole battle once (`Combat_BattleStarted`). The client's `CombatPresenter` plays it in the arena: animated robots, effects, HUD and camera.
4. When playback time is over on the server, the battle finishes. PvE progress, ranked rating and the rewards hook are applied, and `Combat_BattleFinished` is sent. Players stay busy until then, so they can't start a second fight mid-show.

## Modules

| Module | Where | What it does |
|---|---|---|
| `CombatConfig` | `ReplicatedStorage.Config` | Every balance number: stat formulas, styles, abilities, boss mechanics, PvP rating and matchmaking, presentation. |
| `CombatOpponents` | `ReplicatedStorage.Config` | The 30-level PvE ladder in 6 tiers, with parts, styles, abilities, mechanics and declared rewards. |
| `RobotAssembler` | `ServerScriptService.Combat` | Turns five rolled `ComponentInstance`s into fight stats. Also computes the power rating and the ranked normalisation. |
| `BattleEngine` | `ServerScriptService.Combat` | Deterministic 20 Hz simulation: hits, dodges, blocks, crits, stagger, combos, counters, abilities, burns, mechanics, KO and time-out. |
| `Abilities/*` | `ServerScriptService.Combat.Abilities` | One module per ability, registered by name. Adding an ability means adding a module and a config entry (and, if it should look special, a line in `CombatPresenter`). Fourteen so far. |
| `Mechanics` | `ServerScriptService.Combat` | Boss mechanics: Armored Phase, Enrage, Second Wind and Overcharged. |
| `Opponents` | `ServerScriptService.Combat` | Builds PvE fighters from `CombatOpponents` using the same component formula as player parts. |
| `Rating` | `ServerScriptService.Combat` | Elo, divisions and matchmaking compatibility, including beginner protection. |
| `RobotService` | `ServerScriptService.Combat` | The `Robots` data area: names (filtered), styles, abilities, PvE progress, PvP record. Builds the fighter for the active loadout. |
| `Leaderboard` | `ServerScriptService.Combat` | Ranked top 50 across servers (OrderedDataStore, cached), and world boards on parts tagged `RankedLeaderboard`. |
| `SavedRobots` | `ServerScriptService.Combat` | Copies of players' robots in a shared MemoryStore, found for queued players with nobody to fight. |
| `BattleService` | `ServerScriptService.Combat` | PvE, casual and ranked queues, challenges, private matches, best of three, spectating, disconnects, finishing. |
| `CombatDefinitions` | `ReplicatedStorage.Remotes` | Combat's remote declarations, merged into Core's `Remotes.Definitions`. |
| `CombatRemotes` | `ServerScriptService.Combat` | Handlers for those remotes, bound through Core's `RemoteGuard`. |
| `CombatBootstrap` | `ServerScriptService.Combat` | Wires everything to Core at startup. Stays idle (with a warning) until Core and the remote definitions exist. |
| `CombatServices` | `ServerScriptService.Combat` | Shared handles (`Robots`, `Battles`) for other server systems. |
| `MatchPlayback` | `ReplicatedStorage.Shared.Combat` | Pure timeline of a battle packet: intro, events, games, outro, late join, speed and skip. Validates packets. |
| `RobotAnimations` | `ReplicatedStorage.Shared.Combat` | **Generated** from Blender: the rig and 14 keyframed animations. |
| `RobotRig` | `ReplicatedStorage.Shared.Combat` | Builds the robot from that data, coloured by component rarity, and plays animations with crossfades. |
| `CombatEffects` | `ReplicatedStorage.Shared.Combat` | Pooled sparks, shockwaves, auras, fire, damage numbers, camera shake and sounds. |
| `CombatHUD` | `ReplicatedStorage.Shared.Combat` | Health and energy bars, ability cooldowns, timer, series pips, banners, result card, 2x button. |
| `FightMotion` | `ReplicatedStorage.Shared.Combat` | Where both robots stand at any moment of a fight: circling, stepping in for punches. Worked out from the packet, so every screen agrees. |
| `StyleService` | `ServerScriptService.Combat` | Rolling for fighting styles (`Config.StyleRolls`): exact odds, refund for repeats, guaranteed new style. |
| `CombatPresenter` | `ReplicatedStorage.Shared.Combat` | Plays a battle in the world and fires crowd and moment signals. |
| `CombatNet` | `ReplicatedStorage.Shared.Combat` | Client API for menus: `StartPve`, `JoinQueue`, `Challenge`, `Spectate`... |
| `CombatClient` | `StarterPlayerScripts.IRONCLASH.Combat` | Shows battles the server sends and challenge invitations. |

## Stats from parts

Each category drives its own part of the fight. The formulas are in `CombatConfig.Formulas`.

| Category | Stats | In the fight |
|---|---|---|
| Skeleton | Durability, Weight, Stability | Health; Weight adds health and punch but slows punches; Stability resists stagger. |
| Systems | Power, Energy | Punch damage; energy pool for abilities. |
| Neuroptics | Accuracy, Reaction, CritChance | Hit chance, evasion, critical hits. |
| Wiring | AttackSpeed, Efficiency, AbilityRate | Punch speed, energy regen and cost, ability cooldowns. |
| Shell | Armor, Resistance | Reduces punch damage, and ability damage and effects. |

Reductions and evasion have diminishing returns and caps, so no single stat wins on its own. The tests check that a balanced Rare robot can out-rate a lopsided Epic one.

### Controllers

An equipped controller raises every fight stat but Weight by 15% (Common) to 25% (the rarest). Measured effect on Power: x1.15 to x1.24 at 15%, x1.26 to x1.41 at 25%, larger on robots with better parts. Ranked normalisation is applied afterwards. `RobotService` asks `Core.ControllerService` for it; campaign opponents have none.

### Hit sparks

`HitSparks` picks one of six styles per punch, never the same twice in a row, with a random size, tilt, speed and heat. Harder hits, crits and abilities throw more and bigger sparks; blocks fewer. Reduced motion shows fewer and no light.

## Fighting styles

| Style | Plays like |
|---|---|
| Aggressor | Fast punches and combo follow-ups; takes a little more damage. |
| Heavyweight | Slow, very hard punches that stagger more. |
| Technical | Accurate and evasive, crits more, counters after dodging. |
| Defensive | Blocks for reduced damage and counters after blocking; hits a bit softer. |
| Berserker | Gets stronger and faster as its health drops. |

## Abilities

A robot has the abilities its parts bring (`CombatConfig.PartAbilities`): one from its Systems part, one from its Neuroptics part, and a passive that is always on from its Wiring part. Every one of those parts has its own; shells and skeletons have none. Players don't pick them anywhere else.

All abilities have energy costs, cooldowns (scaled by Wiring) and server-side effects. Their colours, sounds and HUD entries come from `CombatConfig.Abilities`.

Overdrive (faster punches), Titan Punch (huge staggering blow), EMP Burst (disables enemy abilities and drains their energy), Reinforced Guard (halves damage taken), Adrenaline Surge (once per battle, at low health: heal and power up), Counterstrike (strike back after a dodge or block), Inferno Drive (spends all energy for a burning hit), Critical Protocol (more and bigger crits). The rest are described in `CombatConfig.Abilities`, the nine passives in `CombatConfig.Passives` (logic: `Combat.Passives`).

## PvE

There are 60 levels in 12 tiers, from Training Bots to The Pantheon. Every opponent is a character with its own gear, moves and line (`Shared.Combat.Characters`, `RobotGear`; animations from `tools/blender/combat_rig.py`). Each opponent is built from the same five-part model as players, with its own style, abilities and colour. Every fifth level and the whole Boss tier are bosses. Bosses get more health, a 60-second limit, a bigger rig and entrance, and mechanics such as Enrage, Second Wind and Armored Phase. A level unlocks after the previous one is cleared. Rewards are **declared** in the config and passed to the rewards hook. Combat grants nothing itself.

## PvP

- **Casual and Ranked queues.** Matching uses robot power (casual) or rating (ranked), and the allowed gap widens the longer players wait.
- **Ranked** normalises both robots' stats toward a common power, so skill (style, abilities, build balance) matters more than gear. Elo uses faster K for new players, with divisions Bronze to Champion.
- **Beginner protection.** New players are never matched against robots much stronger than theirs, however long they wait.
- **Challenges.** Best of 1 or 3, optionally **private** (hidden from spectators), and they expire after 30 seconds.
- **Saved robots.** If nobody suitable is in the queue after 15 seconds, you fight a saved copy of another player's robot, chosen with the same fairness rules (rating window, power ratio, beginner protection). A copy is saved when someone joins the PvP queue, at most once a minute. Copies are shared by every server through a MemoryStore sorted map, and expire after 7 days. You never get your own robot, and the robot you fought last time is picked only if nothing else fits. Only the live player gets a result: in ranked, the copy's owner keeps their rating. If MemoryStore is down, this server's own copies are used for 5 minutes. The HUD marks the robot "(saved)", and the result card names its owner.
- **Ranked leaderboard.** The top 50 players by rating across every server. Ratings are written to an OrderedDataStore (`CombatRanked_v1`) when a ranked game ends, and when a player who has played ranked joins. Writes are batched once a minute, and the top list is read back and cached every minute, so `Combat_GetLeaderboard` never touches DataStores. Studio test players are never written. Any part tagged `RankedLeaderboard` shows the top 10 on a board (choose the face with the `LeaderboardFace` attribute; Front by default).
- **Spectating.** Live public battles can be listed and joined mid-fight, up to 30 spectators each.
- **Disconnects.** Leaving a PvP battle forfeits it, even when you were winning, and the loss is recorded. Leaving PvE cancels with no progress.

## Animations (Blender)

The robots are animated in Blender and exported as keyframe data, so no animation assets need uploading.

- `tools/blender/combat_rig.py` builds the robot rig (11 jointed parts plus armour and glow pieces, each showing a component category) and keys 14 animations: Idle, Walk, Jab, Cross, Heavy, Titan, Dodge, Block, Hit, Stagger, KO, Victory, Defeat and Charge.
- `tools/blender/export_combat_animations.py` converts Blender's axes (Z up) to Roblox's (Y up) and writes `RobotAnimations.luau`.
- To change an animation: run the rig script in Blender, edit the poses, run the exporter (set `IRONCLASH_REPO` to the repo folder), and commit the regenerated module. `Combat_Visuals_Test` checks the exported data.

The presenter reads ahead in the battle log, so each punch winds up before its impact frame lands.

## Tests

`tests/Cases/Combat/*` has 121 tests using `tests/CombatTestKit.luau` (fake Core services, a controllable clock and seeds). They cover:

- every category's stat, the caps, and invalid input;
- determinism, fairness, every style, every ability and every mechanic;
- time-outs and draws, world modifiers, and speed;
- the PvE ladder, tiers, boss durations and difficulty curve;
- rating, divisions and beginner protection;
- robot names, styles, abilities and data repair;
- PvE locks and progress, queues, ranked, challenges, best of three, spectating, disconnects, a failing rewards hook, and 200 players matched at once;
- playback;
- the Blender rig data.

They run with Person 1's runner alongside the Core tests: in Studio Play, on the server, run `require(game.ServerStorage.UnitTest.RunUnitTest)()`, or pass `"Combat"` to run only these.

Last run: **300/300 passed** (Core's 213 and combat's 87). A boss fight simulates in about 0.4 ms, and 500 fights take under a second.

**End to end on the real Core**, in a Studio playtest:
- With an empty loadout, the robot is refused.
- The player was given five real Epic parts through `AdminService` and equipped them with `LoadoutService`.
- From the client, through `CombatNet` and the real remotes: a locked level is refused; a forged style is rejected by `RemoteGuard`; the profile loads; abilities save; the PvE fight starts; and a second start is refused as `Busy`.
- The fight played in the world with the HUD and result card.
- The server then saved `Pve.Cleared = 1` in the real `Robots` data and called the rewards hook with the declared rewards.

## Arena and camera

- Fights happen at Person 3's arena: the nearest `RedCorner` / `BlueCorner` markers (`ArenaMarker` attribute). Without markers, the fight happens in front of the player.
- The fight camera stops in front of anything solid between it and the robots, and stays above the floor the robots stand on, so on a raised ring it is always inside the ropes. Tune it with `CameraDistance`, `CameraHeight`, `CameraMargin` and `CameraMinDistance` in `CombatConfig.Presentation`.
- While a fight plays, the arena's giant screens (`ArenaScreen` attribute) show the matchup on that player's screen, and go back to their own text afterwards.
## Rings, fight screens and the tutorial fight

- **Rings.** Person 3 tags each ring `Model` `CombatRing` and gives it a number attribute `RingId`; its `RedCorner` / `BlueCorner` markers go inside it. Each new battle takes the lowest free ring and plays there, so one player's fight never takes over another ring. Walking within 35 studs of a ring (`CombatConfig.Rings.WatchRadius`, or the ring's own `WatchRadius` attribute) while a public fight is on there spectates it; walking away gives the normal camera back. A player in their own fight is never pulled away.
- **Fight screens.** `Shared.Combat.BattleFeed` keeps the server's live public fights on every client. A TV calls `BattleFeed.GetLive()` when it redraws and gets both robots' names, owners and health, the game and phase, and the winner (kept for 8 s after the end). The server sends each fight once when it starts and once when it ends; health is replayed from the fight log, so redrawing costs no network traffic.
- **Tutorial fight.** `CombatNet.StartTutorial()` starts a private fight against a Training Dummy (PvE level 1's robot, renamed, hitting at 30%). The server simulates it until the player wins in about 20 s (12 to 28 s), so it is always won. Empty slots borrow level 1's parts, so a player with one crafted part can fight. It gives no progress, rating or rewards. When it finishes, combat's client calls `CoreClient.SetTutorialDone()`.
- **Tournaments.** `BattleService:StartTournamentMatch(a, b, { BestOf = 1 | 3 })` starts Person 4's tournament fights: ranked stat normalisation, no rating change, both players leave the queue, and anyone can watch.
- **Deleted presets.** Deleting preset 2 moves preset 3's robot name and style to 2 (`RobotService:OnLoadoutDeleted`, hooked to `LoadoutService.OnLoadoutDeleted`).

## Comfort settings

Combat follows two of Core's existing settings (`Config.Settings`, on Person 3's Settings screen), read when each fight starts:

- **ReducedMotion:** no camera shake, no slow motion on knockouts and big hits, and no pop-in on the big banner text.
- **SoundEffects** off: combat plays no sounds.

## Known limitations

- Sound ids are empty, so everything is silent until Person 3 fills `CombatConfig.Presentation.Sounds` and `CombatConfig.AbilitySounds`.
- Robots are placeholder block models in each component's rarity colours. Person 3's final part models can replace the boxes in `RobotRig`; joints and animations stay the same.
- Rewards are only declared. Nothing is granted until Person 4 connects `CombatServices.Battles:SetOnFinished`.
- Fight length is on target: a player with parts as good as a Training bot's wins about 92% of those fights, in 10 s on average. Stronger players finish faster.
- The HUD and challenge prompt are functional but basic. Person 3 owns the final UI style and can restyle them freely. There is no menu yet for starting fights; menus call `CombatNet`.
- PvP was played by two real clients in a Studio "Server & Clients" test: casual and ranked queues, a best-of-three challenge, spectating a live fight, and leaving mid-fight (the other player wins by forfeit). Not yet tried on a live server with real accounts.
- `PlayerDataService.WaitForData` returns nil if called before a player's data has started loading. Combat only reads data from player requests and on `OnLoaded`, so it never hits this, but new callers should know.