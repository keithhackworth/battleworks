local ContactEffects=require(game.ReplicatedStorage.Shared.AssetContactEffects)
local Markers=require(game.ReplicatedStorage.Shared.GameplayMarkers)
local Records=require(script.Parent.ArenaRecords)
local Goals=require(script.Parent.ArenaGoals)
-- Match execution owns no Roblox players, storage, or workspace. Its host owns
-- those resources and supplies an already resolved, authorized configuration.
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Race=require(script.Parent.ArenaRace)
local Rewards=require(script.Parent.RewardPolicy)
local RewardActivity=require(script.Parent.ArenaRewardActivity)
local Match={}
Match.__index=Match

local transitions={
 Initialized={Preparing=true},Preparing={LoadingWorld=true},LoadingWorld={Deploying=true},
 Deploying={Countdown=true},Countdown={Active=true},Active={RoundComplete=true,MatchComplete=true},
 RoundComplete={RoundReset=true,MatchComplete=true},RoundReset={Countdown=true},
 MatchComplete={Cleanup=true},Cancelled={Cleanup=true},Cleanup={Results=true},
}
local classes={EditorTest=true,Private=true,Casual=true,Competitive=true}
local participantKinds={Player=true,Bunny=true,Stationary=true}
local events={
 ParticipantSpawned=true,ItemCollected=true,ObjectiveCaptured=true,TankDamaged=true,TankDestroyed=true,TankRespawned=true,PlayerEliminated=true,
 AssetDamaged=true,AssetDestroyed=true,AssetRestored=true,DamageRejected=true,ObjectiveCompleted=true,OccupancySample=true,CheckpointExited=true,ZoneEntered=true,ZoneExited=true,
 RaceEarlyInput=true,AssetContacted=true,CheckpointCrossed=true,CheckpointStarted=true,CheckpointProgressReset=true,RaceCompleted=true,ScoreChanged=true,RoundCompleted=true,
}
Match.events=table.freeze(events)

local function immutable(value)
 if type(value)~="table" then
  assert(value==nil or type(value)=="string" or type(value)=="boolean" or Data.finite(value),"Expected serializable match data")
  return value
 end
 local copy={}
 for key,child in value do
  assert(type(key)=="string" or Data.finite(key),"Invalid match data key")
  copy[key]=immutable(child)
 end
 return table.freeze(copy)
end

