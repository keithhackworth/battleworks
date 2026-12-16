-- Server-side publication and compatibility policy used by Arena selection.
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Settings=require(Shared.WorldSettings)
local Data=require(Shared.ArenaData)
local Summary=require(Shared.ArenaRuleSummary)
local MarkerValidation=require(Shared.ArenaMarkerValidation)
local Queue=require(script.Parent.ArenaQueue)
local Opponents=require(script.Parent.ArenaOpponents)
local Goals=require(script.Parent.ArenaGoals)
local Selection={}
Selection.__index=Selection

function Selection.new(options)
 return setmetatable({options=options},Selection)
end

local function sorted(pointers)
 table.sort(pointers,function(a,b)return a.id<b.id end)
 return pointers
end

local function teamsFor(format)
 local order={}
 for team in format.teams do table.insert(order,team) end
 table.sort(order)
 local slots={}
 for _,team in order do
  for _=1,format.teams[team] do table.insert(slots,team) end
 end
 return slots,order
end

function Selection:published(kind,id,version)
 local service=self.options.service()
 local pointer=service.catalog:getPointer(kind,id)
 if pointer and pointer.active then return service:getPublished(kind,id,version) end
end

function Selection:resolve(reference,format,mode,world)
 local service=self.options.service()
 assert(world and mode,"The pinned Arena content is unavailable")
 local definition=service.registry:normalize(mode.value,reference.game~=nil)
 local implementation=service.registry:get(definition.implementation,definition.implementationVersion)
 local runtime=assert(service.registry:runtime(definition.implementation,definition.implementationVersion),"The game mode is authoring only")
 local individual=format=="no_teams"
 local concrete=format
 if individual then
  concrete=nil
  for _,id in Formats.ids(definition.formats) do if Formats.isIndividual(id) then concrete=id;break end end
  assert(concrete,"This game has no individual format")
 end
 local shape=assert(Formats.find(definition,concrete,implementation),"Unsupported format")
 local slots,order=teamsFor(shape)
 if individual then
  assert(shape.maxPlayers,"Unsupported individual format")
  slots=table.create(shape.maxPlayers,false)
 else
  assert(#order==2 and #slots==Queue.formats[format] and shape.teams[order[1]]==shape.teams[order[2]],
   "Unsupported public team shape")
 end
 local document,specs=self.options.setup.validateWorld(Data.copy(world.value.document))
 local battlefield={document=document,metadata=world.value.metadata,bodies=specs and MarkerValidation.collisionBoxes(document,specs)}
 local result=service:evaluate(definition,reference.world,battlefield,concrete,{authored=reference.game~=nil})
 assert(result.eligible and result.playable,table.concat(result.issues,"; "))
 if self.options.setup.checkDeployment then
  local ok,reason=self.options.setup.checkDeployment(battlefield,definition.id,shape.teams,Opponents.vehicles(world.value.autonomous),shape.maxPlayers,result.rules)
  assert(ok,reason)
 end
 return {mode=definition,world=battlefield,teams=shape.teams,slots=slots,order=order,checked=result,runtime=runtime,
  format=concrete,minPlayers=shape.minPlayers,maxPlayers=shape.maxPlayers,autonomous=world.value.autonomous}
end

-- Both inputs originate from the same immutable record.
function Selection:snapshots(reference,active)
 if reference.game then
  local service=self.options.service()
  local snapshot=if active then self:published("game",reference.game,reference.modeVersion)
   else service:getPublished("game",reference.game,reference.modeVersion)
  if snapshot then return {value=snapshot.value.mode},snapshot,snapshot.value.teamNames end
  return nil,nil
 end
 local read=if active then function(kind,id,version) return self:published(kind,id,version) end
  else function(kind,id,version) return self.options.service():getPublished(kind,id,version) end
 return read("mode",reference.mode,reference.modeVersion),read("world",reference.world,reference.worldVersion)
end

function Selection:active(reference)
 local service=self.options.service()
 if reference.game then
  local pointer=service.catalog:getPointer("game",reference.game)
  return service.authoredRotation==true and pointer and pointer.active
 end
 local mode=service.catalog:getPointer("mode",reference.mode)
 local world=service.catalog:getPointer("world",reference.world)
 return mode and mode.active and world and world.active
end

function Selection.describe(name,value)
 return {name=name,description=value.description,thumbnail=value.thumbnail}
end

function Selection.presentation(resolved,category,thumbnail,classification)
 local mode,world,rules=resolved.mode,resolved.world,resolved.checked.rules
 local gameType=if rules.raceEnabled then "Race" elseif resolved.minPlayers then "Individual Battle" else "Team Battle"
 return {
  name=world.document.name,worldName=world.document.name,modeName=mode.name,
  gameTypeId=classification and classification.id or (if rules.raceEnabled then "Race" elseif resolved.minPlayers then "IndividualBattle" else "TeamBattle"),
  category=if category and category~="" then category else gameType,gameType=classification and classification.name or gameType,
  thumbnail=(if thumbnail and thumbnail~="" then thumbnail else nil) or world.metadata.thumbnail or mode.thumbnail,
  format=resolved.format,highlights=Summary.lines(rules,mode),instructions=mode.instructions,
 }
