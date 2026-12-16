# World Editor validation and readiness

## Preview fallback and legacy Arena acceptance

When competitive requirements are incomplete, explain the exact missing item and link to the relevant control before offering a sandbox preview of the resolved game world. Invalid geometry or a failed save requires corrective action or a clearly identified local preview.

For the legacy local Studio or Team Test Arena route, require a registered playable mode and a vacant shared battlefield. Use draft marker-based team deployment with the owner's validated Motor Pool or stock tank and the supported Bunny or stationary stock options. Restart remounts the snapshot, deploys fresh temporary tanks and clears round visuals. Cleanup releases participants and restores Training Grounds. Returning to the editor closes the previous test session. A new test can replace fully cleaned-up results left by the same host, including after importing another draft. These tests make no persistent gameplay writes.

Validation distinguishes malformed data, missing setup, unavailable assets, incompatible format requirements, disabled content, and ready/playable content. It checks the exact world revision, game version, format, marker/start capacity, asset access, rule ranges, team policy, and tank/equipment deployment requirements.

Drafts may save with incomplete competitive requirements and may run in a private sandbox only after safe geometry/document validation. Competitive launch and publication require server-side validation of a detached world/game pair. Editor errors identify the affected context, field/object, source of the requirement, and corrective action.

Automated checks cover document/compiler/geometry/server integration and lifecycle. Native Studio verification remains required for viewport/input behavior, Save & Play, two-client isolation, team/objective/spawn behavior, publication pinning, and live physics/rendering. A native gap is not permission to weaken an automated invariant.

## Setup checklist

The named game's Setup checklist shows draft diagnostics for enabled formats, rule values, target bindings and deployment capacity. Target cards distinguish unplaced markers from existing markers that still need to be selected. Cards use the marker inspector's display labels and show the current and required values where the validator supplies them.

**Select** closes the checklist, reveals and focuses the named object, and opens the inspector. **Add Zone** arms ordinary marker placement. It supplies the required team, group capacity or ordered checkpoint properties when the requirement determines them. The author chooses the location and confirms placement. Objective targets are committed separately through **Choose targets** and **Apply targets**.

When the draft requirements pass, the checklist requests format checks through Arena test options. Compatibility and deployment attach entity references and measured requirements to geometry diagnostics. The checklist resolves those references to displayed names and provides corrective actions. The same checks still run at launch and publication.

Autonomous Opponents diagnostics link to Controls. The server checks all classes the policy can select, package equipment, program availability and compatibility, and each enabled format’s human minimum and full deployment geometry. Drafts may save with incomplete pools. Configured gameplay tests and publication require a valid pool.

## Test modes

For an immediate named-game test, choose **Test → Test this game** and select an eligible format. The editor saves the current world and game before launching. The server chooses compatible player and autonomous configurations under the format and game rules. Authored opponent pools and Specific Tank Starts keep their existing precedence. Editor tests remain progression-disabled. The existing **Save & Play This Game** path provides explicit developer roster configuration.

| Mode | Revision source | Competitive requirements | Persistence and authority |
|---|---|---|---|
| Global sandbox | Acknowledged Global revision, or the current draft after an explicit save path | No Arena eligibility, teams, objectives, or legacy five-start requirement | Private snapshot, no catalog write, temporary stock tank and safe fallback start when no authored start is usable |
| Named-game preview | Acknowledged Global plus acknowledged game differences | Valid geometry and resolved game rules are required for configured preview. Incomplete competitive bindings may fall back to sandbox with an explicit explanation | Private preview, no publication, no sibling or catalog mutation |
| Play With Friends | Owner’s exact acknowledged saved revision and authorized private lobby grant | World/document safety, participant and equipment readiness, and access policy | Private match snapshot, competitive rewards disabled, source remains private |
| Public match | Active immutable world and game publication versions | Every selected format, asset binding, marker, team, spawn, objective, and deployment check | Reserved server receives a pinned reference and cannot resolve a later draft or pointer |

