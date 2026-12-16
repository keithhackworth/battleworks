local Goals=require(script.Parent.ArenaGoals)
local Opponents=require(script.Parent.ArenaOpponents)
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Formats=require(Shared.ArenaFormats)
local Settings=require(Shared.WorldSettings)
local Metadata=require(Shared.ArenaWorldMetadata)
local MarkerValidation=require(Shared.ArenaMarkerValidation)
local Setup=require(script.Parent.ArenaMatchSetup)
local Match=require(script.Parent.ArenaMatch)
local Specific=require(script.Parent.SpecificTankDeployment)
local Rewards=require(script.Parent.RewardPolicy)
local Lobby={}
Lobby.__index=Lobby

function Lobby.new(options)
 return setmetatable({options=options,members={},codes={},reservations={},grants={},nextSweep=0},Lobby)
end

local function same(a,b)
 if type(a)~=type(b) then return false end
 if type(a)~="table" then return a==b end
 for k,v in a do if not same(v,b[k]) then return false end end
 for k in b do if a[k]==nil then return false end end
 return true
end

local function reset(lobby)
 for _,member in lobby.members do member.ready=nil end
end

function Lobby:close(lobby)
 lobby.closed=true
 if self.options.transport and lobby.id then
  task.spawn(function() pcall(self.options.transport.closeLobby,self.options.transport,lobby.id,self.options.job) end)
 end
 if lobby.match and not lobby.match.terminal and not lobby.match:cancel("Private lobby closed") then
  lobby.cleanupPending=true
  return
 end
 for id in lobby.members do self.members[id]=nil end
 for id in lobby.invites do
  local invite=lobby.invites[id]
  self.codes[invite.code]=nil
 end
 if lobby.match and self.options.forget then self.options.forget(lobby.match) end
 if lobby.snapshotId then self.grants[lobby.snapshotId]=nil end
 self:release(lobby)
 lobby.closed=true
end

function Lobby:release(lobby)
 for key,owner in self.reservations do if owner==lobby then self.reservations[key]=nil end end
end

function Lobby:depart(actor)
 local lobby=self.members[actor]
 if not lobby then return end
 if lobby.launching or (lobby.match and lobby.match.travelRecord and not lobby.match.terminal) then return end
 if lobby.host==actor then self:close(lobby);return end
 self.members[actor]=nil
 lobby.members[actor]=nil
 if lobby.snapshotId and self.grants[lobby.snapshotId] then
  self.grants[lobby.snapshotId].permitted[tostring(actor)]=nil
 end
 if lobby.match and not lobby.match.terminal and not lobby.match:cancel("A private match participant left") then
  lobby.cancelPending=true
 end
 reset(lobby)
end

function Lobby:leaveForQueue(actor)
 local lobby=self.members[actor]
 if not lobby then return true end
 if lobby.busy or lobby.launching then return false end
 local match=lobby.match
 if match and match.travelRecord and not match.terminal then
  if not match:cancel("A participant switched to matchmaking") then return false end
 end
 self:depart(actor)
 return not self.members[actor] and not lobby.cancelPending
end

