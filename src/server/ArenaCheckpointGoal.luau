local Objectives=require(game.ReplicatedStorage.Shared.ArenaObjectives)
local CheckpointGoal={
 name="Reach checkpoints in order",
 defaultScope="EachParticipant",
 parameters={
  direction={kind="enum",label="Traversal direction",default="Forward",values={"Forward","Reverse","Both"}},
  points={kind="integer",label="Points per completed sequence",default=0,min=0,max=10000},
  attribution={kind="enum",label="Award points to",default="Individual",values={"Individual","Team","IndividualAndTeam"}},
  repeatable={kind="boolean",default=false},
  repetition={kind="enum",label="Sequence repetition",default="Single",values={"Single","Circular","Alternating","Restartable"}},
  intermediatePoints={kind="integer",label="Points per intermediate checkpoint",default=0,min=0,max=10000},
  finishCount={kind="integer",label="Traversals required to complete the objective",default=1,min=1,max=10000},
  progressScope={kind="enum",label="Team progress tracking",default="Individual",values={"Individual","Shared"}},
  resetCheckpoint={kind="integer",label="Checkpoint number to retain on reset",default=1,min=1,max=512},
  completionPolicy={kind="enum",label="On sequence completion",default="Preserve",values={"Preserve","NewAttempt"}},
  completeGoal={kind="boolean",label="Complete goal on traversal",default=true},
 },
 objectives={capabilities={"Checkpoint"},min=1,max=32,cardinalities={Ordered=true,Route=true}},
 evaluate=function() end,
}

local resetFields={TankDestroyed="onDestroyed",TankRespawned="onRespawn",Zone="onZone",Outside="onOutside",
 OutOfOrder="onOutOfOrder",Reverse="onReverse"}
for _,spec in {{"onDestroyed","When destroyed","Reset"},{"onRespawn","When respawned","Reset"},
 {"onZone","When entering a reset zone","Invalidate"},{"onOutside","When leaving the world","Reset"},
 {"onOutOfOrder","When entering out of order","Preserve"},{"onReverse","When backtracking","Preserve"}} do
 CheckpointGoal.parameters[spec[1]]={kind="enum",label=spec[2],default=spec[3],values={"Preserve","Reset","ResetTo","Invalidate"}}
end

function CheckpointGoal.resolve(schema,parameters,rules)
 local input=table.clone(parameters or {})
 input.repetition=Objectives.checkpointRepetition(input)
 return rules.resolve(schema,input)
end

function CheckpointGoal.advance(attempt,route,contacts,params)
 local length=#route
 if attempt.progress==0 and not attempt.direction then
  if params.direction~="Reverse" and table.find(contacts,route[1]) then attempt.direction="Forward"
  elseif params.direction~="Forward" and table.find(contacts,route[length]) then attempt.direction="Reverse"
  else return false end
 end
 local reverse=attempt.direction=="Reverse"
 local first=if reverse then route[length] else route[1]
 local expected
 if attempt.progress==length and params.repetition=="Circular" then expected=first
 else expected=route[if reverse then length-attempt.progress else attempt.progress+1] end
 if not expected or not table.find(contacts,expected) then return false end
 if params.repetition=="Circular" then
  if attempt.progress==length then attempt.progress=1;return true end
  attempt.progress+=1
  return false
 end
 attempt.progress+=1
 if attempt.progress<length then return false end
 if params.repetition=="Alternating" then
  attempt.direction=if reverse then "Forward" else "Reverse"
  attempt.progress=1
 else
  attempt.direction=nil
  attempt.progress=0
 end
 return true
end

local function award(ctx,goal,entrant,points)
 if points==0 then return end
 local attribution=goal.parameters.attribution
 if attribution~="Team" then ctx.score(entrant.id,points,goal.name,true) end
 if attribution~="Individual" and entrant.team then ctx.score(entrant.team,points,goal.name) end
end

