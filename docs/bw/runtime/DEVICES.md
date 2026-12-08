# BW runtime devices, buses, and queues

`BWDevices` resolves installed component profiles once per invocation/tank generation and arbitrates drivetrain, turret, weapon, and scanner devices. Each device has one active operation plus a bounded FIFO. Finite submissions never overwrite accepted work. Continuous drive and stop have explicit replacement/cancellation rules; other devices remain independent.

Command IDs and results distinguish accepted, queued, running, completed, failed, and cancelled. Queue-full, disabled/missing hardware, mount-limited, timeout, generation mismatch, destruction, and cancellation reasons remain explicit. Clearing a queue preserves the active operation where specified; aborting active work allows the next pending operation to start on the next fixed step.

Bus allocation changes operational performance/readiness and acquisition timing, not projectile speed, authoritative range, or ownership. Hardware panels and own-state reads expose resolved allocations without allowing BW source or clients to install equipment or change server limits.

Source/tests: `BWDevices`, `BWChassis`, `BusAllocation`, `BWCommands`, `VehicleComponents`; target device, bus, steering, weapons, scanner, and combat groups.
