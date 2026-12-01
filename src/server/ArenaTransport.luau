-- The directory carries short-lived grants. Large immutable configurations use
-- the snapshot adapter. Both adapters are accessible only to server code.
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Transport={}
Transport.__index=Transport

function Transport.new(options)
 return setmetatable({options=options},Transport)
end

function Transport:read(key)
 local value=self.options.directory:get(key)
 if value and value.expires>self.options.clock() then return value end
end

function Transport:change(key,ttl,transform)
 return self.options.directory:update(key,ttl,function(value)
  local now=self.options.clock()
  if value and value.expires<=now then value=nil end
  return transform(value,now)
 end)
end

function Transport:advertise(id,job,place)
 assert(Data.id(id),"Invalid lobby identity")
 return self:change("l:"..id,90,function(old,now)
  if old and (old.job~=job or old.closed) then return nil end
  return {job=job,place=place,expires=now+90}
 end)
end

function Transport:closeLobby(id,job)
 self:change("l:"..id,90,function(old,now)
  if old and old.job==job then return {job=job,closed=true,expires=now+90} end
 end)
end

function Transport:invite(lobby,userId,code)
 assert(Data.id(code) and Data.id(lobby),"Invalid invitation")
 assert(self:read("l:"..lobby),"Lobby unavailable")
 assert(self:change("i:"..code,120,function(old,now)
  if not old then return {lobby=lobby,user=userId,expires=now+120} end
 end),"Invitation identity conflict")
 return code
end

function Transport:invitation(actor,code)
 if not Data.id(code) then return nil end
 local grant=self:read("i:"..code)
 if not grant or grant.user~=actor or grant.revoked then return nil end
 local lobby=self:read("l:"..grant.lobby)
 if not lobby or lobby.closed then return nil end
 return {lobby=grant.lobby,job=lobby.job,place=lobby.place}
end

function Transport:consume(actor,code,lobby)
 return self:change("i:"..code,120,function(old)
  if not old or old.revoked or old.user~=actor or old.lobby~=lobby then return nil end
  old.revoked=true
  return old
 end)~=nil
end

function Transport:revoke(code,lobby)
 self:change("i:"..code,120,function(old)
  if old and old.lobby==lobby then old.revoked=true;return old end
 end)
end

function Transport:release(keys,token)
 for _,key in keys do
  -- A released tombstone allows immediate acquisition and avoids deleting a
  -- lease another server could have just acquired.
  pcall(self.change,self,"e:"..key,90,function(old,now)
   if old and old.token==token then return {expires=now,token=token} end
  end)
 end
end

function Transport:acquire(keys,token,renew,duration)
 local ttl=duration or 90
 local held={}
 local ok,reason=pcall(function()
  for _,key in keys do
   table.insert(held,key)
   local lease=self:change("e:"..key,ttl,function(old,now)
    if (renew and not old) or (old and old.token~=token) then return nil end
    return {expires=now+ttl,token=token}
   end)
   assert(lease and lease.token==token,"Tank or equipment is already reserved")
  end
 end)
 if not ok and not renew then self:release(held,token) end
 return ok,reason
end

function Transport:provision(config,keys,origin,timeout,reconnect)
 local id=config.id
 local token=self.options.id()
 assert(self:change("p:"..id,86400,function(old,now)
  if not old then return {token=token,expires=now+86400} end
 end),"Match identity already exists")
 local ok,reason=self:acquire(keys,token,false,math.max(90,timeout+30))
 if not ok then
  self:change("p:"..id,90,function(old,now) if old and old.token==token then return {expires=now} end end)
  error(reason,0)
 end
 local prepared,record=pcall(function()
  local access,reservedId=self.options.allocate(origin.place)
  assert(access and reservedId,"Could not allocate a match server")
  local users={}
  for _,slot in config.participants do
   if slot.userId then users[tostring(slot.userId)]={participant=slot.id} end
  end
  self.options.snapshots:put(id,config)
  local now=self.options.clock()
  local registration={id=id,token=token,access=access,reservedId=reservedId,users=users,phase="Waiting",
   host=config.hostUserId,origin=origin,admissionUntil=now+timeout,reconnect=reconnect,keys=keys,expires=now+timeout+120}
  assert(self:change("m:"..id,timeout+120,function(old)
   if not old then return registration end
  end),"Match identity already exists")
  assert(self:change("r:"..reservedId,86400,function(old)
   if not old then return {id=id,expires=now+86400} end
  end),"Reserved server identity conflict")
  for user in users do
   local assignment=self:change("u:"..user,timeout+120,function(old)
    if old and old.matchId~=id then return nil end
    return {matchId=id,expires=registration.expires}
   end)
   assert(assignment and assignment.matchId==id,"A participant already has a match assignment")
  end
  return registration
 end)
 if not prepared then
  self:release(keys,token)
  local closed,registration=pcall(self.close,self,id,token,"Match allocation failed")
  if closed and not registration then
   pcall(self.options.snapshots.remove,self.options.snapshots,id)
   self:change("p:"..id,90,function(old,now) if old and old.token==token then return {expires=now} end end)
  end
  error(record,0)
 end
 return record
