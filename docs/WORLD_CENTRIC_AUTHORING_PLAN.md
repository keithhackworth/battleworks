# World-centric authoring implementation plan

**Status: architecture approved. Phases 0, 1, 2A, 2B, 2C, 2D, and 3 implemented and verified with automated tests.** The [World Editor specification](WORLD_EDITOR_UI_SPEC.md) records the approved transition. Phase 4 has not started. Native Studio and hosted acceptance checks are tracked below.

## 1. World, Global, and games

A world owns one **Global** configuration and zero or more named **games**. The World Editor context dropdown lists Global first, followed by the world's games. Names and optional categories such as Racing, Bridges, or Combat help authors organize the list. Runtime behavior, compatibility, test eligibility, and publish readiness never depend on those categories.

Global owns terrain, world bounds, placed assets, markers, physics, and shared defaults. New games inherit Global. A game stores its own composition of dynamics, scoring, objectives, zones, waypoints, teams, and victory conditions, plus differences from Global.

| Edit | Proposed behavior |
| --- | --- |
| Change Global | All game drafts inherit the change wherever they have no explicit override. Show affected games before saving destructive Global changes. |
| Add an asset or marker in a game | Allocate a stable ID within the world. The addition exists only in that game. |
| Change an inherited property in a game | Store an override keyed by instance ID and property path. Unrelated properties continue to inherit. Use explicit operations to distinguish clearing an optional value from inheriting it. |
| Exclude an inherited asset or marker | Record an exclusion by ID. Keep any overrides so restoring the entity shows its previous game-specific state. |
| Restore inheritance | **Use Global value** removes one property override. **Restore inherited asset** removes its exclusion. Offer a separate reset of all instance overrides when wanted. |
| Rename, move, or delete a Global entity | Rename and move retain the ID. Delete leaves a diagnostic for game references and never silently binds to another entity. Published snapshots retain the original entity. |

Resolve in order from Global to game additions, exclusions, and property overrides. Validate the resolved graph, including references from attachments, objectives, and routes. Define field-level merge rules explicitly. Treat ordered routes, damage-source lists, and other collections as whole-property replacements for the first release. Carry shared terrain and bounds from Global initially. Decide during Phase 1 whether any terrain properties warrant a game override.

### Examples that anchor the design

- **Bridge World.** Build 16 platforms and their bridges in Global. One game overrides bridge destructibility and configures fall scoring. Another excludes the interior platforms and bridges, adds race waypoints, and disables weapon damage. Physical support and hazards use existing runtime behavior. Counts and bindings matter only where a configured rule requires them.
- **Winter Wonderland.** Author a bobsled course, ice circuit, platform arena, and obstacle course as four games in one world. Extend Global by 200 studs and add a tunnel maze as a fifth game. Existing game drafts can inherit the new space. Previously published versions retain their original bounds and terrain.
- **Simple sandbox.** Place two platforms and a bridge in Global, enable destructibility, set HP and regeneration, then choose **Save & Play** and shoot the bridge from below. Target less than five minutes for a first-time author using stock assets and a temporary safe test spawn. No arena, game, team setup, or objective binding is required.

## 2. Reuse and refactoring boundaries

| Area | Reuse | Proposed change |
| --- | --- | --- |
| World Editor | Existing scene, placement, editing, history, markers, and library flows in [WorldEditorController](../src/client/shell/WorldEditorController.luau) and [WorldLibrary](../src/client/shell/WorldLibrary.luau). | Add a context selector, inherited-state controls, and per-context history. Route edits to Global or the active game difference instead of editing a flattened copy. |
| Game authoring | Existing schema-driven rules, goals, and team controls from [ArenaModeWorkspace](../src/client/shell/ArenaModeWorkspace.luau). | Move necessary controls into contextual World Editor panels. Remove the separate Game Mode Manager and world mapping UI after migration and parity checks. |
| Documents and saves | The world validation and revision-aware save paths in [WorldEditorDocument](../src/shared/WorldEditorDocument.luau), [PlayerWorldDocument](../src/server/PlayerWorldDocument.luau), and [PlayerWorldStorage](../src/server/PlayerWorldStorage.luau). | Add a versioned authoring envelope, scoped save patches, migration, and a server-side resolver. Inspect hosted validators and document size limits during Phase 1. |
| Arena | Trusted definitions, world metadata, compatibility checks, and runtime setup in [ArenaDefinitions](../src/server/ArenaDefinitions.luau), [ArenaWorldMetadata](../src/shared/ArenaWorldMetadata.luau), [ArenaCompatibility](../src/server/ArenaCompatibility.luau), and [ArenaMatchSetup](../src/server/ArenaMatchSetup.luau). | Adapt a resolved game to the existing runtime contract, including rules and stable bindings. Replace author-facing world mapping with a pinned world-game pairing. Keep existing gameplay, admission, reservation, and deployment paths. |
| Publication and matchmaking | Existing Arena authoring, publication, and distributed hosting, starting at [ArenaEditorService](../src/server/ArenaEditorService.luau) and [ArenaDistributedHost](../src/server/ArenaDistributedHost.luau). | Introduce a per-game publication adapter and retain existing publication eligibility, voting, deployment, and snapshot consumers. Trace exact index and publication ownership during Phase 3. |

