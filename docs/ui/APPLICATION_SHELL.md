# BattleWorks application shell

Battle Royale reuses this shell: **Main Menu** is available on foot and in tanks, and its first option is **The Playground**, which rejoins the same arena on foot. Leaving releases occupancy and stops active commands; other players continue. Controller B remains tank exit during Royale gameplay.

The lobby workflow below describes **Classic** mode. Battle Royale is now the default startup; select `GameMode=Classic` to use this workflow. See the [Arena runtime contract](../arena/RUNTIME.md) for public tanks and on-foot admission.

Players arrive at the Main Menu. Play BattleWorks opens the lobby; Enter Battle
requests admission to the existing simulator. Main Menu in the battle HUD (or
Xbox B when no text field is focused) leaves the battle and returns home.

The main menu has exactly this order:

1. Play BattleWorks
2. Garage
3. Store
4. Separator
5. World Editor
6. Preferences
7. Manuals

Battle History is available from the lobby. Garage, Store, Battle History,
Preferences and Manuals currently have separate placeholder
modules with a return action. World Editor now hosts the [in-game builder](../world-editor/WORKFLOW.md) in its own private viewport scene. The existing Studio World Builder and the
in-battle BW editor/handbook are still available through their original paths.

## Motor Pool

Open **Motor Pool → My Tanks**, select an owned tank, then choose **Equipment** or an overview callout. Select an installed equipment category to inspect eligible owned instances. **Equip Selected** stages a change and updates the installed list immediately. Swaps and transfers require confirmation. Optional scanners and the Mesh can be removed. Reservations and restrictions appear on the affected equipment. On compact screens, **Back to categories** returns to the installed list. Use **Bus Configuration** to adjust power and tuning.

Candidate rows identify available inventory and show the source tank and mount for assigned equipment. Labels on the selected tank follow the current draft. Moving a device between mounts on that tank requires **Confirm move** before the draft changes.

Use **Bunny Code** to compare owned programs and compatibility. **Open in Bunny IDE** edits source, and **New program in Bunny IDE** starts a new owned program. **Use in draft** stages the program name and source for assignment. **Apply** validates and saves pending configuration changes. The **Save** action beside the tank name saves the name separately. **Close** returns to the tank overview and prompts before discarding changes. **Test on the Training Grounds** uses the selected tank’s saved configuration and offers to save pending changes first.

Opening tank configuration from Battle Arena retains the originating match setup or lobby. **Back**, **Close**, and **Return to Arena** use the same return path and protect unapplied changes. The Arena-origin visit prefers retracted dog tags across Motor Pool workspaces, including Inventory. The player can still toggle the case manually. Confirm readiness in the lobby after returning. On timeout the Arena uses the latest eligible saved build, and Motor Pool retains unapplied changes.

## Module boundaries

| Module | Responsibility |
| --- | --- |
| `src/client/init.client.luau` | Compose the existing gameplay client, session and shell. |
| `src/client/BattleClientHost.luau` | Lazy, single-instance battle client activation; menu startup creates no battle UI or input. |
| `src/client/BattleClient.luau` | Existing simulator client wiring, HUD, renderer registry, input, BW UI and battle camera. Exposes `setActive(boolean)`. |
| `src/client/shell/ApplicationShell.luau` | Screen registration, composition, presentation visibility, keyboard and Xbox navigation. |
| `ScreenManager.luau` | Central lazy screen creation, transitions, instance reuse and destruction. |
| `ShellView.luau` | Responsive card, scrolling content, shared typography, buttons and selection lifecycle. |
| `GameplaySession.luau` | Client admission state and monotonic enter/leave request IDs. |
| `MenuBackground.luau` | Static, local viewport presentation of existing arena scenery. |
| `ShellMainMenu`, `ShellLobby`, `ShellBattle` | Main menu, working battle admission and gameplay lifecycle adapter. |
| `ShellGarage`, `ShellStore`, `ShellBattleHistory`, `ShellWorldEditor`, `ShellPreferences`, `ShellManuals` | Independent extension points for future features. |

All paths in the table after `BattleClient` are under `src/client/shell/`.

## Screen contract and extension

Each screen module exports `new(context)`. Its instance implements:

- `enter(params)`: reveal or activate the screen and establish initial focus.
- `exit()`: hide it, release focus and suspend screen-owned activity.
- `destroy()`: disconnect its listeners and destroy its owned UI/resources.

`ScreenManager` calls `exit` before the next screen's `enter`. Instances are
created lazily and reused. Screens do not own their own top-level navigation
stack or create additional copies on each visit.

Menu focus is local: arrows/D-pad choose an index and scroll/highlight its button;
Enter/controller A activates it. Shell buttons are excluded from native GUI
selection. The Windows Studio log stopped inside a `GuiService.SelectedObject`
assignment, so no menu entry or navigation path writes that property. See
[startup investigation](../troubleshooting/STUDIO_STARTUP.md).

`context.parent` is the UI container. `context.navigate(name, params)` routes
through the manager. `context.home()` returns to Main Menu and cancels pending
admission or leaves an active battle. `context.join()` requests battle entry;
it does not activate gameplay locally. `context.session` and `context.gameplay`
are used by the dedicated battle adapter.

