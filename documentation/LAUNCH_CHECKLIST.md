# Launch checklist

Owner: Person 1 (Core). Go through it top to bottom before every public publish, not only the first. Tick items in a copy (or in the PR that ships the release), not in this file.

Status at the time of writing (2026-12-18): **not ready to publish.** Open items are marked **[OPEN]**.

## 1. Code is finished and merged

- [ ] Every teammate's work for this release is merged into `main`. Nothing that should ship is only on a branch or only in the place.
- [x] Combat handles deleted presets: `LoadoutService.OnLoadoutDeleted` re-keys combat's `Robots` names and styles (Person 2, done; `RobotService:OnLoadoutDeleted`).
- [ ] **[OPEN]** Decide whether `Cores` can be bought with Robux and set `Config.Currencies` to match (Person 4). Paid-random rules (`PaidRandomPolicy`) restrict CoreVault in some regions only if it can.
- [ ] Tester grants: delete the entries in `src/ServerScriptService/Core/TesterGrants.luau` you don't want in the live game (currently 5,000 Scrap for drslater2000). Grants already paid stay paid.
- [ ] Seasonal content has end dates (Christmas decorations remove themselves; Person 3).
- [ ] CHANGELOG and SHARED_CONTRACTS describe what is shipping.

- [ ] Sounds: upload the five files in `assets/audio` as the owner of the game and paste their ids in `src/ReplicatedStorage/Config/Sounds.luau`. Until then the music and crowd use free Creator Store tracks (ids in the same file; check they play in the published game) and effects are stand-ins.

## 2. Tests pass on `main`

- [ ] Build `main` (`rojo build default.project.json -o <file>.rbxlx`), open it in Studio, press Play, and run `require(game.ServerStorage.UnitTest.RunUnitTest)(nil, 15)` on the server. Every test must pass (570 at the time of writing).
- [ ] The output shows no `[Core] Config is invalid` error. `ConfigValidator` refuses to start Core with bad config (including part prices that would let players make money by recycling parts).
- [ ] Play as a normal player: weld at your station for Scrap, upgrade the station, open a machine, equip a part, upgrade, salvage, sell, delete a preset, fight once. Watch the output for errors.
- [ ] **[OPEN]** Session lock on two real servers: join one account on two live test servers at the same time and confirm the second one is kicked instead of loading a second copy of the data. (Only simulated so far; see CORE_ARCHITECTURE "Known risks".)

## 3. Get `main` into the place

- [ ] **Compare before syncing.** Person 2 live-syncs work into the shared place with Rojo. Check every script in the place against `main` first. A script that's in the place but not in `main`, or that's newer there, is unpushed work: get it pushed and merged before syncing, or the sync deletes it.
- [ ] Sync `main` (STUDIO_WORKFLOW "Getting `main` into the shared place"), disconnect Rojo, then check again that the place matches `main`.
- [ ] Press Play in the place once: no errors in the output, and Core and combat remotes exist (`ReplicatedStorage.IRONCLASH_Remotes`).

## 4. Experience settings (Creator Dashboard)

- [ ] Max Players = **10** (one player per ring).
- [ ] The experience is published by the account that owns it (currently Roblox user 1721032159, not drslater2000).
- [ ] Maturity / content questionnaire is filled in, so the experience can be made public.
- [ ] Name, description, icon and thumbnails are set.
- [ ] Studio access to API services can stay on: Studio uses its own stores (`PlayerData_Studio`, `Serials_Studio`), never the live ones.

## 5. Publish

- [ ] Publish the place.
- [ ] **Right after publishing, shut down all old servers** (in the place's server options in the Creator Dashboard or Studio: restart servers for the update, or shut down all servers). Older code can't read newer saves: a player whose data was saved by the new version and lands on an old server is asked to rejoin.
- [ ] **Never roll back to a version older than schema v3** (anything before PR #9, 2026-12-18) once players have played on v3. Those versions refuse v3 saves, so every returning player would be kicked. Roll back only to a version that has the same or a newer schema, or fix forward.

## 6. After publishing

- [ ] Join a live server: earn some Scrap, leave, rejoin, and check it's still there.
- [ ] Open the Developer Console (F9) → Server: no `[Core]` or combat errors, no DataStore throttling warnings.
- [ ] Fight in PvP and hit a few timing circles: the robot speeds up, and both players see the same fight.
- [ ] Do the two-server session lock check from section 2 if it wasn't done on a test server.
- [ ] Watch the first hour: server errors, players being kicked for data, unexpected currency jumps (admin actions and tester grants are in each player's audit log and the server log).

## Live data stores (for reference)

| Store | What | Used from |
|---|---|---|
| `PlayerData` | Player saves (`User_<UserId>`) | Live servers only |
| `PlayerData_Studio` | Player saves while testing in Studio | Studio only |
| `Serials` / `Serials_Studio` | Serial numbers for serialized items | Live / Studio |
| `CombatSavedRobots_v2` | Saved robots for the PvP queue (MemoryStore, expires after 7 days) | Combat |

Never point tests at `PlayerData`. Test stores (like `IRONCLASH_SaveTest`) use made-up negative UserIds and are cleaned up afterwards.
