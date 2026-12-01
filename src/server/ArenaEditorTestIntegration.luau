local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Components=require(Shared.VehicleComponents)
local Hardware=require(Shared.BWChassis)
local Assemblies=require(Shared.VehicleAssemblies)
local Programs=require(script.Parent.PlaygroundPrograms)
local Compatibility=require(script.Parent.BWProgramCompatibility)
local BW=require(script.Parent.BWController)
local Host=require(script.Parent.ArenaEditorHost)
local Sessions=require(script.Parent.ArenaTestSessions)
local Integration={}

function Integration.install(options)
 local worlds,royale=options.worlds,options.royale
 local host=Host.new({
  clock=os.clock,
  checkAvailable=function()
   assert(options.battlefieldAvailable(),"Return everybody to the menu before starting an Arena test")
  end,
  load=function(actor,document,reset)
   local player=assert(options.players:GetPlayerByUserId(actor),"Test host left")
   local canonical,specs,settings=worlds:validate(document)
   options.installWorld(player,canonical,specs,settings,if reset then "ArenaTestReset" else "ArenaTest")
  end,
  restore=function() assert(options.restoreWorld()) end,
  spawnClear=options.spawnClear,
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
  if not profile or profile.saving or profile.stale or profile.pending then return nil,"Motor Pool data is unavailable" end
  return options.resolveOwned(profile.record,tankId)
 end
 local function stock(model,kind)
  local assembly=Assemblies[model]
  if not assembly then return nil,"Select a supported stock tank" end
  local vehicle=Components.resolve(assembly)
  local hardware=Hardware.default(vehicle.Computer.Tier,vehicle)
  local source=if kind=="Bunny" then Programs[1].source else nil
  if source then
   local program=assert(Compatibility.parse(source))
   if not Compatibility.validate(program,vehicle,hardware).ok then return nil,"Stock Bunny program is incompatible with the selected tank" end
  end
  return {model=model,assembly=Components.encodeAssembly(assembly),hardware=hardware,source=source,name=model}
 end
 worlds.arenaHost=host
 worlds.arenaTests=Sessions.new({
  checkDeployment=Host.checkDeployment,
  validateTanks=function(world,mode,teams,participants)
   local vehicles={}
   for _,slot in participants do table.insert(vehicles,Components.resolve(Components.decodeAssembly(slot.tank.assembly))) end
   return Host.checkDeployment(world,mode.id,teams,vehicles)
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
  resolveTank=function(actor,slot,_,rules)
   local model=type(slot.tankId)=="string" and slot.tankId:match("^stock:(%a+)$")
   local autoOnly=slot.kind=="Player" and rules.manual==false
   if model=="Boomer" or model=="Rattler" then
    local tank,reason=stock(model,if autoOnly then "Bunny" else slot.kind)
    if tank then tank.autoOnly=autoOnly end
    return tank,reason
   end
   if slot.kind~="Player" then return nil,"Select a stocked test tank" end
   local resolved,reason=owned(actor,slot.tankId)
   if not resolved or resolved.programError then return nil,reason or resolved.programError end
   return {model=resolved.saved.model,autoOnly=autoOnly,assembly=Components.encodeAssembly(resolved.assembly),hardware=resolved.hardware,
    source=resolved.program and resolved.program.source,paint=resolved.saved.appearance and resolved.saved.appearance.colorOverrides,name=resolved.saved.name}
  end,
  newId=function() return "m_"..options.http:GenerateGUID(false) end,
  createHost=function(config) return host:create(config) end,
 })
end
return Integration
