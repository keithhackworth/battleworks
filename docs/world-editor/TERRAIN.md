# World Editor terrain

## Brush and tunnel bounds

Brush radius is 2–160 studs, strength 0.5–96 and steepness 0–1. Water/ravine depth is 0.25–32 studs. Water uses click-to-route. Sculpt, material and ravine operations use drag. Preserve separate preferences with one active operation at a time. Per-cell traction accepts 0–100%. Zero is explicit and an empty brush value removes overrides when repainted. Changing the brush setting edits no cells. The overlay and simulation consume the same override.

Two portal clicks create a straight tunnel. Diameter defaults to 18 studs and accepts 12–48. Traction defaults to 100% and accepts 0–100%. Allow at most eight tunnels and validate portal clearance, minimum length, grade, cover and non-overlap.

Terrain is authored world data. Height grids use bounded cells and quantized heights; painted surfaces, roads, channels, water, ramps, raised decks, and straight tunnels are separate authored operations with explicit limits. Legacy worlds without terrain retain the flat-floor behavior. The editor must not infer hidden caves, unsupported overhangs, or traversability from cosmetic meshes.

Terrain and object geometry share coordinate, bounds, support, material, and collision conventions. The playtest uses the same authored surface/query geometry as runtime validation. Scanner observations remain bounded line-of-sight data; terrain editing does not grant map knowledge or automatic movement. Physics, damage, projectile, and spawn behavior remain server-authoritative.

Source boundary: `WorldHeightfield`, `WorldTerrainSurface`, `WorldTunnel`, `WorldEditorMath`, `WorldObjectGeometry`, `Environment`, and `TerrainTraversal`. Verify terrain serialization, slope/height math, footprint support, imported geometry, scanner terrain, and native ramp/tunnel/water behavior.

The terrain material strip begins with None and Clear, followed by Grass, Mud, Ice, Snow, Pavement, and Water. None idles the brush. Clear removes local paint, water, and traction overrides within the stroke while preserving elevation and world defaults. Clear is one undoable stroke. Brush Size defaults to 26 studs, Heaviness to 24, and Steepness to 0.65. Falloff is one minus Steepness. Paint entire world applies Grass, Mud, Ice, Snow, or Pavement in one undoable edit and then disarms. Existing painted traction overrides survive world-default changes. Water uses its separate routing action and has no traction control.

Raise, Lower, Smooth, Flatten, Carve Ravine, and Tunnel retain independent operation state. Flatten elevation defaults to 0. Ravine/water depth defaults to 4 where applicable. Tunnels support Draw New Tunnel, Select Next Tunnel, and Delete Selected Tunnel. A selected tunnel exposes inside diameter, traction, start elevation, and end elevation. A new-tunnel diameter and traction preset applies only to the next tunnel. Traversability visualization and terrain visibility remain available.

The height grid uses 4–36 cells per axis and heights in eighth-stud increments from −96 to +500 studs. It represents one elevation per horizontal point and cannot represent caves or overhangs. Drawn assets support rectangles, circles, and polygons with at most 32 corners. Their first point supplies elevation and they form thin platforms. Terrain and drawn-object edits use stable IDs, standard selection, duplication, deletion, undo, save, and export.

Unsupported or deferred behavior must remain explicit: full 3D terrain/caves, arbitrary mesh CCD, buoyancy, river-current simulation, and general prop physics are not implied by an editor preview.
