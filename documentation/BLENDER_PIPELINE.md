# Blender → Roblox asset pipeline

Owner: Person 3. Use these rules for every model, so component parts fit together and Person 2's assembly code can rely on them. Slot names follow Person 2's proposal in `SHARED_CONTRACTS.md` §8 (`Head`, `Torso`, `Arms`, `Legs`); update this doc if those change.

## Folders
| Folder | Contents |
|---|---|
| `assets/blender/` | Shared `.blend` source files: scenes, kitbash libraries |
| `assets/robots/` | Full-robot showcase and reference models |
| `assets/components/<Slot>/` | One `.blend` and one exported `.fbx` per component, e.g. `components/Arms/ArmsHydraulicMk1.fbx` |
| `assets/arenas/` | Arena and Workshop set pieces |
| `assets/effects/` | Textures and flipbooks for VFX |
| `assets/audio/` | Sound sources, plus `SOUNDS.md` with each sound's license and source |

## Naming
- `PascalCase`, no spaces: `ArmsHydraulicMk1`, `TorsoTitanRare`.
- **A component's file name and Roblox Model name equal its `ModelRef` in Config.** Usually that is the same as its `DefinitionId`; skins or recolors may share one model.
- Name each mesh object in Blender the same as the file. Roblox uses those names.

## Blender scene setup
- Units: Metric, Unit Scale **1.0**. For convenience, 1 Blender metre ≈ 1 Roblox stud. Verify the real size on import.
- Forward axis: **-Y** in Blender, so the robot faces the camera in Front view.
- Put the origin at the attachment point (for example, a shoulder joint for an arm), not at the center of the mesh.
- Apply all transforms (Ctrl+A → All Transforms) before exporting.

## Attachment points (proposed, confirm with Person 2)
Mark sockets with **empties** named exactly as below. The Roblox importer turns them into Attachments.

| Slot | Attachments it has |
|---|---|
| Torso | `NeckSocket`, `LeftShoulderSocket`, `RightShoulderSocket`, `HipSocket` |
| Head | `NeckPlug` |
| Arms (one component, both arms) | `LeftShoulderPlug`, `RightShoulderPlug`, `LeftFistTip`, `RightFistTip` (fist tips are used for hit effects) |
| Legs | `HipPlug` |

## Roblox limits
- **Under 20,000 triangles per mesh.** Aim for **1,000–5,000 per component**, because many robots are on screen in the arena.
- Keep it to **one material per mesh** where possible. Use SurfaceAppearance (PBR) for hero parts and plain colors for the rest.
- Textures: 1024×1024 max for components, power-of-two sizes.

## Export (FBX)
File → Export → FBX with:
- Limit to: **Selected Objects**
- Object types: Mesh and Empty (plus Armature only if the model is rigged)
- Apply Scalings: **FBX All**
- Forward: **-Z Forward**, Up: **Y Up**
- Apply Modifiers: on

## Import into Roblox Studio
1. Use the 3D Importer: Home → Import 3D, then pick the `.fbx`.
2. Check the scale against a standard 5-stud character, and the Attachment names.
3. Group the result as a Model named with its `ModelRef`.
4. Put it in your dev place under `ReplicatedStorage.Assets.Components.<ModelRef>`. Rojo leaves this hand-placed folder alone (`$ignoreUnknownInstances`).
5. Right-click the model → Save to File → `.rbxm` next to the `.blend`, so the imported version is backed up in Git.

## Checklist before committing an asset
- [ ] The name matches its `ModelRef` in Config
- [ ] Transforms are applied and the origin is at the attachment point
- [ ] All required sockets exist and are named correctly
- [ ] The triangle count is within budget
- [ ] It was test-imported into Studio at the right size
- [ ] Backup files (`.blend1`) are not committed (`.gitignore` handles this)

## Answer to Person 2's open question (SHARED_CONTRACTS §8)
> Is `ModelRef` (a model name in ReplicatedStorage) a good way to link a definition to its model?

Person 3's proposal is **yes**. `ModelRef` is the name of a Model in `ReplicatedStorage.Assets.Components`. The assembly code clones it and joins sockets to plugs (`NeckSocket`↔`NeckPlug`, and so on) with the attachments listed above. If `ModelRef` is nil or missing, show a gray placeholder block for that slot instead of erroring.
