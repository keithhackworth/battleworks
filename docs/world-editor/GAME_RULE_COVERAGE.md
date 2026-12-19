# Game Rules coverage and legacy cutover audit

`ArenaDefinitions.worldAuthoring()` owns the 81 registered rule keys. `WorldGameRuleSections` enumerates the exact schema paths under `definition.rules`, including the TeamA and TeamB suffixes of scoped rules. The registry owns the kind, default, allowed values and bounds. Global defaults are optional at `defaults.rules`. An explicit game value wins, including false and zero. Reset removes the local key. Target IDs and disabled subordinate rules are retained as authored data.

| Destination | Existing schema paths | Runtime owner |
|---|---|---|
| Match | `definition.formats`, `teamNames`; duration, overtime, overtimeLimit, respawn, respawnDelay, spawnProtection | ArenaFormats, ArenaCompatibility, ArenaMatch, ArenaSpawnSafety |
| Combat | weapons, weaponDamage, contactDamage, collisionDamage, friendlyFire; projectileTanks, projectileAssets, projectileObjectiveGroup, collisionTanks, collisionAssets, collisionObjectiveGroup, environmentTanks and their team variants | ArenaDamagePolicy, ArenaMatch, ArenaDestruction |
| Equipment | equipment, busDrivetrainMaximum, busMeshMaximum, busScannersMaximum, busTurretMaximum, busWeaponMaximum | ArenaMatchSetup, ArenaBusLimits, ArenaLoadouts |
| Controls | manual, bunny, turretLevelMinimum, turretOverrideMaximum, turretMaximumElevation and turret team variants including turretTeamOverride | ArenaDamagePolicy, TurretAim, ArenaMatch |
| Objectives | raceEnabled and every race rule, objectiveRequirements, bindings, goals and handler parameters | ArenaRace, ArenaObjectives, ArenaGoals, ArenaCheckpoints, ArenaScoringZones |
| Scoring | scoreLimit, enemyScore, friendlyPenalty, environmentKills, environmentPoints, environmentLastAttacker, environmentCreditWindow; goalComposition, goalOutcome and scoring goals | ArenaMatch, ArenaDestruction, ArenaGoals |

## Composite controls

| Reference | Category | Composite and underlying fields |
|---|---|---|
| `config2.png` | Match | The supported-format checkbox row edits `definition.formats[]`. Custom teams pair the two fixed capacities. Individual racing pairs `minPlayers` and `maxPlayers`. The minutes and seconds inputs edit one `duration` value in seconds. Overtime pairs `overtime` with `overtimeLimit`. Respawn groups `respawn`, `respawnDelay` and `spawnProtection`. |
| `config5.png` | Combat | Related firing and damage switches group `weapons`, `weaponDamage`, `collisionDamage`, `contactDamage` and `friendlyFire`. Each targeting matrix compares the shared policy, Team A and Team B. Projectile columns use `projectileTanks`, `projectileAssets` and `projectileObjectiveGroup`. Collision columns use `collisionTanks`, `collisionAssets` and `collisionObjectiveGroup`. Environmental targeting uses `environmentTanks`. Each scoped cell uses its exact suffixed key. |
| `config6.png` | Equipment | The weapon family choice grid displays descriptive weapons from `ComponentCatalog` for the `equipment` policy. Bus capacity groups `busDrivetrainMaximum`, `busMeshMaximum`, `busScannersMaximum`, `busTurretMaximum` and `busWeaponMaximum`. Each cap has a slider and an exact numeric input. |
| `config3.png` | Controls | Manual and autonomous operation pair `manual` and `bunny`. The turret matrix compares shared and named team policies using `turretLevelMinimum`, `turretOverrideMaximum`, `turretMaximumElevation` and their team variants. The team rows also include `turretTeamOverrideTeamA` and `turretTeamOverrideTeamB`. |
| `config4.png` | Objectives | The race course groups `raceEnabled` with its three marker selectors. Race timing pairs laps and attempts, countdown and stagger, and race and attempt time limits. Each authored objective has an expandable card with the parameters and target groups for its handler. |
| `config1.png` | Scoring | The scoring events group contains `enemyScore` and `friendlyPenalty`. Environmental kill credit groups `environmentKills`, `environmentPoints`, `environmentLastAttacker` and `environmentCreditWindow`. Victory controls group `scoreLimit` with a separate objective-victory card for `definition.goalComposition` and `definition.goalOutcome`. |

