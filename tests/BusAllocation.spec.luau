local Allocation=require("BusAllocation")
local Hardware=require("BWChassis")
local Components=require("VehicleComponents")
local Timing=require("WeaponTiming")
local function near(a,b)
 assert(math.abs(a-b)<1e-7,string.format("Expected %g, got %g",b,a))
end
local devices={
 drivetrain={bus=1,allocation=30},turret={bus=1,allocation=20},weapon={bus=1,allocation=30},
 sensor0={bus=2,allocation=10},sensor45={bus=2,allocation=65},
}
Allocation.adjust(devices,"weapon",50)
near(devices.drivetrain.allocation,30);near(devices.turret.allocation,20);near(Allocation.total(devices,1),100)
Allocation.adjust(devices,"weapon",60)
near(devices.drivetrain.allocation,25);near(devices.turret.allocation,15);near(devices.weapon.allocation,60)
Allocation.adjust(devices,"weapon",40)
near(devices.drivetrain.allocation,25);near(devices.turret.allocation,15);near(Allocation.total(devices,1),80)
near(Allocation.total(devices,2),75)
assert(not Allocation.assign(devices,"weapon",2,2) and devices.weapon.bus==1)
assert(Allocation.assign(devices,"turret",2,2) and devices.turret.bus==2)
near(Allocation.total(devices,1),65);near(Allocation.total(devices,2),90)
Allocation.adjust(devices,"sensor0",30)
near(devices.sensor0.allocation,30);near(devices.sensor45.allocation,60);near(devices.turret.allocation,10)
near(Allocation.total(devices,1),65)

local limited={
 aim={bus=1,allocation=30,minimum=28},
 drive={bus=1,allocation=30,minimum=10},
 active={bus=1,allocation=40,maximum=80},
}
Allocation.adjust(limited,"active",100)
near(limited.aim.allocation,28);near(limited.drive.allocation,10);near(limited.active.allocation,62)
near(Allocation.total(limited,1),100)
Allocation.adjust(limited,"active",10)
Allocation.adjust(limited,"drive",-10)
near(limited.drive.allocation,10)
Allocation.adjust(limited,"active",100)
near(limited.active.allocation,62)
local cap={only={bus=1,allocation=12,maximum=40}}
Allocation.adjust(cap,"only",100)
near(cap.only.allocation,40)

local profile=Components.default("Boomer")
local draft={allocations={drivetrain=25,turret=20,weapon=30,scanners=25},tuning={weapon=0,scanners=0}}
local wide=assert(Hardware.fromCategories(draft,profile,"Bunny"))
draft.tuning.weapon=1;draft.tuning.scanners=1
local focused=assert(Hardware.fromCategories(draft,profile,"Bunny"))
for name,device in wide.devices do near(device.allocation,focused.devices[name].allocation) end
local rateSlow,_,velocityFast=Hardware.weaponStats(wide,profile)
local rateFast,_,velocitySlow=Hardware.weaponStats(focused,profile)
assert(velocityFast>velocitySlow and Timing.interval(profile.Weapon,rateSlow)>Timing.interval(profile.Weapon,rateFast))
for _,angle in Hardware.Angles do
 local id="sensor"..angle
 assert(wide.devices[id].coneWidth>focused.devices[id].coneWidth and wide.devices[id].range<focused.devices[id].range)
end
local grouped=Allocation.categoryDevices(draft,25)
grouped.scanners.minimum=5
for index=1,500 do
 Allocation.adjust(grouped,"weapon",(index*17.137)%100)
 Allocation.adjust(grouped,"scanners",(index*9.961)%100)
 for name,device in grouped do
  assert(device.allocation>=0 and device.allocation<=100)
  draft.allocations[name]=device.allocation
 end
 assert(Hardware.fromCategories(draft,profile,"Bunny"))
 assert(Allocation.total(grouped,1)<=100+1e-8 and draft.tuning.weapon==1 and draft.tuning.scanners==1)
end
local withMesh=Allocation.categoryDevices({allocations={drivetrain=37,weapon=36,retaliatorMesh=27}},25)
Allocation.adjust(withMesh,"weapon",100)
near(withMesh.retaliatorMesh.allocation,25);near(withMesh.weapon.allocation,75)
Allocation.adjust(withMesh,"retaliatorMesh",0)
near(withMesh.retaliatorMesh.allocation,0);near(Allocation.total(withMesh,1),75)
print("Bus allocation, redistribution, device tuning and bus assignment passed")