A typical future screen can continue using the common view:

```lua
local View = require(script.Parent.ShellView)
local Garage = {}
function Garage.new(context)
    local screen = View.new(context, "Garage", "Your vehicle workshop.")
    -- Add garage-owned content here. Keep selection/data separate from UI.
    screen:back()
    return screen
end
return Garage
```

Replace the appropriate placeholder module while keeping its registration key.
If adding asynchronous data loading, cancel or ignore stale results after
`exit` and disconnect them in `destroy`. Screen work must not run battle
controls or mutate shared arena objects.

- **Garage:** add loadout presentation and validated persistence as a future
  feature; keep ownership as a collection of tanks per player.
- **Store:** add a separate future purchase/data service. No purchase flow exists
  in this shell.
- **Battle History:** add real history retrieval later. The current screen reads,
  records and saves no battle data.
- **World Editor:** extend the current in-experience authoring adapter (see the
  in-game builder guide). Preserve the existing compiler/world-selection pipeline.
- **Preferences:** introduce explicit settings state and persistence later.
  Existing in-battle Input mode selection remains unchanged.
- **Manuals:** supply content modules or reuse the existing BW handbook later;
  avoid duplicating interpreter rules in navigation code.

## Static background and future replacement

There is no working replay recording/playback implementation in this repository.
The current shell implements neither. `MenuBackground` takes a one-time static
copy of available Floor, Boundary, Environment, WorldScenery and CenterStick
geometry into a client-local ViewportFrame with static folders. It never copies tank
hitboxes, target actors, projectiles, scripts, sounds or emitters. Clones are
anchored, non-collidable and non-queryable; gameplay attributes are stripped.
The capture is bounded to 600 parts, cached across screens, and refreshed only
on a map revision. There is no background simulation or per-frame camera loop.

The viewport has its own fixed oblique camera, warm directional light and a dark
readability overlay. It does not change `Workspace.CurrentCamera`. Authored
terrain and available mesh parts come from the existing loaded arena, rather
than invented battle data.

`ApplicationShell.new(..., presenter)` accepts a presenter with `enter()`,
`exit()` and `destroy()`. A future replay presenter can implement that interface
and own its playback scheduling internally. Navigation will not need to know
about replay selection, storage or playback. Such services, most-recent replay
selection, demonstration replay fallback and looping are all deferred.

## Battle admission and isolation

The additive `TankNetwork.BattleSession` remote accepts only `Enter` or `Leave`
and a positive monotonic integer request ID. Replies are private acknowledgments:
`(requestId, inBattle, optionalMessage)`. Enter is rate limited to once per second
when creating a new participation. Leave is not rate limited, so cancellation is
always available. Older requests and acknowledgments cannot overtake newer ones.

`Players.PlayerAdded` now registers presence only. Admission calls the same
existing tank-spawn path. Ownership remains a per-player collection; no
exactly-one-tank assumption was introduced. Menu startup constructs no battle client UI/camera and does not wait for the optional editor library. Menu players have no tanks,
programs, projectiles or collision bodies and cannot affect multiplayer mode
selection. Returning to the menu uses the same collection cleanup as disconnect:
stop programs, destroy owned hitboxes/tanks/shells and remove battle membership.
Re-entry advances tank lifecycle generations so existing clients replace old
renderers, even across rapid leave/re-entry between snapshots.

The simulator's physics, BW interpreter, world loading, input contract, snapshot
format and gameplay remote paths are retained. Their existing owner checks
reject menu players because no owned battle collection exists.

The client suspends all input providers, hides every battle GUI (including BW
and Studio camera tools), clears renderer models, closes text focus and restores
camera pose, subject, type, field of view and field-of-view mode on exit. While
inactive it never sends gameplay intent, updates the battle camera or renders
battle shot effects. Snapshots may still arrive, but cannot activate gameplay.
Only an acknowledgment matching the current admission request can do so.
Held keyboard keys, touch captures and gamepad triggers are reset on transitions.
BW source buffers remain in the existing session-local editor; active server
programs are stopped when leaving.

## Verification and native acceptance

Run `node scripts/check.mjs /path/to/luau-web/src/index.js` for all existing
suites and the new shell groups:

- `ApplicationShell.spec.luau`: exact menu order/separator, screen lifecycle,
  lazy reuse, keyboard/Xbox routing, canceled/denied admission, presentation
  isolation and safe static scene capture.
- `ShellServerIntegration.spec.luau`: real production-server presence/admission,
  invalid/stale requests, rate limits, menu action rejection, multiplayer
  isolation, cleanup and lifecycle generations on re-entry.
- `ShellClientIntegration.spec.luau`: production client with real input/BW UI,
  hidden gameplay layers, camera restoration, ignored late effects/snapshots,
  keyboard/touch/gamepad paths and held-input cleanup.

Build without replacing a developer's existing place:

```sh
rojo build default.project.json -o /tmp/battleworks-shell.rbxl
rojo build default.project.json -o /tmp/battleworks-shell.rbxlx
rojo build world-builder.project.json -o /tmp/battleworks-shell-world-builder.rbxm
```

