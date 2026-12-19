-- Owns persistence and launch orchestration, never gameplay simulation.
local Adapter=require(script.Parent.PlayerWorldDocument)
local Store=require(script.Parent.PlayerWorldStore)
local AuthoringStore=require(script.Parent.WorldAuthoringStore)
local Authoring=require(game.ReplicatedStorage.Shared.WorldAuthoring)
local GameConfig=require(game.ReplicatedStorage.Shared.WorldGameConfig)
local Definitions=require(script.Parent.ArenaDefinitions)
local Catalog=require(script.Parent.ArenaCatalog)
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local State=require(game.ReplicatedStorage.Shared.WorldEditorState)
local Settings=require(game.ReplicatedStorage.Shared.WorldSettings)
local Service={};Service.__index=Service
function Service.new(options)
 local self=setmetatable(options,Service)
 self.store=options.store or Store.new(options.dataStore,options.studio,function(v) return options.http:JSONEncode(v) end)
 self.requests={};self.pending={};self.ready={}
 return self
end
function Service:authoringStore()
 if self.authoring then return self.authoring end
 local function load(owner,id) return self.store:load(owner,id) end
 local function validate(document) return self:validate(document) end
 if self.store.temporary then
  self.authoring=AuthoringStore.new(Catalog.memory(),load,validate,function(value) return self.http:JSONEncode(value) end)
 else
  self.authoring=AuthoringStore.roblox(if self.studio then "Studio" else "Live",load,validate)
 end
 return self.authoring
end

-- Keep missing gameplay bindings in the draft. Validate geometry with dangling
-- physical references removed only from the temporary validation copy.
local function sandboxGeometry(resolved,issues)
 local objects={}
 for _,object in resolved.objects do objects[object.id]=object end
 local absentObjectives={}
 for _,issue in issues do
  if issue.code=="MissingAttachmentParent" then objects[issue.subject].attachment=nil
  elseif issue.code=="MissingDestructionTarget" then
   local linked=objects[issue.subject].durability.linked
   local at=table.find(linked,issue.target)
   if at then table.remove(linked,at) end
  elseif issue.code=="MissingObjectiveAsset" then absentObjectives[issue.subject]=true end
 end
 local objectives=resolved.gameplay.objectives or {}
 for index=#objectives,1,-1 do
  if absentObjectives[objectives[index].id] then table.remove(objectives,index) end
 end
 return resolved
end

function Service:validateGames(document)
 local envelope=Authoring.load(document)
 local schema=Definitions.worldAuthoring()
 if envelope.defaults and envelope.defaults.rules then
  GameConfig.validateValues({id="defaults",name="Global",definition={rules=envelope.defaults.rules}},schema)
 end
 for _,game in envelope.games do
  GameConfig.validateValues(game,schema)
  local resolved,_,issues=Authoring.resolve({authoringVersion=1,global=envelope.global,games={game}},game.id)
  self:validate(sandboxGeometry(resolved,issues))
 end
 return envelope
end

function Service:playableWorld(owner,entry,request)
 if not request or request.gameId==nil then return self:validate(entry.document) end
 local sidecar=self:authoringStore():load(owner,entry.document.id)
 assert(sidecar.revision>0 and sidecar.revision==request.gameRevision
  and sidecar.document.global.gameplay.sourceIdentity==entry.document.gameplay.sourceIdentity,
  "Game configuration changed. Reopen it before launching the sandbox.")
 sidecar.document.global=entry.document
 local resolved,_,issues=Authoring.resolve(sidecar.document,request.gameId)
 local document,specs,settings=self:validate(sandboxGeometry(resolved,issues))
 settings.sandboxGameId=request.gameId
 return document,specs,settings
end

function Service:editingEntry(owner,id)
 local entry=self.store:load(owner,id)
 local document=self:validate(Data.copy(entry.document))
 local ok,sidecar=pcall(function() return self:authoringStore():load(owner,id) end)
 if not ok then return {document=document,revision=entry.revision,authoringUnavailable=true} end
 if sidecar.revision>0 and sidecar.document.global.gameplay.sourceIdentity==document.gameplay.sourceIdentity then
  sidecar.document.global=document
  return {document=document,revision=entry.revision,authoring=sidecar}
 end
 return {document=document,revision=entry.revision}
end

function Service:register(player)
 if self.studio or not self.reserved then return end
 local ok,join=pcall(function() return player:GetJoinData() end)
 local data=ok and join and join.TeleportData
 if join and join.SourcePlaceId==self.placeId and type(data)=="table" and data.battleWorksWorld==true and data.owner==player.UserId
  and type(data.id)=="string" and type(data.revision)=="number" then
  self.pending[player.UserId]=data
 end
end
function Service:canEnter(player)
 if self.testHost then return self.testReady==true end
 return not self.reserved or self.ready[player.UserId]==true
