local Records=require(script.Parent.ArenaRecords)
local Goals=require(script.Parent.ArenaGoals)
local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Data=require(Shared.ArenaData)
local Rules=require(Shared.ArenaRules)
local Objectives=require(Shared.ArenaObjectives)
local Race=require(script.Parent.ArenaRace)
local Registry={}
Registry.__index=Registry

function Registry.new(resolveReference)
 return setmetatable({implementations={},formatShapes={},resolveReference=resolveReference,runtimes={}},Registry)
end

local function freeze(value)
 for _,child in value do if type(child)=="table" then freeze(child) end end
 return table.freeze(value)
end

local function positiveInteger(value)
 return Data.finite(value) and value>=1 and value%1==0
end

local function checkRequirements(requirements)
 if requirements==nil then return end
 Data.keys(requirements,{capabilities=true,markers=true,assets=true})
 if requirements.capabilities then Data.ids(requirements.capabilities,64) end
 if requirements.markers then
  Data.array(requirements.markers,64)
  for _,rule in requirements.markers do
   Data.keys(rule,{kind=true,group=true,count=true,perTeam=true,includeGroups=true,ordered=true})
   assert(Data.id(rule.kind) and (not rule.group or Data.id(rule.group)),"Invalid marker requirement")
   assert((rule.count==nil or positiveInteger(rule.count)) and
    (rule.perTeam==nil or rule.perTeam=="teamCapacity" or positiveInteger(rule.perTeam)),"Invalid marker requirement capacity")
   assert(rule.count or rule.perTeam,"Marker requirement must declare a count or capacity")
   assert(rule.includeGroups==nil or (rule.kind=="TeamSpawn" and type(rule.includeGroups)=="boolean"),"Only team spawns can include spawn groups")
   assert(rule.ordered==nil or (rule.kind=="RaceCheckpoint" and type(rule.ordered)=="boolean"),"Only checkpoints declare course ordering")
  end
 end
 if requirements.assets then
  Data.array(requirements.assets,64)
  for _,rule in requirements.assets do
   Data.keys(rule,{type=true,count=true,destructible=true,objective=true})
   Data.text(rule.type,120,true)
   assert(rule.objective==nil or type(rule.objective)=="boolean","Invalid asset objective requirement")
   assert(positiveInteger(rule.count) and (rule.destructible==nil or type(rule.destructible)=="boolean"),"Invalid asset requirement")
  end
 end
end

function Registry:register(key,version,implementation)
 assert(Data.id(key) and Data.finite(version) and version%1==0 and version>0,"Invalid implementation identity")
 local versions=self.implementations[key] or {}
 assert(not versions[version],"Implementation version already registered")
 Rules.checkSchema(implementation.rules,self.resolveReference)
 checkRequirements(implementation.requirements)
 Goals.describe(implementation.goalHandlers)
 assert(type(implementation.formats)=="table" and next(implementation.formats),"Implementation needs supported formats")
 local shapes={}
 for id,format in implementation.formats do
  assert(Data.id(id),"Invalid format ID")
  Data.keys(format,{teams=true,requirements=true})
  checkRequirements(format.requirements)
  assert(type(format.teams)=="table" and next(format.teams),"Format needs teams")
  local teams={}
  for team,capacity in format.teams do
   assert(Data.id(team) and Data.finite(capacity) and capacity>=1 and capacity%1==0,"Invalid team capacity")
   table.insert(teams,team..":"..capacity)
  end
  table.sort(teams)
  shapes[id]=table.concat(teams,";")
  assert(not self.formatShapes[id] or self.formatShapes[id]==shapes[id],"Format ID has a different team shape: "..id)
 end
 assert(implementation.validateWorld==nil or type(implementation.validateWorld)=="function","Invalid world validator")
 assert(implementation.spawnVehicles==nil or type(implementation.spawnVehicles)=="function","Invalid permitted vehicle resolver")
 local descriptor=Data.copy(implementation)
 versions[version]=freeze(descriptor)
 self.implementations[key]=versions
 for id,shape in shapes do self.formatShapes[id]=shape end
end

local runtimeHooks={participantDisconnected=true,participantConnectionChanged=true,raceRespawned=true,validateParticipants=true,validateRules=true,canDamage=true,canFire=true,fired=true,canControl=true,validateTank=true,initialize=true,deploy=true,countdown=true,start=true,startRound=true,step=true,event=true,
 evaluate=true,measurements=true,roundComplete=true,resetRound=true,results=true,cleanup=true}

function Registry:registerRuntime(key,version,runtime)
 local definition=assert(self:get(key,version),"Register the authoring descriptor first")
 assert(definition.executable~=false,"Authoring-only descriptor cannot have a runtime")
 Data.keys(runtime,runtimeHooks)
 for name,hook in runtime do assert(type(hook)=="function","Invalid runtime hook: "..name) end
 assert(type(runtime.evaluate)=="function","Match runtime requires a completion evaluator")
 local versions=self.runtimes[key] or {}
 assert(not versions[version],"Runtime already registered")
 local executable=table.clone(runtime)
 executable.defaultDestructionScoring=definition.defaultDestructionScoring==true
 versions[version]=table.freeze(executable)
 self.runtimes[key]=versions
end

function Registry:hasRuntime() return next(self.runtimes)~=nil end

function Registry:runtime(key,version)
 local versions=self.runtimes[key]
 return versions and versions[version]
end

function Registry:get(key,version)
 local versions=self.implementations[key]
 return versions and versions[version]
end

