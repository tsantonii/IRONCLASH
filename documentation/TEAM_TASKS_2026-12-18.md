# Team tasks from the 2026-12-18 feature list

Person 1 (Core) sorted the owner's feature list by who owns each piece (`SHARED_CONTRACTS.md` section 1).

- **Core work: done.** Condition, upgrades, salvage, sell, discovery rewards and deleting presets are built, tested and in contracts v0.7.
- **Everything else** is listed below for its owner, with the Core calls to use. Nobody's code was changed for these tasks.

## Art direction for all of it

The game takes inspiration from gritty robot boxing: underground arenas, spotlights cutting through haze, ropes and steel cages, and heavy battle-worn robots with scratched paint and exposed pistons. Loud crowds, scoreboards and big screens.

- **Do:** keep our robots original. They're built from our five-part system, with our own names, silhouettes and colours. Use the mood, lighting and materials.
- **Don't:** copy characters, robot designs, names, logos or music from any film or game.

## Core: done (Person 1, contracts v0.7)

| Feature | What exists now | Use it from |
|---|---|---|
| Delete robot presets | `LoadoutService.DeleteLoadout`, `Core_DeleteLoadout` | `CoreClient.DeleteLoadout(index)` |
| Condition 1–100% on every rolled part | `Condition` on every part; it scales stats ×0.88 to ×1.10. Finishes (mutations) still roll. | `component.Condition`, `PartMath.conditionLabel(c)` |
| Upgrade parts with Credits | +3% stats per level, max 10; rarer parts cost more | `CoreClient.UpgradeComponent(uid)`, `PartMath.upgradeCost(rarity, level)` |
| Salvage for Scrap, sell for Credits | Batches of up to 50; value by rarity, condition, roll quality and finish | `CoreClient.SalvageComponents({uid})`, `CoreClient.SellComponents({uid})`, `PartMath.salvageValue(c)`, `PartMath.sellValue(c)` |
| Collection achievements | First part of a line at a new rarity pays Credits once, scaled by rarity | `OpenMachine` reply `DiscoveryReward`; `Collection.Discovered[def].Rarities`; `PartMath.discoveryReward(rarity)` |

## Person 2: Combat

1. **Re-key robots when a preset is deleted (required before merging main).** Robots are keyed by loadout index, so deleting preset 2 must move preset 3's name and style to key 2. Add this to `CombatBootstrap`:
   ```lua
   LoadoutService.OnLoadoutDeleted(function(player, deleted)
   	robots:OnLoadoutDeleted(player, deleted) -- in one non-yielding PlayerDataService.Update on "Robots":
   	-- drop Robots[tostring(deleted)], then move each key k > deleted to k - 1
   end)
   ```
   Without it, deleting a middle preset shows the wrong name and style on the presets after it.
2. **Leave-time losses and the robot-name filter** (from the combat review, still open): add the `PlayerDataService.OnReleasing` line, and filter names outside `Update`.
3. **Spectating any fight in the server.** A player who walks up to another ring watches that fight, with a camera angle for that ring. Leaving the area returns the normal camera. Person 3 places the rings and tags them, so agree on a ring id.
4. **Fight screens.** Send the battle feed that Person 3's TVs and billboards show: the current fights in the server, both robot names, owners, health and the winner. One message per battle event is enough; the screens can reuse the playback code.
5. **Tutorial fight.** A guaranteed, short, easy first PvE fight (about 20 seconds) that Person 3's tutorial can start, and that marks the tutorial step done.
6. **Upgraded stats need no combat change.** `Stats` already includes condition and upgrades, and the largest possible stat is about 1,130 (Secret Apex frame, best roll, condition and finish, level 10), under `MaxStatValue` 5,000.

## Person 3: World, UI, assets

**Built by Person 1 on 2026-12-20 (`core-systems`), at the owner's request.** Everything below is in
the code; see `documentation/WORLD_UI_INTEGRATION.md` for how it fits together. Still to do by hand:
set Max Players to 10 on the Creator Dashboard (item 2). Person 3: please review the screens and the
map, and change anything you want; it's your area.

