# Phase 3 bus configuration

Open **Main Menu → Garage**, choose the exact chassis and weapon combination, and adjust the four master allocations. Scanner and weapon tradeoffs appear immediately under their master sliders. The thumb tooltip and readout show effective values as you drag. Lower one allocation before raising another if the shared budget is full. Save the setup, then enter battle or take manual control of the matching public tank.

The server validates the installed loadout, allocation total, and tuning positions and derives all device specifications from the component catalog. Garage saves are private to the player's server session. They survive returning to the menu, switching matching tanks, and respawns in that server. They expire on disconnect. Classic uses the configured setup when creating the owned tank and preserves its prior bus layout until a setup is saved. Public tanks use the player's preference in Manual. Built-in Auto and vacant tanks use the personality default. A player-written BW program on a tuned tank uses that tank's current setup.

## In-world configuration zones

The default Playground has three field pads and three Proving Grounds bays. Drive onto a blue-striped pad in Manual, stop, and open **Configure Tank** at bottom right and choose **Hardware** or **Bus**. Choose tracked or wheeled mobility and cannon or Gatling, then use the Garage sliders to preview and tune the selected hardware. **Apply to this tank** rebuilds the tank for physical equipment changes and saves the bus settings as a session preference for that loadout. Re-entering the same public tank restores the operator’s applied mobility, weapon, device-to-bus assignments, individual allocations, tuning and temporary paint together. Returning to Manual also restores that tank’s applied wiring after running a stock personality.

The server authorizes live edits using the current tank lease and chassis position. The hardware workspace closes when the tank exits the pad or the lease ends. While the chassis center is inside the pad, tank combat damage and weapon fire are blocked at any height. Entry cancels cannon preparation and stops active BW. Closing the panel keeps those rules in effect until the tank leaves. Release the trigger before firing again after exit.

The pads are solid to autonomous tanks through the existing swept vehicle contacts solver. The full hull must clear the pad before the server accepts Auto or BW Run. Vacating a tank in or overlapping a pad parks it without starting a personality. It can be occupied again manually. A parked personality resumes Auto if physics moves it far enough clear. Spawn clearance excludes the pads.

Projectile protection is checked at impact. A shot fired from outside retains its normal flight if its shooter later enters a pad. A protected tank absorbs the hit without taking damage. A shot cannot launch from a pad, including from an outside tank whose barrel pivot or muzzle is inside it. Paint and signage have no physical collision or spatial-query geometry. Authored worlds do not inherit these default Playground pads.

## Bunny scanner placement

New starter Bunnies come with four directional scanners, initially at 0°, 45°, 90°, and 315°. In the right-hand **Bus → Scanners** card, click a filled compass dot to remove a scanner from that bearing, then click an empty dot to place it. The **−** and **+** controls beside the powered count can also select remove or place mode. The eight directions are spaced 45° apart. Zero points forward, 90° right, 180° rear, and 270° left. Removed scanners remain available for placement. They cannot acquire while unplaced. The Bunny still has one shared scanner allocation. Removing a scanner redistributes that allocation equally among the remaining placed scanners. Each gets more effective range and coverage at the same tuning. A single placed scanner uses the entire existing allocation. With all scanners unplaced, the allocation is retained for when one is placed again. Both the Motor Pool and Training Grounds radar previews update immediately. Apply or save the bus configuration to use those angles in manual radar and BW. For example, a lens moved from 45° to 180° is now addressed by `Scanner(180)` or `Scanner(position=4)`.

Owned tanks and packages save angles alongside bus allocations. Existing tanks retain their installed equipment and original angles until edited. If a borrowed tank’s built-in BW program requires scanners absent from the starter build, the exact source goes into the BW Library for editing.

## Performance formulas

