local Shared=game.ReplicatedStorage.Shared
local Components=require(Shared.VehicleComponents)
local Settings=require(Shared.WorldSettings)
local Height=require(Shared.WorldHeightfield)
local Contacts=require(Shared.VehicleContacts)
local Safety={}

local function radius(chassis)
 return Vector2.new(chassis.Hitbox.X,chassis.Hitbox.Z).Magnitude/2
end

function Safety.clear(slot,pose,settings,objects,tanks,except)
 local chassis=Components.resolve(Components.decodeAssembly(slot.tank.assembly)).Chassis
 local footprint=radius(chassis)
 if math.abs(pose.x)+footprint>settings.width/2 or math.abs(pose.z)+footprint>settings.depth/2 then return false end
 local origin=Vector3.new(pose.x,pose.y,pose.z)
 local gridBody=if pose.raceGrid then Contacts.body("RaceStart",{position=origin,yaw=pose.yaw},chassis) else nil
 for _,tank in tanks do
  local state=tank.state
  if tank==except or state.health<=0 or state.publicRetired then continue end
  local other=Components.get(state).Chassis
  local displacement=origin-state.position
  local overlap=if gridBody then Contacts.overlap(gridBody,Contacts.body("OtherTank",state,other))
   else math.abs(displacement.Y)<math.max(chassis.Hitbox.Y,other.Hitbox.Y)
    and Vector2.new(displacement.X,displacement.Z).Magnitude<footprint+radius(other)
  if overlap then return false end
 end
 if objects then
  for _,body in objects:obstacles() do
   if Settings.spawnBlocked(origin,body,footprint,pose.elevated) then return false end
  end
 end
 for _,offset in {Vector2.zero,Vector2.new(footprint,0),Vector2.new(-footprint,0),Vector2.new(0,footprint),Vector2.new(0,-footprint)} do
  local x,z=pose.x+offset.X,pose.z+offset.Y
  local terrain=Height.sample(settings.terrain,settings.width,settings.depth,x,z)
  local surface=objects and objects:support(x,z,pose.y+.5)
  local y=math.max(surface or terrain,terrain)
  if math.abs(y-pose.y)>(if pose.elevated then .5 else footprint) or Settings.deepWater(settings,Vector3.new(x,y,z),chassis) then return false end
  if pose.elevated and (not surface or math.abs(surface-pose.y)>.5) then return false end
 end
 return true
end
return Safety
