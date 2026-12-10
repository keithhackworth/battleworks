local Data=require("ArenaData")
local Loadout=require("OwnedLoadout")
local Persistence=require("PlayerTankPersistence")
local Hardware=require("BWChassis")
local Components=require("VehicleComponents")
local Transport=require("ArenaTransport")

local adapter=Persistence.memory()
local serial=0
local function token() serial+=1;return "token_"..serial end
local persistence=Persistence.new(adapter,token)
local session=persistence:load(91)
local bus=Hardware.categoryDraft(Hardware.playgroundDefault(Components.default("Boomer")))
assert(persistence:grantStarter(session,"Boomer","weapon.cannon",bus,{name="Pilot",source="print(1)"}))
local id=session.record.starterAssignment.tankId
local key="player:91"
local meshProgram='function react(const event):\n    print(event)\non_event("OnDamageTaken", react)'
adapter:update(key,function(record)
 record.equipmentInventory.spare={catalogId="weapon.gatling"}
 record.equipmentInventory.mesh={catalogId=Hardware.RetaliatorMesh.Id}
 record.programLibrary.reactive={name="Reactive",source=meshProgram,revision=1}
 record.programLibrary.scanner={name="Scanner",source="contact = Scanner(0)",revision=1}
 local donor=Data.copy(record.tanks[id])
 donor.name="Donor"
 for slot,instance in donor.hardware.equipmentBySlot do
  local ident="donor_"..slot
  donor.hardware.equipmentBySlot[slot]=ident
  record.equipmentInventory[ident]=Data.copy(record.equipmentInventory[instance])
 end
 record.equipmentInventory.donor_Weapon.catalogId="weapon.gatling"
 record.tanks.donor=donor
 return record
end)
session=persistence:load(91)
local function draft()
 local tank=session.record.tanks[id]
 return {revision=tank.revision,profileRevision=session.record.revision,bus=Data.copy(tank.configuration.bus),
  equipment=Data.copy(tank.hardware.equipmentBySlot),programId=tank.software.programId or false,transfers={}}
end
local function plan(value)
 return Loadout.plan(session.record,id,value,"new_program")
end
local function rejected(value,expected)
 local ok,reason=pcall(plan,value)
 assert(not ok and tostring(reason):find(expected,1,true),tostring(reason))
end

local originalWeapon=draft().equipment.Weapon
local replace=draft()
replace.equipment.Weapon="spare"
replace.bus.allocations.weapon-=5
replace.bus.allocations.turret+=5
replace.bus.tuning.weapon=.75
replace.paint={primary="AABBCC",secondary="112233",trim="334455"}
local replacement=plan(replace)
assert(replacement.resolved.assembly.Weapon=="weapon.gatling" and replacement.resolved.hardware.tuning.weapon==.75)
assert(session.record.tanks[id].hardware.equipmentBySlot.Weapon==originalWeapon,"Discarding a proposed loadout changes no records")
assert(persistence:saveLoadout(session,replacement))
assert(session.record.tanks[id].appearance.colorOverrides.primary=="AABBCC")

local forged=draft()
forged.equipment.Weapon="somebody_elses"
rejected(forged,"not owned")
forged=draft()
forged.equipment.sensor45=forged.equipment.sensor0
rejected(forged,"multiple slots")
forged=draft()
forged.equipment.Computer="spare"
rejected(forged,"does not fit")
forged=draft()
forged.bus.allocations.retaliatorMesh=0
rejected(forged,"installed Retaliator Mesh")

local transfer=draft()
transfer.equipment.Weapon="donor_Weapon"
rejected(transfer,"Confirm the equipment transfer")
transfer.transfers.donor_Weapon="donor"
local swapped=plan(transfer)
assert(swapped.record.tanks.donor.hardware.equipmentBySlot.Weapon=="spare")
assert(swapped.record.tanks[id].hardware.equipmentBySlot.Weapon=="donor_Weapon")
assert(swapped.record.tanks.donor.revision==session.record.tanks.donor.revision+1)
assert(swapped.keys["tank:donor"] and swapped.keys.spare and swapped.keys.donor_Weapon)
assert(persistence:saveLoadout(session,swapped))