function Lobby:world(service,lobby)
 local choice=assert(lobby.world,"Select a world")
 if choice.kind=="Game" then
  assert(service.authoredRotation==true,"Published world games are temporarily unavailable")
  local pointer=service.catalog:getPointer("game",choice.id)
  assert(pointer and pointer.active,"Published game is unavailable")
  local snapshot=assert(service:getPublished("game",choice.id,choice.version),"Published game version unavailable")
  local value=snapshot.value
  assert(not Settings.isTrainingWorld(value.document.id),"Training Grounds is unavailable for private competition")
  if value.gameTypeId then
   local classification=service:gameTypes()[value.gameTypeId]
   assert(service:gameType(lobby.host,classification),"Game type is unavailable")
   for member in lobby.members or {} do
    assert(service:gameType(member,classification),"A participant cannot access this game type")
   end
  end
  assert(not value.worldPolicy or value.worldPolicy.privateCompetition~=false,"This game’s published world does not allow private competition.")
  local document,specs=self.options.setup.validateWorld(value.document)
  value.document=document
  value.bodies=specs and MarkerValidation.collisionBoxes(document,specs)
  return value,snapshot.version
 end
 if choice.kind=="Published" then
  local pointer=service.catalog:getPointer("world",choice.id)
  assert(pointer and pointer.active and pointer.version==choice.version,"Published world changed. Select the latest revision.")
  local version=assert(service:getPublished("world",choice.id,pointer.version))
  assert(not Settings.isTrainingWorld(version.value.document.id),"Training Grounds is unavailable for private competition")
  return version.value,version.version
 end
 local saved=assert(self.options.worlds.store:load(lobby.host,choice.id),"Saved world unavailable")
 assert(saved.revision==choice.revision,"Saved world changed. Select its latest revision.")
 local worlds=self.options.worlds
 if worlds.privateCompetitionAllowed then
  assert(worlds:privateCompetitionAllowed(lobby.host,saved),"Enable private competition in Global World Settings.")
 end
 local identity=saved.document.gameplay and saved.document.gameplay.sourceIdentity
 assert(not lobby.sourceIdentity or lobby.sourceIdentity==identity,"Saved world was replaced. Select it again.")
 local document,bodies=service.loadWorld(lobby.host,choice.id,choice.revision,identity)
 local _,draft=service:findWorldDraft(lobby.host,lobby.host,choice.id,identity)
 return {document=document,bodies=bodies,metadata=Metadata.normalize(draft and draft.value.metadata,document)},nil,identity
end

function Lobby:worldChoices(service,actor,developer)
 local worlds={}
 if developer then
  for _,item in self.options.worlds.store:list(actor) do
   if Settings.isTrainingWorld(item.id) then continue end
   table.insert(worlds,{kind="Saved",id=item.id,revision=item.revision,name=item.name})
  end
  for _,item in service:listPublished("world") do
   if item.active then table.insert(worlds,{kind="Published",id=item.id,version=item.version,name=item.summary.name}) end
  end
 end
 if service.authoredRotation==true then
  local types
  for _,item in service:listPublished("game") do
   if item.active and item.summary.privateCompetition~=false then
    local classification
    if item.summary.gameTypeId then
     types=types or service:gameTypes()
     classification=types[item.summary.gameTypeId]
     if not service:gameType(actor,classification) then continue end
    end
    table.insert(worlds,{gameTypeId=item.summary.gameTypeId,
     gameType=classification and (classification.name..(if classification.approved then "" else " (Pending Approval)")),kind="Game",id=item.id,version=item.version,name=item.summary.name,
     worldName=item.summary.worldName,category=item.summary.category,thumbnail=item.summary.thumbnail})
   end
  end
 end
 return worlds
end

function Lobby:modeChoices(service,lobby)
 local modes={}
 if lobby.world then
  local world=self:world(service,lobby)
  local entries=if lobby.world.kind=="Game" then {{mode=world.mode,version=lobby.world.version}}
   else Setup.modes(service,lobby.host,false)
  for _,entry in entries do
   local mode=entry.mode
   local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
   local result={id=mode.id,version=entry.version,name=mode.name,formats={},rules={}}
   for _,id in Formats.ids(mode.formats) do
    local shape=Formats.find(mode,id,descriptor)
    local evaluated=self:evaluate(service,lobby,mode,world,id,nil)
    result.formats[id]={teams=shape.teams,minPlayers=shape.minPlayers,maxPlayers=shape.maxPlayers,
     eligible=evaluated.eligible,issues=evaluated.issues,defaults=evaluated.rules}
   end
   for id,rule in descriptor.rules do
    if lobby.world.kind~="Game" and rule.privateOverride and table.find(mode.privateOverrides or {},id) then result.rules[id]=rule end
   end
   table.insert(modes,result)
  end
 end
 return modes
end

