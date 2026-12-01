local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Metadata=require(Shared.ArenaWorldMetadata)
local Rules=require(Shared.ArenaRules)
local Editor={}
Editor.__index=Editor

local admin={ArenaGames=true,ArenaSaveMode=true,ArenaValidateMode=true,ArenaPublishMode=true,ArenaDisableMode=true,ArenaArchiveMode=true,ArenaPublishWorld=true,ArenaWithdrawWorld=true}

local tests={ArenaTestOptions=true,ArenaTestStart=true,ArenaTestState=true,ArenaTestDiagnostics=true,ArenaTestRestart=true,ArenaTestReturn=true}

function Editor.new(options)
 return setmetatable(options,Editor)
end

local function pointers(service,kind)
 local result={}
 for _,pointer in service:listPublished(kind) do result[pointer.id]=pointer end
 return result
end

function Editor:worlds(actor,service)
 local links={}
 for _,entry in service.catalog:listDraftIdentities("world") do
  if entry.source and entry.source.owner==actor then links[entry.source.id]=entry.id end
 end
 local published=pointers(service,"world")
 local worlds=table.clone(self.listWorlds(actor))
 for index,entry in worlds do
  local world=table.clone(entry)
  worlds[index]=world
  world.arenaConfigured=links[world.id]~=nil
  if world.arenaConfigured and self.requireIdentity then
   local ok,document=pcall(self.loadWorld,actor,world.id,world.revision)
   if ok then
    local identity=document.gameplay and document.gameplay.sourceIdentity
    if identity then world.arenaId=service.catalog:findWorldSource(actor,world.id,identity) end
   end
  else world.arenaId=links[world.id] end
  world.publication=published[world.arenaId]
 end
 return worlds
end

function Editor:modes(service)
 local modes={}
 for _,pointer in service:listPublished("mode") do
  local version=assert(service:getPublished("mode",pointer.id,pointer.version))
  if not pointer.active then version.value.enabled=false end
  table.insert(modes,version.value)
 end
 return modes
end

function Editor:inspect(service,actor,source,modes)
 local document,bodies=self.loadWorld(actor,source.id,source.revision)
 local identity=document.gameplay and document.gameplay.sourceIdentity
 assert(not self.requireIdentity or identity,"Save a new revision of this legacy world before configuring Arena")
 source={id=source.id,revision=source.revision,identity=identity}
 local id,draft=service:findWorldDraft(actor,actor,source.id,identity)
 id=id or self.newWorldId(actor,source.id)
 local metadata=Metadata.normalize(draft and draft.value.metadata,document)
 local pointer=service.catalog:getPointer("world",id)
 local result={id=id,metadata=metadata,revision=draft and draft.revision or 0,publication=pointer,modes={},source=source}
 local formatSet={}
 for _,implementation in service:describeImplementations() do
  for format in implementation.formats do formatSet[format]=true end
 end
 for _,format in metadata.formats do formatSet[format]=true end
 result.formats={}
 for format in formatSet do table.insert(result.formats,format) end
 table.sort(result.formats)
 local linkedRevision=draft and draft.value.source.revision
 result.needsSourceSave=linkedRevision~=nil and linkedRevision~=source.revision
 result.changed=pointer~=nil and ((pointer.draftRevision or service:getPublished("world",id,pointer.version).draftRevision)~=result.revision or linkedRevision~=source.revision)
 for _,mode in modes do
  local implementation=service.registry:get(mode.implementation,mode.implementationVersion)
  local entry={id=mode.id,name=mode.name,policy=mode.selection.policy,formats={},rules={},defaults=mode.rules}
  entry.assigned=mode.selection.worldId==id or (mode.selection.worldIds and table.find(mode.selection.worldIds,id)~=nil) or false
  for ruleId,rule in (implementation and implementation.rules or {}) do
   if mode.enabled and rule.worldOverride and (not mode.worldOverrides or table.find(mode.worldOverrides,ruleId)) then entry.rules[ruleId]=rule end
  end
  for _,format in mode.formats do
   local world={document=document,metadata=metadata,bodies=bodies}
   local evaluation=service:evaluate(mode,id,world,format,{authoring=true})
   local private=metadata.enabled and service:evaluate(mode,id,world,format,{private=true}).eligible
   entry.formats[format]={status=evaluation.status,issues=evaluation.issues,compatible=evaluation.eligible or evaluation.status=="compatible",private=private}
   result.privateReady=result.privateReady or private
   result.publicReady=result.publicReady or (metadata.enabled and evaluation.eligible)
  end
  table.insert(result.modes,entry)
 end
 return result
end

