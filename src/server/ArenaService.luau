local Opponents=require(script.Parent.ArenaOpponents)
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Settings=require(Shared.WorldSettings)
local Data=require(Shared.ArenaData)
local Metadata=require(Shared.ArenaWorldMetadata)
local Rules=require(Shared.ArenaRules)
local Objectives=require(Shared.ArenaObjectives)
local Authoring=require(Shared.WorldAuthoring)
local WorldGame=require(Shared.WorldGameConfig)
local MarkerValidation=require(Shared.ArenaMarkerValidation)
local Catalog=require(script.Parent.ArenaCatalog)
local Compatibility=require(script.Parent.ArenaCompatibility)

local Specific=require(script.Parent.SpecificTankDeployment)
local Service={}
Service.__index=Service

function Service.new(options)
 return setmetatable({catalog=assert(options.catalog),registry=assert(options.registry),catalogScope=options.catalogScope,
  authorize=assert(options.authorize),loadWorld=assert(options.loadWorld),
  loadGameSource=options.loadGameSource,opponentProfile=options.opponentProfile,validateWorld=options.validateWorld,checkDeployment=options.checkDeployment,
  canCreateType=options.canCreateType,friend=options.friend,authoredRotation=options.authoredRotation~=false,authorizePrivate=options.authorizePrivate,filterText=options.filterText,clock=options.clock or os.time},Service)
end