Bunny and legacy shared-bus setups have one 100-point editing budget and four categories. Raptor, Rhino, Mantis and Scorpion display 2, 4, 6 and 8 independent buses. Each bus has its own 100-point capacity. **Move to bus** opens a selection dialog that reflows within the viewport and keeps Close above the scrollable choices. A move succeeds when the destination has room. Tap an installed scanner dot to switch off its allocation and release its bus capacity. Tap again to restore power within available capacity, up to the last allocation in this draft or the default for a reopened draft. Zero allocation is saved with the scanner’s bus assignment. Slider increases use unused capacity and eligible allocations on that bus. Scanner aperture and weapon tradeoffs use the existing tuning controls. The radial plot and color-matched legend identify each mounted lens and display its effective range and aperture on a common scale based on the installed lenses’ maximum ranges. Changing a bus allocation keeps that scale fixed. Older category drafts on these hulls open with the existing default wiring and current allocations. Explicit device assignments and allocations save with the draft. See [tank class hardware](../vehicles/TANK_CLASSES.md#assembly-and-saves). The installed computer keeps its existing cores, CPU budgets, and queue limits. All eight scanner directions retain independent commands and cooldowns.

Let `p(a) = 1 - (1 - a/100)^2` for the standard bus and let `t` be the secondary slider from 0 at the left endpoint through .5 at center to 1 at the right. The provisional left and right weights are `1 - .25t` and `.75 + .25t`. Master power multiplies both weights.

| Device | Effective behavior and limits |
| --- | --- |
| Drivetrain | The existing curve gives about 15 forward studs/s at 5% before terrain, or the full rating if the rating is lower. Forward, reverse, and tracked turning use that fraction. Wheels retain their steering angle and geometry. Terrain, traction, water, and slopes still apply. |
| Turret | `catalog traverse speed × p(master)` for yaw and pitch, from zero to the installed rating. Mechanical angle stops remain in force. |
| Scanner array | For `N` placed lenses out of `I` installed on a shared bus, each reserves `master/N`. The coverage curves use `min(100, master × I/N)`, preserving the original array coverage when all installed lenses are placed and improving it when lenses are parked. On multi-bus layouts, each lens uses its independently configured allocation. Cone linearly interpolates the wide-end calibration points (0%, 0°), (5%, 5°), (30%, 90°), (50%, 110°), and (100%, 180°). Multiply that aperture by the left weight (1.00 wide, 0.875 balanced, 0.75 range). Range interpolates the balanced points (0%, 40 studs), (30%, 100 studs), (50%, 120 studs), and (100%, 180 studs). The slider scales the gain above 40 studs by the right weight divided by the balanced weight of 0.875. Range and aperture scale by each installed lens’s catalog rating relative to the standard scanner and stay within the existing hardware limits. Catalog distance effectiveness still applies. All eight installed lenses can work concurrently using their own shares. BW acquisition is catalog acquisition divided by the lens curve. Manual radar waits for that acquisition and keeps its sweep interval and physical cooldown as minimums. |
| Cannon | Projectile speed is `catalog speed × (.65 + .35 × p(master) × left weight)`, bounded by **15.6–24 studs/s** for the standard cannon. Reload interval is `catalog interval / (p(master) × right weight)`, with a physical minimum of **0.65 s**. Windup is `catalog windup / max(p(master), .0001)`, with a physical minimum of **0.20 s**. The interval starts when preparation starts. |
| Gatling | Same speed formula, bounded by **55.25–85 studs/s** for the standard Gatling. Round interval is `catalog interval / max(p(master) × right weight, .0001)`, with a physical minimum of **0.10 s**. It has no windup. Heat accumulation, maximum burst, and the **2 s** overheat lockout are mechanical. |

The Garage shows a 40-stud configured range at zero scanner power. At zero power a device cannot actuate. BW reports disabled readiness, no usable scanner geometry, and zero projectile speed for a Garage-configured weapon. With 100% dedicated to eight standard lenses, each lens still has 12.5% allocation for scheduling. The maximum attainable range is **200 studs**, while maximum cone is **180°**, at opposite endpoints. Higher allocation can shorten operating time until the existing timer floor or a mechanical limit is reached. Weapon damage, projectile flight model and maximum travel, and the scanner ray/terrain budgets are independent of the sliders.

## Migration and BW observability

Owned layouts persist per-device bus numbers and allocations alongside the existing tuning fields and saved program source. Garage presets remain session-scoped and separated by class, mobility and weapon. BW runs thread blocks from the same saved source and reports utilization for each installed bus. Arena category caps still use the combined allocations for each device category.

Existing per-lens allocations are summed into the array category. Configurations whose individual buses reserved more than 100 points in total are normalized proportionally when loaded as a Garage draft. Both secondary sliders start centered.

The 15 public personalities retain their original BW programs. Public tanks roll a 100-point bus at spawn and get a different allocation when replaced after destruction. Hunter gives 75 points to its drivetrain, Sniper gives 75 to its turret, and Sentinel, Prospector, and Trailblazer give 75 to their scanner arrays. Crazy gives zero to scanners, and Tower gives zero to the drivetrain. Other personalities roll a 50–70 point lead category. All remaining enabled categories get at least five points and share the rest randomly. Returning a public tank to its built-in Auto program restores that tank's current spawn roll.

BW retains the physical `sensor0` through `sensor315` device entries and unchanged scan directions and instruction fees. `get_bus_configuration()` exposes the shared master allocations and slider positions. `get_tank_state()` exposes the effective lens geometry, acquisition, muzzle speed, readiness, and motion ratings. Successful `Scanner` results include effective range and cone. Scanner indicators still report completed acquisitions and observed objects. The Garage and BW use the same component and timing calculations as the simulation.

## Play-test in Studio

1. Sync the repository and start Play. Choose Main Menu → Garage, cycle to a chassis/weapon combination, and verify the previews while dragging master and secondary sliders. Saving and reopening the Garage should retain the setup in that server.
2. Enter a matching public tank manually. Compare `get_bus_configuration()`, `get_tank_state()`, and `get_weapon_speed()` to the Garage readouts. A successful scan should return the same range and cone. Check scan targets near the new cone and range boundaries.
3. Try both weapon types. Time cannon preparation and intervals, Gatling round spacing and overheat, and compare projectile travel using fixed-distance targets. Switch the public tank to built-in Auto and check that it restores its default. Repeat fire and scans with the relevant master allocation at zero.
4. Drive onto a blue pad in Mouse Direct and verify the cursor appears. Open Configure Tank and select Bus, change a slider, and apply it. Try the same on touch. Close the panel and confirm the tank still cannot fire or run BW. Drive clear and verify the bay closes and the new tuning is active.
5. With two clients, fire at a tank as it enters and leaves a pad. Try turning Auto on at the pad boundary, and exit or disconnect while inside. Compare the server contacts and tick metrics with 15 autonomous tanks.

## Standard bus profiles without Garage tuning

These defaults describe the standard hardware profiles. Garage tuning uses the separate formulas above, including its own projectile speed and radar range rules.

Each physical device belongs to exactly one bus. Devices on a bus must reserve no more than **100% total allocation**. Idle devices do not donate their reservation. Multiple devices on the same bus can operate concurrently. Any thread can command any installed device, regardless of which bus hosts it.

Effective device performance is:

```text
a = allocationPercent / 100
performance = 1 - (1 - a)^2
```

| Allocation | Performance |
| ---: | ---: |
| 0% | 0%, disabled |
| 25% | 43.75% |
| 50% | 75% |
| 75% | 93.75% |
| 100% | 100% |

Performance affects movement speed caps, turret rotation rate, weapon preparation/firing intervals and scanner acquisition time. It does not increase projectile speed or damage, or replace acceleration, recoil, collisions and airborne momentum.

Radar range currently remains **150 studs at 100% distance effectiveness**, independently of bus sharing. Hardware has configurable range/effectiveness fields for future equipment selection.

### Default allocations

Boomer shares bus 1: drivetrain 40%, turret 20%, weapon 20%, and each of its eight sensors 2.5%. Its effective drivetrain performance is 64%; turret/weapon performance is 36%.

Rattler reserves buses 1/2/3 for drivetrain/turret/weapon at 100% each. Its eight sensors share buses 4–8; paired sensors reserve 50% each and single sensors reserve 100%.

The development **Hardware Configuration / N threads** editor can override defaults while a program is stopped. Configuration persists across battle reset; program variables and active work do not.
