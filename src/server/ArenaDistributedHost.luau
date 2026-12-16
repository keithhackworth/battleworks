local Definitions=require(script.Parent.ArenaDefinitions)
local Match=require(script.Parent.ArenaMatch)
local RewardPolicy=require(script.Parent.RewardPolicy)
local Coordinator={}
Coordinator.__index=Coordinator

function Coordinator.new(options)
 local dedicated=options.reservedId~="" and options.transport:read("r:"..options.reservedId)~=nil
 return setmetatable({options=options,transport=options.transport,registry=Definitions.new(),nextPoll=0,dedicated=dedicated,admitted={},arriving={},expired={}},Coordinator)
end

function Coordinator:travel(actor,record)
 local player=assert(self.options.player(actor),"Player unavailable")
 local ok,reason=self.transport:travel(player,{place=record.origin.place,access=record.access,hint={arenaMatch=record.id}})
 if not ok then player:SetAttribute("ArenaTravelStatus","Travel failed. Retry from Battle Arena.") end
 return ok,reason
end

local function refreshRewards(coordinator,holder,id,result)
 if not result or not result.results or not result.results.rewardEligible or not coordinator.options.settlement then return result end
 local pending=false
 for _,status in result.results.rewards or {} do if status.status=="Pending" then pending=true;break end end
 if not pending or coordinator.options.clock()<(holder.nextRewardRead or 0) then return result end
 holder.nextRewardRead=coordinator.options.clock()+5
 local ok,rewards=pcall(coordinator.options.settlement.result,coordinator.options.settlement,id)
 if not ok or not rewards then return result end
 local updated=table.clone(result)
 updated.results=table.clone(result.results)
 updated.results.rewards=rewards
 return updated
end

function Coordinator:launch(config,keys,lobbyId)
 local origin={place=self.options.place,job=self.options.job,lobby=lobbyId}
 local record=self.transport:provision(config,keys,origin,self.options.timeout,self.options.reconnect)
 local coordinator=self
 local matchId,modeName=config.id,config.mode.name
 local proxy={config={id=matchId},state="Waiting",travelRecord=record}
 function proxy:view(actor)
  self.result=refreshRewards(coordinator,self,matchId,self.result)
  return Match.forViewer(self.result,actor) or {id=matchId,state=self.state,modeName=modeName,scores={}}
 end
 function proxy:cancel(message)
  coordinator.transport:cancel(record.id,record.token,message)
  self.state="Results";self.terminal=true
  return true
 end
 for user in record.users do
  task.spawn(function() pcall(coordinator.travel,coordinator,tonumber(user),record) end)
 end
 return proxy
end

function Coordinator:pollProxy(proxy)
 if proxy.terminal then return end
 local record=self.transport:read("m:"..proxy.travelRecord.id)
 if not record or record.phase=="Closed" then
  proxy.state="Results";proxy.terminal=true
  proxy.result=record and record.result
  if not proxy.result then proxy.result={id=proxy.config.id,state="Results",results={cancelled=true,reason=record and record.reason or "Match server unavailable"}} end
 elseif record.phase=="Waiting" and record.admissionUntil<=self.options.clock() then
  proxy:cancel("Admission timed out")
 else proxy.state=record.phase end
end

function Coordinator:arrive(player)
 local user=player.UserId
 if self.admitted[user]==player or self.arriving[user]==player then return true end
 self.arriving[user]=player
 local ok,record=pcall(function()
  local assignment=self.transport:assigned(user)
  if not assignment or assignment.reservedId~=self.options.reservedId then return nil end
  return self.transport:admit(user,self.options.reservedId,self.options.job)
 end)
 self.arriving[user]=nil
 if not ok then error(record,0) end
 if not record then return false end
 self.record=record
 self.dedicated=true
 self.admitted[user]=player
 player:SetAttribute("ArenaMatchArrival",true)
 player:SetAttribute("ArenaTravelStatus",nil)
 if self.match and not self.match.terminal then
  self.options.host:reconnect(user)
  self.match:connectionChanged(record.users[tostring(user)].participant,true)
 end
 return true
end

