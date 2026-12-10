# Playground and sandbox

The Playground is a reusable authored-world sandbox and test environment, not an Arena game specification. Its terrain, objects, targets, chat, and optional autonomous population are data and test fixtures. Sandbox play must preserve private editor isolation, server authority, normal vehicle/physics rules, and explicit fallback when an authored world cannot be loaded.

Use the focused [world workflow](../world-editor/WORKFLOW.md), [terrain scanner contract](../SCANNER_TERRAIN.md), and [chat contract](CHAT.md) for implementation work. `src/server/Playground*.luau`, `ProvingGrounds.luau`, `PlaygroundBuilder.luau`, and the matching test groups are the source/test boundary. Layout-specific tuning belongs in world/game data, not new engineering documentation.

Hazards use the existing authoritative geometry, occupancy, damage, destruction, replenishment, and respawn paths. A missing or unsafe authored start must be rejected or retried through the normal server safety policy; it must not fall back to an unsafe default or invent a terrain result. Terrain observations remain bounded scanner data and do not grant map knowledge or automatic movement.

Tank entry and exit use authoritative seat acknowledgments. A newly acknowledged Manual lease accepts input before the first matching snapshot. Snapshots then govern runtime availability. Repeated acknowledgments for the same seat leave held input, focus, and camera in place. Exiting restores native avatar movement on the on-foot acknowledgment.