end

function Transport:assigned(actor)
 local assignment=self:read("u:"..actor)
 local match=assignment and self:read("m:"..assignment.matchId)
 if match and (match.phase=="Waiting" or match.phase=="Deploying" or match.phase=="Active") and match.users[tostring(actor)] then return match end
end

function Transport:admit(actor,reservedId,job)
 local record=self:assigned(actor)
 if not record or record.reservedId~=reservedId then return nil end
 local user=tostring(actor)
 local updated=self:change("m:"..record.id,86400,function(old,now)
  if not old or old.reservedId~=reservedId or (old.job and old.job~=job) then return nil end
  local slot=old.users[user]
  if not slot or slot.connected then return nil end
  if old.phase=="Waiting" or old.phase=="Deploying" then
   local deadline=old.deploymentUntil or old.admissionUntil
   if deadline<=now then return nil end
  elseif old.phase=="Active" then
   if not slot.reconnectUntil or slot.reconnectUntil<=now then return nil end
  else return nil end
  slot.connected=true
  slot.reconnectUntil=nil
  old.job=job
  return old
 end)
 return updated
end

function Transport:disconnect(id,actor,job)
 return self:change("m:"..id,86400,function(old,now)
  if not old or old.job~=job or old.phase=="Closed" then return nil end
  local slot=old.users[tostring(actor)]
  if not slot or not slot.connected then return nil end
  slot.connected=false
  slot.reconnectUntil=now+old.reconnect
  return old
 end)
end

function Transport:markDeploying(id,job,timeout)
 return self:change("m:"..id,180,function(old,now)
  if not old or old.job~=job or old.phase~="Waiting" or old.admissionUntil<=now then return nil end
  for _,slot in old.users do if not slot.connected then return nil end end
  old.phase="Deploying";old.deploymentUntil=now+timeout
  return old
 end)
end

function Transport:markActive(id,job)
 local record=self:change("m:"..id,86400,function(old)
  if not old or old.job~=job or (old.phase~="Waiting" and old.phase~="Deploying") then return nil end
  for _,slot in old.users do if not slot.connected then return nil end end
  old.phase="Active"
  return old
 end)
 if record and self.options.onActive then pcall(self.options.onActive,record) end
 return record
end

function Transport:renew(record,job)
 local ok=self:acquire(record.keys,record.token,true)
 if not ok then return false end
 local match=self:change("m:"..record.id,180,function(old,now)
  if old and old.job==job and old.token==record.token and old.phase~="Closed" then
   old.expires=now+180
   return old
  end
 end)
 if not match then return false end
 for user in match.users do
  local assignment=self:change("u:"..user,180,function(old,now)
   if old and old.matchId==record.id then return {matchId=record.id,expires=now+180} end
  end)
  if not assignment then return false end
 end
 return true
end

function Transport:cancel(id,token,message)
 local record=self:change("m:"..id,180,function(old)
  if not old or old.token~=token or old.phase=="Closed" then return nil end
  old.phase="Cancelling";old.reason=message
  return old
 end)
 if record and not record.job then self:close(id,token,message) end
 return record
end

function Transport:close(id,token,message,result)
 local ok,record=pcall(self.change,self,"m:"..id,180,function(old,now)
  if not old or old.token~=token or old.phase=="Closed" then return nil end
  old.phase="Closed";old.reason=message;old.result=result;old.expires=now+180
  return old
 end)
 if not ok then
  local confirmed=self:read("m:"..id)
  if not confirmed or confirmed.token~=token or confirmed.phase~="Closed" then error(record,0) end
  record=confirmed
 end
 if not record then return end
 self:release(record.keys,token)
 for user in record.users do
  pcall(self.change,self,"u:"..user,180,function(old,now)
   if old and old.matchId==id then return {matchId=id,expires=now} end
  end)
 end
 pcall(self.options.snapshots.remove,self.options.snapshots,id)
 if self.options.onClose then pcall(self.options.onClose,record) end
 return record
end

function Transport:travel(player,destination)
 local last
 for attempt=1,3 do
  local ok,result=pcall(self.options.teleport,player,destination)
  if ok then return true end
  last=result
  if attempt<3 then self.options.wait(attempt) end
 end
 return false,tostring(last)
end

return Transport