end

function Selection:mapCandidates(format,humans,fill,legacyBot,random,gameTypeId)
 local groups,keys={},{}
 for _,mode in self:eligible(format,nil,false,humans,fill,legacyBot,gameTypeId) do
  local key=mode.family
  if not groups[key] then groups[key]={maps={},seen={}};table.insert(keys,key) end
  local group=groups[key]
  for _,world in mode.worlds do
   local id=world.worldKey or world.reference.world
   if not group.seen[id] then
    group.seen[id]=true
    table.insert(group.maps,{reference=world.reference,display=world.presentation})
   end
  end
 end
 if #keys==0 then return {} end
 local group=groups[keys[math.floor(random()*#keys)+1]]
 return self:worldCandidates(group.maps,format,nil,random,3)
end

function Selection.canFillIndividuals(rules)
 return rules.bunny~=false and (not rules.raceEnabled or rules.raceCourseInfo~="None")
end

local function occupancyFits(shape,humans,maximum)
 local model=shape.mode
 if not model or not model.goals or humans>=maximum then return true end
 local occupied={}
 if not shape.minPlayers then
  for index=1,humans do occupied[math.floor((index-1)/2)+1+(index-1)%2*(maximum/2)]=true end
 end
 local authoredFill=shape.autonomous and shape.autonomous.enabled and shape.autonomous.fill
 local count=if shape.minPlayers and not authoredFill then math.max(humans,shape.minPlayers) else maximum
 local participants={}
 for i=1,count do
  participants[i]={id=tostring(i),team=shape.slots[i] or nil,
   kind=if occupied[i] or (shape.minPlayers and i<=humans) then "Player" else "Bunny"}
 end
 local ok=Goals.checkOccupancy({mode=model,participants=participants,teams=shape.teams,teamOrder=shape.order,objectives=shape.checked.objectives})
 return ok
end

function Selection.fitsRoster(shape,humans,canFill)
 if not humans then return true end
 local pool=shape.autonomous
 local maximum=shape.maxPlayers or #shape.slots
 if humans>maximum then return false end
 if pool then
  local minimum=if pool.enabled then pool.minHumans else 1
  if canFill and pool.enabled and pool.fill then return humans>=minimum and occupancyFits(shape,humans,maximum) end
  return humans>=math.max(minimum,shape.minPlayers or maximum) and occupancyFits(shape,humans,maximum)
 end
 return (humans>=(shape.minPlayers or maximum) or canFill) and occupancyFits(shape,humans,maximum)
end

function Selection:eligible(format,selected,firstOnly,humans,fillIndividuals,legacyBot,gameTypeId)
 local service=self.options.service()
 local modes={}
 local types
 local individual=format=="no_teams"
 local diagnostics=if individual then {scope=service.catalogScope,rotation=service.authoredRotation==true,
  published=0,teamGames=0,excluded=0,rejected=0} else nil
 if selected and selected.game or (not selected and service.authoredRotation==true) then
  if service.authoredRotation~=true then return modes,diagnostics end
  local pointers=if selected then {{id=selected.id,version=selected.version,active=true}} else sorted(service:listPublished("game"))
  for _,pointer in pointers do
   if not pointer.active then continue end
   if pointer.summary and format~="no_teams" and not table.find(pointer.summary.formats or {},format) then continue end
   local snapshot
   if individual then
    local ok,result=pcall(self.published,self,"game",pointer.id,pointer.version)
    if not ok then
     diagnostics.unavailable=true
     continue
    end
    snapshot=result
   else
    snapshot=self:published("game",pointer.id,pointer.version)
   end
   if not snapshot then continue end
   local value=snapshot.value
   if Settings.isTrainingWorld(value.document.id) then continue end
   local classification
   if value.gameTypeId then
    types=types or service:gameTypes()
    classification=types[value.gameTypeId]
    if not classification or not classification.approved then continue end
   end
   if individual then
    -- The pinned definition owns formats. Older catalog summaries can be incomplete.
    local found=false
    for _,id in Formats.ids(value.mode.formats) do if Formats.isIndividual(id) then found=true;break end end
    if not found then diagnostics.teamGames+=1;continue end
    diagnostics.published+=1
   end
   local authored=false
   for _,marker in (value.document.gameplay and value.document.gameplay.markers) or {} do
    if marker.kind=="SpecificTankStart" and (not marker.modeId or marker.modeId==value.mode.id) then authored=true;break end
   end
   if authored then
    if diagnostics then diagnostics.excluded+=1 end
    continue
   end
   local reference={game=pointer.id,mode=value.mode.id,world=value.document.id,modeVersion=snapshot.version,worldVersion=snapshot.version}
   if self.options.playlistAllows and not self.options.playlistAllows(format,reference) then
    if diagnostics then diagnostics.excluded+=1 end
    continue
   end
   local ok,resolved=pcall(self.resolve,self,reference,format,{value=value.mode},snapshot)
   if not ok and diagnostics then
    diagnostics.rejected+=1
    diagnostics.rejectedGame=value.mode.name
    diagnostics.reason=tostring(resolved):sub(1,240)
   end
   if ok and Selection.fitsRoster(resolved,humans,fillIndividuals and (resolved.autonomous~=nil or (legacyBot~=false and Selection.canFillIndividuals(resolved.checked.rules)))) then
    local presentation=Selection.presentation(resolved,value.category,value.mode.thumbnail or (value.worldPolicy and value.worldPolicy.thumbnail),classification)
    if gameTypeId and presentation.gameTypeId~=gameTypeId then continue end
    local display=Selection.describe(value.mode.name,value.mode)
    display.gameType=presentation.gameType
    display.worldName=value.document.name
    display.category=value.category
    display.formats=Formats.ids(value.mode.formats)
    local rules=resolved.checked.rules
    display.rules={equipment=rules.equipment,weapons=rules.weapons,weaponDamage=rules.weaponDamage,duration=rules.duration,scoreLimit=rules.scoreLimit}
    table.insert(modes,{id=pointer.id,game=true,version=snapshot.version,display=display,
     family=presentation.gameTypeId,
     worlds={{reference=reference,worldKey=tostring(value.source and value.source.owner or "")..":"..reference.world,
      presentation=presentation}},slots=resolved.slots,required=true,minPlayers=resolved.minPlayers,maxPlayers=resolved.maxPlayers,
     mode=resolved.mode,teams=resolved.teams,order=resolved.order,checked=resolved.checked,autonomous=resolved.autonomous,canFillIndividuals=Selection.canFillIndividuals(resolved.checked.rules)})
    if firstOnly then return modes,diagnostics end
   end
  end
  if selected then return modes,diagnostics end
 end
 if individual then return modes,diagnostics end
 local worlds={}
 for _,pointer in sorted(service:listPublished("world")) do
  if not pointer.active or not table.find(pointer.summary and pointer.summary.formats or {},format) then continue end
  local snapshot=service:getPublished("world",pointer.id,pointer.version)
  if snapshot and not Settings.isTrainingWorld(snapshot.value.document.id) then table.insert(worlds,{pointer=pointer,snapshot=snapshot}) end
 end
 for _,pointer in if selected then {{id=selected.id,version=selected.version,active=true}} else sorted(service:listPublished("mode")) do
  if not pointer.active or (pointer.summary and not table.find(pointer.summary.formats or {},format)) then continue end
  local snapshot=if selected then self:published("mode",pointer.id,pointer.version) else service:getPublished("mode",pointer.id,pointer.version)
  if not snapshot or not snapshot.value.enabled then continue end
  local compatible={}
  local resolved
  for _,world in worlds do
   local reference={mode=pointer.id,modeVersion=pointer.version,world=world.pointer.id,worldVersion=world.pointer.version}
   if self.options.playlistAllows and not self.options.playlistAllows(format,reference) then continue end
   local ok,result=pcall(self.resolve,self,reference,format,snapshot,world.snapshot)
   if ok and Selection.fitsRoster(result,humans,fillIndividuals and (result.autonomous~=nil or (legacyBot~=false and Selection.canFillIndividuals(result.checked.rules)))) then
    local presentation=Selection.presentation(result)
    if gameTypeId and presentation.gameTypeId~=gameTypeId then continue end
    local display=Selection.describe(result.world.document.name,result.world.metadata)
    local rules=result.checked.rules
    display.rules={equipment=rules.equipment,duration=rules.duration,scoreLimit=rules.scoreLimit}
    table.insert(compatible,{reference=reference,display=display,presentation=presentation})
    resolved=resolved or result
    if firstOnly then break end
   end
  end
  if resolved then
   table.insert(modes,{id=pointer.id,version=pointer.version,display=Selection.describe(resolved.mode.name,resolved.mode),
    family=compatible[1].presentation.gameTypeId,
    worlds=compatible,slots=resolved.slots,mode=resolved.mode,teams=resolved.teams,order=resolved.order,checked=resolved.checked,autonomous=resolved.autonomous,canFillIndividuals=Selection.canFillIndividuals(resolved.checked.rules),required=resolved.mode.selection.policy=="RequiredWorld"})
   if firstOnly then break end
  end
 end
 return modes
end

function Selection:worldCandidates(worlds,format,selected,random,limit)
 local maximum=math.min(limit or self.options.worldCandidates or 3,#worlds)
 if not limit and self.options.sampleWorlds then return self.options.sampleWorlds(worlds,maximum,format,selected) end
 for index=1,maximum do
  local other=index+math.floor(random()*(#worlds-index+1))
  worlds[index],worlds[other]=worlds[other],worlds[index]
 end
 return table.move(worlds,1,maximum,1,{})
end

return Selection