Verified in this workspace: 75 Node tests, all 27 Luau test groups, syntax
compilation of 92 source files, both place formats, the world-builder plugin
build and `git diff --check`. New shell suites passed 45 navigation/background,
120 server-isolation and 16 production-client assertions.

Native Roblox Studio still needs these checks:

1. Start two clients. Both must start at Main Menu, with readable static scenery
   and no tanks. Verify exact menu order and all placeholder return paths.
2. Enter only one client. Verify the other stays in the menu and cannot influence
   movement, targeting or the solo lifecycle. Enter the second client and verify
   the existing shared combat, BW execution, damage and respawn.
3. Return while driving, firing, entering BW text, or running a program. Verify
   tanks/shells disappear for the other client, every battle UI closes, the static
   view returns, and re-entry has fresh controls and renderer generations.
4. Cancel entry immediately; repeat enter/back with network latency emulation.
   Delayed acknowledgments must not reopen gameplay. A rate-limited retry should
   show the lobby message and permit retry or Back.
5. Check mouse/keyboard, touch emulation, device safe areas, short landscape
   windows, scroll reachability and Xbox D-pad/A/B navigation. Verify the return
   button is clear of touch sticks and B does not hijack focused text entry.
6. Repeat using an authored World Builder world. Inspect static mesh/texture
   rendering, camera composition and map-revision refresh; check Studio camera
   tools and BW editor panels never remain visible in menus.

Mock tests and Rojo builds do not verify native rendering, asset permissions,
selection/scroll behavior, CoreGui interactions or actual network delivery.

The Motor Pool Equipment tab reserves its full content area for installed and available equipment, with a model preview in the detail pane when supported. Other Motor Pool engineering tabs can use the static corner thumbnail. The tank overview keeps its rotatable preview and equipment callouts. On wide screens Appearance shows a larger preview alongside the paint controls.

### Motor Pool redesign

My Tanks opens on a scrollable gallery. Selecting a tank opens its inspection workspace. Inventory, Packages, and Fleet Themes have their own workspaces. Platoons reserves a navigation label for a later release.

My Tanks uses actual configured vehicle previews and opens the selected tank’s overview. The tank tabs reuse the existing equipment workflow, Bus Configuration workbench, BW editor, and paint controls. Inventory filters owned equipment and BW programs by category and name, with assignments routed to the selected tank’s equipment editor. Asset categories without runtime support display their planned status.

Packages shows the selected asset collection and supports editing and membership across tanks, equipment instances, and BW programs. Deployable saved builds remain available in the tank’s Package Membership tab. Fleet Themes edits one shared three-color palette and previews inherited and individually painted tanks together. The per-tank Appearance tab can opt in or out of inheritance while retaining saved individual paint.

Native verification should cover wide and compact viewports, keyboard and touch navigation, viewport rendering and asset previews, equipment transfers, unsaved draft navigation, package membership across categories, saving a fleet theme, and reopening a tank after switching routes.


Motor Pool uses the immersive standard-shell mode, with a compact BattleWorks masthead, a single workspace rail, and a Main Menu return. Inventory has a horizontally scrollable category strip, a paged catalog manifest grouped by equipment type, and a separate inspection panel for individual owned instances. The weapon, sensor and mobility previews isolate their geometry from the existing tank renderer. Other equipment uses catalog information and category icons. Review this shell and Inventory in Studio before redesigning the remaining workspace layouts.

## UI consistency audit and delivery plan

The audit covers the routes in `UI/Routes`, the secondary and legacy shell routes, direct client GUI construction, and the Studio World Builder. The visual target is [Configure Tank concept](../../references/config_mockup.png). Evidence below is from source inspection and targeted automated fixtures. No running Roblox client or Studio renderer was available for this audit. The existing Studio build, mockup and source establish what to inspect, while clipping severity, contrast, animation, touch hit testing and visual fidelity still need native review.

### Interface inventory

Complexity refers to a focused change on the listed surface. Priority uses **P0** for MVP usability and state risks, **P1** for MVP consistency, **P2** for low-risk polish, and **Later** for post-MVP or restricted tooling. The shared component and suggested change are listed together.