The category footer counts explicit registered keys. Reset category removes those keys in one history operation. Structured fields such as formats and objective definitions use their existing write paths. Search and Modified only retain companion cells in matching composites. Each registered rule keeps its own help and inheritance action.

## Legacy persistence and consumers

The retired standalone world dialog edited `enabled`, `formats`, `description`, `thumbnail`, `modeRules` and `objectiveBindings` through `ArenaSaveWorld`. Enabling also added the Arena usage. The world catalog identifies this record by owner, source world ID and source identity. Legacy modes persist separately with selection policies, format definitions, base rules, goals, requirements and override allowlists.

The import carries presentation and eligibility to Global metadata, intersect each legacy mode's formats with the legacy world's allowed formats, apply permitted world rules to the paired game's definition, and retain the paired objective bindings. Existing named games and explicit Global values take precedence. Unassigned modes, incompatible pairs and rotations inferred through Any Compatible World need review before materialization. Retain legacy immutable world and mode snapshots for pinned and historical launches.

Published world games consume their pinned `mode.rules` and resolved objective bindings. `ArenaCompatibility` ignores legacy world rules for this path and rejects private rule overrides. It continues resolving legacy fields only for legacy mode/world pairings. This preserves historical publications and rollback. The explicit import copies the legacy draft or the caller’s published mode. It retains source IDs within the world-local namespace so existing scoped markers still resolve. It neither republishes nor changes the catalog. The import copies explicit pairs that can be mapped safely. Legacy Arena eligibility maps to official catalog eligibility. Private eligibility defaults to the existing saved-world behavior. Unresolved catalog markers, capabilities, standalone compatibility requirements, ownership or assignment are flagged for review.

## Registered rule mapping

Paths are relative to `definition.rules`. Every row inherits Global by exact key and falls back to the runtime default. Team-scoped targeting inherits the shared effective policy when the scoped value is Default or blank. Turret team policies use the shared effective value when separate turret limits are disabled. All rows have individual help in `WorldGameRuleSections`. The bounds and choices below come from the registered schema.

