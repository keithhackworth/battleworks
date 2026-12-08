# BW runtime integration with vehicles and physics

BW input feeds the same server-authoritative vehicle/device paths as manual control. Motion preserves resolved mobility, traction, inertia, recoil, airborne/grounded behavior, collision, damage, and projectile contracts. BW does not own Workspace physics or bypass spawn, occupancy, scanner visibility, damage, or equipment validation.

Component profiles determine capabilities; model identifiers are visual/lifecycle identity only. Scanner acquisition uses authoritative geometry and privacy; action cleanup follows tank generation and device ownership. Native Studio is required to validate live driving, recoil/landing, wheel/tracked visuals, touch/manual handoff, spatial queries, and two-client behavior.

Source/tests: `BWTankAdapter`, `TankSimulation`, `VehicleMotion`, `BWDevices`, `DirectionalScanner`, `ProjectileSimulation`; target vehicle, physics, aiming, scanner, combat, and integration groups.

Finite movement progress uses authoritative signed travel or unwrapped yaw. Collision correction is tracked separately from physical progress. Contact substeps do not advance BW, weapon, or scanner clocks. Scanner acquisition occurs before movement in a fixed step. Recoil is applied after contact resolution and affects subsequent integration. Manual input and BW input use the same `TankSimulation` path. Releasing a device or program does not erase physical momentum.

Component selection is independent of visual model identity. Wheeled steering, tracked pivoting, turret limits, weapon windup/heat, scanner mounts, and bus readiness come from the resolved installed profile. BW cannot invoke force/impulse APIs, supply client physics results, bypass scanner visibility, or claim damage/spawn authority.