function Coordinator:depart(actor)
 local record=self.record
 if not record or not self.admitted[actor] then return false end
 self.admitted[actor]=nil
 if self.result or (self.match and self.match.terminal) then
  if self.requeueTanks then self.requeueTanks[actor]=nil end
  return true
 end
 self.options.host:detach(actor)
 if self.match and self.match.rewardActivity then
  local evidence=self.match.rewardActivity[record.users[tostring(actor)].participant]
  if evidence then evidence.connected=false end
 end
 if self.match and self.match.state=="Active" then
  local ok,reason=pcall(self.match.connectionChanged,self.match,record.users[tostring(actor)].participant,false)
  if not ok then warn("BattleWorks Arena disconnect hook: "..tostring(reason)) end
 end
 local ok,updated=pcall(self.transport.disconnect,self.transport,record.id,actor,self.options.job)
 if not ok then return true end
 if updated then self.record=updated end
 return true
end

function Coordinator:returnPlayer(actor,requeue)
 local record=assert(self.record,"No return destination")
 local player=assert(self.options.player(actor),"Player unavailable")
 local hint={arenaReturn=record.origin.lobby or true,arenaRequeue=requeue==true}
 local ok=self.transport:travel(player,{place=record.origin.place,job=record.origin.job,fallback=true,hint=hint})
 if not ok then ok=self.transport:travel(player,{place=record.origin.place,hint=hint}) end
 return ok
end

function Coordinator:state(actor,verb)
 if not self.dedicated then return nil end
 local record=self.record
 assert(record and self.admitted[actor],"Waiting for Arena admission")
 assert(verb=="State" or verb=="Return" or verb=="QueueAgain","This server only hosts the assigned Arena match")
 if verb=="Return" or verb=="QueueAgain" then
  assert(self.result or (self.match and self.match.terminal),"Wait for match results")
  if self.match and self.match.rewardPlan and next(self.match.rewardPlan.awards) then
   assert(self.match.rewardDurable,"Saving the match result. Try again shortly.")
  end
  if verb=="QueueAgain" then
   assert(record.origin.public,"Public results are unavailable")
   local tank=self.requeueTanks and self.requeueTanks[actor]
   if self.match then
    for _,slot in self.match.config.participants do if slot.userId==actor then tank=slot.tankId;break end end
   end
   assert(tank,"Your selected tank is unavailable")
   local token=self.transport.options.id()
   self.transport:change("q:"..actor,180,function(_,now)
    return {token=token,format=record.origin.format,gameTypeId=record.origin.gameTypeId,tank=tank,expires=now+180}
   end)
  end
  return {traveling=self:returnPlayer(actor,verb=="QueueAgain")}
 end
 if verb~="State" then return nil end
 local match=self.match
 if self.options.settlement and match and match.terminal and match.rewardDurable then
  self.options.settlement:ensure(match)
 end
 if not match then self.result=refreshRewards(self,self,record.id,self.result) end
 local result=self.result
 return {crossServer=true,tanks={},players={},invited={},lobby={host=record.host or 0,members={},rules={},bots={},invites={},
  remoteMatch=true,publicMatch=record.origin.public==true,format=record.origin.format,match=match and match:view(actor) or Match.forViewer(result,actor) or {id=record.id,state="Waiting",scores={}}}}
end

function Coordinator:complete(result,reason)
 if self.result then return end
 local match=self.match
 if match then
  if not match.terminal then match:cancel(reason or "Match closed") end
  self.requeueTanks={}
  for _,slot in match.config.participants do
   if slot.userId and self.admitted[slot.userId] then self.requeueTanks[slot.userId]=slot.tankId end
  end
  if self.options.unregister then self.options.unregister(match) end
 end
 self.result=result or (match and match:view()) or {
  id=self.record.id,state="Results",results={cancelled=true,reason=reason or "Match admission closed"},
 }
 self.match=nil
 table.clear(self.expired)
end

function Coordinator:tick()
 if not self.record or self.result or self.polling or self.options.clock()<self.nextPoll then return end
 self.nextPoll=self.options.clock()+2
 self.polling=true
 task.spawn(function()
  local ok,reason=pcall(self.poll,self)
  self.polling=false
  if not ok then
   if self.match and not self.match.terminal then self.match:cancel("Arena transport failed") end
   if self.record then pcall(self.transport.close,self.transport,self.record.id,self.record.token,"Arena transport failed") end
   warn("BattleWorks Arena transport: "..tostring(reason))
  end
 end)
end