local function configuration(input)
 assert(Data.id(input.id) and classes[input.classification],"Invalid match identity or classification")
 assert(input.publicationId==nil or Data.id(input.publicationId),"Invalid published game identity")
 assert(input.privateStartDelay==nil or (input.classification=="Private" and Data.finite(input.privateStartDelay)
  and input.privateStartDelay%1==0 and input.privateStartDelay>=0 and input.privateStartDelay<=30),"Invalid private start delay")
 assert(not input.testPossession or input.classification=="EditorTest","Possession requires an editor test")
 assert(type(input.world)=="table" and type(input.world.document)=="table" and type(input.world.version)=="string","Match needs a pinned world snapshot")
 assert(type(input.mode)=="table" and Data.id(input.mode.id) and type(input.rules)=="table","Match needs a resolved mode and rules")
 assert(type(input.teams)=="table","Match needs a participant format")
 local individual=next(input.teams)==nil
 Data.array(input.participants,1024)
 if individual then
  local min,max=input.minPlayers,input.maxPlayers
  assert(Data.finite(min) and Data.finite(max) and min%1==0 and max%1==0 and min>=1 and min<=max
   and #input.participants>=min and #input.participants<=max,"Invalid individual participant count")
 end
 local counts,users,ids={},{},{}
 for team,capacity in input.teams do
  assert(Data.id(team) and Data.finite(capacity) and capacity%1==0 and capacity>=1,"Invalid match team")
  counts[team]=0
 end
 if input.teamOrder then
  Data.ids(input.teamOrder,64)
  for _,team in input.teamOrder do assert(counts[team]~=nil,"Unknown team in competition order") end
  for team in counts do assert(table.find(input.teamOrder,team),"Missing team in competition order") end
 end
 for team,relationships in input.teamRelationships or {} do
  assert(counts[team]~=nil and type(relationships)=="table","Unknown team relationship source")
  for other,relationship in relationships do
   assert(team~=other and counts[other]~=nil and table.find({"Hostile","Allied","Neutral"},relationship)
    and input.teamRelationships[other] and input.teamRelationships[other][team]==relationship,"Invalid or asymmetric team relationship")
  end
 end
 assert(#input.participants>0,"Match needs participants")
 for _,participant in input.participants do
  assert(Data.id(participant.id) and not ids[participant.id] and participantKinds[participant.kind]
   and (if individual then participant.team==nil else counts[participant.team]~=nil) and type(participant.tank)=="table","Invalid or repeated participant")
  if not individual then
   counts[participant.team]+=1
   assert(counts[participant.team]<=input.teams[participant.team],"Team exceeds capacity: "..participant.team)
  end
  if participant.kind=="Player" then
   local userId=participant.userId
   assert(Data.finite(userId) and userId%1==0 and userId>0 and not users[userId],"Invalid or repeated player")
   users[userId]=true
  else
   assert(participant.userId==nil,"Only players have UserIds")
  end
  ids[participant.id]=true
 end
 local snapshot=table.clone(input)
 snapshot.rewardEligible=input.classification=="Competitive" and input.rewardEligible==true
 if not snapshot.rewardPolicy or input.classification=="EditorTest" then
  local channel=if input.classification=="Private" then "Private" elseif input.classification=="EditorTest" then nil else "Public"
  snapshot.rewardPolicy=Rewards.pin(channel,input.mode.id,input.publicationId~=nil)
 end
 return immutable(snapshot)
end
Match.configuration=configuration

function Match.new(input,runtime,host)
 assert(type(runtime)=="table" and type(runtime.evaluate)=="function","Playable mode requires a completion evaluator")
 assert(type(host)=="table" and type(host.cleanup)=="function","Match host must supply cleanup")
 local self=setmetatable({config=configuration(input),runtime=runtime,host=host,run=0,state="Initialized"},Match)
 return self
end

function Match:record(kind,detail)
 if self.diagnosticMetrics then self.diagnosticMetrics.matchHistoryWrites+=1 end
 local history=self.history
 if #history>=64 then table.remove(history,1) end
 table.insert(history,{kind=kind,detail=immutable(detail),time=self.elapsed,round=self.round})
 if self.host.checkpointTrace and (kind:sub(1,10)=="Checkpoint" or kind=="ScoreChanged") then
  local ok,reason=pcall(self.host.checkpointTrace,kind,detail,self.elapsed,self.round)
  if not ok and not self.checkpointTraceFailure then
   self.checkpointTraceFailure=true
   warn("[BattleWorks Arena checkpoints] Trace formatting failed: "..tostring(reason))
  end
 end
end

function Match:transition(state)
 assert((transitions[self.state] and transitions[self.state][state]) or
  (state=="Cancelled" and not self.terminal and self.state~="Results"),"Invalid Arena transition: "..self.state.." → "..state)
 self.state=state
 self:record("State",state)
end

function Match.forViewer(view,actor)
 if not view or not actor then return view end
 local viewer=(view.viewers or {})[tostring(actor)]
 local function relevant(goals)
  local visible={}
  for _,goal in goals or {} do
   if goal.kind=="Everyone" or (viewer and ((goal.kind=="Team" and goal.subject==viewer.team)
    or (goal.kind=="Participant" and goal.subject==viewer.id))) then table.insert(visible,goal) end
  end
  return visible
 end
 local filtered=table.clone(view)
 filtered.viewers=nil
 filtered.raceViewer=viewer and viewer.id or nil
 filtered.viewerTeam=not view.individual and viewer and viewer.team or nil
 local function visibleRace(race)
  if not race or not race.rows then return race end
  local reading=table.clone(race)
  reading.rows={}
  for _,row in race.rows do
   local rowView=table.clone(row)
   if not viewer or row.id~=viewer.id or view.hideRaceCourse then
    rowView.nextPosition=nil;rowView.nextCheckpoint=nil
   end
   table.insert(reading.rows,rowView)
  end
  return reading
 end
 filtered.race=visibleRace(view.race)
 filtered.hideRaceCourse=nil
 filtered.assets=view.visibleAssets and view.visibleAssets[if view.testPossession and viewer then viewer.id else tostring(actor)]
 filtered.testPossession=nil
 filtered.visibleAssets=nil
 filtered.goals=relevant(view.goals)
 filtered.individualScores={}
 if viewer and view.individualScores and view.individualScores[viewer.id]~=nil then
  filtered.individualScores[viewer.id]=view.individualScores[viewer.id]
 end
 if view.results then
  filtered.results=table.clone(view.results)
  filtered.results.goals=relevant(view.results.goals)
  filtered.results.race=visibleRace(view.results.race)
  filtered.results.rewards=nil
  filtered.results.myReward=view.results.rewards and view.results.rewards[tostring(actor)]
 end
 return filtered
end

function Match:view(actor,controlledSlot)
 local viewers={}
 for _,slot in self.config.participants do
  if slot.userId then viewers[tostring(slot.userId)]={id=slot.id,team=slot.team} end
 end
 if self.config.testPossession and controlledSlot and actor==self.config.hostUserId then
  for _,slot in self.config.participants do
   if slot.id==controlledSlot then viewers[tostring(actor)]={id=slot.id,team=slot.team};break end
  end
 end
 return Match.forViewer({testPossession=self.config.testPossession,id=self.config.id,modeName=self.config.mode.name or self.config.mode.id,run=self.run,state=self.state,round=self.round,time=self.elapsed,teamNames=self.config.teamNames,
  hideRaceCourse=self.config.rules.raceCourseInfo=="None",
  controlClocks=if self.results then self.results.controlClocks else Goals.controlClocks(self.goals),
  race=if self.results then self.results.race elseif self.race then self.race:view(self.roundElapsed,if self.state=="Countdown" then self.countdown else nil) else nil,roundTime=self.roundElapsed,individual=next(self.config.teams)==nil,countdown=self.countdown,scores=table.clone(self.scores or {}),presentation=self.presentation,individualScores=table.clone(self.individualScores or {}),viewers=viewers,visibleAssets=self.visibleAssets,goals=if self.results then self.results.goals else Goals.progress(self.goals),results=self.results},actor)
end

function Match:diagnostics()
 local view=self:view()
 view.snapshot=self.config.world.version
 view.mode=self.config.mode
 view.rules=self.config.rules
 view.participants={}
 for _,participant in self.config.participants do
  table.insert(view.participants,{id=participant.id,userId=participant.userId,kind=participant.kind,team=participant.team,
   status=(self.participantStatus or {})[participant.id]})
 end
 view.events=table.clone(self.history or {})
 return view
end

function Match:context()
 local selfMatch=self
 return {
  config=self.config,state={},
  relationship=function(first,second)
   if first==nil or second==nil then return "Neutral" end
   if first==second then return "Allied" end
   local relationships=selfMatch.config.teamRelationships
   return (relationships and relationships[first] and relationships[first][second]) or selfMatch.config.mode.teamRelationship or "Hostile"
  end,
  checkpointAttempt=function(id) return Goals.checkpointAttempt(selfMatch.goals,id) end,
  suppressEnvironmentalCredit=function(id,life) selfMatch.zoneSuppression[id]=life end,
  recordZoneCredit=function(id,life,zone)
   local record=selfMatch.combinedZoneCredits[id]
   if not record or record.life~=life then record={life=life,zones={}};selfMatch.combinedZoneCredits[id]=record end
   record.zones[zone]=true
  end,
  environmentalCreditSuppressed=function(id,life) return life~=nil and selfMatch.zoneSuppression[id]==life end,
  newCheckpointAttempt=function()
   selfMatch.checkpointAttemptSerial=(selfMatch.checkpointAttemptSerial or 0)+1
   return selfMatch.checkpointAttemptSerial
  end,
  goalEvent=function(event)
   RewardActivity.event(selfMatch.rewardActivity,selfMatch.config,event)
   Goals.event(selfMatch.goals,event,selfMatch.diagnosticMetrics)
  end,
  note=function(kind,details) selfMatch:record(kind,details) end,
  respawn=function(id)
   if not selfMatch.host.respawn then return false,"Host does not provide respawns" end
   local spawned,reason=selfMatch.host.respawn(selfMatch.contextValue,id)
   if spawned then Goals.event(selfMatch.goals,{kind="TankRespawned",participant=id}) end
   return spawned,reason
  end,
  raceRespawn=function(id,checkpoint)
   if not selfMatch.host.raceRespawn then return false end
   local success=selfMatch.host.raceRespawn(selfMatch.contextValue,id,checkpoint)
   if success then
    Goals.event(selfMatch.goals,{kind="TankRespawned",participant=id})
    selfMatch:hook("raceRespawned",id)
   end
   return success
  end,
  raceResetWorld=function() selfMatch:hostCall("raceResetWorld") end,
  view=function() return selfMatch:view() end,
  scores=function(individual) return table.clone(if individual and next(selfMatch.config.teams) then selfMatch.individualScores else selfMatch.scores) end,
  score=function(id,delta,reason,individual)
   local started=if selfMatch.diagnosticMetrics then os.clock() else nil
   local scores=if individual and next(selfMatch.config.teams) then selfMatch.individualScores else selfMatch.scores
   assert(selfMatch.state=="Active" and scores[id]~=nil and Data.finite(delta),"Invalid Arena score update")
   local value=scores[id]+delta
   assert(Data.finite(value),"Arena score exceeds numeric bounds")
   scores[id]=value
   selfMatch:record("ScoreChanged",{subject=id,team=if individual then nil else id,delta=delta,score=value,reason=reason})
   if selfMatch.diagnosticMetrics then
    selfMatch.diagnosticMetrics.scoreUpdates+=1
    selfMatch.diagnosticMetrics.scoreUpdateSeconds+=os.clock()-started
   end
  end,
  present=function(data) selfMatch.presentation=immutable(data) end,
  status=function(id,status)
   assert(selfMatch.participantStatus[id]~=nil and type(status)=="string" and #status<=80,"Invalid participant status")
   selfMatch.participantStatus[id]=status
  end,
 }
end

function Match:hook(name,...)
 local callback=self.runtime[name]
 if callback then return callback(self.contextValue,...) end
end

function Match:connectionChanged(id,connected)
 local evidence=self.rewardActivity and self.rewardActivity[id]
 if evidence then evidence.connected=connected end
 if self.race then self.race:connection(id,connected,self.roundElapsed,self.contextValue,false) end
 return self:hook("participantConnectionChanged",id,connected)
end

function Match:participantDisconnected(id)
 local evidence=self.rewardActivity and self.rewardActivity[id]
 if evidence then evidence.connected=false;evidence.abandoned=true end
 if self.race then return self.race:connection(id,false,self.roundElapsed,self.contextValue,true) end
 return self:hook("participantDisconnected",id)
end

function Match:hostCall(name,...)
 local callback=self.host[name]
 if callback then
  local accepted,reason=callback(self.contextValue,...)
  assert(accepted~=false,reason or "Match host rejected "..name)
  return accepted
 end
end

function Match:finish(result,cancelled)
 if self.terminal then return false end
 if cancelled then self:transition("Cancelled") else self:transition("MatchComplete") end
 self.terminal=true
 local collected=table.clone(result)
 if self.race and not collected.race and not cancelled then
  collected.race=self.race:outcome(self.roundElapsed,self.contextValue,true).result.race
 end
 collected.cancelled=cancelled
 collected.duration=collected.duration or self.activeElapsed or 0
 collected.authoritativeDuration=self.activeElapsed or 0
 collected.scores=table.clone(self.scores)
 collected.individualScores=table.clone(self.individualScores)
 collected.rounds=table.clone(self.roundResults)
 collected.goals=Goals.progress(self.goals)
 collected.controlClocks=Goals.controlClocks(self.goals)
 local measurements=self.runtime.measurements
 if measurements and not cancelled then
  local measured,values=pcall(measurements,self.contextValue)
  if measured then collected.performance=values else self:record("MetricError",tostring(values)) end
 end
 collected.competitiveRecord=Records.result(self.config,collected)
 self.rewardPlan=Rewards.plan(self.config,collected,self.rewardActivity,os.time())
 if self.onRewardPlan then self.onRewardPlan(self.rewardPlan) end
 collected.rewards=self.rewardPlan.views
 collected.rewardEligible=next(self.rewardPlan.awards)~=nil
 local ok,detail=pcall(self.hook,self,"results",immutable(collected))
 if ok then collected.mode=detail else self:record("Error",tostring(detail)) end
 local sealed,results=pcall(immutable,collected)
 if not sealed then
  self:record("Error",tostring(results))
  collected.mode=nil
  results=immutable(collected)
 end
 self.results=results
 self:transition("Cleanup")
 local runtimeOK,runtimeError=pcall(self.hook,self,"cleanup")
 local hostOK,hostError=pcall(self.hostCall,self,"cleanup")
 self.cleanupFailed=not runtimeOK or not hostOK
 if not runtimeOK then self:record("Error",tostring(runtimeError)) end
 if not hostOK then self:record("Error",tostring(hostError)) end
 self.goals,self.zoneSuppression,self.assetContactCredits,self.combinedZoneCredits,self.race=nil,nil,nil,nil,nil
 if self.scoringZoneEffects then self.scoringZoneEffects:reset();self.scoringZoneEffects=nil end
 self.pendingEventEvaluation=nil
 self.occupancyVolumes,self.checkpointVolumes,self.checkpointVolumeGroups,self.scoringZoneGroups=nil,nil,nil,nil
 self:transition("Results")
 return true
end

function Match:guard(callback)
 if self.busy then return false,"Arena operation already running" end
 self.busy=true
 local ok,result=pcall(callback)
 if not ok and self.run>0 and not self.terminal then
  local detail=tostring(result)
  self:record("Error",detail)
  self.executionFailure={state=self.state,detail=detail}
  self:finish({reason="Match execution failed"},true)
 end
 self.busy=false
 if not ok then return false,tostring(result) end
 return result~=false
end

function Match:beginRound()
 self.round+=1
 self.assetContactCredits={}
 self.combinedZoneCredits={}
 if self.scoringZoneEffects then self.scoringZoneEffects:reset() end
 self.zoneSuppression={}
 self.roundElapsed=0
 local seconds=if self.race then self.config.rules.raceCountdown else self:hook("countdown",self.round) or 0
 assert(Data.finite(seconds) and seconds>=0,"Invalid countdown")
 self.countdown=seconds+(if self.round==1 then self.config.privateStartDelay or 0 else 0)
 self:transition("Countdown")
end

local function initialize(self)
 self.pendingTestOutcome=nil
 return self:guard(function()
  self.run+=1
  self.elapsed,self.roundElapsed,self.round,self.activeElapsed=0,0,0,0
  self.history,self.roundResults,self.scores,self.participantStatus,self.individualScores={},{},{},{},{}
  self.checkpointTraceFailure=nil
  self.terminal,self.cleanupFailed,self.results,self.presentation=false,false,nil,nil
  self.executionFailure=nil
 self.visibleAssets,self.nextAssetObservation=nil,nil
 self.rewardActivity=RewardActivity.new(self.config.participants);self.rewardPlan=nil
  for team in self.config.teams do self.scores[team]=0 end
  for _,participant in self.config.participants do
   self.participantStatus[participant.id]="Preparing"
   if not participant.team then self.scores[participant.id]=0 else self.individualScores[participant.id]=0 end
  end
  self.goals=nil
  self.race=Race.new(self.config)
  self.contextValue=self:context()
  self.goals=Goals.new(self.contextValue,self.runtime.defaultDestructionScoring==true and not self.race)
  self:record("State","Initialized")
  self:hook("initialize")
  self:transition("Preparing");self:hostCall("prepare")
  self:transition("LoadingWorld");self:hostCall("load")
  self:transition("Deploying")
  for _,participant in self.config.participants do
   self:hostCall("deploy",participant)
   self.participantStatus[participant.id]="Deployed"
   self:hook("deploy",participant)
  end
  self:beginRound()
 end)
end

function Match:start()
 if self.run>0 or self.state~="Initialized" then return false,"Match already initialized" end
 return initialize(self)
end

function Match:evaluate()
 local outcome=self.pendingTestOutcome or Goals.evaluate(self.goals)
 if not outcome then
  if self.race then outcome=self.race:outcome(self.roundElapsed,self.contextValue) else outcome=self:hook("evaluate") end
 end
 if outcome==nil then return end
 if self.config.testPossession and self.host.deathSequenceActive and self.host.deathSequenceActive() then
  self.pendingTestOutcome=immutable(outcome)
  return
 end
 self.pendingTestOutcome=nil
 if self.race and outcome.result then
  local result=outcome.result
  self:record("OutcomeEvaluated",{kind=outcome.kind,winnerParticipant=result.winnerParticipant,
   winnerTeam=result.winnerTeam,draw=result.draw,reason=result.reason})
 else self:record("OutcomeEvaluated",{kind=outcome.kind,result=outcome.result}) end
 assert(type(outcome)=="table" and (outcome.kind=="Round" or outcome.kind=="Match"),"Invalid match outcome")
 local payload=outcome.result or {}
 if self.config.mode.goalOutcome=="SharedMission" and (outcome.kind=="Match" or outcome.final==true) and payload.success==nil then
  payload={success=false,reason=payload.reason or "Mission ended before all requirements were met"}
 end
 local result=immutable(payload)
 if result.winnerTeam then assert(self.config.teams[result.winnerTeam],"Unknown winning team") end
 if result.winnerParticipant then assert(self.participantStatus[result.winnerParticipant],"Unknown winning participant") end
 assert((not result.draw or not (result.winnerTeam or result.winnerParticipant)) and
  not (result.winnerTeam and result.winnerParticipant),"Conflicting Arena result")
 if outcome.kind=="Match" then self:finish(result,false);return end
 self:transition("RoundComplete")
 table.insert(self.roundResults,result)
 self:record("RoundCompleted",result)
 self:hook("roundComplete",result)
 if outcome.final==true then self:finish(result,false);return end
 self:transition("RoundReset")
 self:hostCall("resetRound")
 self:hook("resetRound")
 self:beginRound()
end

function Match:step(dt)
 if not Data.finite(dt) or dt<0 or (self.state~="Countdown" and self.state~="Active") then return false end
 return self:guard(function()
  if self.state=="Countdown" and self.host.ready and not self.host.ready(self.contextValue) then return false end
  if self.pendingTestOutcome then self:evaluate();return end
  self.elapsed+=dt
  if self.state=="Countdown" then
   self.countdown=math.max(0,self.countdown-dt)
   if self.countdown==0 then
    self:transition("Active")
    if self.round==1 then self:hook("start") end
    self:hook("startRound",self.round)
    if self.race then self.race:tick(0,self.contextValue) end
    for _,participant in self.config.participants do
     Goals.event(self.goals,{kind="ParticipantSpawned",participant=participant.id,team=participant.team})
    end
   end
  else
   self.roundElapsed+=dt
   self.activeElapsed+=dt
   for _,evidence in self.rewardActivity do
    if evidence.connected and not evidence.abandoned then evidence.active+=dt end
   end
   self:hook("step",dt)
   if self.race then self.race:tick(self.roundElapsed,self.contextValue) end
   Goals.tick(self.goals,dt)
   self:evaluate()
  end
 end)
end

function Match:assetContact(event)
 local details=event.details
 if not details or not event.participant then return end
 if not self.assetContacts then
  self.assetContacts={}
  for _,object in self.config.world.document.objects or {} do
   if object.contactEffects then self.assetContacts[object.id]=ContactEffects.validate(object.contactEffects) end
  end
  for _,marker in Markers.list(self.config.world.document) do
   if marker.kind=="ScoringZone" and marker.contactEffects and (not marker.modeId or marker.modeId==self.config.mode.id) then
    self.assetContacts[marker.id]=ContactEffects.validate(marker.contactEffects)
   end
  end
 end
 local config=self.assetContacts[details.assetId]
 if not config then return end
 for _,slot in self.config.participants do
  if slot.id==event.participant and not ContactEffects.accepts(config,slot.team) then return end
 end
 local byParticipant=self.assetContactCredits[event.participant] or {}
 self.assetContactCredits[event.participant]=byParticipant
 local tracker=byParticipant[details.assetId] or {}
 byParticipant[details.assetId]=tracker
 local attempt=Goals.checkpointAttempt(self.goals,event.participant)
 if self.config.teams[config.scoreTeam] and ContactEffects.score(config,tracker,details.began,attempt,details.life,self.elapsed) then
  self.contextValue.score(config.scoreTeam,config.points,"Asset contact: "..details.assetId)
 end
 if details.began and config.checkpointReset then
  Goals.event(self.goals,{kind="CheckpointProgressReset",participant=event.participant,details={reason="Zone"}})
  self:record("CheckpointProgressReset",{participant=event.participant,assetId=details.assetId})
 end
end

-- The host passes this scoped ingress only to trusted simulation producers.
-- A delayed event from a prior run or round cannot score in a replacement.
function Match:emitBatch(envelopes,metrics,deferEvaluation)
 if self.state~="Active" or self.pendingTestOutcome then return false end
 local previousMetrics=self.diagnosticMetrics
 if metrics then self.diagnosticMetrics=metrics end
 local accepted=self:guard(function()
  local accepted=false
  for _,envelope in envelopes do
   if type(envelope)~="table" or envelope.matchId~=self.config.id or envelope.run~=self.run
    or envelope.round~=self.round or not events[envelope.kind] then continue end
   if envelope.participant and not self.participantStatus[envelope.participant] then continue end
   local event=immutable(envelope)
   RewardActivity.event(self.rewardActivity,self.config,event)
   if self.race then self.race:event(event,self.roundElapsed,self.contextValue) end
   if event.kind=="AssetContacted" then
    self:assetContact(event)
    if event.details and event.details.began then
     self:record(event.kind,event)
     self:hook("event",event)
    end
   else
    if event.kind~="OccupancySample" then self:record(event.kind,event);self:hook("event",event) end
    Goals.event(self.goals,event,self.diagnosticMetrics)
   end
   accepted=true
  end
  if deferEvaluation then
   if accepted then self.pendingEventEvaluation=true end
  elseif accepted or self.pendingEventEvaluation then
   self.pendingEventEvaluation=nil
   self:evaluate()
  end
  return accepted
 end)
 self.diagnosticMetrics=previousMetrics
 return accepted
end

function Match:emit(envelope)
 return self:emitBatch({envelope})
end

function Match:cancel(reason)
 if self.run==0 or self.terminal then return false end
 return self:guard(function() self:finish({reason=type(reason)=="string" and reason or "Cancelled"},true) end)
end

function Match:restart()
 if self.config.classification~="EditorTest" or self.state~="Results" or self.cleanupFailed or self.busy then return false end
 self.state="Initialized"
 return initialize(self)
end

return Match
