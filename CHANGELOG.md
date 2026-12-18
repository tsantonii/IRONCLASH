# Changelog

Newest first. One line per merged change: date, branch, what changed.

## Unreleased

- 2026-12-17 · `core-systems` · Offline auto-scavenge earnings: paid on join for time since the last save (60 s to 8 h, half the permanent rate; boosts and events excluded; at most once per session). `AdminService` support tools: grant/remove currency, grant components, list and restore quarantined components, read suspicion counts; every action needs a note and is saved in a new `Audit` area that clients never receive. `GrantSpecific` now refuses an unknown mutation before using up a serial number. SHARED_CONTRACTS v0.4. 198 unit tests passing in Studio.
- 2026-12-17 · `core-systems` · Core foundation: schema v2 (v1 migration; old components quarantined, never deleted), five component categories, ten rarities, mutations, variants, serials/limited editions; RNG with luck, pity and exact displayed odds (`Shared.Probability`); MachineService with PolicyService paid-random checks (fail-closed); Currency/Inventory/Loadout/Boost/EventModifier/Modifier/Settings services; server-authoritative clicking (0.12 s schedule with jitter tolerance, combo, crit, overcharge) and auto-scavenging; RemoteGuard (rate limits, payload validation, exclusive requests) with SuspicionLog; remote Definitions/Net; CoreClient for UI; startup ConfigValidator. SHARED_CONTRACTS v0.3, INTEGRATION_GUIDE, CORE_ARCHITECTURE. 173 unit tests passing in Studio, plus a live client check through real remotes.

- 2026-12-17 · `core-systems` · PlayerDataService: saves player data under `User_<UserId>` with session locking, schema versioning/migrations, autosave every 60s, save on leave and shutdown, kick instead of blank data on unsafe load, memory-only mode in Studio without API access. 48 unit tests in `tests/` (all passing in Studio).
- 2026-12-17 · `core-systems` · Project skeleton: folder structure, Rojo project (`default.project.json`), Rokit toolchain (`rokit.toml`, Rojo 7.8.0), setup script, and starter docs (README, PROJECT_RULES, SHARED_CONTRACTS draft v0.1, GAME_DESIGN outline, Studio workflow).
