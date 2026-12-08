# BW language documentation index

The implemented language contract is decomposed by concern. Load only the relevant document:

- [Syntax and values](bw/language/SYNTAX.md): grammar, types, operators, constants, coordinates, and IDE editing.
- [Devices and commands](bw/language/DEVICES.md): CPU costs, buses, queues, movement, turret, weapons, scanner, and own-state reads.
- [Control flow and functions](bw/language/CONTROL_FLOW.md): clocks, waits, branches, loops, threads, shared state, and user functions.
- [Safety and unsupported features](bw/language/SAFETY.md): limits, lifecycle cleanup, diagnostics, and deliberate omissions.
- [Vehicle/physics extensions](bw/language/PHYSICS.md): component-backed capabilities, traction, aiming, and aliases.

BW is server-authoritative and controls existing devices; it does not replace simulation or grant map/opponent authority. All returned dictionaries/arrays are immutable, zero-indexed where array-shaped, and contain explicit nulls for unavailable facts. The player-facing generated reference remains [BW_MANUAL.txt](BW_MANUAL.txt); it is not the engineering routing source.

The runtime architecture is in [BW_RUNTIME.md](BW_RUNTIME.md). Exact self-state schemas remain in [BW_CORE_API_SPEC.md](BW_CORE_API_SPEC.md), and scanner terrain fields remain in [SCANNER_TERRAIN.md](SCANNER_TERRAIN.md).
