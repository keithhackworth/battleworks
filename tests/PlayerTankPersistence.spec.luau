local Persistence = require("PlayerTankPersistence")
local first = {primary = "#344e60", secondary = "79968A", trim = "FFBD59"}
local second = {primary = "A8393D", secondary = "394D2F", trim = "D8C8A2"}
local storage = Persistence.memory()
local adapter = {}
local writes = 0
local readFails, writeFails, acknowledgementLost, verificationFails
function adapter:read(key)
	assert(not readFails, "read failed")
	return storage:read(key)
end
function adapter:update(key, transform)
	assert(not writeFails, "write failed")
	local record = storage:update(key, transform)
	if record then writes += 1 end
	if acknowledgementLost then
		readFails = verificationFails
		error("response lost")
	end
	return record
end
local transactions = 0
local function transact()
	transactions += 1
	return "test-" .. transactions
end
local service = Persistence.new(adapter, transact)
local missing = assert(service:load(101))
assert(not missing.exists and missing.record.revision == 0 and writes == 0)
local made = assert(service:saveAppearance(missing, first))
assert(made.revision == 1 and made.appearanceDefaults.primary == "344E60" and writes == 1)
local reload = assert(Persistence.new(adapter, transact):load(101))
assert(reload.exists and reload.record.appearanceDefaults.trim == "FFBD59")
assert(service:saveAppearance(reload, first) and writes == 1)

readFails = true
local failed, loadError = service:load(101)
assert(not failed and loadError == "load_failed")
assert(not service:saveAppearance(failed, second) and writes == 1)
readFails = false
writeFails = true
local saved, saveError = service:saveAppearance(reload, second)
assert(not saved and saveError == "save_failed" and reload.record.revision == 1)
assert(storage:read("player:101").appearanceDefaults.trim == "FFBD59")
writeFails = false

acknowledgementLost = true
local confirmed = assert(service:saveAppearance(reload, second))
assert(confirmed.revision == 2 and writes == 2)
verificationFails = true
local uncertain, reason = service:saveAppearance(reload, first)
assert(not uncertain and reason == "save_unconfirmed" and reload.record.revision == 2)
assert(writes == 3 and storage:read("player:101").revision == 3)
assert(select(2, service:saveAppearance(reload, second)) == "retry_previous")
acknowledgementLost, readFails = false, false
local retried = assert(service:saveAppearance(reload, first))
assert(retried.revision == 3 and writes == 3)

local a = assert(service:load(101))
local b = assert(Persistence.new(adapter, transact):load(101))
assert(service:saveAppearance(a, second))
local raced, stale = service:saveAppearance(b, {primary = "000000", secondary = "FFFFFF", trim = "123456"})
assert(not raced and stale == "reload_required" and writes == 4)
assert(storage:read("player:101").appearanceDefaults.primary == second.primary)
local newA, newB = assert(service:load(102)), assert(service:load(102))
assert(service:saveAppearance(newA, first))
assert(select(2,service:saveAppearance(newB, second)) == "reload_required")

local concurrentStore = Persistence.memory()
local independent = Persistence.new(concurrentStore, transact)
local winner = assert(independent:load(105))
local contended = Persistence.new({
	read = function(_, key) return concurrentStore:read(key) end,
	update = function(_, key, transform)
		assert(transform(concurrentStore:read(key)), "first callback sees an absent record")
		assert(independent:saveAppearance(winner, second))
		return concurrentStore:update(key, transform) -- Roblox repeats the callback against the winner.
	end,
}, transact)
local contender = assert(contended:load(105))
assert(select(2, contended:saveAppearance(contender, first)) == "reload_required")
local won = concurrentStore:read("player:105")
assert(won.revision == 1 and won.appearanceDefaults.primary == second.primary)

local legacy = Persistence.memory({
	["player:103"] = {schemaVersion = 0, playerId = "103", revision = 4, paint = first, futureFields = {sentinel = 7}},
	["player:104"] = {schemaVersion = 100, playerId = "104", revision = 1},
})
local migration = Persistence.new(legacy, transact)
local old = assert(migration:load(103))
assert(old.record.schemaVersion == 2 and old.record.appearanceDefaults.primary == "344E60")
assert(legacy:read("player:103").schemaVersion == 0)
assert(migration:saveAppearance(old, second))
local migrated = legacy:read("player:103")
assert(migrated.schemaVersion == 2 and migrated.revision == 5 and not migrated.paint and migrated.futureFields.sentinel == 7)
assert(select(2, migration:load(104)) == "load_failed" and legacy:read("player:104").schemaVersion == 100)

