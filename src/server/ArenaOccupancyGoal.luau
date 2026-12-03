local Goal={
 name="Hold objective zones",defaultScope="EachTeam",
 parameters={
  condition={kind="enum",label="Occupancy requirement",default="DistinctZones",values={"Any","Minimum","EveryEligible","AllZones","DistinctZones"}},
  eligibleTeam={kind="enum",label="Eligible team",default="AnyTeam",values={"AnyTeam","TeamA","TeamB"}},
  minimum={kind="integer",label="Minimum distinct participants",default=1,min=1,max=64},
  duration={kind="decimal",label="Continuous occupancy seconds",default=3,min=0,max=600},
  interruption={kind="enum",label="When occupancy breaks",default="Reset",values={"Reset","Pause","Decay"}},
  decayRate={kind="decimal",label="Progress seconds lost per second",default=1,min=.01,max=60},
  points={kind="integer",label="Points per completion",default=0,min=-10000,max=10000},
  repeatPolicy={kind="enum",label="Completion frequency",default="Single",values={"Single","Rearm"}},
  cooldown={kind="decimal",label="Seconds before a repeat",default=0,min=0,max=300},
  allowBots={kind="boolean",label="Count Bunny and stationary tanks",default=false},
  allowDestroyed={kind="boolean",label="Count destroyed tanks",default=false},
  allowInactive={kind="boolean",label="Count inactive tanks",default=false},
  allowDisconnected={kind="boolean",label="Count disconnected tanks still in the world",default=false},
 },
 objectives={capabilities={"OccupancyZone","Checkpoint"},min=1,max=32},
 evaluate=function()end,
}

local function augment(zone,present,assigned,visited)
 for _,id in present[zone] do
  if visited[id] then continue end
  visited[id]=true
  if not assigned[id] or augment(assigned[id],present,assigned,visited) then
   assigned[id]=zone
   return true
  end
 end
 return false
end

function Goal.eligibleParticipants(config,params,subject)
 local teamOrder=config.teamOrder or {}
 if not config.teamOrder then
  for id in config.teams do table.insert(teamOrder,id) end
  table.sort(teamOrder)
 end
 local requiredTeam=if params.eligibleTeam=="TeamA" then teamOrder[1] elseif params.eligibleTeam=="TeamB" then teamOrder[2] else nil
 local eligible={}
 for _,slot in config.participants do
  if (subject.kind=="Team" and subject.id~=slot.team) or (subject.kind=="Participant" and subject.id~=slot.id) then continue end
  if params.eligibleTeam~="AnyTeam" and (not requiredTeam or slot.team~=requiredTeam) then continue end
  if config.testPossession or slot.kind=="Player" or params.allowBots then eligible[slot.id]=true end
 end
 return eligible
end

function Goal.zones(config,goal)
 local zones,seen={},{}
 for _,id in goal.objectives do
  for _,zone in (config.objectives or {})[id] or {} do
   if not seen[zone] then seen[zone]=true;table.insert(zones,zone) end
  end
 end
 table.sort(zones)
 return zones
end

function Goal.minimum(params,zones)
 return if params.condition=="Any" then 1 elseif params.condition=="DistinctZones" then math.max(#zones,params.minimum) else params.minimum
end

function Goal.event(ctx,goal,state,event,subject)
 if event.kind~="OccupancySample" then return end
 local sample=event.details
 if not sample or type(sample.serial)~="number" or sample.serial<=(state.lastSample or 0) then return end
 state.lastSample=sample.serial
 local params=goal.parameters
 local eligible=state.eligible
 local present,unique={},{}
 local occupied=0
 for _,zone in state.zones do
  local members={}
  present[zone]=members
  for _,id in sample.zones[zone] or {} do
   local flags=sample.status[id]
   if not eligible[id] or not flags or (flags.dead and not params.allowDestroyed)
    or (flags.inactive and not params.allowInactive) or (flags.disconnected and not params.allowDisconnected) then continue end
   unique[id]=true;table.insert(members,id)
  end
  if #members>0 then occupied+=1 end
 end
 local count,total=0,0
 for _ in unique do count+=1 end
 for _ in eligible do total+=1 end
 local condition=params.condition
 local satisfied=count>=Goal.minimum(params,state.zones)
 if condition=="EveryEligible" then satisfied=satisfied and total>0 and count==total
 elseif condition=="AllZones" or condition=="DistinctZones" then satisfied=satisfied and #state.zones>0 and occupied==#state.zones end
 if condition=="DistinctZones" and satisfied then
  local assigned={}
  for _,zone in state.zones do if not augment(zone,present,assigned,{}) then satisfied=false;break end end
 end
 if state.occupied~=occupied or state.present~=count or state.satisfied~=satisfied then
  ctx.note("OccupancyChanged",{goal=goal.id,subject=subject.id,zones=occupied,participants=count,satisfied=satisfied})
 end
 state.occupied,state.present,state.satisfied=occupied,count,satisfied
 state.requiredZones=#state.zones
 state.requiredParticipants=if condition=="EveryEligible" then total else Goal.minimum(params,state.zones)
 state.duration=params.duration
 if not satisfied then
  if params.interruption=="Reset" or state.latched then state.progress=0
  elseif params.interruption=="Decay" then state.progress=math.max(0,state.progress-sample.dt*params.decayRate) end
  state.latched=false
  return
 end
 if state.latched or (state.nextCredit and sample.time<state.nextCredit) then return end
 state.progress=math.min(params.duration,state.progress+sample.dt)
 if state.progress+1e-7<params.duration then return end
 state.latched=true
 state.nextCredit=sample.time+params.cooldown
 state.completions=(state.completions or 0)+1
 state.status="Complete"
 if params.points~=0 then
  if subject.id then ctx.score(subject.id,params.points,goal.name,subject.kind=="Participant")
  else
   for _,participant in ctx.config.participants do
    if unique[participant.id] then ctx.score(participant.id,params.points,goal.name,true) end
   end
  end
 end
 ctx.note("ObjectiveCompleted",{goal=goal.id,subject=subject.id,completions=state.completions})
end

return Goal
