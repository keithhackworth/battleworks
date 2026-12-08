# Source decomposition recommendations

Recommendations only; no source refactor is part of the documentation consolidation.

| Candidate | Independent responsibilities | Suggested seam |
|---|---|---|
| `src/client/shell/WorldEditorView.luau` and `WorldEditorController.luau` | native layout, input/focus, viewport commands, session leases, dialogs | separate interaction adapters, viewport/tool controller, and persistence/session coordinator |
| `src/server/ArenaService.luau` | authorization, catalogs, draft persistence, compatibility, publication, private resolution | split policy/catalog, compatibility evaluator, and snapshot/publication service behind current API |
| `src/server/PlayerWorldService.luau` / `PlayerWorldStorage.luau` | document validation, provider selection, revisions, launch/install lifecycle | isolate document adapter, revision store, and launch installer |
| `src/shared/BWExecution.luau` and `BWRuntime.luau` | compile/execution scheduling, waits, command dispatch, physical completion compatibility | preserve a narrow VM scheduler interface and separate command/device adapters |
| `src/server/LocalBattle.luau` / `BattleRoyale.luau` | match lifecycle, tank possession, combat, respawn, presentation integration | isolate lifecycle coordinator, combat authority, and client event projection |
| `src/server/WorldObjects.luau` and geometry helpers | object registry, collision proxies, damage/destruction, terrain/support queries | separate object identity/state from geometry/query providers |

Prioritize seams only when a localized change repeatedly requires loading unrelated behavior or tests become difficult to isolate. Preserve current public interfaces while extracting tests around each seam.
