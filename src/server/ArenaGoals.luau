local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Rules=require(Shared.ArenaRules)
local Objectives=require(Shared.ArenaObjectives)
local Markers=require(Shared.GameplayMarkers)
local Goals={}
local handlers={}
local scopes={TeamA=true,TeamB=true,EachTeam=true,EachParticipant=true,Everyone=true}

function Goals.register(id,handler)
 assert(Data.id(id) and not handlers[id] and type(handler.evaluate)=="function","Invalid or duplicate goal handler")
 Rules.checkSchema(handler.parameters or {})
 if handler.objectives then
  Data.keys(handler.objectives,{capabilities=true,min=true,max=true,cardinalities=true})
  local minimum,maximum=handler.objectives.min,handler.objectives.max
  assert(Data.finite(minimum) and Data.finite(maximum) and minimum%1==0 and maximum%1==0
   and minimum>=0 and maximum<=32 and minimum<=maximum,"Invalid goal objective bounds")
  for capability in Data.ids(handler.objectives.capabilities,32) do
   assert(Objectives.capabilities[capability],"Unknown goal objective capability")
  end
 end
 handlers[id]=table.freeze(Data.copy(handler))
end

Goals.register("DestructionPoints",{
 name="Tank destruction scoring",
 parameters={},
 evaluate=function() end,
 event=function(ctx,_,state,event,subject)
  if event.kind~="DestructionAttributed" then return end
  local individual=subject.kind=="Participant"
  if (individual and event.participant~=subject.id) or (not individual and event.team~=subject.id) then return end
  local rules=ctx.config.rules
  if event.environmental and not rules.environmentKills then return end
  local delta=if event.friendly then -rules.friendlyPenalty elseif event.environmental then rules.environmentPoints else rules.enemyScore
  local reason=if event.friendly then "Friendly tank destruction" elseif event.environmental then "Environmental tank destruction" else "Enemy tank destruction"
  state.progress+=delta
  ctx.score(subject.id,delta,reason,individual)
  if not individual and event.participant then ctx.score(event.participant,delta,reason,true) end
 end,
})

Goals.register("DestroyEnemyTanks",{
 name="Destroy enemy tanks",
 defaultScope="Everyone",
 parameters={target={kind="integer",label="Tanks to destroy",default=3,min=1,max=10000}},
 evaluate=function() end,
 event=function(_,goal,state,event,subject)
  if event.kind~="DestructionAttributed" or event.friendly then return end
  if subject.kind=="Participant" and event.participant~=subject.id then return end
  if subject.kind=="Team" and event.team~=subject.id then return end
  state.progress+=1
  if state.progress>=goal.parameters.target then state.status="Complete" end
 end,
})

local CheckpointGoal=require(script.Parent.ArenaCheckpointGoal)
local Checkpoints=require(script.Parent.ArenaCheckpoints)
Goals.register("ReachCheckpoints",CheckpointGoal)
Goals.register("ZoneEntryScoring",require(script.Parent.ArenaZoneEntryGoal))
local OccupancyGoal=require(script.Parent.ArenaOccupancyGoal)
Goals.register("ZoneOccupancy",OccupancyGoal)
Goals.register("FinishRace",{
 name="Finish a race attempt",defaultScope="EachParticipant",
 parameters={target={kind="integer",label="Valid attempts required",default=1,min=1,max=10}},
 evaluate=function()end,
 event=function(_,goal,state,event,subject)
  if event.kind~="RaceCompleted" then return end
  if (subject.kind=="Participant" and event.participant~=subject.id) or (subject.kind=="Team" and event.team~=subject.id) then return end
  state.progress+=1
  if state.progress>=goal.parameters.target then state.status="Complete" end
 end,
})

Goals.register("ReachScore",{
 name="Reach a score",
 parameters={target={kind="integer",label="Target score",default=10,min=1,max=10000}},
 evaluate=function(ctx,goal,state,subject)
  local scores=ctx.scores(subject.kind=="Participant")
  if subject.kind=="Everyone" then
   state.progress=0
   for _,value in scores do state.progress+=value end
  else
   state.progress=scores[subject.id] or 0
  end
  if state.progress>=goal.parameters.target then state.status="Complete" end
 end,
})