Sandbox validation uses the same geometry, spawn safety, asset, and document validators as runtime where applicable. It may provide temporary stock tanks at numbered starts, team/group/individual/race markers, and developer possession. Fill-every-start tests can exceed ordinary roster size and must use the same equipment and spawn checks. A failed save or unsafe geometry is distinct from incomplete competitive rules.

Arena spawn clearance uses fitted collider polygons for face-based assets, as in sandbox play. For elevated starts, walkable faces use a local height bound over the tank footprint so a distant high vertex cannot block an otherwise clear start. A blocked spawn names the marker and solid asset when their instance names are available.

### Developer test possession

`PlayerWorldServerIntegration` covers saved-world launch, numbered and marker-only starts, cycling and cleanup, plus fitted spawn clearance using the shipped rock and rope-bridge catalog profiles. `ArenaTestPossession` covers expansion beyond a team or individual format's capacity and deployment at distinct starts.

In an authorized Studio Arena test, **Fill every spawn and enable possession** starts enabled. The default stock choice is Rattler for a Gatling-only format and Boomer otherwise, when that option is available. Individual slot controls appear when fill is off. Choose a stock tank or an owned tank configuration to copy into every slot, then choose **Idle** or **Assigned Bunny program** for tanks you leave. Stock Bunny tanks use the existing stock example. An owned tank needs a compatible assigned program for Bunny behavior. Non-race rosters can expand beyond the format capacity when extra authored positions exist. Race fill mode populates the configured roster using the generated grid. An individual race needs one unassigned Race start line, and a team race needs one line per team. Editor launch checks the grid for the selected roster. Publication checks the full format grid. A race that restores the world between attempts rejects an expanded roster of more than one racer. Deployment validates the expanded roster and its equipment without editing the saved format.

Sandbox deployment attempts numbered starts first, then Team Spawn, Team Spawn Group, Individual Spawn, and Race Start markers in document marker order. Group capacity expands into laterally spaced positions. Unsafe anchors are skipped and the normal safe fallback applies if no tank can be placed. Elevated anchors use fitted support height and polygon clearance when available. In Classic and Royale sandbox play, **N** and **Shift+N** cycle the owner's available temporary tanks in spawn order, with wraparound. The server restricts selection to the owner's sandbox roster and skips other occupied, retired, waiting, or destroyed tanks.

Use **N** for the next tank, **Shift+N** for the previous tank, or the matching touch buttons under **Details**. Slots cycle in deployment order across teams. The live score stays visible with the details panel collapsed. The developer HUD shows the controlled tank, team and slot number, with an expandable equipment and bus readout. Text focus and the open Bunny editor suppress the keyboard shortcut. Manual control obeys the game's rules. Temporary tanks keep their own state and scoring identity when the developer moves between them. A running Bunny program pauses during manual possession and resumes from its retained state on release. Temporary roster slots stand in for players in occupancy tests.

Dying tanks remain selectable as camera targets during the three-second death sequence. They cannot drive or fire. The cycle skips finished wrecks and includes each slot again after respawn. If a result occurs during the death sequence, the test holds the result and presents it once the sequence ends. These controls are available only to the authorized developer host in the editor test. The test creates no persistent ownership or competitive rewards.

**Native Studio verification pending.** Launch a solo 3v3 and cycle in both directions on keyboard and with touch buttons. Verify the camera, input release, health, equipment readout, and team-scoped objectives while switching sides. Check that the shortcut is suppressed in chat, text fields, and the Bunny editor. Shoot out a bridge beneath a previously controlled tank, verify credit follows the firing participant, then test dying-camera selection, wreck skipping, and respawn. Park several tanks in different occupancy zones and check the objective advances. Replay with distinct Bunny programs or changing runtime state, and check ordinary private and public sessions expose no possession controls.
