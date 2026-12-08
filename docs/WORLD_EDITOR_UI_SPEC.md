# World Editor documentation index

This path remains the authoritative entry point for World Editor work. Load only the focused contract needed for the change:

- [UI interaction](world-editor/UI_INTERACTION.md): workspace, tools, menus, input, focus, viewport, history, and lifecycle.
- [Objects and assets](world-editor/OBJECTS.md): identity, placement, transforms, catalog, collision, durability, audio, and object actions.
- [Terrain](world-editor/TERRAIN.md): terrain editing, ramps, tunnels, water, traversability, geometry, and physics boundaries.
- [Audio and motion](world-editor/AUDIO_MOTION.md): sound blocks, triggers, audio painting, automatic rotation, and motion paths.
- [World/game authoring](world-editor/AUTHORING.md): Global inheritance, games, overrides, rules, markers, and configuration ownership.
- [Validation and readiness](world-editor/VALIDATION.md): draft diagnostics, sandbox readiness, competitive validation, and native verification.
- [Persistence and publication](world-editor/PERSISTENCE.md): autosave, revisions, Save & Play, snapshots, publication, and rollback.
- [Workflow and acceptance](world-editor/WORKFLOW.md): task-oriented recipes, source boundaries, and focused verification routing.

The authoritative invariants are shared across these documents: worlds are the authoring unit; game values are versioned data; server validation owns readiness and publication; stable IDs and revision fences prevent stale writes; editor gestures are private, undoable, and lifecycle-fenced; automated tests do not replace native Studio verification. If a change crosses responsibilities, load the relevant focused documents together and update this index.

## Required change protocol

Map a requested control/property/operation to one owner before implementation. Preserve saved-world compatibility, validation, serialization, undo/redo, keyboard/touch/gamepad behavior, and pending-write recovery. If implementation conflicts with a requirement, record the discrepancy and stop the affected change before changing the contract.
