local Markers=require("GameplayMarkers")
local Starts=require("SpecificTankStart")
local first=Markers.new("SpecificTankStart","first",0,0)
local second=Markers.new("SpecificTankStart","second",20,0)
second.properties.tank=Starts.default("Scorpion","mobility.wheels","weapon.gatling")
second.properties.tank.affiliation="Enemy"
second.properties.tank.controller="BW"
second.properties.tank.source="forward(1)"
second.properties.tank.autoStart=true
local document={settings={width=100,depth=100},objects={},gameplay={markers={first,second}}}
Markers.validate(document,{})
local _,player,playerBus=Starts.resolve(first.properties.tank)
local _,enemy,enemyBus=Starts.resolve(second.properties.tank)
assert(player.Chassis.VisualClass=="Bunny" and playerBus.tier=="Bunny")
assert(enemy.Chassis.VisualClass=="Scorpion" and enemyBus.tier=="Octa")
assert(first.properties.tank.source=="" and second.properties.tank.source=="forward(1)")
local weaponPower=second.properties.tank.bus.allocations.weapon
second.properties.tank.bus.allocations.weapon=200
assert(not pcall(Starts.resolve,second.properties.tank))
second.properties.tank.bus.allocations.weapon=weaponPower
second.properties.tank.assembly.Weapon="unsupported"
assert(not pcall(Starts.resolve,second.properties.tank))
Markers.validate({settings=document.settings,objects={},gameplay={}}, {})
print("Specific Tank Start marker schema, independent loadouts and hardware validation passed")

local Deployment=require("SpecificTankDeployment")
local Document=require("WorldEditorDocument")
local saved=Document.editorFresh()
saved.gameplay={markers={first,second}}
first.position={0,0,0}
second.position={30,0,0}
second.heading=90
second.properties.tank.assembly.Weapon="weapon.gatling"
local plan=Deployment.compile(saved,nil)
assert(#plan==2 and plan[2].pose.x==30 and plan[2].pose.yaw==-math.pi/2 and plan[2].autoStart)
assert(plan[1].controller=="Manual" and plan[2].tank.hardware.tier=="Octa")
local slots,used=Deployment.slots(plan,{{userId=31}},{},{})
assert(used[31] and slots[1].userId==31 and slots[2].kind=="Bunny" and slots[2].spawnPose.x==30)
second.position={1,0,0}
assert(not pcall(Deployment.compile,saved,nil),"overlapping starts must fail prior to deployment")
second.position={30,0,0}
second.properties.tank.source="with thread("
assert(not pcall(Deployment.compile,saved,nil),"malformed BW may be stored but cannot deploy")
print("Specific Tank Start deployment poses, affiliations, and program validation passed")