| Property | Label | Category and section | Control | Unit and values | Scope | Conditional visibility | Runtime consumer |
|---|---|---|---|---|---|---|---|
| `duration` | Match time limit | Match / Match timing | Minutes and seconds | 0–1800 s | Shared | Always | TeamDeathmatch |
| `respawn` | Allow respawn | Match / Respawn and protection | Toggle | On or off | Shared | Always | TeamDeathmatch |
| `respawnDelay` | Respawn delay | Match / Respawn and protection | Number | 0–60 s | Shared | Respawn enabled | TeamDeathmatch |
| `spawnProtection` | Spawn protection | Match / Respawn and protection | Number | 0–30 s | Shared | Read-only when respawn is off; saved value still applies at first deployment | TeamDeathmatch |
| `overtime` | Sudden-death overtime | Match / Match timing | Toggle | On or off | Shared | Always | TeamDeathmatch |
| `overtimeLimit` | Overtime time limit | Match / Match timing | Number | 1–600 s | Shared | Overtime enabled | TeamDeathmatch |
| `manual` | Allow manual control | Controls / Tank operation | Toggle | On or off | Shared | Always | TeamDeathmatch |
| `bunny` | Allow Bunny programs | Controls / Tank operation | Toggle | On or off | Shared | Always | TeamDeathmatch |
| `weapons` | Allow firing | Combat / Weapons and damage | Toggle | On or off | Shared | Always | TeamDeathmatch |
| `weaponDamage` | Projectile damage | Combat / Weapons and damage | Toggle | On or off | Shared | Always | ArenaTestSessions |
| `contactDamage` | Environmental contact damage | Combat / Weapons and damage | Toggle | On or off | Shared | Always | ArenaTestSessions |
| `collisionDamage` | Vehicle-to-vehicle damage | Combat / Weapons and damage | Toggle | On or off | Shared | Always | ArenaTestSessions |
| `friendlyFire` | Friendly fire | Combat / Weapons and damage | Toggle | On or off | Shared | Team format | ArenaTestSessions |
| `equipment` | Allowed weapons | Equipment / Weapon restrictions | Catalog weapon family choices | Any, CannonOnly, GatlingOnly | Shared | Always | TeamDeathmatch, OwnedLoadout |
| `busDrivetrainMaximum` | Drivetrain cap | Equipment / Bus limits | Slider and number | 0–100 % | Shared | Always | ArenaBusLimits |
| `busTurretMaximum` | Turret cap | Equipment / Bus limits | Slider and number | 0–100 % | Shared | Always | ArenaBusLimits |
| `busWeaponMaximum` | Weapon cap | Equipment / Bus limits | Slider and number | 0–100 % | Shared | Always | ArenaBusLimits |
| `busScannersMaximum` | Combined scanner cap | Equipment / Bus limits | Slider and number | 0–100 % | Shared | Always | ArenaBusLimits |
| `busMeshMaximum` | Retaliator Mesh cap | Equipment / Bus limits | Slider and number | 0–100 % | Shared | Always | ArenaBusLimits |
| `turretLevelMinimum` | Stop turret depression at level | Controls / Turret limits | Toggle | On or off | Shared | Always | ArenaDamagePolicy, TurretAim |
| `turretOverrideMaximum` | Set a custom elevation limit | Controls / Turret limits | Toggle | On or off | Shared | Always | ArenaDamagePolicy, TurretAim |
| `turretMaximumElevation` | Maximum turret elevation | Controls / Turret limits | Slider and number | 0–90 ° | Shared | Custom elevation enabled | ArenaDamagePolicy, TurretAim |
| `turretTeamOverrideTeamA` | Use separate turret limits | Controls / Turret limits | Toggle | On or off | First team | Team format | ArenaDamagePolicy, TurretAim |
| `turretLevelMinimumTeamA` | Stop turret depression at level | Controls / Turret limits | Toggle | On or off | First team | Team format and separate team turret limits enabled | ArenaDamagePolicy, TurretAim |
| `turretOverrideMaximumTeamA` | Set a custom elevation limit | Controls / Turret limits | Toggle | On or off | First team | Team format and separate team turret limits enabled | ArenaDamagePolicy, TurretAim |
| `turretMaximumElevationTeamA` | Maximum turret elevation | Controls / Turret limits | Slider and number | 0–90 ° | First team | Team format and separate team turret limits enabled and custom elevation enabled | ArenaDamagePolicy, TurretAim |
| `turretTeamOverrideTeamB` | Use separate turret limits | Controls / Turret limits | Toggle | On or off | Second team | Team format | ArenaDamagePolicy, TurretAim |
| `turretLevelMinimumTeamB` | Stop turret depression at level | Controls / Turret limits | Toggle | On or off | Second team | Team format and separate team turret limits enabled | ArenaDamagePolicy, TurretAim |
| `turretOverrideMaximumTeamB` | Set a custom elevation limit | Controls / Turret limits | Toggle | On or off | Second team | Team format and separate team turret limits enabled | ArenaDamagePolicy, TurretAim |
| `turretMaximumElevationTeamB` | Maximum turret elevation | Controls / Turret limits | Slider and number | 0–90 ° | Second team | Team format and separate team turret limits enabled and custom elevation enabled | ArenaDamagePolicy, TurretAim |
| `projectileTanks` | Tanks hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | Shared | Firing and projectile damage enabled | ArenaTestSessions |
| `projectileAssets` | Assets hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Objective, NonObjective | Shared | Firing and projectile damage enabled | ArenaTestSessions |
| `projectileObjectiveGroup` | Projectile objective group | Combat / Projectile targeting | World target selector | Compatible binding ID or blank | Shared | Firing and projectile damage enabled | ArenaTestSessions |
| `projectileTanksTeamA` | Tanks hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | First team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `projectileAssetsTeamA` | Assets hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Objective, NonObjective | First team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `projectileObjectiveGroupTeamA` | Projectile objective group | Combat / Projectile targeting | World target selector | Compatible binding ID or blank | First team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `projectileTanksTeamB` | Tanks hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | Second team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `projectileAssetsTeamB` | Assets hit by projectiles | Combat / Projectile targeting | Dropdown | Default, None, Any, Objective, NonObjective | Second team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `projectileObjectiveGroupTeamB` | Projectile objective group | Combat / Projectile targeting | World target selector | Compatible binding ID or blank | Second team causing damage | Team format and firing and projectile damage enabled | ArenaTestSessions |
| `collisionTanks` | Tanks hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | Shared | Tank collision damage enabled | ArenaTestSessions |
| `collisionAssets` | Assets hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Objective, NonObjective | Shared | Always | ArenaTestSessions |
| `collisionObjectiveGroup` | Collision objective group | Combat / Collision targeting | World target selector | Compatible binding ID or blank | Shared | Always | ArenaTestSessions |
| `collisionTanksTeamA` | Tanks hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | First team causing damage | Team format and tank collision damage enabled | ArenaTestSessions |
| `collisionAssetsTeamA` | Assets hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Objective, NonObjective | First team causing damage | Team format | ArenaTestSessions |
| `collisionObjectiveGroupTeamA` | Collision objective group | Combat / Collision targeting | World target selector | Compatible binding ID or blank | First team causing damage | Team format | ArenaTestSessions |
| `collisionTanksTeamB` | Tanks hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Opponents, Friendly, Self | Second team causing damage | Team format and tank collision damage enabled | ArenaTestSessions |
| `collisionAssetsTeamB` | Assets hit in collisions | Combat / Collision targeting | Dropdown | Default, None, Any, Objective, NonObjective | Second team causing damage | Team format | ArenaTestSessions |
| `collisionObjectiveGroupTeamB` | Collision objective group | Combat / Collision targeting | World target selector | Compatible binding ID or blank | Second team causing damage | Team format | ArenaTestSessions |
| `environmentTanks` | Environmental damage to tanks | Combat / Environmental targeting | Dropdown | Default, Allow, Deny | Shared | Contact damage enabled | ArenaTestSessions |
| `environmentTanksTeamA` | Environmental damage to tanks | Combat / Environmental targeting | Dropdown | Default, Allow, Deny | First team taking damage | Team format and contact damage enabled | ArenaTestSessions |
| `environmentTanksTeamB` | Environmental damage to tanks | Combat / Environmental targeting | Dropdown | Default, Allow, Deny | Second team taking damage | Team format and contact damage enabled | ArenaTestSessions |
| `scoreLimit` | Score limit | Scoring / Victory conditions | Number | 0–1000 pts | Shared | Always | TeamDeathmatch |
| `enemyScore` | Points for destroying an opponent | Scoring / Scoring events | Number | 0–100 pts | Shared | Always | ArenaGoals |
| `friendlyPenalty` | Friendly destruction penalty | Scoring / Scoring events | Number | 0–100 pts | Shared | Team format | ArenaGoals |
| `environmentKills` | Score environmental destruction | Scoring / Environmental kill credit | Toggle | On or off | Shared | Always | ArenaDestruction, ArenaGoals |
| `environmentPoints` | Points for environmental destruction | Scoring / Environmental kill credit | Number | 0–100 pts | Shared | Environmental kill scoring enabled | ArenaGoals |
| `environmentLastAttacker` | Credit the last attacker | Scoring / Environmental kill credit | Toggle | On or off | Shared | Environmental kill scoring enabled | ArenaDestruction, ArenaGoals |
| `environmentCreditWindow` | Last-attacker credit window | Scoring / Environmental kill credit | Number | 0–60 s | Shared | Environmental kill scoring and last-attacker credit enabled | ArenaDestruction, ArenaGoals |
| `raceEnabled` | Enable racing | Objectives / Race course | Toggle | On or off | Shared | Always | ArenaRace |
| `raceRoute` | Ordered checkpoint course | Objectives / Race course | World target selector | Compatible binding ID or blank | Shared | Racing enabled | ArenaRace |
| `raceFinish` | Finish line | Objectives / Race course | World target selector | Compatible binding ID or blank | Shared | Racing enabled | ArenaRace |
| `raceFailureZone` | Failure zone | Objectives / Race course | World target selector | Compatible binding ID or blank | Shared | Racing enabled | ArenaRace |
| `raceLaps` | Laps to finish | Objectives / Race start & timing | Number | 1–30 laps | Shared | Racing enabled | ArenaRace |
| `raceAttempts` | Attempts per racer | Objectives / Race start & timing | Number | 1–10 attempts | Shared | Racing enabled | ArenaRace |
| `raceCountdown` | Start countdown | Objectives / Race start & timing | Number | 0–30 s | Shared | Racing enabled | ArenaRace |
| `raceStagger` | Spacing between starts | Objectives / Race start & timing | Number | 0–60 s | Shared | Racing enabled | ArenaRace |
| `raceDuration` | Race time limit | Objectives / Race start & timing | Number | 1–1800 s | Shared | Racing enabled | ArenaRace |
| `raceAttemptDuration` | Attempt time limit | Objectives / Race start & timing | Number | 1–1800 s | Shared | Racing enabled | ArenaRace |
| `raceOutcome` | Determine the winner | Objectives / Race results | Dropdown | First, Time, Best, Combined, FirstTeam, TeamTime | Shared | Racing enabled | ArenaRace |
| `raceFinishPolicy` | When to close the race | Objectives / Race results | Dropdown | Immediate, Grace, All, TimeLimit | Shared | Racing enabled | ArenaRace |
| `raceGrace` | Finishing grace period | Objectives / Race results | Number | 0–300 s | Shared | Racing and grace finish policy | ArenaRace |
| `raceTies` | Resolve ties | Objectives / Race results | Dropdown | Shared, StableOrder | Shared | Racing enabled | ArenaRace |
| `raceOnDestroyed` | When a tank is destroyed | Objectives / Race incidents | Dropdown | Continue, Penalty, Recover, RestartLap, RestartAttempt, Invalidate, Disqualify | Shared | Racing enabled | ArenaRace |
| `raceOnFailure` | On entering a failure zone | Objectives / Race incidents | Dropdown | Continue, Penalty, Recover, RestartLap, RestartAttempt, Invalidate, Disqualify | Shared | Racing with a failure zone bound | ArenaRace |
| `raceOnOutside` | On leaving the world | Objectives / Race incidents | Dropdown | Continue, Penalty, Recover, RestartLap, RestartAttempt, Invalidate, Disqualify | Shared | Racing enabled | ArenaRace |
| `raceOnOrder` | On skipping a checkpoint | Objectives / Race incidents | Dropdown | Continue, Penalty, Recover, RestartLap, RestartAttempt, Invalidate, Disqualify | Shared | Racing enabled | ArenaRace |
| `raceOnEarly` | On moving before the start | Objectives / Race incidents | Dropdown | Continue, Penalty, Invalidate, Disqualify | Shared | Racing enabled | ArenaRace |
| `racePenaltySeconds` | Time added per penalty | Objectives / Race incidents | Number | 0–300 s | Shared | Racing and an incident adds a penalty | ArenaRace |
| `raceCourseInfo` | Course information available to Bunny | Objectives / Race options | Dropdown | None, Next, Route, Static | Shared | Racing and Bunny enabled | ArenaRace |
| `raceResetWorld` | Restore world between attempts | Objectives / Race options | Toggle | On or off | Shared | Racing, solo format and multiple attempts | ArenaRace |
| `raceTankContact` | Allow physical contact between racers | Objectives / Race options | Toggle | On or off | Shared | Racing enabled | ArenaRace |


