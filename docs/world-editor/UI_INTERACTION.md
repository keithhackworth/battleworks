# World Editor UI and interaction

## Grid and edge fitting

Grid snap is off by default, starts at 1 stud, accepts 0.1–50 studs and also snaps manual rotation. Fit using authored boundary geometry when available and collision-derived geometry otherwise, retaining fallback handles. Preserve source edge dots, target edges and surfaces, A–D handles, Pin A/B Here, Clear Contacts, and valid/invalid previews. Move translates only. Resize and Scale anchor the opposite side. Invalid fits and cancellation roll back. A direct numeric transform clears relevant contacts. The inspector shows increment, geometry source and contacts.

The editor is a private desktop-first viewport scene. `WorldEditorController` owns session commands and leases; `WorldEditorView` owns native controls, layout, focus, dialogs, and text commit; `WorldEditorScene` owns the private WorldModel, camera, preview, picking, and viewport input. Shared state/document modules own draft state, history, and serialization. No editor action mutates the active battle or `Workspace.CurrentCamera`.

The workspace has local editor menus, primary tools, contextual subtools, viewport, inspector, and status/save controls. Tools are Select/Navigate, Move, Rotate, Resize, Scale, Assets, Terrain, Audio, Motion, Physics, Gameplay Markers, and Drawn Assets. A tool owns its relevant properties; do not add duplicate controls in unrelated panels.

| State or property | Owner and invariant |
|---|---|
| World settings | World Settings only. Global terrain, bounds, defaults, and shared settings are not duplicated in object or game panels. |
| Shared tool settings | Upper-right tool panel. The lower-right panel belongs to the selected object or active operation. |
| Primary tool, subtool, operation, selected object, catalog item, and contextual item | Independent editor-session state. Switching tools does not deselect the world object. |
| Grid and increment | Shared by Move, Resize, Scale, and Rotate. |
| Edge snap | Separate retained enablement for Move, Resize, and Scale. Snap contacts belong to the object. |
| Scale clipboard | Shared by Resize and Scale. Copy in one tool can be applied in the other. |
| Catalog browsing | Separate from placed-object selection. Folder expansion, scroll, selected asset, preview, search, and repeat placement survive tool changes. |

The primary tool order is Select/Navigate, Assets, Move, Rotate, Resize, Scale, Terrain, Audio, Motion, Physics, Gameplay Markers, and Drawn Assets. Select/Navigate is first. Undo, Redo, Duplicate, and Delete remain in one persistent command strip below the primary grid. Snapping is a Move, Resize, or Scale operation rather than a standalone tool.

Selection and gestures are private, stable-ID based, and produce one undo entry per logical operation. Numeric fields commit through the normal validation path on focus loss/Enter. Outside-click dismissal invokes Cancel and consumes the click. New Game, Manage Game, and Game Rules consume backdrop clicks and stay open. Cancel or Escape dismisses these forms. Stale callbacks after tank/world/session changes are ignored. Close releases input and destroys the private scene; it does not stop unrelated server activity.

Keyboard, mouse, touch, and gamepad share the same commands. Text focus suppresses keyboard shortcuts. Hold W/A/S/D to pan the viewport, including while placement is armed. Q/E lower or raise the view and Shift increases camera speed. Keyboard panning pauses during modal dialogs and active pointer drags that own the camera or terrain. Dismissing the setup guide inside the editor restores its previous focus. Closing the editor with the guide open releases focus for the destination screen. Viewport picking uses the editor camera and safe insets; handle/ring hit testing must remain stable under camera rotation and object yaw. Search/filter, expansion, team scope, and inspector visibility are session state, not document edits.

Idle viewport clicks change the selection while keeping the active primary tool. During waypoint drawing, armed asset placement, attachment-target picking, or second tunnel-portal picking, viewport clicks belong to that operation until commit or cancellation. Tool changes cancel unfinished transactions, preserve committed edits, clear obsolete handles/previews, and create no history entry. Restoring preferences never resumes an unfinished transaction or rearms placement.

Assets use a hierarchical expandable catalog with independent search state. Selecting a catalog item previews it without placing it. Escape or Cancel disarms placement while preserving browsing state. Repeat, Auto-Snap Repeat and Continuous Line remain armed after a successful placement. See [catalog placement](OBJECTS.md#catalog-placement) for the placement controls, scoped shortcuts and cancellation behavior. Move exposes axis handles, Move to Snap, contact pins, and Clear Contacts. Click Move to Snap again to turn edge snapping off and return to free movement. Grid snap has its own toggle. Rotate exposes Tilt X, Yaw Y, and Tilt Z. Resize and Scale expose their respective fit, contact, copy/apply scale, and axis restrictions. Resize uses local width, height, and length. Primitive resize and per-axis scale handles anchor the opposite side. Use the diagonal Scale handle or the uniform factor to scale all dimensions, and the three local handles or factors to scale a primitive independently. Move and Rotate offer an Axes control for primitives. Position numbers are world coordinates, rotation numbers use the saved XYZ Euler angles, and independent dimensions stay local to avoid shear. Fitting preserves authored and collision-derived boundaries.

Native verification remains required for focus, caret/clipboard/IME behavior, small viewports, touch scrolling, sliders/dropdowns, outside-click behavior, camera/picking coordinates, safe-area clamping, undo/redo, and teardown during pending save/play.

Viewport input is bound before the preview scene opens. Native-processed mouse input can reach the viewport when the top GUI hit belongs to it. Overlays and editor dialogs retain input ownership, and duplicate delivery of the same pointer event is suppressed for the selection path. After a native pick misses an editor object, the scene can recover the nearest queryable rectangular Part with an exact oriented-box intersection, up to 5,000 studs. Mesh picking continues to use native geometry. Studio pointer traces use the `[World Editor click]` prefix.

In the integrated editor, the outer menu takes cursor ownership only while expanded and outside gameplay. A gameplay acknowledgement preserves the menu’s expanded or collapsed state when input returns to the editor.

On launch, editor teardown releases editor-owned text focus and native GUI selection before closing dialogs. The first unprocessed movement or tank-cycle key can recover gameplay keyboard focus if Studio misses the window-focus event. Text entry and gameplay modal protections still apply.

Returning from a test clears stale editor dialogs and the test HUD, releases focused text fields other than the native chat field, and restores viewport input. Returning to the same acknowledged draft or from an Arena test preserves the orbit view when the scene is retained. Loading a different snapshot frames the world again.

The context selector lists Global, New Game, and named games ordered by display name. A checkmark indicates the active context. The Game menu opens Game Rules and Manage This Game for the current named game. Open World shows saved worlds alphabetically with their owner, publication status, and nested games. Search matches world and game names. Published only filters the world list and nested games. Each world has one Open action. If the catalog is still replicating, the selected Open waits in the picker and continues when the editor scene is ready. Cancel discards the pending open and keeps the current draft.
