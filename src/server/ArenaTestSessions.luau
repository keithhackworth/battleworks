local Checkpoints=require(script.Parent.ArenaCheckpoints)
local Goals=require(script.Parent.ArenaGoals)
local Zones=require(script.Parent.ArenaScoringZones)
local ContactRuntime=require(script.Parent.AssetContactRuntime)
local Destruction=require(script.Parent.ArenaDestruction)
-- Local editor authorization, admission, and diagnostics are host concerns.
-- Private/public hosts can use the same Match engine without these policies.
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Setup=require(script.Parent.ArenaMatchSetup)
local Match=require(script.Parent.ArenaMatch)
local DamagePolicy=require(game.ReplicatedStorage.Shared.ArenaDamagePolicy)
local Teams=require(game.ReplicatedStorage.Shared.ArenaTeams)
local Sessions={}
Sessions.__index=Sessions

local failureStages={
 Initialized="initializing the test",Preparing="preparing the test",LoadingWorld="loading the world",
 Deploying="deploying the tanks",Countdown="waiting for the test to start",Active="running the test",
 RoundComplete="finishing the round",RoundReset="resetting the round",
}

function Sessions.new(options)
 return setmetatable({options=options,matches={},operations={},pendingEvents={},pendingDepartures={}},Sessions)
end

function Sessions:teamIdentity(tank)
 local match=tank.arenaMatchId and self.matches[tank.arenaMatchId]
 local team=tank.arenaTeam
 if match and team and match.config.teams[team] then return team,Teams.name(match.config.teamNames,team) end
 return nil,nil
end

