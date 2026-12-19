local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Match=require("ArenaMatch")
local Markers=require("GameplayMarkers")
local Compatibility=require("ArenaCompatibility")
local Sessions=require("ArenaTestSessions")
local registry=Definitions.new()
local builtin=registry:editorModes()[1].mode
local runtime=registry:runtime(builtin.implementation,builtin.implementationVersion)
local participants={{id="pilot",team="alpha",kind="Player",userId=1,tank={}},
 {id="wing",team="alpha",kind="Player",userId=2,tank={}},
 {id="rear",team="alpha",kind="Player",userId=3,tank={}},
 {id="defender",team="bravo",kind="Player",userId=4,tank={}}}
local function goal(id,kind,scope,params,ref,ends,depends)
 return {id=id,name=id,description="",kind=kind,scope=scope,parameters=params,
  objectives=ref and {ref},endsMatch=ends==true,dependsOn=depends}
end
local function checkpoint(params,ends,scope)
 return goal("crossing","ReachCheckpoints",scope or "EachParticipant",params,"route",ends)
end
local function ravine(params,ends)
 return goal("fall","ZoneEntryScoring","TeamA",params,"ravine",ends)
end
local function holding(params,ends,depends)
 return goal("hold","ZoneOccupancy","TeamA",params,"pads",ends,depends)
end
local requirements={
 {id="route",name="Bridge",capability="Checkpoint",cardinality="Route",minimum=2},
 {id="ravine",name="Ravine",capability="ScoringZone",cardinality="Many"},
 {id="pads",name="Pads",capability="OccupancyZone",cardinality="Many",minimum=3},
}
local bindings={route={"a","b"},ravine={"r"},pads={"x","y","z"}}
local document={objects={},settings={width=200,depth=200},gameplay={markers={}}}
for _,definition in {{"RaceCheckpoint","a",-30},{"RaceCheckpoint","b",-10},{"ScoringZone","r",0},
 {"OccupancyZone","x",20},{"OccupancyZone","y",40},{"OccupancyZone","z",60}} do
 local marker=Markers.new(definition[1],definition[2],definition[3],0)
 if definition[1]=="OccupancyZone" then
  Markers.set(marker,"width",6);Markers.set(marker,"depth",6)
 end
 table.insert(document.gameplay.markers,marker)
end
local function make(goals,composition,outcome,rules,roster)
 local mode=Data.copy(builtin)
 mode.goalComposition,mode.goalOutcome=composition or "ALL",outcome or "ByScope"
 mode.objectiveRequirements,mode.goals=Data.copy(requirements),goals
 for key,value in rules or {} do mode.rules[key]=value end
 mode.formats={"three_vs_three"}
 mode=registry:normalize(mode)
 local match=Match.new({id="phase_seven",classification="EditorTest",world={version="v1",document=document},
  mode=mode,rules=mode.rules,teams={alpha=3,bravo=3},participants=roster or participants,objectives=bindings},
  runtime,{cleanup=function()end})
 assert(match:start() and match:step(3) and match.state=="Active")
 local serial=0
 local function event(kind,id,details)
  return {matchId=match.config.id,run=match.run,round=match.round,kind=kind,participant=id,details=details}
 end
 local function cross(id,...)
  serial+=1
  local entry=event("CheckpointCrossed",id,{checkpoints={...},contact=serial})
  assert(match:emit(entry))
  return entry
 end
 return match,cross,event
end

-- A. Ordered, independent, and repeatable.
do
 local match,cross,event=make({checkpoint({repetition="Restartable",points=1})})
 cross("pilot","b");cross("pilot","a","b")
 assert(match.individualScores.pilot==0)
 cross("wing","b")
 local delivered=cross("pilot","b")
 assert(match.individualScores.pilot==1 and match.individualScores.wing==0)
 match:emit(delivered);cross("pilot","b");cross("pilot","a");cross("pilot","b")
 assert(match.individualScores.pilot==2)
 cross("wing","a")
 match:emit(event("TankDestroyed","wing",{cause="Environmental"}))
 cross("wing","b")
 assert(match.individualScores.wing==0)
 cross("wing","a")
 match:emit(event("TankRespawned","wing",{}))
 cross("wing","b")
 assert(match.individualScores.wing==0)
 assert(match:cancel("test") and match.goals==nil)
 assert(match:restart() and match:step(3) and match.individualScores.pilot==0)
 cross("pilot","b")
 assert(match.individualScores.pilot==0 and not match:emit(delivered))
