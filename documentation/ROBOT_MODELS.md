# Robot models: the campaign bodies

Owner: Person 2 (Combat). **All 60 campaign robots have a modelled body**, built after the six reference sheets
(12 categories, 12 bosses). Players' own robots keep the part-built look. The original campaign looks were not
removed: they show until a body has arrived, and whenever bodies are switched off or not possible.

Pictures from the game: [1-10](../assets/robots/lineup/1-10.jpg) · [11-20](../assets/robots/lineup/11-20.jpg) ·
[21-30](../assets/robots/lineup/21-30.jpg) · [31-40](../assets/robots/lineup/31-40.jpg) ·
[41-50](../assets/robots/lineup/41-50.jpg) · [51-60](../assets/robots/lineup/51-60.jpg)

![Robots 51-60](../assets/robots/lineup/51-60.jpg)

## The setting it depends on

Bodies are built on the player's device with `EditableMesh`. Roblox only allows that while the experience has its
**mesh and image APIs switched on (Experience Settings, Security tab, owner's account)**. It has been on in the
shared game since 2026-12-22 (seen working in a playtest). If it is ever switched off, every robot shows its original look
instead; only the experience's owner can switch it on.

Check it in a playtest: the output says "EditableMesh is not accessible" while it is off. Don't check it from the command
bar or a plugin in Edit mode; those may use the API even when the game may not.

To try things away from the shared game: `rojo build default.project.json -o test.rbxl`, open, play. After a sync into a
Studio that was already open, reopen the place before running the tests: Studio keeps using the old code until then.

## How it fits together

```
tools/blender/robots/
  roster/t01...t12_*.py   each robot: which components, sizes, colours, and what only it has
  armour.py               component library: chests, shoulders, forearms, shields, legs, heads, crowns, capes, ...
  parts.py                mechanical frame inside every robot: joints, pistons, waist, fists, feet
  materials.py            finishes and paint palettes
  kit.py                  shapes, bevels, body frameworks, symmetry
  build.py                one command, no clicking
        |
        +--> src/ServerScriptService/Combat/RobotBodies/<Robot>.luau    what the game loads (about 100 KB each)
        +--> assets/robots/mesh/<Robot>.blend                           to open and look at in Blender
        +--> Shared/Combat/MeshRobots/Index.luau                        which characters have a body

server BodyLibrary --Combat_GetBody--> client MeshRobots --> RobotRig --> fights, menus, intro, cutscenes
```

A body is a few meshes fixed to each joint of the ordinary combat rig. Statistics, AI, timings, damage, abilities,
rewards, character ids and animations are untouched and never look at the meshes. Collision, touch and queries are off.

**Loading.** Nothing is sent when a player joins. A client asks for a body when it first shows that robot (the campaign
screen shows 5, a fight 1), builds it a few milliseconds per frame, and keeps the last 6 that nobody is wearing. When
the device runs out of mesh memory, unused bodies are dropped and the build is tried again.

**Switch it off:** `MeshRobots.Enabled = false` in `Shared/Combat/MeshRobots/init.luau`.

## Changing a design

1. Find the robot in `roster/` (the tracker below says which file) and edit its function. Colours are at its top.
2. Look at it, then export it (a robot takes a few seconds; `11-15` does a whole category, no name does all 60):
   ```
   blender --background --factory-startup --python tools/blender/robots/build.py -- StingerNine --preview C:/some/folder
   blender --background --factory-startup --python tools/blender/robots/build.py -- StingerNine --export
   ```
3. Run `Combat_MeshRobots_Test`.

Changing a component in `armour.py` or `parts.py` changes every robot that uses it: export all of them afterwards.
Don't edit the generated `RobotBodies` files or the `.blend` by hand; the next export overwrites them.

**A new robot:** add a function marked `@robot(level, "CharacterId")` (the id from `Characters.luau`), export it, then
run `build.py -- --index`. **Removing one:** delete the function and its `RobotBodies` file, then `--index`.
`--glb` with `--export` also writes a GLB for other programs (not kept in git: 74 MB for all).

To send robot files to Studio without touching anyone else's work: `rojo serve tools/blender/robots/studio.project.json`.

## The shared standard

| Thing | Rule |
|---|---|
| Joints | Hips > Torso > Head; Torso > UpperArm > Forearm; Hips > Thigh > Shin (L and R), the names in `RobotAnimations`. |
| Axes in Blender | 1 unit = 1 stud, faces -Y, up +Z, the robot's left is +X. Limbs are modelled once and mirrored. |
| Frameworks | `Light`, `Standard`, `Athletic`, `Heavy`, `Titan` (`FRAMES` in `armour.py`). Leg length is the same in all, so feet stay on the ground. |
| Attachment points | The joint is the origin of each piece: shoulder armour on `UpperArm`, gauntlets on `Forearm`, boots on `Shin` (sole at -1.2). |
| Mesh groups | `armour`, `metal`, `shine`, and lights `glow`, `glow2`, `glow3`. One mesh per joint and group. |
| Finishes | Painted, Brushed, Matte, Polished, Titanium, Weathered, Carbon, Rubber, Gold, Stone, Scratched. In `materials.py` and `MeshRobots.Finishes`; keep both lists equal. |
| Textures | None to download: colour, shading, grime and worn edges are baked into the vertices. |
| Budget | The build stops above 20,000 triangles; the test also wants at most 48 meshes and 150 KB. Now 9,000 to 13,300. |

The brief allowed 20,000 to 30,000 triangles for the last bosses. They stay near 12,000 on purpose: detail comes from
shape and baked shading, and every triangle uses the limited mesh memory of phones.

## Measured (Studio, desktop, 2026-12-22)

| | |
|---|---|
| Fetching and building one body | about 0.1 s in a quiet game; 24 different ones in a row took 8.6 s |
| Fight at level 10 | 60 frames a second, slowest frame 33 ms |
| 24 bodies one after another | memory grew by about 50 MB and stayed there |
| Bodies a client can hold at once | 5 to 11: all loaded meshes together may have about 60,000 to 140,000 triangles, by the free memory of the device |

**Not measured on a real phone or tablet.**

## Production tracker and QA

Checked for every robot: **M** modelled after its reference · **P** paint and finishes · **R** fits the rig, soles on the
ground · **I** in the game and fetched from the server's library · **T** passes its automated test, ran through all 47 basic moves plus its
own without errors, and was looked at in the engine standing and in one action pose.

| # | Robot | Framework | Triangles | Meshes | File | M | P | R | I | T |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | PracticeDummy | Standard | 11920 | 24 | t01_practice_dummy.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 2 | SparringUnit | Standard | 11063 | 27 | t01_training.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 3 | RustJabber | Standard | 11364 | 28 | t01_training.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 4 | BoltBruiser | Standard | 10626 | 30 | t01_training.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 5 | DrillSergeant (boss) | Heavy | 12606 | 34 | t01_training.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 6 | AlleyCat | Light | 11293 | 31 | t02_street.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 7 | ScrapBrawler | Standard | 11528 | 25 | t02_street.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 8 | PipeWrench | Heavy | 10747 | 26 | t02_street.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 9 | NeonViper | Athletic | 11529 | 31 | t02_neon_viper.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 10 | BlockBoss (boss) | Titan | 12235 | 35 | t02_block_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 11 | CircuitBreaker | Standard | 10388 | 29 | t03_arena.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 12 | Firebrand | Standard | 10904 | 30 | t03_arena.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 13 | Hammerhead | Heavy | 8994 | 30 | t03_arena.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 14 | GlassCannon | Standard | 10538 | 32 | t03_arena.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 15 | ArenaWarden (boss) | Heavy | 10547 | 33 | t03_arena.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 16 | Specter | Standard | 9849 | 31 | t04_elite.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 17 | StaticStorm | Standard | 9659 | 30 | t04_elite.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 18 | Juggernaut | Titan | 10184 | 32 | t04_elite.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 19 | Bloodline | Standard | 11321 | 31 | t04_elite.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 20 | IronRegent (boss) | Heavy | 11538 | 35 | t04_elite.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 21 | VoltageQueen | Athletic | 13284 | 36 | t05_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 22 | FoundryColossus | Titan | 10438 | 29 | t05_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 23 | InfernoEngine | Athletic | 11360 | 36 | t05_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 24 | TheWall | Titan | 10915 | 29 | t05_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 25 | OmegaBreaker (boss) | Titan | 9852 | 30 | t05_boss.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 26 | SilverFang | Athletic | 11601 | 32 | t06_champion.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 27 | TitanPrime | Titan | 10179 | 25 | t06_champion.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 28 | AegisEternal | Standard | 10501 | 32 | t06_champion.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 29 | CrimsonFury | Standard | 11878 | 31 | t06_champion.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 30 | TheChampion (boss) | Heavy | 12336 | 42 | t06_champion.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 31 | Magpie | Light | 9780 | 27 | t07_scrapyard.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 32 | Crankshaft | Heavy | 9920 | 29 | t07_scrapyard.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 33 | RustReaper | Standard | 9798 | 32 | t07_scrapyard.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 34 | TwinBarrel | Titan | 9732 | 36 | t07_scrapyard.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 35 | LadyLodestone (boss) | Heavy | 10846 | 31 | t07_scrapyard.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 36 | Tumbler | Athletic | 10265 | 30 | t08_carnival.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 37 | Strongbot | Titan | 10888 | 28 | t08_carnival.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 38 | Marionette | Light | 10519 | 27 | t08_carnival.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 39 | MadameFortune | Standard | 11396 | 32 | t08_carnival.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 40 | TheRingmaster (boss) | Heavy | 12178 | 34 | t08_carnival.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 41 | Ronin | Athletic | 11082 | 32 | t09_dynasty.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 42 | PaperCrane | Athletic | 12050 | 30 | t09_dynasty.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 43 | StoneMonk | Titan | 9982 | 35 | t09_dynasty.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 44 | LanternGeneral | Heavy | 10754 | 34 | t09_dynasty.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 45 | JadeEmperor (boss) | Heavy | 12193 | 42 | t09_dynasty.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 46 | DireWolf | Athletic | 12277 | 31 | t10_kennel.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 47 | Mantis | Light | 12320 | 35 | t10_kennel.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 48 | Kodiak | Heavy | 9266 | 30 | t10_kennel.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 49 | Hydra | Standard | 11927 | 34 | t10_kennel.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 50 | TyrantRex (boss) | Titan | 11722 | 32 | t10_kennel.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 51 | Moonwalker | Standard | 10859 | 33 | t11_space.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 52 | Pulsar | Heavy | 11315 | 40 | t11_space.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 53 | StingerNine | Athletic | 13324 | 39 | t11_space.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 54 | Comet | Standard | 10701 | 34 | t11_space.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 55 | BlackSun (boss) | Heavy | 11252 | 42 | t11_space.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 56 | Valkyrie | Standard | 12060 | 38 | t12_pantheon.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 57 | Chronos | Heavy | 12635 | 41 | t12_pantheon.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 58 | Prometheus | Titan | 8992 | 38 | t12_pantheon.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 59 | Oblivion | Heavy | 11633 | 34 | t12_pantheon.py | ✓ | ✓ | ✓ | ✓ | ✓ |
| 60 | IroncladZero (boss) | Titan | 12667 | 42 | t12_pantheon.py | ✓ | ✓ | ✓ | ✓ | ✓ |

Also checked: the whole test suite (726 tests), campaign cards, the versus intro (level 60) and real fights at levels
10, 20, 35 and 60 in a running game.

Known and accepted:
- Long coats and capes dip into the floor while their robot lies knocked down.
- A robot can show its original look for a moment the first time it appears, until its body has arrived.

## Menus: smooth, and no blocky flash (2026-12-22)

- Robots in pictures stand in a `WorldModel` inside the `ViewportFrame` and are moved with `BulkMoveTo`. Moving meshes
  straight in a `ViewportFrame` cost about 5 ms every frame; this way it costs next to nothing.
- `RobotRig.new(..., { Wait = true })` keeps a robot unseen until its body has arrived (`rig.Ready`), and `PartIcon`
  then fades it in. If no body can be had, the block-built look appears after all.
- `CombatClient` makes the page the campaign opens on ready a few seconds after joining (`MeshRobots.Preload`), and six
  unused bodies stay in memory (`MeshRobots.Keep`).
- Bodies that are loaded already are put on one per frame, not a whole page at once.

Measured in a Studio playtest of the shared game on a desktop: 60 fps while opening and changing pages, worst frame
29 ms on opening and 32 ms on changing page. Not measured on a phone.

## Memory, and tests that load bodies (2026-12-31)

- `MeshRobots.Works()` is false when robots can't wear models here at all. A device that ran out of mesh memory tries for
  a little more again after 90 seconds.
- A part refused for lack of memory isn't tried again for 10 seconds, so a test that follows shouldn't use the same part.

## Every character moves in its own way

`Shared/Combat/CharacterAnimations.luau` holds each campaign character's own stance, taunt, big punch and victory
(Tumbler juggles and trips, Chronos ticks like a clock, Moonwalker drop-kicks). They go over the shared moves in
`Characters`; walks, quick punches and knock-outs are still the shared ones. The big punch must land at 0.4 s and end at
0.8 s, and a taunt must end by 1.5 s: `Combat_CharacterAnimations_Test` checks that, and that no two are alike.

## Players' robots: the 74 parts

Every Skeleton, Systems, Neuroptics, Wiring and Shell part has its own modelled mesh, all on one shared mechanical frame.
Looks only: ids, stats, rarities, saves, hitboxes, animations and campaign robots are untouched.

```
tools/blender/robots/player/      the 74 parts, the frame and 17 growths (icicles, flames, vines, ...)
  build.py --export               all parts, about 20 s, then writes the index
        |
        +--> ServerScriptService/Combat/PartBodies/<Part>.luau     meshes: full, light, crack and patch layers
        +--> Shared/Combat/MeshRobots/PartIndex.luau               colours and anchor points of every part
Shared/PartMeshes.luau            finishes (13 variants, 11 mutations, and Standard), and which meshes a look needs
```

- Parts are fetched with `Combat_GetBody` too, by part id, and shared by all robots wearing them.
- **Finishes** recolour, change material and add cracks, blotches or growths. Edit them in `PartMeshes.luau`; no export needed.
- **Full and light models.** A full robot is about 17,000 triangles, a light one 4,000 to 5,000. Fights, the versus screen
  and big previews ask for full; small pictures and other players' companions for light.
- **When mesh memory runs short** `MeshRobots` learns this device's limit and frees, in this order: unused bodies, pictures
  out of sight, and companions in the lobby (own robot to light, then the furthest to blocks). A robot that still can't get
  its full model takes the light one, then the old block look. Judge memory only in a playtest: Edit mode allows more.
- A new part needs a model in `player/` and an export. Without one it keeps its block look.

Tests: `Combat_PartMeshes_Test` (every part and finish builds, light models, memory, fallbacks).