function Lobby:catalog(service,actor,developer)
 local games,seen={},{}
 for _,choice in self:worldChoices(service,actor,false) do
  if seen[choice.id] then continue end
  seen[choice.id]=true
  local ok,modes=pcall(self.modeChoices,self,service,{host=actor,world=choice})
  local mode=ok and modes[1]
  if not mode then continue end
  local available={}
  for format,info in mode.formats do if info.eligible then table.insert(available,format) end end
  if #available==0 then continue end
  table.sort(available)
  choice.formats=available
  for _,format in available do
   if mode.formats[format].maxPlayers then
    choice.individualFormat={id=mode.id,version=mode.version,format=format}
    break
   end
  end
  if #available==1 and not next(mode.rules) then
   choice.format={id=mode.id,version=mode.version,format=available[1]}
  end
  table.insert(games,choice)
 end
 table.sort(games,function(a,b) return if a.name==b.name then a.id<b.id else a.name<b.name end)
 return {games=games,developer=developer==true}
end

function Lobby:savedCatalog(service,actor)
 local games={}
 for _,item in self.options.worlds.store:list(actor) do
  local world={kind="Saved",id=item.id,revision=item.revision,name=item.name}
  local ok,modes=pcall(self.modeChoices,self,service,{host=actor,world=world})
  if not ok then continue end
  for _,mode in modes do
   for id,info in mode.formats do
    if info.eligible then
     table.insert(games,{id=world.id..":"..mode.id..":"..tostring(mode.version)..":"..id,
      name=mode.name,worldName=world.name,formats={id},world={kind="Saved",id=world.id,revision=world.revision},
      format={id=mode.id,version=mode.version,format=id}})
    end
   end
  end
 end
 table.sort(games,function(a,b)
  if a.worldName~=b.worldName then return a.worldName<b.worldName end
  if a.name~=b.name then return a.name<b.name end
  return a.id<b.id
 end)
 return {games=games,saved=true}
end

function Lobby:choices(service,lobby,developer)
 local worlds=if developer then self:worldChoices(service,lobby.host,true) else self:catalog(service,lobby.host,false).games
 local modes=self:modeChoices(service,lobby)
 if not developer then
  for _,mode in modes do
   for id,format in mode.formats do if not format.eligible then mode.formats[id]=nil end end
  end
 end
 return {worlds=worlds,modes=modes}
end

function Lobby:evaluate(service,lobby,mode,world,id,rules)
 local authored=lobby.world.kind=="Game"
 if authored then assert(not next(rules or {}),"Published games use their configured rules") end
 local published=authored or lobby.world.kind=="Published"
 local result=service:evaluate(mode,if authored then world.document.id else lobby.world.id,world,id,
  {private=not published,authored=authored,privateRules=rules})
 if result.eligible then
  local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
  local format=Formats.find(mode,id,descriptor)
  local ok,reason=self.options.setup.checkDeployment(world,mode.id,format.teams,Opponents.vehicles(world.autonomous),format.maxPlayers,result.rules)
  if not ok then result.eligible=false;table.insert(result.issues,reason) end
 end
 return result
end

function Lobby:selection(service,lobby,rules)
 local world,version=self:world(service,lobby)
 local choice=assert(lobby.mode,"Choose a game mode")
 local mode
 if lobby.world.kind=="Game" then
  assert(choice.id==world.mode.id and choice.version==version,"Select the published game format")
  mode=world.mode
 else
  for _,entry in Setup.modes(service,lobby.host,false) do
   if entry.mode.id==choice.id and entry.version==choice.version then mode=entry.mode;break end
  end
 end
 assert(mode,"Game mode is no longer available")
 local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
 local format=assert(Formats.find(mode,lobby.format,descriptor),"Choose a supported format")
 local checked=self:evaluate(service,lobby,mode,world,lobby.format,rules)
 assert(checked.eligible,table.concat(checked.issues,"; "))
 return {world=world,version=version,mode=mode,format=format,checked=checked,
  runtime=assert(service.registry:runtime(mode.implementation,mode.implementationVersion))}
end