-- A server-only factory. The caller supplies the developer permission policy
-- and an adapter to the authoritative private world store and validator.
function Service.roblox(namespace,options)
 assert(namespace=="Studio" or namespace=="Live","Invalid Arena catalog namespace")
 local dataStore=game:GetService("DataStoreService"):GetDataStore("BattleWorks"..namespace.."Arena_v1")
 local uncached=Instance.new("DataStoreGetOptions")
 uncached.UseCache=false
 local http=game:GetService("HttpService")
 local configuration=table.clone(options)
 configuration.catalogScope=namespace
 configuration.catalog=Catalog.new({
  read=function(_,key)return dataStore:GetAsync(key,uncached) end,
  update=function(_,key,transform)
   return dataStore:UpdateAsync(key,function(current)
    local nextValue=transform(current)
    assert(nextValue==nil or #http:JSONEncode(nextValue)<=3500000,"Arena catalog record exceeds the storage budget")
    return nextValue
   end)
  end,
 },function()return http:GenerateGUID(false)end)
 return Service.new(configuration)
end

-- Default policy for the initial developer-owned catalog. A later approval
-- policy can authorize a publisher for another author's private source.
function Service.developerPolicy(developers)
 local authorized=table.clone(developers)
 return function(actor,_,subject)
  return authorized[actor]==true and (not subject.source or subject.source.owner==actor)
 end
end

function Service:check(actor,action,subject)
 assert(Data.finite(actor) and actor%1==0 and actor>0,"Invalid Arena developer ID")
 assert(self.authorize(actor,action,subject)==true,"Arena developer permission required")
end

function Service:getDraft(actor,kind,id)
 self:check(actor,"readDraft",{id=id,kind=kind})
 local draft=self.catalog:getDraft(kind,id)
 if not draft then return nil end
 self:check(actor,"readDraft",draft.value)
 return draft
end

function Service:listDrafts(actor,kind)
 self:check(actor,"readDraft",{kind=kind})
 local list={}
 for _,entry in self.catalog:listDraftIdentities(kind) do
  if self.authorize(actor,"readDraft",entry)==true then
   local draft=self.catalog:getDraft(kind,entry.id)
   if draft then table.insert(list,{id=entry.id,revision=draft.revision,value=draft.value}) end
  end
 end
 return list
end

function Service:findWorldDraft(actor,owner,sourceId,identity)
 self:check(actor,"readDraft",{kind="world",source={owner=owner,id=sourceId}})
 assert(type(sourceId)=="string" and #sourceId<=64,"Invalid private world ID")
 local id=self.catalog:findWorldSource(owner,sourceId,identity)
 return id,id and self.catalog:getDraft("world",id)
end

function Service:saveModeDraft(actor,mode,expected)
 assert(type(mode)=="table","Expected a mode draft")
 self:check(actor,"editMode",{id=mode.id,kind="mode"})
 return self.catalog:saveDraft("mode",mode.id,expected,self.registry:normalize(mode))
end

function Service:saveWorldDraft(actor,id,source,metadata,expected)
 Data.keys(source,{owner=true,id=true,revision=true,identity=true})
 assert(Data.finite(source.owner) and source.owner%1==0 and source.owner>0
  and type(source.id)=="string" and #source.id<=64 and source.id:match("^[a-zA-Z][a-zA-Z0-9_-]*$")
  and Data.finite(source.revision) and source.revision%1==0 and source.revision>0,"Invalid private world reference")
 assert(Data.id(id) and (source.identity==nil or Data.id(source.identity)),"Invalid Arena world ID")
 self:check(actor,"editWorld",{id=id,source=source,kind="world"})
 local previous=self.catalog:getDraft("world",id)
 local linked=previous and previous.value.source
 assert(not linked or (linked.owner==source.owner and linked.id==source.id and linked.identity==source.identity),"Arena world ID is linked to a different private world")
 local document=self.loadWorld(source.owner,source.id,source.revision,source.identity)
 local normalized=Metadata.normalize(metadata,document)
 return self.catalog:saveDraft("world",id,expected,{id=id,source=Data.copy(source),metadata=normalized})
end

local function publicText(service,actor,value,limit)
 if not service.filterText or not value or value=="" then return value end
 local filtered=service.filterText(actor,value)
 Data.text(filtered,limit,true)
 return filtered
end

function Service:publish(actor,kind,id,draftRevision,publicationRevision)
 local draft=assert(self.catalog:getDraft(kind,id),"Arena draft not found")
 self:check(actor,if kind=="world" then "publishWorld" else "publishMode",draft.value)
 assert(draft.revision==draftRevision,"Arena draft revision conflict")
 local value,summary
 if kind=="world" then
  local source=draft.value.source
  local document,bodies=self.loadWorld(source.owner,source.id,source.revision,source.identity)
  assert(not Settings.isTrainingWorld(document.id),"Training Grounds cannot enter the Arena catalog")
  for _,marker in (document.gameplay and document.gameplay.markers) or {} do
   assert(marker.kind~="SpecificTankStart","Publish a named Game to use Specific Tank Starts in Arena")
  end
  local metadata=Metadata.normalize(draft.value.metadata,document)
  for modeId,overrides in metadata.modeRules do
   local publication=self.catalog:getVersion("mode",modeId) or self.catalog:getDraft("mode",modeId)
   local definition=assert(publication and publication.value,"Unknown world rule mode: "..modeId)
   local implementation=assert(self.registry:get(definition.implementation,definition.implementationVersion),"Rule implementation is unavailable")
   Rules.resolve(implementation.rules,definition.rules,overrides,self.registry.resolveReference,{worldPermissions=definition.worldOverrides})
  end
  for modeId,bindings in metadata.objectiveBindings or {} do
   local definition=self.catalog:getVersion("mode",modeId) or self.catalog:getDraft("mode",modeId)
   if not definition then continue end
   local boundRequirements={}
   for _,requirement in definition.value.objectiveRequirements or {} do
    if bindings[requirement.id] then table.insert(boundRequirements,requirement) end
   end
   if #boundRequirements>0 then
    local issues={}
    Objectives.validate(boundRequirements,bindings,Objectives.candidates(document,modeId),issues)
    assert(#issues==0,table.concat(issues,"; "))
   end
  end
  if source.identity then
   assert(document.gameplay and document.gameplay.sourceIdentity==source.identity,"The saved world was replaced")
   local ready=false
   for _,pointer in self.catalog:list("mode") do
    if not pointer.active then continue end
    local mode=self.catalog:getVersion("mode",pointer.id,pointer.version).value
    for _,format in Formats.ids(mode.formats) do
     if Compatibility.evaluate(self.registry,mode,id,{document=document,metadata=metadata,bodies=bodies},format).eligible then
      ready=true;break
     end
    end
    if ready then break end
   end
   assert(ready,"World needs a compatible published game mode and team format")
  end
  value={source=source,document=Data.copy(document),metadata=metadata}
  value.document.name=publicText(self,actor,document.name,120)
  metadata.description=publicText(self,actor,metadata.description,1000)
  summary={name=value.document.name,enabled=metadata.enabled,formats=metadata.formats,usages=metadata.usages,thumbnail=metadata.thumbnail}
 else
  value=self.registry:normalize(draft.value)
  assert(not value.archived,"Archived game modes cannot be published")
  local selection=value.selection
  for _,worldId in selection.worldIds or (selection.worldId and {selection.worldId}) or {} do
   assert(self.catalog:getPointer("world",worldId) or self.catalog:getDraft("world",worldId),"Unknown assigned Arena world: "..worldId)
  end
  value.name=publicText(self,actor,value.name,100)
  value.description=publicText(self,actor,value.description,1000)
  value.instructions=publicText(self,actor,value.instructions,5000)
  for _,goal in value.goals or {} do
   goal.name=publicText(self,actor,goal.name,100)
   goal.description=publicText(self,actor,goal.description,1000)
  end
  for _,objective in value.objectiveRequirements or {} do objective.name=publicText(self,actor,objective.name,100) end
  summary={name=value.name,enabled=value.enabled,formats=Formats.ids(value.formats),thumbnail=value.thumbnail}
 end
 return self.catalog:publish(kind,id,publicationRevision,draftRevision,actor,value,summary)
end

-- Produce an editable copy of explicit legacy pairings. The caller applies it
-- through the normal world/game save worker. Old drafts and versions remain
-- addressable throughout migration, including while an old match is pinned.
function Service:legacyGameMigration(actor,request)
 Data.keys(request,{worldId=true,worldRevision=true,sourceIdentity=true})
 assert(Authoring.validWorldId(request.worldId) and Data.id(request.sourceIdentity) and Data.finite(request.worldRevision)
  and request.worldRevision%1==0 and request.worldRevision>0,"Save this world before importing legacy setup.")
 local document=self.loadWorld(actor,request.worldId,request.worldRevision,request.sourceIdentity)
 assert(document.gameplay.sourceIdentity==request.sourceIdentity,"The world was replaced. Reopen it before importing.")
 local id,draft=self:findWorldDraft(actor,actor,request.worldId,request.sourceIdentity)
 if not draft then return {games={},needsReview={}} end
 local metadata=draft.value.metadata
 local result={games={},needsReview={},description=metadata.description,
  world={thumbnail=metadata.thumbnail,officialCatalog=metadata.enabled}}
 local candidates={}
 local sourceModes={}
 for _,pointer in self:listPublished("mode") do
  local published=self:getPublished("mode",pointer.id,pointer.version)
  if published and published.publisher==actor then candidates[pointer.id]=published.value end
  if published then sourceModes[pointer.id]=published.value end
 end
 for _,entry in self:listDrafts(actor,"mode") do candidates[entry.id]=entry.value;sourceModes[entry.id]=entry.value end
 for modeId,mode in sourceModes do
  local selection=mode.selection
  local linked=selection.worldId==id or table.find(selection.worldIds or {},id)~=nil
   or metadata.modeRules[modeId]~=nil or (metadata.objectiveBindings or {})[modeId]~=nil
  if not linked then
   if mode.enabled and selection.policy=="AnyCompatibleWorld" then table.insert(result.needsReview,mode.name.." · automatic legacy rotation") end
   continue
  end
  if not candidates[modeId] or mode.implementation~=WorldGame.runtime or mode.implementationVersion~=1 or mode.archived or not mode.enabled then
   table.insert(result.needsReview,mode.name.." · ownership, enabled state or implementation requires review")
   continue
  end
  local formats={}
  for _,format in mode.formats do
   if table.find(metadata.formats,Formats.id(format)) then table.insert(formats,Data.copy(format)) end
  end
  if #formats==0 then
   table.insert(result.needsReview,mode.name.." · no shared competition format")
   continue
  end
  local schema=self.registry:get(mode.implementation,mode.implementationVersion)
  local ok,rules=pcall(Rules.resolve,schema.rules,mode.rules,metadata.modeRules[modeId],self.registry.resolveReference,
   {worldPermissions=mode.worldOverrides})
  if not ok then table.insert(result.needsReview,mode.name.." · "..tostring(rules));continue end
  local definition=Data.copy(mode)
  definition.schemaVersion=nil;definition.id=nil;definition.name=nil;definition.selection=nil
  definition.worldOverrides=nil;definition.archived=nil
  definition.formats=formats;definition.rules=rules
  local game={id=modeId,name=mode.name,definition=definition,
   bindings=Data.copy((metadata.objectiveBindings or {})[modeId])}
  local prepared=WorldGame.prepare(game)
  if #prepared.objectiveRequirements~=#(mode.objectiveRequirements or {}) then
   table.insert(result.needsReview,mode.name.." · legacy compatibility requirements need a game objective or target rule")
   continue
  end
  local compatible,problem=pcall(self.registry.normalize,self.registry,prepared,true)
  if not compatible then
   table.insert(result.needsReview,mode.name.." · "..tostring(problem):gsub("^.-:%d+:%s*",""))
   continue
  end
  table.insert(result.games,game)
 end
 for modeId in metadata.modeRules do
  if not sourceModes[modeId] then table.insert(result.needsReview,modeId.." · legacy rule source is unavailable") end
 end
 for modeId in metadata.objectiveBindings or {} do
  if not sourceModes[modeId] and not metadata.modeRules[modeId] then table.insert(result.needsReview,modeId.." · legacy binding source is unavailable") end
 end
 if next(metadata.markers) or next(metadata.capabilities) then
  -- These legacy-only records can affect target/spawn selection. A migration
  -- cannot infer stable world-entity identities from the detached catalog data.
  table.insert(result.needsReview,"Legacy catalog markers or capabilities require manual review.")
  table.clear(result.games)
 end
 table.sort(result.games,function(a,b) return a.id<b.id end)
 table.sort(result.needsReview)
 return result
end

local builtinTypes={
 Race={id="Race",name="Race",approved=true},
 IndividualBattle={id="IndividualBattle",name="Individual Battle",approved=true},
 TeamBattle={id="TeamBattle",name="Team Battle",approved=true},
}

function Service:gameTypes()
 local entries=self.catalog:gameTypes()
 for id,entry in builtinTypes do entries[id]=Data.copy(entry) end
 return entries
end

function Service:gameType(actor,entry)
 if not entry then return false end
 if entry.approved or actor==entry.creator then return true end
 if not actor then return false end
 if self.authorize(actor,"admin",{}) then return true end
 if not self.friend then return false end
 local ok,friend=pcall(self.friend,actor,entry.creator)
 return ok and friend==true
end

function Service:manageGameTypes(actor,verb,request)
 local admin=self.authorize(actor,"admin",{})==true
 assert(admin or (self.canCreateType and self.canCreateType(actor)),"World creator permission required")
 if verb=="Create" then
  Data.keys(request,{name=true,description=true,defaults=true})
  Data.text(request.name,64,true)
  Data.text(request.description or "",400,false)
  local name=publicText(self,actor,request.name:match("^%s*(.-)%s*$"),64)
  Data.text(name,64,true)
  local description=publicText(self,actor,request.description or "",400)
  assert(request.defaults==nil or type(request.defaults)=="table","Expected default rules")
  local schema=self.registry:get(WorldGame.runtime,1)
  local defaults=WorldGame.typeDefaults(request.defaults,schema.rules,true)
  local entry={id="t_"..self.catalog.newVersion(),name=name,description=description,
   creator=actor,approved=admin,defaults=defaults}
  assert(Data.id(entry.id),"Invalid generated game type ID")
  self.catalog:updateGameTypes(function(entries)
   for _,directory in {entries,builtinTypes} do
    for _,other in directory do assert(other.name:lower()~=name:lower(),"A game type with that name already exists") end
   end
   assert(not entries[entry.id],"Game type ID already exists")
   entries[entry.id]=entry
  end)
  return {gameType=entry}
 elseif verb=="Approve" then
  assert(admin,"Arena developer permission required")
  Data.keys(request,{id=true})
  self.catalog:updateGameTypes(function(entries)
   assert(entries[request.id],"Game type is unavailable").approved=true
  end)
 elseif verb=="Reclassify" then
  assert(admin,"Arena developer permission required")
  Data.keys(request,{id=true,revision=true,gameTypeId=true})
  local pointer=assert(self.catalog:getPointer("game",request.id),"Published game is unavailable")
  assert(pointer.active and pointer.revision==request.revision,"Refresh the published game before reclassifying")
  local entries=self:gameTypes()
  local source=entries[pointer.summary.gameTypeId]
  local destination=entries[request.gameTypeId]
  assert(source and not source.approved and destination and destination.approved,"Choose a pending game and an approved type")
  local snapshot=assert(self:getPublished("game",pointer.id,pointer.version),"Published revision is unavailable")
  snapshot.value.gameTypeId=destination.id
  pointer.summary.originalGameTypeId=source.id
  pointer.summary.gameTypeId=destination.id
  self.catalog:publish("game",pointer.id,pointer.revision,snapshot.draftRevision,actor,snapshot.value,pointer.summary)
 elseif verb~="List" then
  error("Unknown game type action")
 end
 local types={}
 for _,entry in self:gameTypes() do
  if entry.approved or entry.creator==actor or admin then table.insert(types,entry) end
 end
 table.sort(types,function(a,b)return a.name:lower()<b.name:lower() end)
 local proposals={}
 if admin and request.review==true then
  local entries=self:gameTypes()
  for _,pointer in self:listPublished("game") do
   local info=entries[pointer.summary.gameTypeId]
   if pointer.active and info and not info.approved then
    table.insert(proposals,{id=pointer.id,revision=pointer.revision,name=pointer.summary.name,
     worldName=pointer.summary.worldName,gameTypeId=info.id})
   end
  end
 end
 return {gameTypes=types,administrator=admin,proposals=proposals}
end

function Service:gamePublication(actor,request,publish)
 Data.keys(request,{worldId=true,worldRevision=true,gameRevision=true,gameId=true,publicationRevision=true})
 assert(Authoring.validWorldId(request.worldId) and Data.id(request.gameId),"Select a saved game")
 for _,revision in {request.worldRevision or 0,request.gameRevision or 0} do
  assert(Data.finite(revision) and revision%1==0 and revision>0,"Save Global and the game before publishing")
 end
 if publish then
  local expected=request.publicationRevision
  assert(Data.finite(expected) and expected%1==0 and expected>=0,"Refresh the publication before publishing")
 end
 local source={owner=actor,id=request.worldId,revision=request.worldRevision,gameRevision=request.gameRevision,gameId=request.gameId}
 local official=self.authorize(actor,"publishGame",{source=source})==true
 assert(official or (self.canCreateType and self.canCreateType(actor)),"World creator permission required")
 assert(not Settings.isTrainingWorld(source.id),"Training Grounds cannot enter the Arena catalog")
 local envelope,identity=self.loadGameSource(actor,source.id,source.revision,source.gameRevision)
 source.identity=identity
 local id=self.catalog:gameIdentity(actor,identity,request.gameId,false)
 if not publish then return id and self.catalog:getPointer("game",id) end
 local policy=Data.copy(envelope.defaults and envelope.defaults.world) or {}
 assert(policy.officialCatalog~=false,"Enable official catalog publication in Global World Settings.")
 local document,draft=Authoring.playable(envelope,request.gameId,function(world) return world end)
 assert(draft,"Game configuration unavailable")
 local specs
 document,specs=self.validateWorld(document)
 local mode=self.registry:normalize(WorldGame.prepare(draft),true)
 local implementation=self.registry:get(mode.implementation,mode.implementationVersion)
 local formats=Formats.ids(mode.formats)
 local metadata=Metadata.normalize({schemaVersion=1,enabled=true,usages={"Arena"},formats=formats,
  capabilities={},markers={},modeRules={},objectiveBindings={[mode.id]=draft.bindings or {}}},document)
 local bodies=specs and MarkerValidation.collisionBoxes(document,specs)
 local world={document=document,metadata=metadata,bodies=bodies}
 local authoredStarts=Specific.compile(document,mode.id,Specific.geometry(bodies))
 local shapes={}
 for _,format in mode.formats do table.insert(shapes,(Formats.resolve(format,implementation))) end
 local autonomous=Opponents.compile(draft.autonomous,if draft.autonomous and self.opponentProfile then self.opponentProfile(actor) else nil,
  mode,self.registry:runtime(mode.implementation,mode.implementationVersion),shapes)
 if autonomous and autonomous.enabled and autonomous.fill then
  assert(#authoredStarts==0,"Remove Specific Tank Starts or disable autonomous seat filling for this game.")
 end
 local restrictions={}
 for _,formatId in formats do
  local result=Compatibility.evaluate(self.registry,mode,document.id,world,formatId,{authored=true})
  assert(result.eligible and result.playable,Formats.label(formatId)..": "..table.concat(result.issues,"; "))
  local shape=Formats.find(mode,formatId,implementation)
  if #authoredStarts>0 then
   local seats={}
   for _,start in authoredStarts do if start.affiliation=="Player" then table.insert(seats,{userId=#seats+1,team=start.team}) end end
   local slots=Specific.slots(authoredStarts,seats,shape.teams,result.rules)
   local counts={}
   for _,slot in slots do
    local team=slot.team or false
    counts[team]=(counts[team] or 0)+1
    local runtime=self.registry:runtime(mode.implementation,mode.implementationVersion)
    if runtime and runtime.validateTank then
     local ok,issue=runtime.validateTank(slot.tank,mode,result.rules,slot)
     assert(ok,slot.id..": "..(issue or "Tank is incompatible"))
    end
   end
   if shape.maxPlayers then assert(#slots<=shape.maxPlayers,"Specific Tank Starts exceed individual capacity") end
   for team,count in shape.teams do assert((counts[team] or 0)<=count,"Specific Tank Starts exceed capacity for "..team) end
  end
  if self.checkDeployment then
   local ok,problem=self.checkDeployment(world,mode.id,shape.teams,Opponents.vehicles(autonomous),shape.maxPlayers,result.rules)
   assert(ok,problem)
  end
  restrictions[formatId]={equipment=result.rules.equipment,weapons=result.rules.weapons,weaponDamage=result.rules.weaponDamage}
 end
 document.name=publicText(self,actor,document.name,120)
 mode.name=publicText(self,actor,mode.name,100)
 mode.description=publicText(self,actor,mode.description,1000)
 mode.instructions=publicText(self,actor,mode.instructions,5000)
 for _,goal in mode.goals or {} do
  goal.name=publicText(self,actor,goal.name,100)
  goal.description=publicText(self,actor,goal.description,1000)
 end
 for _,requirement in mode.objectiveRequirements or {} do requirement.name=publicText(self,actor,requirement.name,100) end
 local teamNames=Data.copy(draft.teamNames)
 for team,name in teamNames or {} do teamNames[team]=publicText(self,actor,name,40) end
 local category=publicText(self,actor,draft.category,64)
 local gameTypeId=draft.gameTypeId
 assert(official or gameTypeId,"Only an Arena administrator can publish an official game")
 if gameTypeId then
  local prior=id and self.catalog:getPointer("game",id)
  if prior and prior.summary.originalGameTypeId==gameTypeId then gameTypeId=prior.summary.gameTypeId end
  local entry=assert(self:gameTypes()[gameTypeId],"Game type is unavailable")
  assert(entry.approved or entry.creator==actor,"Only its creator can publish a game with this pending type")
  assert(official or (entry.creator==actor and not entry.approved),"Only an Arena administrator can publish an official game")
 end
 id=id or self.catalog:gameIdentity(actor,identity,request.gameId,true)
 return self.catalog:publish("game",id,request.publicationRevision,source.gameRevision,actor,
  {source=source,mode=mode,document=document,metadata=metadata,category=category,gameTypeId=gameTypeId,teamNames=teamNames,worldPolicy=policy,autonomous=autonomous},
  {name=mode.name,worldName=document.name,category=category,gameTypeId=gameTypeId,originalGameTypeId=if gameTypeId~=draft.gameTypeId then draft.gameTypeId else nil,formats=formats,thumbnail=mode.thumbnail or policy.thumbnail,
   restrictions=restrictions,specificTankStarts=#authoredStarts>0,privateCompetition=policy.privateCompetition,worldRevision=source.revision,gameRevision=source.gameRevision})
end

function Service:setActive(actor,kind,id,expected,active)
 local snapshot=assert(self.catalog:getVersion(kind,id),"Arena publication not found")
 self:check(actor,if kind=="world" then "publishWorld" else "publishMode",snapshot.value)
 return self.catalog:setActive(kind,id,expected,active)
end

function Service:listPublished(kind)
 return self.catalog:list(kind)
end

function Service:getPublished(kind,id,version)
 return self.catalog:getVersion(kind,id,version)
end

function Service:describeImplementations()
 return self.registry:describe()
end

-- Supports drafts for the authoring UI. Public rotation uses published versions only.
function Service:evaluate(mode,worldId,world,format,options)
 local normalized={document=world.document,metadata=Metadata.normalize(world.metadata,world.document),bodies=world.bodies}
 return Compatibility.evaluate(self.registry,self.registry:normalize(mode,options and options.authored),worldId,normalized,format,options)
end

local function userId(value)
 return Data.finite(value) and value%1==0 and value>0
end

function Service:checkPrivate(actor,action,subject)
 assert(userId(actor) and self.authorizePrivate and self.authorizePrivate(actor,action,subject)==true,
  "Private Arena match authorization required")
end

-- The future match service supplies a trusted lobby grant and expiry. This
-- method validates the host's own world, prepares an immutable world, and
-- returns an opaque match reference without touching official rotation.
function Service:preparePrivateWorld(actor,request)
 Data.keys(request,{matchId=true,participants=true,expiresAt=true,worldId=true,worldRevision=true,
  metadata=true,worldIdentity=true,modeId=true,modeVersion=true,format=true,rules=true})
 assert(Data.id(request.matchId) and Data.id(request.modeId),"Invalid private match identity")
 assert(type(request.modeVersion)=="string","Private match needs a pinned game mode version")
 self:checkPrivate(actor,"prepare",request)
 assert(Data.finite(request.expiresAt) and request.expiresAt>self.clock(),"Invalid private match expiry")
 assert(type(request.worldId)=="string" and #request.worldId<=64 and request.worldId:match("^[a-zA-Z][a-zA-Z0-9_-]*$"),
  "Invalid private world ID")
 assert(Data.finite(request.worldRevision) and request.worldRevision%1==0 and request.worldRevision>0,"Invalid private world revision")
 Data.array(request.participants,1024)
 local permitted={[tostring(actor)]=true}
 for _,participant in request.participants do
  assert(userId(participant),"Invalid private match participant ID")
  permitted[tostring(participant)]=true
 end
 local pointer=self.catalog:getPointer("mode",request.modeId)
 assert(pointer and pointer.active and pointer.version==request.modeVersion,"Private match needs an available published game mode")
 local mode=assert(self.catalog:getVersion("mode",request.modeId,request.modeVersion),"Unknown game mode version")
 assert(request.worldIdentity==nil or Data.id(request.worldIdentity),"Invalid private match world identity")
 local document,bodies=self.loadWorld(actor,request.worldId,request.worldRevision,request.worldIdentity)
 local identity=document.gameplay and document.gameplay.sourceIdentity
 assert(not identity or identity==request.worldIdentity,"Private match must pin the saved world identity")

 local metadata=Metadata.normalize(request.metadata,document)
 local evaluation=Compatibility.evaluate(self.registry,mode.value,request.worldId,{document=document,metadata=metadata,bodies=bodies},request.format,
  {private=true,privateRules=request.rules})
 if not evaluation.eligible then
  return nil,evaluation
 end
 local snapshot=self.catalog:savePrivateWorld(request.matchId,{
  document=document,metadata=metadata,mode={id=mode.id,version=mode.version},format=request.format,
  rules=evaluation.rules,objectives=evaluation.objectives,permitted=permitted,expiresAt=request.expiresAt,
 })
 return {kind="private",matchId=request.matchId,version=snapshot.version}
end

-- Match hosts may use this common envelope regardless of world provenance.
-- Private guests can resolve only an unexpired, admitted snapshot.
function Service:resolveWorld(actor,reference)
 if reference.kind=="published" then
  assert(type(reference.version)=="string","Match world version must be pinned")
  local snapshot=self.catalog:getVersion("world",reference.id,reference.version)
  if not snapshot then return nil end
  return {reference=Data.copy(reference),document=snapshot.value.document,metadata=snapshot.value.metadata}
 end
 assert(reference.kind=="private" and Data.id(reference.matchId) and type(reference.version)=="string","Unknown match world reference")
 self:checkPrivate(actor,"read",reference)
 local snapshot=self.catalog:getPrivateWorld(reference.matchId,reference.version)
 if not snapshot or snapshot.value.expiresAt<=self.clock() or not snapshot.value.permitted[tostring(actor)] then return nil end
 local value=snapshot.value
 return {reference=Data.copy(reference),document=value.document,metadata=value.metadata,
  mode=value.mode,format=value.format,rules=value.rules,objectives=value.objectives,competitive=false,rewardsEligible=false}
end

function Service:rotation(formatId)
 local worlds,modes={},{}
 for _,entry in self.catalog:list("world") do
  if entry.active and entry.summary.enabled and table.find(entry.summary.formats,formatId) then
   table.insert(worlds,self.catalog:getVersion("world",entry.id,entry.version))
  end
 end
 for _,entry in self.catalog:list("mode") do
  if not entry.active or not entry.summary.enabled or not table.find(entry.summary.formats,formatId) then continue end
  local mode=self.catalog:getVersion("mode",entry.id,entry.version)
  local implementation=self.registry:get(mode.value.implementation,mode.value.implementationVersion)
  if not implementation or not self.registry:runtime(mode.value.implementation,mode.value.implementationVersion) then continue end
  local compatible={}
  for _,world in worlds do
   local validation=Compatibility.evaluate(self.registry,mode.value,world.id,world.value,formatId)
   if validation.eligible then table.insert(compatible,{id=world.id,version=world.version,rules=validation.rules}) end
  end
  if #compatible>0 then table.insert(modes,{id=mode.id,version=mode.version,worlds=compatible,automaticWorld=if #compatible==1 then compatible[1] else nil,requiredWorld=mode.value.selection.policy=="RequiredWorld"}) end
 end
 return modes
end

return Service
