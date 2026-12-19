# World Editor physics, destruction, and contact effects

This specification owns per-object physics properties that affect runtime collision, damage, support, or contact behavior. It does not define the Arena damage policy; [Arena gameplay](../arena/GAMEPLAY.md) defines match-level eligibility and scoring.

## Physics properties

The Physics inspector exposes only properties supported by the selected object:

| Property | Contract |
|---|---|
| Collision | Independent of visibility, destructibility, and contact effects. A transparent block may remain an editor guide while being invisible in play. |
| Destructible | Enables the destruction settings below. HP is 1–100,000; initial and restoration HP are positive and no greater than maximum HP. |
| Regeneration | Destructible-only. Delay is 0–3,600 seconds, with a default of 5 seconds. |
| Asset traction | Collider-capable assets accept 0–100%; blank means inherit. It is not terrain-cell traction. |
| Physical movability | Read-only where the asset is fixed. The editor does not invent a new movable-asset model. |
| Zone/collider information | Diagnostic/read-only information, not an authoring override. |

Sound blocks and start markers do not expose unsupported collision or destructibility controls. A kill volume that bullets must pass through uses Collision Off and Destructible Off.

## Destruction and support

Damage sources use the supported source identifiers. Blank source values inherit defaults. A destroyed instance immediately loses authoritative support and projectile-query participation. The author chooses the section action:

- `Remove` hides the section’s visuals.
- `DisableSupport` retains the visible shell but releases its support.
- `Replace` displays a visual-only catalog asset.

Linked sections are entered by stable IDs. Validation rejects missing links, links to indestructible instances, and circular support graphs. Each section’s settings are independent. Deletion, duplication, property edits, and link edits use ordinary world history. The editor overlays destructible sections and their links; preview may cycle damaged, destroyed, and restored visuals without changing the draft. Arena testing is required to verify authoritative support removal and regeneration.

## Contact Effects

Contact Effects are per-instance data for ordinary placed assets, drawn shapes, and scoring-zone markers. Scoring-zone contacts use their logical gameplay volume and the existing Contact Effects runtime; their non-solid geometry supports both absolute and terrain-relative positioning. They may configure:

- damage behavior and amount (fixed points or a percentage of maximum health);
- entry or periodic timing, with an impact-speed threshold;
- affected team IDs and normal, no-response, or amplified response;
- checkpoint reset and optional team points;
- score repetition;
- optional catalog sound and contact flash.

A solid asset uses fitted physical contact and may also detect tank overlap. A non-solid asset uses a trigger following its authored bounds. `No response` makes an authored hazard pass-through; disabling damage does not remove the other effects. Omitted settings preserve existing asset and scoring-zone behavior. Contact edits participate in undo, duplication, save, and export. For scoring-zone effects, the authoritative entry goal is processed before contact damage or force, and outcome evaluation waits for the full simulation step.

## Verification

Verify conditional inspector visibility, numeric validation, stable-ID link diagnostics, transparent-block independence, support removal/restoration, contact timing and team filtering, and editor undo/save/export. Use the shared geometry and Arena tests for fitted contacts, support under the full tank footprint, projectile queries, environmental attribution, and regeneration.

Source boundary: `WorldObjectGeometry`, `FootprintSupport`, `WorldEditorScene`, `TankSimulation`, and Arena damage/support modules.

## Restoration and destruction settings

**Destruction settings.** Enable Destructible in Physics for the selected instance and expand Destruction Settings. Maximum health uses the existing HP control. Initial and restoration health must be positive and at most maximum health. Resistance ranges from 0–100%. Damage sources use the supported source identifiers. Blank values inherit the defaults. A destroyed instance immediately loses authoritative support and projectile queries. Remove hides its visuals, DisableSupport retains the visible shell, and Replace displays a visual-only asset from the catalog. To release sections, enter the stable IDs of the linked destructible instances. Validation rejects missing, indestructible, and circular links. Each section is otherwise independent. The Gameplay Markers overlay labels destructible and linked sections. The preview cycles through damaged, destroyed, and restored visuals without editing the draft. Use an Arena test to inspect support removal and restoration.

Regenerates and Regeneration Delay control in-match restoration. Restoration waits when a live tank overlaps the original collider. A moving or spinning asset pauses when destroyed and resumes from that phase when safely restored. A round reset or rematch restores the authored starting health and motion phase.
