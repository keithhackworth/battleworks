local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Rules=require(Shared.ArenaRules)
local Geometry=require(Shared.ArenaMarkerValidation)
local Markers=require(Shared.GameplayMarkers)
local Compatibility={}

local function checkRequirement(requirement,format,markers,issues)
 local counts={}
 local total=0
 for _,marker in markers do
  if (marker.kind==requirement.kind or (requirement.includeGroups and marker.kind=="TeamSpawnGroup")) and (not requirement.group or marker.group==requirement.group) then
   local capacity=marker.capacity or 1
   total+=1
   if (not requirement.perTeam or format.teams[marker.team]) and marker.team then counts[marker.team]=(counts[marker.team] or 0)+capacity end
  end
 end
 if requirement.count and total<requirement.count then
  table.insert(issues,"Requires "..requirement.count.." "..requirement.kind.." markers")
 end
 if requirement.perTeam then
  for team,size in format.teams do
   local minimum=if requirement.perTeam=="teamCapacity" then size else requirement.perTeam
   if (counts[team] or 0)<minimum then
    table.insert(issues,team.." needs "..minimum.." capacity for "..requirement.kind)
   end
  end
 end
end

function Compatibility.evaluate(registry,mode,worldId,world,formatId,options)
 options=options or {}
 local private=options.private==true or options.editorTest==true
 local selection=mode.selection
 local assigned=selection.worldId==worldId or (selection.worldIds and table.find(selection.worldIds,worldId)~=nil) or false
 local result={eligible=false,assigned=assigned,policyAllowed=options.editorTest==true or (private and selection.policy~="RequiredWorld") or selection.policy=="AnyCompatibleWorld" or assigned,issues={}}
 local function finish(status,reason)
  result.status=status
  if reason then table.insert(result.issues,reason) end
  return result
 end
 local impl=registry:get(mode.implementation,mode.implementationVersion)
 if not mode.enabled then return finish("disabled","Game mode is disabled") end
 if not impl then return finish("incompatible","Rule implementation is unavailable") end
 if private and not options.editorTest and selection.policy=="RequiredWorld" then return finish("incompatible","This mode requires its published world") end
 if not private and not options.authoring and (not world.metadata.enabled or not table.find(world.metadata.usages,"Arena")) then return finish("disabled","World is disabled for Arena") end
 local format=impl.formats[formatId]
 if not format or not table.find(mode.formats,formatId)
  or ((not private or #world.metadata.formats>0) and not table.find(world.metadata.formats,formatId)) then
  return finish("incompatible","Team format is not supported by both the game mode and world")
 end
 local ok,rules=pcall(Rules.resolve,impl.rules,mode.rules,world.metadata.modeRules[mode.id],registry.resolveReference,{
  worldPermissions=mode.worldOverrides,privatePermissions=mode.privateOverrides,privateRules=options.privateRules,
 })
 if not ok then return finish("missingConfiguration",tostring(rules):gsub("^.-:%d+:%s*","")) end
 local runtime=registry:runtime(mode.implementation,mode.implementationVersion)
 if runtime and runtime.validateRules then
  local valid,reason=runtime.validateRules(rules)
  if not valid then return finish("incompatible",reason) end
 end
 result.rules=rules
 local markers={}
 local authored=world.document.gameplay and world.document.gameplay.markers
 for _,marker in authored or world.metadata.markers do
  if not marker.modeId or marker.modeId==mode.id then table.insert(markers,marker) end
 end
 local objectiveAssets={}
 for _,objective in Markers.objectives(world.document,mode.id) do objectiveAssets[objective.objectId]=true end
 for _,requirements in {impl.requirements or {},format.requirements or {}} do
  for _,capability in requirements.capabilities or {} do
   if not table.find(world.metadata.capabilities,capability) then table.insert(result.issues,"Missing world capability: "..capability) end
  end
  for _,requirement in requirements.markers or {} do
   checkRequirement(requirement,format,markers,result.issues)
   if requirement.ordered then
    local groups={}
    for _,marker in markers do if marker.kind==requirement.kind and marker.group then groups[marker.group]=true end end
    for group in groups do
     local valid,reason=Geometry.course(markers,group)
     if not valid then table.insert(result.issues,reason) end
    end
   end
  end
  for _,requirement in requirements.assets or {} do
   local count=0
   for _,object in world.document.objects do
    if object.type==requirement.type and (not requirement.objective or objectiveAssets[object.id]) and (requirement.destructible==nil or object.destructible==requirement.destructible) then count+=1 end
   end
   if count<requirement.count then table.insert(result.issues,"Requires "..requirement.count.." assets of type "..requirement.type) end
  end
 end
 if #result.issues>0 then return finish("missingConfiguration") end
 if impl.validateTeamSpawns then
  local allowed={}
  for _,marker in markers do
   if marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" then
    if format.teams[marker.team] then table.insert(allowed,marker)
    else table.insert(result.issues,marker.id..": use a team declared by this format") end
   end
  end
  if #result.issues==0 then
   local valid,reason=Geometry.teamSpawns(world.document,allowed,impl.spawnVehicles and impl.spawnVehicles(formatId),world.bodies)
   if not valid then table.insert(result.issues,reason) end
  end
  if #result.issues>0 then return finish("incompatible") end
 end
 if impl.validateWorld then
  local checked,valid,reason=pcall(impl.validateWorld,Data.copy(world.document),Data.copy(markers),Data.copy(format),Data.copy(rules))
  if not checked then return finish("incompatible","Registered world validator failed") end
  if valid~=true then return finish("incompatible",type(reason)=="string" and reason or "World validation failed") end
 end
 if not result.policyAllowed then return finish("compatible","This world is outside the game mode's world selection policy") end
 result.eligible=true
 return finish(if assigned then "assigned" else "automatic")
end

return Compatibility