-- Full split histories remain on the match server. The short-lived transport
-- record carries standings, lap times, and the attempt summaries.
local function relayResult(view)
 if not view or not view.results or not view.results.race then return view end
 local packet=table.clone(view)
 packet.race=nil
 packet.results=table.clone(view.results)
 local race=table.clone(view.results.race)
 packet.results.race=race
 race.rows={}
 for _,row in view.results.race.rows do
  local copy=table.clone(row)
  copy.attempts={}
  for _,attempt in row.attempts or {} do
   local summary=table.clone(attempt)
   summary.splits=nil
   table.insert(copy.attempts,summary)
  end
  table.insert(race.rows,copy)
 end
 return packet
end

function Coordinator:poll()
 if self.result then return end
 if self.match and self.match.terminal and self.options.settlement and not self.options.settlement:ensure(self.match) then return end
 local seed=self.record
 local record=self.transport:read("m:"..seed.id)
 if not record or record.phase=="Closed" then
  self:complete(record and record.result,record and record.reason)
  return
 end
 self.record=record
 if record.phase=="Cancelling" then
  if self.match and not self.match.terminal then self.match:cancel(record.reason or "Match cancelled") end
  local closed=self.transport:close(record.id,record.token,record.reason,self.match and relayResult(self.match:view()))
  if closed then self:complete(closed.result,closed.reason) end
  return
 end
 if self.match and self.match.terminal then
  local view=self.match:view()
  local closed=self.transport:close(record.id,record.token,view.results and view.results.reason,relayResult(view))
  if closed then self:complete(view,closed.reason) end
  return
 end
 if record.phase=="Waiting" and not self.match then
  if record.admissionUntil<=self.options.clock() then
   local closed=self.transport:close(record.id,record.token,"Admission timed out")
   if closed then self:complete(nil,closed.reason) end
   return
  end
  for actor,slot in record.users do
   if not slot.connected or not self.admitted[tonumber(actor)] or not self.options.player(tonumber(actor)) then return end
  end
  local deploying=self.transport:markDeploying(record.id,self.options.job,self.options.timeout or 30)
  if not deploying then return end
  record=deploying
  self.record=record
  local configuration=self.transport.options.snapshots:get(record.id)
  local mode=self.registry:normalize(configuration.mode,configuration.publicationId~=nil)
  local runtime=assert(self.registry:runtime(mode.implementation,mode.implementationVersion),"Pinned runtime unavailable")
  assert(configuration.id==record.id,"Invalid pinned match")
  self.record.host=configuration.hostUserId
  if not configuration.rewardPolicy then
   configuration=table.clone(configuration)
   local _,version=RewardPolicy.active()
   configuration.rewardPolicy={version=version,reason="This match was created before rewards were configured."}
  end
  self.match=Match.new(configuration,runtime,self.options.host:create(configuration))
  if self.options.settlement then
   self.match.onRewardPlan=function(plan) self.options.settlement:offer(plan) end
  end
  self.options.register(self.match)
  local started=self.match:start()
  if not started and not self.match.terminal then self.transport:close(record.id,record.token,"Match initialization failed") end
 end
 if record.phase=="Deploying" and record.deploymentUntil<=self.options.clock() and self.match and self.match.state~="Active" then
  self.match:cancel("Deployment timed out")
 end
 if self.match and self.match.state=="Active" and record.phase=="Deploying" then
  self.transport:markActive(record.id,self.options.job)
 elseif record.phase=="Active" then
  for user,slot in record.users do
   if not self.expired[user] and not slot.connected and slot.reconnectUntil and slot.reconnectUntil<=self.options.clock() then
    self.expired[user]=true
    local match=self.match
    if match then
     local keep=match:participantDisconnected(slot.participant)
        if keep~=true then match:cancel("Participant did not reconnect") end
    end
   end
  end
 end
 if not self.nextRenew or self.options.clock()>=self.nextRenew then
  assert(self.transport:renew(record,self.options.job),"Arena equipment lease expired")
  self.nextRenew=self.options.clock()+20
 end
end

function Coordinator:shutdown()
 if self.record then
  if self.match and not self.match.terminal then self.match:cancel("Match server shutting down") end
  if self.match and self.options.settlement and not self.options.settlement:ensure(self.match) then
   warn("BattleWorks could not journal the match before shutdown");return
  end
  self.transport:close(self.record.id,self.record.token,"Match server shutting down",self.match and relayResult(self.match:view()))
 end
end

return Coordinator
