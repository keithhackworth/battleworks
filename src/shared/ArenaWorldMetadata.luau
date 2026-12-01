local Data=require(script.Parent.ArenaData)
local Objectives=require(script.Parent.ArenaObjectives)
local World={}

function World.normalize(input,document)
 if input==nil then
  return {schemaVersion=1,enabled=false,usages={},formats={},capabilities={},markers={},modeRules={}}
 end
 Data.keys(input,{schemaVersion=true,enabled=true,usages=true,formats=true,capabilities=true,markers=true,modeRules=true,thumbnail=true,description=true,objectiveBindings=true})
 assert(input.schemaVersion==1 and type(input.enabled)=="boolean","Unknown Arena world metadata schema")
 local usages=Data.ids(input.usages,24)
 local formats=Data.ids(input.formats,64)
 Data.ids(input.capabilities,64)
 Data.asset(input.thumbnail)
 if input.description~=nil then Data.text(input.description,1000,false) end
 assert(not input.enabled or (usages.Arena and next(formats)~=nil),"Enabled Arena worlds need Arena usage and a supported format")
 Data.array(input.markers,512)
 local objectIds={}
 for _,object in document.objects do objectIds[object.id]=true end
 local ids={}
 for _,marker in input.markers do
  Data.keys(marker,{id=true,kind=true,team=true,group=true,modeId=true,capacity=true,position=true,heading=true,objectId=true,properties=true})
  assert(Data.id(marker.id) and not ids[marker.id] and Data.id(marker.kind),"Invalid or duplicate Arena marker")
  ids[marker.id]=true
  for _,key in {"team","group","modeId"} do assert(marker[key]==nil or Data.id(marker[key]),"Invalid marker "..key) end
  local capacity=if marker.capacity==nil then 1 else marker.capacity
  assert(Data.finite(capacity) and capacity%1==0 and capacity>=1 and capacity<=1024,"Invalid marker capacity")
  if marker.objectId~=nil then assert(type(marker.objectId)=="string" and objectIds[marker.objectId],"Marker references a missing world object") end
  assert(marker.position~=nil or marker.objectId~=nil,"Marker needs a position or world object")
  if marker.position~=nil then
   Data.array(marker.position,3)
   assert(#marker.position==3,"Invalid marker position")
   for _,axis in marker.position do assert(Data.finite(axis),"Invalid marker coordinate") end
   assert(math.abs(marker.position[1])<=document.settings.width/2 and math.abs(marker.position[3])<=document.settings.depth/2,"Marker is outside the world")
  end
  assert(marker.heading==nil or Data.finite(marker.heading),"Invalid marker heading")
  if marker.properties~=nil then
   assert(type(marker.properties)=="table","Expected marker properties")
   local count=0
   for key,value in marker.properties do
    count+=1
    assert(count<=32 and Data.id(key) and (type(value)=="boolean" or Data.finite(value) or (type(value)=="string" and #value<=256)),"Invalid marker property")
   end
  end
 end
 assert(type(input.modeRules)=="table","Expected world rule overrides")
 local modes=0
 for mode,overrides in input.modeRules do
  modes+=1
  assert(modes<=64 and Data.id(mode) and type(overrides)=="table","Invalid world rule override")
  local count=0
  for id,value in overrides do
   count+=1
   assert(count<=64 and Data.id(id) and (type(value)=="boolean" or Data.finite(value) or Data.reference(value)),"Invalid world rule override value")
  end
 end
 if input.objectiveBindings then Objectives.bindings(input.objectiveBindings) end
 return Data.copy(input)
end

return World
