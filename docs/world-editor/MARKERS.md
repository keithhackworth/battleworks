# World Editor gameplay markers

[Specific Tank Start](SPECIFIC_TANK_START.md) marker binds a temporary tank, its loadout, and its BW behavior to a start position. Its deployment contract covers both Arena and authored-world sandbox play.

Gameplay markers are editor metadata. They have no physical collision and are authored independently from placed assets, while their transforms and bindings are validated against fitted support geometry.

## Placement and ownership

The Gameplay Markers tool groups placement choices under Racing, Falling Bridges, King of the Hill, Team Deathmatch, Ravine Top/Bottom and General-purpose. It opens the relevant section when the effective game configuration changes, or General-purpose in Global. An author can expand any section. Section headers use the theme heading style and card background. Indented choices use the primary style for required markers and the secondary style for optional markers, with requirement labels visible in both cases. Repeated marker types share placement, selection and history. Required options are interchangeable ways to supply team deployment capacity. The first item of each game section opens a scrollable setup guide while preserving the editor context and placement selection. Hover or focus a marker type to preview its purpose in the bottom status bar. The status bar restores the latest editor message when the preview ends. The Place button stays visible above the independently scrolling marker list. Numbered starts retain their count and placement semantics; five starts remain the legacy play-test acceptance minimum, with three tanks per start. Every marker can be placed on terrain or on a solid asset. Placement stores fitted support height, and spawn/recovery validation checks support under the full tank footprint. Unsupported snap previews retain the last valid position. Duplicate and Delete use normal world history; View can hide marker geometry and labels.

Selected markers expose X, Z, heading, and registered properties. Heading can be edited numerically or with the horizontal rotation ring. Team spawns show team color and heading; checkpoints show order and travel direction. A ground marker is a non-colliding sign at terrain/fitted support height with editable text, width, depth, and heading; play-facing text is broadcast-filtered.

Marker identity is stable across rename and move. Deleting an asset removes any objective link in the same undoable edit. Asset objectives have a stable ID and optional team and game-mode scope. Validation provides a locate action for incompatible or missing marker bindings.

## Race marker sizing

Select Race start, Race checkpoint, or Race finish and choose **Resize**. Drag the red handle to widen or narrow the gate around its center, or enter **Gate width** in the inspector. Checkpoint and finish markers also have blue depth and green height handles. Height changes keep the base fixed. Dragging uses the existing grid and undo behavior. For a Race start, **Gate width** determines how many tanks fit across the line. **Grid spacing (studs, blank for automatic)** sets center-to-center spacing with a minimum enforced by tank clearance. Automatic spacing fits as many tanks across the line as it can with at least one stud between hulls, then spreads them out up to six studs apart. Rows use six studs of clearance behind the preceding row. One line serves all individual racers, or one line per team serves a team race. Racers fill the front rows across eligible lines in round-robin order, then fill rows behind them. Place the line on clear ground with room behind it for the configured roster. The server checks every generated position and the racer retains their assigned slot for restarts and recovery to the start.

For a checkpoint or finish gate on a hill, choose **Move** and drag the green Y handle to raise or sink the entire gate while keeping X/Z and gate dimensions fixed. **Support elevation** sets the gate base directly in studs. Clear it to follow the terrain again. Horizontal dragging fits the gate to the surface again.

Lap count belongs to the named game. Open **Game Rules → Objectives → Race start & timing → Laps to finish**. Enable racing, bind the ordered checkpoint route and finish line, and set the number of laps there.

## Objective markers

**View → Zone Visibility** shows individual checkboxes for scoring, objective, occupancy, and configuration zones, with Select all or Unselect all at the top. Hidden zones are removed from viewport picking and rendering for that world in the current editor session. Visibility changes leave the world document and gameplay bindings intact.

Checkpoints are non-colliding volumes with instance name, width, depth, height, and yaw. Ordered routes use authored sequence ID/order or explicit binding order. A participant must enter the next checkpoint; an early later checkpoint does not advance progress, and one continuous overlap counts once. Equivalent-checkpoint groups represent one stage. Direction, forward/reverse completion, lap, alternating, restartable, repeatable, points recipient, and destruction/respawn reset behavior are configured by the objective contract in [Arena gameplay](../arena/GAMEPLAY.md). A detected position discontinuity clears the attempt; earned points remain until match restart.

Scoring, occupancy, and objective zones support **Move** on all three axes, **Resize** on each local axis, **Scale** uniformly or per axis, and **Rotate** around X, Y, or Z. Select a zone and switch tools to see its handles and numeric fields. Move and Rotate support local and world axes. Dragging or editing X/Z in the inspector places the center along those axes. A viewport move pins elevation so the zone keeps its height across slopes. Clear **Support elevation** to follow terrain again. Scaling factors apply to the current dimensions. Existing objective-zone radius supplies the default width and depth until those dimensions are edited. Scoring and occupancy use the authored orientation for runtime detection and overlap validation. Zone entry scoring binds **Scoring zone** markers. **Objective zone** markers provide destination targets. The target picker reports an incompatible marker by name when a search finds it. Objective editing is scoped to one selected objective, and reset events, eligibility, scoring, occupancy, and finish outcome remain independently configurable.

The Race recovery marker exposes a named checkpoint picker in **Object actions → Gameplay rules**. It lists gates from the bound course, including equivalent gates in a bound stage. A recovery point belongs to one stage and must sit on safe support within the shared recovery distance on the approach side of its selected gate.

## Verification

Test placement on terrain and fitted asset tops, heading and grid snapping, unsupported previews, stable IDs, objective deletion/rebinding, start capacity and separation, marker visibility, checkpoint direction/order, and full-footprint spawn/recovery safety. Validate a saved world and an Arena draft; editor-only marker presence is not proof of runtime readiness.

## Configuration zones and numbered starts

- **Configuration zone** places a blue Training Grounds configuration pad. Use the inspector to set its width, depth, and heading. Authored pads replace the default pads when playing that saved Training Grounds world. They do not enable garage actions in Arena matches.

Start placement arms the next numbered area. Each holds three tanks; five are required to test. Place on clear supported ground; start centers must be 40 studs apart. Selected zones support ground drag, X/Z/yaw, and deletion. Opening a legacy two-spawn document leaves the stored source intact and requires placing numbered zones in the draft.