function Lobby:view(actor,lobby)
 if self.options.profileRevision and (not lobby.match or lobby.match.terminal) then
  for id,member in lobby.members do
   if member.ready and self.options.profileRevision(id)~=member.ready.profileRevision then member.ready=nil end
  end
 end
 local invites={}
 if actor==lobby.host then
  for id,invite in lobby.invites do if invite.expires>self.options.clock() then
   table.insert(invites,{userId=id,code=invite.code,expires=invite.expires})
  end end
 end
 local members={}
 for id,member in lobby.members do
  table.insert(members,{userId=id,name=self.options.name(id),team=member.team,tankId=if actor==id then member.tankId else nil,
   tankName=member.ready and member.ready.tank.name,ready=member.ready~=nil})
 end
 table.sort(members,function(a,b) return a.userId<b.userId end)
 local world=lobby.world
 if world and actor~=lobby.host and world.kind=="Saved" then world={kind=world.kind,name=world.name or "Host's saved world"} end
 return {host=lobby.host,members=members,world=world,mode=lobby.mode,format=lobby.format,shape=lobby.shape,
  privateStartDelay=lobby.privateStartDelay,publicMatch=lobby.publicMatch==true,rules=lobby.rules,ruleLabels=lobby.ruleLabels,bots=lobby.bots,invites=invites,match=lobby.match and lobby.match:view(actor),
  editor=lobby.editor and actor==lobby.host,travelPending=lobby.match and lobby.match.travelRecord~=nil}
end

function Lobby:readiness(actor,tank,assets,selection)
 return {tank=tank,assets=assets,rules=selection.checked.rules,objectives=selection.checked.objectives,
  profileRevision=self.options.profileRevision and self.options.profileRevision(actor)}
end

local function authoredRoster(configuration,lobby)
 local starts=Specific.compile(configuration.world.document,configuration.mode.id,Specific.geometry(configuration.world.bodies))
 local seats={}
 for user,member in lobby.members do table.insert(seats,{userId=user,team=member.team}) end
 table.sort(seats,function(a,b)return a.userId<b.userId end)
 return Specific.slots(starts,seats,configuration.format.teams,configuration.checked.rules)
end