## 3. Persistence and migration

### Phase 0 schema inventory

| Existing format | Fields and ownership | Migration treatment |
| --- | --- | --- |
| Private world document v2 | Stable world ID, name and description, settings with terrain and tunnels, placed objects, starts, and gameplay markers, asset objectives, source identity, and instance sequence. The [server adapter](../src/server/PlayerWorldDocument.luau) normalizes geometry using trusted templates. | Wrap intact as Global. Preserve IDs and source identity. Legacy-only reads never write. |
| Private world storage | [Session and DataStore](../src/server/PlayerWorldStore.luau) use owner profiles, integer revisions, 99 slots and a 3 MB budget. [HTTP](../src/server/HttpWorldStore.luau) uses v1 world routes and a strict hosted v2 document validator. | Continue using the provider-selected legacy reader. Use an isolated opt-in v1 authoring store for the new envelope. Do not add envelope fields to the hosted v2 payload or change the deployed backend. |
| Arena mode definition v1 | [ArenaRegistry](../src/server/ArenaRegistry.luau) validates trusted implementation and version, formats, rules, permissions, goals, objective requirements, and a selection policy. Policies include Any Compatible World, Assigned Worlds Only, and Required World. | Each migrated pair has its own world-local game identity. Preserve the trusted runtime version and effective formats, rules, goals, and permissions. Keep source mode IDs as game IDs within a world where possible to preserve marker scoping. Resolve name collisions independently of IDs. |
| Arena world draft and metadata v1 | [ArenaService](../src/server/ArenaService.luau) links the draft to owner, saved world ID, revision, and optionally source identity. [ArenaWorldMetadata](../src/shared/ArenaWorldMetadata.luau) holds eligibility, formats, usages, mode rule overrides, markers, and objective bindings. | Copy the effective per-mode rules and bindings into each migrated game. Validate source ownership and preserve stable references. Keep original records readable. |
| Arena catalog and publications v1 | [ArenaCatalog](../src/server/ArenaCatalog.luau) stores independent mode and world drafts, immutable version records and mutable active/index pointers. The world snapshot contains document, metadata, and source, while a mode snapshot contains the normalized definition. Publication validation and rotation currently evaluate both pieces. | Keep existing version pointers and publication records intact. Add a pinned world-game publication adapter only in Phase 3. Rehearse rollback before routing migrated publications to it. |
| Offline/Studio imports | The existing offline world-builder and Studio manifest are import paths, distinct from player save revisions. | Continue loading through the existing import and v2 normalization path. Native authoring-envelope import/export is a future editor operation. |

Phase 0 used source schemas and representative fixtures. It did not query live user data or production catalogs. Actual pair counts and owner exceptions are Phase 3 migration rehearsal tasks.

### Phase 1 storage contract

