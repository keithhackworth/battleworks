local Opponents=require(script.Parent.WorldGameOpponents)
-- Authoring envelope. Resolve to the existing v2 document, never mutate its source.
local Data=require(script.Parent.ArenaData)
local Markers=require(script.Parent.GameplayMarkers)
local Sound=require(script.Parent.WorldSound)
local ContactEffects=require(script.Parent.AssetContactEffects)
local Objectives=require(script.Parent.ArenaObjectives)
local Authoring={}
local kinds={"objects","markers","spawns","objectives"}
local kindKeys={objects=true,markers=true,spawns=true,objectives=true}
local objectFields={
 name="string",position="table",rotation="table",scale="number",stretch="table",solid="boolean",
 destructible="boolean",hp="number",motion="table",spin="table",regenerates="boolean",
 regenerationDelay="number",traction="number",transparent="boolean",tint="table",contactEffects="table",
 durability="table",sound="table",attachment="table",shape="table",
}
local nested={
 motion={points="table",speed="number",pause="number",face="boolean",enabled="boolean"},
 spin={axis="table",speed="number",pause="number",space="string",swing="number"},
 contactEffects={teams="table",scoreTeam="string"},
 attachment={parent="string",position="table",rotation="table"},
 sound={targets="table",trail="table"},
 durability={initialHealth="number",resistance="number",sources="table",behavior="string",replacement="string",
  linked="table",visibility="string",visibilityRange="number",bunnyHealth="boolean",objective="boolean",restoreHealth="number"},
 shape={color="table",thickness="number",points="table",transparency="number",followTerrain="boolean"},
}
for key,value in ContactEffects.defaults do nested.contactEffects[key]=type(value) end
for key,value in Sound.Default do nested.sound[key]=type(value) end
local immutableObjectFields={id="string",type="string",asset="string",bounds="table"}
local markerFields={name="string",position="table",heading="number",team="string",group="string",modeId="string",capacity="number",contactEffects="table"}
local objectiveFields={objectId="string",team="string",modeId="string",properties="table"}
local spawnFields={position="table",heading="number",elevation="number",tank="string",slot="number"}
local axes={x=1,y=2,z=3}
local vectorProperties={position=true,rotation=true,stretch=true}
function Authoring.axes(root)
 return if vectorProperties[root] then axes else nil
end
local optional={name=true,stretch=true,motion=true,spin=true,regenerates=true,regenerationDelay=true,
 traction=true,transparent=true,tint=true,contactEffects=true,durability=true,sound=true,attachment=true,
 team=true,group=true,modeId=true,capacity=true,elevation=true}

local function entityId(id)
 return type(id)=="string" and #id<=64 and id:match("^[a-zA-Z][a-zA-Z0-9_-]*$")~=nil
end

function Authoring.validWorldId(id)
 return entityId(id) and id~="default"
end

