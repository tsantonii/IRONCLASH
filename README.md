# IRONCLASH

A Roblox robot-collecting and automated boxing game by **VibeWorks Studios**.

Players collect robot components, assemble robots, and send them into automatic boxing matches against PvE opponents and other players.

## Team

| # | Role | Branch | Owns |
|---|------|--------|------|
| 1 | Core Engineering & Integration | `core-systems` | Player data, inventory, RNG, remotes, shared config, contracts |
| 2 | Combat Systems | `combat-systems` | Robot assembly, stats, combat sim, PvE/PvP, combat UI |
| 3 | World, UI, Assets & Events | `world-and-ui` | Workshop/Arena, menus, inventory/collection UI, Blender assets, VFX, weather, events |
| 4 | Economy & Progression | `economy-and-progression` | Currencies, machines, upgrades, trading, tournaments, monetization |

`main` holds only reviewed, integrated work. Nobody commits to it directly.

## Start here

1. [PROJECT_RULES.md](PROJECT_RULES.md): how we work, Git rules, and who owns which folders
2. [SHARED_CONTRACTS.md](SHARED_CONTRACTS.md): the interfaces between our systems (read before depending on someone else's code)
3. [GAME_DESIGN.md](GAME_DESIGN.md): what the game is
4. [documentation/STUDIO_SYNC.md](documentation/STUDIO_SYNC.md): how code gets from this repo into Roblox Studio
5. [documentation/GIT_WORKFLOW.md](documentation/GIT_WORKFLOW.md): day-to-day GitHub Desktop steps
6. [documentation/BLENDER_PIPELINE.md](documentation/BLENDER_PIPELINE.md): getting models from Blender into Roblox

## Repository layout

```
src/                 Luau code, laid out like Roblox Studio's Explorer
  ReplicatedStorage/ Shared modules, Config, Remotes (seen by server and client)
  ServerScriptService/ Server-only code, one folder per owner
  StarterPlayer/     Client scripts, one folder per owner
  StarterGui/        UI
  Workspace/         Scripts that live in the world (maps themselves stay in the place file)
assets/              Source art: .blend files, exported meshes, textures, audio
tests/               Test scripts and manual test checklists
documentation/       Guides and system docs
tools/               Helper scripts and tool config
```
