local Checkpoints=require(script.Parent.ArenaCheckpoints)
local Zones=require(script.Parent.ArenaScoringZones)
local Destruction=require(script.Parent.ArenaDestruction)
-- Local editor authorization, admission, and diagnostics are host concerns.
-- Private/public hosts can use the same Match engine without these policies.
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Setup=require(script.Parent.ArenaMatchSetup)
local Match=require(script.Parent.ArenaMatch)
local Sessions={}
Sessions.__index=Sessions

function Sessions.new(options)
 return setmetatable({options=options,matches={},operations={},pendingEvents={},pendingDepartures={}},Sessions)
end

function Sessions:optionsFor(service,actor,developer,input)
 local choices=Setup.options(service,self.options,actor,developer,input)
 return {modes=choices,participants=if #choices>0 then self.options.participantChoices(actor) else {}}
end

function Sessions:matchFor(actor)
 for _,match in self.matches do
  for _,slot in match.config.participants do if slot.userId==actor then return match end end
 end
end

function Sessions:start(service,actor,developer,input)
 assert(not self.operations[actor] and not self:matchFor(actor),"An editor test already exists")
 self.operations[actor]=true
 local ok,result=pcall(function()
  local config,runtime=Setup.editor(service,self.options,actor,developer,input)
  for _,slot in config.participants do
   assert(not slot.userId or not self:matchFor(slot.userId),"A selected participant is already testing")
  end
  assert(not self.matches[config.id],"Duplicate match ID")
  local host=self.options.createHost(config)
  local match=Match.new(config,runtime,host)
  self.matches[config.id]=match
  local started,reason=match:start()
  if not started and match.state~="Results" then self.matches[config.id]=nil;error(reason,0) end
  return match:view()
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
 if action=="ArenaTestState" then return {match=match:view()} end
 if action=="ArenaTestDiagnostics" then
  assert(developer,"Arena developer permission required")
  return {diagnostics=match:diagnostics()}
 end
 assert(match.config.hostUserId==actor,"Only the editor test host can control the match")
 if action=="ArenaTestRestart" then
  local previous=match.run
  local restarted,reason=match:restart()
  assert(restarted or (match.state=="Results" and match.run>previous),reason or "This test cannot restart")
  return {match=match:view()}
 end
 assert(action=="ArenaTestReturn","Unknown Arena test action")
 if match.state~="Results" then assert(match:cancel("Returned to World Editor"),"Arena operation already running") end
 self.matches[match.config.id]=nil
 return {}
end

function Sessions:cancelParticipant(actor,reason)
 local match=self:matchFor(actor)
 if match and not match.terminal then match:cancel(reason) end
end

function Sessions:step(dt)
 for actor in self.pendingDepartures do
  local match=self:matchFor(actor)
  if not match or not match.busy then
   self.pendingDepartures[actor]=nil
   self:depart(actor)
  end
 end
 local pending=self.pendingEvents
 self.pendingEvents={}
 local groups={}
 for _,event in pending do
  groups[event.matchId]=groups[event.matchId] or {}
  table.insert(groups[event.matchId],event)
 end
 for id,events in groups do
  local match=self.matches[id]
  if match then match:emitBatch(events) end
 end
 for _,match in self.matches do match:step(dt) end
end

function Sessions:combat(attacker,target)
 local id=attacker and attacker.matchId
 if not target.arenaMatchId then return id==nil end
 local match=self.matches[target.arenaMatchId]
 if not match or match.state~="Active" or id~=target.arenaMatchId or match.config.rules.weaponDamage==false then return false end
 local decision=match:hook("canDamage",attacker.participant,target.arenaParticipant)
 if decision~=nil then return decision==true end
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
 return match~=nil and match.state=="Active" and match.config.rules.weapons~=false and match:hook("canFire",tank.arenaParticipant)~=false
end

function Sessions:fired(tank)
 local match=self.matches[tank.arenaMatchId]
 if match and match.state=="Active" then match:hook("fired",tank.arenaParticipant) end
end

function Sessions:control(tank,mode)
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

function Sessions:checkpoints(tank,from,to)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or not from or tank.state.health<=0 then return end
 if not match.checkpointVolumes then match.checkpointVolumes=Checkpoints.compile(match.config) end
 if #match.checkpointVolumes==0 then return end
 local previous=tank.arenaCheckpointPosition
 tank.arenaCheckpointPosition=to
 if previous and (from-previous).Magnitude>.05 then
  self:queueEvent(match.config.id,"CheckpointProgressReset",tank.arenaParticipant)
  return
 end
 if from==to then return end
 local offset=Vector3.new(0,.5,0)
 for _,ids in Checkpoints.contacts(match.checkpointVolumes,from+offset,to+offset) do
  match.checkpointContact=(match.checkpointContact or 0)+1
  self:queueEvent(match.config.id,"CheckpointCrossed",tank.arenaParticipant,{checkpoints=ids,contact=match.checkpointContact})
 end
end

function Sessions:scoringZones(tank,from,to,now)
 local match=self.matches[tank.arenaMatchId]
 if not match or match.state~="Active" or not from or tank.state.health<=0 then return end
 if not match.scoringZoneGroups then match.scoringZoneGroups=Zones.compile(match.config) end
 if #match.scoringZoneGroups==0 then return end
 local state=tank.arenaScoringZones
 local reset=state and (state.run~=match.run or state.round~=match.round or state.deployment~=tank.arenaLife or (from-state.position).Magnitude>.05)
 if not state or reset then
  state={run=match.run,round=match.round,deployment=tank.arenaLife,groups={}}
  tank.arenaScoringZones=state
  if reset then from=to end
 end
 state.position=to
 for _,group in match.scoringZoneGroups do
  local progress=state.groups[group.id] or {}
  state.groups[group.id]=progress
  if Zones.sample(group,progress,from,to,now) then
   match.scoringZoneContact=(match.scoringZoneContact or 0)+1
   self:queueEvent(match.config.id,"ZoneEntered",tank.arenaParticipant,{
    goal=group.id,contact=match.scoringZoneContact,deployment=tank.arenaLife,
   })
  end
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