end
do
 local match,cross=make({checkpoint({direction="Reverse",points=1})})
 cross("pilot","a");cross("pilot","b");cross("pilot","a")
 assert(match.individualScores.pilot==1)
end

-- Each driver earns team points by alternating endpoints independently.
do
 local match,cross=make({checkpoint({repetition="Alternating",direction="Both",points=1,attribution="Team",completeGoal=false})})
 cross("pilot","a");cross("wing","b");cross("rear","a")
 assert(match.scores.alpha==0)
 cross("pilot","b");cross("pilot","b");cross("rear","b");cross("wing","a")
 assert(match.scores.alpha==3,"Each teammate scores independently, once per crossing")
 cross("rear","a");cross("wing","a");cross("pilot","a")
 assert(match.scores.alpha==5,"Each scored endpoint starts only that driver's return leg")
end

-- B. A surviving fall credits the opposing team, invalidates the attempt,
-- and suppresses environmental destruction credit for the same deployment.
do
 local match,cross,event=make({checkpoint({repetition="Restartable",points=1}),ravine({
  points=2,resetCheckpoint=true,suppressEnvironmentalCredit=true,checkpointRequired=true,repeatPolicy="OnceDeployment"})})
 cross("pilot","a")
 local fall=event("ZoneEntered","pilot",{goal="fall",contact=1,deployment=1})
 match:emit(fall);match:emit(fall)
 cross("pilot","b")
 assert(match.scores.bravo==2 and match.individualScores.pilot==0)
 assert(match.contextValue.environmentalCreditSuppressed("pilot",1))
 assert(not match.contextValue.environmentalCreditSuppressed("pilot",2))
 cross("pilot","a")
 match:emit(event("ZoneEntered","pilot",{goal="fall",contact=2,deployment=1}))
 assert(match.scores.bravo==2)
 match:emit(event("ZoneEntered","pilot",{goal="fall",contact=3,deployment=2}))
 assert(match.scores.bravo==4)
end

do
 local points=goal("destruction_points","DestructionPoints","EachTeam",{})
 local zone=ravine({points=2,suppressEnvironmentalCredit=true})
 local match,_,event=make({points,zone},nil,nil,{environmentKills=true,environmentLastAttacker=true,environmentPoints=5,spawnProtection=0})
 match:emitBatch({
  event("TankDamaged","pilot",{life=1,attacker="defender",damage=10,cause="Weapon"}),
  event("ZoneEntered","pilot",{goal="fall",contact=1,deployment=1}),
  event("TankDestroyed","pilot",{life=1,cause="Environment",source="Deep water"}),
 })
 assert(match.scores.bravo==2 and match.contextValue.state.participants.pilot.stats.environmentalDeaths==1)
 assert(match.contextValue.state.participants.defender.stats.environmentalKills==0)
end

-- C. Distinct occupancy, same-step samples, interruption, and disconnected tanks.
do
 local match=make({ravine({points=1,recipient="EnteringTeam",enteringTeam="TeamA",repeatPolicy="Rearm"})})
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 local tank={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaLife=1,state={health=100}}
 local inside,outside=Vector3.new(0,2,0),Vector3.new(20,2,0)
 sessions:scoringZones(tank,inside,inside,1)
 sessions:flushEvents()
 assert(match.scores.alpha==0,"spawning inside a scoring zone gives no entry credit")
 sessions:scoringZones(tank,inside,outside,2)
 sessions:scoringZones(tank,outside,inside,3)
 sessions:flushEvents()
 assert(match.scores.alpha==1,"after clearing the zone, reentry credits the entering team")
end