local optional=draft()
optional.equipment.sensor0=nil
optional.programId="scanner"
local invalid=plan(optional)
assert(invalid.resolved.programError:find("sensor0"))
assert(not persistence:saveLoadout(session,invalid),"An invalid plan cannot update any profile data")
optional.programId=false
assert(persistence:saveLoadout(session,plan(optional)))
assert(Loadout.resolve(session.record,id).assembly.Sensors[0]==nil)
local move=draft()
move.equipment.sensor0="donor_sensor0";move.transfers.donor_sensor0="donor"
assert(persistence:saveLoadout(session,plan(move)))
assert(not session.record.tanks.donor.hardware.equipmentBySlot.sensor0)

local reactive=draft()
reactive.programId="reactive"
assert(plan(reactive).resolved.programError:find("powered Retaliator Mesh"))
reactive.equipment.retaliatorMesh="mesh"
reactive.bus.allocations.retaliatorMesh=25
reactive.bus.allocations.scanners-=25
local mesh=plan(reactive)
assert(not mesh.resolved.programError and Hardware.retaliatorOperational(mesh.resolved.hardware))
assert(persistence:saveLoadout(session,mesh))
assert(session.record.tanks[id].software.programId=="reactive")

local editing=draft()
editing.programEdit={name="New",source="print(2)"}
local newPlan=plan(editing)
assert(newPlan.record.programLibrary.new_program.source=="print(2)")
assert(not session.record.programLibrary.new_program)
local stale=persistence:load(91)
local originalUpdate=adapter.update
function adapter:update(recordKey,callback)
 local result=originalUpdate(self,recordKey,callback)
 error("lost write acknowledgement")
end
assert(persistence:saveLoadout(session,newPlan))
adapter.update=originalUpdate
assert(session.record.programLibrary.new_program.revision==1 and session.record.tanks[id].software.programId=="new_program")
local denied,reason=persistence:saveLoadout(stale,newPlan)
assert(not denied and reason=="reload_required" and stale.stale)
rejected(editing,"configuration changed")
local pinned=Data.copy(Loadout.resolve(session.record,id).program)
local update=draft()
update.programEdit={id="new_program",revision=1,name="Updated",source="print(3)"}
assert(persistence:saveLoadout(session,plan(update)))
assert(session.record.programLibrary.new_program.source=="print(3)"
 and session.record.programLibrary.new_program.revision==2 and pinned.source=="print(2)")
local staleProgram=draft()
staleProgram.programEdit=update.programEdit
rejected(staleProgram,"program changed")


local clock=100
local directory={}
local transport=Transport.new({directory=directory,id=token,clock=function() return clock end})
function directory:get(name) return Data.copy(self[name]) end
function directory:update(name,_,transform)
 local value=transform(Data.copy(self[name]))
 if value then self[name]=Data.copy(value) end
 return value
end
assert(transport:acquire({"91:mesh"},"active_match"))
local edits=0
local function commit() edits+=1;return true end
local keys={"91:tank:"..id,"91:mesh"}
assert(not Loadout.withReservations(transport,keys,commit) and edits==0)
assert(not transport:read("e:"..keys[1]),"A partial edit acquisition releases the first lease")
transport:release({"91:mesh"},"active_match")
assert(Loadout.withReservations(transport,keys,commit) and edits==1)
assert(not transport:read("e:91:mesh"))
assert(not Loadout.withReservations(transport,keys,function()error("cancelled")end))
assert(not transport:read("e:91:mesh"),"A failed edit releases its lease")
print("Owned loadout validation, transfers, Bunny library, revision recovery and leases passed")