- `authoringVersion = 1` wraps the existing `schemaVersion = 2` Global document. Optional Global rule defaults are merged by rule key, with a game rule replacing its inherited value. Global sandbox does not consume competitive defaults.
- A world-local game record stores a stable ID, name, optional category, declarative definition/bindings, additions for assets, markers, starts and asset objectives, exclusions by inherited ID, and explicit `set` or `clear` property operations. Restoring inheritance removes the operation. Operations cannot change instance identity or overlap a whole-property replacement. Arrays and unsupported substructures use whole-property replacement. Terrain and world bounds remain Global for this version.
- [WorldAuthoring](../src/shared/WorldAuthoring.luau) reads legacy or envelope data, resolves a detached v2 world, and diagnoses dangling references. Game drafts may be incomplete. The existing v2 validator still owns geometry and native asset validation, and Arena remains responsible for competitive readiness.
- [WorldAuthoringStore](../src/server/WorldAuthoringStore.luau) exposes a server-only, opt-in atomic adapter. It uses an isolated owner record, per-world revisions and ID tombstones, the existing 99-world and 3 MB limits, and a latest-write receipt for ambiguous acknowledgements. A receipt can be replayed only with the same content and expected revision. Older retries conflict safely after a newer write. Existing worlds load as revision zero with their legacy source revision. The first write forks a checked legacy baseline without changing the original.
- Compact JSON measurements using the four existing Arena examples and four synthetic single-override games per world were 4,536–7,770 bytes with differences versus 19,839–35,945 bytes with a full world copy per game. Each committed write uses one atomic update, with an extra baseline read on a first save. Live autosave frequency and large production profile measurements belong to Phase 2C and the cutover rehearsal.
- No provider routing, remotes, player-data backfill, legacy-pair materialization, or publication wiring changed. The Studio/Live authoring namespaces are defined, but native DataStore and hosted behavior must be exercised before wiring the editor. Current hosted v2 owners remain supported through the legacy reader.


Store a schema-versioned authoring document keyed by world ID. It contains the Global document and game records keyed by stable game IDs, each with a display name, category, rule composition, additions, exclusions, and typed property overrides. Store no full resolved world per draft game. Reuse current revision and ownership checks. Persist each acknowledged edit atomically, including rule changes that also update asset properties. Validate allowlisted paths, data types, stable references, game limits, and ownership on the server. Saving an incomplete game draft is allowed. Deployment and publication run stricter checks on the resolved result.

Start with a compatibility reader for legacy worlds and modes. Import the existing world as Global and each legacy world-mode pairing as a game with the same effective rules and bindings. For a mode mapped to multiple worlds, generate a separate game per world with provenance back to the legacy IDs. For compatibility-based rotations, inventory the active pairs and define a bounded migration and publication policy before materializing anything. Resolve legacy world-specific overrides before comparing results. Preserve IDs of entities, goal definitions, and existing publications. Make conversion repeatable and compare resolved legacy/new inputs for representative pairs. Unassigned modes and owner mismatches require a review or explicit copy workflow. Retain a legacy read path and original data through cutover and rollback rehearsal.

Use a revision token and idempotent write identity for retries. On conflicting revisions, preserve pending changes and offer reload or reconciliation. When acknowledgement is lost, reconcile the write identity against the server revision before retrying. Investigate hosted document limits, bundle transfer, and autosave write budgets during Phase 1. Split storage only if those constraints require it.

## 4. World Editor workflow

1. Open a world in **Global**. Place and edit assets, terrain, and markers. Create a named game from the context dropdown when competitive or rule-driven play is needed. Show **Inherited**, **Overridden**, **Game only**, and **Excluded** states in the relevant inspector or outliner. Keep excluded entries discoverable for restoration.
2. Edit game rules in contextual groups for teams, dynamics and damage, scoring and objectives, courses, and victory conditions. Hide advanced controls until relevant. Use configured team display names throughout the authoring and readiness views. Keep stable team IDs internally.
3. Rename the instance label to **Name** and add padding. Commit text on focus loss using the same validation and commit path as Enter. Clicking outside a dismissible dialog follows that dialog's Cancel path and discards its unconfirmed changes.
4. Bind assets with searchable multi-select dropdowns and **Select All** scoped to the displayed eligible results. Show what will change. If a binding requires destructibility, include enabling it in the same acknowledged edit in the active game context. Use descriptive dropdowns for **Damage Sources** and **Behavior**. Show one **Max HP** control and expose **Starting HP** only when it is intentionally different from maximum health.
5. Debounce configuration autosave. Flush and acknowledge pending edits before opening **World Settings**, switching contexts, or using **Save & Play**. If the write fails, retain the edits and offer retry or explicit cancellation. Display **Saved — Revision X** only after acknowledgement. Keep explicit save available during migration.
6. **Save & Play** in Global launches a sandbox snapshot with stock tanks and a validated temporary test spawn when no start has been authored. Competitive requirements never block sandbox testing. In a game, valid rules launch a game preview. If competitive requirements are incomplete, explain the exact missing item, link to the relevant control, and offer a sandbox preview of the resolved game world. Invalid geometry or a failed save still requires a corrective action or a clearly identified local preview.
7. Run game readiness checks from configured rules. For example, a race rule can require an ordered route and finish marker. A destructible-target rule can require a bound set and configured count. A kill zone with ordinary fall scoring needs no bridge asset binding. Explain what is missing and how to fix it in plain language.