| Interface and implementation | Inconsistency and recommended reuse | Complexity / priority / regression risk |
|---|---|---|
| Global shell and dog-tag menus, `UI/App`, `Router`, `Responsive`, `Standard`, `DogTagMenu`, `Header`, `Footlocker`, legacy `ApplicationShell`, `ScreenManager`, `ShellMainMenu` | Mode-specific retraction and immersive routes change available navigation and focus. Keep the artwork, standardize Back and focus restoration through the existing router and scope. Verify transitions to and from Motor Pool, gameplay and editor. | M / P0 / High, input and route ownership |
| Home dossier, Personnel, assignment and progression, debrief/sample replay and developer entry, `Pages/home/main`, `Preview` | Paper cards have separate typography and actions. Retain the dossier and clarify sample replay and empty or not-yet-assigned states with common feedback. Keep the gallery entry scoped. | S / P1 / Medium, onboarding and authorization |
| Training Grounds entry and owned-tank chooser, `Pages/battle/main`, `UI/TrainingGrounds`, `ShellLobby`, `GameplaySession` | Picker, lobby and entry notices use different action and return vocabulary. Use shell selection rows and clear pending, cancel and no-tank states. | M / P0 / High, duplicate or delayed admission |
| Training Grounds on-foot and tank HUD, deployed status, scoreboards, Manual/Auto, reset, exit, mode and configuration notices, Proving Grounds controls, `RoyaleClient`, `BattleClient`, `PlaygroundPresentation`, `TankSelector` | Separate positioning, repeated prompts and competing corners. Establish safe HUD lanes and consistent feedback using existing control ownership. | M / P0 / High, input and seat handoff |
| Aim mode, target selection, touch drive/aim, keyboard and controller actions, `MouseAimView`, `AimTargetSelector`, `TouchInput`, `InputController`, `KeyboardMouseInput`, `GamepadInput` | Mixed hit sizes and focus rules, particularly near chat and the configuration dock. Share target metrics and visual focus without rerouting drive or fire. | M / P0 / High, accidental movement or fire |
| Chat dock, messages, input and connectivity, `PlaygroundChat`, `PlaygroundChatState` | Custom frame around Roblox-native text chat. Align dock and feedback styling while preserving native moderation and focus. | S / P1 / High, interception of text and gameplay keys |
| Configure Tank Programs, code, console, confirmation, diagnostics and guide, `BWIDE`, `BWEditorWindow`, `BWLibraryView`, `BWHandbookView` | One shell exists. Fixed offsets and local overlays still need the compact-layout and dirty-state fixes below. Reuse editor focus and library actions. | L / P0 / High, source, autosave and invocation state |
| Blue-zone hardware, buses, appearance, rename, starter confirmation and picker, `ShellGarage`, `TankBayWorkspace`, `HardwareWorkbench`, `HardwareDeviceViews`, `TankColorPicker` | Embedded chrome and temporary/owned states differ. Use the shared footer, compact workbench layout and existing role restrictions. Keep device colors and scanner direction controls. | L / P0 / High, saved tank and starter assignment |
| Motor Pool gallery, overview, equipment comparisons and transfers, bus, BW, appearance, progression, saved builds and deploy confirmation, `MotorPoolView`, `TankInspectionPreview` | Gallery and rail are distinct but editor tab density, compact preview and confirmation differ from Configure Tank. Reuse action footer and feedback, preserving draft and Arena readiness. | L / P1 / High, inventory and staged changes |
| Inventory categories, instance detail, assignment handoff and Program Library management, `MotorPoolAssets` | Selection and status are custom; compact detail and return position need native checks. Use common cards, selected rows, empty states and destructive confirmation. | M / P1 / Medium, instance identity |
| Packages collection list, details, create/edit/cancel/delete and Fleet Themes preview, `MotorPoolAssets` | Different edit rails and pending statuses. Reuse selection rows and confirmation, preserve category selections and fleet versus individual paint. | M / P1 / High, membership and appearance |
| Public Arena queue, game/world votes, ready-up and Motor Pool handoff, `Pages/competitions/main`, `UI/TrainingGrounds` | Compact text-first status, route-specific controls and asynchronous readiness. Reuse status and action footer, keep vote and readiness authoritative. | M / P0 for navigation, P1 for visual / High, admission |
| Private Arena browse/invite/join, rules, roster/tank choices and readiness, `Pages/competitions/main`, `ArenaModeFields`, `ArenaModeWorkspace` | Selection and rule controls differ from editor and Motor Pool. Reuse form and roster presentation while preserving participant and publication constraints. | M / P1 / High, lobby authority |
| Arena in-match score, objectives and race markers, results, return and queue again, `ArenaMatchView`, `Pages/competitions/main` | Text aggregation can obscure race splits, objective progress and settlement status. Separate score, XP, credits and pending results in the existing summary. | M / P1 / High, objective and settlement correctness |
| In-game World Editor object/terrain/audio/markers tools, tooltips, inspectors, history and confirmations, `WorldEditorView`, `WorldEditorPresentation`, `WorldEditorController`, `WorldEditorSkin` | Strong established visual language, with fixed tool and inspector areas and many operation-specific overlays. Reuse tokens and focus primitives first. Keep the World Editor UI contract and shortcuts. | L / P0 for clipping or focus, P2 for decorative polish / High |
| My Worlds, saved-world browsing, creator prompts, Save & Play, game context and inheritance dialogs, `WorldLibrary`, `WorldPickerRows`, `WorldEditorGameContexts`, `WorldEditorAccess` | Different Back/Cancel labels and fixed vertical offsets in the world library. Reuse confirmed workspace exits, status and bounded lists. | M / P0 / High, dirty drafts and revision conflicts |
| World Editor Game Rules, goal and binding selectors, publication, Team Test and test possession, `WorldGameEditor`, `WorldGameRuleSections`, `ArenaEditorDialog`, `ArenaModeWorkspace` | Multiple local styling helpers and nested selection surfaces. Extract only common fields and dialogs after preserving test isolation and the existing draft/publication contracts. | L / P1 / High, wrong context or version |
| Specific Tank Start configuration, equipment and BW source, `SpecificTankEditor`, `HardwareWorkbench`, `TankInspectionPreview`, `BWIDE` | Standalone full-size draft dialog and separate source window. Reuse the shared shell and draft-only BW embedding when practical, keeping local Apply undoable. | M / P1 / High, accidentally writing player records |
| Innovation Lab catalog and return flow, `ShellInnovationLab`, `RoyaleClient` | Experiment entries and gameplay return have their own vocabulary. Use common cards and route feedback while preserving the Studio/hosted context. | S / P2 / Medium |
| Secondary shell screens for settings/preferences, manuals, battle history and store, `ShellPreferences`, `ShellManuals`, `ShellBattleHistory`, `ShellStore`, `ShellView` | Shared shell with special labels and placeholder content. Align active screens and mark unavailable destinations. Leave economy and replay features out of the audit implementation. | S / P2 / Low to medium |
| Placeholder routes, `Pages/campaign`, `replay_lab`, `gear`, `commissary`, `engineering`, `program`, `settings`, `supply` | These mounts have no body. Campaign and Gear remain visible. Replay Lab is disabled in the route configuration, including direct navigation and Home actions. | S / P0 for exposed blank routes / Low, navigation |
| Studio and developer tools, `TankClassGallery`, `CameraTestPanel`, `CameraDebug`, `SpeedDebugHud`, `UIDemo.client`, developer autosimulation controls | Distinct diagnostics and overlay sizing are acceptable. Retain developer gates, avoid player HUD collisions and consolidate status styling only when useful. | S / Later / Medium, Studio access boundaries |
| Studio World Builder plugin and its asset catalog, form, preview and status, `studio/world-builder/init.server`, `EditorState`, `Preview` | Qt-like dock constraints and custom widget factory differ from player UI. Share semantic labels and palette where suitable after player MVP. | M / Later / Medium, Studio docking and asset workflows |
| Platform-managed prompts, native Roblox text chat and CoreGui | Respect native platform accessibility and moderation. Standardize surrounding player feedback and test layer order without replacing native controls. | S / P1 for integration / High, platform behavior |

