local Shared=game.ReplicatedStorage.Shared
local Formats=require(Shared.ArenaFormats)
local Data=require(Shared.ArenaData)
local Rules=require(Shared.ArenaRules)
local Objectives=require(Shared.ArenaObjectives)
local Geometry=require(Shared.ArenaMarkerValidation)
local Markers=require(Shared.GameplayMarkers)
local Zones=require(script.Parent.ArenaScoringZones)
local Checkpoints=require(script.Parent.ArenaCheckpoints)
local Race=require(script.Parent.ArenaRace)
local Host=require(script.Parent.ArenaEditorHost)
local Height=require(Shared.WorldHeightfield)
local Compatibility={}

local function checkOccupancy(goal,format,targets,volumes,issues,diagnostics)
 local params=goal.parameters
 local ids,seen={},{}
 for _,id in goal.objectives do
  for _,marker in targets[id] or {} do
   if not seen[marker] then seen[marker]=true;table.insert(ids,marker) end
  end
 end
 local teams=format.teamOrder or {}
 if not format.teamOrder then
  for id in format.teams or {} do table.insert(teams,id) end
  table.sort(teams)
 end
 local requested=if params.eligibleTeam=="TeamA" then 1 elseif params.eligibleTeam=="TeamB" then 2 else nil
 local scope=if goal.scope=="TeamA" then 1 elseif goal.scope=="TeamB" then 2 else nil
 local capacity=format.maxPlayers or 0
 if requested or scope then
  capacity=if (requested and scope and requested~=scope) or not teams[requested or scope] then 0 else format.teams[teams[requested or scope]]
 elseif not format.maxPlayers then
  for _,id in teams do capacity+=format.teams[id] end
 end
 if goal.scope=="EachTeam" then
  for _,id in teams do capacity=math.min(capacity,format.teams[id]) end
  if requested and #teams>1 then capacity=0 end
 elseif goal.scope=="EachParticipant" then capacity=math.min(1,capacity) end
 local minimum=if params.condition=="Any" then 1 elseif params.condition=="DistinctZones" then math.max(params.minimum,#ids) else params.minimum
 if capacity<minimum then
  table.insert(issues,goal.name..": needs "..minimum.." eligible participants in this format")
  table.insert(diagnostics,{code="occupancyCapacity",goal=goal.id,current=capacity,required=minimum})
 end
 if params.condition=="DistinctZones" then
  for index,id in ids do
   for other=index+1,#ids do
    if volumes[id] and volumes[ids[other]] and Checkpoints.overlap(volumes[id],volumes[ids[other]]) then
     table.insert(issues,goal.name..": separate overlapping occupancy markers "..id.." and "..ids[other])
     table.insert(diagnostics,{code="overlap",entity=id,other=ids[other]})
    end
   end
  end
 end
end

local function checkRequirement(requirement,format,markers,issues)
 local counts={}
 local total=0
 for _,marker in markers do
  if (marker.kind==requirement.kind or (requirement.includeGroups and marker.kind=="TeamSpawnGroup")
   or (requirement.kind=="TeamSpawn" and marker.kind=="SpecificTankStart" and marker.team~=nil)) and (not requirement.group or marker.group==requirement.group) then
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
 local result={eligible=false,playable=false,assigned=assigned,policyAllowed=options.editorTest==true or (private and selection.policy~="RequiredWorld") or selection.policy=="AnyCompatibleWorld" or assigned,issues={},diagnostics={}}
 local function diagnose(detail)
  if detail then table.insert(result.diagnostics,detail) end
 end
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
 local format=Formats.find(mode,formatId,impl)
 if not format
  or ((not private or #world.metadata.formats>0) and not table.find(world.metadata.formats,formatId)) then
  return finish("incompatible","Team format is not supported by both the game mode and world")
 end
 local contactSources=table.clone(world.document.objects)
 for _,marker in Markers.list(world.document) do
  if marker.kind=="ScoringZone" and (not marker.modeId or marker.modeId==mode.id) then table.insert(contactSources,marker) end
 end
 for _,object in contactSources do
  local contact=object.contactEffects
  if contact and (contact.points or 0)>0 and not (format.teams and format.teams[contact.scoreTeam]) then
   diagnose({code="contactTeam",entity=object.id,current=contact.scoreTeam})
   return finish("incompatible","Contact Effects on "..(object.name or object.id).." require a scoring team in this format")
  end
 end
 if options.authored and next(options.privateRules or {}) then
  return finish("incompatible","Change the rules in World Editor before testing or publishing this game.")
 end
 local worldRules,permissions
 if not options.authored then
  worldRules=world.metadata.modeRules[mode.id]
  permissions={worldPermissions=mode.worldOverrides,privatePermissions=mode.privateOverrides,privateRules=options.privateRules}
 end
 local ok,rules=pcall(Rules.resolve,impl.rules,mode.rules,worldRules,registry.resolveReference,permissions)
 if not ok then return finish("missingConfiguration",tostring(rules):gsub("^.-:%d+:%s*","")) end
 local runtime=registry:runtime(mode.implementation,mode.implementationVersion)
 if runtime and runtime.validateRules then
  local valid,reason=runtime.validateRules(rules)
  if not valid then return finish("incompatible",reason) end
 end
 result.rules=rules
 result.objectives=Objectives.validate(mode.objectiveRequirements or {},(world.metadata.objectiveBindings or {})[mode.id] or {},
  Objectives.candidates(world.document,mode.id),result.issues)
 local volumes
 local teamCount=0
 for _ in format.teams or {} do teamCount+=1 end
 for _,goal in mode.goals or {} do
  local params=goal.parameters or {}
  if (goal.scope=="TeamA" and teamCount<1) or (goal.scope=="TeamB" and teamCount<2) or (goal.scope=="EachTeam" and teamCount==0 and goal.kind~="DestructionPoints") then
   table.insert(result.issues,goal.name..": assigned team is unavailable in this format")
  end
  if goal.kind=="ZoneEntryScoring" and ((teamCount==0 and (params.recipient~="Individual" or params.enteringTeam~="AnyTeam"))
   or (teamCount<2 and (params.recipient=="TeamB" or params.recipient=="OpposingTeam" or params.enteringTeam=="TeamB"))) then
   table.insert(result.issues,goal.name..": zone entry team or recipient is unavailable in this format")
  elseif goal.kind=="ZoneOccupancy" then
   volumes=volumes or Zones.volumes({mode=mode,world=world},{OccupancyZone=true,RaceCheckpoint=true})
   checkOccupancy(goal,format,result.objectives,volumes,result.issues,result.diagnostics)
  end
  if goal.kind=="DestroyTargets" and params.condition=="Count" then
   local seen,total={},0
   for _,id in goal.objectives do
    for _,target in result.objectives[id] or {} do if not seen[target] then seen[target]=true;total+=1 end end
   end
   if total<params.count then
    table.insert(result.issues,goal.name..": insufficient distinct destruction targets")
    diagnose({code="assetCount",goal=goal.id,current=total,required=params.count})
   end
  end
  if goal.kind~="ReachCheckpoints" then continue end
  if params.points and params.points>0 and params.attribution=="Team" and format.maxPlayers then
   table.insert(result.issues,goal.name..": team-only checkpoint points require a team format")
  end
  for _,id in goal.objectives do
   local targets=result.objectives[id]
   if not targets then continue end
   if #targets<2 and Objectives.checkpointRepetition(params)~="Single" then
    table.insert(result.issues,goal.name..": bind at least two distinct checkpoints per repeatable route")
    local requirement
    for _,item in mode.objectiveRequirements do if item.id==id then requirement=item;break end end
    local available,seen=0,{}
    for target,candidate in Objectives.candidates(world.document,mode.id) do
     local stage=Objectives.checkpointKey(target,candidate.checkpointGroup)
     if candidate.capability=="Checkpoint" and not seen[stage] then available+=1;seen[stage]=true end
    end
    diagnose({code="bindingCount",requirement=requirement,current=#targets,required=2,available=available})
   end
   volumes=volumes or Zones.volumes({mode=mode,world=world},{OccupancyZone=true,RaceCheckpoint=true})
   for index=2,#targets do
    local previous,current=volumes[targets[index-1]],volumes[targets[index]]
    if previous and current and Checkpoints.overlap(previous,current) then
     table.insert(result.issues,goal.name..": separate overlapping consecutive checkpoints "..previous.id.." and "..current.id)
     diagnose({code="overlap",entity=current.id,other=previous.id})
    end
   end
   for _,value in params do
    if value=="ResetTo" and params.resetCheckpoint>#targets then
     table.insert(result.issues,goal.name..": reset checkpoint is outside the bound route")
     diagnose({code="resetCheckpoint",goal=goal.id,current=params.resetCheckpoint,required=#targets})
     break
    end
   end
  end
 end
 if rules.raceEnabled then
  local deploymentCount=format.maxPlayers
  if options.editorTest and deploymentCount and not options.fillRaceGrid then
   deploymentCount=math.clamp(options.racePlayers or format.minPlayers,format.minPlayers,format.maxPlayers)
  end
  result.raceDeploymentCount=deploymentCount
  local valid,reason=pcall(Race.validate,{rules=rules,objectiveRequirements=mode.objectiveRequirements,formats=mode.formats})
  if not valid then table.insert(result.issues,tostring(reason):gsub("^.-:%d+:%s*","")) end
  local route=result.objectives[rules.raceRoute] or {}
  local entrants=format.maxPlayers or 0
  for _,capacity in format.teams or {} do entrants+=capacity end
  if entrants*rules.raceLaps*rules.raceAttempts*(#route+1)>4096 then
   table.insert(result.issues,"Reduce the number of gates, laps, attempts, or entrants to fit the race timing history")
   diagnose({code="raceLimit"})
  end
  local finish=result.objectives[rules.raceFinish] or {}
  if #route<1 or #finish~=1 then table.insert(result.issues,"Bind the ordered race route and one finish line")
  else
   local config={mode=mode,rules=rules,world=world,objectives=result.objectives}
   local volumes=Checkpoints.compile(config)
   for i,a in volumes do
    for j=i+1,#volumes do
     local b=volumes[j]
     if a.key~=b.key and Checkpoints.overlap(a,b) then
      table.insert(result.issues,"Separate overlapping race markers "..a.id.." and "..b.id)
      diagnose({code="overlap",entity=b.id,other=a.id})
     end
    end
   end
   local recoveries={}
   local counts=table.clone(format.teams)
   counts[false]=deploymentCount
   local grid=Markers.raceGrid(world.document,mode.id,counts)
   local positions=Host.racePositions(world.document,grid)
   for team,slots in grid do
    for index,slot in slots do
     local pose=positions[team][index]
     for _,volume in volumes do
      if Checkpoints.contains(volume,Vector3.new(pose.x,pose.y+.5,pose.z),0) then
       table.insert(result.issues,slot.marker.id..": starting grid overlaps "..volume.id)
       diagnose({code="overlap",entity=slot.marker.id,other=volume.id,slot=slot.slot})
      end
     end
    end
   end
   local stages=Checkpoints.routes(config)[rules.raceRoute]
   for _,marker in Markers.list(world.document) do
    if marker.modeId and marker.modeId~=mode.id then continue end
    if marker.kind=="RaceRecovery" then
     local checkpoint=marker.properties.checkpointId
     local volume
     for _,candidate in volumes do if candidate.id==checkpoint then volume=candidate;break end end
     local x,z=marker.position[1],marker.position[3]
     local delta=volume and Vector3.new(x-volume.center.X,0,z-volume.center.Z)
     if not volume or not table.find(stages,volume.key) or recoveries[volume.key] or delta.Magnitude>Markers.raceRecoveryDistance
      or delta.X*volume.sine-delta.Z*volume.cosine>=0 then
      table.insert(result.issues,marker.id..": recovery must be near and behind a unique bound checkpoint")
      diagnose({code="recovery",entity=marker.id,other=volume and volume.id,required=Markers.raceRecoveryDistance,
       key=if not volume or not table.find(stages,volume.key) then "checkpoint" elseif recoveries[volume.key] then "duplicate" else "position"})
     else
      recoveries[volume.key]=true
      local safe,issue,detail=Geometry.teamSpawns(world.document,{marker},impl.spawnVehicles and impl.spawnVehicles(formatId),world.bodies)
      if not safe then table.insert(result.issues,issue);diagnose(detail) end
     end
    end
   end
  end
  local safe,issue,detail=Host.checkDeployment(world,mode.id,format.teams,nil,deploymentCount,rules)
  if not safe then table.insert(result.issues,issue);diagnose(detail) end
 end
 local markers={}
 local authored=world.document.gameplay and world.document.gameplay.markers
 for _,marker in authored or world.metadata.markers do
  if not marker.modeId or marker.modeId==mode.id then table.insert(markers,marker) end
 end
 local objectiveAssets={}
 for _,objective in Markers.objectives(world.document,mode.id) do objectiveAssets[objective.objectId]=true end
 for _,requirements in {if rules.raceEnabled then {} else impl.requirements or {},format.requirements or {}} do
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
 if format.maxPlayers and not rules.raceEnabled then
  local individual={}
  for _,marker in markers do if marker.kind=="IndividualSpawn" then table.insert(individual,marker) end end
  local specific=0
  for _,marker in markers do if marker.kind=="SpecificTankStart" and not marker.team then specific+=1 end end
  if #individual+specific<format.maxPlayers then return finish("missingConfiguration","Add "..format.maxPlayers.." individual spawn positions") end
  local valid,reason,detail=Geometry.teamSpawns(world.document,individual,impl.spawnVehicles and impl.spawnVehicles(formatId),world.bodies)
  if not valid then diagnose(detail);return finish("incompatible",reason) end
 end
 if impl.validateTeamSpawns and not format.maxPlayers and not rules.raceEnabled then
  local allowed={}
  for _,marker in markers do
   if marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" then
    if format.teams[marker.team] then table.insert(allowed,marker)
    else
      table.insert(result.issues,marker.id..": use a team declared by this format")
      diagnose({code="team",entity=marker.id,current=marker.team})
     end
   end
  end
  if #result.issues==0 then
   local valid,reason,detail=Geometry.teamSpawns(world.document,allowed,impl.spawnVehicles and impl.spawnVehicles(formatId),world.bodies)
   if not valid then table.insert(result.issues,reason);diagnose(detail) end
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
 result.playable=runtime~=nil
 return finish(if assigned then "assigned" else "automatic")
end

return Compatibility
