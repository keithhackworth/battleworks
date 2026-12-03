local BusLimits=require(game.ReplicatedStorage.Shared.ArenaBusLimits)
local DamagePolicy=require(game.ReplicatedStorage.Shared.ArenaDamagePolicy)
local Examples=require(script.Parent.ArenaExamples)
local Registry=require(script.Parent.ArenaRegistry)
local Deathmatch=require(script.Parent.TeamDeathmatch)
local Definitions={}

local function rule(label,kind,default,min,max)
 return {label=label,kind=kind,default=default,min=min,max=max,worldOverride=true,privateOverride=true}
end

local function ruleSchema(rules)
 for _,category in BusLimits.categories do
  rules[category.rule]=rule(category.label.." bus maximum (%)","decimal",100,0,100)
 end
 for _,suffix in {"","TeamA","TeamB"} do
  local label=if suffix=="" then "" elseif suffix=="TeamA" then " (Team A)" else " (Team B)"
  for _,entry in {{"projectileTanks","Projectile targets",DamagePolicy.tanks},{"projectileAssets","Projectile asset targets",DamagePolicy.assets},{"collisionTanks","Collision tank targets",DamagePolicy.tanks},{"collisionAssets","Collision asset targets",DamagePolicy.assets}} do
   local spec=rule(entry[2]..label,"enum","Default")
   spec.values=entry[3];rules[entry[1]..suffix]=spec
  end
  for _,source in {"projectile","collision"} do
   local id=source.."ObjectiveGroup"..suffix
   rules[id]={kind="id",default="",label=(if source=="projectile" then "Projectile" else "Collision").." objective requirement ID"..label}
  end
  local environment=rule("Environmental tank damage"..label,"enum","Default")
  environment.values={"Default","Allow","Deny"}
  rules["environmentTanks"..suffix]=environment
  if suffix~="" then
   rules["turretTeamOverride"..suffix]=rule("Use separate turret rules"..label,"boolean",false)
   rules["turretLevelMinimum"..suffix]=rule("Limit turret depression to 0°"..label,"boolean",false)
   rules["turretOverrideMaximum"..suffix]=rule("Override maximum turret elevation"..label,"boolean",false)
   rules["turretMaximumElevation"..suffix]=rule("Maximum turret elevation (degrees)"..label,"decimal",30,0,90)
  end
 end
 rules.raceEnabled=rule("Enable racing","boolean",false)
 for _,spec in {
  {"raceCountdown","Start countdown (seconds)",3,0,30},{"raceStagger","Start spacing (seconds)",0,0,60},
  {"raceLaps","Laps",1,1,30},{"raceAttempts","Attempts",1,1,10},{"raceDuration","Race time limit (seconds)",180,1,1800},
  {"raceAttemptDuration","Attempt time limit (seconds)",120,1,1800},{"raceGrace","Finishing window (seconds)",15,0,300},
  {"racePenaltySeconds","Time penalty (seconds)",5,0,300},
 } do
  rules[spec[1]]=rule(spec[2],if spec[1]=="raceLaps" or spec[1]=="raceAttempts" then "integer" else "decimal",spec[3],spec[4],spec[5])
 end
 for _,spec in {
  {"raceOutcome","Race scoring","First",{"First","Time","Best","Combined","FirstTeam","TeamTime"}},
  {"raceFinishPolicy","Finish policy","Grace",{"Immediate","Grace","All","TimeLimit"}},
  {"raceTies","Tie policy","Shared",{"Shared","StableOrder"}},
  {"raceCourseInfo","Bunny course information","Route",{"None","Next","Route","Static"}},
 } do
  local entry=rule(spec[2],"enum",spec[3]);entry.values=spec[4];rules[spec[1]]=entry
 end
 for _,spec in {{"raceOnDestroyed","On destruction","Recover"},{"raceOnFailure","In failure zone","RestartAttempt"},
  {"raceOnOutside","Beyond world limits","Invalidate"},{"raceOnOrder","On skipped checkpoint","Continue"},
  {"raceOnEarly","On early controls","Continue"}} do
  local entry=rule(spec[2],"enum",spec[3])
  entry.values=if spec[1]=="raceOnEarly" then {"Continue","Penalty","Invalidate","Disqualify"}
   else {"Continue","Penalty","Recover","RestartLap","RestartAttempt","Invalidate","Disqualify"}
  rules[spec[1]]=entry
 end
 for _,spec in {{"raceRoute","Checkpoint requirement ID"},{"raceFinish","Finish requirement ID"},{"raceFailureZone","Failure zone requirement ID (optional)"}} do
  rules[spec[1]]={label=spec[2],kind="id",default=""}
 end
 rules.raceResetWorld=rule("Restore world during solo attempt changes","boolean",false)
 rules.raceTankContact=rule("Tank-to-tank physical contact","boolean",true)
 for id,spec in rules do
  if id:sub(1,4)=="race" then spec.worldOverride,spec.privateOverride=nil,nil end
 end
 return rules
