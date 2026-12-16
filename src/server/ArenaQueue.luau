local Voting=require(script.Parent.ArenaVoting)
-- The bounded directory is one atomic transaction domain across all formats.
-- Only compact membership and immutable snapshot references are stored here.
local Queue={}
Queue.__index=Queue
Queue.formats={one_vs_one=2,two_vs_two=4,three_vs_three=6}
local individualLimit=12

function Queue.supports(format)
 return format=="no_teams" or Queue.formats[format]~=nil
end

function Queue.new(adapter,options)
 return setmetatable({adapter=adapter,options=options},Queue)
end

local function removeLobby(state,id,reason,drop,now,required)
 state.lobbies[id]=nil
 for user,entry in state.entries do
  if entry.lobby~=id then continue end
  if user==drop or entry.expires<=now or (required and not entry[required]) then
   state.entries[user]=nil
  else
   entry.lobby=nil;entry.team=nil;entry.slot=nil;entry.accepted=nil;entry.ready=nil;entry.committed=nil;entry.finalized=nil
   entry.notice=reason
  end
 end
end

local function closeBallot(lobby,now,roll)
 lobby.winner=Voting.winner(lobby.ballot,roll)
 lobby.phase=if lobby.phase=="VoteMode" then "SelectWorld" else "Pin"
 lobby.deadline=now+50
end

local function clean(state,now,preMatch)
 for id,lobby in state.lobbies do
  local grace=if lobby.phase=="VoteMode" or lobby.phase=="VoteWorld" then 50
   elseif preMatch and lobby.phase=="Prepare" then 12 else 0
  if now>=lobby.deadline+grace then
   if lobby.phase=="Travel" then
    for user,entry in state.entries do if entry.lobby==id then state.entries[user]=nil end end
    state.lobbies[id]=nil
   elseif preMatch and lobby.phase=="Prepare" then
    for _,entry in state.entries do
     if entry.lobby==id and not entry.ready then entry.terminal=true end
    end
    removeLobby(state,id,"A player did not have an eligible saved tank. Check Motor Pool and try again.",nil,now)
   else
    removeLobby(state,id,lobby.phase.." timed out. Returned to queue.",nil,now,if lobby.phase=="Accept" then "accepted" elseif lobby.phase=="Prepare" then "ready" else nil)
   end
  end
 end
 for user,entry in state.entries do
  if entry.expires>now then continue end
  if entry.lobby then removeLobby(state,entry.lobby,"A participant disconnected. Returned to queue.",user,now)
  else state.entries[user]=nil end
 end
end

function Queue:change(fn)
 return self.adapter:change(if self.options.typedQueue then "public_queue_v4" elseif self.options.preMatch then "public_queue_v3" else "public_queue_v2",7200,function(state,now)
  state=state or {entries={},lobbies={}}
  clean(state,now,self.options.preMatch)
  if fn then fn(state,now) end
  return state
 end)
end

function Queue:read() return self.adapter:read(if self.options.typedQueue then "public_queue_v4" elseif self.options.preMatch then "public_queue_v3" else "public_queue_v2") end

function Queue:join(user,job,format,tank,name,gameTypeId)
 assert(Queue.supports(format),"Unsupported public format")
 return self:change(function(state,now)
  assert(not state.entries[user],"You already have a queue or match assignment")
  local count=0
  for _ in state.entries do count+=1 end
  assert(count<(self.options.capacity or 40),"The public queue is at capacity. Try again shortly.")
  state.expires=now+7200
  state.entries[user]={job=job,format=format,tank=tank,name=name,gameTypeId=gameTypeId,joined=now,expires=now+self.options.presence}
 end)
end

function Queue:leave(user,job)
 return self:change(function(state,now)
  local entry=state.entries[user]
  if not entry or entry.job~=job then return end
  local lobby=entry.lobby and state.lobbies[entry.lobby]
  if lobby and (lobby.phase=="Allocating" or lobby.phase=="Travel") then return end
  if lobby then removeLobby(state,entry.lobby,"A participant left. Returned to queue.",user,now)
  else state.entries[user]=nil end
 end)
end

function Queue:heartbeat(job,users,invalid)
 return self:change(function(state,now)
  state.expires=now+7200
  for user,entry in state.entries do
   if entry.job~=job then continue end
   local lobby=entry.lobby and state.lobbies[entry.lobby]
   if lobby and (lobby.phase=="Allocating" or lobby.phase=="Travel") then continue end
   if users[user] then
    entry.expires=now+self.options.presence
    if invalid[user] then entry.ready=nil end
   elseif users[user]==false then
    if lobby then removeLobby(state,entry.lobby,"A participant disconnected. Returned to queue.",user,now)
    else state.entries[user]=nil end
   end
  end
 end)
end

