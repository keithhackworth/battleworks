local Goals=require(script.Parent.ArenaGoals)
local Opponents=require(script.Parent.ArenaOpponents)
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local BusLimits=require(Shared.ArenaBusLimits)
local Queue=require(script.Parent.ArenaQueue)
local Match=require(script.Parent.ArenaMatch)
local OwnedLoadout=require(script.Parent.OwnedLoadout)
local Voting=require(script.Parent.ArenaVoting)
local Selection=require(script.Parent.ArenaSelection)
local Public={}
Public.__index=Public

function Public.new(options)
 return setmetatable({options=options,queue=Queue.new(options.transport,options),selection=Selection.new(options),localUsers={},cache={},history={},
  travel={},notified={},autoReady={},displays={},pendingJoins={},random=options.random or math.random,nextPoll=0,nextHeartbeat=0,failures=0},Public)
end

function Public:note(kind,message)
 table.insert(self.history,{kind=kind,message=tostring(message or ""):sub(1,200),time=self.options.clock()})
 if #self.history>40 then table.remove(self.history,1) end
end

local function playlist(format,gameTypeId)
 return if gameTypeId then format..":"..gameTypeId else format
end

function Public:availability(format,refresh,gameTypeId)
 local now=self.options.clock()
 local key=playlist(format,gameTypeId)
 local cache=self.cache[key]
 if not refresh and cache and cache.untilTime>now then return cache.slots,cache.individualSizes,cache.diagnostics,cache.filledSizes end
 local modes,diagnostics=self.selection:eligible(format,nil,false,nil,nil,nil,gameTypeId)
 local slots,sizes,filledSizes,gameType=nil,{},{},nil
 local classifications={}
 for _,mode in modes do
  local sample=mode.worlds[1] and mode.worlds[1].presentation
  if sample then
   gameType=if gameType==nil or gameType==sample.gameType then sample.gameType else false
   if sample.gameTypeId then classifications[sample.gameTypeId]=sample.gameType end
  end
  local maximum=#mode.slots
  for count=1,maximum do
   if Selection.fitsRoster(mode,count,false) then sizes[tostring(count)]=true end
   local canFill=mode.autonomous~=nil or (self.options.bot~=nil and mode.canFillIndividuals)
   if Selection.fitsRoster(mode,count,canFill) then filledSizes[tostring(count)]=true end
  end
  if not slots or maximum>#slots then slots=mode.slots end
 end
 self.cache[key]={classifications=classifications,slots=slots,individualSizes=sizes,filledSizes=filledSizes,diagnostics=diagnostics,gameType=gameType,untilTime=now+(if slots then 30 else 15)}
 return slots,sizes,diagnostics,filledSizes
end

local function individualUnavailable(diagnostics)
 if not diagnostics then return "No published games currently offer No Teams matchmaking." end
 if not diagnostics.rotation then return "Published world games are disabled in this Arena server." end
 if diagnostics.rejected>0 then
  return "Published No Teams games were found, but they did not pass Arena launch checks. Open the game’s Setup checklist and republish after fixing the listed issues."
 end
 if diagnostics.excluded>0 then return "The published No Teams games are excluded from this public playlist." end
 if diagnostics.unavailable then return "The Arena could not read all published games. Try Find a Match again shortly." end
 if diagnostics.teamGames>0 then
  return "This Arena catalog has published team games, but no published No Teams formats. Check Published version in World Editor and publish a new version of the named game with No Teams enabled."
 end
 if diagnostics.scope=="Studio review" then
  return "No No Teams games are published in this Studio review session. Review publications are session-only."
 elseif diagnostics.scope=="Studio" then
  return "Battle Arena found no published games in the Studio catalog for this experience. Check Published version on the named game in World Editor."
 elseif diagnostics.scope=="Live" then
  return "No No Teams games are published in the live Arena catalog. Studio publications stay in Studio."
 end
 return "No published games currently offer No Teams matchmaking."
end

function Public:storeDisplay(value,ttl)
 local id=self.options.id()
 self.options.transport.options.snapshots:put(id,value,ttl)
 self.displays[id]=value
 return id
end

function Public:display(id)
 if not id then return nil end
 local cached=self.displays[id]
 if cached then return cached end
 local snapshot=self.options.transport.options.snapshots:get(id)
 self.displays[id]=snapshot
 return snapshot
end

