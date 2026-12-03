local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Checkpoints=require(script.Parent.ArenaCheckpoints)
local CheckpointGoal=require(script.Parent.ArenaCheckpointGoal)
local Race={}
Race.__index=Race
local forward={direction="Forward",repetition="Restartable"}

function Race.validate(mode)
 local r=mode.rules
 if not r.raceEnabled then
  for _,goal in mode.goals or {} do assert(goal.kind~="FinishRace","Enable racing before adding a race finish objective") end
  return
 end
 local requirements={}
 for _,item in mode.objectiveRequirements or {} do requirements[item.id]=item end
 local route,finish=requirements[r.raceRoute],requirements[r.raceFinish]
 assert(route and route.capability=="Checkpoint" and (route.cardinality=="Ordered" or route.cardinality=="Route"),
  "Race route must name an ordered checkpoint objective requirement")
 assert(finish and finish.capability=="Finish" and finish.cardinality=="One","Race finish must name a single Finish objective requirement")
 if r.raceFailureZone~="" then
  assert(requirements[r.raceFailureZone] and requirements[r.raceFailureZone].capability=="ScoringZone","Race failure zone must name a Scoring Zone requirement")
 end
 assert(r.raceOutcome~="First" or (r.raceAttempts==1 and r.raceStagger==0),"First finish requires simultaneous starts and one attempt")
 assert(r.raceOutcome~="FirstTeam" or (r.raceAttempts==1 and r.raceStagger==0),"First team finish requires simultaneous starts and one attempt")
 assert(r.raceDuration>=r.raceAttemptDuration or r.raceAttempts==1,"Race time must cover at least one attempt")
 if r.raceResetWorld then
  assert(r.raceAttempts>1,"World reset requires multiple attempts")
  for _,format in mode.formats do
   assert(type(format)=="table" and #format.teamSizes==0 and format.maxPlayers==1,"World reset between attempts requires a solo race format")
  end
 end
 if r.raceOutcome=="FirstTeam" or r.raceOutcome=="TeamTime" then
  for _,format in mode.formats do
   assert(type(format)=="string" or #format.teamSizes>0,"Team race outcome requires a team format")
  end
 end
end

function Race.new(config)
 local r=config.rules
 if not r.raceEnabled then return nil end
 local route=table.clone(Checkpoints.routes(config)[r.raceRoute])
 table.insert(route,assert(config.objectives[r.raceFinish][1]))
 local markers={}
 local settings=config.world.document.settings
 local starts={}
 for _,marker in Markers.list(config.world.document) do
  if marker.modeId and marker.modeId~=config.mode.id then continue end
  local at=marker.position
  local position={x=at[1],y=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,at[1],at[3]),z=at[3]}
  local key=Checkpoints.key(marker)
  if key and not markers[key] then markers[key]={id=key,name=marker.name or marker.id,position=position} end
  if marker.kind=="RaceStart" then table.insert(starts,{id=marker.id,position=position,team=marker.team}) end
 end
 table.sort(starts,function(a,b)return a.id<b.id end)
 local course={}
 local recoverable={}
 for _,marker in Markers.list(config.world.document) do
  if marker.kind=="RaceRecovery" and (not marker.modeId or marker.modeId==config.mode.id) then
   for _,gate in Markers.list(config.world.document) do
    if gate.id==marker.properties.checkpointId then recoverable[Checkpoints.key(gate)]=true end
   end
  end
 end
 for _,id in route do table.insert(course,(assert(markers[id],"Missing race checkpoint "..id))) end
 local terrain={}
 if r.raceCourseInfo=="Static" then
  for i=2,#course do
   local from,to=course[i-1].position,course[i].position
   for _,fraction in {0,.5,1} do
    if #terrain>=256 then break end
    local x,z=from.x+(to.x-from.x)*fraction,from.z+(to.z-from.z)*fraction
    local y=Height.sample(settings.terrain,settings.width,settings.depth,x,z)
    local material=settings.terrain and Height.surface(settings.terrain,settings.width,settings.depth,x,z)
    table.insert(terrain,{position={x=x,y=y,z=z},material=material or settings.ground.material})
   end
  end
 end
 local self=setmetatable({terrain=terrain,bounds={width=settings.width,depth=settings.depth},config=config,rules=r,route=route,course=course,recoverable=recoverable,entries={},byId={},finishSerial=0},Race)
 local assigned={}
 for index,slot in config.participants do
  local key=slot.team or false
  assigned[key]=(assigned[key] or 0)+1
  local count,start=0,nil
  for _,candidate in starts do
   if candidate.team~=slot.team then continue end
   count+=1
   if count==assigned[key] then start=candidate.position;break end
  end
  local entry={id=slot.id,team=slot.team,startPosition=start,attempt=1,attempts={},progress=0,laps={},splits={},
   penalty=0,status="Waiting",release=(index-1)*r.raceStagger}
  self.byId[entry.id]=entry
  table.insert(self.entries,entry)
 end
 return self
end

function Race:authorized(id)
 local entry=self.byId[id]
 return entry~=nil and entry.status=="Racing" and not entry.recovery and entry.connected~=false
end

function Race:reset(entry,now,reason)
 entry.status="Waiting"
 entry.started,entry.lapStart,entry.direction,entry.recovery,entry.earlyRecorded=nil,nil,nil,nil,nil
 entry.progress,entry.penalty,entry.laps,entry.splits,entry.segment=0,0,{},{},nil
 entry.release=now+self.rules.raceCountdown
 entry.reason=reason
end

function Race:completeAttempt(entry,now,ctx,status,reason)
 local raw=if entry.started then math.max(0,now-entry.started) else nil
 local result={attempt=entry.attempt,status=status,reason=reason,started=entry.started,ended=now,raw=raw,penalty=entry.penalty,
  adjusted=if status=="Finished" then raw+entry.penalty else nil,laps=entry.laps,splits=entry.splits,checkpoints=entry.progress}
 table.insert(entry.attempts,result)
 if result.adjusted then
  self.finishSerial+=1
  entry.finishOrder=self.finishSerial
  entry.finishedAt=now
  entry.best=math.min(entry.best or math.huge,result.adjusted)
  entry.combined=(entry.combined or 0)+result.adjusted
  entry.valid=(entry.valid or 0)+1
  self.firstFinish=self.firstFinish or now
 end
 ctx.note("RaceAttempt",{participant=entry.id,attempt=entry.attempt,status=status,reason=reason,adjusted=result.adjusted})
 entry.status=status
 entry.reason=reason
 if entry.attempt<self.rules.raceAttempts and status~="Disqualified" then
  entry.status="Between attempts"
 elseif entry.best and status~="Disqualified" and (self.rules.raceOutcome~="Combined" or entry.valid==self.rules.raceAttempts) then
  entry.status="Finished"
 end
end

function Race:fault(entry,now,ctx,policy,reason)
 if policy=="Continue" then
  if reason=="Destroyed" then entry.recovery="Checkpoint" end
  return
 end
 ctx.note("RacePenalty",{participant=entry.id,reason=reason,policy=policy})
 if policy=="Penalty" then
  entry.penalty+=self.rules.racePenaltySeconds
  if reason=="Destroyed" or reason=="Outside the course" then entry.recovery="Checkpoint" end
 elseif policy=="RestartLap" then
  entry.progress,entry.direction,entry.splits=0,nil,{}
  entry.recovery="Start"
 elseif policy=="Recover" then entry.recovery="Checkpoint"
 elseif policy=="RestartAttempt" then self:completeAttempt(entry,now,ctx,"Invalid",reason)
 elseif policy=="Disqualify" then self:completeAttempt(entry,now,ctx,"Disqualified",reason)
 else self:completeAttempt(entry,now,ctx,"Invalid",reason) end
end

function Race:tick(now,ctx)
 for _,entry in self.entries do
  if entry.status=="Racing" and now-entry.started>=self.rules.raceAttemptDuration then
   self:completeAttempt(entry,now,ctx,"DNF","Attempt time limit")
  elseif entry.status=="Between attempts" then
   if ctx.raceRespawn(entry.id) then
    if self.rules.raceResetWorld then ctx.raceResetWorld() end
    entry.attempt+=1
    self:reset(entry,now)
    ctx.note("RaceCountdown",{participant=entry.id,attempt=entry.attempt,release=entry.release})
   end
  elseif entry.recovery then
   local checkpoint=entry.recovery=="Checkpoint" and entry.progress>0 and self.course[entry.progress].id
   if checkpoint and not self.recoverable[checkpoint] then
    self:completeAttempt(entry,now,ctx,"Invalid","No safe checkpoint recovery")
    entry.recovery=nil
   elseif ctx.raceRespawn(entry.id,checkpoint or nil) then
    entry.recovery=nil
    ctx.note("RaceRecovery",{participant=entry.id,checkpoint=checkpoint or nil})
   end
  elseif entry.status=="Waiting" and now>=entry.release then
   entry.started,entry.lapStart,entry.status=now,now,"Racing"
   ctx.note("RaceStart",{participant=entry.id,attempt=entry.attempt,time=now})
  end
 end
end

function Race:sample(id,position)
 local entry=self.byId[id]
 if not entry or not self:authorized(id) then return end
 local previous=if entry.progress>0 then self.course[entry.progress].position
  elseif #entry.laps>0 then self.course[#self.course].position else entry.startPosition
 local nextGate=self.course[entry.progress+1].position
 entry.segment=nil
 if not previous then return end
 local dx,dz=nextGate.x-previous.x,nextGate.z-previous.z
 local distance=dx*dx+dz*dz
 if distance<=1 then return end
 local x,z=position.X-previous.x,position.Z-previous.z
 local fraction=(x*dx+z*dz)/distance
 if fraction>=0 and fraction<=1 and (x-dx*fraction)^2+(z-dz*fraction)^2<=24^2 then entry.segment=fraction end
end

function Race:event(event,now,ctx)
 local entry=self.byId[event.participant]
 if not entry then return end
 if event.kind=="RaceEarlyInput" and entry.status=="Waiting" and not entry.earlyRecorded then
  entry.earlyRecorded=true
  if self.rules.raceOnEarly=="Penalty" then entry.penalty+=self.rules.racePenaltySeconds;ctx.note("RacePenalty",{participant=entry.id,reason="Early start"})
  elseif self.rules.raceOnEarly=="Invalidate" then self:completeAttempt(entry,now,ctx,"Invalid","Early start")
  elseif self.rules.raceOnEarly=="Disqualify" then self:completeAttempt(entry,now,ctx,"Disqualified","Early start") end
  return
 end
 if not self:authorized(entry.id) then return end
 local details=event.details or {}
 if event.kind=="TankDestroyed" then
  self:fault(entry,now,ctx,self.rules.raceOnDestroyed,"Destroyed")
  return
 elseif event.kind=="ZoneEntered" and details.goal=="race_failure" then
  self:fault(entry,now,ctx,self.rules.raceOnFailure,"Failure zone")
  return
 elseif event.kind=="CheckpointProgressReset" then
  if details.reason=="Teleport" then self:completeAttempt(entry,now,ctx,"Invalid","Position discontinuity")
  elseif details.reason=="Outside" then self:fault(entry,now,ctx,self.rules.raceOnOutside,"Outside the course") end
  return
 end
 if event.kind~="CheckpointCrossed" then return end
 if details.contact and details.contact<=(entry.lastContact or 0) then return end
 entry.lastContact=details.contact or entry.lastContact
 local contacts=details.raceCheckpoints or details.checkpoints or (details.checkpoint and {details.checkpoint}) or {}
 local previous=entry.progress
 local nextId=self.route[previous+1]
 if not table.find(contacts,nextId) then
  for _,id in contacts do
   local index=table.find(self.route,id)
   if index and index>previous+1 then self:fault(entry,now,ctx,self.rules.raceOnOrder,"Missed checkpoint");break end
  end
  return
 end
 local complete=CheckpointGoal.advance(entry,self.route,contacts,forward)
 if not complete and entry.progress==previous then return end
 entry.segment=nil
 table.insert(entry.splits,{checkpoint=nextId,time=now-entry.started,lap=#entry.laps+1})
 ctx.note("RaceSplit",{participant=entry.id,checkpoint=nextId,time=now-entry.started})
 if complete then
  local lap=now-entry.lapStart
  table.insert(entry.laps,lap)
  entry.bestLap=math.min(entry.bestLap or math.huge,lap)
  entry.lapStart=now
  ctx.note("RaceLap",{participant=entry.id,lap=#entry.laps,time=lap})
  if #entry.laps>=self.rules.raceLaps then
   self:completeAttempt(entry,now,ctx,"Finished")
   ctx.goalEvent({kind="RaceCompleted",participant=entry.id,team=entry.team})
  end
 end
end

function Race:connection(id,connected,now,ctx,expired)
 local entry=self.byId[id]
 if not entry then return false end
 entry.connected=connected
 if expired and (entry.status=="Racing" or entry.status=="Waiting" or entry.status=="Between attempts") then
  if entry.status~="Between attempts" then self:completeAttempt(entry,now,ctx,"DNF","Reconnect window expired") end
  entry.status=if self:time(entry) then "Finished" else "DNF"
  entry.reason="Reconnect window expired"
 end
 ctx.note("RaceConnection",{participant=id,connected=connected,expired=expired==true})
 return true
end

function Race:time(entry)
 if entry.status=="Disqualified" then return nil end
 if self.rules.raceOutcome=="Combined" then
  return if entry.valid==self.rules.raceAttempts then entry.combined else nil
 end
 return entry.best
end

function Race:standings(now,official)
 local result={}
 for _,entry in self.entries do table.insert(result,entry) end
 local first=self.rules.raceOutcome=="First" or self.rules.raceOutcome=="FirstTeam"
 local function metric(entry)
  return if first then entry.finishedAt else self:time(entry)
 end
 table.sort(result,function(a,b)
  local ta,tb=metric(a),metric(b)
  if ta~=tb then return (ta or math.huge)<(tb or math.huge) end
  if not ta and not official then
   if #a.laps~=#b.laps then return #a.laps>#b.laps end
   if a.progress~=b.progress then return a.progress>b.progress end
   local sa,sb=a.segment or -1,b.segment or -1
   if sa~=sb then return sa>sb end
  end
  return a.id<b.id
 end)
 local rows={}
 for index,entry in result do
  local previous=result[index-1]
  local time=metric(entry)
  local place=if official and not time then nil elseif official and self.rules.raceTies=="Shared" and previous and metric(previous)==time then rows[index-1].place else index
  table.insert(rows,{id=entry.id,team=entry.team,place=place,status=entry.status,reason=entry.reason,attempt=entry.attempt,
   lap=math.min(self.rules.raceLaps,#entry.laps+1),completedLaps=#entry.laps,checkpoints=entry.progress,
   nextCheckpoint=self.course[entry.progress+1].name,nextPosition=self.course[entry.progress+1].position,penalty=entry.penalty,best=entry.best,bestLap=entry.bestLap,
   elapsed=if entry.status=="Racing" then now-entry.started else nil,
   lapElapsed=if entry.status=="Racing" then now-entry.lapStart else nil,
   countdown=if entry.status=="Waiting" then math.max(0,entry.release-now) else nil,
   adjusted=self:time(entry),attempts=if official then entry.attempts else nil})
 end
 return rows
end

function Race:outcome(now,ctx,force)
 local rules=self.rules
 local teams={}
 local pending=false
 local teamFinished=false
 for _,entry in self.entries do
  local active=entry.status=="Waiting" or entry.status=="Racing" or entry.status=="Between attempts"
  pending=pending or active
  if entry.team then
   local team=teams[entry.team] or {time=0,finish=0,complete=true}
   teams[entry.team]=team
   local adjusted=self:time(entry)
   team.complete=team.complete and adjusted~=nil
   team.time+=adjusted or 0
   team.finish=math.max(team.finish,entry.finishedAt or 0)
  end
 end
 for _,team in teams do teamFinished=teamFinished or team.complete end
 local first=if rules.raceOutcome=="FirstTeam" then teamFinished else rules.raceOutcome=="First" and self.firstFinish~=nil
 if first then self.decidedAt=self.decidedAt or now end
 local endEarly=self.decidedAt and (rules.raceFinishPolicy=="Immediate" or (rules.raceFinishPolicy=="Grace" and now>=self.decidedAt+rules.raceGrace))
 local composed=false
 for _,goal in self.config.mode.goals or {} do
  if goal.kind=="FinishRace" and goal.endsMatch then composed=true;break end
 end
 if not force and now<rules.raceDuration and (composed or (not endEarly and (pending or rules.raceFinishPolicy=="TimeLimit"))) then return nil end
 for _,entry in self.entries do
  if entry.status=="Waiting" or entry.status=="Racing" or entry.status=="Between attempts" then
   local reason=if force then "Match ended" elseif endEarly then "Finishing window closed" else "Race time limit"
   if entry.status~="Between attempts" then self:completeAttempt(entry,now,ctx,"DNF",reason) end
   entry.status=if self:time(entry) then "Finished" else "DNF"
   if entry.status=="DNF" then entry.reason=reason end
  end
 end
 local rows=self:standings(now,true)
 local winnerTeam,winnerParticipant,draw
 local teamRows={}
 if rules.raceOutcome=="FirstTeam" or rules.raceOutcome=="TeamTime" then
  local best=math.huge
  local keys={}
  for team in teams do table.insert(keys,team) end
  table.sort(keys)
  for _,id in keys do
   local team=teams[id]
   local value=if rules.raceOutcome=="FirstTeam" then team.finish else team.time
   table.insert(teamRows,{id=id,adjusted=if team.complete then value else nil})
   if team.complete and value<best then best,winnerTeam,draw=value,id,false
   elseif team.complete and value==best and rules.raceTies=="Shared" then draw=true end
  end
  table.sort(teamRows,function(a,b) if a.adjusted==b.adjusted then return a.id<b.id end;return (a.adjusted or math.huge)<(b.adjusted or math.huge) end)
  for index,row in teamRows do
   if row.adjusted then
    local previous=teamRows[index-1]
    row.place=if rules.raceTies=="Shared" and previous and previous.adjusted==row.adjusted then previous.place else index
   end
  end
  if draw then winnerTeam=nil end
 elseif rows[1] and rows[1].place==1 then
  draw=rows[2] and rows[2].place==1 or false
  if not draw then winnerParticipant=rows[1].id end
 end
 return {kind="Match",result={winnerTeam=winnerTeam,winnerParticipant=winnerParticipant,draw=draw==true,
  reason="Race complete",race={rows=rows,teams=teamRows,laps=rules.raceLaps,attempts=rules.raceAttempts,official=true}}}
end

function Race:view(now,countdown)
 local rows=self:standings(now,false)
 if countdown then
  for _,row in rows do if row.countdown then row.countdown+=countdown end end
 end
 return {rows=rows,laps=self.rules.raceLaps,attempts=self.rules.raceAttempts,
  remaining=math.max(0,self.rules.raceDuration-now),official=false}
end

function Race:own(id,now)
 local entry=self.byId[id]
 if not entry then return nil end
 local info=self.rules.raceCourseInfo
 local nextGate=self.course[entry.progress+1]
 return {status=entry.status,authorized=self:authorized(id),lap=math.min(self.rules.raceLaps,#entry.laps+1),
  total_laps=self.rules.raceLaps,attempt=entry.attempt,total_attempts=self.rules.raceAttempts,
  elapsed=if entry.started then now-entry.started else 0,completed=entry.status=="Finished",
  recovery_available=entry.progress>0 and self.recoverable[self.course[entry.progress].id]==true,
  next_checkpoint=if info~="None" then nextGate else nil,
  route=if info=="Route" or info=="Static" then self.course else nil,
  start=if info=="Route" or info=="Static" then entry.startPosition else nil,
  finish=if info=="Route" or info=="Static" then self.course[#self.course].position else nil,
  terrain=if info=="Static" then self.terrain else nil,
  bounds=if info=="Static" then self.bounds else nil}
end

return Race
