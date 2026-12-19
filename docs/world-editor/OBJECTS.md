# World Editor objects and assets

Objects use stable authored IDs and complete hierarchical catalog paths. Placement data includes position, full Euler transform, scale, parent/group relationships, and authored influences such as solid, destructible, health, audio, motion, and gameplay-marker bindings. Asset availability is validated against the server catalog; preview-only resources cannot become runtime collision or gameplay facts.

Move, rotate, scale, duplicate, delete, snap, and numeric inspector edits preserve IDs and serialization. Native Block / obstacle, Crate, and the drawn rectangles, circles, and polygons under Assets support independent local dimensions. Circles retain their 24-sided outline as they stretch into tall, flat, or elongated prisms. Drawn shapes use that same outline for visuals, queries, and fitted tank contacts. Tilted/elevated objects use the shared geometry helpers for oriented bounds, support height, clearance, projectile/scanner queries, and spawn checks. Resize disables axes that would require shear or violate a model’s constraints. Motion paths and sound blocks remain authored data, not new runtime authority.

Imported models retain their source path and native export identity. Collision proxies, durability, and visual meshes are separate. Missing templates fail or use an explicit documented fallback; they are never silently replaced with arbitrary geometry. See [asset geometry](../assets/IMPORTED_GEOMETRY.md), [paths](../assets/PATHS.md), and [persistence](../persistence/ASSET_PERSISTENCE.md).


## Catalog placement

Use **Mode** in the Assets inspector to cycle through **Single**, **Repeat**, **Auto-Snap Repeat**, and **Continuous Line**. Select a catalog model and use **Place Asset** to arm it. The scrollable placement panel retains rotation, scale, supported local dimension factors, tint and the existing Block transparency control for each model. Settings update the armed ghost. New catalog props with registered colliders start at **Collision: SOLID** in every placement mode. Zones, audio triggers, and assets without colliders remain non-solid. Existing placements keep their saved collision setting. During placement, **[** and **]** rotate in 15-degree steps. **Upright** follows terrain elevation, **Slope** aligns the support face to the sampled terrain gradient, and **Level** leaves the base level. Water and mud stay level.

Select a placed asset and choose **Asset → Auto-Snap Repeat**. The selected asset is highlighted as the anchor and supplies the new asset’s dimensions, scale, and appearance. Click toward either end of the anchor to lock the corresponding end of the new ghost. End positions use the anchor’s rotated, scaled dimensions. Move the pointer to swing the ghost around the highlighted contact. Use the rotation offset or **[** and **]** to refine the orientation. Left-click commits and highlights the new asset as the next anchor. Right-click or **Cancel Pending Placement** retains the previous anchor. Middle mouse remains available for camera movement.

In **Continuous Line**, click a start and aim toward the end. A start near a snap point can use that point. Shift bypasses this snap. The longer local axis follows the line by default. Use **Rotation offset** for a different asset orientation and **Gap** for additional spacing. The preview shows independently editable instances using projected transformed dimensions. A leftover distance shorter than a whole asset is left empty. Click to commit the full preview as one undoable edit or right-click to cancel. The world bounds, reserved start clearances and 512-object limit apply to the entire line.

`WorldEditorPlacement` calculates poses and connections, `WorldEditorScene` queries the private viewport and pools detached ghosts, and `WorldEditorController` commits through the existing validated editor transaction. Saved instances use the normal asset transform and appearance fields. Temporary pivots, previews and tool settings stay in the editor session.

Drawn primitives expose a **Transparency** slider in their selection properties. The viewport previews changes while dragging, and releasing records one undoable edit. Existing shapes default to opaque. Fully transparent shapes retain selection and physics properties.

Source boundary: `WorldEditorScene`, `WorldObjectGeometry`, `ModelPlacement`, `EditorAssetCatalog`, `WorldObjects`, `AssetPaths`, and `AssetGeometry`. Verify placement serialization, imported geometry, asset-path, bulk-collision, and editor integration tests, then perform native Studio placement and clearance checks.

Audio and motion are specified separately in [Audio and motion](AUDIO_MOTION.md).