### Independent Configure Tank findings

| Tab | Source-supported behavior | Finding and verification still needed |
|---|---|---|
| Programs | Dedicated content without source editor. New, Open Selected, Save, Save As, autosave, compatibility filter and save/discard prompt reuse library operations. | At the 260 px window minimum, content is 150 px high and the list uses content height minus 164 px. This is a source-confirmed unusable list size. Verify compact browsing, filter and first-save naming visibility. |
| Hardware | In-zone installed cards use catalog names. Permitted stock mobility and weapon, starter claim and ownership rules remain in Garage. | Fixed three-column cards with glyphs fall short of the mockup's equipment preview hierarchy. Check long names and distinguish in-zone editing from the out-of-zone diagnostics path. |
| Bus | Existing segmented allocations, color associations, per-bus assignment, tuning and sensor controls remain wired. | At compact widths the side-by-side workbench can leave narrow sliders. Outside the bay Bus and Hardware share the same fallback, so the tab should show why controls are inspection-only. Test a multi-bus tank under touch and a borrower role. |
| Appearance | Rename, palette, custom picker and tank preview reuse Garage. The saved palette and its existing ammunition use remain authoritative. | Existing controls stack vertically and the preview can consume most of the viewport. The custom picker is a nested surface. Check keyboard, touch and whether borrowed or out-of-zone restrictions are discoverable. |
| BW Code | Source, console, execution status, undo/redo, Run and Stop use the existing editor. Tabs change visibility without starting or stopping BW. | At the configured minimum the source region is approximately 7 px high before the gutter and console. Fixed metadata/log controls converge around the editor. Provide an explicit source minimum and a collapsible or switchable console in compact mode. |
| BW Guide | Existing handbook contents and export are embedded, with a topic rail and no separate Close button. | The narrow navigation rail and long monospace-derived content need readability tests. Verify export, selecting the link, and focus leaving the Guide. |

The six tabs have one top-level window, content and footer in `BWIDE.configureWorkspace`. Dragging still uses `BWEditorWindow`. The embedded Garage holds its own draft and scrolling content, but its actions are reparented into the shared footer. Window geometry is stable on tab selection in the fixture. Closing the shared window ends the bay lease. `ShellGarage.enter` initializes a new draft on reopening, so unapplied bus, hardware and color edits can be discarded without a prompt. Preserve or explicitly resolve that draft on ordinary close. Lease loss should retain the existing authority boundary and report that edits were not applied.

### Findings by severity

- **Critical usability:** The configured minimum makes the Programs list and BW source effectively unusable. A normal close can silently discard pending bay edits. Treat unreachable actions or input leakage found in native HUD, editor or admission testing as release blockers.
- **High visual priority:** The six-tab shell is a useful baseline, but button states, card hierarchy, status, headers and focus still differ across the frequently used shell, Motor Pool, Garage and Arena surfaces.
- **Minor cosmetic:** Align icon sizes, row spacing, border treatment and empty-state language after layout and lifecycle behavior are stable.
- **Post-MVP:** Broader Studio plugin or diagnostic restyling, animation polish and richer layouts for inactive routes can wait.