end

function Definitions.new()
 local registry=Registry.new()
 registry:register("team_deathmatch",1,{
  goalHandlers={"DestructionPoints","DestroyEnemyTanks","ReachCheckpoints","ReachScore","DestroyTargets","ZoneEntryScoring","ZoneOccupancy","FinishRace"},defaultDestructionScoring=true,hostileTeamsOnly=true,
  formatLimits={perTeam=6,total=12,individual=12},
  formats={one_vs_one={teams={alpha=1,bravo=1}},two_vs_two={teams={alpha=2,bravo=2}},three_vs_three={teams={alpha=3,bravo=3}}},
  requirements={markers={{kind="TeamSpawn",perTeam="teamCapacity",includeGroups=true}}},
  validateTeamSpawns=true,
  editorDefault={name="Team Deathmatch",description="Destroy opposing tanks",instructions="Score by destroying opposing tanks."},
  rules=ruleSchema({
   turretLevelMinimum=rule("Limit turret depression to 0°","boolean",false),
   turretOverrideMaximum=rule("Override maximum turret elevation","boolean",false),
   turretMaximumElevation=rule("Maximum turret elevation","decimal",30,0,90),
   weapons=rule("Weapons enabled","boolean",true),
   weaponDamage=rule("Weapon damage","boolean",true),
   contactDamage=rule("Environmental contact damage","boolean",true),
   collisionDamage=rule("Vehicle collision damage","boolean",false),
   respawn=rule("Respawning enabled","boolean",true),
   duration=rule("Match duration (seconds, 0 for no timer)","integer",300,0,1800),
   overtime=rule("Sudden-death overtime","boolean",true),
   overtimeLimit=rule("Overtime limit (seconds)","integer",60,1,600),
   environmentKills=rule("Environmental kill scoring","boolean",false),
   environmentPoints=rule("Environmental destruction points","integer",1,0,100),
   environmentLastAttacker=rule("Credit last attacker","boolean",false),
   environmentCreditWindow=rule("Last-attacker window","decimal",8,0,60),
   enemyScore=rule("Enemy destruction points","integer",1,1,100),
   scoreLimit=rule("Score limit (0 for none)","integer",0,0,1000),
   friendlyFire=rule("Friendly fire","boolean",false),
   friendlyPenalty=rule("Friendly destruction penalty","integer",1,0,100),
   respawnDelay=rule("Respawn delay (seconds)","decimal",3,0,60),
   spawnProtection=rule("Spawn protection (seconds)","decimal",3,0,30),
   manual=rule("Allow manual players","boolean",true),
   bunny=rule("Allow Bunny control","boolean",true),
   equipment={label="Allowed weapons",kind="enum",default="Any",values={"Any","CannonOnly","GatlingOnly"},worldOverride=true,privateOverride=true},
  }),
 })
 registry:registerRuntime("team_deathmatch",1,Deathmatch)
 registry.editorExamples=Examples.modes
 return registry
end
local authoringSchema
function Definitions.worldAuthoring()
 if not authoringSchema then
  for _,descriptor in Definitions.new():describe() do
   if descriptor.key=="team_deathmatch" and descriptor.version==1 then authoringSchema=descriptor;break end
  end
 end
 return assert(authoringSchema,"Game authoring rules are unavailable")
end
return Definitions
