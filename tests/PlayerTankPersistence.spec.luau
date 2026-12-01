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
assert(old.record.schemaVersion == 1 and old.record.appearanceDefaults.primary == "344E60")
assert(legacy:read("player:103").schemaVersion == 0)
assert(migration:saveAppearance(old, second))
local migrated = legacy:read("player:103")
assert(migrated.schemaVersion == 1 and migrated.revision == 5 and not migrated.paint and migrated.futureFields.sentinel == 7)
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
assert(not slots.Sensor and assigned.revision == 1)
assert(select(2,service:grantStarter(competingRecruit,"Rattler","weapon.cannon",starter))=="reload_required")
local joined = assert(service:load(106))
assert(joined.record.starterAssignment.tankId == tankId and select(2,service:grantStarter(joined,"Rattler","weapon.cannon",starter))=="already_assigned")
assert(service:saveAppearance(joined,first).tanks[tankId].hardware.equipmentBySlot.Weapon == slots.Weapon)

local Allocation=require("BusAllocation")
local edited=table.clone(joined.record.tanks[tankId].configuration.bus)
edited.allocations=table.clone(edited.allocations)
edited.tuning={weapon=.83,scanners=.29}
local buses=Allocation.categoryDevices(edited,25)
Allocation.adjust(buses,"weapon",40)
for name,device in buses do edited.allocations[name]=device.allocation end
assert(service:saveOwnedConfiguration(joined,tankId,edited,first))
local reopened=assert(service:load(106)).record.tanks[tankId]
assert(reopened.configuration.bus.allocations.weapon==40 and reopened.configuration.bus.allocations.drivetrain==20)
assert(reopened.configuration.bus.tuning.weapon==.83 and reopened.configuration.bus.tuning.scanners==.29)
assert(reopened.hardware.equipmentBySlot.Weapon==slots.Weapon and reopened.appearance.colorOverrides.trim==first.trim)

print("Player tank persistence passed: missing and failed loads, reload, write failures, ambiguous retries, revision conflicts and migration")
