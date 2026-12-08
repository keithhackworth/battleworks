-- Presentation metadata for the registered world-game rules. The Arena schema
-- still owns data types, bounds, options, and runtime validation.
local Sections={}
Sections.tabs={"Match","Combat","Equipment","Controls","Objectives","Scoring"}
Sections.list={
 {tab="Match",name="Match timing",lane="match",column=1,open=true,ids={"duration","overtime","overtimeLimit"},pairs={{"overtime","overtimeLimit"}}},
 {tab="Match",name="Respawn and protection",lane="match",column=2,open=true,ids={"respawn","respawnDelay","spawnProtection"},pairs={{"respawnDelay","spawnProtection"}}},
 {tab="Combat",name="Weapons and damage",lane="damage",column=1,open=true,ids={"weapons","weaponDamage","collisionDamage","contactDamage","friendlyFire"},
  pairs={{"weapons","weaponDamage"},{"collisionDamage","contactDamage"}}},
 {tab="Combat",name="Projectile targeting",open=true,scoped=true,matrix=true,ids={"projectileTanks","projectileAssets","projectileObjectiveGroup"}},
 {tab="Combat",name="Collision targeting",scoped=true,matrix=true,ids={"collisionTanks","collisionAssets","collisionObjectiveGroup"}},
 {tab="Combat",name="Environmental targeting",scoped=true,matrix=true,ids={"environmentTanks"}},
 {tab="Equipment",name="Weapon restrictions",open=true,ids={"equipment"}},
 {tab="Equipment",name="Bus limits",open=true,ids={"busDrivetrainMaximum","busMeshMaximum","busScannersMaximum","busTurretMaximum","busWeaponMaximum"}},
 {tab="Controls",name="Tank operation",open=true,ids={"manual","bunny"},pairs={{"manual","bunny"}}},
 {tab="Controls",name="Turret limits",open=true,scoped=true,matrix=true,ids={"turretLevelMinimum","turretOverrideMaximum","turretMaximumElevation"}},
 {tab="Scoring",name="Scoring events",open=true,ids={"enemyScore","friendlyPenalty"}},
 {tab="Scoring",name="Environmental kill credit",lane="victory",column=1,open=true,ids={"environmentKills","environmentPoints","environmentLastAttacker","environmentCreditWindow"},
  pairs={{"environmentLastAttacker","environmentCreditWindow"}}},
 {tab="Scoring",name="Victory conditions",lane="victory",column=2,open=true,ids={"scoreLimit"}},
 {tab="Objectives",name="Race course",open=true,ids={"raceEnabled","raceRoute","raceFinish","raceFailureZone"},summary={"raceEnabled","raceRoute","raceFinish"}},
 {tab="Objectives",name="Race start & timing",pairs={{"raceLaps","raceAttempts"},{"raceCountdown","raceStagger"},{"raceDuration","raceAttemptDuration"}},ids={"raceLaps","raceAttempts","raceCountdown","raceStagger","raceDuration","raceAttemptDuration"},summary={"raceLaps","raceAttempts","raceDuration"}},
 {tab="Objectives",name="Race results",ids={"raceOutcome","raceFinishPolicy","raceGrace","raceTies"},summary={"raceOutcome","raceFinishPolicy"}},
 {tab="Objectives",name="Race incidents",ids={"raceOnDestroyed","raceOnFailure","raceOnOutside","raceOnOrder","raceOnEarly","racePenaltySeconds"},summary={"raceOnDestroyed","raceOnFailure"}},
 {tab="Objectives",name="Race options",ids={"raceCourseInfo","raceResetWorld","raceTankContact"},summary={"raceCourseInfo","raceResetWorld","raceTankContact"}},
}
Sections.tabIcons={Match="start",Combat="select",Equipment="assets",Controls="play",Objectives="world",Scoring="item"}
Sections.matrixLabels={
 projectileTanks="Tanks",collisionTanks="Tanks",environmentTanks="Tanks",
 projectileAssets="World objects",collisionAssets="World objects",
 projectileObjectiveGroup="Objective group",collisionObjectiveGroup="Objective group",
}
Sections.scopes={"","TeamA","TeamB"}
Sections.labels={
 duration="Match time limit",scoreLimit="Score limit",respawn="Allow respawn",respawnDelay="Respawn delay",spawnProtection="Spawn protection",
 overtime="Sudden-death overtime",overtimeLimit="Overtime time limit",manual="Allow manual control",bunny="Allow Bunny programs",
 weapons="Allow firing",weaponDamage="Projectile damage",contactDamage="Environmental contact damage",collisionDamage="Vehicle-to-vehicle damage",
 raceEnabled="Enable racing",raceLaps="Laps to finish",raceAttempts="Attempts per racer",raceCourseInfo="Course information available to Bunny",
 raceFinishPolicy="When to close the race",raceResetWorld="Restore world between attempts",raceTankContact="Allow physical contact between racers",
 equipment="Allowed weapons",turretLevelMinimum="Stop turret depression at level",turretOverrideMaximum="Set a custom elevation limit",
 turretMaximumElevation="Maximum turret elevation",turretTeamOverride="Use separate turret limits",
 projectileTanks="Tanks hit by projectiles",projectileAssets="Assets hit by projectiles",projectileObjectiveGroup="Projectile objective group",
 collisionTanks="Tanks hit in collisions",collisionAssets="Assets hit in collisions",collisionObjectiveGroup="Collision objective group",
 environmentTanks="Environmental damage to tanks",enemyScore="Points for destroying an opponent",friendlyPenalty="Friendly destruction penalty",
 environmentKills="Score environmental destruction",environmentPoints="Points for environmental destruction",
 environmentLastAttacker="Credit the last attacker",environmentCreditWindow="Last-attacker credit window",
 raceRoute="Ordered checkpoint course",raceFinish="Finish line",raceFailureZone="Failure zone",raceOutcome="Determine the winner",
 raceTies="Resolve ties",raceGrace="Finishing grace period",raceCountdown="Start countdown",raceStagger="Spacing between starts",
 raceDuration="Race time limit",raceAttemptDuration="Attempt time limit",racePenaltySeconds="Time added per penalty",
 raceOnDestroyed="When a tank is destroyed",raceOnFailure="On entering a failure zone",raceOnOutside="On leaving the world",
 raceOnOrder="On skipping a checkpoint",raceOnEarly="On moving before the start",
 busDrivetrainMaximum="Drivetrain cap",busTurretMaximum="Turret cap",busWeaponMaximum="Weapon cap",
 busScannersMaximum="Combined scanner cap",busMeshMaximum="Retaliator Mesh cap",
}
Sections.units={
 duration="s",respawnDelay="s",spawnProtection="s",overtimeLimit="s",scoreLimit="pts",enemyScore="pts",friendlyPenalty="pts",
 environmentPoints="pts",environmentCreditWindow="s",turretMaximumElevation="°",raceCountdown="s",raceStagger="s",raceDuration="s",
 raceAttemptDuration="s",raceGrace="s",racePenaltySeconds="s",raceLaps="laps",raceAttempts="attempts",
}
-- Search uses these runtime definitions as well as the displayed label.
Sections.help={
 duration="Ends regulation when this many seconds have elapsed. Zero disables the regulation timer. Race timing uses the separate race clock.",
 overtime="Starts sudden death if the leading score is tied when regulation time or the score limit is reached.",
 overtimeLimit="Limits sudden death to this many seconds after a tied regulation period.",
 respawn="Allows destroyed tanks to redeploy during an ordinary match. Race destruction follows the race incident policy.",
 respawnDelay="Waits this many seconds after destruction before attempting a redeployment.",
 spawnProtection="Protects tanks at the first deployment and after ordinary respawns for this many seconds. When respawning is off, editing is disabled and the saved value still protects the first deployment.",
 manual="Allows a participant to operate their tank directly.",
 bunny="Allows participants to run Bunny programs to operate their tanks autonomously.",
 weapons="Allows tanks to fire weapons. Projectile targeting is dormant when firing is disabled.",
 weaponDamage="Allows projectiles to apply damage. Firing can remain enabled for practice without damage.",
 collisionDamage="Enables tank-to-tank collision damage under the default targeting policy.",
 contactDamage="Enables the default environmental and authored contact-damage policy.",
 friendlyFire="Allows teammates to damage each other under the default projectile policy.",
 equipment="Restricts eligible weapon families when checking the tank for deployment.",
 busDrivetrainMaximum="Caps the percentage of bus power that may be allocated to the drivetrain.",
 busMeshMaximum="Caps the percentage of bus power that may be allocated to the Retaliator Mesh.",
 busScannersMaximum="Caps the combined percentage allocated to all scanners on a tank.",
 busTurretMaximum="Caps the percentage of bus power that may be allocated to turret operation.",
 busWeaponMaximum="Caps the percentage of bus power that may be allocated to weapons.",
 turretTeamOverride="Uses this team's turret limits in place of the shared turret policy.",
 turretLevelMinimum="Stops the barrel from depressing below level when enabled.",
 turretOverrideMaximum="Applies the game-selected pitch ceiling in place of the mount's normal maximum elevation.",
 turretMaximumElevation="Sets how far the turret may aim above level. This applies when the custom elevation ceiling is enabled.",
 projectileTanks="Selects which tanks can take damage from a projectile fired by the selected source team.",
 projectileAssets="Selects which destructible assets can take projectile damage from the selected source team.",
 projectileObjectiveGroup="Selects the bound assets counted as objectives by projectile targeting.",
 collisionTanks="Selects which tanks can take collision damage caused by the selected source team.",
 collisionAssets="Selects which destructible assets can take collision damage caused by the selected source team.",
 collisionObjectiveGroup="Selects the bound assets counted as objectives by collision targeting.",
 environmentTanks="Determines whether tanks on the selected receiving team can take environmental damage.",
 scoreLimit="Ends the match when a participant or team reaches this score. Zero removes the threshold.",
 enemyScore="Adds this many points for destroying an opposing tank.",
 friendlyPenalty="Subtracts this many points for destroying a friendly tank.",
 environmentKills="Enables destruction scoring for environmental causes such as authored hazards.",
 environmentPoints="Awards this many points for a qualifying environmental destruction.",
 environmentLastAttacker="Allows environmental destruction to credit a recent eligible attacker.",
 environmentCreditWindow="Sets how long a previous attack can qualify for credit after environmental destruction.",
 raceEnabled="Activates race starts, course progression and race results for this game.",
 raceRoute="Binds the ordered checkpoint course a racer must pass through.",
 raceFinish="Binds the world marker that records a finish after required checkpoints.",
 raceFailureZone="Binds an optional zone where entering applies the configured race failure policy.",
 raceLaps="Sets how many complete circuits of the course a racer must finish.",
 raceAttempts="Sets how many attempts a racer may make during the race.",
 raceCountdown="Waits this many seconds at the start before releasing the first racer.",
 raceStagger="Delays successive racer starts by this many seconds. First-to-finish rules require simultaneous starts.",
 raceDuration="Caps total race time across all racers and attempts.",
 raceAttemptDuration="Caps the running time of each attempt in a multiple-attempt race.",
 raceOutcome="Chooses how the race ranks racers or teams, such as first finish or best elapsed time.",
 raceFinishPolicy="Determines when the race stops accepting finishes after the first qualifying result.",
 raceGrace="Gives other racers this many seconds to finish when the grace-period policy is selected.",
 raceTies="Keeps equal results tied or resolves them using stable participant order.",
 raceOnDestroyed="Chooses whether destruction triggers recovery, a restart, a penalty or another race incident outcome.",
 raceOnFailure="Applies the selected incident outcome when a racer enters the bound failure zone.",
 raceOnOutside="Applies the selected incident outcome when a racer leaves the playable world.",
 raceOnOrder="Applies the selected incident outcome when a racer misses the required checkpoint order.",
 raceOnEarly="Applies the selected incident outcome when a racer gives input before their release time.",
 racePenaltySeconds="Adds this many seconds to elapsed results for incidents set to add a penalty.",
 raceCourseInfo="Controls how much course information a running Bunny program may read.",
 raceResetWorld="Restores world state between attempts in a solo race.",
 raceTankContact="Controls whether racing tanks physically collide with one another.",
}
Sections.goalHelp={
 DestroyEnemyTanks={target="Completes after this many eligible opposing tanks have been destroyed."},
 FinishRace={target="Completes after the required number of valid race attempts has been recorded."},
 ReachScore={target="Completes when the objective's participant or team reaches this score."},
 DestroyTargets={
  points="Awards this many points each time a bound asset is destroyed.",
  condition="Chooses whether all, any, or a count of the bound assets must be destroyed, or whether damage or survival completes the objective.",
  count="Sets the required number of bound assets destroyed for the count condition.",
  healthPercent="For the health condition, completes when a qualifying asset reaches this percentage of starting health or less.",
  preserveSeconds="For the survival condition, requires the assets to remain standing for this many seconds.",
  completionPoints="Awards an additional score when the asset objective completes.",
 },
 ReachCheckpoints={
  direction="Requires travel through the bound checkpoint order, in reverse, or in either direction.",
  points="Awards this many points for completing the full checkpoint sequence.",
  attribution="Credits the racer, their team, or both for checkpoint points.",
  repeatable="Legacy repetition flag. Without an explicit sequence policy, it allows another traversal, alternating direction when both directions are permitted.",
  repetition="Controls whether a completed route can be run again and how the next traversal starts.",
  intermediatePoints="Awards points at each intermediate checkpoint before the full route is complete.",
  finishCount="Sets how many complete traversals are required before this objective completes.",
  progressScope="Tracks checkpoint progress per racer or shares it across eligible members of a team.",
  resetCheckpoint="Keeps progress through the selected checkpoint when an incident is set to reset to that checkpoint.",
  completionPolicy="Keeps completed sequence progress or starts a new attempt on completion.",
  completeGoal="Marks the objective complete after the required traversals. Turn this off to keep scoring each eligible traversal.",
  onDestroyed="Applies the selected checkpoint progress policy when an eligible tank is destroyed.",
  onRespawn="Applies the selected checkpoint progress policy when an eligible tank respawns.",
  onZone="Applies the selected checkpoint progress policy when an eligible tank enters a reset zone.",
  onOutside="Applies the selected checkpoint progress policy when an eligible tank exits the world bounds.",
  onOutOfOrder="Applies the selected checkpoint progress policy when a racer enters a checkpoint out of order.",
  onReverse="Applies the selected checkpoint progress policy when a racer backtracks to a previous checkpoint.",
 },
 ZoneEntryScoring={
  enteringTeam="Only credits entries by the selected team, or allows any team or individual to enter for credit.",
  points="Adds points per credited zone entry. A negative value deducts points.",
  recipient="Sends points to the entering participant or the selected team. Opposing Team awards the points to the other team.",
  repeatPolicy="Allows one credited entry per match, one per deployment, or additional entries after leaving and rearming.",
  checkpointRequired="Requires the entering participant to have an active checkpoint attempt before crediting entry.",
  resetCheckpoint="Resets the entering participant's checkpoint attempt after crediting the entry.",
  suppressEnvironmentalCredit="Prevents additional environmental destruction points for the credited tank until its next deployment.",
  completeGoal="Completes the goal after enough credited entries. Leave off for ongoing zone scoring.",
  finishCount="Sets how many credited entries are required to complete the goal.",
  outsideTime="When rearming is enabled, waits this long after leaving the zone before another entry can count.",
 },
 ZoneOccupancy={
  condition="Chooses whether occupancy requires a minimum number of tanks, all eligible tanks, all zones, or distinct tanks across zones.",
  eligibleTeam="Restricts which team can contribute tanks to the occupancy condition.",
  minimum="Sets how many different eligible participants must occupy the target areas for the minimum-count condition.",
  duration="Sets how long eligible tanks must maintain the occupancy condition to complete the objective.",
  interruption="Resets, pauses, or decays accumulated progress if the occupancy condition stops being met.",
  decayRate="When decay is enabled, subtracts this many seconds of occupancy progress per second of interruption.",
  points="Adds or deducts this many points when the occupancy condition completes.",
  repeatPolicy="Completes the occupancy objective once or allows it to score and complete again.",
  cooldown="When repeats are allowed, waits this long before the objective can complete again.",
  allowBots="Counts eligible Bunny and stationary test or match participants in occupancy.",
  allowDestroyed="Allows a destroyed tank still in a target area to count toward occupancy.",
  allowInactive="Allows inactive tanks still in a target area to count toward occupancy.",
  allowDisconnected="Allows a disconnected participant's tank to count while it remains in the world.",
 },
}
function Sections.objectiveApplicable(kind,key,values)
 if kind=="ReachCheckpoints" and key=="repeatable" then return false end
 if kind=="DestroyTargets" then
  if key=="count" then return values.condition=="Count" end
  if key=="healthPercent" then return values.condition=="Health" end
  if key=="preserveSeconds" then return values.condition=="Preserve" end
 elseif kind=="ZoneEntryScoring" then
  if key=="finishCount" then return values.completeGoal end
  if key=="outsideTime" then return values.repeatPolicy=="Rearm" end
 elseif kind=="ZoneOccupancy" then
  if key=="decayRate" then return values.interruption=="Decay" end
  if key=="cooldown" then return values.repeatPolicy=="Rearm" end
 end
 return true
