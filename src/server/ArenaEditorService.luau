local Opponents=require(script.Parent.ArenaOpponents)
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Data=require(Shared.ArenaData)
local Metadata=require(Shared.ArenaWorldMetadata)
local Objectives=require(Shared.ArenaObjectives)
local Rules=require(Shared.ArenaRules)
local Editor={}
Editor.__index=Editor

local admin={ArenaGames=true,ArenaSaveMode=true,ArenaValidateMode=true,ArenaPublishMode=true,ArenaDisableMode=true,ArenaArchiveMode=true,ArenaPublishWorld=true,ArenaWithdrawWorld=true}

local tests={ArenaTestOptions=true,ArenaTestPossess=true,ArenaTestStart=true,ArenaTestState=true,ArenaTestDiagnostics=true,ArenaTestRestart=true,ArenaTestReturn=true}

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

function Editor:modes(service,actor,developer)
 local modes,official,editing={},{},{}
 for _,pointer in service:listPublished("mode") do
  local version=assert(service:getPublished("mode",pointer.id,pointer.version))
  if not pointer.active then version.value.enabled=false end
  table.insert(modes,version.value)
  if pointer.active then official[version.value.id]=version.value end
 end
 if developer then
  local indices={}
  for index,mode in modes do indices[mode.id]=index end
  for _,draft in service:listDrafts(actor,"mode") do
   if draft.value.archived then continue end
   local published=official[draft.id]
   local pointer=published and service.catalog:getPointer("mode",draft.id)
   if pointer and pointer.draftRevision==draft.revision then continue end
   if indices[draft.id] then modes[indices[draft.id]]=draft.value else table.insert(modes,draft.value) end
   editing[draft.id]=true
  end
 end
 return modes,official,editing
end

function Editor:inspect(service,actor,source,modes,official,editing,includeTargets)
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
 for _,mode in modes do
  for _,format in Formats.ids(mode.formats) do formatSet[format]=true end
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
  local entry={id=mode.id,name=mode.name,policy=mode.selection.policy,formats={},rules={},defaults=mode.rules,objectives=mode.objectiveRequirements,draft=editing and editing[mode.id]}
  if includeTargets and entry.objectives and #entry.objectives>0 then
   entry.targets=Objectives.candidates(document,mode.id)
   for _,requirement in entry.objectives do
    if requirement.capability=="Destructible" then
     entry.unavailableTargets={}
     for _,object in document.objects do
      local issue=Objectives.destructibleIssue(object)
      if issue then table.insert(entry.unavailableTargets,{id=object.id,name=object.name or object.asset or object.type,issue=issue}) end
     end
     break
    end
   end
  end
  entry.assigned=mode.selection.worldId==id or (mode.selection.worldIds and table.find(mode.selection.worldIds,id)~=nil) or false
  for ruleId,rule in (implementation and implementation.rules or {}) do
   if mode.enabled and rule.worldOverride and (not mode.worldOverrides or table.find(mode.worldOverrides,ruleId)) then entry.rules[ruleId]=rule end
  end
  for _,format in Formats.ids(mode.formats) do
   local world={document=document,metadata=metadata,bodies=bodies}
   local evaluation=service:evaluate(mode,id,world,format,{authoring=true})
   local published=if not official then mode else official[mode.id]
   local private=metadata.enabled and published~=nil and service:evaluate(published,id,world,format,{private=true}).eligible
   entry.formats[format]={status=evaluation.status,issues=evaluation.issues,compatible=evaluation.eligible or evaluation.status=="compatible",private=private,playable=evaluation.playable}
   result.privateReady=result.privateReady or private
   result.publicReady=result.publicReady or (metadata.enabled and published==mode and evaluation.eligible)
  end
  local published=official and official[mode.id]
  if metadata.enabled and published and published~=mode then
   local world={document=document,metadata=metadata,bodies=bodies}
   for _,format in Formats.ids(published.formats) do
    result.publicReady=result.publicReady or service:evaluate(published,id,world,format).eligible
    result.privateReady=result.privateReady or service:evaluate(published,id,world,format,{private=true}).eligible
   end
  end
  table.insert(result.modes,entry)
 end
 return result
end

