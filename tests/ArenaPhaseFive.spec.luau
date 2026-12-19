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
 local mode=Data.copy(builtin.mode)
 mode.rules.enemyScore=0
 mode=registry:normalize(mode)
 assert(mode.rules.enemyScore==0,"Zero destruction points survive rule normalization")
 local match=start(mode.rules)
 assert(destroy(match,"enemy","pilot","Weapon"))
 assert(match.scores.alpha==0 and match.individualScores.pilot==0 and stat(match,"pilot").kills==1,
  "Zero destruction points preserve kill statistics without increasing scores")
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
 occupied.state.health=100
 occupied.state.yaw=0
 occupied.state.position=Vector3.new(6.5,0,0)
 local grid={x=0,y=0,z=0,yaw=0,raceGrid=true}
 assert(not Safety.clear(slot,pose,settings,nil,{occupied}),"legacy spawn keeps circular clearance")
 assert(Safety.clear(slot,grid,settings,nil,{occupied}),"race grid accepts side-by-side rectangular clearance")
 occupied.state.position=Vector3.new(3,0,0)
 assert(not Safety.clear(slot,grid,settings,nil,{occupied}),"race grid still rejects hull overlap")
end
do
 local slot={tank={assembly=require("VehicleAssemblies").Boomer}}
 local Geometry=require("WorldObjectGeometry")
 local Deployment=require("SpecificTankDeployment")
 local deck={id="bridge",heading=0,box=Geometry.from({0,10,0},{0,0,0},{60,2,6},1)}
 local objects=Deployment.geometry({deck})
 local settings={width=200,depth=200}
 for _,x in {-16,0,16} do
  local pose={x=x,y=11.99,z=0,yaw=0,elevated=true}
  assert(Safety.clear(slot,pose,settings,objects,{}),"runtime accepts each aligned group start on a fitted deck, including rounding")
  pose.yaw=math.rad(45)
  assert(not Safety.clear(slot,pose,settings,objects,{}),"a rotated hull extending past the deck is unsafe")
 end
 for _,angle in {.5,2,12} do
  local box=Geometry.from({0,10,0},{0,0,angle},{60,2,12},1)
  local sloped=Deployment.geometry({{id="sloped_bridge",heading=0,box=box}})
  local y=Geometry.support(box,0,0,math.huge)
  for _,x in {-16,0,16} do
   local pose=table.freeze({x=x,y=y,z=0,yaw=0,elevated=true,supportAnchor={x=0,y=y,z=0}})
   local clear,resolved=Safety.clear(slot,pose,settings,sloped,{})
   assert(clear and math.abs(resolved.y-Geometry.support(box,x,0,math.huge))<.001,
    "each tank follows the surface even when the group's common anchor height differs")
   assert(pose.y==y,"resolving a spawn must not modify the pinned marker pose")
  end
 end
 local tilted=Geometry.from({0,10,0},{0,0,5},{60,2,12},1)
 local top=Geometry.support(tilted,0,0,math.huge)
 local barrier=Geometry.from({16,Geometry.support(tilted,16,0,math.huge),0},{0,0,0},{2,5,2},1)
 local obstructed=Deployment.geometry({{id="deck",heading=0,box=tilted},{id="barrier",heading=0,box=barrier}})
 local pose={x=16,y=top,z=0,yaw=0,elevated=true,supportAnchor={x=0,y=top,z=0}}
 assert(not Safety.clear(slot,pose,settings,obstructed,{}),"a separate obstacle on the sloped deck still blocks deployment")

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
 local function race(definition,document,bindings)
  local match=Match.new({id="bridge_race",classification="EditorTest",world={version="v1",document=document or {}},
   teams={alpha=1,bravo=1},mode=definition,rules=mode.rules,objectives=bindings or {north={"a","b","c"},south={"d","e","f"}},
   participants={{id="pilot",team="alpha",kind="Stationary",tank={}},{id="other",team="bravo",kind="Stationary",tank={}}}},
   runtime,{cleanup=function()end})
  assert(match:start() and match:step(3))
  return match
 end
 local match=race(mode)
 local contact=0
 local function contactEvent(participant,...)
  contact+=1
  return{matchId=match.config.id,run=match.run,round=match.round,kind="CheckpointCrossed",participant=participant,
   details={checkpoints={...},contact=contact}}
 end
 local function enter(participant,...)
  local envelope=contactEvent(participant,...)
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
 reverse.goals[1].parameters.repetition="Restartable"
 reverse.goals[1].parameters.attribution="Team"
 match=race(reverse);contact=0
 enter("pilot","a");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==0)
 enter("pilot","b");enter("pilot","a")
 assert(match.scores.alpha==1 and match.individualScores.pilot==0)
 local individual=Data.copy(mode)
 individual.goals[1].parameters.attribution="Individual"
 individual.goals[1].parameters.repetition="Single"
 individual.goals[1].parameters.completeGoal=true
 match=race(individual);contact=0
 enter("pilot","a");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==0 and match.individualScores.pilot==1)
 assert(match:view().goals[1].status=="Complete","Points and goal completion can be configured independently")
 local combined=Data.copy(mode)
 combined.goals[2]={id="threshold",kind="ReachScore",name="Team target",description="",scope="EachTeam",
  parameters={target=1},endsMatch=true}
 match=race(combined);contact=0
 enter("pilot","a");enter("pilot","b")
 enter("other","d");enter("other","e")
 assert(match:emitBatch({contactEvent("pilot","c"),contactEvent("other","f")}))
 assert(match.results.draw and match.scores.alpha==1 and match.scores.bravo==1,
  "Simultaneous completions reach the team threshold together")
 match=race(mode);contact=0
 enter("pilot","a");enter("pilot","b")
 destroy(match,"pilot","other","Weapon")
 enter("pilot","c")
 assert(match.scores.alpha==0,"Destruction clears incomplete progress")
 assert(match:cancel("Test restart") and match:restart() and match:step(3))
 enter("pilot","c")
 assert(match.scores.alpha==0,"Restart cannot inherit an incomplete route")
 local alternating=Data.copy(mode)
 alternating.goals[1].parameters.repetition="Alternating"
 match=race(alternating,nil,{north={"a","b"}})
 enter("pilot","a");enter("pilot","a")
 assert(match.scores.alpha==0,"Reentering the starting checkpoint leaves progress unchanged")
 enter("pilot","b");enter("pilot","b")
 assert(match.scores.alpha==1,"The first opposite checkpoint awards exactly one point")
 enter("pilot","a");enter("pilot","b")
 assert(match.scores.alpha==3,"Alternating traversal carries the endpoint forward as the next start")
 match:emit({matchId=match.config.id,run=match.run,round=match.round,kind="TankRespawned",participant="pilot"})
 enter("pilot","a");enter("pilot","a")
 assert(match.scores.alpha==3,"After respawn, the first valid endpoint establishes a new start")

 -- A tank deployed inside an endpoint starts its first leg immediately.
 match=race(alternating,nil,{north={"a","b"}})
 sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 match.checkpointVolumes={
  {id="a",center=Vector3.new(0,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="b",center=Vector3.new(20,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
 }
 tank={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaLife=1,state={health=100}}
 local start,finish=Vector3.new(0,1.5,0),Vector3.new(20,1.5,0)
 sessions:checkpoints(tank,start,start)
 sessions:flushEvents()
 assert(match.scores.alpha==0,"Starting inside a checkpoint establishes progress without scoring")
 sessions:checkpoints(tank,start,finish)
 sessions:flushEvents()
 assert(match.scores.alpha==1,"The first trip from a spawn inside A to B scores")
 sessions:checkpoints(tank,finish,start)
 sessions:flushEvents()
 assert(match.scores.alpha==2,"The return leg scores independently")
 local otherTank={arenaMatchId=match.config.id,arenaParticipant="other",arenaLife=1,state={health=100}}
 sessions:checkpoints(otherTank,finish,start)
 sessions:flushEvents()
 assert(match.scores.bravo==1,"Starting at the reverse endpoint and crossing in the first step also scores")

 -- An ordinary crossing immediately after deployment must count as well.
 match=race(alternating,nil,{north={"a","b"}})
 sessions.matches[match.config.id]=match
 local trace={}
 match.host.checkpointTrace=function(kind,detail) table.insert(trace,{kind=kind,detail=detail}) end
 match.checkpointVolumes={
  {id="a",center=Vector3.new(0,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="b",center=Vector3.new(20,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
 }
 tank={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaLife=1,state={health=100}}
 sessions:checkpoints(tank,Vector3.new(-3,1.5,0),start)
 sessions:flushEvents()
 assert(match.scores.alpha==0)
 sessions:checkpoints(tank,start,finish)
 sessions:flushEvents()
 assert(match.scores.alpha==1,"Entering the first checkpoint immediately when active counts toward the first traversal")
 local traced={}
 for _,entry in trace do traced[entry.kind]=true end
 assert(traced.CheckpointFirstSample and traced.CheckpointCrossed and traced.CheckpointAccepted and traced.CheckpointSequenceCompleted and traced.ScoreChanged,
  "Studio trace includes the actual first-stage detection, progression, and scoring")
 local elevatedTank={arenaMatchId=match.config.id,arenaParticipant="other",arenaLife=1,state={health=100}}
 sessions:checkpoints(elevatedTank,Vector3.new(-3,8,0),Vector3.new(0,8,0))
 assert(trace[#trace].kind=="CheckpointHeightMiss" and trace[#trace].detail.checkpoint=="a",
  "A horizontal crossing outside the checkpoint height is diagnosed without granting progress")

 -- Ice Bridges has separate team routes whose endpoint volumes overlap.
 local overlapping=Data.copy(alternating)
 overlapping.goals[1].scope="TeamA"
 overlapping.goals[1].objectives={"north"}
 overlapping.goals[1].parameters.completeGoal=true
 local otherGoal=Data.copy(overlapping.goals[1])
 otherGoal.id="other_bridges";otherGoal.scope="TeamB";otherGoal.objectives={"south"}
 table.insert(overlapping.goals,otherGoal)
 match=race(registry:normalize(overlapping),nil,{north={"a","b"},south={"e","d"}})
 sessions.matches[match.config.id]=match
 match.checkpointVolumes={
  {id="a",center=Vector3.new(0,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="d",center=Vector3.new(-1,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="b",center=Vector3.new(20,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
  {id="e",center=Vector3.new(21,2,0),half=Vector3.new(2,2,2),cosine=1,sine=0},
 }
 local function moveThrough(participant,positions)
  local driver={arenaMatchId=match.config.id,arenaParticipant=participant,arenaLife=1,state={health=100}}
  for i=2,#positions do
   sessions:checkpoints(driver,Vector3.new(positions[i-1],1.5,0),Vector3.new(positions[i],1.5,0))
   sessions:flushEvents()
  end
 end
 moveThrough("pilot",{-5,-2.5,-1.5,0,5,16,17.5,18.5,20,25})
 assert(match.scores.alpha==1 and match.scores.bravo==0,
  "An unrelated overlapping Alpha marker cannot hide the assigned checkpoint on the first crossing")
 moveThrough("other",{25,21.5,20.5,19,15,3,1.5,.5,-1,-5})
 assert(match.scores.alpha==1 and match.scores.bravo==1,
  "Both teams score on their first trip with separate overlapping routes")
 moveThrough("pilot",{25,21,20,15,3,1,0,-5})
 assert(match.scores.alpha==2,"The scored endpoint starts the return leg even when other routes overlap")

 local circular=Data.copy(mode)
 circular.goals[1].parameters.repetition="Circular"
 circular.goals[1].parameters.direction="Forward"
 match=race(circular,nil,{north={"a","b","c"}})
 enter("pilot","a");enter("pilot","b");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==0,"A circuit requires returning to its start")
 enter("pilot","a");enter("pilot","a");enter("pilot","b");enter("pilot","c");enter("pilot","a")
 assert(match.scores.alpha==2,"Completing a circuit rearms the next lap at the start")
 local restartable=Data.copy(circular)
 restartable.goals[1].parameters.repetition="Restartable"
 match=race(restartable,nil,{north={"a","b","c"}})
 enter("pilot","a");enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==1)
 enter("pilot","b");enter("pilot","a")
 assert(match.scores.alpha==1,"The trip back to the start does not score")
 enter("pilot","b");enter("pilot","c")
 assert(match.scores.alpha==2)

 local Markers=require("GameplayMarkers")
 local Objectives=require("ArenaObjectives")
 local a=Markers.new("RaceCheckpoint","a",0,-20)
 local alias=Markers.new("RaceCheckpoint","alternateA",20,-20)
 local b=Markers.new("RaceCheckpoint","b",20,20)
 Markers.set(a,"checkpointGroup","west")
 Markers.set(alias,"checkpointGroup","west")
 local world={settings={width=100,depth=100},objects={},gameplay={markers={a,alias,b}}}
 local issues={}
 Objectives.validate({alternating.objectiveRequirements[1]},{north={"a","alternateA"}},Objectives.candidates(world),issues)
 assert(#issues==1,"Two equivalent volumes cannot be separate route stages")
 match=race(alternating,world,{north={"a","b"}})
 local compiled=Checkpoints.compile(match.config)
 assert(#compiled==3,"Binding one volume enables all equivalent volumes")
 local staged=Checkpoints.contacts(compiled,Vector3.new(20,2,-28),Vector3.new(20,2,-13))
 assert(#staged==1 and staged[1][1]=="group:west")
 enter("pilot",table.unpack(staged[1]));enter("pilot","group:west");enter("pilot","b")
 assert(match.scores.alpha==1,"Equivalent checkpoint triggers count as one stage")

end
do
 local Sessions=require("ArenaTestSessions")
 local Markers=require("GameplayMarkers")
 local Objectives=require("ArenaObjectives")
 local zone=Markers.new("ScoringZone","ravine",0,0)
 local overlap=Markers.new("ScoringZone","overlap",4,0)
 for _,marker in {zone,overlap} do
  marker.properties.width=10
  marker.properties.bottomOffset=-12
 end
 local world={settings={width=100,depth=100},objects={},gameplay={markers={zone,overlap}}}
 Markers.validate(world,{})
 local source=Data.copy(builtin.mode)
 source.objectiveRequirements={{id="ravines",name="Ravines",capability="ScoringZone",cardinality="Many"}}
 local goal={id="falls",kind="ZoneEntryScoring",name="Ravine falls",description="",scope="Everyone",
  objectives={"ravines"},endsMatch=false}
 source.goals={goal}
 local function fixture(policy,recipient,entering)
  goal.parameters={points=3,repeatPolicy=policy,recipient=recipient,enteringTeam=entering,outsideTime=.5}
  local mode=registry:normalize(source)
  local issues={}
  local bindings=Objectives.validate(mode.objectiveRequirements,{ravines={"ravine","overlap"}},Objectives.candidates(world),issues)
  assert(#issues==0 and #bindings.ravines==2)
  local match=Match.new({id="falls_match",classification="EditorTest",world={version="v1",document=world},
   mode=mode,rules=mode.rules,objectives=bindings,teams={alpha=2,bravo=1},teamOrder={"alpha","bravo"},
   participants={{id="first",team="alpha",kind="Stationary",tank={}},
    {id="second",team="alpha",kind="Stationary",tank={}},{id="defender",team="bravo",kind="Stationary",tank={}}}},
   runtime,{cleanup=function()end})
  assert(match:start() and match:step(3))
  local sessions=Sessions.new({})
  sessions.matches[match.config.id]=match
  local function tank(id,life)
   return {arenaMatchId=match.config.id,arenaParticipant=id,arenaLife=life or 1,state={health=100}}
  end
  return match,sessions,tank
 end
 local above=Vector3.new(0,6,0)
 local deep=Vector3.new(0,-6,0)
 local overlapDeep=Vector3.new(4,-6,0)
 local edge=Vector3.new(-5.1,-6,0)
 local outside=Vector3.new(-10,-6,0)
 local match,sessions,tank=fixture("Rearm","OpposingTeam","TeamA")
 local first,second,defender=tank("first"),tank("second"),tank("defender")
 sessions:scoringZones(first,above,deep,1)
 sessions:scoringZones(second,outside,overlapDeep,1)
 sessions:scoringZones(defender,above,deep,1)
 assert(#sessions.pendingEvents==3,"authoritative swept entry generates one event per entrant even with overlapping zones")
 local duplicate=sessions.pendingEvents[1]
 table.insert(sessions.pendingEvents,duplicate)
 sessions:step(0)
 assert(match.scores.bravo==6 and match.scores.alpha==0,"simultaneous entries award the opposing team once each and ignore the ineligible team")
 sessions:scoringZones(first,deep,overlapDeep,2)
 sessions:scoringZones(first,overlapDeep,deep,2.1)
 sessions:scoringZones(first,deep,edge,3)
 sessions:scoringZones(first,edge,deep,4)
 sessions:scoringZones(first,deep,outside,5)
 sessions:scoringZones(first,outside,deep,5.2)
 sessions:step(0)
 assert(match.scores.bravo==6,"remaining inside, crossing overlap, jitter and an early re-entry all fail to rearm")
 sessions:scoringZones(first,deep,outside,6)
 sessions:scoringZones(first,outside,deep,7)
 sessions:step(0)
 assert(match.scores.bravo==9,"exiting both the zone and margin long enough rearms")
 local respawned=tank("first",2)
 sessions:scoringZones(respawned,deep,deep,8)
 sessions:step(0)
 assert(match.scores.bravo==9,"spawning inside or staying inside awards nothing")
 sessions:scoringZones(respawned,above,deep,9)
 sessions:step(0)
 assert(match.scores.bravo==9,"discontinuous positions cannot score")
 for _,policy in {"OnceMatch","OnceDeployment"} do
  local result,host,make=fixture(policy,"TeamB","AnyTeam")
  local vehicle=make("first")
  host:scoringZones(vehicle,above,deep,1)
  host:scoringZones(vehicle,deep,outside,2)
  host:scoringZones(vehicle,outside,deep,3)
  host:step(0)
  assert(result.scores.bravo==3,"only one entry on the first deployment")
  host:scoringZones(make("first",2),above,deep,4)
  host:step(0)
  assert(result.scores.bravo==(if policy=="OnceDeployment" then 6 else 3),"deployment policy survives respawns correctly")
  assert(result:cancel("Test restart") and result:restart() and result:step(3))
  host:scoringZones(make("first"),above,deep,5)
  host:step(0)
  assert(result.scores.bravo==3,"restart discards zone scoring history")
 end
 local entering,host,make=fixture("OnceMatch","EnteringTeam","AnyTeam")
 host:scoringZones(make("first"),outside,Vector3.new(20,-6,0),1)
 host:step(0)
 assert(entering.scores.alpha==3,"fast traversal entirely across a zone credits the entering team")
 host:scoringZones(make("second"),Vector3.new(-10,6,0),Vector3.new(20,6,0),2)
 host:step(0)
 assert(entering.scores.alpha==3,"crossing above the ravine does not enter the volume")
 destroy(entering,"first",nil,"Environment",1)
 assert(entering.scores.alpha==3 and entering.scores.bravo==0,"zone scoring can count the fall without awarding destruction points")

 local issues={}
 Objectives.validate(source.objectiveRequirements,{ravines={"deleted"}},Objectives.candidates(world),issues)
 assert(#issues>0,"stale scoring-zone bindings fail compatibility")
 source.goals[1].objectives={"undeclared"}
 assert(not pcall(registry.normalize,registry,source),"game mode cannot publish an undeclared goal reference")
end
do
 local Host=require("ArenaEditorHost")
 local Markers=require("GameplayMarkers")
 local Aim=require("TurretAim")
 local Simulation=require("TankSimulation")
 local Read=require("BWSelfState")
 local mode=Data.copy(builtin.mode)
 for _,value in {-0.01,90.01} do
  mode.rules.turretMaximumElevation=value
  assert(not pcall(registry.normalize,registry,mode))
 end
 for _,value in {0,55.5,90} do
  mode.rules.turretMaximumElevation=value
  assert(registry:normalize(mode).rules.turretMaximumElevation==value)
 end
 local state=Simulation.new(Vector3.new(0,0,0),"Boomer")
 local stockMin,stockMax=Aim.pitchLimits(state)
 Aim.applyArenaLimits(state,defaults)
 assert(state.arenaTurretMaxPitch==nil and stockMin<0 and stockMax<math.pi/2)
 local levels={turretOverrideMaximum=true,turretMaximumElevation=90}
 local slot={id="pilot",team="alpha",kind="Stationary",tank={}}
 local config={id="turret_fixture",mode=mode,participants={slot},rules=levels,
  world={document={settings={width=100,depth=100},gameplay={markers={Markers.new("TeamSpawn","spawn",0,0)}}}}}
 config.world.document.gameplay.markers[1].team="alpha"
 local tanks={}
 local host=Host.new({clock=function()return 0 end,checkAvailable=function()end,load=function()end,
  restore=function()return true end,remove=function()end,spawn=function()
   local tank={state=Simulation.new(Vector3.new(0,0,0),"Boomer")}
   table.insert(tanks,tank)
   return tank
  end}):create(config)
 local ctx={config=config,view=function()return {state="Active",round=1,run=1} end,note=function()end}
 host.prepare();host.deploy(ctx,slot);assert(host.respawn(ctx,slot.id))
 for _,tank in tanks do
  local deployed=tank.state
  local minimum,maximum=Aim.pitchLimits(deployed)
  assert(minimum==stockMin and maximum==math.pi/2)
  local _,pitch=Aim.target(deployed,Aim.pivot(deployed)+Vector3.new(0,100,0))
  assert(pitch==maximum)
  Aim.step(deployed,{aimMode="Rate",turretX=0,turretY=1},2)
  assert(deployed.turretPitch==maximum)
  deployed.aimRecoilPitch=1
  local _,direction=Simulation.shotPose(deployed)
  assert(math.abs(direction.Y-1)<1e-6)
  local reading=Read.read("get_turret_direction",deployed)
  assert(reading.max_pitch==90 and reading.min_pitch==math.deg(stockMin))
 end
 host.cleanup()
 Aim.applyArenaLimits(state,{turretLevelMinimum=true,turretOverrideMaximum=true,turretMaximumElevation=0})
 Aim.step(state,{aimMode="Rate",turretX=0,turretY=-1},1)
 local _,pitch=Simulation.turretAngles(state)
 assert(pitch==0 and state.arenaTurretMinPitch==0 and state.arenaTurretMaxPitch==0)
end
do
 local Limits=require("ArenaBusLimits")
 local Allocation=require("BusAllocation")
 local mode=Data.copy(builtin.mode)
 mode.rules.busDrivetrainMaximum=101
 assert(not pcall(registry.normalize,registry,mode))
 mode.rules.busDrivetrainMaximum=0
 mode.rules.busTurretMaximum=0
 mode.rules.busScannersMaximum=6.5
 mode=registry:normalize(mode)
 local equipment={assembly={Weapon="weapon.cannon"},hardware={tier="Bunny",devices={
  drivetrain={bus=1,allocation=20},turret={bus=1,allocation=25},weapon={bus=1,allocation=30},
  sensor0={bus=1,allocation=4},sensor45={bus=1,allocation=4},
 }}}
 assert(runtime.validateTank(equipment,mode,defaults,{kind="Player"}))
 local ok,reason=runtime.validateTank(equipment,mode,mode.rules,{kind="Player"})
 assert(not ok and reason:find("Drivetrain",1,true))
 local fitted=Limits.fitStock(equipment.hardware,mode.rules)
 assert(fitted.devices.drivetrain.allocation==0 and fitted.devices.turret.allocation==0)
 assert(fitted.devices.sensor0.allocation==3.25 and fitted.devices.weapon.allocation==30)
 assert(equipment.hardware.devices.turret.allocation==25)
 assert(runtime.validateTank({assembly=equipment.assembly,hardware=fitted},mode,mode.rules,{kind="Player"}))
 fitted.devices.sensor45.allocation=4
 assert(not Limits.validate(fitted,mode.rules))
 local devices={turret={bus=1,allocation=25,maximum=0}}
 Allocation.adjust(devices,"turret",90)
 assert(devices.turret.allocation==0)
 Allocation.adjust(devices,"turret",50)
 assert(devices.turret.allocation==0)
end
print("Arena Team Deathmatch rules, combat attribution, protection, respawn, completion and isolation passed")


do
 local Markers=require("GameplayMarkers")
 local Zones=require("ArenaScoringZones")
 local Checkpoints=require("ArenaCheckpoints")
 local document={settings={width=100,depth=100},objects={},gameplay={markers={}}}
 for _,kind in {"ScoringZone","OccupancyZone"} do
  local marker=Markers.new(kind,kind,12,-8)
  marker.heading=35
  marker.properties={width=40,height=4,depth=6,bottomOffset=-2,elevation=15,pitch=25,roll=55}
  table.insert(document.gameplay.markers,marker)
 end
 Markers.validate(document,{})
 local volumes=Zones.volumes({world={document=document},mode={id="test"}},{ScoringZone=true,OccupancyZone=true})
 for _,volume in volumes do
  assert((volume.center-Vector3.new(12,15,-8)).Magnitude<.001)
  local edge=volume.center+volume.right*16
  assert(Checkpoints.contains(volume,edge,0),"tilted zone uses its full oriented width")
  local outside=edge+volume.up*5
  assert(not Checkpoints.contains(volume,outside,0),"tilted zone excludes points beyond its local height")
  local entered=Zones.sample({volumes={volume},delay=0},{},outside,edge,1)
  assert(entered,"the swept entry path uses the same oriented volume")
  local nearby=table.clone(volume)
  nearby.center=volume.center+volume.up*3.5
  assert(Checkpoints.overlap(volume,nearby),"overlap validation counts intersecting tilted zones")
  nearby.center=volume.center+volume.up*4.5
  assert(not Checkpoints.overlap(volume,nearby),"overlap validation separates tilted zones along their local normal")
 end
end