end
Sections.objectiveGroups={"Progress and scoring","Timing and repetition","Incidents"}
function Sections.objectiveGroup(key)
 if key:match("^on[A-Z]") or key=="resetCheckpoint" then return "Incidents" end
 if key=="duration" or key=="cooldown" or key=="outsideTime" or key=="preserveSeconds" or key=="decayRate"
  or key=="repetition" or key=="repeatPolicy" or key=="interruption" then return "Timing and repetition" end
 return "Progress and scoring"
end

Sections.objectiveLabels={
 duration="Continuous occupancy",cooldown="Time before a repeat",outsideTime="Minimum time outside before rearming",
 preserveSeconds="Required asset survival time",decayRate="Progress decay rate",healthPercent="Maximum remaining health",
}
local objectiveUnits={duration="s",cooldown="s",outsideTime="s",preserveSeconds="s",decayRate="s/s",
 healthPercent="%",points="pts",completionPoints="pts",intermediatePoints="pts"}
function Sections.objectiveUnit(kind,key)
 if key=="target" then
  return ({DestroyEnemyTanks="tanks",FinishRace="attempts",ReachScore="pts"})[kind]
 end
 return objectiveUnits[key]
end

function Sections.objectiveHelp(kind,key,spec)
 local text=assert(Sections.goalHelp[kind] and Sections.goalHelp[kind][key],"Missing objective help for "..kind.."."..key)
 if spec.min~=nil then text..=string.format(" Range %g to %g.",spec.min,spec.max) end
 return text.." This setting belongs to the objective in this game."