### Prioritized implementation plan

Deliver Phase 1 as a thin foundation and start the measurable Phase 2 fixes in the same milestone. Keep role-specific controls and transitions in the owning systems.

| Phase and work item | Player impact / effort | Dependencies and regression risk | Acceptance / release |
|---|---|---|---|
| 1a. Central token roles and a small button, tab and footer style adapter in `UI/Theme`, `ShellView` and `WorldEditorSkin` | High leverage / S | Preserve the editor's semantic colors and BattleWorks artwork. Low to medium, theme contrast. | Configure Tank and one shell screen use the same focus, disabled, selected and primary states. MVP. |
| 1b. Shared shell layout and confirmation primitive through `UI/Responsive`, `PageScope`, `BWEditorWindow`; pilot in Configure Tank and Motor Pool | High / M | 1a. High, input capture, focus restoration and draft semantics. Configure shell controls provide policy callbacks. | Stable header/content/footer, one dismissal, safe drag bounds, and named confirmation with keyboard/touch focus return on both pilots. MVP. |
| 2a. Make Configure Tank readable and navigable at compact sizes in `BWIDE`, `BWLibraryView`, `TankBayWorkspace`, `HardwareWorkbench`, `BWHandbookView` | Critical / M | 1a and shell measurements. High, nested scrolling and autosave while running. | At 320×568 portrait and 568×320 landscape all six panels have a usable body and reachable actions. Verify two bus topologies, scrolling, custom picker, Guide export and running source across switches in Studio. MVP. |
| 2b. Protect unapplied bay and tank work on dismiss/return in `ShellGarage`, `BattleClient`, `MotorPoolView`, `BWLibraryView` | Critical / M | 1b; distinguish ordinary close from forced lease loss. High, authorization and stale network responses. | Dirty ordinary close can save, discard or cancel where authorized. A lease change never applies old edits to another tank. Test tab navigation, respawn, save failure and late acknowledgements. MVP. |
| 2c. Clarify admission, return and unavailable routes in `Router`, `TrainingGrounds`, `Pages/competitions/main`, `WorldLibrary` | High / M | Shared pending/error feedback. High, queue, editor save and teleport states. | Back restores selected tank or originating lobby/editor. Every reachable placeholder explains its state. Resume or retry after failed travel without duplicate admission. MVP. |
| 2d. Resolve HUD and text focus collisions in `RoyaleClient`, `TouchInput`, `PlaygroundChat`, `InputController` | High / M | Safe-area metrics from 1b. High, fire/movement and Roblox-native input. | Compact screenshot and touch play show reachable HUD actions. Editing or chat never drives, fires, ejects or opens another window. MVP. |
| 3a. Apply shared styles to Home, entry chooser, Motor Pool and Configure Tank content cards | High / M | Phase 2 layout gates, reusable previews, shared action patterns. Medium to high, viewport framing and tank draft state. | Review side-by-side native captures against the concept. Real tank and component visuals, clear hierarchy and recognizable selection at compact and wide sizes. MVP. |
| 3b. Restyle Arena lobby, readiness, results, progression and gameplay notices using `ArenaMatchView`, shell rows and semantic status | High / M | 1a and 2c. High, visibility and authoritative scoring. | Public/private flows use consistent verbs and outcomes. Score, rewards, race states and pending settlement are distinguishable. MVP. |
| 3c. Apply common form/status styling to `WorldGameEditor`, `ArenaEditorDialog`, `SpecificTankEditor` and My Worlds | Medium to high / L | Existing World Editor UI contracts and draft-only editor patterns. High, publication and undo. | All affected creator flows keep validation, pending-write recovery, undo, revision pinning and editor-test access; native keyboard/touch smoke test. MVP for broken flows, remaining visual work can follow. |
| 4a. Align manuals, preferences, lab and secondary screens. Polish icons, microcopy and empty states | Medium / S | Phase 1 tokens and route inventory. Low to medium. | Existing options and navigation remain reachable and unavailable states are truthful. Post-MVP unless a usability issue blocks MVP. |
| 4b. Harmonize developer tools and Studio plugin where there is demonstrated reuse | Low for players / M | Stable player-facing components. Medium, Studio tooling scope. | Existing developer gates and workflow intact. Defer animated transitions, complex UI abstractions, and speculative screens. Post-MVP. |

**Quick wins.** Standardize Close versus Back labels, explain blue-zone-only controls, remove redundant visible close actions, give the current tab a readable focus and selection cue, add truthful empty states to reachable placeholders, and pair device colors with their existing labels. Take fixes requiring viewport or state changes through the Phase 2 regression gate.

**Completion gates.** Phase 1 ships after two consumers prove each abstraction and legacy input still passes. Phase 2 requires native compact/wide checks and targeted state and focus regressions before visual sign-off. Phase 3 requires approved native captures and successful player flows in Training Grounds, Motor Pool, Arena and World Editor. Phase 4 closes tracked polish and confirms restricted tools remain gated.

