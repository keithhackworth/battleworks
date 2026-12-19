# Arena runtime contract

Arena is the reusable multiplayer runtime. A world supplies authored geometry, starts, markers, and settings; a game definition supplies a registered implementation, formats, typed rules, objectives, and permitted overrides. Individual games are data, not engineering documentation.

The server owns match admission, world/game resolution, team assignment, spawn safety, tank/equipment readiness, damage, destruction, respawn, scoring, victory, results, and cleanup. A match pins immutable world and game versions plus resolved rules. Training Grounds, Classic, editor sandbox tests, private matches, and public matches must not silently share progression or publication authority.

Reusable primitives include team rosters and capacities, numbered/group/team/individual/race starts, spawn reservation and fallback, authoritative projectile and damage events, round and continuous lifecycles, objective hooks, score aggregation, overtime, disconnect/reconnect policy, and result publication. Registered game implementations declare requirements and validation; adding a game from existing primitives should require data/configuration only.

The game-scoped autonomous opponent pool fills vacant seats at match initialization after human tank readiness. The human minimum counts only human seats. Authored fills use existing participant slots and the same Bunny startup, spawn, objective, damage, score, and respawn paths as the rest of Arena. Late arrival and reconnect remain tied to the existing human roster. A configured autonomous opponent uses its selected BW program as its controller.

Primary modules are `ArenaService`, `ArenaRegistry`, `ArenaRules`, `ArenaMatch`, `ArenaMatchSetup`, `ArenaOpponents`, `ArenaSpawnSafety`, `ArenaDamagePolicy`, `ArenaObjectives`, `ArenaScoringZones`, `ArenaQueue`, and `ArenaVoting`. Verify with the Arena phase, battle, combat, transport, and ownership test groups.

Known release boundary: native multiplayer, cross-server handoff, live performance, and publication UI acceptance must remain explicitly tested before enabling competitive progression. See [roadmap](../roadmap/ROADMAP.md).

Hosted terminal results stage eligible rewards before closing transport. The existing viewer filter exposes only the participant's own payout. Reward plans use the pinned policy version and an authoritative terminal result. Public, private and Training Grounds payouts remain disabled by default. See [rewards and progression](REWARDS_AND_PROGRESSION.md).


## Team identification

Team matches expose the viewer's runtime assignment as `viewerTeam` in the filtered match view, including editor possession. Deployment populates `arenaTeam` and `arenaTeamName` on each tank's render state and seat reading. The server refreshes both fields from the registered match and tank assignment in each snapshot; individual games and ordinary sandbox tanks omit them. Human and autonomous slots share the same deployment and respawn path. `ArenaTeams` resolves authored display names and the shared team color palette. The renderer and the bottom control HUD consume the authoritative snapshot; the existing Arena scoreboard consumes the filtered match view.

## Deployed tank camera

Classic, Training Grounds, Arena, and editor playtests use the same deployed tank camera through `BattleClient`. Right-drag or swipe an open area of the battlefield upward to lower the orbit. Below 30 degrees, the orbit eases closer and raises its pivot toward the tank's upper body, allowing a level view and up to 6 degrees of upward tilt. The low orbit follows rendered tank elevation, including on slopes and in tunnels. The camera suite covers the orbit limits, tank-relative height, and desktop and compact projection.

## Studio performance diagnostics

Playground server diagnostics report five-second averages and peaks for fixed-step phases. The `contacts` timer is nested inside `physics`, so adding those values double-counts the solver. `physics` ends before the `projectiles` phase begins; Arena occupancy sampling and its queued goal-event processing occur in `projectiles`, not `physics`. Per-tank `ZoneEntryScoring` sampling does run in the post-contact part of `physics`. `tick` spans the full fixed step and overlaps the phase buckets.

The detail line aggregates objective occupancy samples, zone containment checks and hits, occupancy-goal evaluations, base state writes versus changed scalar fields, score/history writes, contact broadphase candidates and SAT axis evaluations, obstacle-cache rebuilds, world-object body/support-geometry counts, moving-object pose updates, terrain samples, and per-tank simulation/finalization time. Occupancy updates local match state; it does not write replicated attributes per sample. Match state is returned through the request/response `ArenaTestState` action. The vehicle terrain path currently uses heightfield sampling rather than raycasts; the raycast counter is reported separately. These counters are enabled only with the existing Studio diagnostics instance. Compare repeated runs with the same world, tank positions, and inputs before attributing a mode difference to objective logic, collision geometry, or terrain.

### Studio world-collision registration report

Starting an Arena Test in Studio prints a bounded `[BattleWorks world collision]` report after the installed collision registry is assigned to the same `worldObjects` collection consumed by simulation. Authored named-game tests include Global/game identity and revisions, additions, overrides and exclusions; other test paths still report the resolved world and mode even if named-game context is unavailable. The report includes resolved object count, live and generated body totals, duplicate IDs, source/type/asset/registration-path aggregates, per-object body-count distribution and the largest contributors. It reports terrain-following shapes separately and counts generated terrain, paint, objective visualization, and gameplay-marker bodies only when they enter the authored world-object collision registry. These are initialization-only diagnostics; they do not alter collision registration or run during simulation ticks.