end
function Service:entryMessage()
 if self.testHost then return "The test host must load a world using World Editor → My Worlds → Save & Play first. Then everyone can use Play BattleWorks." end
 return "Your saved world is not ready. Return to World Editor and try Play again."
end
function Service:validate(document)
 assert(type(document)=="table" and #self.http:JSONEncode(document)<=260000,"World exceeds 260 KB")
 return Adapter.validate(document,self.items,self.assets,self.assetCatalog)
end
-- Server-only adapter for Arena publication. The Arena service authorizes the
-- publisher before asking for this explicitly pinned private draft revision.
function Service:privateCompetitionAllowed(owner,entry)
 if Settings.isTrainingWorld(entry.document.id) then return false end
 local identity=entry.document.gameplay and entry.document.gameplay.sourceIdentity
 if not identity then return true end
 local sidecar=self:authoringStore():load(owner,entry.document.id)
 local settings=sidecar and sidecar.document.global.gameplay.sourceIdentity==identity and sidecar.document.defaults
 return not settings or not settings.world or settings.world.privateCompetition~=false
end

function Service:loadArenaGameSource(owner,id,worldRevision,gameRevision)
 local entry=self.store:load(owner,id)
 local sidecar=self:authoringStore():load(owner,id)
 local identity=entry.document.gameplay and entry.document.gameplay.sourceIdentity
 assert(identity and sidecar and entry.revision==worldRevision and sidecar.revision==gameRevision and gameRevision>0
  and sidecar.document.global.gameplay.sourceIdentity==identity,
  "Saved Global or game revision changed. Reopen the world before publishing.")
 sidecar.document.global=entry.document
 return sidecar.document,identity
end

function Service:loadArenaSource(owner,id,revision,identity)
 local entry=self.store:load(owner,id)
 assert(entry.revision==revision,"Private world revision changed. Refresh the Arena draft.")
 assert(not identity or (entry.document.gameplay and entry.document.gameplay.sourceIdentity==identity),"The saved world was replaced")
 local shared=game.ReplicatedStorage.Shared
 local document,specs=self:validate(require(shared.ArenaData).copy(entry.document))
 return document,require(shared.ArenaMarkerValidation).collisionBoxes(document,specs)
end
function Service:deleteWorld(owner,payload,preview)
 assert(self.authorizeDeletion and self.authorizeDeletion(owner),"Arena administrator permission required")
 assert(type(payload)=="table" and Authoring.validWorldId(payload.id),"Select a saved world")
 local id=payload.id
 assert(not Settings.isSystemWorld(id) and not (self.activePlayground and self.activePlayground.id==id),
  "System worlds cannot be deleted")
 local store=self:authoringStore()
 local intent,receipt=store:deletion(owner,id)
 if not preview and not intent and receipt and receipt.id==id and receipt.sourceIdentity==payload.sourceIdentity
  and receipt.worldRevision==payload.revision and receipt.gameRevision==payload.gameRevision and payload.confirmed==true then
  return {deleted=true}
 end
 local existing
 if intent then
  for _,entry in self.store:list(owner) do
   if entry.id==id then existing=self.store:load(owner,id);break end
  end
 else
  existing=self.store:load(owner,id)
 end
 local sidecar=store:list(owner)[id]
 local identity=if existing then existing.document.gameplay.sourceIdentity else intent.sourceIdentity
 local worldRevision=if existing then existing.revision else intent.worldRevision
 local gameRevision=sidecar and sidecar.revision or 0
 if sidecar then
  assert(sidecar.document.global.gameplay.sourceIdentity==identity,"The world was replaced. Reopen it before deleting.")
 end
 if preview then
  return {id=id,name=if existing then existing.document.name else intent.name,
   sourceIdentity=identity,revision=worldRevision,gameRevision=gameRevision,
   games=if sidecar then #sidecar.document.games else 0}
 end
 assert(payload.confirmed==true and payload.revision==worldRevision and payload.gameRevision==gameRevision
  and payload.sourceIdentity==identity,"The world changed. Review deletion again.")
 intent=store:beginDeletion(owner,id,identity,worldRevision,gameRevision,if existing then existing.document.name else intent.name)
 self.retireWorldPublications(owner,id,identity)
 if existing then self.store:delete(owner,id,worldRevision) end
 store:finishDeletion(owner,id,intent)
 if self.sourceIdentities then self.sourceIdentities[tostring(owner)..":"..id]=nil end
 return {deleted=true}
end

function Service:request(player,action,payload)
 local owner=player.UserId
 local allowed={List=true,Load=true,LoadEditing=true,Save=true,SaveAuthoring=true,Delete=true,DeletePreview=true,Playground=true,PlaygroundEnter=true,Play=true,SandboxPlay=true,Bootstrap=true}
 if type(action)~="string" or not allowed[action] then return {ok=false,message="Unknown world action"} end
 local state=self.requests[owner] or {last={}};self.requests[owner]=state
 if state.busy or os.clock()-(state.last[action] or -math.huge)<(if action=="Save" or action=="SaveAuthoring" then 0 else .8) then return {ok=false,message="Please wait a moment and try again."} end
 state.busy=true;state.last[action]=os.clock()
 local writeAttempted=false
 local ok,result=pcall(function()
  assert(self.isPresent(player),"Player left the experience")
  assert(not self.testHost or owner==self.testHost or action=="Bootstrap","Only the Team Test host can access saved worlds in this session. Wait for the host to load the world, then choose Play BattleWorks.")
  if action=="List" then
   local worlds=self.store:list(owner)
   if self.authorizeDeletion and self.authorizeDeletion(owner) then
    local ok,intents=pcall(function()return self:authoringStore():pendingDeletions(owner)end)
    if ok then
     local listed={}
     for _,entry in worlds do
      listed[entry.id]=true
      if intents[entry.id] then entry.deletePending=true end
     end
     for id,intent in intents do
      if not listed[id] then table.insert(worlds,{id=id,name=intent.name,revision=intent.worldRevision,deletePending=true}) end
     end
    end
   end
   return {worlds=worlds,editingAuthoring=true,trainingGrounds=self.playground==true
    and self.authorizeDeletion~=nil and self.authorizeDeletion(owner)}
  end
  if action=="LoadEditing" then return self:editingEntry(owner,payload) end
  if action=="Playground" then
   assert(self.playground,"Playground editing is unavailable in this mode")
   local training=type(payload)=="table" and payload.training==true
   if training then assert(self.authorizeDeletion and self.authorizeDeletion(owner),"Arena administrator permission required") end
   local launch=self.activePlayground
   local preferred=if not training and launch and launch.owner==owner then launch.id else "playground"
   local entries=self.store:list(owner)
   for _,entry in entries do
    if entry.id==preferred then
     if type(payload)=="table" and payload.authoring==true then
      local result=self:editingEntry(owner,entry.id)
      result.trainingDraft=training
      return result
     end
     local saved=self.store:load(owner,entry.id)
     return {document=self:validate(saved.document),revision=saved.revision}
    end
   end
   return {document=self:validate(require(game.ReplicatedStorage.Shared.PlaygroundWorld).new()),revision=0,trainingDraft=training}
  end
  if action=="Load" then
   local entry=self.store:load(owner,payload)
   local document=self:validate(entry.document)
   return {document=document,revision=entry.revision}
  end
  if action=="Save" then
   assert(type(payload)=="table","Missing world")
   local id=type(payload.document)=="table" and payload.document.id
   if id then
    local checked,intent=pcall(function()return self:authoringStore():deletion(owner,id)end)
    assert(not checked or not intent,"World deletion is pending")
   end
   local document=self:validate(payload.document)
   for _,object in document.objects do assert(not object.tint,"Asset color overrides belong in a game configuration") end
   document.gameplay.sourceIdentity=nil
   local old
   writeAttempted=true
   if payload.revision and payload.revision>0 then old=self.store:load(owner,document.id)
   elseif payload.requestId then
    local ok,entry=pcall(self.store.load,self.store,owner,document.id)
    if ok then old=entry end
   end
   if old then
    document.gameplay.sourceIdentity=old.document.gameplay.sourceIdentity
    if payload.requestId and old.revision==payload.revision+1 and State.equal(document,old.document) then
     if self.sourceIdentities then self.sourceIdentities[tostring(owner)..":"..document.id]=nil end
     return old
    end
    assert(old.revision==payload.revision,"World changed elsewhere. Save As keeps your draft as a separate world.")
   end
   if self.http.GenerateGUID and not document.gameplay.sourceIdentity then
    self.sourceIdentities=self.sourceIdentities or {}
    local key=tostring(owner)..":"..document.id
    document.gameplay.sourceIdentity=self.sourceIdentities[key] or "w_"..self.http:GenerateGUID(false)
    self.sourceIdentities[key]=document.gameplay.sourceIdentity
   end
   local result=self.store:save(owner,document,payload.revision)
   if self.sourceIdentities then self.sourceIdentities[tostring(owner)..":"..document.id]=nil end
   local active=self.activePlayground
   if active and active.owner==owner and active.id==document.id and active.revision~=result.revision then self.activePlayground=nil end
   return result
  end
  if action=="SaveAuthoring" then
   assert(type(payload)=="table" and type(payload.document)=="table","Missing game configurations")
   writeAttempted=true
   local source=self.store:load(owner,payload.id)
   assert(source.revision==payload.worldRevision,"World changed elsewhere. Reopen it before saving game configurations.")
   local store=self:authoringStore()
   local existing=store:load(owner,payload.id)
   local document=Data.copy(payload.document)
   document.global=self:validate(Data.copy(source.document))
   writeAttempted=false
   document=self:validateGames(document)
   writeAttempted=true
   local oldIdentity=existing.document.global.gameplay.sourceIdentity
   if existing.revision>0 and oldIdentity~=document.global.gameplay.sourceIdentity then
    assert(payload.revision==0,"Saved world was replaced")
    store:discard(owner,payload.id,existing.revision,oldIdentity)
    existing={revision=0,legacyRevision=source.revision}
   end
   return store:save(owner,document,payload.revision,payload.requestId,existing.legacyRevision)
  end
  if action=="Delete" or action=="DeletePreview" then
   return self:deleteWorld(owner,payload,action=="DeletePreview")
  end
  if action=="Bootstrap" then
   local launch=self.pending[owner]
   if not launch then return {launch=false} end
   local entry=self.store:load(owner,launch.id)
   assert(entry.revision==launch.revision,"Saved world changed before launch. Open it and play again.")
   local document,specs,settings=self:playableWorld(owner,entry,if launch.sandbox==true then launch else nil)
   if launch.sandbox~=true then require(game.ReplicatedStorage.Shared.WorldSettings).ready(settings) end
   assert(self.isPresent(player),"Player left the experience")
   local training=launch.sandbox==true and launch.trainingPreview==true
   if training then
    assert(self.playground and launch.id=="playground" and self.authorizeDeletion and self.authorizeDeletion(owner),
     "Authorized Training Grounds draft required")
   end
   self.install(player,document,specs,settings,if training then "TrainingGroundsTest" elseif launch.sandbox==true then "SandboxPlay" else nil)
   self.pending[owner]=nil;self.ready[owner]=true
   return {launch=true,document=if launch.gameId then entry.document else document,revision=entry.revision,sandbox=launch.sandbox==true}
  end
  assert(not self.inBattle(player),"Return to the menu before playing a saved world")
  local entry
  if action=="PlaygroundEnter" then
   assert(self.playground,"Saved Playground is unavailable in this mode")
   local active=self.activePlayground
   if active and active.owner==owner and active.id=="playground" then return {launch=true} end
   for _,saved in self.store:list(owner) do
    if saved.id=="playground" then entry=self.store:load(owner,saved.id);break end
   end
   assert(entry,"No saved Playground yet. Open Playground in World Editor and save it first.")
  else
   assert(type(payload)=="table","Missing saved world")
   entry=self.store:load(owner,payload.id)
   assert(entry.revision==payload.revision,"Open the latest saved revision before playing")
  end
  local sandbox=action=="SandboxPlay"
  local training=sandbox and payload.trainingPreview==true
  if training then
   assert(self.playground and entry.document.id=="playground" and payload.gameId==nil and self.authorizeDeletion
    and self.authorizeDeletion(owner),"Authorized Training Grounds draft required")
  end
  local document,specs,settings=self:playableWorld(owner,entry,if sandbox then payload else nil)
  if not sandbox then require(game.ReplicatedStorage.Shared.WorldSettings).ready(settings) end
  assert(self.isPresent(player),"Player left the experience")
  if self.studio then
   self.install(player,document,specs,settings,if training then "TrainingGroundsTest" else action)
   if self.testHost then self.testReady=true end
   if self.playground then
    self.activePlayground=if action=="PlaygroundEnter" then {owner=owner,id=document.id,revision=entry.revision} else nil
   end
   return {launch=true}
  end
  self.teleport(player,{battleWorksWorld=true,owner=owner,id=document.id,revision=entry.revision,playground=self.playground==true,sandbox=sandbox,trainingPreview=training,
   gameId=if sandbox then payload.gameId else nil,gameRevision=if sandbox then payload.gameRevision else nil})
  return {teleporting=true}
 end)
 state.busy=false
 if not ok then
  local message=tostring(result)
  if not message:match("^%[[a-z_]+%]") then message=message:gsub("^.-:%d+:%s*","") end
  return {ok=false,message=message,writeAttempted=writeAttempted}
 end
 local response=table.clone(result);response.ok=true;response.temporary=self.store.temporary;response.storage=self.store.kind;response.teamTest=self.testHost~=nil
 return response
end
function Service:remove(player)
 local owner=player.UserId
 if self.sourceIdentities then
  local prefix=tostring(owner)..":"
  for id in self.sourceIdentities do if id:sub(1,#prefix)==prefix then self.sourceIdentities[id]=nil end end
 end
 self.requests[owner]=nil;self.pending[owner]=nil;self.ready[owner]=nil;self.store:forget(owner)
end
return Service
