# BW-087 Arena game model validation

Arena registers one implementation, `team_deathmatch` v1. The game models below are named rule and objective compositions of that runtime. The marker palette is broader than the runtime. For example, an Objective Zone is a destination capability, with no standalone destination or capture-the-flag runtime. No Teams requires racing. Team formats use two hostile teams and support custom capacities up to six per team, subject to supported starts and objective capacity. Public team queues advertise 1v1, 2v2 and 3v3. A named publication must pass validation for every declared format.

## Authoring requirements

| Model | Geometry, markers and rules | Scoring and ending |
|---|---|---|
| Team Deathmatch | Clear team spawns or spawn groups. Flat ground is sufficient. Enable weapons and destruction scoring. Choose respawn and score/time limits. | Enemy destruction credits the attacker’s team. Score cap, elimination without respawn, or timer with optional overtime determines the outcome. |
| King of the Hill | Team starts and a bound Occupancy Zone or checkpoint volume. Configure scope, hold time, occupancy condition and interruption policy. Distinct occupants need enough separated zones and team positions. | Award hold points once or at each recurring interval. A finishing hold wins for its subject. Unfinished goals fall through to the configured time/score outcome. |
| Checkpoint Route | Team starts and a bound ordered checkpoint route. Set traversal direction, repetition, resets, attribution and goal completion. Repeatable routes need distinct stages. | Traversal awards configured points and ends the match if enabled. Out-of-order contacts follow the configured reset policy. Timer handles incomplete routes. |
| Target Objective | Team starts and a bound destructible asset. Configure eligible attack sources, scope and destroy, damage or preservation criteria. | The configured asset condition awards points and can win or defeat the assigned subject. Preserve conditions use their own timer. |
| Falling Bridges | Team starts, destructible supporting spans and a hazard below. Enable environmental kill scoring. This composition needs no asset binding or fixed bridge count. | Direct kills and verified support-collapse attribution score. Unassisted hazard deaths do not credit an opponent. Score cap or timer ends the example. |
| Ravine Top/Bottom | Separate crosser and defender starts. Bind bridge sections for defender fire, ordered routes for crossings, and a ravine Scoring Zone. Configure role-specific targeting and per-deployment scoring. | Crossings score for crossers. Falls score for defenders and reset incomplete traversal without duplicate hazard credit. Score cap or timer ends the match. |
| Circuit Race | Race Start grid, ordered checkpoint route and directional finish. Set lap count and finish policy. Add recovery or failure markers only when the policy needs them. | Valid laps lead to a ranked finish. Grace period and race timeout classify unfinished entrants. |
| Downhill Time Trial | Sloped terrain, Race Start, ordered gates and finish. Set Best outcome, attempt limits and stagger. Bind a failure zone for failure penalties and add a safe recovery position when needed. | Best adjusted valid attempt wins. Invalid or unfinished attempts do not outrank a valid finish. Attempt and overall deadlines bound the match. |

All models use normal tank eligibility and safe spawn validation. Overrides for destruction, respawn, and shared victory/defeat are independent of the model. Configured autonomous opponents require compatible owned packages and BW programs, enough human players, and safe deployment for eligible formats. Publication freezes the autonomous pool. Stock race fill needs permitted Bunny control and visible course information. Stock battle opponents have no guaranteed objective-solving behavior. Specific Tank Starts may work in editor and private matches but exclude that publication from the public rotation.

## Verification matrix

**A** means automated contract verification. **S** means simulated gameplay against the production Arena runtime. Save & Play here covers its named-game setup and simulated match, with the native interaction pending. Public registration and voting eligibility use a local test catalog. Hosted verification remains pending for every row.

| Model | World Editor authoring | Configuration validation | Save & Play | Publication | Arena registration | Match initialization | Objective progression | Scoring | Match completion | Native Studio verification | Known limitations |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Team Deathmatch | A | A | S | A | A | S | S | S | S | Pending | Live combat and respawn pending |
| King of the Hill | A | A | S | A | A | S | S | S | S | Pending | Native occupancy sampling and AI tactics pending |
| Checkpoint Route | A | A | S | A | A | S | S | S | S | Pending | Native high-speed crossings pending |
| Target Objective | A | A | S | A | A | S | S | S | S | Pending | Native hits and asset replacement pending |
| Falling Bridges | A | A | S | A | A | S | S | S | S | Pending | Native support collapse pending |
| Ravine Top/Bottom | A | A | S | A | A | S | S | S | S | Pending | Native crossings, falls and defender sightlines pending |
| Circuit Race | A | A | S | A | A | S | S | S | S | Pending | Native course drivability and AI pending |
| Downhill Time Trial | A | A | S | A | A | S | S | S | S | Pending | Native slope, recovery and AI pending |

Group 107 verifies named-game storage/reopen, authoritative geometry validation, checklist failures for missing bindings, Save & Play setup, immutable publication, private selection, public queue formation, ballots, pinned revisions, tank readiness, stock autonomous fill, runtime objectives, timeout and cleanup. Groups 90, 94, 97–99 and 101 cover combat, public preparation and travel, occupancy and scoring policies, bridge/ravine progression, race recovery and published autonomous pools. Local simulations use numeric fixtures and trusted events. Native per-model client-to-host sessions, native physics and inputs, and hosted rotation are pending.

The checklist and objective target editor treated the checkpoint handler’s allowed-cardinality set as an array. Both now accept the same Route and Ordered requirements as the server. An omitted checkpoint completion flag now uses its enabled default in the checklist. Public fill now checks whether the proposed humans and Bunny tanks can satisfy occupancy goals before offering the game. Public and private deployment also check the actual roster before allocating a match. Existing JSON Import can open a full authoring envelope through normal editor validation.

[Open the reusable reference worlds and instructions](../../worlds/arena-examples/authoring/README.md).
