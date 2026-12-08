# BW vehicle and physics extensions

BW reads and commands use installed component capabilities rather than model names. Mobility determines steering/pivot behavior; drivetrain, turret, weapon, scanner, computer, and bus components provide resolved limits and allocations. Device performance and vehicle simulation use the same authoritative resolved profile.

Motion commands measure actual signed progress/yaw with existing tolerance, stuck, timeout, inertia, traction, recoil, and cancellation rules. BW cannot invoke force/impulse APIs directly. `aim_at` submits a fixed world point through ordinary turret limits; it does not sense, track, predict, or redirect.

Immutable top-level command aliases preserve canonical signatures, costs, ownership, and physical limits. They add no privileged facts. See [vehicle components](../../vehicles/COMPONENTS.md), [motion](../../physics/MOTION_AND_FORCES.md), and [aiming](../../physics/AIMING.md).
