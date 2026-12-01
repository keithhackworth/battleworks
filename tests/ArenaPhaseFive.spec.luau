local Definitions=require("ArenaDefinitions")
local Match=require("ArenaMatch")
local Data=require("ArenaData")
local Safety=require("ArenaSpawnSafety")
local registry=Definitions.new()
local builtin=registry:editorModes()[1]
assert(builtin.mode.name=="Team Deathmatch" and builtin.mode.rules.duration==300 and builtin.mode.rules.overtime)
local runtime=assert(registry:runtime("team_deathmatch",1))
local defaults=builtin.mode.rules
local function start(overrides,respawn,mode)
 local rules=Data.copy(defaults)
 for key,value in overrides do rules[key]=value end
 local match=Match.new({
  id="deathmatch",classification="EditorTest",rewardEligible=true,
  world={version="world_1",document={}},mode=mode or builtin.mode,rules=rules,
  teams={alpha=2,bravo=1},participants={
   {id="pilot",kind="Player",userId=1,team="alpha",tank={name="Boomer"}},
   {id="ally",kind="Stationary",team="alpha",tank={name="Boomer"}},
   {id="enemy",kind="Bunny",team="bravo",tank={name="Rattler"}},
  },
 },runtime,
  {cleanup=function()end,respawn=respawn})
 assert(match:start() and match.state=="Countdown")
 assert(match:step(3) and match.state=="Active")
 return match
end
local function event(match,kind,victim,attacker,cause,life,damage)
 return {matchId=match.config.id,run=match.run,round=match.round,kind=kind,participant=victim,
  details={attacker=attacker,cause=cause,life=life or 1,damage=damage}}
end
local function destroy(match,victim,attacker,cause,life)
 return match:emit(event(match,"TankDestroyed",victim,attacker,cause,life))
end
local function stat(match,id)
 return match.contextValue.state.participants[id].stats
