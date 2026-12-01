local Shared=game.ReplicatedStorage.Shared
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Checkpoints={}

function Checkpoints.compile(config)
 local active={}
 for _,goal in config.mode.goals or {} do
  if goal.kind~="ReachCheckpoints" then continue end
  for _,objective in goal.objectives or {} do
   for _,id in (config.objectives or {})[objective] or {} do active[id]=true end
  end
 end
 local document=config.world.document
 local volumes={}
 for _,marker in Markers.list(document) do
  if active[marker.id] and marker.kind=="RaceCheckpoint" then
   local settings=document.settings
   local ground=Height.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
   local half=Markers.checkpointSize(marker)/2
   local heading=math.rad(marker.heading)
   table.insert(volumes,{id=marker.id,center=Vector3.new(marker.position[1],ground+half.Y,marker.position[3]),
    cosine=math.cos(heading),sine=math.sin(heading),half=half})
  end
 end
 return volumes
end

local function interval(volume,from,to)
 local function localPoint(point)
  local p=point-volume.center
  local c,s=volume.cosine,volume.sine
  return Vector3.new(c*p.X+s*p.Z,p.Y,c*p.Z-s*p.X)
 end
 local start=localPoint(from)
 local delta=localPoint(to)-start
 local first,last=0,1
 local inside=true
 for _,axis in {"X","Y","Z"} do
  local value,direction,edge=start[axis],delta[axis],volume.half[axis]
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

function Checkpoints.entry(volume,from,to)
 local first,_,inside=interval(volume,from,to)
 return if inside then nil else first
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
  if first then table.insert(hits,{id=volume.id,first=first,last=last,inside=inside}) end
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
   if math.abs(hit.first-group.first)<1e-7 then table.insert(group.ids,hit.id) end
  end
 end
 local entered={}
 for _,contact in contacts do
  if not contact.inside then table.insert(entered,contact.ids) end
 end
 return entered
end

return Checkpoints
