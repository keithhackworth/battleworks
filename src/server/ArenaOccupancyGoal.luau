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

function Goal.event(ctx,goal,state,event,subject,metrics)
 if event.kind~="OccupancySample" then return end
 local sample=event.details
 if not sample or type(sample.serial)~="number" or sample.serial<=(state.lastSample or 0) then return end
 if metrics then metrics.objectiveGoalStateWrites+=10 end
 state.lastSample=sample.serial
 local params=goal.parameters
 local eligible=state.eligible
 local present,unique={},{}
 local occupied=0
 local contested=false
 local hasOccupants=false
 for _,zone in state.zones do
  local members={}
  present[zone]=members
  for _,id in sample.zones[zone] or {} do
   local flags=sample.status[id]
   if not flags or (flags.dead and not params.allowDestroyed) or (flags.inactive and not params.allowInactive)
    or (flags.disconnected and not params.allowDisconnected) then continue end
   hasOccupants=true
   if not eligible[id] or (subject.kind=="Team" and flags.team and flags.team~=subject.id) then continue end
   table.insert(members,id)
  end
  if #members>0 then
   local blocked=false
   if subject.kind=="Team" then
    for _,id in sample.zones[zone] or {} do
     local flags=sample.status[id]
     if flags and flags.team and ctx.relationship(subject.id,flags.team)=="Hostile"
      and (ctx.config.testPossession or flags.kind=="Player" or params.allowBots)
      and (not flags.dead or params.allowDestroyed) and (not flags.inactive or params.allowInactive)
      and (not flags.disconnected or params.allowDisconnected) then blocked=true;break end
    end
   end
   if blocked then contested=true;present[zone]={}
   else
    occupied+=1
    for _,id in members do unique[id]=true end
   end
  end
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
 state.contested=contested and not satisfied
 state.hasOccupants=hasOccupants
 state.presentByZone=present
 if state.occupied~=occupied or state.present~=count or state.satisfied~=satisfied then
  ctx.note("OccupancyChanged",{goal=goal.id,subject=subject.id,zones=occupied,participants=count,satisfied=satisfied})
 end
 state.occupied,state.present,state.satisfied=occupied,count,satisfied
 state.requiredZones=#state.zones
 state.requiredParticipants=if condition=="EveryEligible" then total else Goal.minimum(params,state.zones)
 state.duration=params.duration
 if not satisfied then
  if state.status=="Complete" and params.repeatPolicy~="Rearm" then return end
  if params.interruption=="Reset" then state.progress=0
  elseif params.interruption=="Decay" then state.progress=math.max(0,state.progress-sample.dt*params.decayRate) end
  return
 end
 state.controlTime=(state.controlTime or 0)+sample.dt
 local repeating=params.repeatPolicy=="Rearm"
 if not repeating and state.status=="Complete" then return end
 local duration=if repeating and params.duration==0 and params.cooldown==0 then 1 else params.duration
 local available=math.clamp(sample.time-(state.nextCredit or -math.huge),0,sample.dt)
 if (state.nextCredit and sample.time<state.nextCredit) or (available<=0 and duration>0) then return end
 local progress=state.progress+available
 if progress+1e-7<duration then state.progress=progress;return end
 local awards=1
 if repeating then
  local cycle=duration+params.cooldown
  local over=math.max(0,progress-duration)
  local extra=math.floor((over+1e-7)/cycle)
  awards+=extra
  local remainder=math.max(0,over-extra*cycle)
  state.nextCredit=sample.time+math.max(0,params.cooldown-remainder)
  state.progress=math.max(0,remainder-params.cooldown)
 else state.progress=duration end
 state.completions=(state.completions or 0)+awards
 state.status="Complete"
 if params.points~=0 then
  local points=params.points*awards
  if subject.id then ctx.score(subject.id,points,goal.name,subject.kind=="Participant")
  else
   for _,participant in ctx.config.participants do
    if unique[participant.id] then ctx.score(participant.id,points,goal.name,true) end
   end
  end
 end
 ctx.note("ObjectiveCompleted",{goal=goal.id,subject=subject.id,completions=state.completions})
end

return Goal
