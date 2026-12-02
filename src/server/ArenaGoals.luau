local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Rules=require(Shared.ArenaRules)
local Objectives=require(Shared.ArenaObjectives)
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

Goals.register("DestroyTargets",{
 name="Destroy bound targets",
 parameters={points={kind="integer",label="Points per target (optional)",default=0,min=0,max=100}},
 objectives={capabilities={"Destructible"},min=1,max=32},
 evaluate=function() end,
 event=function(ctx,goal,state,event,subject)
  if event.kind~="AssetDestroyed" or not event.participant then return end
  local credited
  for _,participant in ctx.config.participants do
   if participant.id==event.participant then credited=participant;break end
  end
  if not credited or (subject.kind=="Participant" and credited.id~=subject.id)
   or (subject.kind=="Team" and credited.team~=subject.id) then return end
  local asset=event.details and event.details.assetId
  if not asset then return end
  if not state.targets then
   state.targets={};state.destroyed={};state.total=0
   for _,requirement in goal.objectives do
    for _,id in (ctx.config.objectives or {})[requirement] or {} do
     if not state.targets[id] then state.targets[id]=true;state.total+=1 end
    end
   end
  end
  if not state.targets[asset] or state.destroyed[asset] then return end
  state.destroyed[asset]=true
  state.progress+=1
  if goal.parameters.points>0 then
   local scorer=subject.id or credited.team or credited.id
   ctx.score(scorer,goal.parameters.points,goal.name,subject.kind=="Participant" or credited.team==nil)
  end
  if state.progress==state.total then state.status="Complete" end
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

function Goals.normalize(mode,descriptor)
 assert(mode.goalOutcome==nil or table.find({"ByScope","SharedMission"},mode.goalOutcome),"Invalid goal outcome")
 local list=mode.goals
 if list==nil then return end
 Data.array(list,math.huge)
 local ids,destruction={},false
 for _,goal in list do
  Data.keys(goal,{id=true,name=true,description=true,kind=true,scope=true,parameters=true,endsMatch=true,dependsOn=true,objectives=true})
  assert(Data.id(goal.id) and not ids[goal.id],"Invalid or duplicate goal identity")
  ids[goal.id]=true
  Data.text(goal.name,100,true);Data.text(goal.description,1000,false)
  assert(scopes[goal.scope] and type(goal.endsMatch)=="boolean","Invalid goal scope or completion behavior")
  assert(goal.kind~="ReachCheckpoints" or goal.scope=="EachParticipant","Checkpoint order must be tracked separately for each participant")
  local handler=handlers[goal.kind]
  assert(handler and table.find(descriptor.goalHandlers or {},goal.kind),"Goal handler is unavailable: "..goal.name)
  if goal.kind=="ZoneEntryScoring" then
   assert(goal.scope=="Everyone" and not goal.endsMatch,"Zone Entry Scoring awards team points and continues the match")
  end
  if goal.kind=="DestructionPoints" then
   assert(not destruction and (goal.scope=="EachTeam" or (not descriptor.defaultDestructionScoring and goal.scope=="EachParticipant")) and not goal.endsMatch,"Tank destruction scoring must use a supported scoring scope and continue the match")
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
 local checkpointRoutes
 local function add(goal,kind,id)
  local key=kind..":"..(id or "")
  local subject=runtime.subjects[key] or {kind=kind,id=id,finishes={}}
  runtime.subjects[key]=subject
  local entry={goal=goal,subject=subject,state={progress=0,status="Active"},handler=assert(handlers[goal.kind])}
  if goal.kind=="ReachCheckpoints" then
   checkpointRoutes=checkpointRoutes or Checkpoints.routes(ctx.config)
   entry.state.routes=checkpointRoutes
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
  if goal.scope=="Everyone" then add(goal,"Everyone")
  elseif goal.scope=="EachParticipant" then
   for _,participant in ctx.config.participants do add(goal,"Participant",participant.id) end
  else
   local teams={}
   for team in ctx.config.teams do table.insert(teams,team) end
   table.sort(teams)
   local configured=ctx.config.teamOrder
   if goal.scope=="TeamA" then add(goal,"Team",assert(if configured then configured[1] else teams[1],"Team A is unavailable"))
   elseif goal.scope=="TeamB" then add(goal,"Team",assert(if configured then configured[2] else teams[2],"Team B is unavailable"))
   else for _,team in teams do add(goal,"Team",team) end end
  end
 end
 return runtime
end

local function active(runtime,entry)
 local repeats=entry.goal.kind=="ReachCheckpoints" and entry.goal.parameters.repetition~="Single" and entry.state.status=="Complete"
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

function Goals.event(runtime,event)
 for _,entry in runtime.entries do
  if entry.handler.event and active(runtime,entry) then entry.handler.event(runtime.ctx,entry.goal,entry.state,event,entry.subject) end
 end
end

function Goals.checkpointAttempt(runtime,participant)
 local current
 for _,entry in runtime.entries do
  if entry.goal.kind~="ReachCheckpoints" or entry.subject.id~=participant or not active(runtime,entry) then continue end
  for _,attempt in entry.state.attempts or {} do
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
  if active(runtime,entry) then
   entry.handler.evaluate(runtime.ctx,entry.goal,entry.state,entry.subject)
  elseif entry.state.status=="Active" then
   for _,id in entry.goal.dependsOn or {} do
    for _,previous in runtime.entries do
     if previous.goal.id==id and previous.state.status=="Failed" then entry.state.status="Failed" end
    end
   end
  end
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

function Goals.progress(runtime)
 local values={}
 for _,entry in runtime and runtime.entries or {} do
  table.insert(values,{id=entry.goal.id,name=entry.goal.name,subject=entry.subject.id,kind=entry.subject.kind,
   status=entry.state.status,progress=entry.state.progress,description=entry.goal.description,endsMatch=entry.goal.endsMatch,completedSequences=entry.state.completedSequences})
 end
 return values
end

return Goals
