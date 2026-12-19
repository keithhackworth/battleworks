local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Components=require(Shared.VehicleComponents)
local Hardware=require(Shared.BWChassis)
local BusLimits=require(Shared.ArenaBusLimits)
local Assemblies=require(Shared.VehicleAssemblies)
local Programs=require(script.Parent.PlaygroundPrograms)
local RaceBot=require(script.Parent.ArenaRaceBot)
local Compatibility=require(script.Parent.BWProgramCompatibility)
local BW=require(script.Parent.BWController)
local Host=require(script.Parent.ArenaEditorHost)
local Sessions=require(script.Parent.ArenaTestSessions)
local Lobby=require(script.Parent.ArenaPrivateLobby)
local Match=require(script.Parent.ArenaMatch)
local Coordinator=require(script.Parent.ArenaDistributedHost)
local Public=require(script.Parent.ArenaPublicMatchmaking)
local RobloxTransport=require(script.Parent.ArenaRobloxTransport)
local OwnedLoadout=require(script.Parent.OwnedLoadout)
local Integration={}

function Integration.install(options)
 local worlds,royale=options.worlds,options.royale
 local studio=game:GetService("RunService"):IsStudio()
 if studio then print("[BattleWorks Arena checkpoints] Studio checkpoint diagnostics ready") end
 local host=Host.new({
  clock=os.clock,admissionTimeout=options.admissionTimeout,
  checkAvailable=function()
   assert(options.battlefieldAvailable(),"Return everybody to the menu before starting an Arena test")
  end,
  load=function(actor,document,reset,collisionDiagnostics)
   local player=assert(options.players:GetPlayerByUserId(actor),"Test host left")
   local canonical,specs,settings=worlds:validate(document)
   options.installWorld(player,canonical,specs,settings,if reset then "ArenaTestReset" else "ArenaTest",collisionDiagnostics)
  end,
  restore=function() assert(options.restoreWorld()) end,
  spawnClear=options.spawnClear,resetRaceWorld=options.resetRaceWorld,
  spawn=function(matchId,run,round,slot,index,pose,life)
   local config=slot.tank
   local id=string.format("%s:%d:%d:%s",matchId,run,round,slot.id)
   if life>1 then id..=":"..life end
   local tank=assert(options.spawnTank(id,nil,config.model,index,Components.decodeAssembly(config.assembly),pose))
   tank.id=id
   tank.arenaMatchId=matchId
   tank.arenaParticipant=slot.id
   tank.arenaTeam=slot.team
   tank.arenaLife=life
   tank.arenaAutoOnly=config.autoOnly
   tank.authoredControl=if slot.authoredStart then (if config.autoOnly then "Auto" else "Manual") else nil
   tank.slot={id=id,index=index,epoch=0,generation=0,tank=tank}
   tank.state.generation=0
   tank.state.controlMode="Manual"
   tank.state.paint=Data.copy(config.paint)
   tank.state.tankName=config.name
   tank.hardware=Hardware.copy(config.hardware)
   BW.applyHardware(tank)
   tank.occupantBWSource=config.source
   tank.prompt={Enabled=false}
   return tank
  end,
  startBunny=function(tank,slot)
   tank.state.controlMode="Auto"
   return BW.start(tank,slot.tank.source)
  end,
  remove=function(tank)
   if tank.promptConnection then tank.promptConnection:Disconnect() end
   options.removeTank(tank.id,tank)
  end,
  possess=function(user,tank,manual)
   local member=assert(royale.members[user],"Test participant left")
   if tank then
    royale:possessTestTank(member,tank,manual)
   elseif member.tank then
    royale:release(member,"No test tank is currently available.",false)
   end
  end,
  unseat=function(user)
   local member=royale.members[user]
   if member and member.tank then royale:release(member,"Resetting Arena round.",false,true) end
  end,
  reseat=function(user,tank)
   local member=assert(royale.members[user],"Test participant left")
   royale:seatReplacement(member,tank)
  end,
  leave=function(user)
   local member=royale.members[user]
   if member then royale:menu(member) end
  end,
 })
 local function owned(actor,tankId)
  local session=options.sessions[actor]
  local profile=session and session.appearance
  if not profile or session.configuring or profile.saving or profile.stale or profile.pending then return nil,"Motor Pool data is unavailable" end
  local runtime=options.tanks["owned:"..actor..":"..tankId]
  if runtime and runtime.occupant then return nil,"Wait until the owned tank is vacant" end
  return options.resolveOwned(profile.record,tankId)
 end
 local function stock(model,kind,rules,program,weapon)
  local assembly=Assemblies[model]
  if not assembly then return nil,"Select a supported stock tank" end
  if weapon then assembly=table.clone(assembly);assembly.Weapon=weapon end
  local vehicle=Components.resolve(assembly)
  local hardware=BusLimits.fitStock(Hardware.default(vehicle.Computer.Tier,vehicle),rules)
  local source=if kind=="Bunny" then (program or Programs[1]).source else nil
  if source then
   local program=assert(Compatibility.parse(source))
   if not Compatibility.validate(program,vehicle,hardware).ok then return nil,"Stock Bunny program is incompatible with the selected tank" end
  end
  return {model=model,assembly=Components.encodeAssembly(assembly),hardware=hardware,source=source,name=if program then program.name else model}
 end
 worlds.arenaOpponentProfile=function(actor)
  local session=options.sessions[actor]
  local profile=session and session.appearance
  if profile and not profile.stale and not profile.pending then return profile.record end
 end
 worlds.arenaHost=host
 worlds.arenaTests=Sessions.new({
  checkDeployment=Host.checkDeployment,
  validateTanks=function(world,mode,teams,participants,maxPlayers,rules)
   local vehicles={}
   for _,slot in participants do table.insert(vehicles,Components.resolve(Components.decodeAssembly(slot.tank.assembly))) end
   return Host.checkDeployment(world,mode.id,teams,vehicles,maxPlayers,rules or mode.rules)
  end,
  validateWorld=function(document) return worlds:validate(document) end,
  ownsSource=function(actor,id,identity)
   local ok,entry=pcall(worlds.store.load,worlds.store,actor,id)
   return ok and entry.document.gameplay and entry.document.gameplay.sourceIdentity==identity
  end,
  authorizeParticipant=function(actor,userId) return actor==userId and royale.members[userId]~=nil end,
  participantChoices=function(actor)
   local choices={}
   local session=options.sessions[actor]
   local profile=session and session.appearance
   if profile and not profile.stale and not profile.pending then
    for id,tank in profile.record.tanks or {} do
     table.insert(choices,{name=tank.name,kind="Player",userId=actor,tankId=id})
    end
   end
   for _,model in {"Boomer","Rattler"} do
    table.insert(choices,{name="Player / Stock "..model,kind="Player",userId=actor,tankId="stock:"..model})
    table.insert(choices,{name="Stationary / "..model,kind="Stationary",tankId="stock:"..model})
    if stock(model,"Bunny") then table.insert(choices,{name="Bunny / "..model,kind="Bunny",tankId="stock:"..model}) end
   end
   return choices
  end,
  resolveTank=function(actor,slot,_,rules,testBehavior)
   local model=type(slot.tankId)=="string" and slot.tankId:match("^stock:(%a+)$")
   local autoOnly=rules.manual==false and (testBehavior~=nil or slot.kind=="Player")
   if model=="Boomer" or model=="Rattler" then
    local tank,reason=stock(model,if testBehavior=="Bunny" or (autoOnly and not testBehavior) then "Bunny" else slot.kind,rules)
    if tank then tank.autoOnly=autoOnly end
    return tank,reason
   end
   if slot.kind~="Player" and not testBehavior then return nil,"Select a stocked test tank" end
   local resolved,reason=owned(actor,slot.tankId)
   if not resolved or resolved.programError then return nil,reason or (resolved and resolved.programError) end
   return OwnedLoadout.snapshot(resolved,rules)
  end,
  quickTank=function(actor,slot,mode,rules,runtime,format)
   local function eligible(tank)
    return tank and (not runtime.validateTank or runtime.validateTank(tank,mode,rules,slot)==true)
   end
   if slot.kind=="Player" then
    local profile=worlds.arenaOpponentProfile(actor)
    local ids={}
    for id in profile and profile.tanks or {} do table.insert(ids,id) end
    while #ids>0 do
     local config=owned(actor,table.remove(ids,math.random(#ids)))
     local tank=config and not config.programError and OwnedLoadout.snapshot(config,rules)
     if eligible(tank) then return tank end
    end
   end
   local combinations={}
   for _,model in {"Boomer","Rattler"} do
    for _,weapon in {"weapon.gatling","weapon.cannon"} do
     if slot.kind=="Bunny" or rules.manual==false then
      for _,program in (if format.maxPlayers and rules.raceEnabled then {RaceBot} else Programs) do
       table.insert(combinations,{model,weapon,program})
      end
     else
      table.insert(combinations,{model,weapon})
     end
    end
   end
   while #combinations>0 do
    local model,weapon,program=table.unpack(table.remove(combinations,math.random(#combinations)))
    local tank=stock(model,if program then "Bunny" else slot.kind,rules,program,weapon)
    if eligible(tank) then tank.autoOnly=slot.kind=="Player" and rules.manual==false;return tank end
   end
   return nil,"No compatible tank is available for this test slot"
  end,
  newId=function() return "m_"..options.http:GenerateGUID(false) end,
  createHost=function(config)
   local matchHost=host:create(config)
   if studio and config.classification=="EditorTest" then
    print("[BattleWorks Arena checkpoints] Editor test starting",config.id,config.mode.name or config.mode.id)
    matchHost.checkpointTrace=function(kind,detail,elapsed,round)
     print(string.format("[BattleWorks Arena checkpoints] %s round %d %.2fs %s %s",
      config.id,round,elapsed,kind,options.http:JSONEncode(detail)))
    end
   end
   return matchHost
  end,
  possessionHost=host,
 })
 local setup=table.clone(worlds.arenaTests.options)
 local resolve=setup.resolveTank
 setup.resolveTank=function(actor,slot,mode,rules)
  if slot.kind=="Player" and type(slot.tankId)=="string" and slot.tankId:match("^stock:") then
   return nil,"Select an owned Motor Pool tank"
  end
  local tank,reason=resolve(actor,slot,mode,rules)
  if not tank or slot.kind~="Player" then return tank,reason end
  local record=options.sessions[actor].appearance.record
  local equipment=record.tanks[slot.tankId].hardware.equipmentBySlot
  return tank,nil,equipment
 end
 local transport,coordinator
 if options.distributed then
  local ok,result=pcall(function()
   local adapter=RobloxTransport.new(game,options.players)
   return Coordinator.new({
    transport=adapter,host=host,settlement=options.settlement,job=game.JobId,reservedId=game.PrivateServerId,place=game.PlaceId,clock=os.time,
    timeout=options.admissionTimeout or 30,reconnect=options.reconnectTimeout or 60,
    player=function(id)return options.players:GetPlayerByUserId(id)end,
    register=function(match) worlds.arenaTests.matches[match.config.id]=match end,
    unregister=function(match) worlds.arenaTests.matches[match.config.id]=nil end,
   })
  end)
  if ok then coordinator=result;transport=result.transport
  else warn("BattleWorks Arena transport unavailable: "..tostring(result)) end
 end
 worlds.arenaCoordinator=coordinator
 worlds.arenaPrivate=Lobby.new({
  service=function() return worlds.arenaPublicationService() end,
  transport=transport,coordinator=coordinator,job=game.JobId,place=game.PlaceId,
  checkQueue=function(actor)
   assert(not worlds.arenaPublic or not worlds.arenaPublic:owns(actor),"Cancel public matchmaking first")
   assert(not transport or not transport:assigned(actor),"You already have an Arena match assignment")
  end,
  player=function(id)return options.players:GetPlayerByUserId(id)end,
  friend=function(actor,id)
   local player=options.players:GetPlayerByUserId(actor)
   return player and player:IsFriendsWithAsync(id)
  end,
  worlds=worlds,setup=setup,clock=os.clock,id=setup.newId,
  profileRevision=function(id)
   local session=options.sessions[id]
   local profile=session and session.appearance
   return profile and not session.configuring and not profile.saving and not profile.pending and not profile.stale and profile.record.revision
  end,
  present=function(id) return options.players:GetPlayerByUserId(id)~=nil and royale.members[id]~=nil end,
  name=function(id) local player=options.players:GetPlayerByUserId(id);return player and player.DisplayName or tostring(id) end,
  players=function(actor)
   local list={}
   for _,player in options.players:GetPlayers() do
    if player.UserId~=actor then table.insert(list,{userId=player.UserId,name=player.DisplayName or player.Name}) end
   end
   return list
  end,
  launch=function(config,runtime,lobby,keys)
   if coordinator then
    local leases={}
    for key in keys do table.insert(leases,key) end
    table.sort(leases)
    return coordinator:launch(config,leases,lobby.id)
   end
   assert(not options.distributed,"Cross-server transport is unavailable. Try again later.")
   local match=Match.new(config,runtime,host:create(config))
   if options.settlement then
    local view=match.view
    function match:view(actor)
     if self.terminal and actor and self.rewardPlan and next(self.rewardPlan.awards) then options.settlement:ensure(self) end
     return view(self,actor)
    end
    match.onRewardPlan=function(plan) options.settlement:offer(plan) end
   end
   worlds.arenaTests.matches[config.id]=match
   local ok,reason=match:start()
   if not ok then worlds.arenaTests.matches[config.id]=nil;error(reason,0) end
   return match
  end,
  forget=function(match) worlds.arenaTests.matches[match.config.id]=nil end,
 })
 if coordinator or not options.distributed then
  local queueTransport=transport
  if not queueTransport then
   local records,snapshots={},{}
   queueTransport={
    options={snapshots={
     put=function(_,key,value,ttl)
      local now=os.time()
      for id,snapshot in snapshots do if snapshot.expires<=now then snapshots[id]=nil end end
      snapshots[key]={value=Data.copy(value),expires=now+ttl}
     end,
     get=function(_,key)
      local snapshot=snapshots[key]
      if snapshot and snapshot.expires>os.time() then return Data.copy(snapshot.value) end
     end,
    }},
    read=function(_,key) return Data.copy(records[key]) end,
    change=function(_,key,_,transform)
     local result=transform(Data.copy(records[key]),os.time())
     if result then records[key]=Data.copy(result) end
     return result
    end,
    assigned=function() return nil end,
   }
  end
  worlds.arenaPublic=Public.new({
   typedQueue=true,
   transport=queueTransport,coordinator=coordinator or {},job=game.JobId,place=game.PlaceId,clock=os.time,id=setup.newId,setup=setup,
   localLaunch=if coordinator then nil else function(config,runtime)
    local members={}
    for _,slot in config.participants do
     if slot.userId then
      assert(not worlds.arenaPrivate.members[slot.userId],"A participant joined another match")
      members[slot.userId]={team=slot.team,tankId=slot.tankId}
     end
    end
    local lobby={id=config.id,host=config.hostUserId,publicMatch=true,members=members,invites={},bots={},rules=config.rules,
     mode={name=config.mode.name},format=config.format,world={name=config.world.document.name}}
    lobby.match=worlds.arenaPrivate.options.launch(config,runtime,lobby,{})
    for user in members do worlds.arenaPrivate.members[user]=lobby end
    return lobby.match
   end,
   service=function()return assert(worlds.arenaPublicationService,"Arena publication service unavailable")() end,
   name=worlds.arenaPrivate.options.name,present=worlds.arenaPrivate.options.present,
   notify=function(actor,id)
    local player=options.players:GetPlayerByUserId(actor)
    if player then player:SetAttribute("ArenaPublicOffer",id) end
   end,
   revision=worlds.arenaPrivate.options.profileRevision,
   configuring=function(actor)
    local session=options.sessions[actor]
    return session and (session.configuring or (session.appearance and session.appearance.saving))
   end,
   ownsTank=function(actor,tankId)
    local session=options.sessions[actor]
    local profile=session and session.appearance
    return profile and profile.record and profile.record.tanks[tankId]~=nil
   end,
   fillAfter=30,preMatch=true,
   bot=function(resolved,team,random)
    local rules=resolved.checked.rules
    if resolved.minPlayers and rules.raceEnabled then
     local weapon=if rules.equipment=="GatlingOnly" then "weapon.gatling" else nil
     return stock("Boomer","Bunny",rules,RaceBot,weapon)
    end
    local combinations={}
    for _,model in {"Boomer","Rattler"} do
     for _,program in Programs do table.insert(combinations,{model=model,program=program}) end
    end
    while #combinations>0 do
     local index=math.clamp(math.floor(random()*#combinations)+1,1,#combinations)
     local choice=table.remove(combinations,index)
     local tank=stock(choice.model,"Bunny",resolved.checked.rules,choice.program)
     if tank and (not resolved.runtime.validateTank or resolved.runtime.validateTank(tank,resolved.mode,resolved.checked.rules,{kind="Bunny",team=team})) then
      return tank
     end
    end
   end,
   capacity=options.queueCapacity,
   busy=function(actor)
    local test=worlds.arenaTests:matchFor(actor)
    return worlds.arenaPrivate.members[actor]~=nil or (test~=nil and not test.terminal)
   end,
   leaveSession=function(actor)
    return worlds.arenaPrivate:leaveForQueue(actor) and worlds.arenaTests:leaveForQueue(actor)
   end,
   interval=options.queuePoll or 2,heartbeat=12,presence=50,
   allocation=60,timeout=options.admissionTimeout or 30,reconnect=options.reconnectTimeout or 60,
  })
 end
 if coordinator then
  transport.options.onActive=function(record)
   if record.origin.public then worlds.arenaPublic.queue:close(record.id) end
  end
  transport.options.onClose=function(record)
   if record.origin.public then worlds.arenaPublic.queue:close(record.id) end
  end
  local function arriving(player)
   task.spawn(function()
    local ok,reason=pcall(function()
     if coordinator:arrive(player) then return end
     if coordinator.dedicated then player:Kick("This Arena server requires an active participant assignment.");return end
     local joined=player:GetJoinData()
     local hint=type(joined.TeleportData)=="table" and joined.TeleportData or {}
     local code=hint.arenaInvite
     if type(joined.LaunchData)=="string" then code=code or joined.LaunchData:match("^bw%-arena:([%w_-]+)$") end
     if code then
      local route=transport:invitation(player.UserId,code)
      if route and route.job==game.JobId then
       worlds.arenaPrivate:request(nil,player.UserId,"Join",{code=code})
       player:SetAttribute("ArenaMatchArrival",true)
      elseif route then
       worlds.arenaPrivate:request(nil,player.UserId,"Join",{code=code})
      else
       player:SetAttribute("ArenaTravelStatus","Invitation unavailable. Ask the host for a new code.")
       player:SetAttribute("ArenaMatchArrival",true)
      end
     elseif hint.arenaReturn or worlds.arenaPrivate.members[player.UserId] then
      player:SetAttribute("ArenaMatchArrival",true)
      if hint.arenaRequeue and transport:read("q:"..player.UserId) then player:SetAttribute("ArenaQueueAgain",true) end
     end
    end)
    if not ok and player.Parent==options.players then player:SetAttribute("ArenaTravelStatus",tostring(reason)) end
   end)
  end
  options.players.PlayerAdded:Connect(arriving)
  for _,player in options.players:GetPlayers() do arriving(player) end
 end
end
return Integration
