-- Authoritative test preparation. UI selections identify records; the
-- server resolves the actual world, mode, rules and vehicle configurations.
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Data=require(Shared.ArenaData)
local Metadata=require(Shared.ArenaWorldMetadata)
local MarkerValidation=require(Shared.ArenaMarkerValidation)
local Match=require(script.Parent.ArenaMatch)
local Setup={}

function Setup.modes(service,actor,developer)
 local modes=service.registry:editorModes()
 if not service.registry:hasRuntime() then return modes end
 local read,published=pcall(service.listPublished,service,"mode")
 if not read and #modes==0 then error(published,0) end
 for _,entry in (if read then published else {}) do
  if entry.active then
   local snapshot=service:getPublished("mode",entry.id,entry.version)
   local mode=snapshot and snapshot.value
   if mode and mode.enabled and service.registry:runtime(mode.implementation,mode.implementationVersion) then
    table.insert(modes,{mode=mode,version=entry.version})
   end
  end
 end
 if developer then
  local loaded,drafts=pcall(service.listDrafts,service,actor,"mode")
  if not loaded and #modes==0 then error(drafts,0) end
  for _,draft in (if loaded then drafts else {}) do
   local mode=draft.value
   if not mode.archived and service.registry:runtime(mode.implementation,mode.implementationVersion) then
    mode.enabled=true
    table.insert(modes,{mode=mode,draftRevision=draft.revision})
   end
  end
 end
 return modes
end

local function resolveMode(modes,choice)
 for _,entry in modes do
  if entry.mode.id==choice.id and entry.version==choice.version and entry.draftRevision==choice.draftRevision then return entry end
 end
 error("Selected playable game mode is unavailable",0)
end

function Setup.world(service,options,actor,input)
 local document,specs=options.validateWorld(Data.copy(input.document))
 local metadata
 local identity=document.gameplay and document.gameplay.sourceIdentity
 -- A draft can use settings from its verified saved source. Client-provided
 -- mode override tables never replace the server-owned Arena sidecar.
 if identity and options.ownsSource(actor,document.id,identity) then
  local _,draft=service:findWorldDraft(actor,actor,document.id,identity)
  metadata=draft and draft.value.metadata
 end
 return {document=document,metadata=Metadata.normalize(metadata,document),bodies=specs and MarkerValidation.collisionBoxes(document,specs)}
end

local function verifyDeployment(options,world,mode,format,check)
 if not check.eligible or not options.checkDeployment then return end
 local eligible,reason=options.checkDeployment(world,mode.id,format.teams,nil,format.maxPlayers)
 if not eligible then
  check.eligible=false
  table.insert(check.issues,reason)
 end
end

function Setup.options(service,options,actor,developer,input)
 local modes=Setup.modes(service,actor,developer)
 if #modes==0 then return {} end
 local world=Setup.world(service,options,actor,input)
 local choices={}
 for _,entry in modes do
  local mode=entry.mode
  local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
  local result={id=mode.id,name=mode.name,builtin=entry.builtin,version=entry.version,draftRevision=entry.draftRevision,formats={},rules={}}
  for _,format in Formats.ids(mode.formats) do
   local check=service:evaluate(mode,world.document.id,world,format,{editorTest=true})
   local shape=Formats.find(mode,format,descriptor)
   verifyDeployment(options,world,mode,shape,check)
   result.formats[format]={eligible=check.eligible,issues=check.issues,teams=shape.teams,minPlayers=shape.minPlayers,maxPlayers=shape.maxPlayers,defaults=check.rules}
  end
  for id,rule in descriptor.rules do
   if rule.privateOverride and mode.privateOverrides and table.find(mode.privateOverrides,id) then result.rules[id]=rule end
  end
  table.insert(choices,result)
 end
 return choices
end

function Setup.editor(service,options,actor,developer,input)
 Data.keys(input,{document=true,mode=true,format=true,rules=true,participants=true})
 local entry=resolveMode(Setup.modes(service,actor,developer),input.mode)
 local mode=entry.mode
 local runtime=assert(service.registry:runtime(mode.implementation,mode.implementationVersion),"Mode is authoring only")
 local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
 local format=assert(Formats.find(mode,input.format,descriptor),"Unknown team format")
 local world=Setup.world(service,options,actor,input)
 local compatibility=service:evaluate(mode,world.document.id,world,input.format,{editorTest=true,privateRules=input.rules})
 verifyDeployment(options,world,mode,format,compatibility)
 assert(compatibility.eligible,table.concat(compatibility.issues,"; "))
 Data.array(input.participants,1024)
 local participants={}
 local hostPresent=false
 for _,slot in input.participants do
  Data.keys(slot,{id=true,team=true,kind=true,userId=true,tankId=true})
  assert(if format.maxPlayers then slot.team==nil else format.teams[slot.team],"Unknown participant team")
  if slot.kind=="Player" then
   assert(options.authorizeParticipant(actor,slot.userId),"Player has not joined this editor test")
   hostPresent=hostPresent or slot.userId==actor
  else
   assert((slot.kind=="Bunny" or slot.kind=="Stationary") and not slot.userId,"Unsupported test participant")
  end
  local tank,reason=options.resolveTank(actor,slot,mode,compatibility.rules)
  assert(tank,reason or "Tank configuration is unavailable")
  if runtime.validateTank then
   local valid,errorMessage=runtime.validateTank(tank,mode,compatibility.rules,slot)
   assert(valid==true,errorMessage or "Tank is incompatible with the test mode")
  end
  table.insert(participants,{id=slot.id,team=slot.team,kind=slot.kind,userId=slot.userId,tank=tank})
 end
 assert(hostPresent,"The editor host must be assigned a participant slot")
 if runtime.validateParticipants then
  local valid,reason=runtime.validateParticipants(participants)
  assert(valid==true,reason or "Invalid mode participants")
 end
 if options.validateTanks then
  local accepted,reason=options.validateTanks(world,mode,format.teams,participants,format.maxPlayers)
  assert(accepted,reason or "The selected tanks cannot deploy")
 end
 local id=options.newId()
 return Match.configuration({
  id=id,classification="EditorTest",hostUserId=actor,format=input.format,
  world={version=id,document=world.document,metadata=world.metadata},mode=mode,
  modeVersion=entry.version or entry.draftRevision,rules=compatibility.rules,objectives=compatibility.objectives,
  teams=format.teams,minPlayers=format.minPlayers,maxPlayers=format.maxPlayers,participants=participants,rewardEligible=false,
 }),runtime
end
return Setup