## Structured configuration

These fields belong to the world profile or selected game. They do not participate in the per-rule override map.

| Schema path | Label | Destination and control | Scope and behavior | Runtime consumer |
|---|---|---|---|---|
| `global.name`, `global.description` | World name, World description | World Settings, text | Shared identity and description, saved with Global | World Library, ArenaService |
| `defaults.world.thumbnail` | Roblox thumbnail asset ID | World Settings, digits or blank | Global thumbnail, optional game thumbnail takes precedence | ArenaService, Arena catalog |
| `defaults.world.privateCompetition`, `defaults.world.officialCatalog` | Allow private competition, Allow official catalog publication | World Settings, toggles | Global eligibility; omitted values preserve existing behavior | ArenaPrivateLobby, ArenaService |
| `definition.formats[]` | Supported competition formats | Match, preset multi-select and numeric roster capacities | Game-wide; one individual min/max range; presets and limits come from ArenaFormats | ArenaFormats, ArenaCompatibility |
| `teamNames.alpha`, `teamNames.bravo` | Team display names | Match, text up to 40 characters | One name per team; blank uses default name | Game Rules, ArenaMatch |
| `definition.description`, `definition.instructions`, `definition.thumbnail` | Game description, Player instructions, Roblox thumbnail asset ID | Match / Game details, text and asset ID | Game metadata; blank thumbnail inherits Global | ArenaService, Arena selection and match display |
| `definition.goals[].name`, `description`, `scope`, `endsMatch`, `finishOutcome` | Objective name, Description, Applies to, Can finish the match, On completion | Objectives, text, scope dropdown, toggle and outcome dropdown | Local objective; outcome applies when the objective can finish the match | ArenaGoals |
| `definition.goals[].dependsOn`, `objectives`, `definition.objectiveRequirements`, `bindings` | Prerequisite objectives, Target groups, World objects or marker routes | Objectives, prerequisite toggles and capability-filtered selectors | Local, stable references; ordered selectors preserve route order | ArenaGoals, ArenaObjectives, ArenaCompatibility |
| `definition.goalComposition`, `definition.goalOutcome` | Complete, Outcome | Scoring / Objective victory, dropdowns | Game-wide; all, any or ordered; scoped or shared result | ArenaGoals |
| `definition.competitiveRecords.metric`, `personalBest`, `leaderboard` | Record metric, Personal bests, Global leaderboard | Scoring, dropdown and toggles | Local and eligible only for official unmodified results with runtime performance data | ArenaRecords |

