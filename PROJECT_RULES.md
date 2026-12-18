# Project Rules

Every IRONCLASH developer follows these rules. Changes to this file go through a pull request that Person 1 approves.

## 1. Folder ownership

Each folder has one owner. **You may only edit folders you own.** To change someone else's folder, ask them or open an issue. This one rule prevents most merge conflicts.

| Folder | Owner |
|--------|-------|
| `src/ReplicatedStorage/Shared/` | Person 1 (others add files only with approval) |
| `src/ReplicatedStorage/Config/` | Person 1 (others propose values via PR) |
| `src/ReplicatedStorage/Remotes/` | Person 1 |
| `src/ServerScriptService/Core/` | Person 1 |
| `src/ServerScriptService/Services/` | Person 1 |
| `src/ServerScriptService/Combat/` | Person 2 |
| `src/ServerScriptService/Progression/` | Person 4 |
| `src/ServerScriptService/World/` | Person 3 (weather, global events, seasonal events) |
| `src/StarterPlayer/StarterPlayerScripts/Core/` | Person 1 |
| `src/StarterPlayer/StarterPlayerScripts/Combat/` | Person 2 |
| `src/StarterPlayer/StarterPlayerScripts/UI/` | Person 3 |
| `src/StarterPlayer/StarterPlayerScripts/Progression/` | Person 4 |
| `src/StarterGui/` | Person 3 (Person 2 owns combat screens inside it, in `StarterGui/Combat/`) |
| `src/Workspace/` | Person 3 |
| `assets/` | Person 3 |
| `tests/` | Everyone, in a subfolder named after their area |
| Root docs (`*.md`) | Person 1, except where a doc names another owner |

## 2. Git rules

1. Work only on your own branch. Never commit directly to `main`.
2. Never switch to another developer's branch unless they ask you to.
3. Never force-push. Never delete or reset someone else's work.
4. Before you pull, merge or switch branches, check that you have no uncommitted changes.
5. Commit small, working steps with clear messages, like `Add weather cycle for Workshop`, not `stuff`.
6. Push at the end of every work session so your work is backed up on GitHub.
7. Work reaches `main` only through a pull request that Person 1 reviews.
8. After something merges into `main`, everyone merges `main` into their own branch (see [documentation/GIT_WORKFLOW.md](documentation/GIT_WORKFLOW.md)).

## 3. Code rules

- Use Luau. Enable `--!strict` at the top of new modules where practical.
- **The server is the authority.** The client only displays and requests. It never decides rewards, currency, inventory, drops or combat results.
- Validate every RemoteEvent and RemoteFunction on the server: types, ranges, ownership and rate limits.
- Use the shared modules and config. Don't build a second copy of a system someone else owns.
- Don't invent another developer's API. If you need something they haven't built, add it to the "Requested interfaces" section of [SHARED_CONTRACTS.md](SHARED_CONTRACTS.md) and tell them.
- Use ModuleScripts for logic and keep Scripts and LocalScripts thin.
- Naming: `PascalCase` for modules and instances, `camelCase` for locals and functions, `UPPER_SNAKE_CASE` for constants.
- Name files the way Rojo expects, so we can switch to it later:
  - `Name.server.luau` for a Script
  - `Name.client.luau` for a LocalScript
  - `Name.luau` for a ModuleScript

## 4. Roblox Studio rules

- GitHub stores our code. **It does not update Studio automatically.** See [documentation/STUDIO_SYNC.md](documentation/STUDIO_SYNC.md).
- The repo is the source of truth for code. If you change a script in Studio, copy it back into the repo before you commit.
- Each developer tests in their **own development place**. Only Person 1 publishes to the shared main place.
- Never overwrite someone else's work in the shared place.

## 5. Done means tested

A feature is done when it:
1. has been run in Studio Play mode (with 2+ players in a local server test if it involves multiplayer),
2. has its test steps written in `tests/<area>/`,
3. is documented,
4. has a `CHANGELOG.md` entry.

Never call something working if you haven't tested it.
