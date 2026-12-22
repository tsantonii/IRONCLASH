# Robot models: the mesh pipeline

Owner: Person 2 (Combat). Prototype: **Practice Dummy (#1), Neon Viper (#9), Block Boss (#10)**. The other 57 campaign
robots still use the block-built look, and nothing of the original models was removed.

![The three prototypes](../assets/robots/mesh/preview.png)

## How it fits together

```
tools/blender/robots/<robot>.py     what makes this robot itself (armour, head, colours)
        + parts.py                  interchangeable mechanical components
        + kit.py                    shapes, bevels, paint, body templates
             | build.py  (Blender, no clicking)
             v
Shared/Combat/MeshRobots/<Robot>.luau     packed meshes the game loads
assets/robots/mesh/<Robot>.blend, .glb    the same robot to look at or edit elsewhere
             |
             v
RobotRig  ->  every animation, fight, menu and cutscene
```

A body is a few meshes fixed to each joint of the ordinary combat rig. Animations, moves, timings, robot statistics and
fight results are untouched: they never look at the meshes. Fights are decided by numbers on the server, so there
are no physical hitboxes to keep in step; every mesh has collision, touch and queries off.

**Turn it off:** `MeshRobots.Enabled = false` in `Shared/Combat/MeshRobots/init.luau` gives every robot its original look.

## The shared standard

| Thing | Rule |
|---|---|
| Joints | Hips > Torso > Head; Torso > UpperArm > Forearm; Hips > Thigh > Shin (L and R). Same names as `RobotAnimations`. |
| Axes in Blender | 1 unit = 1 stud, faces -Y, up +Z, the robot's left is +X. Limbs are modelled once, for the left. |
| Body templates | `Light`, `Middle`, `Heavy` in `kit.py`: shoulder, hip and head positions. Leg lengths never change, so feet stay on the ground. |
| Attachment points | The joint itself is the origin of every piece: shoulder armour goes on `UpperArm`, gauntlets on `Forearm`, boots on `Shin` (sole at -1.2). |
| Materials | Four groups, one mesh each per joint: `armour`, `metal`, `glow` (main light), `glow2` (second light). Colour, shading, grime and worn edges are baked into the vertices, so there are no textures to download. |
| Lights | `glow` and `glow2` are Neon and coloured by the game, so `RobotRig:SetGlow` still works. |
| Budget | At most 14,000 triangles and 44 meshes a robot (build and tests both check). Faces nothing can see are removed automatically. |

Interchangeable components in `parts.py`: torso frame, back unit, hips, upper arm, forearm, fist, thigh, shin, boot, pauldron.
Each takes sizes, so one part looks different on different bodies.

## Making the next robot

1. Copy the closest robot file (light: `neon_viper.py`, middle: `practice_dummy.py`, heavy: `block_boss.py`). Its name must be the character id in `Characters.luau`.
2. Change the paint, then the head, chest and forearms first: those carry the identity. Give it a silhouette no other robot has.
3. Add it to `ROBOTS` in `build.py`.
4. Look at it, then export:
   ```
   blender --background --factory-startup --python tools/blender/robots/build.py -- MyRobot --preview C:/some/folder
   blender --background --factory-startup --python tools/blender/robots/build.py -- MyRobot --export
   ```
5. Send it to Studio with `rojo serve tools/blender/robots/studio.project.json`. That project holds only the robot files, so it can't overwrite anyone's other work in Studio.
6. Run `Combat_MeshRobots_Test`.

## Measured (12 robots on screen, Studio, desktop)

| | Block-built | Modelled |
|---|---|---|
| Parts per robot | 111 | 41 |
| Animation time per robot and frame | 0.10 ms | 0.05 ms |
| Time to make one | 1.1 ms | 0.7 ms |
| Extra draw calls per robot | | about 4 to 7 |
| Extra triangles drawn per robot | | about 4,000 |

Loading a body the first time takes about 0.1 s, spread over several frames. Not measured on a phone yet.

## Before publishing

The meshes are built on each player's device from the packed data (`EditableMesh`). In a **published** game Roblox only
allows that when the experience may use its mesh and image APIs (Experience Settings, Security tab, owner's account).
**On 2026-12-22 this was still off in the shared game, so it shows the original robots there**; the output says "EditableMesh is
not accessible". The modelled ones were tested in a local copy: `rojo build default.project.json -o test.rbxl`, open, play. Roblox also limits how many such meshes a device may hold: fixed-size ones (what we use) are cheap, 150
fitted without reaching the limit, but 60 robots would need about 1,800. So **before going past a handful of robots, upload
the GLB files as Roblox assets** and have `MeshRobots` clone those instead; everything else stays the same.
