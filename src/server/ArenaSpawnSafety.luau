local Shared=game.ReplicatedStorage.Shared
local Components=require(Shared.VehicleComponents)
local Settings=require(Shared.WorldSettings)
local Height=require(Shared.WorldHeightfield)
local Contacts=require(Shared.VehicleContacts)
local Traversal=require(Shared.TerrainTraversal)
local Materials=require(Shared.TerrainMaterials)
local Safety={}

local function radius(chassis)
 return Vector2.new(chassis.Hitbox.X,chassis.Hitbox.Z).Magnitude/2
end

function Safety.clear(slot,pose,settings,objects,tanks,except)
 local vehicle=Components.resolve(Components.decodeAssembly(slot.tank.assembly))
 local chassis=vehicle.Chassis
 local footprint=radius(chassis)
 if math.abs(pose.x)+footprint>settings.width/2 or math.abs(pose.z)+footprint>settings.depth/2 then return false end
 local elevation,surface=pose.y,nil
 local supporting={}
 local function fitted(x,z,maxHeight)
  return objects:support(x,z,maxHeight)
 end
 if pose.elevated then
  if not objects then return false end
  local anchor=pose.supportAnchor or pose
  local referenceY,reference=Settings.spawnSurface(fitted,anchor.x,anchor.z,anchor.y)
  elevation,surface=Settings.spawnSurface(fitted,pose.x,pose.z,referenceY or pose.y,reference)
  if not elevation then return false end
  if surface then supporting[surface]=true end
 end
 local origin=Vector3.new(pose.x,elevation+(if pose.elevated then .001 else 0),pose.z)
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
 local offsets=if pose.elevated then Settings.spawnSupportOffsets(chassis,pose.yaw)
  else {Vector2.zero,Vector2.new(footprint,0),Vector2.new(-footprint,0),Vector2.new(0,footprint),Vector2.new(0,-footprint)}
 for _,offset in offsets do
  local x,z=pose.x+offset.X,pose.z+offset.Y
  if math.abs(x)>settings.width/2 or math.abs(z)>settings.depth/2 then return false end
  local terrain=Height.sample(settings.terrain,settings.width,settings.depth,x,z)
  local y
  if pose.elevated then
   local height,contact=Settings.spawnSurface(fitted,x,z,elevation,surface)
   if not height or height<terrain then return false end
   if contact then
    supporting[contact]=true
    local up=contact.up
    local rating=Traversal.classify(math.atan(-up.X/up.Y),math.atan(-up.Z/up.Y),Materials.fromMaterial("Concrete"))
    if rating=="Impossible" or (rating=="Treads" and vehicle.Mobility.Kind~="Tracked") then return false end
   end
   y=height
  else
   local ground=objects and objects:support(x,z,pose.y+.5)
   y=math.max(ground or terrain,terrain)
   if math.abs(y-pose.y)>footprint then return false end
  end
  if Settings.deepWater(settings,Vector3.new(x,y,z),chassis) then return false end
 end
 if objects then
  for _,body in objects:obstacles() do
   if not supporting[body.surface] and Settings.spawnBlocked(origin,body,footprint,pose.elevated) then return false end
  end
 end
 if pose.elevated then
  local resolved=table.clone(pose)
  resolved.y=elevation
  return true,resolved
 end
 return true
end
return Safety
