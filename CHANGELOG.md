# Changelog

Newest first. One line per merged change: date, branch, what changed.

## Unreleased

- 2026-12-17 · `world-and-ui` · World, UI and live events:
  - WorldEventService: weather, global events, seasons, modifier stacking, `WorldState` attributes, plus 27 tests.
  - Client UI: HUD, inventory, assembly, collection, machines with exact odds and tiered rarity reveal, events screen, settings, announcer. Runs on a Studio-only data mock until the backends land.
  - Weather visuals and ambience.
  - `tools/WorldBuilder.luau`: Workshop hub, Arena, Winter and Halloween decoration sets.
  - Docs: `WORLD_UI_INTEGRATION.md`, `SEASONAL_EVENTS.md`, `PERFORMANCE.md`. Contract §9 proposed.

- 2026-12-17 · `world-and-ui` · Blender → Roblox asset pipeline doc (`documentation/BLENDER_PIPELINE.md`): naming via `ModelRef`, scale, sockets per slot, export and import steps.

- 2026-12-17 · `core-systems` · Project skeleton: folder structure, Rojo project (`default.project.json`), Rokit toolchain (`rokit.toml`, Rojo 7.8.0), setup script, and starter docs (README, PROJECT_RULES, SHARED_CONTRACTS draft v0.1, GAME_DESIGN outline, Studio workflow).