-- Use the real Motor Pool planner, persistence, and deployment snapshot for
-- every class and mobility, including explicit wiring and threaded source.
do
 local Runtime=require("BWExecution")
 local Simulation=require("TankSimulation")
 local Parser=require("BWParser")
 local Classes=require("TankClasses")
 local Packages=require("TankPackages")
 local expected={Bunny=1,Raptor=2,Rhino=4,Mantis=6,Scorpion=8}
 for _,class in Classes.Order do
  for _,mobility in {"mobility.wheels","mobility.tracks"} do
   local count=expected[class]
   local candidate=Components.classAssembly(class,mobility,"weapon.cannon")
   local prefix=class..mobility
   adapter:update(key,function(record)
    record.progression.highestClass="Scorpion" -- Fixture inventory already earned all classes.
    for _,slot in {"Chassis","Computer","Mobility"} do
     record.equipmentInventory[prefix..slot]={catalogId=candidate[slot]}
    end
    return record
   end)
   session=persistence:load(91)
   local change=draft()
   change.equipment.retaliatorMesh=nil
   for _,slot in {"Chassis","Computer","Mobility"} do change.equipment[slot]=prefix..slot end
   change.bus={allocations={drivetrain=25,turret=25,weapon=25,scanners=25},tuning={weapon=.5,scanners=.5}}
   local shell=Components.resolve(candidate)
   local initial=assert(Hardware.fromCategories(change.bus,shell,candidate.Computer:sub(10)))
   if count>1 then
    local wiring=Hardware.captureWiring(initial.devices)
    for name in wiring do
     if name:match("^sensor%d+$") and not change.equipment[name] then wiring[name]=nil end
    end
    wiring.drivetrain={bus=count,allocation=44}
    wiring.turret={bus=1,allocation=62}
    change.bus.wiring=wiring
   end
   local blocks={}
   for thread=1,count do table.insert(blocks,string.format("with thread(%d):\n    ran_%d = true",thread,thread)) end
   blocks[count]..=string.format("\n    layout = get_bus_configuration()\n    usage = layout.buses[%d].allocated",count-1)
   local source=table.concat(blocks,"\n")
   local existing=session.record.programLibrary.new_program
   change.programEdit={id="new_program",revision=existing.revision,source=source,name="Class wiring"}
   local planned=plan(change)
   assert(persistence:saveLoadout(session,planned))
   session=persistence:load(91)
   local restored=assert(Loadout.resolve(session.record,id))
   local deployment=Loadout.snapshot(restored,{})
   assert(restored.vehicle.Chassis.VisualClass==class and restored.vehicle.Computer.threads==count)
   assert(deployment.assembly.Mobility==mobility and deployment.source==source)
   local package=Packages.capture(session.record,id,draft(),class.." "..mobility)
   local _,_,packageId=persistence:writePackage(session,session.record.revision,nil,package)
   session=assert(persistence:load(91))
   local persisted=session.record.tankPackages[packageId]
   assert(persisted.class==class and persisted.variant==restored.vehicle.Mobility.Kind)
   assert(persisted.programId==restored.saved.software.programId and persisted.source==nil)
   local proposed=Packages.draft(session.record,persisted,id)
   assert(proposed.equipment.Chassis==prefix.."Chassis")
   assert(Loadout.plan(session.record,id,proposed).resolved.hardware.devices.drivetrain.bus==count)
   local missing=Data.copy(session.record)
   missing.equipmentInventory[persisted.equipment.Chassis]=nil
   local readiness=Packages.inspect(missing,persisted,id)
   assert(not readiness.ready and readiness.issue:find("Chassis",1,true))
   local duplicated=Data.copy(persisted)
   duplicated.equipment.Weapon=duplicated.equipment.Chassis
   assert(not Packages.inspect(session.record,duplicated,id).ready,"a package cannot duplicate physical equipment")
   assert(not Packages.request(persistence,assert(persistence:load(92)),"Inspect",{id=packageId}).ok)

   assert(deployment.hardware.devices.drivetrain.bus==count)
   assert(deployment.hardware.devices.drivetrain.allocation==(if count>1 then 44 else 25))
   local state=Simulation.new(Vector3.zero,restored.saved.model,nil,restored.vehicle)
   local machine=Runtime.new(assert(Parser.parse(deployment.source)),state,nil,deployment.hardware)
   for _=1,60 do machine:step(state,1/60) end
   assert(machine.status=="completed" and machine.variables.layout.bus_count==count)
   assert(machine.variables.layout.devices.drivetrain.bus==count)
   local used=0
   for _,device in deployment.hardware.devices do if device.bus==count then used+=device.allocation end end
   assert(math.abs(machine.variables.usage-used)<1e-8)
   for thread=1,count do assert(machine.variables["ran_"..thread]==true) end
  end
 end
 print("All ten owned class configurations retained topology, utilization and threaded source through save, reload and runtime")
end