**Automated baseline.** Checker groups 24, 28, 44, 66, 84, 101 and 105 passed during the audit. These cover shell navigation, editor controls, Configure Tank transitions, bus and garage, Motor Pool, named Games and Specific Tank Start. Native Studio review remains open for visual hierarchy, clipping, touch/keyboard/controller focus, viewport/model scale, drag bounds and overlapping HUD or modal layers.


### Phases 1–2 Studio handoff

The first implementation uses shared interaction tokens and confirmation actions in Configure Tank, Motor Pool and the legacy shell. Configure Tank's compact view splits library controls from its list, exposes a Source/Console switch and stacks the embedded bus workbench when narrow. Pointer dragging clamps to the viewport. Ordinary close prompts before discarding bay edits. A lost lease closes the bay and reports unapplied changes without submitting them to another tank. The visible configuration window suspends physical input and prevents eject/cycle shortcuts. Training Grounds retry and back actions are explicit, and placeholder routes identify unavailable content.

Studio acceptance remains open. Check 320×568 and 568×320 safe-area layouts, all six tabs with a running program, bay Apply/Discard/Cancel under delayed responses, mouse and touch drag after rotation, and gamepad or touch access to dismissal. Check owned-tank return, World Editor Save & Play, Arena preparation and failed travel in a hosted session. Phase 4 remains queued.


### Phase 3 Studio handoff

The left chain and dog tags remain the primary navigation on standard pages. Motor Pool keeps them at viewport widths of 900 px and above. Smaller viewports use the full canvas with a Main Menu action in the Motor Pool masthead. Arena uses the dog tags for Home and retains a dedicated Back to World Editor action for editor-origin sessions. Gameplay menus share a left HUD position. Exit Tank, Back to Editor and Motor Pool retain their destination-specific labels.

The shared interaction palette follows `references/config_mockup.png` in the Configure Tank panels, BW code and bus surfaces, Training Grounds entry, Arena lobby and HUD, and creator forms. Home retains its dossier artwork. The Motor Pool references guide the olive and brass frame, equipment wells, and real model previews. The World Editor retains its industrial tool chrome and marker-specific colors.

Review in Studio at desktop and compact sizes. Compare the Motor Pool above and below 900 px, verify Home and Arena navigation, and confirm Main Menu stays accessible on foot and in a tank. In Configure Tank, switch all six tabs during execution, check drag and scroll, and inspect equipment and bus colors. Open Game Rules, My Worlds and Specific Tank Start, then exercise Save & Play and return. Visual acceptance requires native rendering review.


### Design gallery gate