local starter = {allocations = {drivetrain = 25, turret = 25, weapon = 25, scanners = 25}, tuning = {weapon = .5, scanners = .5}}
local recruit = assert(service:load(106))
local competingRecruit = assert(service:load(106))
assert(select(2,service:grantStarter(recruit,"Boomer","invalid",starter))=="invalid_starter")
assert(not storage:read("player:106"))
acknowledgementLost, verificationFails = true, true
assert(select(2, service:grantStarter(recruit, "Boomer", "weapon.gatling", starter)) == "save_unconfirmed")
acknowledgementLost, readFails = false, false
local assigned = assert(service:grantStarter(recruit,"Boomer","weapon.gatling",starter))
local tankId = assigned.starterAssignment.tankId
local tank = assigned.tanks[tankId]
local slots = tank.hardware.equipmentBySlot
assert(tank.model == "Boomer" and tank.configuration.bus.allocations.weapon == 25)
assert(assigned.equipmentInventory[slots.Weapon].catalogId == "weapon.gatling")
assert(slots.sensor0 ~= slots.sensor45 and assigned.equipmentInventory[slots.sensor0].catalogId == "sensor.standard")
local lenses=0
for slot in slots do if slot:match("^sensor%d+$") then lenses+=1 end end
assert(lenses==4 and not slots.Sensor and assigned.revision == 1)
assert(select(2,service:grantStarter(competingRecruit,"Rattler","weapon.cannon",starter))=="reload_required")
local joined = assert(service:load(106))
assert(joined.record.starterAssignment.tankId == tankId and select(2,service:grantStarter(joined,"Rattler","weapon.cannon",starter))=="already_assigned")
assert(service:saveAppearance(joined,first).tanks[tankId].hardware.equipmentBySlot.Weapon == slots.Weapon)

local Allocation=require("BusAllocation")
local edited=table.clone(joined.record.tanks[tankId].configuration.bus)
edited.allocations=table.clone(edited.allocations)
edited.tuning={weapon=.83,scanners=.29}
edited.scannerAngles={["45"]=180,["315"]=270}
local buses=Allocation.categoryDevices(edited,25)
Allocation.adjust(buses,"weapon",40)
for name,device in buses do edited.allocations[name]=device.allocation end
assert(service:saveOwnedConfiguration(joined,tankId,edited,first))
local reopened=assert(service:load(106)).record.tanks[tankId]
assert(reopened.configuration.bus.allocations.weapon==40 and reopened.configuration.bus.allocations.drivetrain==20)
assert(reopened.configuration.bus.tuning.weapon==.83 and reopened.configuration.bus.tuning.scanners==.29)
assert(reopened.configuration.bus.scannerAngles["45"]==180 and reopened.configuration.bus.scannerAngles["315"]==270)
assert(reopened.hardware.equipmentBySlot.sensor45==slots.sensor45)
assert(reopened.hardware.equipmentBySlot.Weapon==slots.Weapon and reopened.appearance.colorOverrides.trim==first.trim)

print("Player tank persistence passed: missing and failed loads, reload, write failures, ambiguous retries, revision conflicts and migration")

