local Data=require(script.Parent.ArenaData)
local Components=require(script.Parent.VehicleComponents)
local Hardware=require(script.Parent.BWChassis)
local Starts={}
Starts.Affiliations={"Player","Friendly","Enemy","Neutral"}
Starts.Controllers={"Manual","BW","Stationary"}

function Starts.default(class,mobility,weapon)
 local assembly=Components.classAssembly(class or "Bunny",mobility or "mobility.tracks",weapon or "weapon.cannon")
 local profile=Components.resolve(assembly)
 return {version=1,assembly=Components.encodeAssembly(assembly),
  bus=Hardware.categoryDraft(Hardware.default(profile.Computer.Tier,profile)),
  affiliation="Player",controller="Manual",autoStart=false,source=""}
end

function Starts.validate(value)
 Data.keys(value,{version=true,assembly=true,bus=true,affiliation=true,controller=true,autoStart=true,source=true})
 assert(value.version==1 and table.find(Starts.Affiliations,value.affiliation)
  and table.find(Starts.Controllers,value.controller) and type(value.autoStart)=="boolean","Invalid Specific Tank Start configuration")
 Data.keys(value.assembly,{Id=true,DisplayName=true,Chassis=true,Drivetrain=true,Mobility=true,Turret=true,Weapon=true,Sensor=true,Sensors=true,Computer=true,Bus=true})
 if value.assembly.Sensors then
  Data.keys(value.assembly.Sensors,{["0"]=true,["45"]=true,["90"]=true,["135"]=true,["180"]=true,["225"]=true,["270"]=true,["315"]=true})
 end
 for key,id in value.assembly do if key~="Sensors" then Data.text(id,120,true) end end
 Data.keys(value.bus,{allocations=true,tuning=true,wiring=true,scannerAngles=true})
 Data.text(value.source,10000,false)
end

function Starts.resolve(value)
 Starts.validate(value)
 local assembly=Components.decodeAssembly(value.assembly)
 assert(assembly.Id=="Boomer" or assembly.Id=="Rattler","Select an installed vehicle variant")
 local vehicle=Components.resolve(assembly)
 assert(vehicle.Chassis.VisualClass and vehicle.Chassis.HardwareTier==vehicle.Computer.Tier,"Select a compatible tank class and computer")
 assert((value.affiliation=="Player" or value.controller~="Manual")
  and (value.affiliation~="Player" or value.controller~="Stationary"),"Select a controller compatible with the tank affiliation")
 assert(not value.autoStart or (value.controller=="BW" and value.source:find("%S")),"Auto-start requires a BW controller and source")
 local bus,reason=Hardware.fromCategories(value.bus,vehicle,vehicle.Computer.Tier)
 assert(bus,reason)
 return assembly,vehicle,bus
end
return Starts
