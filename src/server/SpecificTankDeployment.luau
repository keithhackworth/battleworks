local Shared=game.ReplicatedStorage.Shared
local Markers=require(Shared.GameplayMarkers)
local Starts=require(Shared.SpecificTankStart)
local Components=require(Shared.VehicleComponents)
local Height=require(Shared.WorldHeightfield)
local Compatibility=require(script.Parent.BWProgramCompatibility)
local Safety=require(script.Parent.ArenaSpawnSafety)
local Geometry=require(Shared.WorldObjectGeometry)
local Contacts=require(Shared.VehicleContacts)
local Data=require(Shared.ArenaData)
local Deployment={}

function Deployment.geometry(boxes)
 if not boxes then return nil end
 local obstacles={}
 for _,entry in boxes do
  local box=entry.box
  local body=entry.colliderBody or Contacts.box(entry.id,box.position,box.extents.X,box.extents.Z,-box.extents.Y,box.extents.Y,entry.heading)
  body.surface=box
  table.insert(obstacles,body)
 end
 return {
  obstacles=function()return table.clone(obstacles)end,
  support=function(_,x,z,max)
   local best,surface
   for _,entry in boxes do
    local y=Geometry.support(entry.box,x,z,max)
    if y and (not best or y>best) then best,surface=y,entry.box end
   end
   return best,surface
  end,
 }
end

function Deployment.slots(entries,players,teams,rules)
 if #entries==0 then return nil end
 assert(not rules.raceEnabled,"Specific Tank Starts are unavailable in race formats")
 local slots,used={},{}
 local playerTeam
 for _,entry in entries do
  if entry.affiliation=="Player" then
   if playerTeam and entry.team~=playerTeam then error("Use one player team with authored starts") end
   playerTeam=entry.team
  end
 end
 for _,entry in entries do
  local team=entry.team
  if next(teams) then
   assert(team and teams[team],entry.markerId..": select a team in Game Rules")
   assert(entry.affiliation~="Neutral",entry.markerId..": this format has no neutral team policy")
   if entry.affiliation=="Friendly" then assert(team==playerTeam,entry.markerId..": friendly tanks must use the player team") end
   if entry.affiliation=="Enemy" then assert(team~=playerTeam,entry.markerId..": enemy tanks must use an opposing team") end
  else
   assert(not team and (entry.affiliation=="Player" or entry.affiliation=="Enemy"),entry.markerId..": choose a team format for friendly tanks or a mode with neutral support")
  end
  local user
  if entry.affiliation=="Player" then
   for _,seat in players do
    if seat.team==team and not used[seat.userId] then user=seat.userId;break end
   end
   assert(user,entry.markerId..": no player is assigned to this start")
   used[user]=true
  end
  assert(entry.controller~="BW" or rules.bunny~=false,entry.markerId..": Game Rules disable BW")
  assert(not user or entry.controller~="Manual" or rules.manual~=false,entry.markerId..": Game Rules disable manual driving")
  local tank=Data.copy(entry.tank)
  tank.autoOnly=entry.controller~="Manual"
  table.insert(slots,{id=entry.markerId,userId=user,team=team,tank=tank,spawnPose=entry.pose,
   authoredStart=true,autoStart=entry.autoStart,kind=if user then "Player" elseif entry.controller=="BW" then "Bunny" else "Stationary"})
 end
 return slots,used
end

function Deployment.compile(document,modeId,objects)
 local entries,occupied={},{}
 local settings=document.settings
 for _,marker in Markers.list(document) do
  if marker.kind~="SpecificTankStart" or (marker.modeId and marker.modeId~=modeId) then continue end
  assert(#entries<32,"Use at most 32 Specific Tank Starts per game")
  local ok,entry=pcall(function()
   local value=marker.properties.tank
   local assembly,vehicle,bus=Starts.resolve(value)
   local source=value.source
   if source~="" then
    local program,problem=Compatibility.parse(source)
    assert(program,problem and problem.message or "Invalid BW program")
    local report=Compatibility.validate(program,vehicle,bus)
    local first=report.issues[1]
    assert(report.ok,first and ("BW "..first.code..": "..first.requirement..(if first.line then " at line "..first.line else "")) or "Incompatible BW program")
   end
   local x,z=marker.position[1],marker.position[3]
   local elevation=marker.properties.elevation
   local y=elevation or Height.sample(settings.terrain,settings.width,settings.depth,x,z)
   local pose={x=x,y=y,z=z,yaw=-math.rad(marker.heading),elevated=elevation~=nil}
   local tank={assembly=value.assembly,hardware=bus,source=source,name=marker.name or assembly.DisplayName,model=assembly.Id}
   local clear,resolved=Safety.clear({tank=tank},pose,settings,objects,occupied)
   assert(clear,"Tank start is obstructed or lacks safe support")
   pose=resolved or pose
   table.insert(occupied,{state=Components.bind({tankType=assembly.Id,health=100,position=Vector3.new(x,pose.y,z)},vehicle)})
   return {markerId=marker.id,pose=pose,team=marker.team,tank=tank,controller=value.controller,affiliation=value.affiliation,autoStart=value.autoStart}
  end)
  assert(ok,Markers.label(marker)..": "..tostring(entry))
  table.insert(entries,entry)
 end
 return entries
end
return Deployment