do
 local Library=require("BWProgramLibrary")
 local Components=require("VehicleComponents")
 local Hardware=require("BWChassis")
 local service=Persistence.new(Persistence.memory(),transact)
 local owner=assert(service:load(501))
 local other=assert(service:load(502))
 local function invoke(profile,action,payload,class)
  local vehicle=Components.resolve(Components.classAssembly(class or "Mantis","mobility.wheels","weapon.cannon"))
  return Library.request(service,profile,action,payload,vehicle,Hardware.default(vehicle.Computer.Tier,vehicle),function(name) return name end)
 end
 local eight="with thread(8):\n    print(8)"
 local blocks={}
 for thread=1,6 do blocks[thread]="with thread("..thread.."):\n    print("..thread..")" end
 local six=table.concat(blocks,"\n")
 local created=invoke(owner,"Save",{name="Eight",source=eight})
 local original=assert(created.program,created.message)
 local listings=invoke(owner,"List")
 assert(listings.programs[1].compatibility.status=="Incompatible", "eight threads exceed Mantis capacity")
 assert(invoke(owner,"Read",{id=original.id}).program.source==eight,"incompatible code can be applied to the editor")
 assert(invoke(owner,"Inspect",{source=six},"Scorpion").compatibility.status=="Compatible with warnings")
 assert(invoke(owner,"Inspect",{source=six}).compatibility.status=="Compatible")
 local fork=assert(invoke(owner,"Save",{name="Six",source=six}).program)
 assert(original.id~=fork.id, "Save As creates a distinct identity")
 local invalid=assert(invoke(owner,"Save",{id=fork.id,revision=fork.revision,source="with thread("}).program)
 assert(invalid.id==fork.id and invalid.source=="with thread(","invalid code is persisted")
 assert(not invoke(owner,"Save",{id=fork.id,revision=fork.revision,source=six}).ok,"old revision cannot overwrite the latest test")
 owner=assert(service:load(501))
 assert(invoke(owner,"Read",{id=original.id}).program.source==eight)
 assert(invoke(owner,"Read",{id=fork.id}).program.source==invalid.source)
 assert(not invoke(other,"Read",{id=fork.id}).ok and not invoke(other,"Save",{id=fork.id,revision=2,source=six}).ok)
 local renamed=assert(invoke(owner,"Rename",{id=fork.id,revision=2,name="Experiment"}).program)
 assert(renamed.id==fork.id and renamed.name=="Experiment", "rename preserves identity")
 local duplicate=assert(invoke(owner,"Duplicate",{id=renamed.id,revision=renamed.revision,name="Copy"}).program)
 assert(duplicate.id~=renamed.id and duplicate.source==renamed.source, "duplicate preserves source with a new identity")
 assert(not invoke(owner,"Delete",{id=duplicate.id,revision=duplicate.revision}).ok)
 assert(invoke(owner,"Delete",{id=duplicate.id,revision=duplicate.revision,confirm=true}).ok)
 assert(not invoke(owner,"Read",{id=duplicate.id}).ok and invoke(owner,"Read",{id=renamed.id}).ok)
 print("Independent BW program library, ownership, revisions, compatibility, and reconnect passed")
end

do
 local packages=require("TankPackages")
 local loadout=require("OwnedLoadout")
 local paint=require("TankPaint")
 local profile=assert(service:load(106))
 local slots=profile.record.tanks[tankId].hardware.equipmentBySlot
 local equipment=slots.Weapon
 local nameFilter=function(name)return name end
 local function collection(name)
  return packages.collections(service,profile,"Save",{name=name,members={tanks={tankId},equipment={equipment},programs={}}},nameFilter)
 end
 local one,two=collection("First collection"),collection("Second collection")
 assert(one.ok and two.ok and one.id~=two.id)
 assert(not packages.collections(service,profile,"Save",{name="Foreign reference",
  members={tanks={"foreign"},equipment={},programs={}}},nameFilter).ok)
 local reconnected=assert(service:load(106))
 local listed=packages.collections(service,reconnected,"List")
 assert(#listed.collections==2 and listed.collections[2].members.equipment[1]==equipment)
 assert(packages.collections(service,reconnected,"Delete",{id=one.id,revision=1,confirm=true}).ok)
 assert(reconnected.record.tanks[tankId] and reconnected.record.equipmentInventory[equipment] and reconnected.record.tankPackages[two.id])
 local oldPaint=reconnected.record.tanks[tankId].appearance.colorOverrides
 assert(service:saveAppearance(reconnected,second))
 assert(loadout.resolve(reconnected.record,tankId,nil,true).paint.trim==oldPaint.trim)
 local saved=reconnected.record.tanks[tankId]
 local plan=loadout.plan(reconnected.record,tankId,{revision=saved.revision,profileRevision=reconnected.record.revision,
  bus=saved.configuration.bus,equipment=saved.hardware.equipmentBySlot,inheritFleet=true})
 assert(service:saveLoadout(reconnected,plan))
 local reopened=assert(service:load(106))
 local stored=reopened.record.tanks[tankId].appearance
 assert(stored.colorOverrides.trim==oldPaint.trim and paint.effective(stored,reopened.record.appearanceDefaults).trim==second.trim)
 print("Asset collections share references and delete safely. Fleet inheritance preserves individual paint across reload.")
end
