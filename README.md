# IRONCLASH

A Roblox robot-collecting and automated boxing game by **VibeWorks Studios**.

Players collect robot components, assemble robots, and send them into automated boxing matches against PvE opponents and other players.

## Team and branches

| Person | Area | Branch |
|---|---|---|
| 1 | Core Engineering + integration manager | `core-systems` |
| 2 | Combat Systems | `combat-systems` |
| 3 | World, UI, Assets and Events | `world-and-ui` |
| 4 | Economy and Progression | `economy-and-progression` |

`main` holds reviewed, integrated work only. Nobody develops or pushes on `main` directly. See [PROJECT_RULES.md](PROJECT_RULES.md).

## First-time setup (Windows)

1. **Clone** with GitHub Desktop: File → Clone repository → URL → `https://github.com/tsantonii/IRONCLASH`.
   Clone it **outside OneDrive** (e.g. `Documents\GitHub\IRONCLASH`); OneDrive syncing can corrupt a Git folder.
2. **Switch to your branch**: in GitHub Desktop, click "Current branch" and pick your branch from the table above.
3. **Install Rokit** (the tool manager that installs Rojo): download `rokit.exe` from the
   [latest Rokit release](https://github.com/rojo-rbx/rokit/releases/latest) and double-click it.
4. **Install Rojo and its Studio plugin**: double-click `tools\setup.bat`.
   It installs the Rojo version pinned in `rokit.toml` and the matching Studio plugin, then shows a log.
5. Restart Roblox Studio. A **Rojo** button appears on the Plugins tab.

## Daily workflow (short version)

1. GitHub Desktop: **Fetch origin**, then **Pull** your branch.
2. Open a terminal in the repo folder and run `rojo serve`.
3. In **your own development place** in Studio, open Plugins → Rojo → **Connect**.
4. Edit scripts in the `src/` folder; Rojo pushes them into Studio live. Test in Studio.
5. GitHub Desktop: write a summary, **Commit** (saves on your computer), then **Push** (uploads to GitHub).
6. When a feature is done, open a Pull Request into `main`.

Full details: [documentation/STUDIO_WORKFLOW.md](documentation/STUDIO_WORKFLOW.md).

## Repository layout

```
src/                 Luau code, synced into Studio by Rojo (see default.project.json)
  ReplicatedStorage/   Shared/ (modules used by server and client), Config/ (tunable data), Remotes/
  ServerScriptService/ Core/ (Person 1), Combat/ (Person 2), Progression/ (Person 4), Services/ (shared services)
  StarterPlayer/       StarterPlayerScripts/ and StarterCharacterScripts/ (client code)
  StarterGui/          UI scripts and UI built in code
  Workspace/           Not synced by Rojo; world geometry is built in Studio
assets/              Source art: blender/, robots/, components/, arenas/, effects/, audio/
tests/               Unit tests, synced to ServerStorage.UnitTest (see documentation/STUDIO_WORKFLOW.md)
documentation/       Workflow and system docs
tools/               Setup scripts
```

## Key documents

- [PROJECT_RULES.md](PROJECT_RULES.md): rules every developer follows
- [SHARED_CONTRACTS.md](SHARED_CONTRACTS.md): shared data structures and interfaces between areas
- [GAME_DESIGN.md](GAME_DESIGN.md): what the game is
- [documentation/INTEGRATION_GUIDE.md](documentation/INTEGRATION_GUIDE.md): how to build on Core (data, currency, inventory, remotes, clicking)
- [documentation/CORE_ARCHITECTURE.md](documentation/CORE_ARCHITECTURE.md): how Core works inside, known gaps and risks
- [documentation/LAUNCH_CHECKLIST.md](documentation/LAUNCH_CHECKLIST.md): what to check before, during and after every publish
- [CHANGELOG.md](CHANGELOG.md): what changed and when
