local Shared=game.ReplicatedStorage.Shared
local Markers=require(Shared.GameplayMarkers)
local Height=require(Shared.WorldHeightfield)
local Volumes=require(script.Parent.ArenaCheckpoints)
local Zones={}

function Zones.compile(config)
 local document=config.world.document
 local settings=document.settings
 local byId={}
 for _,marker in Markers.list(document) do
  if marker.kind~="ScoringZone" or (marker.modeId and marker.modeId~=config.mode.id) then continue end
  local ground=Height.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
  local heading=math.rad(marker.heading)
  byId[marker.id]={id=marker.id,center=Markers.scoringZoneCenter(marker,ground),
   cosine=math.cos(heading),sine=math.sin(heading),half=Markers.scoringZoneSize(marker)/2}
 end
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
 return groups
end

local function inside(group,point,padding)
 for _,volume in group.volumes do
  if Volumes.contains(volume,point,padding) then return true end
 end
 return false
end

-- Each goal treats its bound volumes as one zone. After entry, a tank must
-- clear a one-stud margin before its outside timer can begin.
function Zones.sample(group,state,from,to,now)
 if state.armed==nil then state.armed=not inside(group,from,0) end
 local previous=state.sampleTime or now
 state.sampleTime=now
 local entry
 if (state.armed or state.outsideSince) and not inside(group,from,0) then
  for _,volume in group.volumes do
   local fraction=Volumes.entry(volume,from,to)
   if fraction and (not entry or fraction<entry) then entry=fraction end
  end
 end
 local entered=entry~=nil and (state.armed or previous+(now-previous)*entry-state.outsideSince>=group.delay)
 if not entry and state.outsideSince and now-state.outsideSince>=group.delay then state.armed=true end
 if entered or inside(group,to,0) then state.armed=false end
 if inside(group,to,1) or entry~=nil then state.outsideSince=nil
 elseif not state.armed then state.outsideSince=state.outsideSince or now end
 return entered
end

return Zones