local function assetTargets(ctx,goal,state)
 if state.targets then return end
 state.targets,state.counted,state.total={},{},0
 for _,requirement in goal.objectives do
  for _,id in (ctx.config.objectives or {})[requirement] or {} do
   if not state.targets[id] then state.targets[id]=true;state.total+=1 end
  end
 end
end

Goals.register("DestroyTargets",{
 name="Bound asset condition",
 parameters={
  points={kind="integer",label="Points per qualifying asset",default=0,min=0,max=100},
  condition={kind="enum",label="Asset condition",default="All",values={"All","Any","Count","Health","Preserve"}},
  count={kind="integer",label="Number of assets to destroy",default=1,min=1,max=512},
  healthPercent={kind="decimal",label="Maximum remaining health (%)",default=25,min=0,max=100},
  preserveSeconds={kind="decimal",label="Seconds all assets must survive",default=60,min=1,max=1800},
  completionPoints={kind="integer",label="Points when the objective completes",default=0,min=0,max=1000},
 },
 objectives={capabilities={"Destructible"},min=1,max=32},
 evaluate=function(ctx,goal,state,subject)
  if goal.parameters.condition~="Preserve" then return end
  assetTargets(ctx,goal,state)
  state.progress=ctx.view().roundTime
  if state.progress>=goal.parameters.preserveSeconds then
   state.status="Complete"
   if subject.id and goal.parameters.completionPoints>0 then
    ctx.score(subject.id,goal.parameters.completionPoints,goal.name,subject.kind=="Participant")
   end
  end
 end,
 event=function(ctx,goal,state,event,subject)
  if event.kind~="AssetDestroyed" and event.kind~="AssetDamaged" then return end
  local details=event.details
  local asset=details and details.assetId
  if not asset then return end
  assetTargets(ctx,goal,state)
  if not state.targets[asset] then return end
  local condition=goal.parameters.condition or "All"
  if condition=="Preserve" then
   if event.kind=="AssetDestroyed" then
    state.status="Failed"
    ctx.note("AssetPreservationFailed",{goal=goal.id,assetId=asset,subject=subject.id})
   end
   return
  end
  if state.counted[asset] then return end
  if condition=="Health" then
   if event.kind~="AssetDamaged" or not details.maxHealth or details.health*100>details.maxHealth*goal.parameters.healthPercent then return end
  elseif event.kind~="AssetDestroyed" then return end
  local credited
  for _,participant in ctx.config.participants do
   if participant.id==event.participant then credited=participant;break end
  end
  if not credited or (subject.kind=="Participant" and credited.id~=subject.id)
   or (subject.kind=="Team" and credited.team~=subject.id) then return end
  state.counted[asset]=true
  state.progress+=1
  ctx.note("ObjectiveAssetCounted",{goal=goal.id,assetId=asset,progress=state.progress,subject=subject.id})
  local scorer=subject.id or credited.team or credited.id
  local individual=subject.kind=="Participant" or credited.team==nil
  if goal.parameters.points>0 then ctx.score(scorer,goal.parameters.points,goal.name,individual) end
  local required=if condition=="All" then state.total elseif condition=="Count" then goal.parameters.count else 1
  if state.progress>=required then
   state.status="Complete"
   local points=goal.parameters.completionPoints or 0
   if points>0 then ctx.score(scorer,points,goal.name,individual) end
  end
 end,
})

function Goals.describe(allowed)
 local result={}
 for _,id in allowed or {} do
  local handler=assert(handlers[id],"Unavailable goal handler")
  result[id]={name=handler.name,defaultScope=handler.defaultScope,parameters=Data.copy(handler.parameters),objectives=Data.copy(handler.objectives)}
 end
 return result
end

