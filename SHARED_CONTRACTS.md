# Shared Contracts

> **Status: DRAFT.** Person 3 wrote this as a starting point. **Person 1 owns this file** and must approve or rewrite it before anyone builds against it. Nothing here exists in code yet.

A contract is a promise between two developers' systems: "my module exposes this function, and my data looks like this." Once a contract is **Approved**, its owner may not change it without telling everyone it affects.

Status values: `Proposed` → `Approved` → `Implemented` → `Changed (see CHANGELOG)`

---

## 1. Conventions (Proposed)

- Shared ModuleScripts live in `ReplicatedStorage/Shared` (both sides) or `ServerScriptService/Services` (server only).
- Every RemoteEvent and RemoteFunction lives in `ReplicatedStorage/Remotes`, named `Area_Action`, for example `Inventory_Changed` or `Combat_RequestMatch`.
- Server→client remotes only push data for display. Client→server remotes are **requests**, and the server validates each one.
- Item, component and currency IDs are strings in `Config`. Never hardcode them in scripts.

## 2. Interfaces

Each entry lists its owner, its status, and the people who depend on it.

### 2.1 Player data / profile: owner Person 1, status Proposed
Used by everyone. Needs to define:
- the saved data shape (currencies, inventory, robots, collection log, settings)
- the server API to read and modify it
- how the client gets a read-only copy for the UI

### 2.2 Inventory and components: owner Person 1, status Proposed
Used by Person 2 (assembly), Person 3 (inventory, collection and inspection UI) and Person 4 (production, trading). Needs to define:
- a component's data (id, type or slot, rarity, stats, visual asset reference)
- add, remove and transfer functions, plus duplication protection

### 2.3 RNG / luck: owner Person 1, status Proposed
Used by Person 2 and Person 4. Needs to define the roll function and how luck modifiers stack.

### 2.4 Currencies (Scrap, Credits, Cores): owner Person 4, built on 2.1, status Proposed
Used by Person 3 (HUD). Needs to define how currencies are read and changed and which event fires when a balance changes.

### 2.5 Robot build and stats: owner Person 2, status Proposed
Used by Person 3 (inspection UI and robot visuals). Needs to define the assembled robot's data and its computed stat block.

### 2.6 Combat match lifecycle: owner Person 2, status Proposed
Used by Person 3 (arena presentation, spectating camera) and Person 4 (tournaments, rewards). Needs to define events for match start, each round or hit, and match end, plus their result data.

### 2.7 Global and seasonal events: owner Person 3, status Proposed
Used by Person 4 (event rewards) and Person 2 (event modifiers). Proposed shape:
- the server-side World service exposes the active event (id, start, end) and the current weather
- it fires an event-started and event-ended signal
- **Person 3 owns presentation and scheduling only.** Person 4 grants event rewards through the economy system.

### 2.8 Component visual assets: owner Person 3, status Proposed
Used by Person 2. Each component config entry references a model in `ReplicatedStorage/Assets/Components/<ComponentId>`. Every model has the attachment points named in [documentation/BLENDER_PIPELINE.md](documentation/BLENDER_PIPELINE.md), so Person 2's assembly code can snap parts together.

---

## 3. Requested interfaces

Add a row here when you need something that doesn't exist yet. Never invent it yourself.

| Requested by | Needs from | What | Status |
|---|---|---|---|
| Person 3 | Person 1 | Client read-only replication of inventory and currencies for the UI | Open |
| Person 3 | Person 2 | Match lifecycle events for arena presentation | Open |