end
Sections.keywords={respawn="redeploy revive",spawnProtection="invulnerability immunity",bunny="autonomous bot script AI",
 environmentTanks="hazard impact contact damage",equipment="loadout cannon gatling armament",
 turretMaximumElevation="pitch angle aiming degrees",duration="timer clock seconds",raceRoute="waypoints ordered route"}
function Sections.unit(key)
 return if key:match("^bus") then "%" else Sections.units[key]
end
function Sections.control(key,spec)
 if spec.kind=="boolean" then return "Toggle" end
 if spec.kind=="enum" then return if key=="equipment" then "Catalog weapon family choices" else "Dropdown" end
 if spec.kind=="id" then return "World target selector" end
 if spec.kind=="integer" or spec.kind=="decimal" then
  return if key:match("^bus") or key=="turretMaximumElevation" then "Slider and number" else "Number"
 end
 error("Missing Game Rules control for "..key)
end
local dependencyHelp={
 respawnDelay="Requires respawning to be enabled.",
 overtimeLimit="Requires sudden-death overtime.",
 environmentPoints="Applies when environmental destruction scoring is enabled.",
 environmentLastAttacker="Applies when environmental destruction scoring is enabled.",
 environmentCreditWindow="Requires environmental destruction scoring and last-attacker credit.",
 turretMaximumElevation="Requires a custom elevation limit in the same scope.",
}

