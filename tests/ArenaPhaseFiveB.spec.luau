local Data=require("ArenaData")
local Registry=require("ArenaRegistry")
local Goals=require("ArenaGoals")
local Formats=require("ArenaFormats")
local Match=require("ArenaMatch")
local Compatibility=require("ArenaCompatibility")
local Records=require("ArenaRecords")
local Objectives=require("ArenaObjectives")
local Metadata=require("ArenaWorldMetadata")
local State=require("WorldEditorState")
local Markers=require("GameplayMarkers")
local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Editor=require("ArenaEditorService")
local Setup=require("ArenaMatchSetup")
local Host=require("ArenaEditorHost")
local Sessions=require("ArenaTestSessions")

Goals.register("FixtureObjective",{
 name="Test objective",parameters={},objectives={capabilities={"Destructible"},min=0,max=1},
 evaluate=function() end,
 event=function(ctx,goal,state,event,subject)
  if event.kind~="ObjectiveCompleted" or event.details.goal~=goal.id then return end
  local targets=ctx.config.objectives and ctx.config.objectives[(goal.objectives or {})[1]]
  if targets and not table.find(targets,event.details.target) then return end
  if subject.kind=="Team" and subject.id~=event.details.team then return end
  if subject.kind=="Participant" and subject.id~=event.participant then return end
  state.progress+=1
  state.status=if event.details.failed then "Failed" else "Complete"
 end,
})
local registry=Registry.new()
registry:register("exercise",1,{
 rules={},formats={one_vs_one={teams={alpha=1,bravo=1}}},
 formatLimits={perTeam=5,total=8,individual=6},goalHandlers={"FixtureObjective","ReachScore","DestroyTargets"},
})
registry:registerRuntime("exercise",1,{evaluate=function()end})
local function mode(id)
 return {id=id,schemaVersion=1,name="Exercise",description="",instructions="",enabled=true,implementation="exercise",
  implementationVersion=1,formats={"one_vs_one"},selection={policy="AnyCompatibleWorld"}}
end
local asym={teamSizes={1,3}}
local individual={teamSizes={},minPlayers=1,maxPlayers=2}
local authored=mode("exercise")
authored.formats={"one_vs_one",asym,{teamSizes={3,1}},individual}
assert(registry:normalize(authored).formats[2].teamSizes[2]==3)
assert(Formats.id(asym)~=Formats.id(authored.formats[3]))
assert(not pcall(Formats.resolve,{teamSizes={5,5}},registry:get("exercise",1)))
assert(not pcall(Formats.resolve,{teamSizes={},minPlayers=0,maxPlayers=1},registry:get("exercise",1)))
local repeated=Data.copy(authored);table.insert(repeated.formats,{teamSizes={1,1}})
assert(not pcall(registry.normalize,registry,repeated))

local world={id="world",name="Course",objects={},spawns={},settings={width=200,depth=200},gameplay={}}
local serial=0
local function nextId() serial+=1;return "version_"..serial end
local catalog=Catalog.new(Catalog.memory(),nextId)
local function allow(actor,action)
 return actor==42 or action=="readDraft"
end
local service=Service.new({authorizePrivate=function() return true end,catalog=catalog,authorize=allow,registry=registry,loadWorld=function() return Data.copy(world) end,filterText=function(_,value)return value end})
local editor=Editor.new({authorize=allow,allocateModeIds=true,newModeId=nextId,service=function()return service end,
 listWorlds=function()return {}end,isPresent=function()return true end})
local function save(input,revision,actor)
 return editor:request({UserId=actor or 42},"ArenaSaveMode",{mode=input,revision=revision})