### Map
1. **Make it compact, in one area.** Remove the bridge between the ring and the hub; everything sits on one connected floor that is easy to walk around.
2. **Ten rings around the edge, one per player.** Set the server size to 10 (Creator Dashboard → the place → Max Players; Person 1 or the owner can do it). Each ring is its own fight space, so one player's fight never takes over the whole screen.
3. **Rings are for watching only.** Players can walk up to the ropes and spectate, but can't jump in (invisible walls or `CanCollide` blockers above the ropes).
4. **No overlapping parts.** Nothing should sit inside anything else, including spectator robots. Add a check to `WorldBuilder` that reports overlapping bounding boxes.
5. **More detail.** Use the gritty arena look: cables, floodlights, scoreboards, crates, oil stains, vents and steam.
6. **TVs and billboards** showing the fights happening in the server, fed by Person 2.

### Weather and events
7. Show each weather on the map and in the HUD with its boost. Clear Skies already exists in `Config.World.Weather`. Boosts must keep going through `EventModifierService` (contracts section 13).

### Christmas event
8. **More Christmas decoration.** Add more to the Christmas set. It must be removed automatically when the season ends; `DecorationService` already does this per season, so add the new pieces to that set.
9. **A giant Christmas tree near the middle**, where players collect a themed daily reward. The tree and its prompt are Person 3's; the reward is Person 4's (below).

### Spectator robots
10. Change them a little, nothing drastic. They jump and cheer during fights and never overlap each other. Their animations should be smooth (tweened, eased, with staggered timing so they don't move in lockstep).

### UI
11. **Simpler, easier navigation.** Use fewer buttons and bigger targets, keep every screen one tap from the HUD, and keep the same close button everywhere.
12. **Rename Machines to Craft:** the HUD button, the screen title and the station sign. Don't rename the remotes or pool ids; they are saved-data ids.
13. **Merge Robots and Inventory into one screen.** Parts list on one side, the robot preset and its five slots on the other. The merged screen also needs:
    - Preset tabs with **Delete** (a confirm pop-up; disabled when only one preset is left).
    - On each part: condition shown as a % with its label (`PartMath.conditionLabel`), the level, and **Upgrade** (showing `PartMath.upgradeCost`, hidden at max level).
    - **Salvage** and **Sell** for selected parts, with the total from `PartMath` before confirming. Leave out locked and equipped parts, and ask for an extra confirmation for Mythic-or-better or serialized parts.
14. **Collection:** show achievements per part line and rarity (earned, or the Credits still available) and a pop-up when `DiscoveryReward > 0`.

### Tutorial
15. A short, fast tutorial with a **Skip tutorial** button on every step:
    1. Click for Scrap.
    2. Craft one part.
    3. Equip it.
    4. The first fight (Person 2's tutorial fight).

    Start it only after `player.Presence == Connected` (contracts section 10). Core now saves the "tutorial done" flag: show the tutorial when `CoreClient.IsTutorialDone()` is false, and call `CoreClient.SetTutorialDone()` when the player finishes or skips it.

### Movement
16. **A little faster walking, plus sprint.** Raise the base walk speed a little (16 → about 18). Sprint on Shift (about 26) and a toggle sprint button on mobile. Movement is client-side (`StarterCharacterScripts`), so keep a server check that `WalkSpeed` stays within limits.

### Polish
17. Smooth, polished animation everywhere: screen transitions, button presses, the reveal, the spectators and the tree.

## Person 4: Economy and progression

1. **Daily rewards at the Christmas tree.** *Server side built by Person 1 for you (branch `progression-daily-rewards`): `Progression/DailyRewardService`, `Config.DailyRewards`, `Shared.DailyRewardsClient`.* One claim per UTC day, a 7-day streak that resets after a missed day, and a themed set per season (`WinterAdvent` during Winter). It's yours now: tune the rewards in `Config.DailyRewards`. Person 3 still builds the tree, its prompt and the calendar UI.
2. **Tune the part economy numbers** in `Config.PartEconomy` if you want different values. `ConfigValidator` blocks any change that would let players profit from buying and recycling parts.
3. Confirm whether `Cores` is bought with Robux (still open from contracts section 12.2).
