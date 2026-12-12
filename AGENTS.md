# BattleWorks repository instructions

Before investigating a task, consult [docs/INDEX.md](docs/INDEX.md). Load only the documents routed for the requested change, begin with the listed source modules and targeted tests, and expand only when dependencies or evidence warrant it. Do not load unrelated manuals, roadmaps, or historical material. Use targeted tests during troubleshooting and broader regression tests when appropriate; correctness and required verification take priority over context reduction.

All World Editor development must comply with [docs/WORLD_EDITOR_UI_SPEC.md](docs/WORLD_EDITOR_UI_SPEC.md) and the focused contracts under `docs/world-editor/`. The root file is a routing specification; load the focused contract for the requested responsibility. If implementation and documentation disagree, investigate the discrepancy and stop the affected work before changing the contract or silently dropping a requirement.

Tank ownership and persistence development must follow [docs/TANK_OWNERSHIP_AND_PERSISTENCE_SPEC.md](docs/TANK_OWNERSHIP_AND_PERSISTENCE_SPEC.md). Arena runtime, publication, matchmaking, BW, vehicle, physics, asset, and UI changes must use the domain documents routed by the index.

When architectural responsibilities, source entry points, interfaces, or tests change, update the affected documentation and [docs/INDEX.md](docs/INDEX.md). Preserve programmatic documentation consumers and generated player-manual inputs.

### Mandatory UI Design Standards

Before creating or modifying any player-facing UI:

1. Read `docs/ui/FRAMEWORK.md` and the relevant screen specification.
2. Use the approved design tokens, named themes and shared UI components.
3. Do not independently define fonts, font sizes, colors, standard control dimensions, spacing, borders, corner radii or interaction states.
4. Do not create custom implementations of existing shared controls.
5. If an existing shared component cannot satisfy a requirement, extend the shared component rather than implementing a screen-specific alternative.
6. Any new design token, component variant or intentional exception must be documented in the UI Framework.
7. Preserve existing functionality and navigation behavior unless explicitly authorized to change them.
8. Verify layout, readability, scrolling, focus, navigation and input behavior at desktop and compact viewport sizes.
9. Clearly distinguish automated verification from native Roblox Studio visual verification.

These requirements apply to all player-facing interfaces, including windows, dialogs, popups, menus, HUDs, notifications and configuration panels.

Visual consistency is an application-wide requirement, not a screen-specific preference.