end
local first=assert(save(mode(""),0).draft)
local duplicate=Data.copy(first.value);duplicate.id="";duplicate.name="Duplicate"
local second=assert(save(duplicate,0).draft)
assert(first.value.id~=second.value.id and first.value.name=="Exercise")
assert(not save(mode("manual"),0).ok and not save(mode(""),0,23).ok)
local edited=Data.copy(first.value);edited.name="Renamed"
assert(save(edited,1).draft.value.id==first.value.id)
assert(service:saveModeDraft(42,mode("legacy"),0).value.id=="legacy")
local assigned=mode("assigned")
assigned.selection={policy="AssignedWorldsOnly",worldIds={"world","course"}}
local metadata={schemaVersion=1,enabled=true,usages={"Arena"},formats={"one_vs_one",Formats.id(individual)},capabilities={},markers={},modeRules={}}
local function evaluate(definition,id,format,options)
 return Compatibility.evaluate(registry,definition,id,{document=world,metadata=metadata},format,options)
end
assert(evaluate(assigned,"world","one_vs_one").eligible and evaluate(assigned,"course","one_vs_one").eligible)
assert(not evaluate(assigned,"private","one_vs_one").eligible)
assert(evaluate(assigned,"private","one_vs_one",{private=true}).eligible)
assigned.selection={policy="RequiredWorld",worldId="world"}
assert(not evaluate(assigned,"world","one_vs_one",{private=true}).eligible)
assert(evaluate(assigned,"world","one_vs_one",{editorTest=true}).eligible)
assert(not evaluate(authored,"world",Formats.id(individual)).eligible)
world.gameplay.markers={Markers.new("IndividualSpawn","spawn_a",-45,0),Markers.new("IndividualSpawn","spawn_b",45,0)}
assert(evaluate(authored,"world",Formats.id(individual)).eligible)
local individualDraft=service:saveModeDraft(42,authored,0)
local options={
 validateWorld=function(document) return document end,ownsSource=function() return false end,
 checkDeployment=Host.checkDeployment,authorizeParticipant=function(owner,user) return owner==user end,
 resolveTank=function() return {name="Stock"} end,newId=nextId,
}
local input={document=world,mode={id=authored.id,draftRevision=individualDraft.revision},format=Formats.id(individual),
 participants={{id="pilot",kind="Player",userId=42},{id="stationary",kind="Stationary"}}}
local playable=Setup.options(service,options,42,true,input)[1]
assert(playable.formats[input.format].eligible and playable.formats[input.format].maxPlayers==2)
local configured=Setup.editor(service,options,42,true,input)
assert(next(configured.teams)==nil and configured.participants[1].team==nil)
input.participants[1].team="alpha"
assert(not pcall(Setup.editor,service,options,42,true,input))

local function goal(id,scope,dependsOn)
 return {id=id,name=id,description="",kind="FixtureObjective",scope=scope,endsMatch=true,dependsOn=dependsOn}
end
local mission=mode("mission")
mission.teamRelationship="Allied";mission.goalOutcome="SharedMission";mission.goalComposition="ALL"
mission.goals={goal("tower","TeamA"),goal("bridge","TeamB"),goal("extract","EachTeam",{"tower","bridge"})}
local unknown=Data.copy(mission);unknown.goals[1].kind="Unsupported"
assert(not pcall(registry.normalize,registry,unknown))
local reversed=Data.copy(mission);reversed.goals[1].dependsOn={"extract"}
assert(not pcall(registry.normalize,registry,reversed))
local function create(definition,slots,teams,id,bindings)
 local snapshot=registry:normalize(definition)
 local match=Match.new({id=id,classification="EditorTest",world={version="snapshot",document=world},mode=snapshot,rules={},teams=teams,
  minPlayers=1,maxPlayers=2,participants=slots,objectives=bindings},assert(registry:runtime("exercise",1)),{cleanup=function()end})
 assert(match:start() and match:step(0) and match.state=="Active")
 return match
end
local function event(match,id,team,participant,failed)
 return {matchId=match.config.id,run=match.run,round=match.round,kind="ObjectiveCompleted",participant=participant,
  details={goal=id,team=team,failed=failed}}
