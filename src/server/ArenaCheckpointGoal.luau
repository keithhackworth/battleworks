local CheckpointGoal={
 name="Reach checkpoints in order",
 defaultScope="EachParticipant",
 parameters={
  direction={kind="enum",label="Traversal direction",default="Forward",values={"Forward","Reverse","Both"}},
  points={kind="integer",label="Points per completed sequence",default=0,min=0,max=10000},
  attribution={kind="enum",label="Award points to",default="Individual",values={"Individual","Team","IndividualAndTeam"}},
  repeatable={kind="boolean",label="Allow repeated traversals",default=false},
  completeGoal={kind="boolean",label="Complete goal on traversal",default=true},
 },
 objectives={capabilities={"Checkpoint"},min=1,max=32,cardinalities={Ordered=true,Route=true}},
 evaluate=function() end,
}

local function advance(attempt,route,contacts,reverse)
 local index=if reverse then #route-attempt.progress else attempt.progress+1
 if table.find(contacts,route[index]) then
  attempt.progress+=1
  return attempt.progress==#route
 end
 -- A repeated start begins a fresh attempt. Unrelated routes are independent.
 local first=if reverse then route[#route] else route[1]
 if table.find(contacts,first) then attempt.progress=1 end
 return false
end

local function award(ctx,goal,subject,route)
 local params=goal.parameters
 local team
 for _,slot in ctx.config.participants do
  if slot.id==subject.id then team=slot.team;break end
 end
 local completion={kind="CheckpointSequenceCompleted",participant=subject.id,team=team,goal=goal.id,route=route}
 ctx.note(completion.kind,completion)
 ctx.goalEvent(completion)
 if params.points<=0 then return end
 local individual=params.attribution~="Team"
 if individual then ctx.score(subject.id,params.points,goal.name,true) end
 if params.attribution~="Individual" and team then ctx.score(team,params.points,goal.name) end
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
  if state.completedRoutes[id] and not params.repeatable then continue end
  local route=(ctx.config.objectives or {})[id]
  if not route or #route<(if params.repeatable then 2 else 1) then continue end
  local attempts=state.attempts[id] or {forward={progress=0},reverse={progress=0}}
  state.attempts[id]=attempts
  local forward=params.direction~="Reverse" and advance(attempts.forward,route,contacts,false)
  local reverse=params.direction~="Forward" and advance(attempts.reverse,route,contacts,true)
  if forward or reverse then
   -- One physical contact can intersect several route endpoints. Consume all
   -- matching attempts, then credit the first route in authored order once.
   state.completedRoutes[id]=true
   state.attempts[id]=nil
   credited=credited or id
   progress=math.max(progress,#route)
  else
   progress=math.max(progress,attempts.forward.progress,attempts.reverse.progress)
  end
 end
 if credited then
  state.completedSequences=(state.completedSequences or 0)+1
  award(ctx,goal,subject,credited)
  if params.completeGoal then state.status="Complete" end
 end
 state.progress=progress
end

return CheckpointGoal
