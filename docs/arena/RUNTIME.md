# Arena runtime contract

Arena is the reusable multiplayer runtime. A world supplies authored geometry, starts, markers, and settings; a game definition supplies a registered implementation, formats, typed rules, objectives, and permitted overrides. Individual games are data, not engineering documentation.

The server owns match admission, world/game resolution, team assignment, spawn safety, tank/equipment readiness, damage, destruction, respawn, scoring, victory, results, and cleanup. A match pins immutable world and game versions plus resolved rules. Training Grounds, Classic, editor sandbox tests, private matches, and public matches must not silently share progression or publication authority.

Reusable primitives include team rosters and capacities, numbered/group/team/individual/race starts, spawn reservation and fallback, authoritative projectile and damage events, round and continuous lifecycles, objective hooks, score aggregation, overtime, disconnect/reconnect policy, and result publication. Registered game implementations declare requirements and validation; adding a game from existing primitives should require data/configuration only.

The game-scoped autonomous opponent pool fills vacant seats at match initialization after human tank readiness. The human minimum counts only human seats. Authored fills use existing participant slots and the same Bunny startup, spawn, objective, damage, score, and respawn paths as the rest of Arena. Late arrival and reconnect remain tied to the existing human roster. A configured autonomous opponent uses its selected BW program as its controller.

Primary modules are `ArenaService`, `ArenaRegistry`, `ArenaRules`, `ArenaMatch`, `ArenaMatchSetup`, `ArenaOpponents`, `ArenaSpawnSafety`, `ArenaDamagePolicy`, `ArenaObjectives`, `ArenaScoringZones`, `ArenaQueue`, and `ArenaVoting`. Verify with the Arena phase, battle, combat, transport, and ownership test groups.

Known release boundary: native multiplayer, cross-server handoff, live performance, and publication UI acceptance must remain explicitly tested before enabling competitive progression. See [roadmap](../roadmap/ROADMAP.md).

Hosted terminal results stage eligible rewards before closing transport. The existing viewer filter exposes only the participant's own payout. Reward plans use the pinned policy version and an authoritative terminal result. Public, private and Training Grounds payouts remain disabled by default. See [rewards and progression](REWARDS_AND_PROGRESSION.md).