end
local slots={
 {id="first",kind="Stationary",team="alpha",tank={}},
 {id="second",kind="Stationary",team="bravo",tank={}},
}
local cooperative=create(mission,slots,{alpha=1,bravo=1},"mission_run")
assert(cooperative.contextValue.relationship("alpha","bravo")=="Allied")
local sessions=Sessions.new({})
sessions.matches.mission_run=cooperative
local ally={arenaMatchId="mission_run",arenaTeam="alpha"}
local teammate={arenaMatchId="mission_run",arenaTeam="bravo"}
assert(sessions:affiliation(ally,teammate)=="teammate" and sessions:affiliation(ally,{})=="neutral")
assert(not sessions:combat({matchId="mission_run",participant="first"},{arenaMatchId="mission_run",arenaParticipant="second"}))

cooperative:emit(event(cooperative,"extract","alpha"))
cooperative:emitBatch({event(cooperative,"tower","alpha"),event(cooperative,"bridge","bravo")})
assert(cooperative.state=="Active")
cooperative:emitBatch({event(cooperative,"extract","alpha"),event(cooperative,"extract","bravo")})
assert(cooperative.results.success==true and not cooperative.results.winnerTeam)
assert(cooperative:restart() and cooperative:step(0))
assert(cooperative:view().goals[1].progress==0)
cooperative:emit(event(cooperative,"bridge","bravo",nil,true))
assert(cooperative.results.success==false and not cooperative.results.winnerTeam)
local solo=mode("solo")
solo.formats={individual};solo.goals={goal("finish","EachParticipant")}
local race=create(solo,{{id="first",kind="Stationary",tank={}},{id="second",kind="Stationary",tank={}}},{},"race")
race:emitBatch({event(race,"finish",nil,"first"),event(race,"finish",nil,"second")})
assert(race.results.draw and not race.results.winnerParticipant)

local sequential=Data.copy(mission)
sequential.goalComposition="SEQUENTIAL";sequential.goals[3].dependsOn=nil
local orderedRun=create(sequential,slots,{alpha=1,bravo=1},"ordered")
orderedRun:emitBatch({event(orderedRun,"bridge","bravo"),event(orderedRun,"tower","alpha")})
assert(orderedRun:view().goals[2].status=="Active")
orderedRun:emitBatch({event(orderedRun,"bridge","bravo"),event(orderedRun,"extract","alpha"),event(orderedRun,"extract","bravo")})
assert(orderedRun.results.success==true)
local any=Data.copy(mission)
any.goalComposition="ANY"
local anyRun=create(any,slots,{alpha=1,bravo=1},"any_goal")
anyRun:emit(event(anyRun,"bridge","bravo"))
assert(anyRun.results.success==true)

