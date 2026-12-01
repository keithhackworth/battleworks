local Definitions=require(script.Parent.ArenaDefinitions)
local Match=require(script.Parent.ArenaMatch)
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

function Coordinator:launch(config,keys,lobbyId)
 local origin={place=self.options.place,job=self.options.job,lobby=lobbyId}
 local record=self.transport:provision(config,keys,origin,self.options.timeout,self.options.reconnect)
 local coordinator=self
 local proxy={config={id=config.id},state="Waiting",travelRecord=record}
 function proxy:view()
  return self.result or {id=config.id,state=self.state,modeName=config.mode.name,scores={}}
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
  self.match:hook("participantConnectionChanged",record.users[tostring(user)].participant,true)
 end
 return true
end

function Coordinator:depart(actor)
 local record=self.record
 if not record or not self.admitted[actor] or (self.match and self.match.terminal) then return false end
 self.admitted[actor]=nil
 self.options.host:detach(actor)
 if self.match and self.match.state=="Active" then
  local ok,reason=pcall(self.match.hook,self.match,"participantConnectionChanged",record.users[tostring(actor)].participant,false)
  if not ok then warn("BattleWorks Arena disconnect hook: "..tostring(reason)) end
 end
 local ok,updated=pcall(self.transport.disconnect,self.transport,record.id,actor,self.options.job)
 if not ok then return true end
 if updated then self.record=updated end
 return true
end

function Coordinator:returnPlayer(actor)
 local record=assert(self.record,"No return destination")
 local player=assert(self.options.player(actor),"Player unavailable")
 local ok=self.transport:travel(player,{place=record.origin.place,job=record.origin.job,fallback=true,hint={arenaReturn=record.origin.lobby}})
 if not ok then ok=self.transport:travel(player,{place=record.origin.place,hint={arenaReturn=true}}) end
 return ok
end

function Coordinator:state(actor,verb)
 if not self.dedicated then return nil end
 local record=self.record
 assert(record and self.admitted[actor],"Waiting for Arena admission")
 assert(verb=="State" or verb=="Return","This server only hosts the assigned Arena match")
 if verb=="Return" then
  assert(self.result or (self.match and self.match.terminal),"Wait for match results")
  return {traveling=self:returnPlayer(actor)}
 end
 if verb~="State" then return nil end
 local match=self.match
 return {crossServer=true,tanks={},players={},invited={},lobby={host=record.host or 0,members={},rules={},bots={},invites={},
  remoteMatch=true,match=match and match:view() or self.result or {id=record.id,state="Waiting",scores={}}}}
end

function Coordinator:tick()
 if not self.record or self.polling or self.options.clock()<self.nextPoll then return end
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

function Coordinator:poll()
 local seed=self.record
 local record=self.transport:read("m:"..seed.id)
 if not record or record.phase=="Closed" then
  if self.match and not self.match.terminal then self.match:cancel("Match closed") end
  self.result={id=seed.id,state="Results",results={cancelled=true,reason="Match admission closed"}}
  return
 end
 self.record=record
 if record.phase=="Cancelling" then
  if self.match and not self.match.terminal then self.match:cancel(record.reason or "Match cancelled") end
  self.transport:close(record.id,record.token,record.reason,self.match and self.match:view())
  return
 end
 if self.match and self.match.terminal then
  local view=self.match:view()
  self.transport:close(record.id,record.token,view.results and view.results.reason,view)
  return
 end
 if record.phase=="Waiting" and not self.match then
  if record.admissionUntil<=self.options.clock() then
   self.transport:close(record.id,record.token,"Admission timed out")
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
  local mode=self.registry:normalize(configuration.mode)
  local runtime=assert(self.registry:runtime(mode.implementation,mode.implementationVersion),"Pinned runtime unavailable")
  assert(configuration.id==record.id,"Invalid pinned match")
  self.record.host=configuration.hostUserId
  self.match=Match.new(configuration,runtime,self.options.host:create(configuration))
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
     local keep=match:hook("participantDisconnected",slot.participant)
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
  self.transport:close(self.record.id,self.record.token,"Match server shutting down")
 end
end

return Coordinator