function Lobby:start(service,lobby)
 assert(not lobby.match or lobby.match.state=="Results","A match is already running")
 local configuration=self:selection(service,lobby,lobby.rules)
 local rules=configuration.checked.rules
 local format=configuration.format
 local authored,claimed=authoredRoster(configuration,lobby)
 local authoredPlayers={}
 for _,slot in authored or {} do if slot.userId then authoredPlayers[slot.userId]=slot.tank end end
 local slots,keys=authored or {},{}
 local function add(user,kind,tankId,team,id,ready)
  local mode=configuration.mode
  local tank,reason,assets=self.options.setup.resolveTank(user or lobby.host,{kind=kind,tankId=tankId},mode,rules)
  assert(tank,reason)
  if user then
   if not ready or not same(self:readiness(user,tank,assets,configuration),ready) then
    lobby.members[user].ready=nil
    error("A tank configuration changed. Confirm readiness again.",0)
   end
  end
  if configuration.runtime.validateTank then
   local ok,issue=configuration.runtime.validateTank(tank,mode,rules,{kind=kind,userId=user})
   assert(ok,issue)
  end
  if user then
   local key=tostring(user)..":tank:"..tankId
   assert(not keys[key] and not self.reservations[key],"Tank is already reserved")
   keys[key]=true
  end
  for _,asset in assets or {} do
   local key=tostring(user)..":"..asset
   assert(not keys[key] and not self.reservations[key],"Tank equipment is already reserved")
   keys[key]=true
  end
  table.insert(slots,{id=id,team=team,kind=kind,userId=user,tank=tank})
 end
 for user,member in lobby.members do
  assert(self.options.present(user),"A participant disconnected")
  if claimed and claimed[user] then
   assert(member.ready and same(member.ready,self:readiness(user,authoredPlayers[user],nil,configuration)),
    "Confirm readiness for the authored tank")
  else add(user,"Player",member.tankId,member.team,"player_"..user,member.ready) end
 end
 for index,bot in lobby.bots do add(nil,bot.kind,bot.tankId,bot.team,"bot_"..index) end
 if configuration.world.autonomous then
  Opponents.fill(configuration.world.autonomous,slots,format.teams,format.maxPlayers)
 end
 if authored and configuration.runtime.validateTank then
  for _,slot in slots do
   if slot.authoredStart then
    local ok,reason=configuration.runtime.validateTank(slot.tank,configuration.mode,rules,slot)
    assert(ok,slot.id..": "..(reason or "Tank is incompatible"))
   end
  end
 end
 table.sort(slots,function(a,b)return a.id<b.id end)
 if configuration.runtime.validateParticipants then
  local ok,reason=configuration.runtime.validateParticipants(slots,rules)
  assert(ok,reason)
 end
 if next(format.teams) then
  local counts={}
  for _,slot in slots do
   assert(slot.team and format.teams[slot.team],"Assign every participant to a team")
   counts[slot.team]=(counts[slot.team] or 0)+1
  end
  for team,size in format.teams do assert(counts[team]==size,"Fill exactly "..size.." slots for "..team) end
 end
 local deploymentCount=format.maxPlayers
 if format.maxPlayers and rules.raceEnabled then
  assert(#slots>=format.minPlayers,"Select at least "..format.minPlayers.." racers for this format")
  assert(#slots<=format.maxPlayers,"This format allows at most "..format.maxPlayers.." racers")
  deploymentCount=#slots
 end
 local feasible,issue=Goals.checkOccupancy({mode=configuration.mode,teams=format.teams,participants=slots,
  objectives=configuration.checked.objectives})
 assert(feasible,issue)
 local ok,reason=self.options.setup.validateTanks(configuration.world,configuration.mode,format.teams,slots,deploymentCount,rules)
 assert(ok,reason)
 local id=self.options.id()
 local worldVersion=configuration.version
 if not worldVersion and self.options.transport then worldVersion=id end
 if not worldVersion then
  local permitted={}
  for user in lobby.members do permitted[tostring(user)]=true end
  local expiresAt=self.options.clock()+3600
  local snapshot=service.catalog:savePrivateWorld(id,{document=configuration.world.document,metadata=configuration.world.metadata,
   mode={id=configuration.mode.id,version=lobby.mode.version},format=lobby.format,rules=configuration.checked.rules,
   objectives=configuration.checked.objectives,permitted=permitted,expiresAt=os.time()+3600})
  assert(not lobby.closed,"Lobby closed")
  self.grants[id]={version=snapshot.version,permitted=permitted,expiresAt=expiresAt}
  worldVersion=snapshot.version
 end
 local config=Match.configuration({id=id,classification="Private",hostUserId=lobby.host,format=lobby.format,privateStartDelay=lobby.privateStartDelay,
  publicationId=if lobby.world.kind=="Game" then lobby.world.id else nil,
  rewardPolicy=if authored then Rewards.pin(nil,configuration.mode.id,false) else nil,
  world={version=worldVersion,document=configuration.world.document,metadata=configuration.world.metadata},
  mode=configuration.mode,modeVersion=lobby.mode.version,rules=configuration.checked.rules,objectives=configuration.checked.objectives,
  teams=format.teams,minPlayers=format.minPlayers,maxPlayers=format.maxPlayers,participants=slots,teamNames=configuration.world.teamNames})
 assert(not lobby.closed,"Lobby closed")
 for key in keys do self.reservations[key]=lobby end
 lobby.launching=self.options.transport~=nil
 local created,match=pcall(self.options.launch,config,configuration.runtime,lobby,keys)
 lobby.launching=false
 if not created then self.grants[id]=nil;self:release(lobby);error(match,0) end
 if lobby.closed then
  match:cancel("Lobby closed during launch")
  if self.options.forget then self.options.forget(match) end
  self.grants[id]=nil
  self:release(lobby)
  return
 end
 if lobby.snapshotId then self.grants[lobby.snapshotId]=nil end
 lobby.snapshotId=id
 if lobby.match and self.options.forget then self.options.forget(lobby.match) end
 lobby.match=match
end

local function capacity(lobby)
 local shape=lobby.shape
 if not shape then return 12 end
 if shape.maxPlayers then return shape.maxPlayers end
 local count=0
 for _,size in shape.teams do count+=size end
 return count
end

function Lobby:setFormat(service,lobby,args)
  local mode
  for _,choice in self:modeChoices(service,lobby) do if args.id==choice.id and args.version==choice.version then mode=choice;break end end
  local format=mode and mode.formats[args.format]
  assert(format and format.eligible,if format then table.concat(format.issues,"; ") else "Format unavailable")
  lobby.mode={id=mode.id,version=mode.version,name=mode.name}
  lobby.format=args.format;lobby.shape=format;lobby.rules={};lobby.bots={}
  lobby.ruleLabels={}
  for id,rule in mode.rules do lobby.ruleLabels[id]=rule.label or id end
  local remaining=Data.copy(format.teams)
  local teams={}
  for team in remaining do table.insert(teams,team) end
  table.sort(teams)
  for _,entry in lobby.members do
   entry.team=nil
   for _,team in teams do if remaining[team]>0 then entry.team=team;remaining[team]-=1;break end end
  end
  reset(lobby)
end

function Lobby:request(service,actor,action,args,developer)
 if action=="Catalog" then return self:catalog(service,actor,developer) end
 if action=="SavedCatalog" then
  assert(developer,"Arena developer permission required")
  return self:savedCatalog(service,actor)
 end
 local lobby=self.members[actor]
 local coordinator=self.options.coordinator
 if coordinator then
  local routed=coordinator:state(actor,action)
  if routed then return routed end
  if action=="Resume" then
   local assignment=assert(self.options.transport:assigned(actor),"No active assignment")
   local ok,reason=coordinator:travel(actor,assignment)
   assert(ok,reason)
   return {traveling=true}
  end
 end
 if action=="State" then
  if lobby and lobby.match and lobby.match.terminal then self:release(lobby) end
  local tanks={}
  for _,choice in self.options.setup.participantChoices(actor) do
   if choice.kind~="Player" or not choice.tankId:match("^stock:") then table.insert(tanks,choice) end
  end
  return {lobby=lobby and self:view(actor,lobby),tanks=tanks,
   players=self.options.players(actor),invited=self:incoming(actor),crossServer=coordinator~=nil,
   developer=developer==true,canResume=coordinator and not lobby and self.options.transport:assigned(actor)~=nil}
 end
 if (action=="Create" or action=="Join") and self.options.checkQueue then self.options.checkQueue(actor) end
 if action=="Create" then
  assert(not lobby,"Leave your current lobby first")
  assert(not args.editor or developer,"Arena developer permission required")
  lobby={host=actor,members={[actor]={}},invites={},bots={},rules={},editor=args.editor==true}
  if args.world then
   if args.world.kind=="Game" then
    Data.keys(args.world,{kind=true,id=true,version=true})
    for _,game in self:catalog(service,actor,false).games do
     if game.id==args.world.id and game.version==args.world.version then lobby.world=game;break end
    end
    assert(lobby.world,"This game is unavailable. Choose another game.")
   else
    assert(developer,"Arena developer permission required")
    Data.keys(args.world,{kind=true,id=true,revision=true})
    assert(args.world.kind=="Saved" and type(args.world.id)=="string" and #args.world.id<=64 and type(args.world.revision)=="number","Select a saved world revision")
    lobby.world=Data.copy(args.world)
    local world,_,identity=self:world(service,lobby)
    lobby.world.name=world.document.name
    lobby.sourceIdentity=identity
   end
  end
  if args.format then self:setFormat(service,lobby,args.format) end
  if self.options.transport then
   lobby.id=self.options.id()
   assert(self.options.transport:advertise(lobby.id,self.options.job,self.options.place),"Lobby unavailable")
   lobby.nextAdvertise=self.options.clock()+25
  end
  self.members[actor]=lobby
  return {lobby=self:view(actor,lobby)}
 end
 if action=="Join" then
  assert(not lobby and type(args.code)=="string" and #args.code<=80,"Enter a private invitation code")
  local invite=self.codes[args.code]
  if not invite and self.options.transport then
   local route=assert(self.options.transport:invitation(actor,args.code),"Invitation is unavailable")
   assert(route.job~=self.options.job,"Invitation is unavailable")
   local ok,reason=self.options.transport:travel(assert(self.options.player(actor)),{
    place=route.place,job=route.job,hint={arenaInvite=args.code},
   })
   assert(ok,reason)
   return {traveling=true}
  end
  assert(invite,"Invitation is unavailable")
  lobby=invite.lobby
  assert(invite.userId==actor and invite.expires>self.options.clock() and not lobby.closed,"Invitation is unavailable")
  assert(not lobby.busy and (not lobby.match or lobby.match.terminal),"The host is starting a match")
  if lobby.world and lobby.world.gameTypeId then
   service=service or (self.options.service and self.options.service())
   assert(service and service:gameType(actor,service:gameTypes()[lobby.world.gameTypeId]),"Game type is unavailable")
  end
  local count=0
  for _ in lobby.members do count+=1 end
  assert(count<capacity(lobby),"Lobby is full")
  if self.options.transport then
   assert(self.options.transport:consume(actor,args.code,lobby.id),"Invitation is unavailable")
   assert(not lobby.closed and not lobby.busy and not self.members[actor],"Lobby changed. Ask for another invitation.")
  end
  lobby.members[actor]={}
  self.members[actor]=lobby
  self.codes[args.code]=nil
  lobby.invites[actor]=nil
  reset(lobby)
  return {lobby=self:view(actor,lobby)}
 end
 assert(lobby and not lobby.closed,"Join a private lobby first")
 if action=="Leave" then
  if lobby.match and lobby.match.travelRecord and not lobby.match.terminal then
   assert(actor==lobby.host,"Wait until the match ends or ask the host to cancel.")
   self:close(lobby)
  else self:depart(actor) end
  return {}
 end
 assert(not lobby.busy,"The host is updating the match")
 assert(not lobby.match or lobby.match.state=="Results","The match is in progress")
 local member=lobby.members[actor]
 lobby.busy=true
 local ok,result=pcall(function()
  if action=="Choices" then assert(actor==lobby.host,"Only the host selects the world");return self:choices(service,lobby,developer) end
  if action=="Tank" then
   assert(type(args.id)=="string" and #args.id<=100,"Select a tank")
   member.tankId=args.id;member.ready=nil
  elseif action=="Ready" then
   local selected=self:selection(service,lobby,lobby.rules)
   local tank,reason,assets
   for _,slot in authoredRoster(selected,lobby) or {} do if slot.userId==actor then tank=slot.tank;break end end
   if not tank then tank,reason,assets=self.options.setup.resolveTank(actor,{kind="Player",tankId=member.tankId},selected.mode,selected.checked.rules) end
   assert(tank,reason)
   if selected.runtime.validateTank then
    local valid,issue=selected.runtime.validateTank(tank,selected.mode,selected.checked.rules,{kind="Player",userId=actor})
    assert(valid,issue)
   end
   member.ready=Data.copy(self:readiness(actor,tank,assets,selected))
  else
   assert(actor==lobby.host,"Only the host can change this setting")
   if action=="Invite" then
    local id=args.userId
    assert(Data.finite(id) and id%1==0 and id>0 and id~=actor and not self.members[id],"Select an available player")
    local localPlayer=self.options.present(id)
    assert(localPlayer or (self.options.transport and self.options.friend(actor,id)),"Select a connected player or a Roblox friend")
    local previous=lobby.invites[id]
    if previous then
     if self.options.transport then self.options.transport:revoke(previous.code,lobby.id) end
     self.codes[previous.code]=nil
    end
    local invite={lobby=lobby,userId=id,expires=self.options.clock()+120,code=self.options.id()}
    if self.options.transport then self.options.transport:invite(lobby.id,id,invite.code) end
    lobby.invites[id]=invite;self.codes[invite.code]=invite
    if not localPlayer then return {invite={userId=id,code=invite.code}} end
   elseif action=="Revoke" then
    local invite=assert(lobby.invites[args.userId],"Invitation unavailable")
    if self.options.transport then self.options.transport:revoke(invite.code,lobby.id) end
    self.codes[invite.code]=nil
    lobby.invites[args.userId]=nil
   elseif action=="World" then
    local choice
    for _,world in self:choices(service,{host=actor},developer).worlds do
     if args.kind==world.kind and args.id==world.id and (world.kind~="Game" or args.version==world.version) then choice=world;break end
    end
    assert(choice,"World unavailable")
    local _,_,identity=self:world(service,{world=choice,host=actor,members=lobby.members})
    lobby.world=choice;lobby.sourceIdentity=identity
    lobby.mode=nil;lobby.format=nil;lobby.shape=nil;lobby.rules={};lobby.ruleLabels=nil;lobby.bots={}
    reset(lobby)
   elseif action=="Format" then
    self:setFormat(service,lobby,args)
   elseif action=="Team" then
    assert(lobby.shape and lobby.shape.teams[args.team],"Unknown team")
    assert(lobby.members[args.userId],"Unknown participant").team=args.team
    reset(lobby)
   elseif action=="Bots" then
    assert(lobby.shape,"Select a format first")
    Data.array(args.bots,12)
    for _,bot in args.bots do
     Data.keys(bot,{kind=true,tankId=true,team=true})
     assert((bot.kind=="Stationary" or bot.kind=="Bunny") and type(bot.tankId)=="string","Invalid bot")
     assert(if lobby.shape.maxPlayers then bot.team==nil else lobby.shape.teams[bot.team],"Unknown bot team")
    end
    lobby.bots=Data.copy(args.bots);reset(lobby)
   elseif action=="Rules" then
    local rules=Data.copy(args.rules)
    self:selection(service,lobby,rules)
    lobby.rules=rules;reset(lobby)
   elseif action=="StartDelay" then
    Data.keys(args,{seconds=true})
    local seconds=args.seconds
    assert(Data.finite(seconds) and seconds%1==0 and seconds>=0 and seconds<=30,"Choose a delay from 0 to 30 seconds")
    lobby.privateStartDelay=seconds
   elseif action=="Start" then
    self:release(lobby)
    self:start(service,lobby)
   else error("Unknown private Arena action",0) end
  end
  return {lobby=self:view(actor,lobby)}
 end)
 lobby.busy=false
 if not ok then error(result,0) end
 return result
end

function Lobby:shutdown()
 local hosted={}
 for actor,lobby in self.members do if actor==lobby.host then table.insert(hosted,lobby) end end
 for _,lobby in hosted do
  if not (lobby.match and lobby.match.travelRecord and not lobby.match.terminal) then self:close(lobby) end
 end
end

function Lobby:step()
 local now=self.options.clock()
 if now<self.nextSweep then return end
 self.nextSweep=now+1
 local seen={}
 for _,lobby in self.members do
  if seen[lobby] then continue end
  seen[lobby]=true
  if self.options.transport and not lobby.closed and not lobby.polling and now>=lobby.nextAdvertise then
   lobby.nextAdvertise=now+25
   task.spawn(function() pcall(self.options.transport.advertise,self.options.transport,lobby.id,self.options.job,self.options.place) end)
  end
  if self.options.coordinator and lobby.match and lobby.match.travelRecord and not lobby.polling then
   lobby.polling=true
   task.spawn(function()
    pcall(self.options.coordinator.pollProxy,self.options.coordinator,lobby.match)
    lobby.polling=false
   end)
  end
  if lobby.cleanupPending then self:close(lobby)
  elseif lobby.cancelPending and lobby.match then
   if lobby.match.terminal or lobby.match:cancel("A private match participant left") then lobby.cancelPending=nil end
  end
  if lobby.match and lobby.match.terminal then self:release(lobby) end
 end
 for code,invite in self.codes do
  if invite.expires<=now then
   invite.lobby.invites[invite.userId]=nil
   self.codes[code]=nil
  end
 end
 for id,grant in self.grants do if grant.expiresAt<=now then self.grants[id]=nil end end
end

function Lobby:authorizeSnapshot(actor,action,reference)
 local grant=self.grants[reference.matchId]
 return action=="read" and grant~=nil and grant.version==reference.version and grant.expiresAt>self.options.clock()
  and grant.permitted[tostring(actor)]==true
end

function Lobby:incoming(actor)
 local result={}
 for code,invite in self.codes do
  if invite.expires<=self.options.clock() then
   invite.lobby.invites[invite.userId]=nil
   self.codes[code]=nil
  elseif actor==invite.userId then
   table.insert(result,{code=code,host=self.options.name(invite.lobby.host)})
  end
 end
 return result
end

return Lobby
