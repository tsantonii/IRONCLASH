# Studio, Rojo and Git Workflow

## What syncs and what doesn't

| Lives in Git (`src/`), synced by Rojo | Lives only in Studio places |
|---|---|
| All Luau scripts and ModuleScripts | Workspace geometry: workshop, arenas, props |
| Config modules | Hand-built UI (until it's moved to code) |
| Remote definitions | Imported meshes and models |

`default.project.json` tells Rojo where each `src/` folder goes in Studio:

| Folder | Appears in Studio as |
|---|---|
| `src/ReplicatedStorage/Shared` | `ReplicatedStorage.Shared` |
| `src/ReplicatedStorage/Config` | `ReplicatedStorage.Config` |
| `src/ReplicatedStorage/Remotes` | `ReplicatedStorage.Remotes` |
| `src/ServerScriptService/Core` (also `Combat`, `Progression`, `Services`) | `ServerScriptService.Core` etc. |
| `src/StarterPlayer/StarterPlayerScripts` | `StarterPlayer.StarterPlayerScripts.IRONCLASH` |
| `src/StarterPlayer/StarterCharacterScripts` | `StarterPlayer.StarterCharacterScripts.IRONCLASH` |
| `src/StarterGui` | `StarterGui.IRONCLASH` |

Anything else you put in those services by hand in Studio is left alone. `src/Workspace` is **not** synced.

## File names → script types

| File | Becomes |
|---|---|
| `Name.luau` | ModuleScript |
| `Name.server.luau` | Script (server) |
| `Name.client.luau` | LocalScript |
| `FolderName/init.luau` | The folder becomes a ModuleScript |

## Each session

1. GitHub Desktop: **Fetch origin** → **Pull origin** on your branch.
2. Open PowerShell in the repo folder (GitHub Desktop: Repository → Open in Command Prompt) and run:
   ```
   rojo serve
   ```
3. In Studio, open **your own development place**, then Plugins → **Rojo** → **Connect**.
4. Edit files in `src/` with VS Code or Claude. Changes appear in Studio within a second.
5. Playtest in Studio.
6. GitHub Desktop: write a summary → **Commit to <your branch>** → **Push origin**.

## Rules that keep us from overwriting each other

- **Edit synced scripts in files, never in Studio.** Rojo replaces them on the next sync, so Studio edits are lost.
- **One Rojo server per Studio place.** Never connect two people's Rojo to the same place.
- **Never connect Rojo to the shared/live place.** Use your own development place (File → New, or a copy of the shared place).
- The shared place is updated from `main` only, by Person 1, after merges.

## Getting `main` into the shared place (Person 1)

1. Pull `main`.
2. Run `rojo build -o build/IRONCLASH.rbxlx` to check it builds.
3. Open the shared place, connect Rojo with `main` checked out, let it sync, disconnect, and publish.

## Models from Blender (Person 3 to finish)

Source `.blend` files go in `assets/blender/`. Export settings, scale, naming, sockets and import steps: see [BLENDER_PIPELINE.md](BLENDER_PIPELINE.md).