function Sections.helpText(key,spec,scope,global)
 local text=assert(Sections.help[key],"Missing Game Rules help for "..key)
 if spec.min~=nil then
  local unit=Sections.unit(key) or ""
  text..=string.format(" Range %g to %g%s.",spec.min,spec.max,if unit=="" then "" else " "..unit)
 end
 if key:match("^bus") then text..=" A cap of 0% blocks allocation. A cap of 100% adds no Arena limit." end
 if dependencyHelp[key] then text..=" "..dependencyHelp[key] end
 if scope~="" then
  if key:match("^projectile") or key:match("^collision") then text..=" This scope uses the team of the tank causing the damage."
  elseif key=="environmentTanks" then text..=" This scope uses the team of the affected tank."
  else text..=" This control is scoped to the named team." end
 end
 return text..(if global then " Games inherit this value unless they override it. Reset restores the runtime default." else " Editing creates a game override. Reset returns to the inherited value.")
end
Sections.options={
 Any="Any compatible weapon",CannonOnly="Cannons only",GatlingOnly="Gatling only",
 Default="Use default policy",None="Damage no targets",Opponents="Opposing tanks",Friendly="Friendly tanks",Self="Own tank",
 Objective="Bound objective assets",NonObjective="Other destructible assets",Allow="Allow",Deny="Block",
 First="First to finish",Time="Fastest time",Best="Best attempt",Combined="Combined attempt times",FirstTeam="First team to finish",TeamTime="Fastest team",
 Immediate="Finish immediately",Grace="Allow a finishing grace period",All="Wait for all racers",TimeLimit="Wait for the time limit",
 Shared="Share finishing position",StableOrder="Use stable slot order",Next="Next checkpoint only",Route="Ordered route",Static="Authorized static course",
 Continue="Continue",Penalty="Add a time penalty",Recover="Recover at checkpoint",RestartLap="Restart lap",RestartAttempt="Restart attempt",
 Invalidate="Invalidate attempt",Disqualify="Disqualify racer",
}
function Sections.keys(section,scope)
 local keys={}
 if scope~="" and section.name=="Turret limits" then table.insert(keys,"turretTeamOverride") end
 for _,key in section.ids do table.insert(keys,key) end
 return keys
