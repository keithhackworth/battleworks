# World Editor workflow index

Use this as a task router. It is not a second comprehensive specification.

| Task | Read first | Start in source/tests |
|---|---|---|
| Click, drag, focus, shortcut, dialog, undo/redo, viewport | [UI interaction](UI_INTERACTION.md) | `src/client/shell/WorldEditorView.luau`, `WorldEditorScene.luau`, `WorldEditorController.luau`; `InGameWorldEditor`, `InGameEditorRuntime` |
| Place, move, rotate, resize, scale, snap, import, asset action | [objects and assets](OBJECTS.md) | `WorldObjectGeometry`, `ModelPlacement`, `EditorAssetCatalog`; placement/imported-geometry tests |
| Terrain, ramps, tunnels, water, support, traversability | [terrain](TERRAIN.md) | `WorldHeightfield`, `WorldTerrainSurface`, `WorldTunnel`, `WorldEditorMath`; terrain/footprint tests |
| Audio, sound blocks, motion paths, automatic rotation | [audio and motion](AUDIO_MOTION.md) | `WorldSound*`, `WorldMotion`, `WorldEditorScene`; sound/motion/editor groups |
| Global, game, inheritance, overrides, markers, rules | [authoring](AUTHORING.md) | `WorldGameConfig`, `WorldSettings`, `WorldAuthoring`, `ArenaRules`; compiler/builder/Arena tests |
| Readiness, Save & Play, publication, revision conflict | [validation](VALIDATION.md), [persistence](PERSISTENCE.md) | `PlayerWorldService`, `WorldAuthoringStore`, `ArenaService`; storage/builder/publication groups |
| Export, compiler, Studio selection | [world compiler](../worlds/COMPILER.md), [selector](../worlds/SELECTOR.md) | `tools/build-world.js`, `StudioWorldSelector`; Node compiler tests |
| Native release acceptance | [validation](VALIDATION.md) | Studio checklist and targeted integration group |

Common workflow: edit a private draft; commit one logical gesture to history; autosave after explicit save/acknowledged revision; validate the exact draft; launch sandbox or publish only through the server boundary. Save & Play never changes catalog state. Publication creates an immutable snapshot and pins it for matches.

Save & Play flushes pending Global and game writes, reuses an acknowledged revision when unchanged, and returns to the same editor context after the private test. Global sandbox provides a safe temporary start when no authored start is usable. A named-game preview resolves the active game against the acknowledged Global revision. In Studio, **Save & Play This Game** opens the Arena format picker after saving the named game and Global world. Its gameplay test resolves the current saved opponent assets. **Save & Play Sandbox** opens the separate world preview. Play With Friends carries the owner, exact revision, game, format, and authorization grant into a private lobby. None of these flows may substitute a newer draft for the revision shown to the user.

The previous long-form recipes were consolidated into the focused contracts above. Layout-specific values belong in world/game data, not this index.