function Editor:request(player,action,payload)
 local actor=player.UserId
 local ok,result=pcall(function()
  assert(Data.finite(actor) and actor%1==0 and actor>0 and self.isPresent(player),"Player session is unavailable")
  local developer=self.authorize(actor,"admin",{})
  if action=="ArenaPermissions" then return {developer=developer} end
  if tests[action] then
   local sessions=self.testSessions and self.testSessions()
   if action=="ArenaTestOptions" and not sessions then return {modes={},participants={},developer=developer} end
   assert(sessions,"Arena test execution is unavailable in this server")
   if action=="ArenaTestDiagnostics" then assert(developer,"Arena developer permission required") end
   local result=sessions:request(if action=="ArenaTestOptions" or action=="ArenaTestStart" then self.service() else nil,
    actor,developer,action,payload or {})
   result.developer=developer
   return result
  end
  assert(not admin[action] or developer,"Arena developer permission required")
  assert(admin[action] or action=="ArenaWorld" or action=="ArenaSaveWorld" or action=="ArenaListWorlds","Unknown Arena action")
  local service=self.service()
  local input=payload or {}
  if action=="ArenaGames" then
   local worlds=self:worlds(actor,service)
   local known={}
   for _,world in worlds do if world.arenaId then known[world.arenaId]=true end end
   for _,entry in service:listPublished("world") do
    if not known[entry.id] then table.insert(worlds,{arenaId=entry.id,name=entry.summary.name,publication=entry}) end
   end
   return {drafts=service:listDrafts(actor,"mode"),worlds=worlds,publications=pointers(service,"mode"),implementations=service:describeImplementations()}
  end
  if action=="ArenaValidateMode" or action=="ArenaSaveMode" then
   local mode=service.registry:normalize(input.mode)
   for _,id in mode.selection.worldIds or (mode.selection.worldId and {mode.selection.worldId}) or {} do
    assert(service.catalog:getDraft("world",id) or service.catalog:getPointer("world",id),"Unknown assigned Arena world: "..id)
   end
   local worlds={}
   if action=="ArenaSaveMode" then return {draft=service:saveModeDraft(actor,mode,input.revision)} end
   for _,world in self:worlds(actor,service) do
    if world.arenaId then
     local checked,info=pcall(self.inspect,self,service,actor,world,{mode})
     table.insert(worlds,{id=world.arenaId,name=world.name,status=if checked then info.modes[1] else nil,error=if not checked then tostring(info) else nil})
    end
   end
   local seen={}
   for _,world in worlds do seen[world.id]=true end
   for _,pointer in service:listPublished("world") do
    if not seen[pointer.id] then
     local snapshot=service:getPublished("world",pointer.id,pointer.version)
     local formats={}
     for _,format in mode.formats do formats[format]=service:evaluate(mode,pointer.id,snapshot.value,format,{authoring=true}) end
     table.insert(worlds,{id=pointer.id,name=pointer.summary.name,status={formats=formats}})
    end
   end
   return {mode=mode,worlds=worlds}
  end
  if action=="ArenaPublishMode" then
   return {publication=service:publish(actor,"mode",input.id,input.revision,input.publicationRevision)}
  end
  if action=="ArenaDisableMode" or action=="ArenaArchiveMode" then
   local draft=assert(service:getDraft(actor,"mode",input.id),"Arena game mode draft not found")
   assert(draft.revision==input.revision,"Arena draft revision conflict")
   local pointer=service.catalog:getPointer("mode",input.id)
   assert((pointer and pointer.revision or 0)==input.publicationRevision,"Arena publication revision conflict")
   if pointer and pointer.active then service:setActive(actor,"mode",input.id,input.publicationRevision,false) end
   draft.value.enabled=false
   draft.value.archived=draft.value.archived or action=="ArenaArchiveMode"
   return {draft=service:saveModeDraft(actor,draft.value,input.revision)}
  end
  local modes=self:modes(service)
  if action=="ArenaListWorlds" then
   local results={}
   for _,world in self:worlds(actor,service) do
    if world.arenaConfigured then
     local checked,details=pcall(self.inspect,self,service,actor,world,modes)
     if checked then
      results[world.id]={revision=details.revision,sourceIdentity=details.source.identity,publication=details.publication,changed=details.changed,privateReady=details.privateReady,
       publicReady=details.publicReady,needsSourceSave=details.needsSourceSave,metadata={enabled=details.metadata.enabled,formats=details.metadata.formats},modes=details.modes}
      for _,mode in details.modes do mode.rules=nil;mode.defaults=nil end
     else results[world.id]={error=tostring(details),metadata={formats={}}} end
    end
   end
   return {worlds=results,developer=developer}
  end
  if action=="ArenaWorld" or action=="ArenaSaveWorld" or action=="ArenaPublishWorld" or action=="ArenaWithdrawWorld" then
   assert(type(input.id)=="string","Select a saved world first")
   local source
   for _,world in self.listWorlds(actor) do if world.id==input.id then source={id=world.id,revision=world.revision};break end end
   assert(source,"Saved world not found")
   if action=="ArenaWithdrawWorld" then
    local current=self.loadWorld(actor,source.id,source.revision)
    local identity=current.gameplay and current.gameplay.sourceIdentity
    assert(not self.requireIdentity or (identity and input.sourceIdentity==identity),"The world was replaced. Reopen Open World.")
    local id=assert(service:findWorldDraft(actor,actor,source.id,identity),"No Arena publication for this world")
    return {publication=service:setActive(actor,"world",id,input.publicationRevision,false)}
   end
   local info=self:inspect(service,actor,source,modes)
   if action=="ArenaSaveWorld" or action=="ArenaPublishWorld" then
    assert(not self.requireIdentity or input.sourceIdentity==info.source.identity,"The world was replaced. Reopen the world.")
   end
   if action=="ArenaSaveWorld" then
    Data.keys(input.metadata,{enabled=true,formats=true,description=true,thumbnail=true,modeRules=true})
    assert(info.revision==input.revision and input.sourceRevision==source.revision,"World draft changed. Reopen Arena Configuration.")
    local pending=input.metadata
    local metadata=info.metadata
    Data.ids(pending.formats,64)
    for _,format in pending.formats do assert(table.find(info.formats,format),"Unsupported world format: "..format) end
    metadata.enabled,metadata.formats=pending.enabled,pending.formats
    local usage=table.find(metadata.usages,"Arena")
    if pending.enabled and not usage then table.insert(metadata.usages,"Arena") end
    metadata.description,metadata.thumbnail=pending.description,pending.thumbnail
    metadata.modeRules=pending.modeRules
    local available={}
    for _,mode in modes do available[mode.id]=mode end
    for id,overrides in metadata.modeRules do
     local mode=assert(available[id],"Unknown game mode: "..id)
     local implementation=service.registry:get(mode.implementation,mode.implementationVersion)
     Rules.resolve(implementation.rules,mode.rules,overrides,service.registry.resolveReference,{worldPermissions=mode.worldOverrides})
    end
    service:saveWorldDraft(actor,info.id,{owner=actor,id=source.id,revision=source.revision,identity=info.source.identity},metadata,input.revision)
    info=self:inspect(service,actor,source,modes)
   elseif action=="ArenaPublishWorld" then
    assert(info.publicReady,"World needs a compatible published game mode and team format")
    local draft=assert(service:getDraft(actor,"world",info.id),"Save Arena configuration first")
    assert(draft.value.source.revision==source.revision,"Save Arena configuration for the latest world revision first")
    return {publication=service:publish(actor,"world",info.id,input.revision,input.publicationRevision)}
   end
   return {world=info,developer=developer}
  end
  error("Unknown Arena action",0)
 end)
 if not ok then return {ok=false,message=tostring(result):gsub("^.-:%d+:%s*","")} end
 result.ok=true
 return result