function Registry:describe()
 local result={}
 for key,versions in self.implementations do
  for version,implementation in versions do
   table.insert(result,{key=key,version=version,executable=implementation.executable~=false,playable=self:runtime(key,version)~=nil,rules=Data.copy(implementation.rules),goalHandlers=Goals.describe(implementation.goalHandlers),defaultDestructionScoring=implementation.defaultDestructionScoring,hostileTeamsOnly=implementation.hostileTeamsOnly,formatLimits=Data.copy(implementation.formatLimits),formats=Data.copy(implementation.formats),requirements=Data.copy(implementation.requirements or {})})
  end
 end
 table.sort(result,function(a,b)return a.key<b.key or (a.key==b.key and a.version<b.version) end)
 return result
end

function Registry:editorModes()
 local modes={}
 for _,entry in self:describe() do
  local descriptor=self:get(entry.key,entry.version)
  local default=descriptor.editorDefault
  if not default or not entry.playable then continue end
  local formats,overrides={},{}
  for id in descriptor.formats do table.insert(formats,id) end
  for id,rule in descriptor.rules do if rule.privateOverride then table.insert(overrides,id) end end
  table.sort(formats);table.sort(overrides)
  local mode=self:normalize({
   schemaVersion=1,id=entry.key,name=default.name,description=default.description,instructions=default.instructions,
   enabled=true,implementation=entry.key,implementationVersion=entry.version,formats=formats,
   selection={policy="AnyCompatibleWorld"},privateOverrides=overrides,
  })
  table.insert(modes,{mode=mode,version="builtin:"..entry.version,builtin=true})
 end
 for _,example in self.editorExamples or {} do
  table.insert(modes,{mode=self:normalize(example),version="builtin:1",builtin=true})
 end
 return modes
end

function Registry:normalize(input,authored)
 Data.keys(input,{schemaVersion=true,id=true,name=true,archived=true,description=true,instructions=true,thumbnail=true,enabled=true,implementation=true,implementationVersion=true,formats=true,selection=true,rules=true,worldOverrides=true,privateOverrides=true,goals=true,goalComposition=true,competitiveRecords=true,teamRelationship=true,goalOutcome=true,objectiveRequirements=true})
 assert(input.schemaVersion==1 and Data.id(input.id) and type(input.enabled)=="boolean","Invalid Arena game mode")
 assert(input.archived==nil or (type(input.archived)=="boolean" and (not input.archived or not input.enabled)),"Invalid archived mode state")
 Data.text(input.name,100,true);Data.text(input.description,1000,false);Data.text(input.instructions,5000,false)
 Data.asset(input.thumbnail)
 local implementation=assert(self:get(input.implementation,input.implementationVersion),"Unregistered game rule implementation")
 Data.array(input.formats,64)
 assert(#input.formats>0,"Select at least one supported format")
 local formats={}
 local individual=false
 for _,entry in input.formats do
  local shape=Formats.resolve(entry,implementation)
  assert(not shape.maxPlayers or not individual,"Choose one No Teams participant range")
  individual=individual or shape.maxPlayers~=nil
  local id=Formats.id(entry)
  assert(not formats[id],"Duplicate competition format")
  formats[id]=true
 end
 local selection=input.selection
 Data.keys(selection,{policy=true,worldIds=true,worldId=true})
 if selection.policy=="AnyCompatibleWorld" then
  assert(not selection.worldIds and not selection.worldId,"Automatic rotation does not have explicit assignments")
 elseif selection.policy=="AssignedWorldsOnly" then
  assert(not selection.worldId,"Assigned Worlds Only uses a list of world IDs")
  Data.ids(selection.worldIds,256)
 elseif selection.policy=="RequiredWorld" then
  assert(Data.id(selection.worldId) and not selection.worldIds,"Required World needs one world ID")
 else error("Unknown world selection policy",0) end
 for field,permission in {worldOverrides="worldOverride",privateOverrides="privateOverride"} do
  local ids=input[field]
  if ids~=nil then
   Data.ids(ids,64)
   for _,id in ids do
    local rule=implementation.rules[id]
    assert(rule and rule[permission],"Unsupported override permission: "..id)
   end
  end
 end
 local mode=Data.copy(input)
 assert(mode.teamRelationship==nil or table.find({"Hostile","Allied","Neutral"},mode.teamRelationship),"Invalid team relationship")
 assert(not implementation.hostileTeamsOnly or mode.teamRelationship==nil or mode.teamRelationship=="Hostile","This runtime requires hostile teams")
 Records.normalize(mode.competitiveRecords)
 Objectives.requirements(mode.objectiveRequirements or {})
 Goals.normalize(mode,implementation,authored)
 if individual then
  for _,goal in mode.goals or {} do
   assert(goal.kind~="ZoneEntryScoring" or (authored and goal.parameters.recipient=="Individual" and goal.parameters.enteringTeam=="AnyTeam"),
    "Zone entry points require an eligible team or individual recipient: "..goal.name)
   assert(goal.scope=="Everyone" or goal.scope=="EachParticipant","A No Teams format requires individual or collective goal scopes: "..goal.name)
  end
 end
 mode.rules=Rules.resolve(implementation.rules,input.rules,nil,self.resolveReference)
 for id,value in mode.rules do
  if not id:find("ObjectiveGroup",1,true) or value=="" then continue end
  local found=false
  for _,requirement in mode.objectiveRequirements or {} do
   if requirement.id==value and requirement.capability=="Destructible" then found=true;break end
  end
  assert(found,"Invalid value for "..id..": use a declared destructible objective requirement ID")
 end
 if mode.implementation=="team_deathmatch" and individual then assert(mode.rules.raceEnabled,"No Teams requires racing in this runtime") end
 Race.validate(mode)
 local runtime=self:runtime(mode.implementation,mode.implementationVersion)
 if runtime and runtime.validateRules then
  local valid,reason=runtime.validateRules(mode.rules)
  assert(valid,reason)
 end
 return mode
end

return Registry
