local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Examples=require("ArenaExamples")
local Compatibility=require("ArenaCompatibility")
local Document=require("WorldEditorDocument")
local Setup=require("ArenaMatchSetup")
local Match=require("ArenaMatch")
local Sessions=require("ArenaTestSessions")
local Checkpoints=require("ArenaCheckpoints")
local Read=require("BWSelfState")
local Value=require("BWValue")
local registry=Definitions.new()
local runtime=registry:runtime("team_deathmatch",1)
local function fixture(index,options,team,alternateRecovery)
 local catalog=Document.catalog({{id="builtin.block",model="Builtin/BW_block",stretchable=true,
  collider={widthFraction=1,heightFraction=1,depthFraction=1}}})
 local worldDocument=Document.export(Data.copy(examples[index]),catalog)
 local mode=Data.copy(Examples.modes[index+2])
 for key,value in options or {} do mode.rules[key]=value end
 if team then
  mode.formats={"one_vs_one"}
  worldDocument.gameplay.markers[1].team="alpha"
  worldDocument.gameplay.markers[2].team="bravo"
 end
 if alternateRecovery then
  local markers=worldDocument.gameplay.markers
  local first, recovery
  for _,marker in markers do
   if marker.id=="gate_1" then first=marker end
   if marker.kind=="RaceRecovery" then recovery=marker end
  end
  first.properties.checkpointGroup="first_stage"
  local alternate=Data.copy(first)
  alternate.id="alternate_gate"
  recovery.properties.checkpointId=alternate.id
  table.insert(markers,alternate)
 end
 mode=registry:normalize(mode)
 local world=Setup.world({}, {validateWorld=function()return worldDocument end},1,{document=worldDocument})
 local checked=Compatibility.evaluate(registry,mode,worldDocument.id,world,if team then "one_vs_one" else "individual_1_2",{editorTest=true})
 assert(checked.eligible,table.concat(checked.issues,"; "))
 local respawns={}
 local match=Match.new({id=mode.id,classification="EditorTest",mode=mode,rules=checked.rules,objectives=checked.objectives,
  world={version="pinned",document=worldDocument},teams=if team then {alpha=1,bravo=1} else {},
  minPlayers=1,maxPlayers=2,participants={
   {id="first",kind="Player",userId=1,team=if team then "alpha" else nil,tank={}},
   {id="second",kind="Player",userId=2,team=if team then "bravo" else nil,tank={}},
  }},runtime,{cleanup=function() end,raceRespawn=function(_,id,checkpoint)
   table.insert(respawns,{id=id,checkpoint=checkpoint})
   return true
  end})
 assert(match:start())
 local serial=0
 local function event(kind,id,details)
  serial+=1
  details.contact=serial
  local envelope={matchId=match.config.id,run=match.run,round=match.round,kind=kind,participant=id,details=details}
  match:emit(envelope)
  return envelope
 end
 local function gate(id,name)
  return event("CheckpointCrossed",id,{checkpoints={name}})
 end
 local function lap(id)
  for _,name in match.race.route do gate(id,name) end
 end
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 return match,gate,lap,sessions,event,respawns,worldDocument
end

