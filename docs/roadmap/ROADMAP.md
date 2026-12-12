# BattleWorks release roadmap

## Christmas 2026 MVP

Target a polished player release before Christmas 2026. The release includes onboarding and starter assignment, tank construction and customization, equipment and BW programming, training and practice, public matchmaking and voting, private matches with eligible official games, match scoring and results, rewards and progression, and persistent player ownership.

The release owner will select and build approximately four or five official games in the existing World Editor. Official games use world-centric authoring, Global inheritance, named games and overrides, revision management, publication and rollback, and the shared data-driven Arena runtime. Keep all authoring capabilities available to authorized developers. Public creator access and user-created game publication move to a later release.

## Priority and release gates

1. **Gameplay correctness.** Verify spawn and recovery safety, combat and respawn, scoring and victory, mixed objectives, destruction and structural support, course progression, scanner privacy and rate limits, and performance at intended fleet sizes. Prioritize failures that affect the official games. Replay representative cases with native physics and controllers.
2. **Official game creation and launch access.** Use the existing draft, sandbox, Arena Test and publication flows. After approval, implement and verify the [MVP authoring access policy](../world-editor/AUTHORING.md#mvp-authoring-access). Address editor defects that block configuration, binding, validation, persistence, testing or publication. Verify sibling publication, immutable match pinning, withdrawal during final pinning, and rollback. Exercise valid and stale Global/game handoffs, ambiguous save acknowledgements, identical retries, revision conflicts, two-client writes, partial Global/game failures, sidecar read failures, Save As and close/reopen on the configured providers.
3. **Hosted multiplayer.** Verify public discovery and voting, official-game private invitations, reservation and host bootstrap, concurrent queue workers, duplicate admission, missing arrivals, teleport failures, lease recovery, reconnect before and after expiry, return routing and cleanup. Verify hosted secret and storage configuration and private progression isolation.
4. **Onboarding, ownership and progression.** Verify the journey from a new account through starter assignment, customization, programming, redeployment and durable ownership. Reward policy, profile progression and durable settlement infrastructure are implemented. Approve the award and unlock rules and verify hosted settlement, including duplicate delivery, cancellation and retries. Broader rankings, playlist and rating separation, economy and acquisition features stay deferred.
5. **Player usability.** Verify the player journey and BW input, caret, clipboard, IME, live execution highlighting, supported input devices and handbook parity. Limit native editor UI acceptance to workflows and environments needed for functional authoring. Defer cosmetic work and beginner-oriented redesigns.
6. **Release regression and deployment.** Run targeted and broad regressions, then verify the deployed configuration with developer and ordinary-player accounts. Confirm missing permissions fail closed, official games stay discoverable and playable, persistent data survives restart, and rollback preserves drafts and historical snapshots.

During native authoring acceptance, verify editor focus and cancellation, marker selection, readiness messages and exact draft restoration after sandbox return on the developer devices in use. For persistent providers, verify Studio and Live sidecar permissions, HTTP and DataStore acknowledgement/replay and the save debounce under sustained editing.

These gates still require native or hosted evidence. The existing automated suites support regression testing of these flows.

The [UI consistency audit and phased plan](../ui/APPLICATION_SHELL.md#ui-consistency-audit-and-delivery-plan) records compact Configure Tank layout and draft-loss risks. Proposed MVP work pairs a thin UI foundation with those fixes and requires native Studio acceptance before visual sign-off.

## Player lifecycle hardening status

Automated coverage exercises starter ownership, blue-bay changes, Motor Pool drafts, Training Grounds leases and BW, package validation and application, and simulated public and private Arena admission and results. Library recovery covers interrupted acknowledgements and a save committing during departure. Package regression coverage includes preserving drafts after rejection and preventing a borrower from taking a seat during a configuration commit.

The remaining MVP release gates are native Studio and hosted validation of the complete player route, confirmation of official-game deployment configuration, approval of the reward and unlock policy, and hosted settlement verification. Public, private and Training Grounds payouts are independently disabled by default. Editor tests remain excluded. Verify durable replay, cancellation, retries and cross-server delivery before enabling progression. See [rewards and progression](../arena/REWARDS_AND_PROGRESSION.md).

## Post-MVP creator experience

- Build [Game Packs, guided viewport configuration and versioned gameplay templates](../world-editor/AUTHORING.md#post-mvp-game-packs-and-templates) after using the official games to establish actual component, binding and rule needs. Follow with a graphical Game Template Editor, reusable configurations, example worlds and educational resources.
- Defer public world creation and user-created game publication until the creator experience is ready. Public review/submission and community discovery, favorites and ratings must preserve editable-source privacy.
- Defer co-authoring, visual three-way diffs, nested inheritance, per-game terrain layers, cross-world asset sharing and publication analytics.
- Legacy migration still requires inventory of pairings, owner mismatches, unassigned modes, naming collisions and rotation eligibility. Preserve both catalogs and the legacy read path through parity checks, native acceptance, hosted rollback and an isolated cutover cohort before retiring the legacy Game Mode Manager and mapping UI. Verify durable deletion and resolve orphaned sidecar cleanup before broad creator rollout.
- Keep later responsive-device and radio features, Innovation Lab demonstrations, campaign and boss scenarios, and Living Playground admission, occupancy, cleanup and soak work outside this release. Reserve semantics, detection/event cooldowns and radio policy still need explicit decisions.
