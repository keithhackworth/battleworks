# BW devices and command contracts

## Drive and stop edge cases

`forward(0)` is a finite zero-distance operation. `forward()` and `back()` start continuous drive, return immediately and keep BW in control after instruction streams finish. Continuous drive ends on replacement, stop, abort or invocation cleanup, including the 180-second safety timeout. It incurs no repeated CPU cost.

`stop()` requires an installed drivetrain and succeeds at zero allocation. It cancels active and pending drivetrain commands, releases both treads and preserves physical momentum and the steering target. It leaves the turret, weapon and scanners running. Its own command record is completed and cancelled movement records report `commandCancelled`. A retained steering target does not drive the treads without an active drive operation.

Movement, steering, chassis/turret turns, turret elevation, firing, and `Scanner` submit work to server-authoritative devices. Calls resolve arguments once, return the standard acceptance/result shape, and do not become values except scanner/read APIs. Commands are asynchronous; use `command_status`, waits, or device lifecycle state for completion.

CPU charges are distinct from physical acquisition/queue time. Chassis tiers provide configured buses/threads and tick grants; device allocation affects performance/readiness but does not invent range, speed, or authority. Each device has one active command and bounded pending FIFO. Continuous steering has explicit replacement/stop rules. Queue-full, disabled, missing-device, timeout, death, reset, and disconnect results remain explicit.

The standard result has `status` equal to `success` or `fail` and `reason` null on success or a stable failure code. Movement, turret, and fire success means accepted work, not physical completion. `command_status(id)` returns `commandId`, `device`, `state`, and `completionReason`. States are `accepted`, `queued`, `running`, `completed`, `failed`, and `cancelled`. IDs are scoped to the program run. Terminal command history retains 512 recent records plus active and queued work.

Movement and chassis turns share the drivetrain. Turret operations use the turret. Fire uses the weapon. Each physical scanner has its own acquisition queue and cooldown. The full installed acquisition interval, divided by effective bus performance, starts after cooldown. A scan samples one snapshot at its fixed-step deadline regardless of scene content, range, cone, or processor. Separate lenses can run concurrently. A server resource refusal is reported as `scannerBudgetExceeded` at the deadline. `forward()` and `stop()` have continuous-drive replacement rules. `clear_queue(device)` removes pending work while preserving the active operation. `abort_command(device)` cancels active work and allows pending work to start on the next fixed simulation tick. Destruction, reset, and respawn clear queues and waiters. No blocking `wait_for_command` exists.

Stable operational reasons include `deviceQueueFull`, `deviceUnavailable`, `deviceDisabled`, `invalidSensor`, `invalidArgument`, `commandCancelled`, `tankDestroyed`, `sensorCooldown`, `scannerBudgetExceeded`, `stuck`, `commandTimedOut`, and `executionFailed`. Operational failures are nonfatal to the submitting thread unless the documented lifecycle or compiler error stops the invocation.

`Scanner(angle)` and `Scanner(position=index)` use physical mounts, chassis-relative bearings, cooldown/range/cone/query limits, and immutable result dictionaries. Terrain fields are documented in [SCANNER_TERRAIN.md](../../SCANNER_TERRAIN.md). Own-state APIs are exact in [BW_CORE_API_SPEC.md](../../BW_CORE_API_SPEC.md); they reveal only the calling tank’s current authoritative state.

Valid scanner mounts are 0, 45, 90, 135, 180, 225, 270, and 315 degrees after normalization. `position` accepts integer indexes 0 through 7 and maps to angle × 45. Angle and position cannot both be supplied. Invalid sensor values fail before tank action. Each successful scan contains `detections`, `count`, `range`, nearest convenience fields, `sensor`, `timestamp`, and visible surface `point`. Detections are nearest-first, occluded objects are excluded, and all entries share one acquisition timestamp. Empty scans succeed with count zero and null nearest fields. The scanner origin is the authoritative tank position plus 2.5 studs world Y. It exposes no target velocity, prediction, hidden position, or automatic steering.

The current cost table is `if` 1 tick, `while` test 1, `switch` 2, movement/turn 1, scanner submission 1, fire 2, `get_clock` 0, facing 0.1, variable read 0.1, assignment/property write 0.2, arithmetic/comparison 0.2, logical/access 0.1, print 0, wait/change initiation 0.2, and queue/status query 1. Expression costs are additional. Short-circuiting skips both side effects and charges. Physical acquisition, cooldown, queue waits, and movement do not charge repeated CPU ticks.

## Current chassis defaults

These are the current registered defaults, not alternate tuning values:

| Chassis | Buses / threads | Ticks per 10 Hz cycle per thread | Ticks/sec per thread | Pending commands per device |
|---|---:|---:|---:|---:|
| Bunny | 1 | 10 | 100 | 1 |
| Dual | 2 | 15 | 150 | 2 |
| Quad | 4 | 20 | 200 | 4 |
| Hex | 6 | 20 | 200 | 6 |
| Octa | 8 | 30 | 300 | 8 |
| Hexadeca | 16 | 40 | 400 | 16 |

Boomer uses Bunny with cannon and tracks; Rattler uses Octa with Gatling and four wheels. A bus reserves at most 100% total allocation, and idle devices do not donate their reservation. Devices on one bus may operate concurrently; any program thread may command any installed device. Ordinary per-device allocation affects movement caps, turret rate, weapon preparation/firing intervals, and scanner acquisition time. It leaves projectile speed and configured scanner range unchanged. Garage category allocations and tuning also affect projectile speed and scanner cone and range, as specified in the [bus configuration contract](../BUS_CONFIGURATION.md). Damage, recoil, collision, and server authority are independent of these settings. The development hardware editor can override allocations while stopped; the override persists across battle reset, while variables and active work do not.

Source boundary: `BWCommands`, `BWDevices`, `BWChassis`, `DirectionalScanner`, `BWSelfState`, and `BWExecution`. Target the relevant BW command, queue, scanner, bus, and core API groups.

## Legacy best-effort arguments

Normal operational failures return values and allow execution to continue. You can inspect or ignore them. Syntax errors, undefined variables, invalid expression operations and immutable-value mutation stop safely with source lines.

Supported legacy `best_effort=true/false` arguments do not make asynchronous device failures fatal. Default is `true`. Lifecycle cancellation, safety limits and genuine runtime errors are never bypassed.

See [bus configuration](../BUS_CONFIGURATION.md) for standard allocations, effective performance and radar defaults, and Garage-specific tuning.