end
assert(not runtime.validateTank({assembly={Weapon="weapon.gatling"}},nil,{manual=true,equipment="CannonOnly",bunny=true},{kind="Player"}))
assert(not runtime.validateTank({assembly={Weapon="weapon.cannon"}},nil,{manual=true,equipment="Any",bunny=false},{kind="Bunny"}))
assert(not runtime.validateRules({manual=true,respawn=true,duration=0,scoreLimit=0}))
do
 local blocked=true
 local match=start({},function() return not blocked,"Spawn occupied" end)
 assert(not match:hook("canDamage","pilot","enemy"),"spawn protection begins at Active")
 assert(match:hook("canFire","enemy"));match:hook("fired","enemy")
 assert(match:hook("canDamage","pilot","enemy"),"firing removes protection")
 assert(not match:hook("canDamage","pilot","ally"))
 assert(match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",1,25)))
 assert(stat(match,"enemy").damageReceived==25 and stat(match,"pilot").damageDealt==25)
 assert(destroy(match,"ally","pilot","Weapon") and stat(match,"ally").deaths==0)
 assert(destroy(match,"enemy","pilot","Weapon") and destroy(match,"enemy","pilot","Weapon"))
 assert(match.scores.alpha==1 and stat(match,"enemy").deaths==1 and stat(match,"pilot").kills==1)
 match:step(3);assert(stat(match,"enemy").respawns==0)
 blocked=false;match:step(.5)
 assert(stat(match,"enemy").respawns==1 and not match:hook("canDamage","pilot","enemy"))
 assert(destroy(match,"enemy","pilot","Weapon",1) and stat(match,"enemy").deaths==1,"prior life events are stale")
 assert(destroy(match,"enemy",nil,"Environment",2))
 assert(stat(match,"enemy").environmentalDeaths==1 and match.scores.alpha==1)
 assert(destroy(match,"pilot","pilot","Self") and match.scores.bravo==0)
 assert(match:cancel("Returned to editor") and match.results.cancelled and not match.results.rewardEligible)
 assert(match:restart() and match.scores.alpha==0 and stat(match,"enemy").deaths==0)
end
do
 local match=start({friendlyFire=true,friendlyPenalty=2,spawnProtection=0})
 assert(match:hook("canDamage","pilot","ally"))
 assert(destroy(match,"ally","pilot","Weapon") and match.scores.alpha==-2)
 assert(stat(match,"pilot").friendlyDestructions==1 and stat(match,"pilot").kills==0)
end
do
 local match=start({scoreLimit=1,spawnProtection=0,overtime=true,overtimeLimit=3})
 assert(match:emitBatch({event(match,"TankDestroyed","enemy","pilot","Weapon"),event(match,"TankDestroyed","pilot","enemy","Weapon")}))
 assert(match.state=="Active" and match.scores.alpha==1 and match.scores.bravo==1,"simultaneous scores are evaluated together")
 match:step(3)
 assert(match.results.draw and match.results.reason=="Overtime expired")
 assert(not destroy(match,"ally","enemy","Weapon"),"completion happens once")
end
do
 local match=start({duration=1,spawnProtection=0,overtime=true})
 match:step(1)
 assert(match.state=="Active" and match.contextValue.state.overtimeAt)
 assert(destroy(match,"enemy","pilot","Weapon"))
 assert(match.results.winnerTeam=="alpha" and match.results.reason=="Sudden death")
end
do
 local match=start({duration=1,spawnProtection=0,overtime=false})
 match:step(1)
 assert(match.results.draw and match.results.reason=="Time limit")
end
do
 local match=start({duration=0,respawn=false,spawnProtection=0})
 assert(destroy(match,"enemy",nil,"Environment"))
 assert(match.results.winnerTeam=="alpha" and match.results.reason=="Team elimination" and match.scores.alpha==0)
end
do
 local match=start({duration=0,scoreLimit=1,spawnProtection=0})
 assert(destroy(match,"enemy","pilot","Weapon"))
 assert(match.results.reason=="Score limit" and not match.results.rewardEligible)
end
do
 local slot={tank={assembly=require("VehicleAssemblies").Boomer}}
 local pose={x=0,y=0,z=0}
 local settings={width=200,depth=200}
 assert(Safety.clear(slot,pose,settings,nil,{}))
 local occupied={state={tankType="Rattler",health=100,position=Vector3.new(3,0,0)}}
 assert(not Safety.clear(slot,pose,settings,nil,{occupied}))
 occupied.state.health=0
 assert(Safety.clear(slot,pose,settings,nil,{occupied}))
 assert(not Safety.clear(slot,{x=98,y=0,z=0},settings,nil,{}))
end
do
 local match=start({environmentKills=true,environmentPoints=3,environmentLastAttacker=true,environmentCreditWindow=1,spawnProtection=0},
  function() return true end)
 local function water(victim,life,collapse)
  local drowned=event(match,"TankDestroyed",victim,nil,"Environment",life)
  drowned.details.source="Deep water"
  drowned.details.collapse=collapse
  match:emit(drowned)
 end
 water("enemy",1)
 assert(match.scores.alpha==0 and stat(match,"enemy").environmentalDeaths==1)
 match:step(3)
 match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",2,10))
 water("enemy",2)
 water("enemy",2)
 assert(match.scores.alpha==3 and match.results==nil and stat(match,"pilot").kills==1)
 assert(match.individualScores.pilot==3 and stat(match,"pilot").environmentalKills==1)
 match:step(3)
 match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",3,10))
 match:step(1.01)
 water("enemy",3)
 assert(match.scores.alpha==3 and stat(match,"enemy").deaths==3)
 match:emit(event(match,"TankDamaged","pilot","enemy","Weapon",1,10))
 assert(destroy(match,"pilot",nil,"Self") and match.scores.bravo==0 and stat(match,"pilot").selfDestructions==1)
 match:step(3)
 match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",4,10))
 assert(match:cancel("Restart test") and match:restart() and match:step(3))
 water("enemy",1)
 assert(match.scores.alpha==0 and stat(match,"pilot").environmentalKills==0)
end
do
 local Destruction=require("ArenaDestruction")
 local match=start({environmentKills=true,environmentPoints=4,environmentLastAttacker=true,friendlyFire=true,friendlyPenalty=2,spawnProtection=0})
 local backed={arenaMatchId="deathmatch",state={health=100,supportAsset="bridge"}}
 local nearby={arenaMatchId="deathmatch",state={health=100,supportAsset="bank"}}
 local source={matchId="deathmatch",participant="pilot"}
 Destruction.supportLost(nearby,"bridge",source,0)
 Destruction.supportLost(backed,"bridge",source,0)
 backed.state.deepWaterRemaining=0
 assert(Destruction.supportCause(nearby,3)==nil)
 local collapse=assert(Destruction.supportCause(backed,3))
 -- A recent hit from another participant does not override physical support loss.
 match:emit(event(match,"TankDamaged","enemy","ally","Weapon",1,10))
 local death=event(match,"TankDestroyed","enemy",nil,"Environment")
 death.details.collapse=collapse
 match:emit(death)
 assert(match.scores.alpha==4 and stat(match,"pilot").environmentalKills==1)
 local allied=event(match,"TankDestroyed","ally",nil,"Environment")
 allied.details.collapse=collapse
 match:emit(allied)
 assert(match.scores.alpha==2 and stat(match,"pilot").friendlyDestructions==1)
 backed.state.deepWaterRemaining=nil
 assert(not Destruction.supportCause(backed,4),"safe landing clears causal credit")
end
do
 local match=start({environmentKills=true,friendlyFire=false})
 local death=event(match,"TankDestroyed","ally",nil,"Environment")
 death.details.collapse={assetId="bridge",attacker="pilot"}
 match:emit(death)
 assert(stat(match,"ally").deaths==1 and match.scores.alpha==0,"friendly scoring restrictions do not suppress hazard deaths")
end
do
 local match=start({environmentKills=true,environmentLastAttacker=true,environmentPoints=2})
 match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",1,10))
 local escaped=event(match,"TankDestroyed","enemy",nil,"Environment")
 escaped.details.source="World boundary"
 match:emit(escaped)
 assert(match.scores.alpha==2 and stat(match,"pilot").environmentalKills==1)
end
do
 local empty=Data.copy(builtin.mode)
 empty.goals={}
 empty=registry:normalize(empty)
 local match=start({},nil,empty)
 assert(#match:view().goals==0 and destroy(match,"enemy","pilot","Weapon"))
 assert(match.scores.alpha==0 and stat(match,"pilot").kills==1,"Explicitly empty goals omit destruction points while preserving tank statistics")
 for i=1,40 do
  empty.goals[i]={id="goal_"..i,name="Goal "..i,description="",scope="Everyone",kind="ReachScore",parameters={target=i},endsMatch=false}
 end
 assert(#registry:normalize(empty).goals==40,"The goal list no longer has a fixed 32-goal cap")
end
do
 local mode=Data.copy(builtin.mode)
 mode.goals={{id="tank_target",kind="DestroyEnemyTanks",name="Destroy three tanks",description="",
  scope="EachParticipant",parameters={target=3},endsMatch=true}}
 mode=registry:normalize(mode)
 local match=start({enemyScore=10,friendlyFire=true,spawnProtection=0},function()return true end,mode)
 destroy(match,"ally","pilot","Weapon")
 destroy(match,"enemy","pilot","Weapon")
 destroy(match,"enemy","pilot","Weapon")
 assert(match:view().goals[1].progress==1 and match.scores.alpha==0)
 for life=2,3 do
  match:step(3)
  destroy(match,"enemy","pilot","Weapon",life)
 end
 assert(match.results.winnerParticipant=="pilot" and match.results.goals[1].progress==3)
end
do
 local Checkpoints=require("ArenaCheckpoints")
 local Objectives=require("ArenaObjectives")
 local markerRegistry=require("GameplayMarkers")
 local mode=Data.copy(builtin.mode)
 mode.objectiveRequirements={{id="course",name="Race route",capability="Checkpoint",cardinality="Route"}}
 mode.goals={{id="race",kind="ReachCheckpoints",name="Finish the course",description="",scope="EachParticipant",
  parameters={},objectives={"course"},endsMatch=true}}
 mode=registry:normalize(mode)
 local match=Match.new({id="checkpoint_race",classification="EditorTest",world={version="v1",document={}},
  teams={alpha=1,bravo=1},mode=mode,rules=mode.rules,objectives={course={"first","second"}},
  participants={{id="pilot",team="alpha",kind="Stationary",tank={}},{id="other",team="bravo",kind="Stationary",tank={}}}},
  runtime,{cleanup=function()end})
 assert(match:start() and match:step(3))
 local function cross(participant,checkpoint)
  match:emit({matchId=match.config.id,run=match.run,round=match.round,kind="CheckpointCrossed",participant=participant,
   details={checkpoint=checkpoint}})
 end
 cross("pilot","second")
 cross("other","first")
 cross("pilot","first")
 cross("pilot","first")
 assert(match.state=="Active")
 cross("pilot","second")
 assert(match.results.winnerParticipant=="pilot")
 local first=markerRegistry.new("RaceCheckpoint","first",10,0)
 first.name="Hairpin"
 first.heading=90
 local second=markerRegistry.new("RaceCheckpoint","second",20,0)
 second.name="Bridge"
 local world={settings={width=100,depth=100},objects={},gameplay={markers={first,second}}}
 local issues={}
 local bound=Objectives.validate(mode.objectiveRequirements,{course={"second","first"}},Objectives.candidates(world),issues)
 assert(#issues==0 and bound.course[1]=="second","manual route names retain the chosen order")
 local volumes=Checkpoints.compile({mode=mode,world={document=world},objectives=bound})
 local hits=Checkpoints.crossings(volumes,Vector3.new(0,2,0),Vector3.new(30,2,0))
 assert(#hits==2 and hits[1].id=="first","fast tanks cross checkpoint volumes in physical order")
 assert(#Checkpoints.crossings(volumes,Vector3.new(0,20,0),Vector3.new(30,20,0))==0)
 assert(Checkpoints.entry(volumes[1],Vector3.new(10,2,0),Vector3.new(30,2,0))==nil)
end
do
 local Checkpoints=require("ArenaCheckpoints")
 local Sessions=require("ArenaTestSessions")
 local mode=Data.copy(builtin.mode)
 mode.objectiveRequirements={
  {id="north",name="North bridge",capability="Checkpoint",cardinality="Route"},
  {id="south",name="South bridge",capability="Checkpoint",cardinality="Route"},
 }
 mode.goals={{id="bridges",kind="ReachCheckpoints",name="Cross bridges",description="",scope="EachParticipant",
  parameters={direction="Both",points=1,attribution="IndividualAndTeam",repeatable=true,completeGoal=false},
  objectives={"north","south"},endsMatch=false}}
 mode=registry:normalize(mode)
 local function race(definition)
  local match=Match.new({id="bridge_race",classification="EditorTest",world={version="v1",document={}},
   teams={alpha=1,bravo=1},mode=definition,rules=mode.rules,objectives={north={"a","b","c"},south={"d","e","f"}},
   participants={{id="pilot",team="alpha",kind="Stationary",tank={}},{id="other",team="bravo",kind="Stationary",tank={}}}},
   runtime,{cleanup=function()end})
  assert(match:start() and match:step(3))
  return match
 end
 local match=race(mode)
 local contact=0
 local function enter(participant,...)
  contact+=1
  local envelope={matchId=match.config.id,run=match.run,round=match.round,kind="CheckpointCrossed",participant=participant,
   details={checkpoints={...},contact=contact}}
  match:emit(envelope)
  return envelope
 end
 enter("pilot","a");enter("pilot","c")
 enter("other","a");enter("other","b")
 assert(match.scores.alpha==0 and match.scores.bravo==0)
 enter("pilot","b")
 local completion=enter("pilot","c")
 match:emit(completion)
 enter("pilot","c")
 assert(match.scores.alpha==1 and match.individualScores.pilot==1,"A skipped checkpoint cannot score, and repeats require a full traversal")
 enter("other","c")
 assert(match.scores.bravo==1 and match.individualScores.other==1,"Each participant earns independent credit")
 enter("pilot","b");enter("pilot","a")
 assert(match.scores.alpha==2,"Reverse traversal earns repeat credit after re-entering the previous endpoint")
 enter("pilot","d");enter("pilot","e");enter("pilot","f")
 assert(match.scores.alpha==3,"An independent bridge contributes to the same scoring goal")
 enter("pilot","a","d");enter("pilot","b","e");enter("pilot","c","f")
 assert(match.scores.alpha==4,"Overlapping endpoints credit one completion per contact")
 enter("other","d")
 match:emit({matchId=match.config.id,run=match.run,round=match.round,kind="CheckpointProgressReset",participant="other"})
 enter("other","e");enter("other","f")
 assert(match.scores.bravo==1,"A position discontinuity resets incomplete route progress")

 local volumes={{id="a",center=Vector3.new(0,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="b",center=Vector3.new(1,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0}}
 assert(#Checkpoints.contacts(volumes,Vector3.new(-5,2,0),Vector3.new(5,2,0))==1,
  "Overlapping volumes form a single continuous physical contact")
 assert(#Checkpoints.contacts(volumes,Vector3.new(0,2,0),Vector3.new(5,2,0))==0)
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 match.checkpointVolumes=volumes
 local tank={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaCheckpointPosition=Vector3.new(-5,2,0),state={health=100}}
 sessions:checkpoints(tank,Vector3.new(20,2,0),Vector3.new(21,2,0))
 assert(#sessions.pendingEvents==1 and sessions.pendingEvents[1].kind=="CheckpointProgressReset")

 local reverse=Data.copy(mode)
 reverse.goals[1].parameters.direction="Reverse"
 reverse.goals[1].parameters.attribution="Team"
 match=race(reverse);contact=0
 enter("pilot","a");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==0)
 enter("pilot","b");enter("pilot","a")
 assert(match.scores.alpha==1 and match.individualScores.pilot==0)
 local individual=Data.copy(mode)
 individual.goals[1].parameters.attribution="Individual"
 individual.goals[1].parameters.repeatable=false
 individual.goals[1].parameters.completeGoal=true
 match=race(individual);contact=0
 enter("pilot","a");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==0 and match.individualScores.pilot==1)
 assert(match:view().goals[1].status=="Complete","Points and goal completion can be configured independently")
end
print("Arena Team Deathmatch rules, combat attribution, protection, respawn, completion and isolation passed")