function Public:ballot(phase,candidates)
 return {phase=phase,duration=if self.options.preMatch then 8 else self.options.voteDuration or 15,
  ballot={id=self:storeDisplay(candidates,240),count=#candidates,votes={}}}
end

function Public:advance(state,id)
 local worker
 for _=1,4 do
  local lobby=state.lobbies[id]
  if not lobby then break end
  local phase=lobby.phase
  local now=self.options.clock()
  if phase=="VoteMode" or phase=="VoteWorld" then
   if lobby.deadline>now then break end
   state=self.queue:expireVote(id,phase,self.random())
   continue
  end
  if phase~="SelectMode" and phase~="SelectWorld" and phase~="Pin" then break end
  if not worker then
   if (lobby.selectionUntil or 0)>now then break end
   worker=self.options.id()
   state=self.queue:claimSelection(id,phase,worker)
   lobby=state.lobbies[id]
   if not lobby or lobby.selectionWorker~=worker then break end
  end
  local update,unavailable
  local fillIndividuals=lobby.fillIndividuals or (lobby.format~="no_teams" and self.options.fillAfter~=nil)
  if phase=="SelectMode" and self.options.preMatch then
   local candidates=self.selection:mapCandidates(lobby.format,lobby.humans,fillIndividuals,self.options.bot~=nil,self.random,lobby.gameTypeId)
   if #candidates>0 then
    update=self:ballot("VoteWorld",candidates)
    update.modeName=candidates[1].display.gameType
   else
    unavailable="No eligible published maps are available for this match."
   end
  elseif phase=="SelectMode" then
   local candidates={}
   for _,mode in self.selection:eligible(lobby.format,nil,false,lobby.humans,fillIndividuals,self.options.bot~=nil,lobby.gameTypeId) do
    table.insert(candidates,{id=mode.id,version=mode.version,game=mode.game,display=mode.display})
   end
   if #candidates==1 then
    update={phase="SelectWorld",duration=50,selection=candidates[1],modeSkipped=true}
   elseif #candidates>1 then
    update=self:ballot("VoteMode",candidates)
   else
    self.cache[playlist(lobby.format,lobby.gameTypeId)]={untilTime=self.options.clock()+15}
   end
  elseif phase=="SelectWorld" then
   local selected=lobby.selection or self:display(lobby.ballot.id)[lobby.winner]
   local mode=self.selection:eligible(lobby.format,selected,false,lobby.humans,fillIndividuals,self.options.bot~=nil,lobby.gameTypeId)[1]
   if mode then
    if #mode.worlds==1 or mode.required then
     update={phase="Pin",duration=50,selection=mode.worlds[1].reference,
      worldSkipped=if mode.game then "This published game includes its world." elseif mode.required then "This game mode requires this world." else "Only one world is eligible."}
    else
     local candidates=self.selection:worldCandidates(mode.worlds,lobby.format,selected,self.random)
     if #candidates==1 then
      update={phase="Pin",duration=50,selection=candidates[1].reference,worldSkipped="One world was selected for this ballot."}
     else
      update=self:ballot("VoteWorld",candidates)
      update.modeName=mode.display.name
     end
    end
   end
  elseif phase=="Pin" then
   local reference=lobby.selection or self:display(lobby.ballot.id)[lobby.winner].reference
   local mode,world=self.selection:snapshots(reference,true)
   local ok,resolved=pcall(self.selection.resolve,self.selection,reference,lobby.format,mode,world)
   local classification
   if ok and world.value.gameTypeId then
    classification=self.options.service():gameTypes()[world.value.gameTypeId]
    ok=classification~=nil and classification.approved==true
   end
   if ok and Selection.fitsRoster(resolved,lobby.humans,fillIndividuals and (resolved.autonomous~=nil or (self.options.bot~=nil and Selection.canFillIndividuals(resolved.checked.rules))))
    and (not self.options.playlistAllows or self.options.playlistAllows(lobby.format,reference)) then
    local value=world.value
    local display=Selection.presentation(resolved,value.category,
     if reference.game then value.mode.thumbnail or (value.worldPolicy and value.worldPolicy.thumbnail) else nil,classification)
    local rules=resolved.checked.rules
    display.rules={equipment=rules.equipment}
    for _,category in BusLimits.categories do display.rules[category.rule]=rules[category.rule] end
    local presentation=self:storeDisplay(display,7200)
    -- Check rotation again after snapshot writes, before committing the pin.
    if self.selection:active(reference) and (not lobby.gameTypeId or display.gameTypeId==lobby.gameTypeId) then
     update={phase="Prepare",duration=if self.options.preMatch then 30 else self.options.preparation,selection=reference,presentation=presentation,
      teams=resolved.slots,worldSkipped=lobby.worldSkipped}
    end
   end
  else
   break
  end
  state=self.queue:advance(id,phase,worker,update,unavailable)
  if state.lobbies[id] and state.lobbies[id].phase==phase then break end
 end
 return state
end

function Public:resolvePinned(lobby)
 local ref=lobby.selection
 local mode,world,teamNames=self.selection:snapshots(ref,false)
 local resolved=self.selection:resolve(ref,lobby.format,mode,world)
 resolved.teamNames=teamNames
 return resolved
end

function Public:owns(actor)
 local state=self.queue:read()
 local entry=state and state.entries[tostring(actor)]
 if not entry or entry.expires<=self.options.clock() then return false end
 local lobby=entry.lobby and state.lobbies[entry.lobby]
 if lobby and lobby.phase=="Travel" then
  local transport=self.options.transport
  local assignment=transport:assigned(actor)
  if assignment and assignment.phase=="Waiting" and assignment.admissionUntil<=self.options.clock() then
   transport:close(assignment.id,assignment.token,"Admission timed out")
   assignment=nil
  end
  if not assignment then self.queue:close(entry.lobby);return false end
 end
 return true
end

function Public:checkPreparation(actor,id,loadout)
 local state=self.queue:read()
 local entry=state and state.entries[tostring(actor)]
 local lobby=entry and state.lobbies[id]
 assert(entry and entry.job==self.options.job and entry.lobby==id and lobby and lobby.phase=="Prepare"
  and lobby.deadline>self.options.clock(),"Arena preparation ended. Return to Arena for the current queue status.")
 local resolved=self:resolvePinned(lobby)
 local rules=resolved.checked.rules
 if resolved.runtime.validateTank then
  local ok,reason=resolved.runtime.validateTank(OwnedLoadout.snapshot(loadout,rules),
   resolved.mode,rules,{kind="Player",userId=actor})
  assert(ok,reason)
 end
 return true
end

function Public:configuration(actor,tankId,resolved)
 assert(type(tankId)=="string" and #tankId>=1 and #tankId<=100,"Select an owned tank")
 local revision=assert(self.options.revision(actor),"Your Motor Pool is unavailable")
 local slot={kind="Player",userId=actor,tankId=tankId}
 local tank,reason,assets=self.options.setup.resolveTank(actor,slot,resolved.mode,resolved.checked.rules)
 assert(tank,reason)
 if resolved.runtime.validateTank then
  local ok,issue=resolved.runtime.validateTank(tank,resolved.mode,resolved.checked.rules,slot)
  assert(ok,issue)
 end
 assert(revision==self.options.revision(actor),"Your tank changed. Try again.")
 return {tank=tank,assets=assets,revision=revision,tankId=tankId,userId=actor}
end

function Public:refreshCommitted(state,user,entry,lobby,now)
 local actor=tonumber(user)
 if self.options.configuring and self.options.configuring(actor) then return state end
 local revision=self.options.revision(actor)
 local expired=now>=lobby.deadline
 if entry.finalized then return state end
 local current=entry.committed
 if current and current.revision==revision then
  if expired then return self.queue:commit(user,self.options.job,entry.lobby,entry.tank,nil,revision,entry.tank) end
  return state
 end
 local ok,snapshot=pcall(function()
  return self:configuration(actor,entry.tank,self:resolvePinned(lobby))
 end)
 if ok then
  local id=self.options.id()
  self.options.transport.options.snapshots:put(id,snapshot,180)
  return self.queue:commit(user,self.options.job,entry.lobby,entry.tank,id,snapshot.revision,entry.tank)
 end
 if expired then return self.queue:commit(user,self.options.job,entry.lobby,entry.tank,nil,revision,entry.tank) end
 return state
end

function Public:deploy(state,id,lobby)
 local transport=self.options.transport
 local ok,record=pcall(function()
  local resolved=self:resolvePinned(lobby)
  local slots,keys,occupied={},{},{}
  local hostUserId
  for user,entry in state.entries do
   if entry.lobby~=id then continue end
   local snapshot=transport.options.snapshots:get(entry.ready.snapshot)
   assert(snapshot.userId==tonumber(user) and snapshot.tankId==entry.tank and snapshot.revision==entry.ready.revision,
    "Tank readiness expired")
   local slot={id="player_"..user,team=entry.team,kind="Player",userId=tonumber(user),tank=snapshot.tank,tankId=entry.tank}
   if resolved.runtime.validateTank then assert(resolved.runtime.validateTank(slot.tank,resolved.mode,resolved.checked.rules,slot)) end
   keys[#keys+1]=user..":tank:"..entry.tank
   for _,asset in snapshot.assets or {} do keys[#keys+1]=user..":"..asset end
   table.insert(slots,slot)
   occupied[entry.slot]=true
   hostUserId=if hostUserId then math.min(hostUserId,slot.userId) else slot.userId
  end
  local individual=resolved.minPlayers~=nil
  if resolved.autonomous then
   Opponents.fill(resolved.autonomous,slots,resolved.teams,if individual then resolved.maxPlayers else nil,self.random)
  else
   local target=if individual then math.max(#slots,resolved.minPlayers) else #resolved.slots
   if individual and target>#slots then
    assert(lobby.fillIndividuals and Selection.canFillIndividuals(resolved.checked.rules),
     "This format needs more human participants")
   end
   for index=1,target do
    if occupied[index] then continue end
    local team=if individual then nil else resolved.slots[index]
    assert(self.options.bot,"Bot fill is unavailable")
    local tank=self.options.bot(resolved,team,self.random)
    assert(tank,"No compatible autonomous tank is available")
    if resolved.runtime.validateTank then
     local valid,reason=resolved.runtime.validateTank(tank,resolved.mode,resolved.checked.rules,{kind="Bunny",team=team})
     assert(valid,reason or "The autonomous tank is incompatible")
    end
    table.insert(slots,{id="bot_"..index,team=team,kind="Bunny",tank=tank})
   end
  end
  assert(hostUserId and (if individual then #slots>=resolved.minPlayers and #slots<=resolved.maxPlayers else #slots==Queue.formats[lobby.format]),
   "Lobby is incomplete")
  if resolved.runtime.validateParticipants then assert(resolved.runtime.validateParticipants(slots,resolved.checked.rules)) end
  if self.options.setup.validateTanks then
   assert(self.options.setup.validateTanks(resolved.world,resolved.mode,resolved.teams,slots,if individual then #slots else nil,resolved.checked.rules))
  end
  table.sort(keys)
  table.sort(slots,function(a,b)return a.id<b.id end)
  local config=Match.configuration({id=id,hostUserId=hostUserId,classification="Casual",format=resolved.format,rewardEligible=false,
   publicationId=lobby.selection.game,
   participants=slots,minPlayers=resolved.minPlayers,maxPlayers=resolved.maxPlayers,teamNames=resolved.teamNames,teams=resolved.teams,teamOrder=resolved.order,mode=resolved.mode,modeVersion=lobby.selection.modeVersion,
   world={version=lobby.selection.worldVersion,document=resolved.world.document,metadata=resolved.world.metadata},
   rules=resolved.checked.rules,objectives=resolved.checked.objectives})
  local feasible,issue=Goals.checkOccupancy(config)
  assert(feasible,issue)
  if self.options.localLaunch then return self.options.localLaunch(config,resolved.runtime) end
  return transport:provision(config,keys,{place=self.options.place,public=true,format=lobby.format,gameTypeId=lobby.gameTypeId},
   self.options.timeout,self.options.reconnect)
 end)
 local changed,finished=pcall(self.queue.finish,self.queue,id,lobby.worker,ok,"Deployment failed. Returned to queue.")
 if not changed then
  -- UpdateAsync may have committed despite an error. Confirm before cleanup.
  finished=self.queue:read()
 end
 finished=finished or {lobbies={}}
 if ok and self.options.localLaunch then
  self.queue:close(id)
 elseif ok and (not finished.lobbies[id] or finished.lobbies[id].phase~="Travel") then
  transport:close(id,record.token,"Match allocation expired")
 end
 self:note(if ok then "Allocation" else "Allocation failed",if ok then id else record)
end

function Public:continueJoin(actor)
 local options=self.options
 local user=tostring(actor)
 local request=self.pendingJoins[user]
 if not request then return end
 local transport=options.transport
 if request.deadline<=options.clock() then
  self.pendingJoins[user]=nil
  self.notices[user]="The previous match is still closing. Try Start Battle again shortly."
  return
 end
 if not options.present(actor) then self.pendingJoins[user]=nil;return end
 if not options.ownsTank(actor,request.tankId) then
  self.pendingJoins[user]=nil
  self.notices[user]="Select an owned tank to start matchmaking."
  return
 end
 local assignment=transport:assigned(actor)
 local lease=transport:read("u:"..user)
 local previous=assignment or (lease and transport:read("m:"..lease.matchId))
 if options.leaveSession and not options.leaveSession(actor) then return end
 if previous and previous.phase~="Closed" then
  if previous.phase~="Cancelling" then transport:cancel(previous.id,previous.token,"A participant switched to matchmaking") end
  local record=transport:read("m:"..previous.id)
  if record and record.phase~="Closed" then return end
 end
 if options.busy(actor) or transport:assigned(actor) then return end
 local state=self.queue:read()
 local entry=state and state.entries[user]
 if entry and entry.expires>options.clock() then
  local lobby=entry.lobby and state.lobbies[entry.lobby]
  if lobby and lobby.phase=="Travel" then
   local record=transport:read("m:"..entry.lobby)
   if record and record.phase~="Closed" then return end
   self.queue:close(entry.lobby)
  elseif lobby and lobby.phase=="Allocating" then
   return
  elseif not entry.terminal and entry.job==options.job and entry.format==request.format and entry.gameTypeId==request.gameTypeId and entry.tank==request.tankId then
   self.cached=state
   self.localUsers[user]=true
   self.pendingJoins[user]=nil
   return
  else
   self.queue:leave(user,entry.job)
  end
 end
 local ok,state=pcall(self.queue.join,self.queue,user,options.job,request.format,request.tankId,options.name(actor),request.gameTypeId)
 if not ok then
  self.pendingJoins[user]=nil
  self.notices[user]="Matchmaking could not start. Try Start Battle again."
  error(state,0)
 end
 self.cached=state
 self.localUsers[user]=true
 self.pendingJoins[user]=nil
 self:note("Queued",request.format)
end

function Public:browse(actor,format)
 assert(Queue.supports(format),"Unsupported public format")
 self:availability(format)
 local cache=self.cache[format]
 local state=self.queue:read()
 local now=self.options.clock()
 local groups={}
 for id,name in cache.classifications or {} do
  groups[id]={id=id,name=name,format=format,matches={}}
 end
 local waiting={}
 for user,entry in state and state.entries or {} do
  if entry.format~=format or not groups[entry.gameTypeId] or entry.lobby or entry.terminal or entry.expires<=now then continue end
  local entries=waiting[entry.gameTypeId] or {}
  waiting[entry.gameTypeId]=entries
  table.insert(entries,{userId=tonumber(user),name=entry.name,joined=entry.joined})
 end
 for id,entries in waiting do
  table.sort(entries,function(a,b)
   return if a.joined==b.joined then a.userId<b.userId else a.joined<b.joined
  end)
  local capacity=Queue.formats[format] or (cache.slots and #cache.slots) or 1
  for index=1,#entries,capacity do
   local roster={}
   for nextIndex=index,math.min(index+capacity-1,#entries) do
    local entry=entries[nextIndex]
    table.insert(roster,{name=entry.name,you=entry.userId==actor})
   end
   table.insert(groups[id].matches,{remaining=math.max(0,entries[index].joined+(self.options.fillAfter or 0)-now),
    members=roster,capacity=capacity})
  end
 end
 local result={}
 for _,group in groups do table.insert(result,group) end
 table.sort(result,function(a,b)return a.name:lower()<b.name:lower() end)
 return {groups=result}
end

function Public:request(actor,verb,args,developer)
 local options=self.options
 local user=tostring(actor)
 local coordinator=options.coordinator
 if coordinator.dedicated then
  if verb=="Return" or verb=="QueueAgain" then return coordinator:state(actor,verb) end
  assert(verb=="State","This server only hosts the assigned Arena match")
  return {available=true}
 end
 if verb=="Browse" then return self:browse(actor,args.format) end
 if verb=="Diagnostics" then
  assert(developer,"Arena developer permission required")
  local state=self.queue:read()
  local counts={}
  for _,entry in state and state.entries or {} do counts[entry.format]=(counts[entry.format] or 0)+1 end
  return {counts=counts,history=self.history}
 end
 local grant
 if verb=="AutoJoin" then
  grant=assert(options.transport:read("q:"..user),"Queue Again request expired")
  args={format=grant.format,tankId=grant.tank,gameTypeId=grant.gameTypeId}
  verb="Join"
 end
 if verb=="Join" then
  Data.keys(args,{format=true,tankId=true,gameTypeId=true})
  assert(options.present(actor),"Player session is unavailable")
  assert(Queue.supports(args.format),"Unsupported public format")
  if args.gameTypeId~=nil then
   assert(Data.id(args.gameTypeId),"Select a game type")
   local entry=options.service():gameTypes()[args.gameTypeId]
   assert(entry and entry.approved,"Game type is unavailable for public matchmaking")
  end
  local cache=self.cache[playlist(args.format,args.gameTypeId)]
  local slots,_,diagnostics=self:availability(args.format,cache and not cache.slots,args.gameTypeId)
  if not slots and diagnostics and diagnostics.reason then
   self:note("No Teams launch check",diagnostics.rejectedGame..": "..diagnostics.reason)
  end
  assert(slots,if options.preMatch then (if diagnostics and diagnostics.unavailable then
    "The Arena couldn’t load its published maps. Try again shortly." else "No eligible published maps are available for this format.")
   elseif args.format=="no_teams" then individualUnavailable(diagnostics) else "No eligible published Arena world and game mode for this format")
  assert(type(args.tankId)=="string" and #args.tankId>=1 and #args.tankId<=100,"Select an owned tank")
  assert(options.ownsTank(actor,args.tankId),"Select an owned tank")
  self.notices=self.notices or {}
  self.notices[user]=nil
  self.pendingJoins[user]={format=args.format,gameTypeId=args.gameTypeId,tankId=args.tankId,deadline=options.clock()+90}
  self:continueJoin(actor)
  if grant then
   options.transport:change("q:"..user,180,function(old,now)
    if old and old.token==grant.token then return {expires=now} end
   end)
  end
 elseif verb=="Cancel" then
  self.pendingJoins[user]=nil
  self.cached=self.queue:leave(user,options.job)
  self.travel[user]=nil
 elseif verb~="State" then
  Data.keys(args,{lobby=true,tankId=true,phase=true,ballot=true,choice=true})
  assert(options.present(actor) and not options.busy(actor) and type(args.lobby)=="string","You cannot act on this match")
  if verb=="Accept" then
   self.cached=self.queue:accept(user,options.job,args.lobby)
  elseif verb=="Vote" then
   self.cached=self.queue:vote(user,options.job,args.lobby,args.phase,args.ballot,args.choice,self.random())
  elseif verb=="Unready" then
   self.cached=self.queue:unready(user,options.job,args.lobby)
  elseif verb=="Ready" or verb=="SelectTank" or verb=="Retry" then
   local state=self.queue:read()
   local entry=state and state.entries[user]
   local lobby=entry and entry.lobby and state.lobbies[entry.lobby]
   assert(entry and entry.job==options.job and lobby and entry.lobby==args.lobby,"Match offer expired")
   if verb=="Ready" or verb=="SelectTank" then
    assert(lobby.phase=="Prepare" and options.clock()<lobby.deadline,"Preparation expired")
    local snapshot=self:configuration(actor,args.tankId or entry.tank,self:resolvePinned(lobby))
    local id=options.id()
    options.transport.options.snapshots:put(id,snapshot,180)
    if verb=="Ready" then self.cached=self.queue:ready(user,options.job,args.lobby,snapshot.tankId,id,snapshot.revision)
    else
     assert(options.preMatch,"Tank selection is unavailable")
     self.cached=self.queue:commit(user,options.job,args.lobby,snapshot.tankId,id,snapshot.revision)
    end
   else
    assert(lobby.phase=="Travel","Travel is no longer available")
    local record=options.transport:assigned(actor)
    assert(record and record.id==entry.lobby,"Travel is no longer available")
    if not entry.ready or entry.ready.revision~=options.revision(actor) then
     options.transport:close(record.id,record.token,"A tank configuration changed after readiness")
     error("A tank configuration changed after readiness",0)
    end
    assert(coordinator:travel(actor,record))
   end
  else error("Unknown public matchmaking action",0) end
 end
 if verb=="State" then self:continueJoin(actor)
 elseif options.preMatch then self.nextPoll=0 end
 local summary
 if verb=="State" and args and args.queueSummary==true and not self.cached then
  local now=options.clock()
  if now>=(self.summaryUntil or 0) then
   self.summaryUntil=now+5
   local ok,snapshot=pcall(self.queue.read,self.queue)
   self.summary=if ok then snapshot or {entries={}} else nil
  end
  summary=self.summary
 end
 local response=self:view(actor,summary)
 response.developer=developer==true
 return response
end

function Public:view(actor,summary)
 local state=self.cached
 local user=tostring(actor)
 local entry=state and state.entries[user]
 local response={available=true,notice=self.notices and self.notices[user],joining=self.pendingJoins[user]~=nil}
 local counts=state or summary
 if counts then
  local waiting={}
  local now=self.options.clock()
  for _,queued in counts.entries do
   if not queued.lobby and not queued.terminal and queued.expires>now then waiting[queued.format]=(waiting[queued.format] or 0)+1 end
  end
  response.waiting=waiting
 end
 if entry and entry.job==self.options.job and entry.terminal then
  response.notice=entry.notice
  response.unavailable=true
  return response
 end
 if entry and entry.job==self.options.job then
  local cachedContent=self.cache[playlist(entry.format,entry.gameTypeId)]
  local lackContent=cachedContent and not cachedContent.slots
  response.entry={format=entry.format,tankId=entry.tank,joined=entry.joined,
   notice=if lackContent then "No eligible published content for this format." else entry.notice}
  local lobby=entry.lobby and state.lobbies[entry.lobby]
  if not lobby and self.options.fillAfter then
   local waiting={}
   local now=self.options.clock()
   for id,member in state.entries do
    if member.format==entry.format and member.gameTypeId==entry.gameTypeId and not member.lobby and not member.terminal and member.expires>now then
     table.insert(waiting,{id=id,name=member.name,joined=member.joined,you=id==user})
    end
   end
   table.sort(waiting,function(a,b)
    return if a.joined==b.joined then tonumber(a.id)<tonumber(b.id) else a.joined<b.joined
   end)
   local capacity=Queue.formats[entry.format] or (cachedContent and cachedContent.slots and #cachedContent.slots) or #waiting
   local group,offset=waiting[1],1
   for i,member in waiting do
    if member.you then
     offset=math.floor((i-1)/math.max(1,capacity))*math.max(1,capacity)+1
     group=waiting[offset]
     break
    end
   end
   local deadline=(group and group.joined or entry.joined)+self.options.fillAfter
   if self.options.preMatch then
    response.entry.capacity=capacity
    response.entry.gameType=cachedContent and cachedContent.gameType or nil
    response.entry.members={}
    for i=offset,math.min(#waiting,offset+capacity-1) do
     local member=waiting[i]
     table.insert(response.entry.members,{name=member.name,you=member.you})
    end
   end
   if entry.format~="no_teams" or deadline>self.options.clock() then
    response.entry.fillDeadline=deadline
   elseif cachedContent and cachedContent.filledSizes and not response.entry.notice then
    local waiting=#waiting
    local fits=false
    for count=1,waiting do
     if cachedContent.filledSizes[tostring(count)] then fits=true;break end
    end
    if not fits then response.entry.notice="Waiting for more human racers. The available games don’t allow autonomous fill for this roster." end
   end
  end
  if lobby then
   response.lobby={id=entry.lobby,phase=lobby.phase,deadline=lobby.deadline,selection=self:display(lobby.presentation),
    modeSkipped=lobby.modeSkipped,worldSkipped=lobby.worldSkipped,modeName=lobby.modeName,
    accepted=entry.accepted,ready=entry.ready~=nil,team=entry.team,members={}}
   if lobby.phase=="VoteMode" or lobby.phase=="VoteWorld" then
    local counts,voted=Voting.tally(lobby.ballot)
    local ballot={id=lobby.ballot.id,voted=voted,selected=lobby.ballot.votes[user],candidates={}}
    for index,candidate in self:display(lobby.ballot.id) do
     local display=table.clone(candidate.display)
     display.total=counts[index]
     ballot.candidates[index]=display
    end
    response.lobby.ballot=ballot
   end
   for _,member in state.entries do
    if member.lobby==entry.lobby then
     table.insert(response.lobby.members,{name=member.name,team=member.team,accepted=member.accepted,ready=member.ready~=nil})
    end
   end
   table.sort(response.lobby.members,function(a,b)return a.name<b.name end)
  end
 end
 return response
end

function Public:poll()
 local options=self.options
 local state=self.queue:read()
 local now=options.clock()
 local users,invalid={},{}
 local available,advanced={},{}
 self.notices=self.notices or {}
 for user in self.localUsers do
  local entry=state and state.entries[user]
  if not entry or entry.job~=options.job then
   self.localUsers[user]=nil
   self.travel[user]=nil
   self.notified[user]=nil
   self.autoReady[user]=nil
   self:note("Entry expired or closed",user)
   self.notices[user]="Matchmaking ended or the offer expired."
   continue
  end
  local actor=tonumber(user)
  users[user]=options.present(actor)
  invalid[user]=entry.ready and entry.ready.revision~=options.revision(actor)
  local lobby=entry.lobby and state.lobbies[entry.lobby]
  if not lobby then
   if not entry.terminal then available[playlist(entry.format,entry.gameTypeId)]=entry end
  elseif lobby.phase=="Travel" then
   local record=options.transport:read("m:"..entry.lobby)
   if not record or record.phase=="Closed" or record.phase=="Active" then
    self:note("Travel ended",record and (record.reason or record.phase) or "Admission expired")
    self.notices[user]=record and record.reason or nil
    state=self.queue:close(entry.lobby)
   elseif record.phase=="Waiting" and record.admissionUntil<=now then
    self:note("Admission timeout",entry.lobby)
    options.transport:close(record.id,record.token,"Admission timed out")
   elseif users[user] and self.travel[user]~=entry.lobby and invalid[user] then
    options.transport:close(record.id,record.token,"A tank configuration changed after readiness")
    self:note("Preparation invalidated",entry.lobby)
   elseif users[user] and self.travel[user]~=entry.lobby then
    self.travel[user]=entry.lobby
    local ok,reason=options.coordinator:travel(actor,record)
    if not ok then self:note("Teleport failed",reason) end
   end
  elseif not advanced[entry.lobby] and (lobby.phase=="SelectMode" or lobby.phase=="SelectWorld" or lobby.phase=="Pin"
   or ((lobby.phase=="VoteMode" or lobby.phase=="VoteWorld") and lobby.deadline<=now)) then
   advanced[entry.lobby]=true
   state=self:advance(state,entry.lobby)
  elseif lobby.phase=="Prepare" and users[user] and (options.preMatch or not invalid[user]) then
   if options.preMatch then
    state=self:refreshCommitted(state,user,entry,lobby,now)
    local updated=state.entries[user]
    invalid[user]=updated and updated.ready and updated.ready.revision~=options.revision(actor)
   elseif self.options.fillAfter and not entry.ready and self.autoReady[user]~=entry.lobby then
    self.autoReady[user]=entry.lobby
    local ok,reason=pcall(self.request,self,actor,"Ready",{lobby=entry.lobby,tankId=entry.tank})
    if ok then state=self.cached
    else self.notices[user]="Check your tank and confirm readiness to continue.";self:note("Tank needs preparation",reason) end
   end
   local allReady=true
   for memberId,member in state.entries do
    if member.lobby~=entry.lobby then continue end
    if not member.ready or (options.preMatch and now>=lobby.deadline and not member.finalized) or (member.job==options.job and
     (not options.present(tonumber(memberId)) or member.ready.revision~=options.revision(tonumber(memberId))
     or (options.configuring and options.configuring(tonumber(memberId))))) then
     allReady=false
     break
    end
   end
   if allReady then
    local token=options.id()
    local claimed=self.queue:claim(entry.lobby,token)
    local allocation=claimed.lobbies[entry.lobby]
    state=claimed
    if allocation and allocation.worker==token then
     self:deploy(claimed,entry.lobby,allocation)
     state=self.queue:read()
     break
    end
   end
  end
  if not lobby or lobby.phase~="Travel" then self.travel[user]=nil end
 end
 if now>=self.nextHeartbeat then
  self.nextHeartbeat=now+options.heartbeat
  local updated=self.queue:heartbeat(options.job,users,invalid)
  for id,lobby in state and state.lobbies or {} do
   if not updated.lobbies[id] and lobby.deadline<=now then self:note(lobby.phase.." timeout",id) end
  end
  state=updated
 end
 for _,entryType in available do
  local format,gameTypeId=entryType.format,entryType.gameTypeId
  local count,oldest=0,math.huge
  for _,entry in state and state.entries or {} do
   if entry.format==format and entry.gameTypeId==gameTypeId and not entry.lobby and not entry.terminal and entry.expires>now then count+=1;oldest=math.min(oldest,entry.joined) end
  end
  local slots,individualSizes,_,filledSizes=self:availability(format,false,gameTypeId)
  if options.preMatch and not slots then
   state=self.queue:unavailable(format,options.job,"No eligible published maps are available for this format.",gameTypeId)
  elseif slots and (count>=#slots or (options.fillAfter and now>=oldest+options.fillAfter)) then
   local id=options.id()
   state=self.queue:form(format,id,slots,individualSizes,filledSizes,gameTypeId)
   self:note(if state.lobbies[id] then "Match formed" else "Claim lost",format)
  end
 end
 self.cached=state
 local visible={}
 for _,lobby in self.cached and self.cached.lobbies or {} do
  local displayId=lobby.presentation or (lobby.ballot and lobby.ballot.id)
  if displayId then visible[displayId]=true end
 end
 for id in self.displays do if not visible[id] then self.displays[id]=nil end end
 if options.notify then
  for user in self.localUsers do
   local entry=self.cached and self.cached.entries[user]
   local lobby=entry and entry.lobby and self.cached.lobbies[entry.lobby]
   if lobby and lobby.phase=="Accept" and self.notified[user]~=entry.lobby then
    self.notified[user]=entry.lobby
    options.notify(tonumber(user),entry.lobby)
   end
  end
 end
end

function Public:step()
 local now=self.options.clock()
 if self.polling or next(self.localUsers)==nil or now<self.nextPoll then return end
 self.nextPoll=now+self.options.interval
 self.polling=true
 task.spawn(function()
  local ok,reason=pcall(self.poll,self)
  self.polling=false
  self.failures=if ok then 0 else math.min(self.failures+1,4)
  if not ok then
   self:note("Matchmaking service failure",reason)
   self.nextPoll=now+self.options.interval*2^self.failures
  end
 end)
end

function Public:depart(actor)
 local user=tostring(actor)
 self.pendingJoins[user]=nil
 if self.notices then self.notices[user]=nil end
 self.travel[user]=nil
 self.notified[user]=nil
 local queued=self.localUsers[user]
 self.localUsers[user]=nil
 if next(self.localUsers)==nil then
  self.cached=nil
  table.clear(self.displays)
 end
 if queued then pcall(self.queue.leave,self.queue,user,self.options.job) end
end

function Public:shutdown()
 for user in self.localUsers do self:depart(tonumber(user)) end
end

return Public