function Sessions:optionsFor(service,actor,developer,input)
 local choices=Setup.options(service,self.options,actor,developer,input)
 return {modes=choices,participants=if #choices>0 and input.readiness~=true and input.quickTest~=true then self.options.participantChoices(actor) else {}}
end

function Sessions:matchFor(actor)
 for _,match in self.matches do
  for _,slot in match.config.participants do if slot.userId==actor then return match end end
 end
end

function Sessions:view(match,actor,developer)
 local host=self.options.possessionHost
 local possession=developer and match.config.testPossession and host and host:possession(actor)
 local view=match:view(actor,possession and possession.id)
 if possession then view.possession=possession end
 local failure=match.executionFailure
 if developer and actor==match.config.hostUserId and match.config.classification=="EditorTest" and failure and view.results then
  local detail=failure.detail
  while true do
   local cleaned,count=detail:gsub("^[^\n]-:%d+:%s*","",1)
   if count==0 then break end
   detail=cleaned
  end
  view.results.reason="Test failed while "..(failureStages[failure.state] or "finishing the test")..". "..detail
 end
 return view
end

function Sessions:start(service,actor,developer,input)
 local previous=self:matchFor(actor)
 assert(not self.operations[actor] and (not previous or (previous.config.classification=="EditorTest"
  and previous.config.hostUserId==actor and previous.state=="Results" and not previous.busy and not previous.cleanupFailed)),
  "An editor test already exists")
 self.operations[actor]=true
 local ok,result=pcall(function()
  local config,runtime=Setup.editor(service,self.options,actor,developer,input)
  for _,slot in config.participants do
   local current=slot.userId and self:matchFor(slot.userId)
   assert(not current or current==previous,"A selected participant is already testing")
  end
  assert(not self.matches[config.id],"Duplicate match ID")
  local host=self.options.createHost(config)
  local match=Match.new(config,runtime,host)
  if previous then
   assert(previous.state=="Results" and not previous.busy and not previous.cleanupFailed,"An editor test already exists")
   if self.matches[previous.config.id]==previous then self.matches[previous.config.id]=nil end
  end
  self.matches[config.id]=match
  local started,reason=match:start()
  if not started and match.state~="Results" then self.matches[config.id]=nil;error(reason,0) end
  return self:view(match,actor,developer)
 end)
 self.operations[actor]=nil
 if not ok then error(result,0) end
 return result
end

function Sessions:request(service,actor,developer,action,input)
 if action=="ArenaTestOptions" then return self:optionsFor(service,actor,developer,input) end
 if action=="ArenaTestStart" then return {match=self:start(service,actor,developer,input)} end
 local match=assert(self:matchFor(actor),"No Arena test for this player")
 assert(match.config.classification=="EditorTest","No Arena test for this player")
 assert(not input.matchId or input.matchId==match.config.id,"Arena test has changed")
 if action=="ArenaTestState" then return {match=self:view(match,actor,developer)} end
 if action=="ArenaTestPossess" then
  assert(developer and match.config.testPossession and match.config.hostUserId==actor and not match.terminal,"Arena developer test possession required")
  Data.keys(input,{matchId=true,direction=true})
  assert(input.matchId==match.config.id and (input.direction==1 or input.direction==-1),"Invalid possession request")
  self.options.possessionHost:cycle(actor,input.direction)
  return {match=self:view(match,actor,developer)}
 end
 if action=="ArenaTestDiagnostics" then
  assert(developer,"Arena developer permission required")
  return {diagnostics=match:diagnostics()}
 end
 assert(match.config.hostUserId==actor,"Only the editor test host can control the match")
 if action=="ArenaTestRestart" then
  assert(not self.operations[actor],"Arena operation already running")
  local previous=match.run
  local restarted,reason=match:restart()
  assert(restarted or (match.state=="Results" and match.run>previous),reason or "This test cannot restart")
  return {match=self:view(match,actor,developer)}
 end
 assert(action=="ArenaTestReturn","Unknown Arena test action")
 if match.state~="Results" then assert(match:cancel("Returned to World Editor"),"Arena operation already running") end
 self.matches[match.config.id]=nil
 return {}
end

function Sessions:leaveForQueue(actor)
 local match=self:matchFor(actor)
 if not match then return true end
 if match.config.classification~="EditorTest" then return match.terminal==true end
 if not match.terminal and not match:cancel("A participant switched to matchmaking") then return false end
 self.matches[match.config.id]=nil
 return true
end

function Sessions:cancelParticipant(actor,reason)
 local match=self:matchFor(actor)
 if match and not match.terminal then match:cancel(reason) end
end

function Sessions:step(dt,metrics)
 for actor in self.pendingDepartures do
  local match=self:matchFor(actor)
  if not match or not match.busy then
   self.pendingDepartures[actor]=nil
   self:depart(actor)
  end
 end
 self:flushEvents(metrics)
 for _,match in self.matches do
  if match.config.testPossession and not match.terminal and self.options.possessionHost then
   self.options.possessionHost:updatePossession(match.config.hostUserId)
  end
  local started=if metrics then os.clock() else nil
  local previousMetrics=match.diagnosticMetrics
  if metrics then match.diagnosticMetrics=metrics end
  match:step(dt)
  match.diagnosticMetrics=previousMetrics
  if metrics then
   metrics.matchSteps+=1
   metrics.matchStepSeconds+=os.clock()-started
  end
 end
end

function Sessions:flushEvents(metrics,deferEvaluation)
 local pending=self.pendingEvents
 self.pendingEvents={}
 local groups={}
 for _,event in pending do
  groups[event.matchId]=groups[event.matchId] or {}
  table.insert(groups[event.matchId],event)
 end
 for id,events in groups do
  local match=self.matches[id]
  if match then match:emitBatch(events,metrics,deferEvaluation) end
 end
 if not deferEvaluation then
  for _,match in self.matches do
   if match.pendingEventEvaluation then match:emitBatch({},metrics) end
  end
 end
end

function Sessions:combat(attacker,target)
 local id=attacker and attacker.matchId
 if not target.arenaMatchId then return id==nil end
 local match=self.matches[target.arenaMatchId]
 if not match or match.state~="Active" or id~=target.arenaMatchId or match.config.rules.weaponDamage==false then return false end
 if match.race and not match.race:authorized(target.arenaParticipant) then return false end
 local decision=match:hook("canDamage",attacker.participant,target.arenaParticipant)
 if decision~=nil then return decision==true end
 local category=if attacker.participant==target.arenaParticipant then "Self"
  elseif match.contextValue.relationship(attacker.team,target.arenaTeam)=="Allied" then "Friendly" else "Opponents"
 local policy=DamagePolicy.permits(DamagePolicy.choice(match.config,attacker.team,"projectileTanks"),category)
 if policy~=nil then
  if not policy then self:queueEvent(id,"DamageRejected",attacker.participant,{target=target.arenaParticipant,source="Projectile",category=category}) end
  return policy
 end
 local first,second
 for _,slot in match.config.participants do
  if slot.id==attacker.participant then first=slot end
  if slot.id==target.arenaParticipant then second=slot end
 end
 if not first or not second or match.config.rules.weapons==false then return false end
 if first==second then return true end
 if not first.team and not second.team then return match.config.rules.weapons~=false end
 local relation=match.contextValue.relationship(first.team,second.team)
 return relation=="Hostile" or (relation=="Allied" and match.config.rules.friendlyFire==true)

end

function Sessions:canDamageAsset(attacker,id,source)
 local match=self.matches[attacker.matchId]
 if not match or match.state~="Active" or (source~="Collision" and match.config.rules.weaponDamage==false) then return false end
 local prefix=if source=="Collision" then "collision" else "projectile"
 local group=DamagePolicy.choice(match.config,attacker.team,prefix.."ObjectiveGroup")
 local category=if DamagePolicy.assetIsObjective(match.config,id,if group~="Default" then group else nil) then "Objective" else "NonObjective"
 local policy=DamagePolicy.permits(DamagePolicy.choice(match.config,attacker.team,prefix.."Assets"),category)
 return if source=="Collision" then policy==true else policy~=false
end

function Sessions:environmentDamage(tank)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" then return false end
 local policy=DamagePolicy.choice(match.config,tank.arenaTeam,"environmentTanks")
 return policy~="Deny" and match.config.rules.contactDamage~=false
end

function Sessions:collisionDamage(first,second)
 local match=self.matches[first.arenaMatchId]
 if not match or match.state~="Active" or first.arenaMatchId~=second.arenaMatchId then return false end
 local category=if match.contextValue.relationship(first.arenaTeam,second.arenaTeam)=="Allied" then "Friendly" else "Opponents"
 return DamagePolicy.permits(DamagePolicy.choice(match.config,first.arenaTeam,"collisionTanks"),category)~=false
end

function Sessions:gameplayRules(matchId)
 local match=self.matches[matchId]
 if match and match.state=="Active" then return match.config.rules end
end

function Sessions:affiliation(source,target)
 if not source.arenaMatchId and not target.arenaMatchId then return nil end
 if source.arenaMatchId~=target.arenaMatchId then return "neutral" end
 local match=self.matches[source.arenaMatchId]
 if not match or not match.contextValue then return "neutral" end
 if not source.arenaTeam and not target.arenaTeam then
  return if match.config.rules.weapons==false then "neutral" else "enemy"
 end
 local relationship=match.contextValue.relationship(source.arenaTeam,target.arenaTeam)
 return if relationship=="Hostile" then "enemy" elseif relationship=="Allied" then "teammate" else "neutral"
end

function Sessions:canFire(tank)
 local match=self.matches[tank.arenaMatchId]
 return match~=nil and match.state=="Active" and (not match.race or match.race:authorized(tank.arenaParticipant)) and match.config.rules.weapons~=false and match:hook("canFire",tank.arenaParticipant)~=false
end

function Sessions:fired(tank)
 local match=self.matches[tank.arenaMatchId]
 if match and match.state=="Active" then match:hook("fired",tank.arenaParticipant) end
end

function Sessions:control(tank,mode)
 if tank.authoredControl and tank.authoredControl~=mode then return false end
 local match=self.matches[tank.arenaMatchId]
 return match~=nil and match:hook("canControl",tank.arenaParticipant,mode)~=false
end

function Sessions:supportDestroyed(tanks,assetId,source,now)
 local match=self.matches[source.matchId]
 if not match or match.state~="Active" then return end
 for _,tank in tanks do Destruction.supportLost(tank,assetId,source,now) end
end

function Sessions:supportCause(tank,now,outside)
 return Destruction.supportCause(tank,now,outside)
end

function Sessions:raceInput(tank,command)
 local match=self.matches[tank.arenaMatchId]
 if not match or not match.race then return true end
 if match.state=="Active" and match.race:authorized(tank.arenaParticipant) then return true end
 if command and ((command.throttle or 0)~=0 or (command.steer or 0)~=0) then
  match.race:event({kind="RaceEarlyInput",participant=tank.arenaParticipant},match.roundElapsed,match.contextValue)
 end
 return false
end

function Sessions:gameObjectives(tank)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.terminal then return nil end
 local id=tank.arenaParticipant
 return Goals.forTank(match.goals,id,tank.arenaTeam,31),if match.race then match.race:own(id,match.roundElapsed) else nil
end

function Sessions:objectiveDirection(tank)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or match.terminal or not tank.occupant
  or tank.state.health<=0 or tank.state.publicRetired or tank.state.waitingForSpawn then return nil end
 local id=tank.arenaParticipant
 if match.race then
  local race=match.race:own(id,match.roundElapsed)
  if race and race.authorized and race.next_checkpoint then return race.next_checkpoint.position end
  return nil
 end
 local key=if match.config.testPossession then id else tostring(tank.occupant)
 local assets=match.visibleAssets and match.visibleAssets[key]
 for _,goal in Goals.forTank(match.goals,id,tank.arenaTeam,64,assets or {},tank.state.position) do
  if goal.target then return goal.target.position end
 end
end

function Sessions:raceInfo(tank)
 local match=self.matches[tank.arenaMatchId]
 if match and match.race then
  return match.race:own(tank.arenaParticipant,match.roundElapsed)
 end
end

function Sessions:checkpoints(tank,from,to)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or not from or tank.state.health<=0 then return end
 if match.race and not match.race:authorized(tank.arenaParticipant) then return end
 if not match.checkpointVolumes then
  match.checkpointVolumes=Checkpoints.compile(match.config)
  if match.host.checkpointTrace then
   local volumes={}
   local names=Checkpoints.names(match.config)
   for _,volume in match.checkpointVolumes do
    table.insert(volumes,{id=volume.id,name=names[volume.key],stage=volume.key,
     center={volume.center.X,volume.center.Y,volume.center.Z},
     size={2*volume.half.X,2*volume.half.Y,2*volume.half.Z}})
   end
   match:record("CheckpointVolumes",{volumes=volumes,routes=Checkpoints.routes(match.config)})
  end
 end
 if #match.checkpointVolumes==0 then return end
 local previous=tank.arenaCheckpointPosition
 if tank.arenaCheckpointRun and (tank.arenaCheckpointRun~=match.run or tank.arenaCheckpointRound~=match.round
  or tank.arenaCheckpointLife~=tank.arenaLife) then previous=nil;from=to end
 tank.arenaCheckpointRun,tank.arenaCheckpointRound,tank.arenaCheckpointLife=match.run,match.round,tank.arenaLife
 tank.arenaCheckpointPosition=to
 if not previous and match.host.checkpointTrace then
  match:record("CheckpointFirstSample",{participant=tank.arenaParticipant,life=tank.arenaLife,position={from.X,from.Y,from.Z}})
 end
 if previous and (from-previous).Magnitude>.05 then
  self:queueEvent(match.config.id,"CheckpointProgressReset",tank.arenaParticipant,{reason="Teleport",distance=(from-previous).Magnitude})
  return
 end
 if match.race then match.race:sample(tank.arenaParticipant,to) end
 local offset=Vector3.new(0,.5,0)
 if not previous and not match.race then
  local occupied={}
  for _,volume in match.checkpointVolumes do
   local key=volume.key or volume.id
   if Checkpoints.contains(volume,from+offset,0) and not table.find(occupied,key) then table.insert(occupied,key) end
  end
  if #occupied>0 then self:queueEvent(match.config.id,"CheckpointStarted",tank.arenaParticipant,{checkpoints=occupied}) end
 end
 if from==to then return end
 if match.host.checkpointTrace then
  for _,volume in match.checkpointVolumes do
   local horizontalFrom=Vector3.new(from.X,volume.center.Y,from.Z)
   local horizontalTo=Vector3.new(to.X,volume.center.Y,to.Z)
   if Checkpoints.entry(volume,horizontalFrom,horizontalTo) and not Checkpoints.entry(volume,from+offset,to+offset) then
    match:record("CheckpointHeightMiss",{participant=tank.arenaParticipant,checkpoint=volume.id,
     fromY=from.Y+offset.Y,toY=to.Y+offset.Y,bottom=volume.center.Y-volume.half.Y,top=volume.center.Y+volume.half.Y})
   end
  end
 end
 local exited=Checkpoints.exits(match.checkpointVolumes,from+offset,to+offset)
 if #exited>0 then self:queueEvent(match.config.id,"CheckpointExited",tank.arenaParticipant,{checkpoints=exited}) end
 match.checkpointVolumeGroups=match.checkpointVolumeGroups or {}
 local groups=match.checkpointVolumeGroups[tank.arenaParticipant]
 if not groups then
  groups=Goals.checkpointVolumeGroups(match.goals,tank.arenaParticipant,match.checkpointVolumes)
  if match.race then
   local racing={raceOnly=true,volumes={}}
   for _,volume in match.checkpointVolumes do
    if table.find(match.race.route,volume.key or volume.id) then table.insert(racing.volumes,volume) end
   end
   table.insert(groups,racing)
  end
  match.checkpointVolumeGroups[tank.arenaParticipant]=groups
 end
 local contacts={}
 for index,group in groups do
  local entries,times=Checkpoints.contacts(group.volumes,from+offset,to+offset)
  for i,ids in entries do table.insert(contacts,{group=group,order=index,time=times[i],ids=ids}) end
 end
 table.sort(contacts,function(a,b) return a.time<b.time or (a.time==b.time and a.order<b.order) end)
 for _,contact in contacts do
  match.checkpointContact=(match.checkpointContact or 0)+1
  local group,ids=contact.group,contact.ids
  local racing
  if group.raceOnly then
   racing={}
   local delta=to-from
   for _,volume in group.volumes do
    if table.find(ids,volume.key) and delta.X*volume.sine-delta.Z*volume.cosine>1e-6
     and Checkpoints.entry(volume,from+offset,to+offset) and not table.find(racing,volume.key) then table.insert(racing,volume.key) end
   end
  end
  self:queueEvent(match.config.id,"CheckpointCrossed",tank.arenaParticipant,{
   checkpoints=ids,raceCheckpoints=racing,contact=match.checkpointContact,goal=group.goal,raceOnly=group.raceOnly})
 end
end

function Sessions:scoringZones(tank,from,to,now,metrics)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or not from or tank.state.health<=0 then return end
 local started=if metrics then os.clock() else nil
 if not match.scoringZoneGroups then
  match.scoringZoneGroups=Zones.compile(match.config)
  for _,volume in Zones.volumes(match.config,{ScoringZone=true}) do
   if volume.contactEffects then
    match.scoringZoneEffects=match.scoringZoneEffects or ContactRuntime.new()
    match.scoringZoneEffects:addZone(volume,volume.contactEffects,workspace)
   end
  end
 end
 if #match.scoringZoneGroups==0 and not match.scoringZoneEffects then
  if metrics then metrics.scoringZoneSeconds+=os.clock()-started end
  return
 end
 local state=tank.arenaScoringZones
 local reset=state and (state.run~=match.run or state.round~=match.round or state.deployment~=tank.arenaLife or (from-state.position).Magnitude>.05)
 if not state or reset then
  state={run=match.run,round=match.round,deployment=tank.arenaLife,groups={}}
  tank.arenaScoringZones=state
  if reset then
   from=to
   if match.scoringZoneEffects then match.scoringZoneEffects.occupants[tank.state]=nil end
  end
 end
 state.position=to
 state.effectFrom=from
 for _,group in match.scoringZoneGroups do
  if metrics then metrics.scoringZoneEvaluations+=1 end
  local progress=state.groups[group.id] or {}
  state.groups[group.id]=progress
  local entered,exited,volume=Zones.sample(group,progress,from,to,now,metrics)
  if exited then
   if metrics then metrics.scoringZoneEvents+=1 end
   self:queueEvent(match.config.id,"ZoneExited",tank.arenaParticipant,{goal=group.id})
  end
  if entered then
   if metrics then metrics.scoringZoneEvents+=1 end
   match.scoringZoneContact=(match.scoringZoneContact or 0)+1
   self:queueEvent(match.config.id,"ZoneEntered",tank.arenaParticipant,{
    goal=group.id,contact=match.scoringZoneContact,deployment=tank.arenaLife,
    effectZone=if volume and volume.contactEffects then volume.id else nil,
   })
  end
 end
 if metrics then metrics.scoringZoneSeconds+=os.clock()-started end
end

-- Resolve scoring events first, but defer the match outcome until the entire
-- simulation step is finished so simultaneous entrants can both score.
function Sessions:applyScoringZoneEffects(tank,body,now,dt,apply,damageEnabled,metrics)
 local match=self.matches[tank.arenaMatchId]
 local runtime=match and match.scoringZoneEffects
 if not runtime or match.state~="Active" or tank.state.health<=0 then return end
 self:flushEvents(metrics,true)
 body.zoneFrom=tank.arenaScoringZones and tank.arenaScoringZones.effectFrom
 runtime:step(body,tank.arenaTeam,now,dt,function(asset,hit,began,damage)
  if damage>=tank.state.health then
   local credit=match.combinedZoneCredits[tank.arenaParticipant]
   if credit and credit.life==tank.arenaLife and credit.zones[asset.id] then
    match.contextValue.suppressEnvironmentalCredit(tank.arenaParticipant,tank.arenaLife)
   end
  end
  apply(runtime,asset,hit,began,damage)
 end,damageEnabled)
 body.zoneFrom=nil
end

function Sessions:occupancy(tanks,dt,now,metrics)
 local started=if metrics then os.clock() else nil
 for id,match in self.matches do
  if match.state~="Active" then continue end
  if not match.occupancyVolumes then
   local wanted={}
   for _,goal in match.config.mode.goals or {} do
    if goal.kind=="ZoneOccupancy" then
     for _,objective in goal.objectives do
      for _,target in match.config.objectives[objective] or {} do wanted[target]=true end
     end
    end
   end
   match.occupancyVolumes={}
   if next(wanted) then
    for key,volume in Zones.volumes(match.config,{OccupancyZone=true,RaceCheckpoint=true}) do
     if wanted[key] then table.insert(match.occupancyVolumes,volume) end
    end
    table.sort(match.occupancyVolumes,function(a,b)return a.id<b.id end)
   end
  end
  if #match.occupancyVolumes==0 then continue end
  if metrics then metrics.objectiveSamples+=1 end
  local sample={zones={},status={},dt=dt,time=now,serial=(match.occupancySerial or 0)+1}
  match.occupancySerial=sample.serial
  for _,volume in match.occupancyVolumes do sample.zones[volume.id]={} end
  local bodies={}
  for _,tank in tanks do if tank.arenaMatchId==id then bodies[tank.arenaParticipant]=tank end end
  for _,slot in match.config.participants do
   local tank=bodies[slot.id]
   if not tank then continue end
   local state=tank.state
   sample.status[slot.id]={team=tank.arenaTeam or slot.team,kind=slot.kind,dead=state.health<=0 or state.publicRetired==true,
    inactive=state.waitingForSpawn==true or state.controlMode=="Parked",
    disconnected=not match.config.testPossession and slot.kind=="Player" and tank.occupant~=slot.userId}
   local position=state.position+Vector3.new(0,.5,0)
   for _,volume in match.occupancyVolumes do
    if metrics then metrics.objectiveZoneQueries+=1 end
    if Checkpoints.contains(volume,position,0) then
     table.insert(sample.zones[volume.id],slot.id)
     if metrics then metrics.objectiveZoneCandidates+=1 end
    end
   end
  end
  self:queueEvent(id,"OccupancySample",nil,sample)
 end
 if metrics then metrics.objectiveSamplingSeconds+=os.clock()-started end
end

function Sessions:assetVisible(tank,record,team,now)
 local scope=record.durability.visibility
 if scope=="All" or (scope~=nil and scope==team) then return true end
 if scope=="Nearby" then
  return (record.model:GetPivot().Position-tank.state.position).Magnitude<=(record.durability.visibilityRange or 80)
 end
 return scope=="Detected" and tank.arenaAssetDetections and (tank.arenaAssetDetections[record.id] or -math.huge)>=now
end

function Sessions:scanAsset(tank,record,now)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or not record.destructible then return nil end
 if record.durability.visibility=="Detected" then
  tank.arenaAssetDetections=tank.arenaAssetDetections or {}
  tank.arenaAssetDetections[record.id]=now+3
 end
 if record.durability.bunnyHealth and self:assetVisible(tank,record,DamagePolicy.teamSlot(match.config,tank.arenaTeam),now) then
  return record.health,record.maxHealth
 end
end

function Sessions:observeAssets(tanks,objects,now)
 if not objects or not objects.matchId then return end
 for id,match in self.matches do
  if id~=objects.matchId or match.state~="Active" or now<(match.nextAssetObservation or 0) then continue end
  match.nextAssetObservation=now+.25
  local visible={}
  for _,tank in tanks do
   if tank.arenaMatchId~=id or not tank.occupant then continue end
   local entries={}
   visible[if match.config.testPossession then tank.arenaParticipant else tostring(tank.occupant)]=entries
   local team=DamagePolicy.teamSlot(match.config,tank.arenaTeam)
   for assetId,record in objects.records do
    if not record.destructible then continue end
    if not self:assetVisible(tank,record,team,now) then continue end
    local position=record.model and record.model:GetPivot().Position
    table.insert(entries,{id=assetId,name=record.name,health=record.health,maximum=record.maxHealth,destroyed=record.destroyed,
     position=position and {x=position.X,y=position.Y,z=position.Z}})
   end
   table.sort(entries,function(a,b)return a.id<b.id end)
   for index=#entries,13,-1 do entries[index]=nil end
  end
  match.visibleAssets=visible
 end
end

function Sessions:queueEvent(matchId,kind,participant,details)
 local match=self.matches[matchId]
 if not match or match.state~="Active" or #self.pendingEvents>=512 then return end
 table.insert(self.pendingEvents,{matchId=matchId,run=match.run,round=match.round,kind=kind,
  participant=participant,details=Data.copy(details)})
end

function Sessions:emit(event)
 if type(event)~="table" then return false end
 local match=self.matches[event.matchId]
 return match~=nil and match:emit(event)
end

function Sessions:depart(actor)
 local match=self:matchFor(actor)
 if not match then return end
 if match.busy then self.pendingDepartures[actor]=true;return end
 if match.state~="Results" then match:cancel("Test participant disconnected") end
 if match.config.hostUserId==actor and match.state=="Results" then self.matches[match.config.id]=nil end
end
return Sessions
