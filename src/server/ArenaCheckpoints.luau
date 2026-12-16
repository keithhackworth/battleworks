local Shared=game.ReplicatedStorage.Shared
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Checkpoints={}

local Objectives=require(Shared.ArenaObjectives)

function Checkpoints.key(marker)
 if marker.kind=="RaceCheckpoint" then return Objectives.checkpointKey(marker.id,marker.properties.checkpointGroup) end
 if marker.kind=="RaceFinish" then return marker.id end
end

function Checkpoints.location(settings,marker,id)
 local point,properties=marker.position,marker.properties
 local fields=Markers.types[marker.kind].fields
 return {id=id or marker.id,name=marker.name or marker.id,
  position={x=point[1],y=properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,point[1],point[3]),z=point[3]},
  heading=marker.heading,width=properties.width or fields.width and fields.width.default,
  depth=properties.depth or fields.depth and fields.depth.default or 4,
  height=properties.height or fields.height and fields.height.default or 12}
end

local function markerKeys(config)
 local keys={}
 for _,marker in Markers.list(config.world.document) do
  if not marker.modeId or marker.modeId==config.mode.id then
   keys[marker.id]=Checkpoints.key(marker)
  end
 end
 return keys
end

function Checkpoints.names(config)
 local keys=markerKeys(config)
 local names={}
 for _,marker in Markers.list(config.world.document) do
  local key=keys[marker.id]
  if key then names[key]=marker.properties.checkpointGroup or marker.name or Markers.label(marker) end
 end
 return names
end

function Checkpoints.routes(config)
 local keys=markerKeys(config)
 local routes={}
 if config.rules and config.rules.raceEnabled then
  local route={}
  for _,id in (config.objectives or {})[config.rules.raceRoute] or {} do table.insert(route,keys[id] or id) end
  routes[config.rules.raceRoute]=route
 end
 for _,goal in config.mode.goals or {} do
  if goal.kind~="ReachCheckpoints" then continue end
  for _,objective in goal.objectives or {} do
   local route={}
   for _,id in (config.objectives or {})[objective] or {} do table.insert(route,keys[id] or id) end
   routes[objective]=route
  end
 end
 return routes
end

function Checkpoints.compile(config)
 local keys=markerKeys(config)
 local active={}
 for _,route in Checkpoints.routes(config) do for _,key in route do active[key]=true end end
 if config.rules and config.rules.raceEnabled then
  for _,id in config.objectives[config.rules.raceFinish] or {} do active[id]=true end
 end
 local document=config.world.document
 local volumes={}
 for _,marker in Markers.list(document) do
  if keys[marker.id] and active[keys[marker.id]] then
   local settings=document.settings
   local ground=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
   local half=Markers.checkpointSize(marker)/2
   local heading=math.rad(marker.heading)
   table.insert(volumes,{id=marker.id,key=keys[marker.id],center=Vector3.new(marker.position[1],ground+half.Y,marker.position[3]),
    cosine=math.cos(heading),sine=math.sin(heading),half=half})
  end
 end
 return volumes
end

local function interval(volume,from,to,padding)
 local function localPoint(point)
  local p=point-volume.center
  if volume.right then return Vector3.new(p:Dot(volume.right),p:Dot(volume.up),p:Dot(volume.back)) end
  local c,s=volume.cosine,volume.sine
  return Vector3.new(c*p.X+s*p.Z,p.Y,c*p.Z-s*p.X)
 end
 local start=localPoint(from)
 local delta=localPoint(to)-start
 local first,last=0,1
 local inside=true
 for _,axis in {"X","Y","Z"} do
  local value,direction,edge=start[axis],delta[axis],volume.half[axis]+(padding or 0)
  if math.abs(value)>edge then inside=false end
  if math.abs(direction)<1e-8 then
   if math.abs(value)>edge then return nil end
  else
   local a,b=(-edge-value)/direction,(edge-value)/direction
   first=math.max(first,math.min(a,b))
   last=math.min(last,math.max(a,b))
   if first>last then return nil end
  end
 end
 return first,last,inside
end

function Checkpoints.contains(volume,point,padding)
 return interval(volume,point,point,padding)~=nil
end

function Checkpoints.entry(volume,from,to)
 local first,_,inside=interval(volume,from,to)
 return if inside then nil else first
end

function Checkpoints.exits(volumes,from,to)
 local result,seen={},{}
 for _,volume in volumes do
  local _,last,inside=interval(volume,from,to)
  local id=volume.key or volume.id
  if inside and last<1 and not seen[id] then
   local retained=false
   for _,other in volumes do
    if (other.key or other.id)==id and Checkpoints.contains(other,to,0) then retained=true;break end
   end
   if not retained then seen[id]=true;table.insert(result,id) end
  end
 end
 table.sort(result)
 return result
end

function Checkpoints.overlap(first,second)
 local function axes(volume)
  if volume.right then return {volume.right,volume.up,volume.back} end
  local c,s=volume.cosine,volume.sine
  return {Vector3.new(c,0,s),Vector3.new(0,1,0),Vector3.new(-s,0,c)}
 end
 local firstAxes,secondAxes=axes(first),axes(second)
 local delta=second.center-first.center
 local function extent(volume,basis,normal)
  return math.abs(normal:Dot(basis[1]))*volume.half.X
   +math.abs(normal:Dot(basis[2]))*volume.half.Y
   +math.abs(normal:Dot(basis[3]))*volume.half.Z
 end
 local function separates(axis)
  if axis.Magnitude<1e-7 then return false end
  local normal=axis.Unit
  return math.abs(delta:Dot(normal))>=extent(first,firstAxes,normal)+extent(second,secondAxes,normal)-1e-5
 end
 for _,axis in firstAxes do if separates(axis) then return false end end
 for _,axis in secondAxes do if separates(axis) then return false end end
 for _,a in firstAxes do
  for _,b in secondAxes do if separates(a:Cross(b)) then return false end end
 end
 return true
end

function Checkpoints.crossings(volumes,from,to)
 local hits={}
 for _,volume in volumes do
  local time=Checkpoints.entry(volume,from,to)
  if time then table.insert(hits,{id=volume.id,time=time}) end
 end
 table.sort(hits,function(a,b) return a.time<b.time or (a.time==b.time and a.id<b.id) end)
 return hits
end

function Checkpoints.contacts(volumes,from,to)
 local hits={}
 for _,volume in volumes do
  local first,last,inside=interval(volume,from,to)
  if first then table.insert(hits,{id=volume.key or volume.id,first=first,last=last,inside=inside}) end
 end
 table.sort(hits,function(a,b)return a.first<b.first or (a.first==b.first and a.id<b.id) end)
 local contacts={}
 local group
 for _,hit in hits do
  if not group or hit.first>group.last+1e-7 then
   group={first=hit.first,last=hit.last,inside=hit.inside,ids={hit.id}}
   table.insert(contacts,group)
  else
   group.last=math.max(group.last,hit.last)
   group.inside=group.inside or hit.inside
   if math.abs(hit.first-group.first)<1e-7 and not table.find(group.ids,hit.id) then table.insert(group.ids,hit.id) end
  end
 end
 local entered={}
 for _,contact in contacts do
  if not contact.inside then table.insert(entered,contact.ids) end
 end
 return entered
end

return Checkpoints