## 5. Publishing and matchmaking

Publish a game independently by atomically pinning the Global revision and game revision used for validation. Materialize and store immutable resolved world, game definition, asset and marker bindings, compatible formats, and version metadata using the existing publication contract. Verify that asset references resolve according to that contract. A publish racing with a draft save must use the validated revisions or fail cleanly. Global edits or sibling publications do not change the current live version of a game. Republishing creates a new version.

Index each published game using stable game and publication IDs. Retain queue-by-format, compatibility filtering, voting, reserved deployment, and requeue infrastructure. A world paired with a game is fixed by publication, so authoring no longer needs world assignments. For matchmaking, vote among eligible published games, displaying the world name alongside the game name. Existing independently selectable world pools can keep their legacy behavior until migration. Decide whether a future cross-world voting stage is useful once enough games exist. Private matches and editor tests use explicitly pinned revisions through their existing trust and authorization paths.

## 6. Implementation phases and acceptance criteria

| Phase | Work | Acceptance criteria |
| --- | --- | --- |
| 0. Contract and migration inventory | Approved contract, source schema inventory, fixture review, and migration policy. | Assigned, required, compatible, and unassigned cases documented. Live inventory and operational sign-off are part of the cutover gates. |
| 1. Resolver and persistence | Implement the authoring envelope, side-by-side reads, typed diffs, and revision-safe writes. Measure representative save sizes and write volume. | Global inheritance, sibling isolation, exclusions, restoration, stable IDs, missing-reference diagnostics, and retries pass. Legacy documents still open and preserve their effective play configuration. |
| 2A. Global Save & Play | Exercise a bounded safe temporary spawn, stock tank setup, save acknowledgement, and return to the retained editor. | Two platforms and a destructible bridge can be tested in under five minutes without competitive setup. Existing test routes still work. |
| 2B. Contexts and scoped edits | Introduce the Global/game dropdown, inherited inspector states, add/exclude/restore flows, and scoped history against the resolver. | Two sibling games resolve independent differences, preserve selection and viewport behavior, and survive reopening. |
| 2C. Reliable editing and saving | Wire authenticated authoring persistence, debounce and flush, revision feedback, conflict recovery, focus-loss commit and cancel behavior. Freshly measure actual writes and native/hosted read compatibility. | Pending edits survive an ambiguous save and a revision conflict. Desktop and mobile context switching and World Settings opening preserve acknowledged work. |
| 2D. Contextual game controls | Port teams, damage and durability, searchable target bindings, objectives, courses, scoring, and victory controls. Add rule-derived readiness and game sandbox fallback. | Bridge World and Winter Wonderland can be authored without mapping. Category-only edits leave rules and eligibility equivalent. Configured team names and exact missing requirements appear in the UI. |
| 3. Publication and Arena integration | Connect resolved snapshots to existing preview, publishing, voting, and deployment services. Migrate a test cohort. | Independently published sibling games deploy the correct pinned world and game. A later Global edit leaves live versions intact. Private and public paths retain authorization, preparation, reservation, and cancellation behavior. Existing combat, checkpoint and race fixtures still work. |
| 4. Cutover and rollback rehearsal | Verify migration at production scale. Retire Game Mode Manager and mapping UI once parity and compatibility checks pass. | Every migrated publication retains equivalent playable inputs or has an attributed exception. Rollback preserves both legacy publications and newly authored draft work. Native Roblox multiplayer, device, and hosted-save checks pass for the release paths. |

Run targeted resolver, editor, revision, migration, and snapshot regressions in each phase. Before cutover, run complete JavaScript and Luau suites, syntax checks, and Rojo build. Track native Studio and hosted checks separately, including test-spawn safety, real destructible support removal, autosave across contexts, and multiplayer deployment of the selected publication.

## 7. Release-critical and deferred work

**Release-critical:** stable identities and inheritance; safe legacy reads and migration; scoped editor and undo/redo; reliable Global Save & Play; rule-derived readiness; plain-language validation; acknowledged autosave and the listed inspector improvements; category neutrality; immutable independent publications; matchmaking and private match parity; rollback and native verification. Remove the legacy UI only after these are verified.