local state=State.new(world)
local asset={id="builtin.block",model="/Block",solid=true,destructible=true}
local tower=state:add(asset,{0,0,0})
state:find(tower).name="North Tower"
local wall=state:add(asset,{10,0,0})
state:find(wall).destructible=false
local requirements={{id="tower",name="Tower",capability="Destructible",cardinality="One"}}
mission.objectiveRequirements=requirements
mission.goals[1].objectives={"tower"}
local bindings={tower={tower}}
local issues={}
assert(Objectives.validate(requirements,bindings,Objectives.candidates(state.document,mission.id),issues).tower[1]==tower and #issues==0)
state:find(tower).name="Renamed Tower"
assert(Objectives.candidates(state.document,mission.id)[tower].name=="Renamed Tower")
state:select(tower);state:duplicate(true)
local newId=next(state.selection);assert(newId~=tower)
state:select(tower);state:delete()
local reloaded=State.new(state.document)
assert(reloaded:add(asset,{20,0,0})~=tower)
Objectives.validate(requirements,bindings,Objectives.candidates(state.document,mission.id),issues)
assert(#issues==1 and issues[1]:find("missing or incompatible",1,true))
metadata.objectiveBindings={mission=bindings}
assert(Metadata.normalize(metadata,state.document).objectiveBindings.mission.tower[1]==tower)
local ordered={{id="course",name="Course",capability="Checkpoint",cardinality="Ordered",minimum=2}}
local checkpoints={a={group="run",sequence=1,capability="Checkpoint"},b={group="run",sequence=2,capability="Checkpoint"}}
issues={}
Objectives.validate(ordered,{course={"a","b"}},checkpoints,issues);assert(#issues==0)
Objectives.validate(ordered,{course={"b","a"}},checkpoints,issues);assert(#issues>0)

local destruction=mode("destruction")
destruction.objectiveRequirements={{id="bridges",name="Bridges",capability="Destructible",cardinality="Many",minimum=2}}
destruction.goals={{id="destroy",name="Destroy bridges",kind="DestroyTargets",description="",scope="TeamA",endsMatch=true,
 parameters={points=2},objectives={"bridges"}}}
local demolition=create(destruction,slots,{alpha=1,bravo=1},"destruction",{bridges={tower,newId}})
local function assetHit(participant,id)
 return {matchId=demolition.config.id,run=demolition.run,round=demolition.round,kind="AssetDestroyed",
  participant=participant,details={assetId=id}}
end
demolition:emitBatch({assetHit("second",tower),assetHit("first",tower),assetHit("first",tower)})
assert(demolition.state=="Active" and demolition:view().scores.alpha==2)
demolition:emit(assetHit("first",newId))
assert(demolition.results.winnerTeam=="alpha" and demolition.results.scores.alpha==4)

local publishedDefinition=Data.copy(mission)
publishedDefinition.enabled=true
local chosenWorld=Data.copy(state.document)
world=chosenWorld
local worldState=State.new(world)
local stable=worldState:add(asset,{40,0,0})
world=worldState.document
metadata.formats={"one_vs_one"}
metadata.objectiveBindings.mission.tower={stable}
local draftMode=service:saveModeDraft(42,publishedDefinition,0)
local modePointer=service:publish(42,"mode",publishedDefinition.id,draftMode.revision,0)
local savedWorld=service:saveWorldDraft(42,"published_world",{owner=42,id="world",revision=1},metadata,0)
local worldPointer=service:publish(42,"world","published_world",savedWorld.revision,0)
local snapshot=service:getPublished("world","published_world",worldPointer.version)
assert(snapshot.value.metadata.objectiveBindings.mission.tower[1]==stable)
local rotation=service:rotation("one_vs_one")
assert(#rotation==1 and rotation[1].automaticWorld.id=="published_world")
local private=assert(service:preparePrivateWorld(42,{matchId="private_match",participants={42,43},expiresAt=os.time()+7200,
 worldId="world",worldRevision=1,metadata=metadata,modeId="mission",modeVersion=modePointer.version,format="one_vs_one"}))
worldState:select(stable);worldState:delete();world=worldState.document
local pinned=assert(service:resolveWorld(43,private))
assert(pinned.objectives.tower[1]==stable and not pinned.rewardsEligible and not service:resolveWorld(44,private))
assert(service:getPublished("world","published_world",worldPointer.version).value.metadata.objectiveBindings.mission.tower[1]==stable)

local records={classification="Competitive",mode={id="mode",competitiveRecords={personalBest=true,leaderboard=false,metric="HighestScore"}},
 modeVersion="v2",world={version="w3"},format="one_vs_one",officialRecords={unmodified=true,worldId="course",ruleset="stock"}}
local result={scores={alpha=1}}
assert(Records.result(records,result).identity.worldVersion=="w3")
records.mode.competitiveRecords.metric="FastestCompletion"
assert(not Records.result(records,result).eligible)
result.performance={FastestCompletion={pilot=17.4,invalid=-1}}
assert(Records.result(records,result).values.pilot==17.4 and Records.result(records,result).values.invalid==nil)
records.officialRecords.unmodified=false
assert(not Records.result(records,result).eligible)
records.classification="Private";records.officialRecords.unmodified=true
assert(not Records.result(records,result).eligible)
print("Arena Phase 5B identity, formats, cooperative goals, objective bindings and record metadata passed")