local function serializable(value,depth,budget)
 budget.count+=1
 assert(budget.count<=1000000 and depth<=24,"Authoring document is too complex")
 local kind=type(value)
 if kind=="table" then
  assert(getmetatable(value)==nil,"Expected plain authoring data")
  local list,record
  for key,child in value do
   if type(key)=="number" then list=true else
    assert(type(key)=="string" and #key<=128,"Invalid authoring key")
    record=true
   end
   assert(not (list and record),"Mixed authoring table")
   serializable(child,depth+1,budget)
  end
  if list then Data.array(value,10000) end
 else
  assert(kind=="boolean" or (kind=="string" and #value<=10000) or Data.finite(value),"Invalid authoring value")
 end
end

local function lists(document)
 return {objects=document.objects,markers=Markers.list(document),spawns=document.spawns,objectives=document.gameplay.objectives}
end

local function entityIndex(source,seen)
 local entries={}
 for _,kind in kinds do
  local list=source[kind] or {}
  Data.array(list,if kind=="spawns" then 5 else 512)
  for _,entity in list do
   assert(type(entity)=="table" and entityId(entity.id) and not seen[entity.id],"Invalid or duplicate entity identifier")
   local fields=if kind=="objects" then objectFields elseif kind=="markers" then markerFields elseif kind=="objectives" then objectiveFields else spawnFields
   for key,value in entity do
    if key=="id" then continue end
    local expected=fields[key]
    if kind=="objects" then expected=expected or immutableObjectFields[key]
    elseif kind=="markers" and key=="kind" then expected="string"
    elseif kind=="markers" and key=="properties" then expected="table" end
    assert(expected and type(value)==expected,"Invalid "..kind.." field: "..key)
   end
   if kind=="objects" then
    assert(entity.type and entity.asset and entity.position and entity.rotation and entity.scale
     and type(entity.solid)=="boolean" and type(entity.destructible)=="boolean" and entity.hp,"Incomplete asset")
   elseif kind=="markers" then
    assert(Data.id(entity.id) and Markers.types[entity.kind] and Markers.types[entity.kind].fields and entity.properties and entity.position
     and entity.heading,"Incomplete gameplay marker")
   elseif kind=="objectives" then
    assert(Data.id(entity.id) and entityId(entity.objectId),"Invalid asset objective")
   else
    assert(entity.position and entity.heading and (entity.tank or entity.slot),"Incomplete start")
   end
   seen[entity.id]=true
   entries[entity.id]={kind=kind,value=entity}
  end
 end
 return entries
end

local function fieldType(kind,entity,root,leaf)
 if leaf and axes[leaf] and vectorProperties[root] and fieldType(kind,entity,root,nil)=="table" then return "number" end
 if kind=="objects" then
  if root=="shape" and not entity.shape then return nil end
  if leaf then return nested[root] and nested[root][leaf] end
  return objectFields[root]
 elseif kind=="markers" then
  local definition=Markers.types[entity.kind]
  if root=="contactEffects" and entity.kind=="ScoringZone" then
   return if leaf then nested.contactEffects[leaf] else "table"
  end
  if root=="properties" and leaf then
   local field=definition and definition.fields[leaf]
   if field and not markerFields[leaf] then
    return ({id="string",number="number",integer="number",text="string",boolean="boolean",tank="table",choice="string",enum="string"})[field.kind]
   end
  end
  if root=="name" or root=="position" or root=="heading" or definition.fields[root] then
   return not leaf and markerFields[root]
  end
  return nil
 end
 return not leaf and (if kind=="objectives" then objectiveFields[root] else spawnFields[root])
end

-- The editor uses the same allowlist as the envelope validator when deriving diffs.
function Authoring.fields(kind,entity)
 local roots=if kind=="objects" then objectFields elseif kind=="markers" then markerFields elseif kind=="spawns" then spawnFields else objectiveFields
 local fields={}
 for root in roots do if fieldType(kind,entity,root) then fields[root]=true end end
 local groups={}
 if kind=="objects" then
  for root,keys in nested do if fields[root] then groups[root]=keys end end
 elseif kind=="markers" then
  local keys={}
  for leaf in Markers.types[entity.kind].fields do
   if fieldType(kind,entity,"properties",leaf) then keys[leaf]=true end
  end
  groups.properties=keys
  if fields.contactEffects then groups.contactEffects=nested.contactEffects end
 end
 for root in vectorProperties do if fields[root] then groups[root]=axes end end
 return fields,groups
end

local function patchParts(patch)
 if type(patch.path)~="string" then return nil end
 local root,leaf=patch.path:match("^(%a[%w]*)%.(%a[%w]*)$")
 if root then return root,leaf end
 return patch.path:match("^%a[%w]*$")
end

local function validatePatch(patch,kind,entity,paths)
 Data.keys(patch,{path=true,op=true,value=true})
 local root,leaf=patchParts(patch)
 assert(root and not paths[patch.path] and not (leaf and paths[root]),"Invalid or overlapping property path")
 if not leaf then
  for path in paths do assert(not path:match("^"..root.."%."),"Overlapping property paths") end
 end
 paths[patch.path]=true
 local expected=entity and fieldType(kind,entity,root,leaf)
 if entity then assert(expected,"Unknown or immutable property: "..patch.path) end
 if patch.op=="set" then
  assert(patch.value~=nil and (not expected or type(patch.value)==expected),"Invalid property value")
 else
  assert(patch.op=="clear" and patch.value==nil and (if leaf then not vectorProperties[root] else optional[root]),"Property cannot be cleared")
 end
end

-- The envelope version is separate from the contained world schema version.
function Authoring.load(raw)
 serializable(raw,0,{count=0})
 if type(raw)=="table" and raw.schemaVersion==2 then
  raw={authoringVersion=1,global=raw,games={}}
 end
 Data.keys(raw,{authoringVersion=true,global=true,defaults=true,games=true})
 if raw.defaults~=nil then
  Data.keys(raw.defaults,{rules=true,world=true})
  local policy=raw.defaults.world
  if policy then
   Data.keys(policy,{thumbnail=true,privateCompetition=true,officialCatalog=true})
   Data.asset(policy.thumbnail)
   for _,key in {"privateCompetition","officialCatalog"} do
    assert(policy[key]==nil or type(policy[key])=="boolean","Invalid Global eligibility policy")
   end
  end
  assert(raw.defaults.rules==nil or type(raw.defaults.rules)=="table","Invalid Global rule defaults")
  for key in raw.defaults.rules or {} do assert(Data.id(key),"Invalid Global rule identifier") end
 end
 assert(raw.authoringVersion==1,"Unsupported world authoring version")
 local global=raw.global
 Data.keys(global,{schemaVersion=true,id=true,name=true,description=true,settings=true,objects=true,spawns=true,gameplay=true})
 assert(global.schemaVersion==2 and Authoring.validWorldId(global.id),"Expected a legacy v2 world as Global")
 assert(type(global.objects)=="table" and type(global.spawns)=="table" and type(global.gameplay)=="table","Incomplete Global world")
 local seen={}
 local inherited=entityIndex(lists(global),seen)
 Data.array(raw.games,64)
 local games={}
 for _,game in raw.games do
  Data.keys(game,{id=true,name=true,category=true,gameTypeId=true,teamNames=true,autonomous=true,definition=true,bindings=true,additions=true,exclusions=true,overrides=true})
  assert(Data.id(game.id) and game.id:lower()~="global" and not games[game.id],"Invalid or duplicate game identifier")
  games[game.id]=true
  Data.text(game.name,100,true)
  assert(game.gameTypeId==nil or Data.id(game.gameTypeId),"Invalid game type ID")
  if game.category~=nil then Data.text(game.category,64,false) end
  if game.teamNames then
   Data.keys(game.teamNames,{alpha=true,bravo=true})
   for _,name in game.teamNames do Data.text(name,40,true) end
  end
  if game.autonomous then Opponents.validate(game.autonomous) end
  if game.definition~=nil then
   Data.keys(game.definition,{description=true,instructions=true,thumbnail=true,enabled=true,implementation=true,
    implementationVersion=true,formats=true,rules=true,privateOverrides=true,goals=true,goalComposition=true,
    competitiveRecords=true,teamRelationship=true,goalOutcome=true,objectiveRequirements=true})
   Objectives.requirements(game.definition.objectiveRequirements or {})
   Data.array(game.definition.goals or {},64)
   local goals={}
   for _,goal in game.definition.goals or {} do
    assert(type(goal)=="table" and Data.id(goal.id) and not goals[goal.id],"Invalid or duplicate goal identity")
    goals[goal.id]=true
    Data.ids(goal.objectives or {},32)
    Data.ids(goal.dependsOn or {},64)
   end
   assert(game.definition.rules==nil or type(game.definition.rules)=="table","Invalid game rules")
   for key in game.definition.rules or {} do assert(Data.id(key),"Invalid game rule identifier") end
  end
  if game.bindings~=nil then Objectives.bindings({[game.id]=game.bindings}) end
  if game.additions~=nil then
   Data.keys(game.additions,kindKeys)
   entityIndex(game.additions,seen)
  end
  local excluded={}
  Data.array(game.exclusions or {},1541)
  for _,id in game.exclusions or {} do
   assert(entityId(id) and not excluded[id],"Invalid or duplicate exclusion")
   excluded[id]=true
  end
  local overridden={}
  Data.array(game.overrides or {},1541)
  for _,entry in game.overrides or {} do
   Data.keys(entry,{id=true,properties=true})
   assert(entityId(entry.id) and not overridden[entry.id],"Invalid or duplicate override target")
   overridden[entry.id]=true
   local target=inherited[entry.id]
   local paths={}
   Data.array(entry.properties,64)
   for _,patch in entry.properties do validatePatch(patch,target and target.kind,target and target.value,paths) end
  end
 end
 for _,game in raw.games do
  for _,id in game.exclusions or {} do assert(not seen[id] or inherited[id],"Only Global entities can be excluded") end
  for _,entry in game.overrides or {} do assert(not seen[entry.id] or inherited[entry.id],"Only Global entities can be overridden") end
 end
 return Data.copy(raw)
end

local function selectedGame(envelope,id)
 if not id then return nil end
 for _,game in envelope.games do if game.id==id then return game end end
 error("Unknown game: "..tostring(id),0)
end

local function resolve(envelope,id)
 local world=Data.copy(envelope.global)
 local game=selectedGame(envelope,id)
 local issues={}
 if not game then return world,nil,issues end
 local inherited=entityIndex(lists(world),{})
 local exclusions={}
 local function issue(code,subject,target)
  table.insert(issues,{code=code,subject=subject,target=target})
 end
 for _,target in game.exclusions or {} do
  if not inherited[target] then issue("MissingExclusionTarget",id,target) end
  exclusions[target]=true
 end
 for _,entry in game.overrides or {} do
  local target=inherited[entry.id]
  if not target then issue("MissingOverrideTarget",id,entry.id);continue end
  if exclusions[entry.id] then continue end
  for _,patch in entry.properties do
   local root,leaf=patchParts(patch)
   local value=Data.copy(patch.value)
   if leaf then
    if target.value[root] or patch.op=="set" then
     local axis=vectorProperties[root] and axes[leaf]
     target.value[root]=target.value[root] or (if axis then {1,1,1} else {})
     target.value[root][axis or leaf]=value
    end
   else target.value[root]=value end
  end
 end
 local result={}
 local present={}
 local sources=lists(world)
 for _,kind in kinds do
  local list={}
  for _,entry in sources[kind] or {} do
   if not exclusions[entry.id] then table.insert(list,entry);present[entry.id]=entry end
  end
  for _,entry in (game.additions or {})[kind] or {} do
   local copy=Data.copy(entry)
   table.insert(list,copy);present[entry.id]=copy
  end
  result[kind]=list
 end
 world.objects,world.spawns,world.gameplay.markers=result.objects,result.spawns,result.markers
 world.gameplay.objectives=result.objectives
 for _,object in world.objects do
  if object.attachment then
   local parent=object.attachment.parent
   if not (present[parent] and present[parent].asset) then issue("MissingAttachmentParent",object.id,parent) end
  end
  if object.sound and type(object.sound.targets)=="table" then
   for _,target in object.sound.targets do
    if type(target)~="string" or not (present[target] and present[target].asset) then
     issue("MissingSoundTarget",object.id,if type(target)=="string" then target else nil)
    end
   end
  end
  local linked=object.durability and object.durability.linked
  for _,target in if type(linked)=="table" then linked else {} do
   if not (present[target] and present[target].destructible) then issue("MissingDestructionTarget",object.id,target) end
  end
 end
 for _,marker in result.markers do
  local target=(marker.properties or {}).checkpointId
  if target and not (present[target] and present[target].kind=="RaceCheckpoint") then issue("MissingRecoveryCheckpoint",marker.id,target) end
 end
 for _,objective in world.gameplay.objectives or {} do
  if not (present[objective.objectId] and present[objective.objectId].asset) then issue("MissingObjectiveAsset",objective.id,objective.objectId) end
 end
 local requirements={}
 for _,requirement in (game.definition or {}).objectiveRequirements or {} do requirements[requirement.id]=requirement end
 local goals={}
 for _,goal in (game.definition or {}).goals or {} do goals[goal.id]=true end
 for _,goal in (game.definition or {}).goals or {} do
  for _,requirement in goal.objectives or {} do
   if not requirements[requirement] then issue("MissingGoalRequirement",goal.id,requirement) end
  end
  for _,dependency in goal.dependsOn or {} do
   if not goals[dependency] then issue("MissingGoalPrerequisite",goal.id,dependency) end
  end
 end
 local candidates=Objectives.candidates(world,game.id)
 for requirement,targets in game.bindings or {} do
  local expected=requirements[requirement]
  if not expected then issue("MissingRequirement",game.id,requirement) end
  for _,target in targets do
   if not candidates[target] then issue("MissingBindingTarget",requirement,target)
   elseif expected and candidates[target].capability~=expected.capability then issue("IncompatibleBindingTarget",requirement,target) end
  end
 end
 table.sort(issues,function(a,b)
  if a.code~=b.code then return a.code<b.code end
  if a.subject~=b.subject then return a.subject<b.subject end
  return tostring(a.target)<tostring(b.target)
 end)
 local resolvedGame=Data.copy(game)
 local defaults=envelope.defaults and envelope.defaults.rules
 if defaults then
  resolvedGame.definition=resolvedGame.definition or {}
  local rules=Data.copy(defaults)
  for key,value in resolvedGame.definition.rules or {} do rules[key]=value end
  resolvedGame.definition.rules=rules
 end
 return world,resolvedGame,issues
end

function Authoring.resolve(raw,id)
 return resolve(Authoring.load(raw),id)
end

-- Runtime validation stays with the caller's existing trusted v2 validator.
function Authoring.playable(raw,id,validateWorld)
 local world,game,issues=Authoring.resolve(raw,id)
 assert(#issues==0,"Resolve missing or incompatible authoring references: "..(issues[1] and issues[1].code or ""))
 local validated=validateWorld(world)
 return validated,game
end

function Authoring.identities(envelope)
 local ids={}
 local function record(source,scope)
  for _,kind in kinds do
   for _,entry in source[kind] or {} do
    local intrinsic=if kind=="objects" then entry.type..":"..entry.asset elseif kind=="markers" then entry.kind else ""
    ids["entity:"..entry.id]=scope..":"..kind..":"..intrinsic
   end
  end
 end
 record(lists(envelope.global),"global")
 for _,game in envelope.games do
  ids["game:"..game.id]="game"
  record(game.additions or {},game.id)
 end
 return ids
end

return Authoring