**Deferred:** multiplayer co-authoring, visual three-way diff tools, nested inheritance or game templates, per-game terrain layers, asset sharing across worlds, advanced publication analytics, and new gameplay runtimes. Existing competitive or storage features outside this cutover remain separate initiatives.

## 8. Outstanding decisions and risks

| Decision or risk | Resolve in |
| --- | --- |
| How large worlds and rapid autosave interact with hosted limits, retries, and existing revision semantics. | Phase 1. Measure before choosing one record or partitioned storage. |
| Which physics and defaults need game-scoped overrides, and whether Global terrain properties should support any exceptions. | Phase 1. Specify typed merge rules and test each supported property. |
| What changes block a Global save versus leave a game draft incomplete. | Phase 1. Keep valid Global edits saveable, diagnose dangling game references, and block invalid publication. |
| How sandbox finds a safe position even in a partially built world, and what offer to show if none exists. | Phase 2. Validate collision clearance and provide a plain-language recovery path. |
| How to migrate compatibility-based pairings, names that collide, world ownership mismatches, and existing public identities. | Phases 0 and 3. Inventory real data and document owner-approved exceptions before cutover. |
| Whether public voting needs a legacy world stage during phased migration and how to roll back publication routing. | Phases 3 and 4. Exercise both formats using pinned snapshots and a staged live rollout. |

### Decisions resolved for Phases 0 and 1

Use one inheritance level. Global owns terrain/bounds. Rule defaults merge by rule key. An excluded entity keeps its dormant overrides. Keep retired instance and game IDs reserved. Permit saving incomplete competitive drafts but validate Global independently. Keep legacy storage and Arena records untouched during the additive rollout. There are no Phase 1 approval blockers.

Before Phase 3 cutover, request approval for bulk treatment of unassigned modes or ownership mismatches, any mapping that changes live rotation eligibility, and the production compatibility window and rollback cohort. No live record conversion is authorized by this implementation.

## 9. Progress checklist

- [x] Capture the proposed architecture, authoring examples, and implementation boundaries.
- [x] Approve the plan and reconcile the World Editor specification.
- [x] Inventory legacy schemas, pairing policies, and publication identities in source.
- [x] Deliver and verify the local resolver, diff persistence, and compatibility reader.
- [x] Phase 2A: Global sandbox Save & Play implemented and covered automatically.
- [ ] Phase 2A native and hosted acceptance checks.
- [x] Phase 2B: context switching, scoped edits, explicit save and reopen, and automated coverage.
- [ ] Phase 2B native and hosted acceptance checks.
- [x] Phase 2C: acknowledged autosave, inspector refinements, and dialog behavior.
- [ ] Phase 2C native and hosted acceptance checks.
- [x] Phase 2D: contextual game authoring, readiness, playtests, and automated acceptance fixtures.
- [ ] Phase 2D native Studio and hosted acceptance checks.
- [x] Phase 3 automated acceptance for independent publishing, public voting and provisioning, private launch, reserved-host restoration, and rollback.
- [ ] Phase 3 native Studio, hosted coexistence and operational rollback rehearsal.
- [ ] Complete migration, full regression runs, and native Roblox verification.
- [ ] Retire the legacy authoring UI after release acceptance.


## 10. Phase 1 verification and handoff

- **1A — Envelope and resolver complete.** Covered schema versioning, unchanged loading of the four legacy Arena example worlds, inheritance, category neutrality, typed patches, additions, exclusions, restoration, sibling isolation, stable IDs and reference diagnostics.
- **1B — Persistence complete.** Covered owner isolation, legacy reads with no writes, revision conflicts, identical retry after a lost acknowledgement, request replay rejection, retired IDs, incomplete game drafts and atomic rejection of invalid or oversized writes against an atomic in-memory adapter.
- **1C — Compatibility and build complete.** Ran the editor, private world, published world, HTTP adapter, private lobby, bridge, race and new authoring Luau groups, the 35-test JavaScript world-builder suite, Luau syntax compilation and Rojo build. These checks do not establish native DataStore or hosted save behavior for the new envelope.


### Phase 2A implementation and verification