The developer gallery was approved as the visual standard. The [design standards](FRAMEWORK.md#design-standards-v10) now govern player-facing migration. Gallery approval and production visual acceptance are separate gates.


## Persistent navigation route audit

The table records the starting navigation and intended defaults. The routed shell applies its defaults on entering an activity; focused Motor Pool inspection can request retraction without leaving the route. A player's case toggle controls the current presentation within that activity. Viewport reflow preserves that selection when possible.

| Route or activity | Current navigation | Proposed default |
|---|---|---|
| Home | Routed dossier with standard shell | Expanded |
| Training Grounds roster, loading and retry | Playground shell and local recovery actions | Expanded |
| Training Grounds on foot and in a tank | Gameplay HUD return action | Retracted |
| Blue-pad Configure Tank, BW library/code/guide and shared in-world configuration | Workspace over gameplay, with local dismissal | Retracted |
| Motor Pool overview and browsing, including My Tanks, Inventory, Packages and Fleet Themes | Immersive Motor Pool with wide shell rail or compact local exit | Expanded |
| Motor Pool tank configuration, package editing and launched shared editors | Motor Pool-local workspace and shared editors | Retracted |
| Battle Arena queues, invitations, public/private lobbies, ballots, readiness, and results | Routed Arena shell with editor-origin Back where applicable | Expanded |
| Arena active match, race, spectator or reconnect into play | Gameplay HUD and match-specific return | Retracted |
| World Editor landing and My Worlds browser | Standard shell and creator dialogs | Expanded |
| Active World Editor, Game Rules, Specific Tank Start and other authoring tools | Editor shell retracts while working in the viewport | Retracted |
| World Editor Save & Play, sandbox, Arena test and possession | Gameplay or editor test HUD with Back to Editor | Retracted |
| Campaign, Gear | Routed availability screens | Expanded |
| Supply, Commissary, Engineering, Program, Settings | Secondary routed availability screens | Expanded |
| Legacy shell MainMenu, Lobby, BattleHistory, Store, Preferences and Manuals | Legacy ScreenManager and local Back actions | Expanded |
| Legacy Garage and WorldEditor inside an active workspace | Legacy local Back and Close actions | Retracted |
| Classic Battle and authored gameplay, Playground, Innovation Lab experiments | Gameplay HUD, lab-specific return | Retracted |
| Innovation Lab catalog | Legacy selection screen | Expanded |
| Tank Class Gallery and UI Design Gallery | Home-scoped developer inspection | Retracted while inspecting |
| Modals, confirmation dialogs, notifications and local popups | Owned by the current route | Inherit the current state. A modal locks shell interaction until it closes. |

### Ownership and transition contract

`UI/App` and the destination router own route identity. `Layouts/Standard` owns the case, layer ordering, rail geometry and toggle input, reusing the registered case image and the existing DogTagMenu animation. On a wide application page or workspace, Expanded reserves dedicated left space. In gameplay or below 620 available units, Expanded is a dedicated overlay rail, preserving the existing content and camera geometry. The shell retains a usable case hit area in either state. Case and rail must remain above page content and below an active modal. The modal owns focus and cancel handling while it is open.

Shell presentation changes must not call route entry or exit, or mutate gameplay, BW execution, selected assets or editor drafts. An actionable destination calls the activity's authorized transition. Reuse its validation and asynchronous Save, Discard and Cancel handling before navigation. Transitions for leaving Arenas and returning to an editor keep their existing match, ownership and revision checks. Focus and manual gameplay bindings must be scoped so interacting with the rail cannot fire a weapon or issue a movement command. Background execution and session progression retain their current rules. Production routed pages and the gallery share the presentation API. Verify click and controller hit testing, focus locking, case accessibility at compact widths, and route-owned confirmations in Studio.


### Production review

The routed case replaces generic returns while it is available. Contextual actions such as Exit Tank, Return to Motor Pool, and Back to Editor keep their existing destinations. Opening the case suspends manual input without issuing an activity departure. Motor Pool uses its existing unsaved-draft actions before routing. The BW workspace uses shared scrollable tabs, and draft prompts use the shared modal. The gameplay case is visible and temporarily locked while Configure Tank owns input, so the existing Apply, Discard and Cancel path governs leaving that workspace. The Classic and Innovation Lab screen manager uses an adapter for the same case and routes its destinations through existing return and garage-save callbacks. Local test-return controls remain available. Existing aim widgets, device controls and native Roblox overlays retain task-specific layouts. World Editor and developer tools remain on their established workflows.

Studio checks still needed: case hit testing and visibility at desktop and compact sizes, leaving Training Grounds or Arena from an expanded case, continuing BW execution while navigation is open, a dirty Motor Pool route change, blue-pad modal focus, mouse/touch/gamepad controls, and legacy return flows.

When resizing the Studio window interrupts focus, a fresh unhandled WASD press can restore keyboard driving if the focus-return event is missed. Navigation, text focus and automatic control still suspend manual input.


## Battle Arena MVP redesign

This is a P0 release gate. The approved sequence is landing and eligible catalog, private setup, private lobby and readiness, public matchmaking and voting, then travel and results. Each stage requires native visual and functional verification with screenshots before starting the next stage.

Stage 1 follows the layout in `references/arena_2.png`. A title banner leads into a public matchmaking panel with large format buttons that carry the selection into the matchmaking screen, where the player can change tanks and start the search, and a private panel with host, join-code and incoming invitation actions. The case and dog tags retain shell ownership. The example in the reference uses fictional invitation metadata and queue incentives that the actual screen does not show. The landing separates the Arena entry from public queue setup. The private entry opens a game catalog with the published thumbnail, world and eligible formats. Selection and Continue preserve the case and use shared Military controls. My Saved Worlds uses a dedicated picker for eligible world, game and format combinations. Choosing one creates the configured lobby directly. Published games with a single fixed format enter the lobby with that format selected. The server restricts saved-world browsing, saved-world selection and editor-origin creation to Arena developers. Invited participants retain the existing join path.

Arena content sits inside the footlocker artwork’s flat interior. The landing and catalog columns have a maximum width and leave room for card outlines inside the scroll area.

Public pre-match setup keeps the selected format in its title, returns through the top Back action, and uses the last queued tank for the current client session or the first available owned tank. Configure Tank returns from Motor Pool to the same format. Start Battle submits the existing queue request. The waiting count updates independently of the tank preview. After queue entry, the stage shows the roster and available positions, then the published-map ballot and preparation card. Drop From Game stays in the masthead until allocation. Configure Tank opens Motor Pool while the preparation countdown remains visible. Public players use the existing battlefield admission on launch. Private hosts retain their game picker and Start Match controls. **No Teams Races** opens the private published-game picker filtered to individual race formats. The public **No Teams** format sits beside the team choices and uses **Find a Match** to enter normal public matchmaking for published individual games.

Stage 1 Studio gate: capture the landing and selected game catalog at desktop and compact sizes. Verify the case, inline invitation field, Back, unavailable and empty states, eligible games with shared titles, and creation from a selected game. Use developer and ordinary accounts to check My Saved Worlds and Play With Friends, including a non-developer joining an invitation. Native verification and captures remain pending.

### Arena team identification

The existing Arena score bar displays YOUR TEAM beside the locally assigned team name and score with the shared team accent. Team games allow the bar to wrap at compact widths; the existing objective clocks and details are positioned below it. The bottom tank controls display the assigned team on entry and refresh it with the current control lease, including read-only control modes. Tank nameplates display the assigned team for humans and autonomous tanks. Individual games omit team identification. Native Studio desktop and compact verification remains required.