do
 local match,gate,lap,sessions,_,_,original=fixture(1,{raceOnEarly="Penalty"})
 local tank={arenaMatchId=match.config.id,arenaParticipant="first"}
 assert(match.state=="Countdown" and not sessions:raceInput(tank,{throttle=1}))
 assert(not sessions:raceInput(tank,{throttle=1}))
 assert(not sessions:raceInfo(tank).authorized)
 assert(match:step(3) and sessions:raceInfo(tank).authorized)
 gate("first","finish_line");gate("first","gate_2")
 assert(match.race.byId.first.progress==0)
 match:step(8);lap("first")
 assert(#match.race.byId.first.laps==1)
 gate("first","finish_line");assert(#match.race.byId.first.laps==1)
 match:step(7);lap("first")
 assert(match.state=="Active" and match.race.byId.first.best==20)
 match:step(20)
 assert(match.results.winnerParticipant=="first" and match.results.race.rows[2].status=="DNF" and match.race==nil)
 local a=match.results.race.rows[1].attempts[1]
 assert(a.raw==15 and a.penalty==5 and a.adjusted==20 and #a.laps==2 and #a.splits==10)
 original.gameplay.markers[3].position[1]=500
 assert(match.config.world.document.gameplay.markers[3].position[1]~=500)
 assert(match:restart() and match:step(3) and match.race.byId.first.progress==0)
end

for _,outcome in {"Best","Combined"} do
 local match,gate,lap,sessions,event,respawns=fixture(2,{raceAttempts=2,raceOutcome=outcome,raceDuration=60,
  raceAttemptDuration=14,raceOnFailure="Recover"})
 match:step(3)
 assert(sessions:raceInfo({arenaMatchId=match.config.id,arenaParticipant="first"}).authorized)
 assert(not sessions:raceInfo({arenaMatchId=match.config.id,arenaParticipant="second"}).authorized)
 match:step(3)
 assert(match.race.byId.first.started==0 and match.race.byId.second.started==3)
 match:connectionChanged("second",false)
 assert(not match.race:authorized("second"))
 match:connectionChanged("second",true)
 assert(match.race:authorized("second") and match.race.byId.second.started==3)
 gate("first","gate_1")
 event("ZoneEntered","first",{goal="race_failure"})
 match:step(.5)
 assert(respawns[1].checkpoint=="gate_1" and match.race.byId.first.progress==1)
 for _,name in {"gate_2","gate_3","finish_line"} do gate("first",name) end
 match:step(1);lap("second")
 assert(match.state=="Active")
 match:step(.5);match:step(3);match:step(2)
 lap("first");match:step(1);lap("second")
 assert(match.state=="Results" and match.results.winnerParticipant=="second")
 local first,second=match.results.race.rows[1],match.results.race.rows[2]
 assert(#first.attempts==2 and #second.attempts==2 and first.adjusted<second.adjusted)
end

do
 local match,_,lap=fixture(1,{raceLaps=1,raceOutcome="FirstTeam",raceFinishPolicy="Immediate"},true)
 match:step(3);match:step(5)
 local events={}
 for index,gate in match.race.route do
  for _,id in {"first","second"} do table.insert(events,{matchId=match.config.id,run=1,round=1,kind="CheckpointCrossed",participant=id,
   details={checkpoints={gate},contact=index}}) end
 end
 match:emitBatch(events)
 assert(match.results.draw and match.results.race.rows[1].place==1 and match.results.race.rows[2].place==1)
end

do
 local match,_,_,sessions,event=fixture(2,{raceCourseInfo="None",raceOnOutside="Disqualify"})
 match:step(3)
 local tank={arenaMatchId=match.config.id,arenaParticipant="first",arenaLife=1,state={health=100}}
 local volume=Checkpoints.compile(match.config)[1]
 local offset=Vector3.new(0,.5,0)
 sessions:checkpoints(tank,volume.center-offset-Vector3.new(0,0,30),volume.center-offset+Vector3.new(0,0,30))
 sessions:flushEvents()
 assert(match.race.byId.first.progress==0,"reverse crossing is rejected")
 tank.arenaCheckpointPosition=nil
 sessions:checkpoints(tank,volume.center-offset+Vector3.new(0,0,30),volume.center-offset-Vector3.new(0,0,30))
 sessions:flushEvents()
 assert(match.race.byId.first.progress==1,"a swept forward pass counts at speed")
 local info=sessions:raceInfo(tank)
 assert(info.authorized and not info.route and not info.next_checkpoint)
 tank.state.position=Vector3.zero
 tank.raceInfo=info
 local api=Read.read("get_race_state",tank.state,nil,0,{getOwnTank=function()return tank end})
 assert(api.authorized and api.next_checkpoint==Value.Null and api.route==Value.Null)
 event("CheckpointProgressReset","first",{reason="Outside"})
 assert(match.race.byId.first.status=="Disqualified")
end

do
 local match,_,lap=fixture(2,{raceAttempts=2,raceDuration=20,raceAttemptDuration=20})
 match:step(3);match:step(6);lap("first")
 assert(match.race.byId.first.status=="Between attempts")
 local outcome=match.race:outcome(20,match.contextValue)
 assert(outcome and #outcome.result.race.rows[1].attempts==1)
end

do
 local match,gate,_,_,event,respawns=fixture(2,{raceOnFailure="Recover"},false,true)
 match:step(3)
 gate("first","group:first_stage")
 event("ZoneEntered","first",{goal="race_failure"})
 match:step(.5)
 assert(respawns[1].checkpoint=="group:first_stage","an alternate gate can supply recovery for its bound stage")
end

do
 local _,_,_,_,_,_,document=fixture(1)
 local mode=registry:normalize(Data.copy(Examples.modes[3]))
 local first,second
 for _,marker in document.gameplay.markers do
  if marker.id=="gate_1" then first=marker end
  if marker.id=="gate_2" then second=marker end
 end
 local before=second.position
 second.position=Data.copy(first.position)
 local world=Setup.world({}, {validateWorld=function()return document end},1,{document=document})
 local report=Compatibility.evaluate(registry,mode,document.id,world,"individual_1_2",{editorTest=true})
 local overlap
 for _,issue in report.diagnostics do
  if issue.code=="overlap" and issue.entity==second.id and issue.other==first.id then overlap=issue end
 end
 assert(not report.eligible and overlap,"the launch validator identifies both overlapping course gates")
 second.position=before
 assert(Compatibility.evaluate(registry,mode,document.id,world,"individual_1_2",{editorTest=true}).eligible,
  "separating the named gates clears their launch validation issue")
end

do
 local match,_,_,_,_,_,document=fixture(1)
 local Host=require("ArenaEditorHost")
 local Race=require("ArenaRace")
 local first,second=document.gameplay.markers[1],document.gameplay.markers[2]
 first.position[1]=-43
 first.properties.width=32
 first.properties.spacing=20
 table.remove(document.gameplay.markers,2)
 local mode=match.config.mode
 local world=Setup.world({}, {validateWorld=function()return document end},1,{document=document})
 assert(Compatibility.evaluate(registry,mode,document.id,world,"individual_1_2",{editorTest=true}).eligible,
  "one starting line meets race readiness for two racers")
 local config=Data.copy(match.config)
 config.world.document=document
 local race=Race.new(config)
 assert(race.entries[1].startPosition.x==-53 and race.entries[2].startPosition.x==-33,
  "the two racers receive separate side-by-side positions")
 first.properties.width=8
 local single=Race.new(config)
 assert(single.entries[1].startPosition.z==54 and single.entries[2].startPosition.z==74,
  "a narrow starting line wraps overflow behind the first racer")
 first.position[3]=80
 assert(Compatibility.evaluate(registry,mode,document.id,world,"individual_1_2",{editorTest=true,racePlayers=1}).eligible,
  "a solo editor test only needs room for its selected racer")
 local blocked=Compatibility.evaluate(registry,mode,document.id,world,"individual_1_2",{editorTest=true,racePlayers=2})
 assert(not blocked.eligible and blocked.diagnostics[1].slot==2,
  "a row outside the world identifies the generated position that failed")
 first.position[3]=54
 first.properties.width=32
 first.properties.spacing=nil
 local Markers=require("GameplayMarkers")
 local three=Host.racePositions(document,Markers.raceGrid(document,mode.id,{[false]=3}))[false]
 assert(#three==3 and three[1].z==54 and three[2].z==54 and three[3].z==54,
  "a 32-stud line automatically fits three tanks in the front row")
 assert(Host.checkDeployment(world,mode.id,{},nil,3,{raceEnabled=true}),
  "grid validation accepts the same three physical footprints")
 first.properties.width=32
 first.properties.spacing=20
 second.position={-10,0,54}
 table.insert(document.gameplay.markers,second)
 local poses=Host.racePositions(document,Markers.raceGrid(document,mode.id,{[false]=4}))[false]
 assert(poses[1].x==-53 and poses[2].x==-10 and poses[3].x==-33 and poses[4].z>54,
  "assignment alternates across starting lines and fills front rows first")
 config.participants[3]={id="third",kind="Player",userId=3,tank={}}
 config.participants[4]={id="fourth",kind="Player",userId=4,tank={}}
 for index,entry in Race.new(config).entries do
  assert(entry.startPosition.x==poses[index].x and entry.startPosition.z==poses[index].z,
   "race timing and deployment use the same round-robin positions")
 end
end

print("Phase 7C authored circuit and downhill race scenarios passed")

-- The same own-slot API is callable in preview and pinned matches. Geometry
-- remains subject to the race's existing reveal policy.
do
 local Sim=require("TankSimulation")
 for _,visibility in {"None","Next","Route"} do
  local match,gate,lap,session=fixture(1,{raceCourseInfo=visibility})
  local tank={arenaMatchId=match.config.id,arenaParticipant="first",occupant=1,state=Sim.new(Vector3.new(0,0,45))}
  local service={getOwnTank=function()return tank,5 end,getGameObjectives=function()return session:gameObjectives(tank)end}
  local function read() return Read.read("get_game_objectives",tank.state,nil,0,service).objectives[1] end
  local objective=read()
  assert(objective.authorized==false and objective.progress==0 and objective.lap==1)
  assert((objective.target==Value.Null)==(visibility=="None"))
  assert((objective.finish~=Value.Null)==(visibility=="Route"))
  if visibility~="None" then
   assert(objective.target.width>0 and objective.target.depth>0 and objective.target.height>0)
   assert(type(objective.target.distance)=="number" and type(objective.target.relative_bearing)=="number")
   assert(table.isfrozen(objective.target.position))
  end
  match:step(3)
  gate("first","gate_1")
  assert(read().authorized and read().progress==1)
  if visibility~="None" then
   assert(read().target.id=="gate_2")
   assert(session:objectiveDirection(tank).x==read().target.position.x)
  else assert(not session:objectiveDirection(tank),"direction obeys hidden race course settings") end
  for _,id in {"gate_2","gate_3","gate_4","finish_line"} do gate("first",id) end
  local nextLap=read()
  assert(nextLap.lap==2 and nextLap.completed_laps==1 and nextLap.progress==0 and nextLap.total_laps==2)
  local empty=Read.read("get_game_objectives",tank.state,nil,0,nil)
  assert(empty.status=="success" and empty.count==0 and #empty.objectives==0)
 end
 local Goals=require("ArenaGoals")
 local ctx={config={rules={},world={document={settings={},gameplay={markers={}}}}}}
 local function objective(id,kind,subject)
  return {goal={id=id,kind="ReachScore",name=id},subject={kind=kind,id=subject},state={status="Active",progress=1}}
 end
 local relevant=Goals.forTank({ctx=ctx,entries={objective("a","Team","alpha"),objective("b","Team","bravo"),
  objective("private","Participant","second"),objective("shared","Everyone")}},"first","alpha",31)
 assert(#relevant==2 and relevant[1].id=="a" and relevant[2].id=="shared")
 print("BW-047 objective progress, assignment and disclosure passed")
end