- **Test → Save & Play Sandbox** flushes active text input, saves pending edits or reuses an acknowledged revision, and launches only that revision. **Choose Arena Game** loads Arena options separately. The old numbered-start launch contract and private Arena workflow remain available to their existing callers.
- [PlayerWorldService](../src/server/PlayerWorldService.luau) accepts an explicit sandbox launch for Studio and reserved-server bootstrap. It reuses legacy world validation and storage. The server checks staged collision geometry before installing the sandbox, prefers a safe authored start, and falls back to a bounded terrain and obstacle search. Temporary starts are runtime positions and are never written to the world document. A world with no safe candidate remains saveable and receives a plain-language launch error.
- Sandbox tanks use stock equipment. The sandbox bypasses owned loadout selection and disables configuration bays and competitive scoring. It uses the existing input, physics, projectile damage, asset destruction, and regeneration paths. Local exit removes temporary tanks and scenery and restores the prior battlefield.
- Automated coverage includes save acknowledgement and failure, separate Arena options, unchanged revision reuse, reserved-server handoff at the adapter level, a marker-free bridge with a stock tank beneath it, projectile impact and restored collision after regeneration, a blocked spawn, and Classic and Playground cleanup. The integration fixture supplies a mocked Roblox spherecast. It verifies the application damage and regeneration path and leaves native collision verification open.

Native and hosted acceptance still required:

- In Roblox Studio, time the full blank-world workflow on a clean session. Place two elevated platforms and a destructible bridge, set HP and regeneration delay, choose Sandbox, drive underneath, aim within the stock turret's range, shoot, and watch collision support disappear and return. Verify return to the exact editor draft and the prior battlefield. Run on a representative desktop and touch layout.
- Verify real spawn clearance under a deck, near moving assets, beside water, and on sloped terrain. A very high deck may require moving farther back before firing. Existing camera and turret limits still apply.
- In a published build, verify HTTP or DataStore save acknowledgement as configured, reserved travel and bootstrap of the exact revision, error recovery, multiplayer Team Test access, and durable world and Motor Pool records after leaving. Recheck legacy Arena Test and private match admission.

### Phase 2B implementation and verification

- The top-bar dropdown switches between **Global** and named games. **New game** and **Manage this game** handle creation, naming, category, duplication, and confirmed deletion. Categories affect only the editor labels. The working viewport and camera stay in place. Each context retains its selection where the referenced object still exists.
- [WorldEditorContexts](../src/shared/WorldEditorContexts.luau) derives only the changed properties from a resolved game preview. [WorldEditorGameContexts](../src/client/shell/WorldEditorGameContexts.luau) keeps scoped history in game differences, so undo and redo reapply to the latest Global instead of reintroducing stale inherited values. **Object actions** shows selected inheritance state and gives access to **Restore Global values**. **Excluded objects** lists restorable content without showing invisible objects on the map. Placed assets can use **Asset Color** inside a game. Drawn shapes use the existing shape color picker.
- Explicit **Save** and **Save As** acknowledge the legacy Global revision first, then save changed game differences against that revision using the Phase 1 store. Reopening reads the sidecar for the same saved world identity and resolves it against current Global. The writes span separate stores. A partial acknowledgement can leave newer Global geometry saved with older game differences. The editor keeps the pending game draft and can replay the same revision-bound save intent. A sidecar read failure leaves Global available and disables game authoring until reopen succeeds. Legacy JSON export carries Global only.
- Sandbox Save & Play and legacy Arena continue to use Global. Game-specific sandbox and rule composition are Phase 2D work. Published snapshots remain on the legacy route. No autosave, game-rule panels, publication migration, or legacy UI removal were included.
- Automated coverage exercises the two-platform and bridge workflow, property-only color changes, Global resizing, exclusion and restoration, game-scoped undo and redo after Global edits, game-local assets, duplication, rename and delete, explicit save and reopen, server revision checks and owner isolation, and fallback after a sidecar read fails. Seventeen targeted Luau regression groups, all 35 JavaScript world-builder tests, 261-file Luau syntax compilation, and the Rojo build passed.

Native and hosted acceptance still required:

- Repeat the bridge workflow in Roblox Studio at desktop, short landscape, and portrait or touch sizes. Check dropdown fit, names and categories, the asset tint preview, camera stability, selection, property restoration, and exact draft retention after a local sandbox return.
- On persistent providers verify Studio and Live DataStore access for the authoring sidecar, alongside the configured legacy Session, DataStore, or HTTP world provider as applicable. Exercise Save As, close and reopen, two-client revision conflicts, Global-save success followed by sidecar failure, and successful retry. Confirm the prior sandbox and Arena paths still launch from the expected Global revision.
- Verify durable final deletion and decide the cleanup policy for orphaned authoring sidecars before rollout. Legacy world deletion hides a sidecar by source identity. The sidecar is replaced only after a subsequent explicit game save confirms a different saved world identity. Creating or deleting game-local entities across an acknowledged save still follows the Phase 1 retired-ID contract.

