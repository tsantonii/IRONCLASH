# Changelog

Newest first. One line per merged change: date, branch, what changed.

## Unreleased

- 2026-12-17 · `core-systems` · PlayerDataService: saves player data under `User_<UserId>` with session locking, schema versioning/migrations, autosave every 60s, save on leave and shutdown, kick instead of blank data on unsafe load, memory-only mode in Studio without API access. 48 unit tests in `tests/` (all passing in Studio).
- 2026-12-17 · `core-systems` · Project skeleton: folder structure, Rojo project (`default.project.json`), Rokit toolchain (`rokit.toml`, Rojo 7.8.0), setup script, and starter docs (README, PROJECT_RULES, SHARED_CONTRACTS draft v0.1, GAME_DESIGN outline, Studio workflow).
