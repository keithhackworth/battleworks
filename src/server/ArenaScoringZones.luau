local Shared=game.ReplicatedStorage.Shared
local Markers=require(Shared.GameplayMarkers)
local Geometry=require(Shared.WorldObjectGeometry)
local Height=require(Shared.WorldHeightfield)
local Volumes=require(script.Parent.ArenaCheckpoints)
local ZoneGeometry=require(Shared.GameplayZoneGeometry)
local Zones={}

function Zones.volumes(config,kinds)
 local document=config.world.document
 local settings=document.settings
 local byId={}
 for _,marker in Markers.list(document) do
  if not kinds[marker.kind] or (marker.modeId and marker.modeId~=config.mode.id) then continue end
  if Markers.isArenaZone(marker) then
   local volume=ZoneGeometry.volume(marker,settings)
   volume.contactEffects=marker.contactEffects
   byId[marker.id]=volume
   continue
  end
  local ground=marker.properties.elevation or Height.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
  local checkpoint=marker.kind=="RaceCheckpoint"
  local half=(if checkpoint then Markers.checkpointSize(marker) else Markers.scoringZoneSize(marker))/2
  local right,up,back=Geometry.axes(Markers.zoneRotation(marker))
  byId[marker.id]={id=marker.id,center=if checkpoint then Vector3.new(marker.position[1],ground+half.Y,marker.position[3])
   else Markers.scoringZoneCenter(marker,ground),right=right,up=up,back=back,half=half}
 end
 return byId
end

function Zones.compile(config)
 local byId=Zones.volumes(config,{ScoringZone=true})
 local groups={}
 for _,goal in config.mode.goals or {} do
  if goal.kind~="ZoneEntryScoring" then continue end
  local group={id=goal.id,volumes={},delay=goal.parameters.outsideTime or 0}
  local seen={}
  for _,objective in goal.objectives do
   for _,id in (config.objectives or {})[objective] or {} do
    if byId[id] and not seen[id] then
     seen[id]=true
     table.insert(group.volumes,byId[id])
    end
   end
  end
  table.insert(groups,group)
 end
 if config.rules and config.rules.raceEnabled and config.rules.raceFailureZone~="" then
  local volumes={}
  for _,id in config.objectives[config.rules.raceFailureZone] or {} do if byId[id] then table.insert(volumes,byId[id]) end end
  table.insert(groups,{id="race_failure",volumes=volumes,delay=.5})
 end
 return groups
end

local function inside(group,point,padding,metrics)
 for _,volume in group.volumes do
  if metrics then metrics.scoringZoneQueries+=1 end
  if Volumes.contains(volume,point,padding) then return true end
 end
 return false
end

-- Each goal treats its bound volumes as one zone. After entry, a tank must
-- clear a one-stud margin before its outside timer can begin.
function Zones.sample(group,state,from,to,now,metrics)
 if state.armed==nil then state.armed=not inside(group,from,0,metrics) end
 local previous=state.sampleTime or now
 state.sampleTime=now
 local entry,enteredVolume
 if (state.armed or state.outsideSince) and not inside(group,from,0,metrics) then
  for _,volume in group.volumes do
   if metrics then metrics.scoringZoneQueries+=1 end
   local fraction=Volumes.entry(volume,from,to)
   if fraction and (not entry or fraction<entry) then entry=fraction;enteredVolume=volume end
  end
 end
 local entered=entry~=nil and (state.armed or previous+(now-previous)*entry-state.outsideSince>=group.delay)
 if not entry and state.outsideSince and now-state.outsideSince>=group.delay then state.armed=true end
 if entered or inside(group,to,0,metrics) then state.armed=false end
 if inside(group,to,1,metrics) or entry~=nil then state.outsideSince=nil
 elseif not state.armed then state.outsideSince=state.outsideSince or now end
 local occupied=inside(group,to,0,metrics)
 local exited=state.inside==true and not occupied
 state.inside=occupied
 return entered,exited,enteredVolume
end

return Zones