### Phase 2C implementation and verification

The [world library](../src/client/shell/WorldLibrary.luau) runs a single save worker over detached snapshots. New World drafts and reopened saves debounce committed changes by 500 ms. The initial scratch draft and imports start autosaving after explicit Save. Context switches, World Settings, leaving or replacing a saved draft, and Save & Play wait for acknowledgement. Undo and redo remain editor actions and schedule saves through the same path.

Global and game revisions advance independently. An ambiguous Global retry is acknowledged only when the authoritative next revision matches the canonical requested content. Game retries use the original write receipt. If Global succeeds and a game write fails, the worker retains the game intent and retries it before advancing Global again. Conflicts preserve the in-session draft. Authors can use Save As to retain a separate copy or explicitly reopen to discard pending edits. The separate stores still permit a partially acknowledged commit.

The inspector uses **Name**, **Max HP**, and descriptive damage-source and destruction-behavior dropdowns. Starting HP becomes visible only when explicitly configured. Replacement, linked-section and regeneration fields appear when relevant. Dismissible dialog backdrops consume clicks. Existing Arena and sandbox launch paths remain in place.

Automated cases cover rapid edits, delayed responses during context switching, partial writes, lost acknowledgements, exact retry, conflict rejection, undo and redo, explicit Save with no changes, save and reopen, and inspector and dialog interactions.

Native Studio and hosted checks remain open. Verify focus loss on desktop, touch and controller, backdrop click isolation, and that long failure messages remain reachable at compact resolutions. In Studio and a hosted build, exercise sidecar permissions, real HTTP and DataStore acknowledgement and replay, concurrent writes, Save As recovery, and a failed game write after a successful Global save. Measure service calls under sustained editing and check the target debounce under native scheduling. No hosted test or deployment was performed in this increment.

### Phase 2D additional acceptance criteria

| Scenario | Acceptance criteria |
| --- | --- |
| Committed settings and rules | Teams, settings, scoring, objectives, and victory conditions use the existing scoped undo/redo and debounced save path. Save and reopen reproduces the rules. A failed game acknowledgement retains the pending game write without rewriting an acknowledged Global revision. |
| Binding changes an asset | Selecting a target that requires destructibility captures both the binding and the game-local destructibility override as one edit and one game revision. Undo restores both prior values. Redo reapplies both. Verify Global and siblings remain unchanged through save, reopen, undo, and redo. |
| Authoring in either order | Create a scoring rule before its zone, save and reopen, then place and bind the zone. Repeat zone-first. Incomplete requirements appear inline without blocking editing, saving, or sandbox preview. Invalid data is separately identified with the offending input and corrective action. Competitive launch and publication require a complete, valid configuration. |
| Immediate readiness | Pause save acknowledgement. Verify the compact panel updates from the working draft through rule edits, undo, redo, Global inheritance changes, exclusions, and restoration. |
| Contextual editing | A selected zone can show and edit its associated scoring rules where practical. Game Settings reflects the same records, IDs, and validation. Test focus-loss commit, outside-click cancellation without click-through, save acknowledgement, and contextual visibility of advanced controls. |

### Phase 2D implementation and verification

- Select a named game and open **Game Settings** from the context dropdown. Set player format and team names under Match, ordinary weapon and fall scoring rules under Combat, and configure a course under Racing. Add goals and victory conditions under **Scoring & objectives**. Categories remain organizational.
- Select a scoring zone, checkpoint, race start, or eligible asset and open **Object actions → Gameplay rules**. Edit its associated objective or bind the selected entity to an existing rule. The target picker supports search, select all, and route ordering. Binding a destructible target confirms the promotion in the picker and commits the binding and game-local asset changes as a single scoped edit.
- [WorldGameConfig](../src/shared/WorldGameConfig.luau) compiles declarative draft settings into the trusted Arena definition and computes the immediate readiness summary. The [contextual editor](../src/client/shell/WorldGameEditor.luau) uses the registered rule and goal descriptors. The [Arena test adapter](../src/server/ArenaMatchSetup.luau) validates the resolved world and mode and pins them for the existing editor test host. Full deployment clearance, geometry, and competitive compatibility remain server checks.
- **Test this game** launches the configured Arena preview when it passes validation. **Save & Play Sandbox** uses the acknowledged Global and game revisions when a game is active, and can run before competitive bindings are complete. Closing a preview uses the existing editor return workflow. Legacy Arena and publication remain available and use their original inputs.
- The automated fixtures cover Falling Bridges without required bridge bindings, Circuit Race, a scored zone combined with racing, category neutrality, incomplete draft persistence, competitive launch validation, and sandboxing an incomplete game. The editor fixture covers contextual binding, one-step undo/redo, autosaving the binding with the asset change, and readiness updating without waiting for a save.
- Regression verification covered 146 JavaScript tests, 102 Luau groups, syntax compilation of 263 Luau files, and the Rojo build. The Luau contact solver fixture used the exact pinned Git baseline supplied through `BW_CONTACTS_BASELINE` because the runner could not spawn Git inside the sandbox.

