# Authored world collision index

## Ownership and lifetime

`WorldObjects` owns one `WorldCollisionIndex` per mounted or staged world. It keeps the original geometry and contact bodies. The index stores bounds and references to them. Construction uses a top-level BVH whose leaves are placements, plus a primitive BVH per placement. `SpatialAABB` implements the numeric XZ trees. The selected-world loader and saved-world staging build the index after starting poses are applied and before admission. Standalone registries build on their first spatial query. World replacement selects the new registry with its scenery and environment. A retained Training Grounds registry stays attached to its own scenery for return. Spawn validation and world registration diagnostics can still request the exhaustive obstacle list outside the simulation loop.

The static tree contains initially live stationary placements. Each geometry primitive belongs to one leaf and links to its contact body when one exists. A long primitive or placement spans its full bounds in a single leaf, so crossing several spatial regions cannot duplicate it. Infinite arena planes and auxiliary environment obstacles such as configuration boundaries and practice targets use the solver's existing separate list. Authored bounds come from the existing fitted geometry.

Moving placements and incremental additions use a separate mutable object BVH. Primitive bounds are refitted only for the changed placement. A moving object's top-level leaf has a small padding allowance to avoid relinking it for every small change. Once it leaves the padded bounds, it is removed and reinserted. Changing live state refits the affected ancestors or removes the applicable leaf. Static destruction empties the leaf bounds and restoration reinstates the same primitives. Removing a model drops its membership, while temporary scenery detachment withdraws it until reattached. Respawn and round reset leave the index in place and apply the usual object state changes. None of these operations rebuilds the static tree during simulation.

## Queries and solver behavior

VehicleContacts queries its existing conservative displacement, angular reach, skin and correction reserve. Each query traverses the object and primitive levels and then uses the original per-body bound predicate. It merges local authored candidates with the eligible auxiliary obstacles and sorts the result by stable body ID. Tank pairs, CCD, SAT, penetration correction, slip and impulse resolution remain in the existing solver. An expanded sweep or a correction beyond the reserved bounds refreshes candidates. A mid-pass refresh resumes after the same obstacle ID so earlier constraints retain their original revisit order.

Moving-platform CCD uses the existing fixed per-step kinematic swept bounds throughout substeps. Numeric poses advance as before. The index refreshes pose-dependent support bounds before terrain acceptance and returns to the previous pose and membership on rejection. The accepted end pose is available to support and contact queries once kinematic flags are cleared.

Footprint queries use the rotated chassis XZ bounds with a conservative padding allowance. They then pass the overlapping geometry to the existing exact footprint solver in the same order as the registry's exhaustive geometry traversal. Point support and the scanner's local ground region use the same index. Height tests, seam clipping, material selection, traversal limits and terrain queries retain their original behavior. Candidate buffers are reused by the index and direct support queries. A scanner region owns its retained result, and each tank's solver candidate list remains valid for that solve.

## Studio movement-rejection diagnostics

The server can emit an opt-in movement report when resolved horizontal travel falls more than 0.02 studs short of requested travel. In Studio, enable it from the Command Bar with `workspace:SetAttribute("BattleWorksMovementDiagnostics", true)`; set the attribute to `false` or `nil` to disable it. It is off by default and ignored outside Studio.

Reports include the requested displacement and starting velocity, current and proposed support heights/normals/slopes, the powered terrain-rise guard, the 1.5-stud traversal clearance, obstacle-contact attribution, and uphill/downhill/lateral direction. World-object contacts include the registered asset path, placement ID, primitive index, and stable contact-body ID. Identical cause/primitive reports for the same tank are throttled to one per second. Collection is attached to the existing movement/contact step and does not alter solver decisions.

## Complexity and instrumentation

Staging sorts spatial partitions to build the two levels. Query work depends on the number of nodes and leaves that overlap the query and the number of local candidates to order. It need not grow in proportion to distant geometry. A local concentration, overlapping large bounds, or an unusually long sweep can still cause substantial traversal. Dynamic refits touch a moved object's primitive hierarchy and its object-tree path. Greedy reinsertion is intended for the smaller mutable set. The exhaustive spawn and projectile queries are outside this optimization.

Studio retains the existing `[BattleWorks perf detail]` and accumulator lines. The new `[BattleWorks spatial index]` line reports static builds, static membership invalidations and dynamic updates as window totals. Queries, visited internal nodes, object and primitive leaf tests, returned candidates, exact support checks, maintenance time and tree-query time are averages per tick. A static invalidation is a local membership change. Use the build count to detect a full rebuild. The old broadphase **scanned** field now counts auxiliary list entries plus primitive leaf tests from the contact index. The support checks field counts geometry passed to the exact support solver or point query.

Deterministic fixture results with fixed nearby geometry:

| Authored primitives | Broadphase scans before | Indexed primitive tests | Exact support checks before | Indexed exact support checks |
|---:|---:|---:|---:|---:|
| 100 | 100 | 9 | 100 | 5 |
| 10,000 | 10,000 | 9 | 10,000 | 5 |
| 50,000 | 50,000 | 9 | 50,000 | 5 |

These are operation counts from the Luau harness. They do not predict native tick times. The fixture also reports 28 and 32 contact-tree internal node visits at 10,000 and 50,000 primitives respectively. The generated Surburban fence profile still registers all 18 top faces and 52 walls.

For native acceptance, use the same Snowy Mountain revision 19, six tanks, five autonomous programs and solid fences for both KOTH and TDM. Record multiple sustained windows after staging. Compare total tick, physics, contacts, exact support checks, broadphase scans, static builds and elapsed clipping. Verify accepted and rejected platform movement, tank respawn, destruction and restoration with the same world. Check TDM against its baseline and repeat in a hosted server before release. The 8 ms KOTH target and clipping target require those measurements.
