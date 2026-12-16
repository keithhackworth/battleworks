# World Editor objects and assets

Objects use stable authored IDs and complete hierarchical catalog paths. Placement data includes position, full Euler transform, scale, parent/group relationships, and authored influences such as solid, destructible, health, audio, motion, and gameplay-marker bindings. Asset availability is validated against the server catalog; preview-only resources cannot become runtime collision or gameplay facts.

Move, rotate, scale, duplicate, delete, snap, and numeric inspector edits preserve IDs and serialization. Native Block / obstacle, Crate, and the drawn rectangles, circles, and polygons under Assets support independent local dimensions. Circles retain their 24-sided outline as they stretch into tall, flat, or elongated prisms. Drawn shapes use that same outline for visuals, queries, and fitted tank contacts. Tilted/elevated objects use the shared geometry helpers for oriented bounds, support height, clearance, projectile/scanner queries, and spawn checks. Resize disables axes that would require shear or violate a model’s constraints. Motion paths and sound blocks remain authored data, not new runtime authority.

Imported models retain their source path and native export identity. Collision proxies, durability, and visual meshes are separate. Missing templates fail or use an explicit documented fallback; they are never silently replaced with arbitrary geometry. See [asset geometry](../assets/IMPORTED_GEOMETRY.md), [paths](../assets/PATHS.md), and [persistence](../persistence/ASSET_PERSISTENCE.md).

Source boundary: `WorldEditorScene`, `WorldObjectGeometry`, `ModelPlacement`, `EditorAssetCatalog`, `WorldObjects`, `AssetPaths`, and `AssetGeometry`. Verify placement serialization, imported geometry, asset-path, bulk-collision, and editor integration tests, then perform native Studio placement and clearance checks.

Audio and motion are specified separately in [Audio and motion](AUDIO_MOTION.md).