function Goals.normalize(mode,descriptor,authored)
 assert(mode.goalOutcome==nil or table.find({"ByScope","SharedMission"},mode.goalOutcome),"Invalid goal outcome")
 local list=mode.goals
 if list==nil then return end
 Data.array(list,math.huge)
 local ids,destruction={},false
 for _,goal in list do
  Data.keys(goal,{id=true,name=true,description=true,kind=true,scope=true,parameters=true,endsMatch=true,finishOutcome=true,dependsOn=true,objectives=true})
  assert(Data.id(goal.id) and not ids[goal.id],"Invalid or duplicate goal identity")
  ids[goal.id]=true
  Data.text(goal.name,100,true);Data.text(goal.description,1000,false)
  assert(scopes[goal.scope] and type(goal.endsMatch)=="boolean","Invalid goal scope or completion behavior")
  assert(goal.finishOutcome==nil or (goal.endsMatch and table.find({"Victory","Defeat"},goal.finishOutcome)),"Invalid finish outcome")
  assert(goal.kind~="ReachCheckpoints" or goal.scope~="Everyone","Use participant or team scope for checkpoint progress")
  local handler=handlers[goal.kind]
  assert(handler and table.find(descriptor.goalHandlers or {},goal.kind),"Goal handler is unavailable: "..goal.name)

  if goal.kind=="DestructionPoints" then
   assert(not destruction and (goal.scope=="EachTeam" or ((authored or not descriptor.defaultDestructionScoring) and goal.scope=="EachParticipant")) and not goal.endsMatch,"Tank destruction scoring must use a supported scoring scope and continue the match")
   destruction=true
  end
  if goal.dependsOn then Data.ids(goal.dependsOn,#list) end
  if goal.objectives then Data.ids(goal.objectives,32) end
  local schema=handler.parameters or {}
  local accepted,parameters
  if goal.kind=="ReachCheckpoints" then accepted,parameters=pcall(CheckpointGoal.resolve,schema,goal.parameters,Rules)
  else accepted,parameters=pcall(Rules.resolve,schema,goal.parameters) end
  if not accepted then
   local id=tostring(parameters):match("Invalid value for ([%w_-]+)")
   local rule=id and schema[id]
   error("Review "..(rule and rule.label or "parameters").." for goal "..goal.name,0)
  end
  if goal.kind=="ReachCheckpoints" then
   assert(parameters.repetition~="Alternating" or parameters.direction=="Both","Alternating checkpoint routes require both directions")
   assert(parameters.completeGoal or not goal.endsMatch,"Enable goal completion before using checkpoint traversal to finish the match")
  end
  if goal.kind=="ZoneEntryScoring" and parameters.recipient=="OpposingTeam" then
   assert(mode.teamRelationship==nil or mode.teamRelationship=="Hostile",
    "Choose an explicit recipient for zone entry scoring when teams are allied or neutral")
  end
  goal.parameters=parameters
 end
 assert(mode.goalComposition==nil or table.find({"ALL","ANY","SEQUENTIAL"},mode.goalComposition),"Invalid goal composition")
 local known={}
 local objectives={}
 for _,item in mode.objectiveRequirements or {} do objectives[item.id]=item end
 for _,goal in list do
  for _,id in goal.dependsOn or {} do
   assert(known[id],"Move the prerequisite before "..goal.name)
  end
  local specification=handlers[goal.kind].objectives
  local count=#(goal.objectives or {})
  assert(count>=(specification and specification.min or 0) and count<=(specification and specification.max or 0),
   "Review the required objective references for goal "..goal.name)
  for _,id in goal.objectives or {} do
   assert(objectives[id] and table.find(specification.capabilities,objectives[id].capability)
    and (not specification.cardinalities or specification.cardinalities[objectives[id].cardinality]),
    "Choose a compatible declared objective for goal "..goal.name)
  end
  known[goal.id]=true
 end
 if mode.goalComposition=="SEQUENTIAL" and mode.goalOutcome~="SharedMission" then
  local scope
  for _,goal in list do
   if not goal.endsMatch then continue end
   assert(not scope or goal.scope==scope,"Sequential finish goals must have the same participant scope")
   scope=goal.scope
  end
 end
end

function Goals.new(ctx,defaultDestructionScoring)
 local definitions=ctx.config.mode.goals
 if definitions==nil and defaultDestructionScoring then
  definitions={{id="destruction_points",kind="DestructionPoints",scope="EachTeam",name="Tank destruction scoring"}}
 end
 local runtime={ctx=ctx,entries={},subjects={},finishes={}}
 local checkpointRoutes,checkpointNames
 local teamOrder=ctx.config.teamOrder
 if not teamOrder then
  teamOrder={}
  for team in ctx.config.teams do table.insert(teamOrder,team) end
  table.sort(teamOrder)
 end
 local function add(goal,kind,id)
  local key=kind..":"..(id or "")
  local subject=runtime.subjects[key] or {kind=kind,id=id,finishes={}}
  runtime.subjects[key]=subject
  local entry={goal=goal,subject=subject,state={progress=0,status="Active"},handler=assert(handlers[goal.kind])}
  if goal.kind=="ReachCheckpoints" then
   checkpointRoutes=checkpointRoutes or Checkpoints.routes(ctx.config)
   checkpointNames=checkpointNames or Checkpoints.names(ctx.config)
   entry.state.routes,entry.state.checkpointNames=checkpointRoutes,checkpointNames
   for _,id in goal.objectives do
    local route=checkpointRoutes[id]
    if route and #route>0 then
     entry.state.nextCheckpoint=CheckpointGoal.nextMarker({progress=0},route,goal.parameters,checkpointNames)
     entry.state.sequence=id
     break
    end
   end
  elseif goal.kind=="ZoneOccupancy" then
   local state=entry.state
   state.zones=OccupancyGoal.zones(ctx.config,goal)
   state.eligible=OccupancyGoal.eligibleParticipants(ctx.config,goal.parameters,subject)
   local total=0
   for _ in state.eligible do total+=1 end
   local minimum=OccupancyGoal.minimum(goal.parameters,state.zones)
   assert(#state.zones>0,goal.name..": bind at least one occupancy zone or checkpoint.")
   assert(total>=minimum,string.format("%s: the assigned roster cannot meet the occupancy requirement. Needs %d eligible participants, has %d. Review the team, occupancy minimum, and whether Bunny tanks count.",
    goal.name,minimum,total))
   state.duration=goal.parameters.duration
   state.requiredZones=#state.zones
   state.requiredParticipants=if goal.parameters.condition=="EveryEligible" then total else minimum
  end
  table.insert(runtime.entries,entry)
  if goal.endsMatch then
   table.insert(subject.finishes,entry)
   table.insert(runtime.finishes,entry)
  end
 end
 for _,definition in definitions or {} do
  local goal=definition
  if goal.kind=="ReachCheckpoints" then
   goal=table.clone(definition)
   goal.parameters=CheckpointGoal.resolve(handlers.ReachCheckpoints.parameters,definition.parameters,Rules)
  end
  local eligibility=goal.kind=="ZoneOccupancy" and goal.parameters.eligibleTeam
  local requiredTeam=if eligibility=="TeamA" then assert(teamOrder[1],"Team A is unavailable")
   elseif eligibility=="TeamB" then assert(teamOrder[2],"Team B is unavailable") else nil
  if goal.scope=="Everyone" then add(goal,"Everyone")
  elseif goal.scope=="EachParticipant" then
   for _,participant in ctx.config.participants do
    if not requiredTeam or participant.team==requiredTeam then add(goal,"Participant",participant.id) end
   end
  elseif goal.scope=="TeamA" then add(goal,"Team",assert(teamOrder[1],"Team A is unavailable"))
  elseif goal.scope=="TeamB" then add(goal,"Team",assert(teamOrder[2],"Team B is unavailable"))
  else
   for _,team in teamOrder do if not requiredTeam or team==requiredTeam then add(goal,"Team",team) end end
  end
 end
 return runtime
end

function Goals.checkOccupancy(config)
 local occupancy={}
 for _,goal in config.mode.goals or {} do
  if goal.kind=="ZoneOccupancy" then table.insert(occupancy,goal) end
 end
 if #occupancy==0 then return true end
 local input=table.clone(config)
 input.mode={goals=occupancy}
 return pcall(Goals.new,{config=input})
end

local function active(runtime,entry)
 local goal=entry.goal
 local repeats=entry.state.status=="Complete" and (
  (goal.kind=="ReachCheckpoints" and goal.parameters.repetition~="Single")
  or (goal.kind=="ZoneOccupancy" and goal.parameters.repeatPolicy=="Rearm")
  or (goal.kind=="ZoneEntryScoring" and (not goal.endsMatch or goal.parameters.repeatPolicy=="Rearm")))
 if entry.state.status~="Active" and not repeats then return false end
 for _,id in entry.goal.dependsOn or {} do
  for _,previous in runtime.entries do
   if previous.goal.id==id and previous.state.status~="Complete" then return false end
  end
 end
 if not entry.goal.endsMatch or runtime.ctx.config.mode.goalComposition~="SEQUENTIAL" then return true end
 local sequence=if runtime.ctx.config.mode.goalOutcome=="SharedMission" then runtime.finishes else entry.subject.finishes
 for _,previous in sequence do
  if previous.goal==entry.goal then return true end
  if previous.state.status~="Complete" then return false end
 end
 return false
end

local occupancyStateFields={"occupied","present","satisfied","contested","hasOccupants","status","progress","controlTime","completions",
 "requiredZones","requiredParticipants","duration"}

function Goals.event(runtime,event,metrics)
 for _,entry in runtime.entries do
  local monitor=event.kind=="OccupancySample" and entry.goal.kind=="ZoneOccupancy" and entry.state.status=="Complete"
  if entry.handler.event and (monitor or active(runtime,entry)) then
   local track=metrics and event.kind=="OccupancySample" and entry.goal.kind=="ZoneOccupancy"
   local before
   local started
   if track then
    before=table.create(#occupancyStateFields)
    for i,name in occupancyStateFields do before[i]=entry.state[name] end
    started=os.clock()
   end
   entry.handler.event(runtime.ctx,entry.goal,entry.state,event,entry.subject,metrics)
   if track then
    metrics.objectiveGoalEvaluations+=1
    metrics.objectiveGoalSeconds+=os.clock()-started
    for i,name in occupancyStateFields do
     if before[i]~=entry.state[name] then
      metrics.objectiveGoalStateChanges+=1
      break
     end
    end
   end
  end
 end
end

-- Each objective merges overlaps only among its own bound checkpoint stages.
-- A participant may have more than one independently assigned route objective.
function Goals.checkpointVolumeGroups(runtime,participant,volumes)
 local team
 for _,slot in runtime.ctx.config.participants do if slot.id==participant then team=slot.team;break end end
 local groups={}
 for _,entry in runtime.entries do
  if entry.goal.kind~="ReachCheckpoints" then continue end
  local subject=entry.subject
  if (subject.kind=="Participant" and subject.id~=participant) or (subject.kind=="Team" and subject.id~=team) then continue end
  local keys={}
  for _,id in entry.goal.objectives do
   for _,key in entry.state.routes[id] or {} do keys[key]=true end
  end
  local group={goal=entry.goal.id,volumes={}}
  for _,volume in volumes do
   if keys[volume.key or volume.id] then table.insert(group.volumes,volume) end
  end
  if #group.volumes>0 then table.insert(groups,group) end
 end
 return groups
end

function Goals.checkpointAttempt(runtime,participant)
 local current
 local team
 for _,slot in runtime.ctx.config.participants do if slot.id==participant then team=slot.team;break end end
 for _,entry in runtime.entries do
  if entry.goal.kind~="ReachCheckpoints" or not active(runtime,entry) then continue end
  local subject=entry.subject
  if (subject.kind=="Participant" and subject.id~=participant) or (subject.kind=="Team" and subject.id~=team) then continue end
  local state=if entry.state.runners then entry.state.runners[participant] else entry.state
  for _,attempt in (state and state.attempts) or {} do
   if attempt.identity and (not current or attempt.identity>current) then current=attempt.identity end
  end
 end
 return current
end

function Goals.tick(runtime,dt)
 for _,entry in runtime.entries do
  if entry.handler.tick and active(runtime,entry) then entry.handler.tick(runtime.ctx,entry.goal,entry.state,dt,entry.subject) end
 end
end

function Goals.evaluate(runtime)
 for _,entry in runtime.entries do
  local enabled=active(runtime,entry)
  if #(entry.goal.dependsOn or {})>0 and entry.prerequisitesOpen~=enabled and entry.state.status=="Active" then
   entry.prerequisitesOpen=enabled
   runtime.ctx.note("ObjectivePrerequisites",{goal=entry.goal.id,subject=entry.subject.id,open=enabled})
  end
  if enabled then
   entry.handler.evaluate(runtime.ctx,entry.goal,entry.state,entry.subject)
  elseif entry.state.status=="Active" then
   for _,id in entry.goal.dependsOn or {} do
    for _,previous in runtime.entries do
     if previous.goal.id==id and previous.state.status=="Failed" then entry.state.status="Failed" end
    end
   end
  end
 end
 local defeats={}
 for _,entry in runtime.finishes do
  if entry.state.status=="Complete" and entry.goal.finishOutcome=="Defeat" then defeats[entry.subject]=true end
 end
 if next(defeats) then
  if runtime.ctx.config.mode.goalOutcome=="SharedMission" or defeats[runtime.subjects["Everyone:"]] then
   return {kind="Match",result={reason="Defeat objective completed",success=false}}
  end
  local remaining={}
  for team in runtime.ctx.config.teams do
   if not defeats[runtime.subjects["Team:"..team]] then table.insert(remaining,team) end
  end
  local survivors={}
  if next(runtime.ctx.config.teams)==nil then
   for _,participant in runtime.ctx.config.participants do
    if not defeats[runtime.subjects["Participant:"..participant.id]] then table.insert(survivors,participant.id) end
   end
  end
  return {kind="Match",result={reason="Defeat objective completed",success=false,
   winnerTeam=if #remaining==1 then remaining[1] else nil,winnerParticipant=if #survivors==1 then survivors[1] else nil}}
 end
 if runtime.ctx.config.mode.goalOutcome=="SharedMission" and #runtime.finishes>0 then
  local completed,failed=0,0
  for _,entry in runtime.finishes do
   if entry.state.status=="Complete" then completed+=1 end
   if entry.state.status=="Failed" then failed+=1 end
  end
  local any=runtime.ctx.config.mode.goalComposition=="ANY"
  if (any and completed>0) or completed==#runtime.finishes then
   return {kind="Match",result={reason="Mission accomplished",success=true}}
  end
  if (not any and failed>0) or failed==#runtime.finishes then
   return {kind="Match",result={reason="Mission failed",success=false}}
  end
  return nil
 end
 local winners={}
 for _,subject in runtime.subjects do
  local required=#subject.finishes
  if required==0 then continue end
  local completed=0
  for _,entry in subject.finishes do if entry.state.status=="Complete" then completed+=1 end end
  if completed==(if runtime.ctx.config.mode.goalComposition=="ANY" then 1 else required)
   or (runtime.ctx.config.mode.goalComposition=="ANY" and completed>0) then
   table.insert(winners,subject)
  end
 end
 if #winners==0 then return nil end
 local winner=winners[1]
 return {kind="Match",result={reason="Goals completed",draw=if #winners>1 then true else nil,
  winnerTeam=if #winners==1 and winner.kind=="Team" then winner.id else nil,
  winnerParticipant=if #winners==1 and winner.kind=="Participant" then winner.id else nil,
  success=if #winners==1 and winner.kind=="Everyone" then true else nil}}
end

function Goals.forTank(runtime,participant,team,limit,visibleAssets,position)
 local result={}
 if not runtime then return result end
 local config=runtime.ctx.config
 local function location(key)
  if not key then return nil end
  if not runtime.sensorMarkers then
   runtime.sensorMarkers={}
   for _,marker in Markers.list(config.world.document) do
    if marker.modeId and marker.modeId~=config.mode.id then continue end
    if marker.kind=="OccupancyZone" or marker.kind=="RaceCheckpoint" or marker.kind=="ScoringZone" then
     local id=Checkpoints.key(marker) or marker.id
     if not runtime.sensorMarkers[id] then
      runtime.sensorMarkers[id]=Checkpoints.location(config.world.document.settings,marker,id)
     end
    end
   end
  end
  return runtime.sensorMarkers[key]
 end
 for _,entry in runtime.entries do
  local goal,state,subject=entry.goal,entry.state,entry.subject
  if subject.kind~="Everyone" and not (subject.kind=="Participant" and subject.id==participant)
   and not (subject.kind=="Team" and subject.id==team) then continue end
  if state.eligible and not state.eligible[participant] then continue end
  if #result>=limit then break end
  local available=active(runtime,entry)
  local item={id=goal.id,name=goal.name,kind=goal.kind,status=state.status,progress=state.progress,locked=not available and state.status=="Active"}
  if available and goal.kind=="ZoneOccupancy" then
   item.target=location(state.zones[1])
   if position then
    local bestRank,bestDistance=math.huge,math.huge
    local spread=goal.parameters.condition=="AllZones" or goal.parameters.condition=="DistinctZones"
    for _,zone in state.zones do
     local marker=location(zone)
     if not marker then continue end
     local members=state.presentByZone and state.presentByZone[zone] or {}
     local rank=if not spread or table.find(members,participant) then 0 elseif #members==0 then 1 else 2
     local x,z=marker.position.x-position.X,marker.position.z-position.Z
     local distance=x*x+z*z
     if rank<bestRank or (rank==bestRank and distance<bestDistance) then
      item.target,bestRank,bestDistance=marker,rank,distance
     end
    end
   end
  elseif available and goal.kind=="DestroyTargets" and visibleAssets then
   assetTargets(runtime.ctx,goal,state)
   for _,asset in visibleAssets do
    if state.targets[asset.id] and not state.counted[asset.id] and not asset.destroyed and asset.position then
     item.target={id=asset.id,name=asset.name,position=asset.position}
     break
    end
   end
  elseif available and goal.kind=="ReachCheckpoints" and not config.rules.raceEnabled then
   local runner=if subject.kind=="Team" and goal.parameters.progressScope~="Shared" then (state.runners or {})[participant] or {} else state
   local bestRoute,bestAttempt
   for _,id in goal.objectives do
    local route=state.routes[id]
    if not route or (goal.parameters.repetition=="Single" and runner.completedRoutes and runner.completedRoutes[id]) then continue end
    local attempt=(runner.attempts or {})[id] or {progress=0}
    if not bestAttempt or attempt.progress>bestAttempt.progress then bestRoute,bestAttempt=route,attempt end
   end
   if bestRoute then
    item.progress,item.total=bestAttempt.progress,#bestRoute
    local key,other=CheckpointGoal.nextKeys(bestAttempt,bestRoute,goal.parameters)
    item.target=location(key)
    item.alternate=location(other)
    item.nextName=CheckpointGoal.nextMarker(bestAttempt,bestRoute,goal.parameters,state.checkpointNames)
   end
  end
  table.insert(result,item)
 end
 return result
end

function Goals.controlClocks(runtime)
 local groups={}
 for _,entry in runtime and runtime.entries or {} do
  local goal,state,subject=entry.goal,entry.state,entry.subject
  if goal.kind~="ZoneOccupancy" or subject.kind~="Team" or goal.parameters.duration<=0 then continue end
  local group=groups[goal.id] or {id=goal.id,name=goal.name,teams={}}
  groups[goal.id]=group
  group.occupied=group.occupied or state.hasOccupants==true
  local enabled=state.status=="Complete" or active(runtime,entry)
  group.teams[subject.id]={time=state.controlTime or 0,
   controlling=enabled and state.satisfied==true,contested=enabled and state.contested==true,present=state.present or 0}
 end
 for _,group in groups do
  for team in runtime.ctx.config.teams do
   if not group.teams[team] then group.teams[team]={time=0,controlling=false,contested=false,present=0} end
  end
 end
 return next(groups) and groups or nil
end

function Goals.progress(runtime)
 local values={}
 for _,entry in runtime and runtime.entries or {} do
  table.insert(values,{id=entry.goal.id,name=entry.goal.name,subject=entry.subject.id,kind=entry.subject.kind,
   status=entry.state.status,progress=entry.state.progress,description=entry.goal.description,endsMatch=entry.goal.endsMatch,completedSequences=entry.state.completedSequences,
   goalKind=entry.goal.kind,nextCheckpoint=entry.state.nextCheckpoint,sequence=entry.state.sequence,
   occupied=entry.state.occupied,requiredZones=entry.state.requiredZones,present=entry.state.present,
   requiredParticipants=entry.state.requiredParticipants,duration=entry.state.duration,completions=entry.state.completions,
   controlTime=entry.state.controlTime,contested=entry.state.contested,
   locked=entry.state.status=="Active" and not active(runtime,entry)})
 end
 return values
end

return Goals
