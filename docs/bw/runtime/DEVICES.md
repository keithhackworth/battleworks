# BW runtime devices, buses, and queues

`BWDevices` resolves installed component profiles once per invocation/tank generation and arbitrates drivetrain, turret, weapon, and scanner devices. Each device has one active operation plus a bounded FIFO. Finite submissions never overwrite accepted work. Continuous drive and stop have explicit replacement/cancellation rules; other devices remain independent.

Command IDs and results distinguish accepted, queued, running, completed, failed, and cancelled. Queue-full, disabled/missing hardware, mount-limited, timeout, generation mismatch, destruction, and cancellation reasons remain explicit. Clearing a queue preserves the active operation where specified; aborting active work allows the next pending operation to start on the next fixed step.

Each installed directional scanner model defines `Acquisition` and `Cooldown` in the equipment catalog. At positive bus performance the physical acquisition takes `Acquisition / performance`. A queue entry waits for its lens to finish cooling before starting the full interval. Separate lenses run concurrently, including lenses with different ratings on the same bus. Processor tier affects when a thread can submit or resume and how much work the FIFO can hold.

The server samples the complete configured scan on the first fixed step at or after the deadline, including when the cone is empty. Range, cone width, terrain, target count and query work do not change the deadline. Drivers use the same hardware timing with additional sweep spacing. Stop, replacement and tank generation changes cancel pending work. A completed acquisition keeps its physical cooldown across invocations and manual/BW handoffs; cancelled pending work does not consume a physical observation or cooldown. Only the invocation that owns a completed command may publish its result.

`scannerBudgetExceeded` replaces the old `scannerBusy` query-limit result. It covers server token, object candidate and raycast limits and returns at the scheduled observation step. `deviceQueueFull` reports same-device FIFO saturation. `sensorCooldown` remains the low-level guard for an observation attempted during the same lens's cooldown. Terrain-only geometry participates in line of sight and ground sampling and is excluded from the object candidate overlap.

Bus allocation changes operational performance/readiness and acquisition timing, not projectile speed, authoritative range, or ownership. Hardware panels and own-state reads expose resolved allocations without allowing BW source or clients to install equipment or change server limits.

Source/tests: `ScannerTiming`, `BWDevices`, `BWChassis`, `BusAllocation`, `BWCommands`, `VehicleComponents`; target device, bus, steering, weapons, scanner, and combat groups.