Native Studio and hosted acceptance remains open. Test the dropdowns, focus-loss commits, outside-click cancellation, marker association, and readiness layout at desktop and touch sizes. Replay the bridge, circuit and mixed scenarios with native physics and controllers. In a hosted session verify valid and stale Global/game sandbox revision handoffs and the reserved server bootstrap. Confirm autosave, partial-write recovery, and return to the expected editor context. Native publication and matchmaking migration are Phase 3 tasks.

### Phase 3 implementation and rollout

- In World Editor choose the named game, open **Game setup → Publish game**, and confirm the saved revisions. A publisher needs the existing Arena developer authorization and ownership of the saved world. The server loads the acknowledged Global and game-sidecar revisions, resolves inheritance and bindings, checks every declared format with existing competitive and deployment validation, and publishes one immutable catalog snapshot. Republishing advances only that game's pointer. Deleting or editing a draft has no effect on published versions.
- The additive `game` index in the existing Arena catalog is separate from legacy `mode` and `world` indexes. A stable publication ID is allocated for each owner, world source identity, and game ID. Each immutable version stores source revisions, resolved world, normalized mode, bindings and team names. The active pointer stores the format, world, category and restriction summary. The pointer update uses the existing compare-and-set publication contract.
- The public game ballot can contain both paired publications and legacy modes. Paired entries show the world, category, supported formats and restrictions. A winning paired entry proceeds to preparation with its pinned world. Legacy entries retain their world vote when applicable. Public queues still accept the existing symmetric team formats. Published individual races and other private-supported formats are available through private lobbies.
- In private Battle Arena select the published game and a supported format. The world, gameplay rules and restrictions are pinned to that version. Republish during a private lobby and its selected version remains available while the publication is active. The reserved host consumes the same immutable configuration, including the existing validated equipment snapshot and leases.
- Rehearse rollout with a test cohort alongside legacy records. Set `DisableWorldGameRotation` to true on `ServerStorage.BattleWorksStudio` and recycle the serving jobs to restore legacy-only public and private selection. Existing match snapshots remain usable, and authored drafts and publications remain stored. Clear the attribute and recycle jobs to restore new selection. The coexistence fixture exercises disable and re-enable, verifies pinned public resolution while disabled, and keeps the original legacy publication playable. Plan any production pairing conversion only after the hosted rehearsal and owner/rotation approval.
- Regression verification covered 146 JavaScript tests, 102 Luau regression groups, syntax compilation of 263 Luau sources, and a Rojo build. The Phase 3 fixtures exercise pinned public provisioning and reserved-host loading with test adapters.

Native acceptance is open. Publish both sibling games from the same hosted world and republish one while clients are in an active match or preparing. Verify actual DataStore revision reads and conflicts, text filtering, correct ballot cards at desktop and touch sizes, selected-world physics, Motor Pool restrictions, and reserved-server travel and reconnection across Roblox servers. Verify the public paired and legacy voting paths, the private pinned launch, lease cleanup after cancellation, and the operator rollback with a Studio or hosted test cohort. No production data was converted.

### Recommended next request

> Implement Phase 4 only. Inventory live legacy pairings and compare their resolved rules, objective bindings, equipment restrictions, and playable formats with candidate world-game publications. Obtain approval for ownership exceptions and rotation changes. Rehearse hosted cutover and rollback on an isolated cohort while preserving both catalogs and authored drafts. Complete native Studio and multi-server verification, then retire the legacy authoring UI only after cutover acceptance.
