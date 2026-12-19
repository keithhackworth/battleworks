local Opponents=require(script.Parent.ArenaOpponents)
-- Authoritative test preparation. UI selections identify records; the
-- server resolves the actual world, mode, rules and vehicle configurations.
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Data=require(Shared.ArenaData)
local Metadata=require(Shared.ArenaWorldMetadata)
local MarkerValidation=require(Shared.ArenaMarkerValidation)
local Markers=require(Shared.GameplayMarkers)
local Authoring=require(Shared.WorldAuthoring)
local WorldGame=require(Shared.WorldGameConfig)
local Match=require(script.Parent.ArenaMatch)
local Host=require(script.Parent.ArenaEditorHost)
local Examples=require(script.Parent.ArenaExamples)
local Specific=require(script.Parent.SpecificTankDeployment)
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
 metadata=Metadata.normalize(metadata,document)
 local example=Examples.bindings[document.id]
 if example then
  metadata.objectiveBindings=metadata.objectiveBindings or {}
  if not metadata.objectiveBindings[document.id] then metadata.objectiveBindings[document.id]=Data.copy(example) end
 end
 return {document=document,metadata=metadata,bodies=specs and MarkerValidation.collisionBoxes(document,specs)}
end

local function resolveAuthored(service,options,input,actor)
 local envelope=Authoring.load(input.authoring)
 local document,game,issues=Authoring.resolve(envelope,input.gameId)
 assert(game,"Choose a game to test")
 local useful={}
 for _,issue in issues do
  if issue.code~="MissingOverrideTarget" and issue.code~="MissingExclusionTarget"
   and issue.code~="MissingRequirement" and issue.code~="MissingBindingTarget" and issue.code~="IncompatibleBindingTarget" then
   table.insert(useful,issue.code)
  end
 end
 assert(#useful==0,"Review unresolved game references: "..table.concat(useful,", "))
 local validated,specs=options.validateWorld(document)
 local globalObjectIds,gameObjectAdditionIds,gameObjectOverrideIds={},{},{}
 for _,object in envelope.global.objects or {} do globalObjectIds[object.id]=true end
 for _,object in game.additions and game.additions.objects or {} do gameObjectAdditionIds[object.id]=true end
 for _,entry in game.overrides or {} do
  if globalObjectIds[entry.id] then gameObjectOverrideIds[entry.id]=true end
 end
 local gameObjectExclusionIds={}
 for _,id in game.exclusions or {} do
  if globalObjectIds[id] then table.insert(gameObjectExclusionIds,id) end
 end
 table.sort(gameObjectExclusionIds)
 local collisionDiagnostics={
  worldId=validated.id,worldName=validated.name,worldRevision=input.worldRevision,
  gameId=game.id,gameName=game.name,gameRevision=input.gameRevision,
  globalObjectCount=#(envelope.global.objects or {}),
  gameObjectAdditionIds=gameObjectAdditionIds,gameObjectOverrideIds=gameObjectOverrideIds,
  gameObjectExclusionIds=gameObjectExclusionIds,
  resolvedObjectCount=#(validated.objects or {}),
  markerCount=#(validated.gameplay.markers or {}),
  objectiveCount=#(validated.gameplay.objectives or {}),
 }
 local mode=service.registry:normalize(WorldGame.prepare(game),true)
 local metadata=Metadata.normalize(nil,validated)
 metadata.objectiveBindings={[mode.id]=game.bindings or {}}
 local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
 local shapes={}
 for _,entry in mode.formats do table.insert(shapes,(Formats.resolve(entry,descriptor))) end
 local autonomous
 if game.autonomous then
  local ok,result=pcall(Opponents.compile,game.autonomous,if service.opponentProfile then service.opponentProfile(actor) else nil,
   mode,service.registry:runtime(mode.implementation,mode.implementationVersion),shapes)
  assert(ok,"Autonomous Opponents · "..tostring(result):gsub("^.-:%d+: *",""))
  autonomous=result
  if autonomous.fill then
   for _,marker in Markers.list(validated) do
    assert(marker.kind~="SpecificTankStart" or (marker.modeId and marker.modeId~=mode.id),
     "Autonomous Opponents · Remove Specific Tank Starts or disable autonomous seat filling.")
   end
  end
 end
 return {mode=mode,teamNames=game.teamNames,autonomous=autonomous}, {document=validated,metadata=metadata,
  bodies=specs and MarkerValidation.collisionBoxes(validated,specs),collisionDiagnostics=collisionDiagnostics}
end

local function verifyDeployment(options,world,mode,format,check,autonomous)
 if not check.eligible or not options.checkDeployment then return end
 local eligible,reason,detail=options.checkDeployment(world,mode.id,format.teams,Opponents.vehicles(autonomous),if autonomous and autonomous.fill then format.maxPlayers else check.raceDeploymentCount or format.maxPlayers,check.rules)
 if not eligible then
  check.eligible=false
  table.insert(check.issues,reason)
  if detail then
   check.diagnostics=check.diagnostics or {}
   table.insert(check.diagnostics,detail)
  end
 end
end

function Setup.options(service,options,actor,developer,input)
 local modes,world
 if input.authoring then
  local entry
  entry,world=resolveAuthored(service,options,input,actor)
  modes={entry}
 else
  modes=Setup.modes(service,actor,developer)
  if #modes==0 then return {} end
  world=Setup.world(service,options,actor,input)
 end
 local choices={}
 for _,entry in modes do
  local mode=entry.mode
  local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
  local result={id=mode.id,name=mode.name,builtin=entry.builtin,version=entry.version,draftRevision=entry.draftRevision,teamNames=entry.teamNames,autonomous=entry.autonomous~=nil,formats={},rules={}}
  for _,format in Formats.ids(mode.formats) do
   local shape=Formats.find(mode,format,descriptor)
   local fill=developer and input.quickTest==true and (not entry.autonomous or (entry.autonomous.enabled and entry.autonomous.fill))
   local check=service:evaluate(mode,world.document.id,world,format,{editorTest=true,authored=input.authoring~=nil,fillRaceGrid=fill})
   verifyDeployment(options,world,mode,shape,check,entry.autonomous)
   if entry.teamNames then
    for index,issue in check.issues do
     check.issues[index]=issue:gsub("%f[%a](alpha)%f[%A]",function()return entry.teamNames.alpha or "Team A" end)
      :gsub("%f[%a](bravo)%f[%A]",function()return entry.teamNames.bravo or "Team B" end)
    end
   end
   result.formats[format]={eligible=check.eligible,issues=check.issues,diagnostics=check.diagnostics,teams=shape.teams,minPlayers=shape.minPlayers,maxPlayers=shape.maxPlayers,defaults=check.rules}
  end
  for id,rule in descriptor.rules do
   if not input.authoring and rule.privateOverride and mode.privateOverrides and table.find(mode.privateOverrides,id) then result.rules[id]=rule end
  end
  table.insert(choices,result)
 end
 return choices
end

function Setup.editor(service,options,actor,developer,input)
 Data.keys(input,{document=true,authoring=true,gameId=true,worldRevision=true,gameRevision=true,
  mode=true,format=true,rules=true,participants=true,testRoster=true,quickTest=true})
 local entry,world
 if input.authoring then entry,world=resolveAuthored(service,options,input,actor)
 else entry=resolveMode(Setup.modes(service,actor,developer),input.mode) end
 local mode=entry.mode
 local runtime=assert(service.registry:runtime(mode.implementation,mode.implementationVersion),"Mode is authoring only")
 local descriptor=service.registry:get(mode.implementation,mode.implementationVersion)
 local format=assert(Formats.find(mode,input.format,descriptor),"Unknown team format")
 world=world or Setup.world(service,options,actor,input)
 local compatibility=service:evaluate(mode,world.document.id,world,input.format,{
  editorTest=true,authored=input.authoring~=nil,privateRules=input.rules,
  racePlayers=if type(input.participants)=="table" then #input.participants else nil,
  fillRaceGrid=developer and (input.testRoster~=nil or (input.quickTest==true and (not entry.autonomous or (entry.autonomous.enabled and entry.autonomous.fill)))),
 })
 verifyDeployment(options,world,mode,format,compatibility)
 assert(compatibility.eligible,table.concat(compatibility.issues,"; "))
 local teams,maxPlayers=format.teams,format.maxPlayers
 local requested=input.participants
 local quick=input.quickTest==true
 if quick then
  assert(developer and input.authoring and not input.testRoster and options.quickTank,"Quick test requires an authorized authored game")
  local order={}
  for team in teams do table.insert(order,team) end
  table.sort(order)
  requested={{id="test_player",kind="Player",team=order[1],userId=actor}}
  if not entry.autonomous then
   local kind=if compatibility.rules.bunny~=false then "Bunny" else "Stationary"
   local function fill(team,capacity)
    for index=1,capacity do
     if index~=1 or team~=order[1] then
      table.insert(requested,{id="test_"..#requested,kind=kind,team=team})
     end
    end
   end
   if maxPlayers then fill(nil,maxPlayers) else for _,team in order do fill(team,teams[team]) end end
  end
 end
 local testRoster=if entry.autonomous then nil else input.testRoster
 local authored=Specific.compile(world.document,mode.id,Specific.geometry(world.bodies))
 local authoredSlots,claimed
 if #authored>0 then
  local seats={}
  if testRoster or quick then
   for _,entry in authored do
    if entry.affiliation=="Player" then table.insert(seats,{userId=actor,team=entry.team});break end
   end
   requested={}
  else
   for _,slot in requested or {} do
    if slot.kind=="Player" then
     assert(options.authorizeParticipant(actor,slot.userId),"Player has not joined this editor test")
     table.insert(seats,slot)
    end
   end
  end
  authoredSlots,claimed=Specific.slots(authored,seats,teams,compatibility.rules)
  if quick then requested={} end
  testRoster=nil
 end
 if testRoster then
  assert(developer,"Arena developer permission required")
  Data.keys(testRoster,{tankId=true,behavior=true})
  assert(type(testRoster.tankId)=="string" and (testRoster.behavior=="Idle" or testRoster.behavior=="Bunny"),"Choose a test tank and behavior")
  assert(testRoster.behavior~="Bunny" or compatibility.rules.bunny~=false,"This game disables Bunny programs")
  requested={}
  local function fill(team,count)
   for _=1,count do
    local number=#requested+1
    local slot={id="test_"..number,team=team,kind=if testRoster.behavior=="Bunny" then "Bunny" else "Stationary",tankId=testRoster.tankId}
    if number==1 then slot.kind="Player";slot.userId=actor end
    table.insert(requested,slot)
   end
  end
  local counts=if compatibility.rules.raceEnabled then {} else Host.spawnCounts(world.document,mode.id)
  if maxPlayers then
   maxPlayers=math.max(maxPlayers,counts[false] or 0)
   assert(maxPlayers==1 or not compatibility.rules.raceResetWorld,"This race restores the world between attempts. Use one start or turn off world restoration to test every start.")
   fill(nil,maxPlayers)
  else
   teams=table.clone(teams)
   local order={}
   for team,capacity in teams do
    teams[team]=math.max(capacity,counts[team] or 0)
    table.insert(order,team)
   end
   table.sort(order)
   for _,team in order do fill(team,teams[team]) end
  end
 end
 Data.array(requested,1024)
 local participants=authoredSlots or {}
 local hostPresent=claimed and claimed[actor] or false
 for _,slot in participants do
  if runtime.validateTank then
   local valid,issue=runtime.validateTank(slot.tank,mode,compatibility.rules,slot)
   assert(valid,slot.id..": "..(issue or "Incompatible tank"))
  end
 end
 for _,slot in requested do
  if claimed and slot.userId and claimed[slot.userId] then continue end
  Data.keys(slot,{id=true,team=true,kind=true,userId=true,tankId=true})
  assert(if format.maxPlayers then slot.team==nil else format.teams[slot.team],"Unknown participant team")
  if slot.kind=="Player" then
   assert(options.authorizeParticipant(actor,slot.userId),"Player has not joined this editor test")
   hostPresent=hostPresent or slot.userId==actor
  else
   assert((slot.kind=="Bunny" or slot.kind=="Stationary") and not slot.userId,"Unsupported test participant")
  end
  local tank,reason
  if quick then tank,reason=options.quickTank(actor,slot,mode,compatibility.rules,runtime,format)
  else tank,reason=options.resolveTank(actor,slot,mode,compatibility.rules,testRoster and testRoster.behavior) end
  if testRoster and testRoster.behavior=="Bunny" then assert(tank and tank.source,reason or "Choose a tank with a compatible assigned Bunny program") end
  assert(tank,reason or "Tank configuration is unavailable")
  if runtime.validateTank then
   local valid,errorMessage=runtime.validateTank(tank,mode,compatibility.rules,slot)
   assert(valid==true,errorMessage or "Tank is incompatible with the test mode")
  end
  table.insert(participants,{id=slot.id,team=slot.team,kind=slot.kind,userId=slot.userId,tank=tank})
 end
 assert(hostPresent,"The editor host must be assigned a participant slot")
 if entry.autonomous then
  Opponents.fill(entry.autonomous,participants,teams,maxPlayers)
 end
 local individualRace=format.maxPlayers and compatibility.rules.raceEnabled
 if individualRace then
  assert(#participants>=format.minPlayers,"Select at least "..format.minPlayers.." racers for this format")
  assert(#participants<=maxPlayers,"Reduce the roster to the format maximum of "..maxPlayers.." racers")
 end
 if runtime.validateParticipants then
  local valid,reason=runtime.validateParticipants(participants,compatibility.rules)
  assert(valid==true,reason or "Invalid mode participants")
 end
 if options.validateTanks then
  local accepted,reason=options.validateTanks(world,mode,teams,participants,if individualRace then #participants else maxPlayers,compatibility.rules)
  assert(accepted,reason or "The selected tanks cannot deploy")
 end
 -- Generated test tanks must be genuinely player-possessable to stand in
 -- for humans on both sides of a team occupancy test.
 local occupancyPossession=false
 if quick and next(teams) and not entry.autonomous and #authored==0 then
  for _,goal in mode.goals or {} do
   if goal.kind=="ZoneOccupancy" and not goal.parameters.allowBots then
    occupancyPossession=true
    break
   end
  end
 end
 local id=options.newId()
 return Match.configuration({
  id=id,classification="EditorTest",hostUserId=actor,format=input.format,
  world={version=id,document=world.document,metadata=world.metadata,collisionDiagnostics=world.collisionDiagnostics},mode=mode,
  modeVersion=entry.version or entry.draftRevision,rules=compatibility.rules,objectives=compatibility.objectives,
  testPossession=testRoster~=nil or occupancyPossession,
  testBunny=if testRoster then testRoster.behavior=="Bunny" else nil,
  teams=teams,teamNames=entry.teamNames,minPlayers=format.minPlayers,maxPlayers=maxPlayers,participants=participants,rewardEligible=false,
 }),runtime
end
return Setup