function Queue:form(format,id,teams,individualSizes,filledSizes,gameTypeId)
 local individual=format=="no_teams"
 assert(if individual then individualSizes and #teams>=1 and #teams<=individualLimit else #teams==Queue.formats[format],
  "Roster does not fill the selected format")
 return self:change(function(state,now)
  local candidates={}
  for user,entry in state.entries do
   if entry.format==format and entry.gameTypeId==gameTypeId and not entry.lobby and not entry.terminal then table.insert(candidates,user) end
  end
  table.sort(candidates,function(a,b)
   local first,second=state.entries[a],state.entries[b]
   return first.joined<second.joined or (first.joined==second.joined and tonumber(a)<tonumber(b))
  end)
  if #candidates==0 then return end
  local deadline=self.options.fillAfter and state.entries[candidates[1]].joined+self.options.fillAfter
  local humans
  local fillIndividuals=individual and deadline~=nil and now>=deadline
  if individual then
   if #candidates<#teams and (not deadline or now<deadline) then return end
   local allowed=if fillIndividuals then filledSizes or individualSizes else individualSizes
   local function supportedCount(count)
    while count>0 and not allowed[tostring(count)] do count-=1 end
    return count
   end
   local limit=math.min(#candidates,#teams)
   local inWindow=limit
   if fillIndividuals then
    while inWindow>0 and state.entries[candidates[inWindow]].joined>=deadline do inWindow-=1 end
   end
   humans=supportedCount(inWindow)
   -- If the cutoff could not form a match, later arrivals can satisfy a human minimum.
   if humans==0 and fillIndividuals then humans=supportedCount(limit) end
   if humans==0 then return end
  else
   if deadline and now>=deadline then
    local inWindow=#candidates
    while inWindow>0 and state.entries[candidates[inWindow]].joined>=deadline do inWindow-=1 end
    if not filledSizes or filledSizes[tostring(math.min(inWindow,#teams))] then
     for index=#candidates,inWindow+1,-1 do table.remove(candidates,index) end
    end
   elseif #candidates<#teams then return end
   humans=math.min(#candidates,#teams)
   if deadline and now>=deadline and filledSizes and not filledSizes[tostring(humans)] then return end
  end
  local roster=table.move(candidates,1,humans,1,{})
  if not individual and self.options.balance and humans==#teams then
   -- A future rating policy may reorder this FIFO roster. The callback is
   -- deterministic and cannot yield inside the MemoryStore transaction.
   local balanced=self.options.balance(table.clone(roster),state.entries,teams)
   local seen={}
   for index=1,#teams do
    local user=balanced[index]
    assert(user and not seen[user] and table.find(roster,user),"Invalid team balancing result")
    seen[user]=true
   end
   roster=balanced
  end
  local auto=self.options.fillAfter~=nil
  state.lobbies[id]={format=format,gameTypeId=gameTypeId,phase=if auto then "SelectMode" else "Accept",deadline=now+(if auto then 50 else self.options.acceptance),
   humans=humans,fillIndividuals=if fillIndividuals then true else nil}
  for index,user in roster do
   local entry=state.entries[user]
   entry.slot=if auto and not individual then math.floor((index-1)/2)+1+(index-1)%2*(#teams/2) else index
   entry.lobby=id;entry.notice=nil
   entry.accepted=if auto then true else nil
  end
 end)
end

function Queue:accept(user,job,id)
 return self:change(function(state,now)
  local entry,lobby=state.entries[user],state.lobbies[id]
  assert(entry and entry.job==job and entry.lobby==id and lobby and lobby.phase=="Accept","Match offer expired")
  entry.accepted=true
  for _,other in state.entries do
   if other.lobby==id and not other.accepted then return end
  end
  lobby.phase="SelectMode";lobby.deadline=now+50
 end)
end

function Queue:vote(user,job,id,phase,ballotId,choice,roll)
 return self:change(function(state,now)
  local entry,lobby=state.entries[user],state.lobbies[id]
  assert(entry and entry.job==job and entry.lobby==id and entry.accepted,"You are not a voting participant")
  assert(lobby and lobby.phase==phase and (phase=="VoteMode" or phase=="VoteWorld")
   and lobby.ballot.id==ballotId and now<lobby.deadline,"Voting has closed")
  Voting.cast(lobby.ballot,user,choice,self.options.preMatch==true and phase=="VoteWorld")
  local _,voted=Voting.tally(lobby.ballot)
  if voted==(lobby.humans or Queue.formats[lobby.format]) then closeBallot(lobby,now,roll) end
 end)
end

function Queue:expireVote(id,phase,roll)
 return self:change(function(state,now)
  local lobby=state.lobbies[id]
  if lobby and lobby.phase==phase and (phase=="VoteMode" or phase=="VoteWorld") and now>=lobby.deadline then
   closeBallot(lobby,now,roll)
  end
 end)
end

function Queue:claimSelection(id,phase,token)
 return self:change(function(state,now)
  local lobby=state.lobbies[id]
  if not lobby or lobby.phase~=phase or (lobby.selectionUntil or 0)>now then return end
  lobby.selectionWorker=token
  lobby.selectionUntil=now+20
 end)
end

function Queue:advance(id,phase,worker,update,unavailable)
 return self:change(function(state,now)
  local lobby=state.lobbies[id]
  if not lobby or lobby.phase~=phase or lobby.selectionWorker~=worker or lobby.selectionUntil<=now then return end
  if not update then
   if unavailable then
    for _,entry in state.entries do
     if entry.lobby==id then entry.terminal=true end
    end
   end
   removeLobby(state,id,unavailable or "Selected Arena content is unavailable. Returned to queue.",nil,now)
   return
  end
  lobby.phase=update.phase
  lobby.deadline=now+update.duration
  lobby.ballot=update.ballot
  lobby.winner=nil
  lobby.selection=update.selection
  lobby.modeSkipped=update.modeSkipped or lobby.modeSkipped
  lobby.worldSkipped=update.worldSkipped
  lobby.modeName=update.modeName
  lobby.presentation=update.presentation
  if update.ballot or update.phase=="Prepare" then
   lobby.selectionWorker=nil
   lobby.selectionUntil=nil
  end
  if update.teams then
   for _,entry in state.entries do
    if entry.lobby==id then entry.team=update.teams[entry.slot] or nil end
   end
  end
 end)
end

function Queue:ready(user,job,id,tank,snapshot,revision)
 return self:change(function(state,now)
  local entry,lobby=state.entries[user],state.lobbies[id]
  assert(entry and entry.job==job and entry.lobby==id and lobby and lobby.phase=="Prepare" and now<lobby.deadline,"Preparation expired")
  entry.tank=tank;entry.ready={snapshot=snapshot,revision=revision}
  if self.options.preMatch then entry.committed=entry.ready end
 end)
end

function Queue:unready(user,job,id)
 return self:change(function(state,now)
  local entry,lobby=state.entries[user],state.lobbies[id]
  assert(entry and entry.job==job and entry.lobby==id and lobby and lobby.phase=="Prepare" and now<lobby.deadline,"Preparation expired")
  entry.ready=nil
 end)
end

-- Only a participant's origin validates committed Motor Pool configurations.
function Queue:commit(user,job,id,tank,snapshot,revision,expectedTank)
 return self:change(function(state,now)
  local entry,lobby=state.entries[user],state.lobbies[id]
  if not entry or entry.job~=job or entry.lobby~=id or not lobby or lobby.phase~="Prepare" then return end
  if entry.finalized or (expectedTank and entry.tank~=expectedTank) then return end
  if snapshot and entry.committed and entry.tank==tank and entry.committed.revision>revision then return end
  if snapshot then
   if tank~=entry.tank then
    if now>=lobby.deadline then return end
    entry.tank=tank;entry.ready=nil
   end
   entry.committed={snapshot=snapshot,revision=revision}
  end
  if now>=lobby.deadline then
   entry.finalized=true
   entry.ready=if entry.committed and entry.committed.revision==revision then entry.committed else nil
  end
 end)
end

function Queue:unavailable(format,job,message,gameTypeId)
 return self:change(function(state)
  for _,entry in state.entries do
   if entry.job==job and entry.format==format and entry.gameTypeId==gameTypeId and not entry.lobby and not entry.terminal then
    entry.terminal=true;entry.notice=message
   end
  end
 end)
end

function Queue:claim(id,token)
 return self:change(function(state,now)
  local lobby=state.lobbies[id]
  if not lobby or lobby.phase~="Prepare" then return end
  local timedOut=self.options.preMatch and now>=lobby.deadline
  for _,entry in state.entries do
   if entry.lobby==id and (not entry.ready or (timedOut and not entry.finalized)) then return end
  end
  lobby.phase="Allocating";lobby.worker=token;lobby.deadline=now+self.options.allocation
 end)
end

function Queue:finish(id,token,deploy,reason)
 return self:change(function(state,now)
  local lobby=state.lobbies[id]
  if not lobby or lobby.worker~=token or lobby.phase~="Allocating" then return end
  if not deploy then removeLobby(state,id,reason,nil,now);return end
  lobby.phase="Travel";lobby.deadline=now+5400
  for _,entry in state.entries do if entry.lobby==id then entry.expires=lobby.deadline end end
 end)
end

function Queue:close(id)
 return self:change(function(state)
  local lobby=state.lobbies[id]
  if not lobby or lobby.phase~="Travel" then return end
  for user,entry in state.entries do if entry.lobby==id then state.entries[user]=nil end end
  state.lobbies[id]=nil
 end)
end

return Queue
