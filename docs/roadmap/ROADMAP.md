# BattleWorks release roadmap

## Hosted preview and editor acceptance

Verify valid and stale Global/game sandbox revision handoffs and reserved-server bootstrap in a hosted session. Confirm autosave, partial-write recovery and return to the expected editor context. In native Studio, check context dropdowns, focus-loss commits, outside-click cancellation, marker association and readiness layout at desktop and touch sizes. Exercise destructible support removal, course progression and mixed objectives with native physics and controllers.

This is the only active roadmap. Completed implementation histories, milestone reports, and checklists are intentionally not maintained here.

## Release gates still requiring evidence

- Native World Editor acceptance across desktop, touch, and gamepad: focus, picking, safe-area layout, search/filter, dormant overrides, numeric/slider commit, undo/redo, save/play, and published revision pinning.
- Native HTTP/cloud save, restart/stop/play/open, reserved-server launch, secret configuration, and revision-conflict acceptance.
- Arena publication and matchmaking acceptance: authorization, compatibility/readiness errors, immutable pinned snapshots, reservations cleanup, disconnect/reconnect, voting, transport failure, and private progression isolation.
- Native multiplayer combat, spawn safety, damage/respawn, scanner privacy/rate limits, and Studio MicroProfiler performance at intended fleet sizes.
- BW native editor input/caret/clipboard/IME, live execution highlighting, touch/gamepad behavior, and handbook/export parity.

Release acceptance must include the documented failure and recovery paths. Exercise ambiguous save acknowledgements, identical receipt retries, revision conflicts, Global-success/game-failure retry, sidecar read failure, Save As, close/reopen, and two-client conflicts. Publish sibling games independently, republish one while another match is active, withdraw a candidate during final pinning, and rehearse operator rollback without changing drafts or historical snapshots. Test simultaneous queue workers, duplicate admission, missing arrivals, teleport failure, lease recovery after crash, reconnect before and after expiry, and return routing.

## Approved but unimplemented capability

- Public review/submission and community discovery/favorites/ratings are future work; they must not grant editable-source access.
- Competitive rankings, idempotent rewards, playlists, rating separation, and reward policy remain disabled until match results and access policy are production-ready.
- Later responsive equipment includes named event producers, radio/team queries, progression/inventory, Innovation Lab demonstrations, and campaign/boss scenarios. Preserve current event/runtime limits and authority boundaries when revisiting this work.
- Additional registered gameplay implementations may use the shared Arena primitives without new engineering documentation when no new engine capability is introduced.
- Living Playground admission, occupancy, population resource limits, long-running cleanup, and multiplayer soak remain separately authorized capabilities.

## Deferred decisions

Responsive-device reserve semantics, rank/equipment unlock tables, detection/event cooldown semantics, radio authorization/encryption, progression tables, and reward/promotion policy need explicit product decisions before implementation. Do not infer values from old proposals or current world data.

World-centric migration still requires inventory of legacy pairings, owner mismatches, unassigned modes, name collisions, and active rotation eligibility. Preserve the legacy read path and both catalogs through rehearsal. Retire the legacy Game Mode Manager and mapping UI only after parity, native acceptance, hosted rollback, and an isolated cutover cohort succeed. Deferred authoring capabilities include co-authoring, visual three-way diffs, nested inheritance/templates, per-game terrain layers, cross-world asset sharing, and publication analytics.

## Provider and editor acceptance procedures

- Repeat the bridge workflow in Roblox Studio at desktop, short landscape, and portrait or touch sizes. Check dropdown fit, names and categories, the asset tint preview, camera stability, selection, property restoration, and exact draft retention after a local sandbox return.
- On persistent providers verify Studio and Live DataStore access for the authoring sidecar, alongside the configured legacy Session, DataStore, or HTTP world provider as applicable. Exercise Save As, close and reopen, two-client revision conflicts, Global-save success followed by sidecar failure, and successful retry. Confirm the prior sandbox and Arena paths still launch from the expected Global revision.
- Verify durable final deletion and decide the cleanup policy for orphaned authoring sidecars before rollout. Legacy world deletion hides a sidecar by source identity. The sidecar is replaced only after a subsequent explicit game save confirms a different saved world identity. Creating or deleting game-local entities across an acknowledged save still follows the Phase 1 retired-ID contract.

Native Studio and hosted checks remain open. Verify focus loss on desktop, touch and controller, backdrop click isolation, and that long failure messages remain reachable at compact resolutions. In Studio and a hosted build, exercise sidecar permissions, real HTTP and DataStore acknowledgement and replay, concurrent writes, Save As recovery, and a failed game write after a successful Global save. Measure service calls under sustained editing and check the target debounce under native scheduling.

Native Studio and hosted acceptance remains open. Test the dropdowns, focus-loss commits, outside-click cancellation, marker association, and readiness layout at desktop and touch sizes. Replay the bridge, circuit and mixed scenarios with native physics and controllers. In a hosted session verify valid and stale Global/game sandbox revision handoffs and the reserved server bootstrap. Confirm autosave, partial-write recovery, and return to the expected editor context.

See [Developer test possession](../world-editor/VALIDATION.md#developer-test-possession) and [Native private admission acceptance](../arena/MATCHMAKING.md#native-private-admission-acceptance).