end

function Editor.connect(worlds,configuration,studio)
 local Authorization=require(script.Parent.ArenaAuthorization)
 local Definitions=require(script.Parent.ArenaDefinitions)
 local Service=require(script.Parent.ArenaService)
 local lastValue,policy
 local function authorize(actor,action,subject)
  local setting=configuration and configuration:FindFirstChild("ArenaDeveloperUserIds")
  local value=if setting and setting:IsA("StringValue") then setting.Value else nil
  if not policy or value~=lastValue then
   local count
   policy,count=Authorization.new(value)
   lastValue=value
   if studio then
    print("[BattleWorks Arena/server] allowlist parsed",if value then "StringValue" elseif setting then "wrong type" else "missing", "IDs",count)
   end
  end
  return policy(actor,action,subject)
 end
 local service
 local function loadWorld(owner,id,revision,identity) return worlds:loadArenaSource(owner,id,revision,identity) end
 local editor=Editor.new({
  authorize=authorize,requireIdentity=true,
  testSessions=function() return worlds.arenaTests end,
  isPresent=function(player) return worlds.isPresent(player) and (not worlds.testHost or worlds.testHost==player.UserId) end,
  loadWorld=loadWorld,
  listWorlds=function(actor) return worlds.store:list(actor) end,
  newWorldId=function() return "w_"..game:GetService("HttpService"):GenerateGUID(false) end,
  service=function()
   service=service or Service.roblox(if studio then "Studio" else "Live",{
    authorize=authorize,loadWorld=loadWorld,registry=Definitions.new(),
    filterText=function(actor,value)
     return game:GetService("TextService"):FilterStringAsync(value,actor,Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
    end,
   })
   return service
  end,
 })
 local busy=setmetatable({},{__mode="k"})
 local lastList=setmetatable({},{__mode="k"})
 return function(player,action,payload)
  if action=="ArenaPermissions" then
   local response=editor:request(player,action,payload)
   if studio then
    print("[BattleWorks Arena/server] permissions response",player.UserId,"ok",response.ok,"developer",response.developer,
     "team test host",worlds.testHost,"detail",response.message)
   end
   return response
  end
  if busy[player] or (action=="ArenaListWorlds" and os.clock()-(lastList[player] or -math.huge)<1) then
   return {ok=false,message="Please wait a moment and try again."}
  end
  busy[player]=true
  if action=="ArenaListWorlds" then lastList[player]=os.clock() end
  local result=editor:request(player,action,payload)
  busy[player]=nil
  return result
 end
end

return Editor