end
function Sections.values(schema,game,defaults)
 local values={}
 local localRules=game.definition and game.definition.rules or {}
 local globals=defaults and defaults.rules or {}
 for id,spec in schema do
  local value=localRules[id]
  if value==nil then value=globals[id] end
  if value==nil then value=spec.default end
  values[id]=value
 end
 return values,localRules,globals
end
local parents={respawnDelay="respawn",spawnProtection="respawn",overtimeLimit="overtime",environmentPoints="environmentKills",
 environmentLastAttacker="environmentKills",environmentCreditWindow="environmentKills"}
local incidents={"raceOnDestroyed","raceOnFailure","raceOnOutside","raceOnOrder","raceOnEarly"}
function Sections.applicable(key,scope,rules,individual,solo)
 if scope~="" and individual then return false end
 if key~="raceEnabled" and key:match("^race") and not rules.raceEnabled then return false end
 if parents[key] and not rules[parents[key]] then return false end
 if key=="environmentCreditWindow" then return rules.environmentLastAttacker end
 if key=="raceGrace" then return rules.raceFinishPolicy=="Grace" end
 if key=="raceResetWorld" then return solo and rules.raceAttempts>1 end
 if key=="raceCourseInfo" then return rules.bunny end
 if key=="racePenaltySeconds" then
  for _,id in incidents do if rules[id]=="Penalty" then return true end end
  return false
 end
 if key=="raceOnFailure" then return rules.raceFailureZone~="" end
 if key:match("^projectile") then return rules.weapons and rules.weaponDamage end
 if key=="collisionTanks" then return rules.collisionDamage end
 if key=="environmentTanks" then return rules.contactDamage end
 if key=="friendlyFire" or key=="friendlyPenalty" then return not individual end
 if key:match("^turret") and key~="turretTeamOverride" then
  if scope~="" and not rules["turretTeamOverride"..scope] then return false end
  if key=="turretMaximumElevation" then return rules["turretOverrideMaximum"..scope] end
 end
 return true
end
function Sections.effective(key,scope,rules)
 local value=rules[key..scope]
 if scope=="" or key=="turretTeamOverride" then return value end
 if key:match("^turret") then return if rules["turretTeamOverride"..scope] then value else rules[key] end
 if value=="" or value=="Default" then return rules[key] end
 return value
end
function Sections.issue(key,rules,individual,solo)
 if not rules.raceEnabled then return nil end
 if key=="raceOutcome" then
  if (rules.raceOutcome=="First" or rules.raceOutcome=="FirstTeam") and (rules.raceAttempts~=1 or rules.raceStagger~=0) then
   return "First finish requires simultaneous starts and one attempt."
  end
  if individual and (rules.raceOutcome=="FirstTeam" or rules.raceOutcome=="TeamTime") then return "Choose a team format for this result policy." end
 elseif key=="raceAttemptDuration" and rules.raceAttempts>1 and rules.raceAttemptDuration>rules.raceDuration then
  return "The race time limit must cover at least one attempt."
 elseif key=="raceResetWorld" and rules.raceResetWorld and (not solo or rules.raceAttempts<=1) then
  return "World restoration requires a solo format with multiple attempts."
 end
end
return Sections
