# BattleWorks

BattleWorks is a Roblox tank-combat and programmable-world authoring project. Current authoring is world-centric: a world contains authored geometry, terrain, assets, starts, markers, and settings; a versioned game definition supplies reusable gameplay rules. Arena games are compositions of those capabilities, not separate engineering implementations.

Start investigation with the [documentation and source routing index](docs/INDEX.md). It identifies the smallest relevant specification, source modules, interfaces, and targeted tests.

## Current entry points

- **World Editor:** private desktop authoring scene with hierarchical asset placement, transforms, terrain, properties, history, JSON export, Save & Play, and sandbox testing. Read [the UI contract](docs/WORLD_EDITOR_UI_SPEC.md), [editor workflow](docs/world-editor/WORKFLOW.md), [world compiler](docs/worlds/COMPILER.md), and [HTTP persistence](docs/persistence/HTTP_STORAGE.md).
- **Arena:** server-authoritative teams, spawning, damage, objectives, scoring, respawn, match lifecycle, publication, matchmaking, and voting. Read [runtime](docs/arena/RUNTIME.md), [gameplay primitives](docs/arena/GAMEPLAY.md), and [matchmaking](docs/arena/MATCHMAKING.md).
- **BW:** language syntax and command contracts are in [BW_LANGUAGE.md](docs/BW_LANGUAGE.md); scheduling and interpreter behavior are in [BW_RUNTIME.md](docs/BW_RUNTIME.md); self-state APIs are in [BW_CORE_API_SPEC.md](docs/BW_CORE_API_SPEC.md). The player-facing reference remains [BW_MANUAL.txt](docs/BW_MANUAL.txt) and is generated through [BW_MANUAL_EXPORT.md](docs/BW_MANUAL_EXPORT.md).
- **Vehicles and physics:** use [vehicle components](docs/vehicles/COMPONENTS.md), [motion and forces](docs/physics/MOTION_AND_FORCES.md), [aiming](docs/physics/AIMING.md), and [bus configuration](docs/bw/BUS_CONFIGURATION.md).
- **Ownership:** use [Tank ownership and persistence](docs/TANK_OWNERSHIP_AND_PERSISTENCE_SPEC.md) for tank identity, loadouts, storage, and deployment readiness.

## Local validation

Build or validate offline worlds with:

```sh
node tools/build-world.js worlds/example.json --validate
node --test tests/world-compiler.test.js tests/asset-persistence.test.js
```

The complete BW/Roblox validation workflow uses Node 22, the prepared Luau Web test runtime, `scripts/check.mjs`, and targeted groups. See [docs/INDEX.md](docs/INDEX.md) for routing; do not load or run the entire corpus for a localized change unless dependencies or regression evidence require it.

## Release status

The system is moving from architecture development to production release. Remaining native Studio, publication, multiplayer, performance, and BW editor acceptance gates are listed in the [active roadmap](docs/roadmap/ROADMAP.md). Historical plans, milestone reports, and completed checklists are not maintained in the active documentation tree; Git history preserves them.

## Asset and source workflow

Use the repository’s live Rojo workflow for source changes. Export imported Roblox models under `assets/roblox` and consult [asset persistence](docs/persistence/ASSET_PERSISTENCE.md) before rebuilding. UI image imports use [the UI asset pipeline](docs/ui/ASSETS.md). Runtime behavior, tests, world/game definitions, and assets should be changed only within the scope of the requested task.
