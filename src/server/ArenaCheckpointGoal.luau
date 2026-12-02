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
  completeGoal={kind="boolean",label="Complete goal on traversal",default=true},
 },
 objectives={capabilities={"Checkpoint"},min=1,max=32,cardinalities={Ordered=true,Route=true}},
 evaluate=function() end,
}

function CheckpointGoal.resolve(schema,parameters,rules)
 local input=table.clone(parameters or {})
 input.repetition=Objectives.checkpointRepetition(input)
 return rules.resolve(schema,input)
end

local function advance(attempt,route,contacts,params)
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

local function award(ctx,goal,subject,route)
 local params=goal.parameters
 local team
 for _,slot in ctx.config.participants do
  if slot.id==subject.id then team=slot.team;break end
 end
 if params.points>0 then
  if params.attribution~="Team" then ctx.score(subject.id,params.points,goal.name,true) end
  if params.attribution~="Individual" and team then ctx.score(team,params.points,goal.name) end
 end
 local completion={kind="CheckpointSequenceCompleted",participant=subject.id,team=team,goal=goal.id,route=route}
 ctx.note(completion.kind,completion)
 ctx.goalEvent(completion)
end

function CheckpointGoal.event(ctx,goal,state,event,subject)
 if event.participant~=subject.id then return end
 if event.kind=="TankDestroyed" or event.kind=="TankRespawned" or event.kind=="ParticipantSpawned" or event.kind=="CheckpointProgressReset" then
  state.attempts=nil
  if state.status=="Active" then state.progress=0 end
  return
 end
 if event.kind~="CheckpointCrossed" or not event.details then return end
 local details=event.details
 if details.contact then
  if state.lastContact and details.contact<=state.lastContact then return end
  state.lastContact=details.contact
 end
 local contacts=details.checkpoints or (details.checkpoint and {details.checkpoint})
 if not contacts then return end
 local params=goal.parameters
 state.attempts=state.attempts or {}
 state.completedRoutes=state.completedRoutes or {}
 local credited
 local progress=0
 for _,id in goal.objectives do
  if state.completedRoutes[id] and params.repetition=="Single" then continue end
  local route=state.routes[id]
  if not route or #route<(if params.repetition=="Single" then 1 else 2) then continue end
  local attempt=state.attempts[id] or {progress=0}
  state.attempts[id]=attempt
  local wasActive=attempt.progress>0
  local completed=advance(attempt,route,contacts,params)
  if ctx.newCheckpointAttempt then
   if attempt.progress==0 then attempt.identity=nil
   elseif not wasActive or completed then attempt.identity=ctx.newCheckpointAttempt() end
  end
  if completed then
   state.completedRoutes[id]=true
   credited=credited or id
   progress=math.max(progress,#route)
  else
   progress=math.max(progress,attempt.progress)
  end
 end
 if credited then
  state.completedSequences=(state.completedSequences or 0)+1
  if params.completeGoal then state.status="Complete" end
  award(ctx,goal,subject,credited)
 end
 state.progress=progress
end

return CheckpointGoal
