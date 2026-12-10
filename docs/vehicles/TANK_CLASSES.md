# Tank class art and equipment

The source reference is [concept_tanks.png](../../references/concept_tanks.png). Each class shares its hull design across performance configurations. The tank renderer composes the installed mobility, weapon, scanner mounts, and paint with the hull and turret housing.

| Class | Silhouette | Thread and bus tier |
|---|---|---|
| Bunny | Compact molded bonnet, round turret and small fenders | Bunny, one thread and bus |
| Raptor | Narrow prow, rising shoulders, swept turret and rear air channels | Dual, two threads and buses |
| Rhino | Wide armored nose, crash rails, raised box turret, broad track cowls | Quad, four threads and buses |
| Mantis | Narrow keel, deep scalloped shoulders, elevated turret rails and inset lighting | Hex, six threads and buses |
| Scorpion | Broad splitter, overlapping glacis and cheek facets, layered track guards | Octa, eight threads and buses |

## Assembly and saved hardware

`TankClasses` maps class chassis IDs to their architecture tiers. `VehicleComponents.classAssembly` supplies development assemblies with standard equipment. The same installed component IDs resolve through owned inventory, deployment snapshots, and Motor Pool. Bunny stock and new starter grants use `chassis.bunny`. Existing records with `chassis.standard` keep their original geometry and compatibility art. Legacy standard hulls honor their installed computer. Both compact Bunny variants use the Bunny tier.

A class hull specifies its processor and bus count. The installed registered computer supplies the tick budget and queue depth. Motor Pool can stage a matching available computer with a hull change. Mantis installs `computer.Hex`, which uses Quad's existing 20 ticks per thread per cycle. Its six pending slots per device follow the existing one-slot-per-thread rule. Normal tier wiring provides independent drive, turret, and weapon buses and distributes the scanner mounts across the remaining three. `get_bus_configuration()` reports six buses with category drafts as well. Legacy category drafts reconstruct the default assignments. Saved class layouts retain per-device assignments, per-bus capacity, and tuning on reload. Existing inventory authorization and category allocation validation apply. Availability continues to depend on authorized inventory.

## Geometry and physics

| Chassis | Horizontal contact envelope W × L | Damage volume W × H × L | Contact sampling W × L | Standard wheelbase | Standard weapon pivot |
|---|---:|---:|---:|---:|---:|
| Bunny | 5.75 × 5.85 | 5.18 × 3.55 × 5.56 | 3.05 × 3.40 | 3.20 | 3.15 |
| Raptor | 6.95 × 7.05 | 6.26 × 4.05 × 6.70 | 3.65 × 4.30 | 3.90 | 3.28 |
| Rhino | 8.35 × 8.25 | 7.52 × 4.55 × 7.84 | 4.45 × 5.10 | 4.65 | 3.49 |
| Mantis | 9.30 × 9.15 | 8.37 × 4.90 × 8.69 | 4.85 × 5.55 | 5.00 | 3.60 |
| Scorpion and legacy standard | 10 × 10 | 8 × 5 × 10 | 5 × 5.6 | 5.20 | 3.60 |

Dimensions are in studs and apply to deployed class assemblies. A shorter wheelbase can reduce the turning circle before the existing yaw cap. Smaller footprints contact obstacles later and sample closer terrain, changing edge support and gap traversal. Smaller damage volumes change silhouette coverage and the half-hull threshold for deep water. The contact body derives yaw inertia from its damage width and length under the existing mass policy. Existing map authoring remains conservative with the standard maximum footprint.

`ProgressionVisual` defines the lower-tier body and turret volumes from closed sections. The current paint roles extend secondary paint across major turret surfaces and accent paint across crown, fender, or stealth brow panels. Damage rattle runs at half frequency and moves the pieces of each armor assembly together. Separate wheel caps and tread cowls account for different moving envelopes. Tire, rim, belt, weapon and scanner pieces retain individual anchors. `ArmorSurface` uses a native MeshPart where the Studio gallery has cached one. Its wedge tessellation renders the same surface coordinates elsewhere. A future imported mesh can replace geometry at these anchors while the component slots, collision envelopes and assembly math remain usable.

The chassis supplies the wheelbase ratio and weapon mounting offset relative to standard equipment. Weapon models, dimensions, elevation limits, muzzle offsets, shot math, and recoil logic use the installed equipment. An oversized gun on Bunny is intentional. Unverified extremes include visual clearance with both weapons under combined depression, traverse, steering, and suspension. Scanners render in low-profile housings at the installed compass positions. Their server queries still use installed sensor geometry.

The previous Scorpion live art and Studio benchmark remain available. That benchmark uses its existing authored faceted surfaces and the same wheel and belt footprint. Roblox controls EditableMesh availability in published experiences. [Roblox EditableMesh documentation](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)

## Studio inspection

1. Start **Play** and open **Home** with a Studio account on the existing Arena developer allowlist. Open **Tank classes** or press **F8** from Home. The gallery has five columns with wheels on top and treads below. Leaving Home or entering gameplay closes the gallery.
2. Open **Shared scale** to compare all five on one ground plane with a shared camera. Toggle mobility, matched paint, and the installed weapon. **Scorpion benchmark** shows the two existing Scorpion studio variants.
3. Choose **Inspect** to orbit a tank. Use **Sweep mounts** to cycle turret traverse, elevation, and wheel steering. Check visual clearance at the extremes for both weapons. On deployed tanks, check tire and belt contact, deep water, ledges, camera framing, weapon exits, collision, respawn, and saved equipment changes.

Automated tests cover all ten configurations, unscaled weapon mounting, physical progression, normal owned loadout save and reload, and actual BW execution on the registered computer tiers. Native visual acceptance remains subject to inspection.


The temporary Studio flag `ServerStorage.BattleWorksStudio.RandomizeTrainingTankClasses` shuffles the public Training Grounds fleet in sets of five. Each full set includes all five classes, with mobility and weapons rolled through the existing stock loadout choices. A slot keeps its class when replenished. Only Bunny public tanks offer starter assignment. Set the flag to false and restart Play to restore the stock fleet.
