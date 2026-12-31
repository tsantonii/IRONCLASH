# Fight animations

Owner: Person 2 (Combat). Everything here is for show and runs on each player's own machine. The server still decides
every blow and result, and sends them when it always did.

## What was wrong (audit)

- Poses were joined by the same easing on every joint, so a robot moved as one block and stopped at each key.
- A punch came from the arm; hips and chest hardly turned, and the fist stopped short of the other robot.
- Every hit played the same flinch, whichever way it came from. Moves cut back to the guard between blows.
- One knock-out and one victory for nearly everyone; the camera only shook.

## What there is now

| Layer | Where | What it does |
|---|---|---|
| Moves | `tools/blender/combat/*.py` -> `FightAnimations` | 62 clips: 24 fight moves, 20 knock-outs, 18 victories |
| Motion | `RobotMotion`, `RobotRig` | curves through the poses, joints that lead and trail, momentum between moves, springs, planted feet, head tracking, weight by build |
| Reactions | `RobotRig:Push`, `CombatPresenter:_impact` | the struck part gives, the way the fist was going, from where it really landed |
| Finishes | `FightChoreography`, `BossScenes` | the fall follows from the last blow; all 12 bosses have their own knock-out and victory with light, sound and camera |
| Feet | `MeshRobots.Boot`, `RobotMotion:Gait`, `:Feet` | boots are cut from their shins and turn at the ankle; the walk and run are locked to the ground covered |
| Damage | `FightDamage`, `tools/blender/robots/player/damage.py` | dents, torn plates, open machinery, cut cables, leaks, sparks, smoke; whole again every game |
| Dances | `CosmeticAnimations` | same beat, feet planted (robots and players); hips, weight and head move with them, holds lock and pulse |

## Times that must not move

| Move | Lands at | Length |
|---|---|---|
| Jab | 0.133 s | 0.367 s |
| Cross | 0.167 s | 0.4 s |
| Heavy | 0.4 s | 0.733 s |
| Titan | 0.533 s | 1.0 s |
| Dodge / Block / Hit / Stagger | | 0.467 / 0.433 / 0.3 / 0.6 s |

After the last blow: 2.45 s until the winner starts to celebrate (the loser is still settling), then 4 s, inside the
server's `OutroSeconds` of 6.4. `Combat_FightMoves_Test` checks all of this.

## Damage by health

| Health | What shows |
|---|---|
| 86 % | cracks in a shoulder |
| 75 % (light) | a dent in the chest, a star in the visor |
| 62 % | a dented thigh, a cracked belly plate |
| 50 % | the shoulder is torn open; splinters |
| 40 % (heavy) | the dent in the chest becomes a hole with a glowing coil; a cable hangs out, sparking |
| 30 % | the piston of one leg lies bare, oil runs down |
| 20 % | gashes in head and forearm, smoke, flickering lights |
| 10 % (critical) | the chest is wide open with the drive showing, a second cable, dripping oil, arcs |

A wound takes the paint of the plate it sits on and the robot's own light. Frozen armour also shatters. The 15 small models
(28 to 935 triangles) are loaded once and shared by all robots; at most 14 splinters per robot are in play. Until they
have loaded, plain parts stand in. To change one: edit `damage.py`, then
`blender -b --factory-startup --python tools/blender/robots/player/build.py -- Extra_NAME --export --index`.

## Walking

One step is one count: a foot comes down flat, stays on its spot while the body passes over it, rolls onto its toe and is
carried forward. Up to 12 studs a second there is always a foot on the floor; faster than that a stride must have a gap,
so both boots skim the floor instead of flying (under 0.15 studs at the hub's 18).

## Nothing goes through anything else

The moves were made on a plain rig; big armour needs more room. `RobotClearance` reads the shape of every model off its own
triangles while `MeshRobots` builds it, and `RobotRig` asks it every frame:

- An arm that would be in the chest or the head gives way, through a spring that never swings past.
- A robot whose lowest point would be under the floor is put up. Boots that `RobotMotion` plants take care of themselves.
- Feet stay where they were put until they step. Moves whose feet should glide are listed in `SLIDES` in `RobotRig`.
- Companions (`World/CompanionWalk`) gather speed and turn gently, walk beside their player, and keep off the welding
  stations (`Workspace.IRONCLASH_World.WeldSlots`).

`tests/ModelProbe.luau` measures overlaps, floor and jumps for any robot and move; `Models_Clean_Test` holds the limits.
Still imperfect: long capes and coats go into the floor when their robot lies down, and the fastest moves of the widest
robots may touch for a moment.

## Settings

Reduce effects: no shake, kicks, flashes, colour changes or flicker, and fewer particles. Camera shake: off, low or full.

## Changing a move

1. Edit the poses in `tools/blender/combat/moves.py` or `finishes.py`.
2. `blender -b --factory-startup --python sheets.py -- NAME` draws it frame by frame; judge it with `REVIEW.md`.
3. `blender -b --factory-startup --python export.py` writes `FightAnimations.luau` and `robot_fight_moves.blend`.

The first pass was reviewed in three rounds by three independent critics until every clip scored 8 or more. They judged
still frames of a block robot, so the last word belongs to a playtest.
