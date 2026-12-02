local Components=require(script.Parent.VehicleComponents)
local Catalog=require(script.Parent.ComponentCatalog)
local Hardware=require(script.Parent.BWChassis)
local Assembly={}
Assembly.required={"Chassis","Drivetrain","Mobility","Turret","Weapon","Computer","Bus"}
Assembly.slots=table.clone(Assembly.required)
for _,angle in Hardware.Angles do table.insert(Assembly.slots,"sensor"..angle) end
table.insert(Assembly.slots,"retaliatorMesh")

function Assembly.slotType(slot)
 if table.find(Assembly.required,slot) then return slot end
 if slot=="retaliatorMesh" then return "ReactiveSensor" end
 if table.find(Assembly.slots,slot) then return "Sensor" end
end

function Assembly.resolve(model,installed,inventory)
 local assembly={Id=model,Sensors={}}
 local seen={}
 for slot,instance in installed do
  local slotType=Assembly.slotType(slot)
  local item=assert(type(instance)=="string" and inventory[instance],"Equipment instance is not owned")
  local entry=Catalog[item.catalogId]
  assert(slotType and entry and entry.Type==slotType,"Equipment does not fit slot "..tostring(slot))
  assert(not seen[instance],"An equipment instance cannot fill multiple slots")
  seen[instance]=true
  if slotType=="Sensor" then assembly.Sensors[tonumber(slot:sub(7))]=entry.Id
  elseif slot=="retaliatorMesh" then
   assert(entry.Id==Hardware.RetaliatorMesh.Id,"Unsupported reactive sensor")
  else assembly[slot]=entry.Id end
 end
 -- VehicleComponents uses a reference lens even when all physical lenses are
 -- removed. The explicit Sensors map remains authoritative for mounted lenses.
 assembly.Sensor="sensor.standard"
 for _,angle in Hardware.Angles do
  if assembly.Sensors[angle] then assembly.Sensor=assembly.Sensors[angle];break end
 end
 local vehicle=Components.resolve(assembly)
 assert(not installed.retaliatorMesh or (vehicle.Chassis.MountingSlots.ReactiveSensor or 0)>0,"This chassis has no Retaliator Mesh mount")
 return assembly,vehicle
end

return Assembly