The current world-game runtime requires hostile teams. It has no separate extraction handler, generic equipment override schema, or per-team variants of bus, weapon-family, manual/Bunny enablement, or destruction-score fields. Team options in target and objective controls reflect the scopes the runtime actually supports. Legacy override permission records stay readable with legacy publications. They cannot add another layer of overrides to world-published games.

## Objective parameters

Paths are relative to `definition.goals[].parameters`. All fields apply to the owning objective and its selected participant/team scope. Schema defaults apply until edited. Condition-dependent settings retain their authored values. `ReachCheckpoints.repeatable` is a read-compatible alias for Sequence repetition and is represented by the canonical dropdown.

| Objective | Property | Label | Control and values | Runtime consumer |
|---|---|---|---|---|
| DestroyEnemyTanks | `target` | Tanks to destroy | Whole number · 1–10000 | ArenaGoals |
| DestroyTargets | `completionPoints` | Points when the objective completes | Whole number · 0–1000 | ArenaGoals |
| DestroyTargets | `condition` | Asset condition | Dropdown · All, Any, Count, Health, Preserve | ArenaGoals |
| DestroyTargets | `count` | Number of assets to destroy | Whole number · 1–512 | ArenaGoals |
| DestroyTargets | `healthPercent` | Maximum remaining health | Number · 0–100 | ArenaGoals |
| DestroyTargets | `points` | Points per qualifying asset | Whole number · 0–100 | ArenaGoals |
| DestroyTargets | `preserveSeconds` | Required asset survival time | Number · 1–1800 | ArenaGoals |
| FinishRace | `target` | Valid attempts required | Whole number · 1–10 | ArenaGoals, ArenaRace |
| ReachCheckpoints | `attribution` | Award points to | Dropdown · Individual, Team, IndividualAndTeam | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `completeGoal` | Complete goal on traversal | Toggle · On or off | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `completionPolicy` | On sequence completion | Dropdown · Preserve, NewAttempt | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `direction` | Traversal direction | Dropdown · Forward, Reverse, Both | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `finishCount` | Traversals required to complete the objective | Whole number · 1–10000 | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `intermediatePoints` | Points per intermediate checkpoint | Whole number · 0–10000 | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onDestroyed` | When destroyed | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onOutOfOrder` | When entering out of order | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onOutside` | When leaving the world | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onRespawn` | When respawned | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onReverse` | When backtracking | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `onZone` | When entering a reset zone | Dropdown · Preserve, Reset, ResetTo, Invalidate | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `points` | Points per completed sequence | Whole number · 0–10000 | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `progressScope` | Team progress tracking | Dropdown · Individual, Shared | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `repeatable` | Legacy repeat flag | Sequence repetition alias · On or off | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `repetition` | Sequence repetition | Dropdown · Single, Circular, Alternating, Restartable | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachCheckpoints | `resetCheckpoint` | Checkpoint number to retain on reset | Whole number · 1–512 | ArenaCheckpointGoal, ArenaCheckpoints |
| ReachScore | `target` | Target score | Whole number · 1–10000 | ArenaGoals |
| ZoneEntryScoring | `checkpointRequired` | Require an active checkpoint attempt | Toggle · On or off | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `completeGoal` | Complete the objective after enough entries | Toggle · On or off | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `enteringTeam` | Eligible entering team | Dropdown · AnyTeam, TeamA, TeamB | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `finishCount` | Credited entries required to complete the goal | Whole number · 1–10000 | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `outsideTime` | Minimum time outside before rearming | Number · 0–300 | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `points` | Points per entry | Whole number · -10000–10000 | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `recipient` | Award points to | Dropdown · Individual, EnteringTeam, OpposingTeam, TeamA, TeamB | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `repeatPolicy` | Repeat policy | Dropdown · OnceMatch, OnceDeployment, Rearm | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `resetCheckpoint` | Reset checkpoint attempts on credited entry | Toggle · On or off | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneEntryScoring | `suppressEnvironmentalCredit` | Suppress later environmental kill points for this deployment | Toggle · On or off | ArenaZoneEntryGoal, ArenaScoringZones |
| ZoneOccupancy | `allowBots` | Count Bunny and stationary tanks | Toggle · On or off | ArenaOccupancyGoal |
| ZoneOccupancy | `allowDestroyed` | Count destroyed tanks | Toggle · On or off | ArenaOccupancyGoal |
| ZoneOccupancy | `allowDisconnected` | Count disconnected tanks still in the world | Toggle · On or off | ArenaOccupancyGoal |
| ZoneOccupancy | `allowInactive` | Count inactive tanks | Toggle · On or off | ArenaOccupancyGoal |
| ZoneOccupancy | `condition` | Occupancy requirement | Dropdown · Any, Minimum, EveryEligible, AllZones, DistinctZones | ArenaOccupancyGoal |
| ZoneOccupancy | `cooldown` | Time before a repeat | Number · 0–300 | ArenaOccupancyGoal |
| ZoneOccupancy | `decayRate` | Progress decay rate | Number · 0.01–60 | ArenaOccupancyGoal |
| ZoneOccupancy | `duration` | Continuous occupancy | Number · 0–600 | ArenaOccupancyGoal |
| ZoneOccupancy | `eligibleTeam` | Eligible team | Dropdown · AnyTeam, TeamA, TeamB | ArenaOccupancyGoal |
| ZoneOccupancy | `interruption` | When occupancy breaks | Dropdown · Reset, Pause, Decay | ArenaOccupancyGoal |
| ZoneOccupancy | `minimum` | Minimum distinct participants | Whole number · 1–64 | ArenaOccupancyGoal |
| ZoneOccupancy | `points` | Points per completion | Whole number · -10000–10000 | ArenaOccupancyGoal |
| ZoneOccupancy | `repeatPolicy` | Completion frequency | Dropdown · Once, Recurring while occupied | ArenaOccupancyGoal |