function Editor:request(player,action,payload)
 local actor=player.UserId
 local ok,result=pcall(function()
  assert(type(action)=="string","Unknown Arena action")
  assert(Data.finite(actor) and actor%1==0 and actor>0 and self.isPresent(player),"Player session is unavailable")
  local developer=self.authorize(actor,"admin",{})
  if action=="ArenaPermissions" then return {developer=developer} end
  if action:sub(1,11)=="ArenaPublic" then
   local matchmaking=self.publicQueue and self.publicQueue()
   local verb=action:sub(12)
   if verb=="State" and not matchmaking then return {available=false} end
   assert(matchmaking,"Public matchmaking is unavailable in this session")
   return matchmaking:request(actor,verb,payload or {},developer)
  end
  if action:sub(1,12)=="ArenaPrivate" then
   local lobby=assert(self.privateLobby and self.privateLobby(),"Private Arena is unavailable")
   local verb=action:sub(13)
   if verb=="Catalog" and self.enableReviewRace then
    if payload and payload.reviewRace==true then
     assert(not next(lobby.members),"Close private test lobbies before loading the review track.")
     self.enableReviewRace()
    end
    local available,result=pcall(function() return lobby:catalog(self.service(),actor,developer) end)
    if not available then warn("[BattleWorks Arena] Studio catalog:",result) end
    if not available then return {games={},developer=developer,studioReview=true,unavailable=true} end
    result.studioReview=true
    return result
   end
   return lobby:request(if verb=="State" or verb=="Join" or verb=="Leave" or verb=="Resume" or verb=="Return" then nil else self.service(),actor,verb,payload or {},developer)
  end
  if action=="ArenaAutonomousLibrary" then
   local opponentProfile=self.service().opponentProfile
   local profile=assert(opponentProfile and opponentProfile(actor),"Open Motor Pool to load your account library.")
   if payload and payload.program then
    assert(Data.reference(payload.program),"Choose a saved BW program.")
    local program=assert(profile.programLibrary and profile.programLibrary[payload.program],"This BW program is unavailable.")
    return {program={name=program.name,source=program.source}}
   end
   local packageIds=payload and payload.packages
   if packageIds then
    Data.array(packageIds,64)
    for _,id in packageIds do assert(Data.reference(id),"Choose saved tank packages.") end
   end
   local stockRules=payload and payload.stockRules
   if stockRules or (packageIds and #packageIds==0) then
    stockRules=Rules.resolve(self.service().registry:get("team_deathmatch",1).rules,stockRules or {})
   end
   local classes=payload and payload.classes
   if classes then Data.ids(classes,5) end
   return Opponents.library(profile,packageIds,stockRules,classes)
  end
  if action:sub(1,13)=="ArenaGameType" then
   local result=self.service():manageGameTypes(actor,action:sub(14),payload or {})
   if action=="ArenaGameTypeApprove" or action=="ArenaGameTypeReclassify" then
    local matchmaking=self.publicQueue and self.publicQueue()
    if matchmaking then matchmaking.cache={} end
   end
   return result
  end
  if action=="ArenaOpenWorldGames" then
   local service=self.service()
   local types=service:gameTypes()
   local published=pointers(service,"game")
   local result={}
   local authoring=if self.listAuthoring then self.listAuthoring(actor) else {}
   for _,world in self.listWorlds(actor) do
    local entry=authoring[world.id]
    if not entry then continue end
    local envelope=entry.document
    local identity=envelope.global.gameplay and envelope.global.gameplay.sourceIdentity
    local games={}
    for _,draft in envelope.games do
     local publicationId=identity and service.catalog:gameIdentity(actor,identity,draft.id,false)
     local pointer=published[publicationId]
     local definition=draft.definition or {}
     local formats=pointer and pointer.active and pointer.summary.formats or Formats.ids(definition.formats or {"one_vs_one"})
     local race=(definition.rules or {}).raceEnabled
     if race==nil then race=envelope.defaults and envelope.defaults.rules and envelope.defaults.rules.raceEnabled end
     local classification=types[(pointer and pointer.active and pointer.summary.gameTypeId) or draft.gameTypeId]
     local individual=false
     for _,format in formats do if Formats.isIndividual(format) then individual=true;break end end
     local category=if classification then classification.name..(if classification.approved then "" else " (Pending Approval)")
      elseif race then "Race" elseif individual then "Individual Battle" else "Team Battle"
     table.insert(games,{name=draft.name,gameType=category,formats=formats,
      publication=if pointer then (if pointer.active then "Published" else "Withdrawn") else "Draft"})
    end
    table.sort(games,function(a,b)return a.name:lower()<b.name:lower() end)
    result[world.id]=games
   end
   return {games=result,owner=player.DisplayName or player.Name,trainingGrounds=developer and self.trainingGrounds==true}
  end
  if action=="ArenaGameAuthoringSchema" then
   return {schema=require(script.Parent.ArenaDefinitions).worldAuthoring()}
  end
  if action=="ArenaLegacyGameMigration" then
   assert(developer,"Arena developer permission required")
   return {migration=self.service():legacyGameMigration(actor,payload)}
  end
  if action=="ArenaGamePublication" or action=="ArenaPublishGame" then
   local service=self.service()
   local publication=service:gamePublication(actor,payload,action=="ArenaPublishGame")
   if action=="ArenaPublishGame" then
    local matchmaking=self.publicQueue and self.publicQueue()
    if matchmaking then matchmaking.cache={} end
   end
   return {publication=publication,catalogScope=service.catalogScope}
  end
  if tests[action] then
   local sessions=self.testSessions and self.testSessions(action,payload)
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
   return {templates=Data.copy(service.registry.editorExamples or {}),drafts=service:listDrafts(actor,"mode"),worlds=worlds,publications=pointers(service,"mode"),implementations=service:describeImplementations()}
  end
  if action=="ArenaValidateMode" or action=="ArenaSaveMode" then
   local candidate=input.mode
   if self.allocateModeIds and action=="ArenaSaveMode" and input.revision==0 then
    assert(type(candidate)=="table" and (candidate.id==nil or candidate.id==""),"New modes receive an identity when saved")
   end
   if type(candidate)=="table" and (candidate.id==nil or candidate.id=="") then
    assert(input.revision==0 or action=="ArenaValidateMode","An existing draft requires its original identity")
    candidate=table.clone(candidate)
    candidate.id=if action=="ArenaValidateMode" then "unsaved_mode" else assert(self.newModeId,"Game mode identity allocation unavailable")()
   end
   local mode=service.registry:normalize(candidate)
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
     for _,format in Formats.ids(mode.formats) do formats[format]=service:evaluate(mode,pointer.id,snapshot.value,format,{authoring=true}) end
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
  local modes,official,editing=self:modes(service,actor,developer)
  if action=="ArenaListWorlds" then
   local results={}
   for _,world in self:worlds(actor,service) do
    if world.arenaConfigured then
     local checked,details=pcall(self.inspect,self,service,actor,world,modes,official,editing)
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
   local info=self:inspect(service,actor,source,modes,official,editing,true)
   if action=="ArenaSaveWorld" or action=="ArenaPublishWorld" then
    assert(not self.requireIdentity or input.sourceIdentity==info.source.identity,"The world was replaced. Reopen the world.")
   end
   if action=="ArenaSaveWorld" then
    Data.keys(input.metadata,{enabled=true,formats=true,description=true,thumbnail=true,modeRules=true,objectiveBindings=true})
    assert(info.revision==input.revision and input.sourceRevision==source.revision,"Legacy Arena draft changed. Refresh the legacy world record.")
    local pending=input.metadata
    local metadata=info.metadata
    Data.ids(pending.formats,64)
    for _,format in pending.formats do assert(table.find(info.formats,format),"Unsupported world format: "..format) end
    metadata.enabled,metadata.formats=pending.enabled,pending.formats
    local usage=table.find(metadata.usages,"Arena")
    if pending.enabled and not usage then table.insert(metadata.usages,"Arena") end
    metadata.description,metadata.thumbnail=pending.description,pending.thumbnail
    metadata.modeRules=pending.modeRules
    if pending.objectiveBindings~=nil then
     Objectives.bindings(pending.objectiveBindings)
     metadata.objectiveBindings=pending.objectiveBindings
    end
    local available={}
    for _,mode in modes do available[mode.id]=mode end
    for id,overrides in metadata.modeRules do
     local mode=assert(available[id],"Unknown game mode: "..id)
     local implementation=service.registry:get(mode.implementation,mode.implementationVersion)
     Rules.resolve(implementation.rules,mode.rules,overrides,service.registry.resolveReference,{worldPermissions=mode.worldOverrides})
    end
    service:saveWorldDraft(actor,info.id,{owner=actor,id=source.id,revision=source.revision,identity=info.source.identity},metadata,input.revision)
    info=self:inspect(service,actor,source,modes,official,editing,true)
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
 local lastCreators,creatorPolicy
 local function creator(actor)
  local setting=configuration and configuration:FindFirstChild("ArenaCreatorUserIds")
  local value=if setting and setting:IsA("StringValue") then setting.Value else nil
  if not creatorPolicy or value~=lastCreators then
   creatorPolicy=Authorization.new(value)
   lastCreators=value
  end
  return creatorPolicy(actor,"creator",{})
 end
 local service
 local useReviewRace=false
 local function loadWorld(owner,id,revision,identity) return worlds:loadArenaSource(owner,id,revision,identity) end
 local editor=Editor.new({
  authorize=authorize,requireIdentity=true,allocateModeIds=true,trainingGrounds=worlds.playground,
  enableReviewRace=if studio then function()
   if useReviewRace or (service and service.catalogScope=="Studio review") then return end
   if service then
    local ok,games=pcall(service.listPublished,service,"game")
    assert(not ok or #games==0,"This Studio catalog already has published games.")
   end
   useReviewRace=true
   service=nil
  end else nil,
  testSessions=function(action,input)
   return if studio or (action=="ArenaTestOptions" and type(input)=="table" and input.readiness==true and input.authoring) then worlds.arenaTests else nil
  end,
  privateLobby=function() return worlds.arenaPrivate end,
  publicQueue=function() return worlds.arenaPublic end,
  isPresent=function(player) return worlds.isPresent(player) and (not worlds.testHost or worlds.testHost==player.UserId) end,
  loadWorld=loadWorld,
  listWorlds=function(actor) return worlds.store:list(actor) end,
  listAuthoring=function(actor) return worlds:authoringStore():list(actor) end,
  newModeId=function() return "m_"..game:GetService("HttpService"):GenerateGUID(false) end,
  newWorldId=function() return "w_"..game:GetService("HttpService"):GenerateGUID(false) end,
  service=function()
   if service then return service end
   local options={
    authorize=authorize,canCreateType=creator,loadWorld=loadWorld,registry=Definitions.new(),
    loadGameSource=function(...) return worlds:loadArenaGameSource(...) end,
    opponentProfile=worlds.arenaOpponentProfile,
    friend=function(actor,creator)
     local player=game:GetService("Players"):GetPlayerByUserId(actor)
     return player and player:IsFriendsWithAsync(creator)
    end,
    validateWorld=function(document) return worlds:validate(document) end,
    checkDeployment=require(script.Parent.ArenaEditorHost).checkDeployment,
    authoredRotation=not (configuration and configuration:GetAttribute("DisableWorldGameRotation")==true),
    authorizePrivate=function(actor,action,reference)
     local lobby=worlds.arenaPrivate
     return lobby and lobby:authorizeSnapshot(actor,action,reference)==true
    end,
    filterText=function(actor,value)
     return game:GetService("TextService"):FilterStringAsync(value,actor,Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
    end,
   }
   local review=studio and configuration and configuration:FindFirstChild("ArenaReviewRace")
   if useReviewRace or (review and review:IsA("BoolValue") and review.Value) then
    service=require(script.Parent.ArenaStudioRace).newService(options,function()
     return game:GetService("HttpService"):GenerateGUID(false)
    end)
   else service=Service.roblox(if studio then "Studio" else "Live",options) end
   return service
  end,
 })
 worlds.arenaPublicationService=editor.service
 worlds.authorizeDeletion=function(actor) return authorize(actor,"admin",{}) end
 worlds.retireWorldPublications=function(actor,id,identity)
  local current=editor.service()
  local catalogs={current.catalog}
  if current.catalogScope=="Studio review" and not worlds.store.temporary then
   table.insert(catalogs,Service.roblox("Studio",current).catalog)
  end
  for _,catalog in catalogs do
   catalog:retireSource("game",actor,id,identity)
   catalog:retireSource("world",actor,id,identity)
  end
  if worlds.arenaPublic then worlds.arenaPublic.cache={} end
 end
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