do
 local match,_,event=make({holding({duration=1},true)})
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 local tanks={}
 local function place(id,user,x)
  tanks[id]={arenaMatchId=match.config.id,arenaParticipant=id,occupant=user,state={position=Vector3.new(x,1,0),health=100}}
 end
 place("pilot",1,20);place("wing",2,40);place("rear",3,60)
 match:emit(event("OccupancySample",nil,{serial=1,dt=1,time=1,
  zones={x={"pilot"},y={"pilot"},z={"pilot"}},status={pilot={}}}))
 assert(match.state=="Active")
 match.occupancySerial=1
 sessions:occupancy(tanks,.6,1.6);sessions:flushEvents()
 tanks.rear.occupant=nil
 sessions:occupancy(tanks,.6,2.2);sessions:flushEvents()
 assert(match.state=="Active" and match:view(1).goals[1].progress==0 and #match:view(4).goals==0)
 tanks.rear.occupant=3
 sessions:occupancy(tanks,.6,2.8);sessions:flushEvents()
 sessions:occupancy(tanks,.4,3.2);sessions:flushEvents()
 assert(match.results and match.results.winnerTeam=="alpha" and match.goals==nil)
end

for _,policy in {"Pause","Decay"} do
 local match,_,event=make({holding({duration=2,interruption=policy},true)})
 local function sample(serial,dt,occupied)
  match:emit(event("OccupancySample",nil,{serial=serial,dt=dt,time=serial,
   zones={x={"pilot"},y={"wing"},z=if occupied then {"rear"} else {}},status={pilot={},wing={},rear={}}}))
 end
 sample(1,1,true)
 sample(1,1,true)
 sample(2,.5,false)
 local expected=if policy=="Pause" then 1 else .5
 assert(match:view(1).goals[1].progress==expected)
 sample(3,2-expected,true)
 assert(match.results.winnerTeam=="alpha")
end

-- D. Different objectives and winners, with score and completion in one batch.
do
 local match,cross,event=make({checkpoint({points=1,attribution="Team"},true,"TeamA"),
  ravine({points=2},false),goal("defend","ReachScore","TeamB",{target=2},nil,true)},"ANY")
 cross("pilot","a")
 match:emitBatch({event("ZoneEntered","pilot",{goal="fall",contact=1,deployment=1})})
 assert(match.results and match.results.winnerTeam=="bravo" and match.results.scores.bravo==2)
 assert(#match:view(4).results.goals==1)
end

do
 local defeat=ravine({points=0},true)
 defeat.finishOutcome="Defeat"
 local match,_,event=make({defeat})
 match:emit(event("ZoneEntered","pilot",{goal="fall",contact=1,deployment=1}))
 assert(match.results and match.results.winnerTeam=="bravo" and match.results.success==false)
end
do
 local match,cross=make({checkpoint({progressScope="Shared",points=1,attribution="Team"},true,"TeamA")})
 cross("pilot","a");cross("wing","b")
 assert(match.results and match.results.winnerTeam=="alpha" and match.results.scores.alpha==1)
end

-- E. The second cooperative task is locked until its checkpoint prerequisite.
do
 local match,cross,event=make({checkpoint({points=0},true,"TeamA"),holding({duration=0},true,{"crossing"})},"SEQUENTIAL","SharedMission")
 local function sample(serial)
  match:emit(event("OccupancySample",nil,{serial=serial,dt=.1,time=serial,
   zones={x={"pilot"},y={"wing"},z={"rear"}},status={pilot={},wing={},rear={}}}))
 end
 sample(1)
 assert(match.state=="Active" and match:view(1).goals[2].locked)
 cross("pilot","a");cross("pilot","b")
 sample(2)
 assert(match.results and match.results.success)
end

do
 local match=make({holding({duration=0},true)})
 local mode=Data.copy(match.config.mode)
 mode.objectiveRequirements={requirements[3]}
 local world={document=Data.copy(document),metadata={enabled=true,usages={"Arena"},formats={"three_vs_three"},
  capabilities={},markers={},modeRules={},objectiveBindings={[mode.id]={pads={"x","y","z"}}}}}
 local function issues()
  return table.concat(Compatibility.evaluate(registry,mode,"world",world,"three_vs_three",{editorTest=true}).issues," ")
 end
 assert(not issues():find("overlap"))
 world.document.gameplay.markers[5].position=world.document.gameplay.markers[4].position
 assert(issues():find("overlapping occupancy"))
 table.remove(world.document.gameplay.markers,6)
 assert(issues():find("missing or incompatible target (z)",1,true))
 assert(match.config.world.document.gameplay.markers[5].position[1]==40 and match.config.objectives.pads[3]=="z")
end

print("Arena Phase 7A checkpoint, ravine, occupancy, asymmetric and sequential fixtures passed")

do
 local hold=holding({condition="Any",duration=2,points=3,allowBots=true,repeatPolicy="Rearm"},false)
 hold.scope="EachTeam"
 local roster=Data.copy(participants)
 roster[2].kind="Bunny";roster[2].userId=nil
 local match,_,event=make({hold},nil,nil,{scoreLimit=12},roster)
 local view=require("ArenaMatchView")
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 local pilot={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaTeam="alpha",occupant=1,state={health=100}}
 assert(sessions:objectiveDirection(pilot).x==20,"eligible drivers get the active occupancy target")
 local clock,last=0,0
 local function sample(serial,dt,alpha,bravo,dead)
  if serial>last then clock+=dt;last=serial end
  local members=if alpha then {"pilot","wing"} else {}
  if bravo then table.insert(members,"defender") end
  match:emit(event("OccupancySample",nil,{serial=serial,dt=dt,time=clock,zones={x=members,y={},z={}},
   status={pilot={team="alpha",kind="Player",dead=dead},wing={team="alpha",kind="Bunny",dead=dead},
    defender={team="bravo",kind="Player"}}}))
 end
 sample(1,1,true,false)
 sample(2,1,true,false)
 sample(2,1,true,false)
 sample(3,2,true,false)
 assert(match.scores.alpha==6 and match.scores.bravo==0,"continuous occupancy scores once per interval across two friendly tanks")
 sample(4,1,true,true)
 local clocks=match:view(1).controlClocks.hold.teams
 assert(clocks.alpha.time==4 and clocks.bravo.time==0 and clocks.alpha.contested and clocks.bravo.contested)
 assert(view.controlText(match:view(1)):find("Contested",1,true),"contested state is displayed independently of score")
 sample(5,1,true,true,true)
 sample(6,1,false,true)
 assert(match.scores.bravo==3 and match:view(4).controlClocks.hold.teams.alpha.time==4,"destroyed occupants yield control with independent retained clocks")
 sample(7,2,true,false)
 sample(8,2,true,false)
 assert(match.state=="Results" and match.scores.alpha==12 and match.results.winnerTeam=="alpha","recurring points respect the match score limit")
 assert(not sessions:objectiveDirection(pilot),"terminal gameplay clears direction")
 assert(match:restart() and match:step(3))
 assert(match:view(1).controlClocks.hold.teams.alpha.time==0 and match.scores.alpha==0,"restart clears match control clocks and awards")
end

do
 local match,cross=make({checkpoint({repetition="Single",points=1})})
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 local tank={arenaMatchId=match.config.id,arenaParticipant="pilot",arenaTeam="alpha",occupant=1,state={health=100}}
 assert(sessions:objectiveDirection(tank).x==-30)
 cross("pilot","a")
 assert(sessions:objectiveDirection(tank).x==-10,"direction changes after the next valid crossing")
 local dead=table.clone(tank);dead.state={health=0}
 assert(not sessions:objectiveDirection(dead))
 assert(sessions:objectiveDirection(tank).x==-10,"replacement tank resolves the current objective")
 cross("pilot","b")
 assert(not sessions:objectiveDirection(tank),"finished one-time route clears direction")
end


do
 local hold=holding({condition="Any",duration=1,points=2,repeatPolicy="Single"},false)
 local match,_,event=make({hold})
 for serial=1,3 do
  match:emit(event("OccupancySample",nil,{serial=serial,dt=1,time=serial,zones={x={"pilot"}},status={pilot={}}}))
 end
 assert(match.scores.alpha==2 and match:view(1).controlClocks.hold.teams.alpha.time==3,
  "a one-time award retains a live control clock without awarding extra points")
end
