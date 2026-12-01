local validator=require("BWProgramCompatibility")
local components=require("VehicleComponents")
local hardware=require("BWChassis")
local vehicle=components.default("Boomer")
local draft={allocations={drivetrain=30,turret=20,weapon=25,scanners=25},tuning={weapon=.5,scanners=.5}}
local bus=assert(hardware.fromCategories(draft,vehicle,"Bunny"))
assert(not validator.parse("not valid BW"))
local function result(source, configuration)
 local program, syntax=validator.parse(source)
 return validator.validate(assert(program,syntax and syntax.message),vehicle,configuration or bus)
end
assert(result("fire()\nScanner(position=2)").ok)
assert(result('print("fire() and Scanner()")').ok)
assert(result("with thread(2):\n    fire()").issues[1].code=="thread_capacity")
assert(result("angle = 0\nScanner(angle)").issues[1].code=="unverifiable_requirement")
assert(result('clear_queue("weapon")').ok)
local event='function react(const event):\n    print(event)\non_event("OnDamageTaken", react)'
assert(result(event).issues[1].requirement=="powered Retaliator Mesh")
local unsupported=event:gsub("OnDamageTaken","OnWeaponReady")
assert(result(unsupported).issues[1].code=="unverifiable_requirement")
draft.allocations={drivetrain=20,turret=15,weapon=20,scanners=20,retaliatorMesh=25}
assert(result(event,assert(hardware.fromCategories(draft,vehicle,"Bunny"))).ok)
draft.allocations={drivetrain=25,turret=25,weapon=0,scanners=50}
assert(result("fire()",assert(hardware.fromCategories(draft,vehicle,"Bunny"))).issues[1].code=="unpowered_device")
local stock=require("PlaygroundPrograms")[1].source
assert(result(stock).ok,"exact bundled code has verified scanner and command queue domains")
assert(not result(stock.."\n# custom edit").ok,"edited code still requires proof for dynamic selectors")
draft.allocations={drivetrain=30,turret=30,weapon=40,scanners=0}
assert(not result(stock,assert(hardware.fromCategories(draft,vehicle,"Bunny"))).ok,
 "bundled code still requires power for its scanner array")
print("Bunny program compatibility passed")
