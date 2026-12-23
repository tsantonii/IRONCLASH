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
| Damage | `FightDamage` | scratches, torn armour, splinters, sparks, smoke, flicker, arcs; whole again every game |
| Dances | `CosmeticAnimations` | same poses, same beat; hips, weight and head move with them, holds lock and pulse |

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

86 % and 62 % scratches; 74, 50, 40, 30, 20 and 10 % a piece of armour breaks off and leaves a hole. Below 49 % the holes
spark, below 24 % they smoke and the lights flicker, at 10 % electricity jumps over the armour. No meshes are made for it,
and at most 14 splinters per robot are in play.

## Settings

Reduce effects: no shake, kicks, flashes, colour changes or flicker, and fewer particles. Camera shake: off, low or full.

## Changing a move

1. Edit the poses in `tools/blender/combat/moves.py` or `finishes.py`.
2. `blender -b --factory-startup --python sheets.py -- NAME` draws it frame by frame; judge it with `REVIEW.md`.
3. `blender -b --factory-startup --python export.py` writes `FightAnimations.luau` and `robot_fight_moves.blend`.

The first pass was reviewed in three rounds by three independent critics until every clip scored 8 or more. They judged
still frames of a block robot, so the last word belongs to a playtest.