local function reset(ctx,goal,attempt,route,reason,entrant)
 local key=resetFields[reason]
 local policy=if key then goal.parameters[key] else "Reset"
 if policy=="Preserve" then return attempt end
 ctx.note("CheckpointReset",{goal=goal.id,participant=entrant.id,reason=reason,policy=policy})
 if policy=="ResetTo" and attempt.progress>0 then
  local checkpoint=math.min(#route,goal.parameters.resetCheckpoint)
  local position=if attempt.direction=="Reverse" then #route-checkpoint+1 else checkpoint
  attempt.progress=math.min(attempt.progress,position,#route-1)
  return attempt
 end
 return {progress=0}
end

function CheckpointGoal.nextKeys(attempt,route,params)
 if attempt.progress==0 and params.direction=="Both" and not attempt.direction then
  return route[1],if #route>1 then route[#route] else nil
 end
 local reverse=attempt.direction=="Reverse" or (not attempt.direction and params.direction=="Reverse")
 if attempt.progress==#route and params.repetition=="Circular" then return route[if reverse then #route else 1] end
 return route[if reverse then #route-attempt.progress else attempt.progress+1]
end

function CheckpointGoal.nextMarker(attempt,route,params,names)
 local first,second=CheckpointGoal.nextKeys(attempt,route,params)
 if not first then return nil end
 local name=names[first] or first
 return if second then name.." / "..(names[second] or second) else name
end

function CheckpointGoal.event(ctx,goal,state,event,subject)
 local starting=event.kind=="CheckpointStarted"
 if starting and goal.parameters.repetition~="Alternating" then return end
 if not starting and event.kind~="CheckpointCrossed" and event.kind~="CheckpointProgressReset" and not resetFields[event.kind] then return end
 local entrant
 for _,slot in ctx.config.participants do if slot.id==event.participant then entrant=slot;break end end
 if not entrant or (subject.kind=="Participant" and entrant.id~=subject.id)
  or (subject.kind=="Team" and entrant.team~=subject.id) then return end
 local params=goal.parameters
 local details=event.details or {}
 if event.kind=="CheckpointCrossed" and (details.raceOnly or (details.goal and details.goal~=goal.id)) then return end
 local crossed=starting or event.kind=="CheckpointCrossed"
 local reason=if event.kind=="CheckpointProgressReset" then details.reason or "Teleport" else event.kind
 if not crossed and event.kind~="CheckpointProgressReset" and not resetFields[event.kind] then return end
 if crossed and details.contact then
  if details.contact<=(state.lastContact or 0) then
   ctx.note("CheckpointDuplicate",{goal=goal.id,participant=entrant.id,contact=details.contact})
   return
  end
  state.lastContact=details.contact
 end
 local contacts=details.checkpoints or (details.checkpoint and {details.checkpoint})
 if crossed and not contacts then return end
 local race=state
 if subject.kind=="Team" and params.progressScope~="Shared" then
  state.runners=state.runners or {}
  race=state.runners[entrant.id] or {};state.runners[entrant.id]=race
 end
 race.attempts=race.attempts or {}
 race.completedRoutes=race.completedRoutes or {}
 local credited,progress=nil,0
 for _,id in goal.objectives do
  if race.completedRoutes[id] and params.repetition=="Single" then continue end
  local route=state.routes[id]
  if not route or #route<(if params.repetition=="Single" then 1 else 2) then continue end
  local attempt=race.attempts[id] or {progress=0}
  if starting and (attempt.progress~=0 or not (table.find(contacts,route[1]) or table.find(contacts,route[#route]))) then continue end
  if not crossed then
   attempt=reset(ctx,goal,attempt,route,reason,entrant)
  else
   local previous=attempt.progress
   local completed=CheckpointGoal.advance(attempt,route,contacts,params)
   local accepted=completed or attempt.progress>previous
   if not accepted then
    local index
    for _,contact in contacts do
     local at=table.find(route,contact)
     if at then index=if attempt.direction=="Reverse" then #route-at+1 else at;break end
    end
    if index and index~=previous then
     local rejected=if index<previous then "Reverse" else "OutOfOrder"
     attempt=reset(ctx,goal,attempt,route,rejected,entrant)
     ctx.note("CheckpointRejected",{goal=goal.id,sequence=id,participant=entrant.id,reason=rejected,index=index})
    end
   else
    attempt.awarded=attempt.awarded or {}
    if not completed and attempt.progress>1 and attempt.progress<#route and not attempt.awarded[attempt.progress] then
     attempt.awarded[attempt.progress]=true
     award(ctx,goal,entrant,params.intermediatePoints)
    end
    ctx.note("CheckpointAccepted",{goal=goal.id,sequence=id,participant=entrant.id,progress=attempt.progress})
   end
   if ctx.newCheckpointAttempt then
    if attempt.progress==0 then attempt.identity=nil
    elseif previous==0 or completed then attempt.identity=ctx.newCheckpointAttempt() end
   end
   if completed then
    attempt.awarded=nil
    race.completedRoutes[id]=true
    credited=credited or id
    if params.completionPolicy=="Preserve" or params.repetition=="Single" then progress=math.max(progress,#route) end
   end
  end
  race.attempts[id]=attempt
  progress=math.max(progress,attempt.progress)
  if not state.nextCheckpoint or attempt.progress>0 or state.sequence==id or not crossed then
   state.nextCheckpoint=CheckpointGoal.nextMarker(attempt,route,params,state.checkpointNames or {})
   state.sequence=id
  end
 end
 if credited then
  state.completedSequences=(state.completedSequences or 0)+1
  if params.completeGoal and state.completedSequences>=params.finishCount then state.status="Complete" end
  award(ctx,goal,entrant,params.points)
  local completion={kind="CheckpointSequenceCompleted",participant=entrant.id,team=entrant.team,goal=goal.id,route=credited}
  ctx.note(completion.kind,completion)
  ctx.goalEvent(completion)
  if state.status=="Complete" and params.repetition=="Single" then state.nextCheckpoint=nil end
 end
 state.progress=progress
end

return CheckpointGoal
