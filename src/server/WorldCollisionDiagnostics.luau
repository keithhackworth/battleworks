local Diagnostics={}
local Prefix="[BattleWorks world collision]"

local function countMap(values)
 local count=0
 for _ in values or {} do count+=1 end
 return count
end

local function sorted(values)
 local result=table.clone(values or {})
 table.sort(result)
 return result
end

local function sample(values,limit)
 local ordered=sorted(values)
 local shown={}
 for index=1,math.min(#ordered,limit) do table.insert(shown,ordered[index]) end
 local suffix=if #ordered>limit then string.format(", +%d more",#ordered-limit) else ""
 return table.concat(shown,", ")..suffix
end

local function bodyPath(spec,record)
 if not record then
  return "PlayerWorldDocument.validate>ModelPlacement.placeMany>WorldObjects:add/"
   ..(if spec.terrainSettings then "no-collision/terrain-following-shape" else "no-collision/no-interaction")
 end
 local fit=spec.interaction and spec.interaction.fit
 if fit=="faces" then return "PlayerWorldDocument.validate>ModelPlacement.placeMany>WorldObjects:add>WorldObjectGeometry.faces>VehicleContacts.polygon" end
 if fit=="mesh" then return "PlayerWorldDocument.validate>ModelPlacement.placeMany>WorldObjects:add>MeshCollisionFit>VehicleContacts.box" end
 return "PlayerWorldDocument.validate>ModelPlacement.placeMany>WorldObjects:add>VehicleContacts.box"
end

local function groupKey(scope,objectType,assetId,assetSource,path)
 return table.concat({scope,objectType,assetId,assetSource,path},"\31")
end

local function sortByCount(values)
 table.sort(values,function(a,b)
  if a.bodies~=b.bodies then return a.bodies>b.bodies end
  local left=a.id or table.concat({a.scope,a.objectType,a.assetId,a.assetSource,a.path},"/")
  local right=b.id or table.concat({b.scope,b.objectType,b.assetId,b.assetSource,b.path},"/")
  return left<right
 end)
end

function Diagnostics.collect(context,specs,worldObjects)
 context=context or {}
 specs=specs or {}
 local report={
  worldId=context.worldId or "unknown",worldName=context.worldName or "unknown",
  worldRevision=context.worldRevision,gameId=context.gameId or "unknown",
  gameName=context.gameName or "unknown",gameRevision=context.gameRevision,
  globalObjectCount=context.globalObjectCount or 0,
  gameObjectAdditionIds=context.gameObjectAdditionIds or {},
  gameObjectOverrideIds=context.gameObjectOverrideIds or {},
  gameObjectExclusionIds=context.gameObjectExclusionIds or {},
  resolvedObjectCount=context.resolvedObjectCount or #specs,
  markerCount=context.markerCount or 0,objectiveCount=context.objectiveCount or 0,
  generatedBodies=0,liveCollisionBodies=0,solidBodies=0,nonSolidBodies=0,
  destroyedSolidBodies=0,staticBodies=0,movingBodies=0,destructibleBodies=0,
  uniqueBodyIds=0,duplicateBodyIds=0,missingBodyIds=0,
  liveUniqueBodyIds=0,liveDuplicateBodyIds=0,
  solidObjects=0,nonSolidObjects=0,staticObjects=0,movingObjects=0,destructibleObjects=0,
  terrainFollowingShapes=0,terrainFollowingShapeBodies=0,
  generatedTerrainBodies=0,paintGeometryBodies=0,
  objectiveVisualizationBodies=0,gameplayMarkerBodies=0,
  bodyHistogram={},bodyRanges={zero=0,one=0,twoToNine=0,tenToNinetyNine=0,hundredPlus=0},
  objects={},groups={},groupRows={},duplicateIds={},liveDuplicateIds={},
 }
 local generatedIds,liveIds={},{}
 local gameAdditions=report.gameObjectAdditionIds
 local allRecords=worldObjects.records or {}
 local activeBodies=worldObjects:obstacles()
 report.liveCollisionBodies=#activeBodies

 for _,spec in specs do
  local record=allRecords[spec.id]
  local bodies=record and record.bodies or {}
  local generatedCount=#bodies
  local active=record~=nil and record.solid and not record.destroyed
  local liveCount=if active then generatedCount else 0
  local scope=if gameAdditions[spec.id] then "game-addition"
   elseif report.gameObjectOverrideIds[spec.id] then "Global/game-override" else "Global"
  local objectType=spec.objectType or (if spec.shape then "DrawnShape" else "Asset")
  local assetId=spec.assetId or "none"
  local assetSource=spec.assetSource or spec.source or "unknown"
  local path=bodyPath(spec,record)
  local row={id=spec.id,bodies=liveCount,generatedBodies=generatedCount,scope=scope,
   objectType=objectType,assetId=assetId,assetPath=spec.assetPath or spec.asset or "none",
   assetSource=assetSource,registrationPath=path}
  table.insert(report.objects,row)
  report.bodyHistogram[liveCount]=(report.bodyHistogram[liveCount] or 0)+1
  local range=if liveCount==0 then "zero" elseif liveCount==1 then "one"
   elseif liveCount<10 then "twoToNine" elseif liveCount<100 then "tenToNinetyNine" else "hundredPlus"
  report.bodyRanges[range]+=1

  if spec.terrainSettings then report.terrainFollowingShapes+=1 end
  if record then
   if record.solid then
    report.solidObjects+=1
    report.solidBodies+=generatedCount
    if record.destroyed then report.destroyedSolidBodies+=generatedCount end
   else
    report.nonSolidObjects+=1
    report.nonSolidBodies+=generatedCount
   end
   if record.motion then
    report.movingObjects+=1
    report.movingBodies+=generatedCount
   else
    report.staticObjects+=1
    report.staticBodies+=generatedCount
   end
   if record.destructible then report.destructibleObjects+=1;report.destructibleBodies+=generatedCount end
  end

  if liveCount>0 then
   local key=groupKey(scope,objectType,assetId,assetSource,path)
   local group=report.groups[key]
   if not group then
    group={bodies=0,objects=0,ids={},scope=scope,objectType=objectType,
     assetId=assetId,assetSource=assetSource,path=path}
    report.groups[key]=group
   end
   group.bodies+=liveCount
   group.objects+=1
   if #group.ids<3 then table.insert(group.ids,spec.id) end
  end

  for _,body in bodies do
   report.generatedBodies+=1
   if body.id==nil then
    report.missingBodyIds+=1
   else
    generatedIds[body.id]=(generatedIds[body.id] or 0)+1
   end
   if active then
    if body.id~=nil then liveIds[body.id]=(liveIds[body.id] or 0)+1 end
    if spec.terrainSettings then report.terrainFollowingShapeBodies+=1 end
   end
  end
 end

 for id,count in generatedIds do
  report.uniqueBodyIds+=1
  if count>1 then
   report.duplicateBodyIds+=count-1
   table.insert(report.duplicateIds,id)
  end
 end
 for id,count in liveIds do
  report.liveUniqueBodyIds+=1
  if count>1 then
   report.liveDuplicateBodyIds+=count-1
   table.insert(report.liveDuplicateIds,id)
  end
 end

 local groups={}
 for key,value in report.groups do
  table.insert(groups,{bodies=value.bodies,objects=value.objects,ids=value.ids,scope=value.scope,
   objectType=value.objectType,assetId=value.assetId,assetSource=value.assetSource,path=value.path})
 end
 sortByCount(groups)
 report.groupRows=groups
 report.topGroups={}
 for index=1,math.min(#groups,12) do table.insert(report.topGroups,groups[index]) end
 sortByCount(report.objects)
 report.topObjects={}
 for index=1,math.min(#report.objects,12) do
  if report.objects[index].bodies>0 then table.insert(report.topObjects,report.objects[index]) end
 end
 table.sort(report.duplicateIds)
 table.sort(report.liveDuplicateIds)
 return report
end

function Diagnostics.lines(report)
 local additionIds,overrideIds={},{}
 for id in report.gameObjectAdditionIds do table.insert(additionIds,id) end
 for id in report.gameObjectOverrideIds do table.insert(overrideIds,id) end
 local exclusions=report.gameObjectExclusionIds
 return {
  string.format("%s world id=%s name=%s revision=%s | game id=%s name=%s revision=%s",
   Prefix,report.worldId,report.worldName,tostring(report.worldRevision or "unknown"),
   report.gameId,report.gameName,tostring(report.gameRevision or "unknown")),
  string.format("%s objects Global=%d game-additions=%d [%s] Global-overrides=%d [%s] game-exclusions=%d [%s] resolved=%d | markers=%d objectives=%d",
   Prefix,report.globalObjectCount,countMap(report.gameObjectAdditionIds),sample(additionIds,10),
   countMap(report.gameObjectOverrideIds),sample(overrideIds,10),
   #exclusions,sample(exclusions,10),report.resolvedObjectCount,report.markerCount,report.objectiveCount),
  string.format("%s WorldObjects:obstacles live-collision=%d generated=%d solid=%d non-solid=%d destroyed-solid=%d static=%d moving=%d destructible=%d | body IDs unique=%d duplicate=%d missing=%d; live unique=%d duplicate=%d [%s]",
   Prefix,report.liveCollisionBodies,report.generatedBodies,report.solidBodies,report.nonSolidBodies,
   report.destroyedSolidBodies,report.staticBodies,report.movingBodies,report.destructibleBodies,
   report.uniqueBodyIds,report.duplicateBodyIds,report.missingBodyIds,report.liveUniqueBodyIds,
   report.liveDuplicateBodyIds,sample(report.liveDuplicateIds,10)),
  string.format("%s objects solid=%d non-solid=%d static=%d moving=%d destructible=%d | runtime collision bodies from generated terrain=%d paint=%d objective-visualization=%d gameplay-marker=%d | terrain-following shapes=%d bodies=%d",
   Prefix,report.solidObjects,report.nonSolidObjects,report.staticObjects,report.movingObjects,
   report.destructibleObjects,report.generatedTerrainBodies,report.paintGeometryBodies,
   report.objectiveVisualizationBodies,report.gameplayMarkerBodies,
   report.terrainFollowingShapes,report.terrainFollowingShapeBodies),
  string.format("%s per-authored-object live bodies: 0=%d 1=%d 2-9=%d 10-99=%d 100+=%d | aggregate groups=%d showing=%d omitted=%d",
   Prefix,report.bodyRanges.zero,report.bodyRanges.one,report.bodyRanges.twoToNine,
   report.bodyRanges.tenToNinetyNine,report.bodyRanges.hundredPlus,#report.groupRows,
   #report.topGroups,math.max(0,#report.groupRows-#report.topGroups)),
 }
end

function Diagnostics.report(context,specs,worldObjects)
 local result=Diagnostics.collect(context,specs,worldObjects)
 local lines=Diagnostics.lines(result)
 for _,line in lines do print(line) end
 for _,group in result.topGroups do
  print(string.format("%s group source=%s type=%s asset=%s assetSource=%s path=%s bodies=%d objects=%d ids=[%s]",
   Prefix,group.scope,group.objectType,group.assetId,group.assetSource,group.path,
   group.bodies,group.objects,sample(group.ids,3)))
 end
 for _,object in result.topObjects do
  print(string.format("%s object id=%s source=%s type=%s asset=%s path=%s bodies=%d generated=%d",
   Prefix,object.id,object.scope,object.objectType,object.assetId,object.registrationPath,
   object.bodies,object.generatedBodies))
 end
 if result.duplicateIds[1] then
  print(string.format("%s duplicate body IDs [%s]",Prefix,sample(result.duplicateIds,10)))
 end
 return result
end

return Diagnostics
