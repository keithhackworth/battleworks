local Hardware=require("BWChassis")
local Components=require("VehicleComponents")
local Simulation=require("TankSimulation")
local Windup=require("WeaponWindup")
local Gatling=require("RattlerWeapon")
local Projectiles=require("ProjectileSimulation")
local Self=require("BWSelfState")
local Devices=require("BWDevices")
local Manual=require("ManualScanner")
local Scan=require("DirectionalScanner")
local Geometry=require("ScannerGeometry")
local Execution=require("BWExecution")
local Parser=require("BWParser")
local Command=require("InputCommand")
local Controller=require("BWController")
local Timing=require("WeaponTiming")
local count=0
local function check(ok,message) assert(ok,message);count+=1 end
local function near(a,b) return math.abs(a-b)<1e-7 end
local function draft(drive,turret,weapon,scanner,bias)
 return {allocations={drivetrain=drive,turret=turret,weapon=weapon,scanners=scanner},tuning={weapon=bias,scanners=bias}}
end
local boomer=Components.get("Boomer")
local function compile(profile,drive,turret,weapon,scanner,bias)
 return assert(Hardware.fromCategories(draft(drive,turret,weapon,scanner,bias),profile,"Bunny"))
end
local mixedProfile,mixedConfig
do
 local catalog=Components.copy(require("ComponentCatalog"))
 local front=Components.copy(catalog["sensor.standard"])
 front.Id="sensor.fixture_front";front.Properties.Range=200;front.Properties.ConeWidth=8
 local side=Components.copy(catalog["sensor.standard"])
 side.Id="sensor.fixture_side";side.Properties.Range=100;side.Properties.ConeWidth=25
 catalog[front.Id]=front;catalog[side.Id]=side
 local assembly=Components.classAssembly("Bunny","mobility.wheels","weapon.cannon")
 assembly.Sensors={[0]=front.Id,[90]=side.Id}
 local profile=Components.resolve(assembly,catalog)
 local config=compile(profile,0,0,0,30,.5)
 mixedProfile,mixedConfig=profile,config
 local a,b=config.devices.sensor0,config.devices.sensor90
 check(a.range>b.range and a.coneWidth<b.coneWidth and a.allocation==b.allocation,
  "shared Garage tuning preserves installed front and side geometry")
end
check(not Hardware.fromCategories(draft(30,30,30,30,.5),boomer,"Bunny"),"overallocated master bus is rejected")
check(not Hardware.fromCategories(draft(30,0,20,50,0/0),boomer,"Bunny"),"invalid tuning is rejected")
check(not Hardware.fromCategories(draft(0,0,math.huge,0,.5),boomer,"Bunny"),"invalid master power is rejected")
local legacy=Hardware.forTank("Rattler")
local converted=Hardware.categoryDraft(legacy)
local sum=0;for _,n in converted.allocations do sum+=n end
check(near(sum,100) and converted.tuning.weapon==.5 and converted.tuning.scanners==.5,"legacy multibus reservations normalize into a balanced single budget")
local public=Hardware.playgroundDefault(boomer)
check(near(public.allocations.scanners,800/11) and near(public.devices.sensor315.allocation,100/11) and Hardware.validate(public),"public default retains eight equal subdivisions and four categories")
local twoLenses=Components.copy(require("VehicleAssemblies").Boomer)
twoLenses.Sensors={[0]="sensor.standard",[180]="sensor.standard"}
local partial=compile(Components.resolve(twoLenses),0,0,0,40,.5)
check(partial.devices.sensor0.allocation==20 and partial.devices.sensor180.allocation==20 and partial.devices.sensor45==nil,"scanner budget is divided only among installed physical lenses")
local oneLens=Components.copy(twoLenses)
oneLens.Sensors[180]=nil
local singleScanner=Components.resolve(oneLens)
for _,anchor in {{5,5},{30,90},{50,110},{100,180}} do
 local master,cone=anchor[1],anchor[2]
 for _,bias in {0,.5,1} do
  local config=compile(singleScanner,0,0,0,master,bias)
  check(Hardware.validate(config) and near(config.devices.sensor0.coneWidth,cone*(1-.25*bias)),"single scanner aperture follows its full power and slider position")
  check(config.devices.sensor0.allocation==master,"one scanner receives the entire array budget")
 end
end
local wideAngle=compile(singleScanner,0,0,0,100,0).devices.sensor0.coneWidth
for _,anchor in {{0,0,40},{30,.5,100},{50,.5,120},{100,1,200}} do
 local config=compile(singleScanner,0,0,0,anchor[1],anchor[2])
 check(Hardware.validate(config) and near(config.devices.sensor0.range,anchor[3]),"scanner range matches calibration")
end
check(Geometry.inCone(0,0,Vector3.new(1,0,-.01),wideAngle) and not Geometry.inCone(0,0,Vector3.new(1,0,.01),wideAngle),"wide cone reaches the sides and excludes targets behind it")
for _,bias in {0,.5,1} do
 for _,kind in {"Boomer","Rattler"} do
  local profile=Components.get(kind)
  local low=compile(profile,5,5,10,10,bias)
  local high=compile(profile,5,5,40,40,bias)
  local rate,windup,speed=Hardware.weaponStats(low,profile)
  local highRate,highWindup,highSpeed=Hardware.weaponStats(high,profile)
  check(rate<highRate and windup<highWindup and speed<highSpeed,"all weapon capabilities improve with master power")
  local before,after=low.devices.sensor0,high.devices.sensor0
  check(before.range<after.range and before.coneWidth<after.coneWidth,"both scanner capabilities improve with master power")
  check(after.range>=40 and after.range<=200 and after.coneWidth>0 and after.coneWidth<=180,"scanner remains within useful limits")
  check(highSpeed>=.65*profile.Weapon.ShellSpeed and highSpeed<=profile.Weapon.ShellSpeed,"projectile speed stays within useful limits")
  check(after.allocation==5 and high.devices.sensor315.allocation==5 and high.devices.sensor0.bus==1,"40 percent array grants five percent per physical mount")
  check(near(Hardware.driveRates(profile,Hardware.effective(low,"drivetrain",profile)),15),"five percent retains the drivetrain anchor")
 end
end
local narrow=compile(boomer,5,5,40,40,1)
local wide=compile(boomer,5,5,40,40,0)
check(narrow.devices.sensor0.range>wide.devices.sensor0.range and narrow.devices.sensor0.coneWidth<wide.devices.sensor0.coneWidth,"range competes with cone")
local rate,windup,speed=Hardware.weaponStats(narrow,boomer)
local otherRate,otherWindup,otherSpeed=Hardware.weaponStats(wide,boomer)
check(rate>otherRate and speed<otherSpeed and windup==otherWindup,"weapon rate competes with speed without changing master windup")
local _,_,speedAtLimit=Hardware.weaponStats(compile(boomer,0,0,100,0,0),boomer)
local rateAtLimit=Hardware.weaponStats(compile(boomer,0,0,100,0,1),boomer)
check(speedAtLimit==boomer.Weapon.ShellSpeed and Timing.interval(boomer.Weapon,rateAtLimit)==boomer.Weapon.Cooldown,"full master power reaches each respective weapon mechanical cap")
local state=Simulation.new(Vector3.zero,"Boomer")
local tank={state=state,hardware=narrow}
Controller.applyHardware(tank)
local stateReading=Self.read("get_tank_state",state,narrow,0)
check(stateReading.bus.bus_count==1 and stateReading.bus.allocations.scanners==40 and stateReading.bus.tuning.scanners==1,"inspection reports canonical allocations")
check(near(stateReading.scanners[1].effective_range,narrow.devices.sensor0.range) and stateReading.scanners[1].effective_cone_degrees==narrow.devices.sensor0.coneWidth,"inspection reports the same scan geometry as dispatch")
check(near(stateReading.turret.effective_rotation_speed,math.deg(boomer.Turret.TraverseSpeed*state.turretPerformance)),"turret observation agrees with applied power")
local nozzle=Command.neutral();nozzle.fire=true
local pending=assert(Windup.begin(state,nozzle))
check(near(pending.remaining,stateReading.weapon.readiness.effective_preparation_seconds) and near(state.cooldown,stateReading.weapon.readiness.effective_fire_interval_seconds),"cannon uses actual published windup and reload")
local bullet=Projectiles.new(Vector3.zero,Vector3.new(0,0,-1),{},boomer.Weapon,0,{speed=state.projectileSpeed})
check(bullet.speed==stateReading.weapon.projectile_speed and Self.read("get_weapon_speed",state,narrow,0).speed==bullet.speed,"effective speed is used by projectile and both BW reads")
local rattler=Components.get("Rattler")
local gatlingConfig=compile(rattler,0,0,60,40,1)
local heat=Gatling.new(rattler.Weapon)
local gatlingRate,_,gatlingSpeed=Hardware.weaponStats(gatlingConfig,rattler)
check(Gatling.step(heat,true,true,.01,gatlingRate) and near(heat.shotClock,rattler.Weapon.Cooldown/gatlingRate),"Gatling cadence uses weapon tuning")
heat.heat=rattler.Weapon.MaxHeat
check(not Gatling.step(heat,true,true,.01,gatlingRate) and heat.cooldown==rattler.Weapon.OverheatCooldown,"Gatling retains mechanical overheat recovery")
local weak=compile(rattler,0,0,.001,0,.5)
local weakPower=Hardware.weaponStats(weak,rattler)
local weakHeat=Gatling.new(rattler.Weapon)
Gatling.step(weakHeat,true,true,.01,weakPower)
check(weakHeat.shotClock==Timing.interval(rattler.Weapon,weakPower),"very low-power timing respects the shared mechanical timer bound")
check(Projectiles.new(Vector3.zero,Vector3.new(0,0,-1),{},rattler.Weapon,0,{speed=gatlingSpeed}).speed==gatlingSpeed,"Gatling keeps physical projectile launch")
local disabled=compile(boomer,0,0,0,0,.5)
check(Hardware.validate(disabled) and disabled.devices.sensor0.coneWidth==0,"disabled array reports zero aperture")
local off={state=Simulation.new(Vector3.zero,"Boomer"),hardware=disabled}
Controller.applyHardware(off)
check(off.state.projectileSpeed==0 and off.state.turretPerformance==0 and off.state.drivePerformance==0 and not Windup.begin(off.state,nozzle),"zero power disables actuation and weapon")
local queue=Devices.new(disabled,off.state)
check(queue:submit("sensor0",{op="Scanner",value=0},0,1).reason=="deviceDisabled","zero-power array rejects BW scans")
local lowScanPower=compile(boomer,0,0,0,5,.5)
local scannerProgram=assert(Parser.parse("sector = 0\nobservation = Scanner(sector * 45)\nfinished_scan = true"))
local runtime=Execution.new(scannerProgram,state,{scan=function() return nil,"scannerBudgetExceeded" end},lowScanPower)
runtime:step(state,.1)
local waiting=runtime:diagnostics()
check(waiting.threads[1].waiting=="scan" and waiting.devices.sensor0.active.acquisitionRemaining>4,"a 5% array shows a roughly four-second pending scan")
for _=1,44 do runtime:step(state,.1) end
check(runtime.variables.finished_scan and runtime.variables.observation.reason=="scannerBudgetExceeded","a scan budget rejection resumes the waiting BW program with a failure result")
local manualCalls=0
local function scan() manualCalls+=1 end
Manual.step(off,true,0,.01,scan,function()end)
Manual.step(off,true,1,.01,scan,function()end)
check(manualCalls==0,"zero-power array cannot scan manually")
Manual.step(tank,true,0,.01,scan,function()end)
check(manualCalls==0,"manual radar waits for tuned acquisition")
Manual.step(tank,true,2,.01,scan,function()end)
check(manualCalls==8,"all physical manual scanning directions remain available")
local world={GetPartBoundsInRadius=function()return {}end,Raycast=function()return nil end}
local result=assert(Scan.new(world,function()return {},{},{}end):execute(tank,0,1,narrow.devices.sensor0)).value
check(result.range==stateReading.scanners[1].effective_range and result.cone_degrees==stateReading.scanners[1].effective_cone_degrees,"scanner uses exact configured geometry and emits effective metadata")
local copy=Hardware.copy(narrow)
check(copy.tuning.weapon==1 and copy.allocations.scanners==40 and copy.devices.sensor0~=narrow.devices.sensor0,"diagnostic copy preserves resolved configuration")
print("Bus configuration and live device tuning passed: "..count.." assertions")

local Garage=require("ShellGarage")
local created={}
local oldCreate=Instance.new
Instance.new=function(class)local obj=oldCreate(class);created[#created+1]=obj;return obj end
local saved
local function request(action,id,value)
 if action=="Read" then
  return {ok=true,choices={{id="Boomer/weapon.cannon",kind="Boomer",weapon="weapon.cannon",tier="Bunny",draft=draft(15,10,25,30,.5)}}}
 end
 saved=assert(Hardware.fromCategories(value,boomer,"Bunny"))
 return {ok=true,draft=Hardware.categoryDraft(saved)}
end
local view=Garage.new({parent=Instance.new("Frame"),home=function()end,garageRequest=request});view:enter()
local function live(item)
 while item do
  if item.destroyed then return false end
  item=item.Parent
 end
 return true
end
local function findChild(parentName,kind)
 for _,item in created do
  if item.Parent and item.Parent.Name==parentName and live(item) and kind(item) then return item end
 end
end
local function slider(parentName)
 return findChild(parentName,function(item)return item.Name=="Slider" end)
end
do
 local card=Instance.new("Frame");card.Name="MixedLensCard"
 require("HardwareDeviceViews").scanners(card).update(mixedConfig,mixedProfile)
 local front=findChild(card.Name,function(item) return item.Text and item.Text:find("^0°  ·  %d") end)
 local side=findChild(card.Name,function(item) return item.Text and item.Text:find("^90°  ·  %d") end)
 local empty=findChild(card.Name,function(item) return item.Text=="45°  ·  Empty" end)
 check(front and side and empty and front.TextColor3~=side.TextColor3,
  "the scanner card distinguishes front and side results and labels empty mounts")
end
do
 local assembly=Components.classAssembly("Scorpion","mobility.wheels","weapon.cannon")
 local profile=Components.resolve(assembly)
 local settings=draft(0,0,0,40,.5)
 settings.wiring={}
 for bus,angle in Hardware.Angles do settings.wiring["sensor"..angle]={bus=bus,allocation=5} end
 local before=assert(Hardware.fromCategories(settings,profile,profile.Computer.Tier))
 settings.wiring.sensor0.allocation=100
 local after=assert(Hardware.fromCategories(settings,profile,profile.Computer.Tier))
 local reloaded=assert(Hardware.fromCategories(Hardware.categoryDraft(after),profile,profile.Computer.Tier))
 local card=Instance.new("Frame");card.Name="IndependentLensCard"
 local view=require("HardwareDeviceViews").scanners(card)
 view.update(before,profile)
 local function read(prefix)
  for _,item in created do
   if not item.Text or item.Text:find(prefix,1,true)~=1 then continue end
   local parent=item.Parent
   while parent and parent~=card do parent=parent.Parent end
   if parent==card then return item end
  end
  error("Missing scanner readout "..prefix)
 end
 local front,side,rings=read("0°  ·"),read("90°  ·"),read("Rings")
 local frontText,sideText,ringsText=front.Text,side.Text,rings.Text
 view.update(after,profile)
 check(front.Text~=frontText and side.Text==sideText and rings.Text==ringsText,
  "increasing front allocation changes its plotted coverage with fixed rings and side readouts")
 check(after.devices.sensor0.range>before.devices.sensor0.range and after.devices.sensor0.coneWidth>before.devices.sensor0.coneWidth,
  "a 100% front lens gains effective range and aperture")
 for _,angle in Hardware.Angles do
  local name="sensor"..angle
  local old,new,reopened=before.devices[name],after.devices[name],reloaded.devices[name]
  if angle~=0 then
   check(new.allocation==5 and old.range==new.range and old.coneWidth==new.coneWidth,
    "unmodified scanners retain their 5% coverage")
  end
  check(new.bus==reopened.bus and new.range==reopened.range and new.coneWidth==reopened.coneWidth,
   "reload preserves independent lens coverage and bus")
 end
end
do
 local assembly=Components.classAssembly("Bunny","mobility.tracks","weapon.cannon")
 local bunny=Components.resolve(assembly)
 local draft=Hardware.categoryDraft(Hardware.forTank(bunny))
 draft.allocations={drivetrain=25,turret=25,weapon=25,scanners=23}
 draft.tuning.scanners=0
 local original=assert(Hardware.fromCategories(draft,bunny,"Bunny"))
 for _,angle in {0,45,90,315} do
  local lens=original.devices["sensor"..angle]
  check(near(lens.allocation,5.75) and near(lens.range,79.42857142857143) and near(lens.coneWidth,66.2),
   "four Bunny scanners at 23% keep the original Wide Scan coverage")
 end

 check(Hardware.placeScanner(draft,original,45,false),"the selected lens can be lifted")
 local parked=assert(Hardware.fromCategories(draft,bunny,"Bunny"))
 check(not parked.devices.sensor45 and parked.scannerAngles["45"]==-1,"removing a lens clears its bearing without changing ownership")
 local focused=assert(Hardware.fromCategories(Hardware.categoryDraft(parked),bunny,"Bunny"))
 local focusDraft=Hardware.categoryDraft(focused)
 for _,angle in {90,315} do
  check(Hardware.placeScanner(focusDraft,focused,angle,false),"remaining scanner can be lifted")
  focused=assert(Hardware.fromCategories(focusDraft,bunny,"Bunny"))
 end
 local lone=focused.devices.sensor0
 check(focused.allocations.scanners==original.allocations.scanners and lone.allocation==original.allocations.scanners
  and lone.range>original.devices.sensor0.range and lone.coneWidth>original.devices.sensor0.coneWidth,
  "one placed lens gets the entire unchanged shared allocation and improved effective geometry")
 check(lone.acquisition==original.devices.sensor0.acquisition,"redistribution leaves physical acquisition timing intact")
 check(Hardware.placeScanner(focusDraft,focused,45,true),"restoring a scanner shares the same power again")
 local shared=assert(Hardware.fromCategories(focusDraft,bunny,"Bunny"))
 check(near(shared.devices.sensor0.allocation,lone.allocation/2) and shared.devices.sensor0.range<lone.range,
  "replacing a scanner divides the unchanged allocation and geometry")
 local idleDraft=Hardware.categoryDraft(focused)
 check(Hardware.placeScanner(idleDraft,focused,0,false),"the final scanner can be lifted")
 local idle=assert(Hardware.fromCategories(idleDraft,bunny,"Bunny"))
 check(not idle.devices.sensor0 and idle.allocations.scanners==original.allocations.scanners,
  "parking all scanners keeps the array allocation available for re-placement")
 check(Hardware.placeScanner(idleDraft,idle,0,true),"a lens can resume on the still-configured bus")
 local resumed=assert(Hardware.fromCategories(idleDraft,bunny,"Bunny"))
 check(resumed.devices.sensor0.allocation==lone.allocation and resumed.devices.sensor0.range==lone.range,
  "a re-placed lens immediately receives the retained allocation")


 local loadedParked=assert(Hardware.fromCategories(Hardware.categoryDraft(parked),bunny,"Bunny"))
 check(not loadedParked.devices.sensor45 and loadedParked.scannerAngles["45"]==-1,
  "save and reload keep a removed scanner available for placement")
 check(Hardware.placeScanner(draft,parked,180,true),"a removed lens can be placed at an empty bearing")
 local moved=assert(Hardware.fromCategories(draft,bunny,"Bunny"))
 check(not moved.devices.sensor45 and moved.devices.sensor180~=nil,"moving redirects the configured scanner device")
 local sensor,mount=Hardware.scannerAt(moved,bunny,180)
 check(mount==45 and sensor==bunny.Sensors[45] and not Hardware.scannerAt(moved,bunny,45),
  "runtime lookup uses actual installed equipment at its new angle")
 local testTank={state=Simulation.new(Vector3.zero,"Boomer",nil,assembly),hardware=moved}
 local scene=Scan.new(world,function()return {},{},{}end)
 local acquired=scene:execute(testTank,180,1,moved.devices.sensor180)
 check(acquired and acquired.value.sensor==180 and select(2,scene:execute(testTank,45,1))=="deviceUnavailable",
  "the authoritative scanner samples the new bearing and rejects the previous bearing")
 check(not Hardware.placeScanner(draft,moved,225,true),"a full scanner array cannot create a fifth lens")
 draft.scannerAngles={["45"]=90}
 check(select(2,Hardware.fromCategories(draft,bunny,"Bunny"))=="duplicateScannerAngle","server rejects overlapping directions")
 draft.scannerAngles={["135"]=180}
 check(select(2,Hardware.fromCategories(draft,bunny,"Bunny"))=="invalidScannerAngles","server rejects moving an uninstalled lens")
end
local scanner=assert(slider("Allocation_scanners"))
local tuning=assert(slider("Device_scanners"))
local thumb
for _,item in created do if item.Parent==tuning and item.Name=="Thumb" then thumb=item;break end end
local scannerTip=assert(findChild("Device_scanners",function(item)
 return item.ClassName=="TextLabel" and item.Text and item.Text:find("^Range ")
end))
local initial=scannerTip.Text
local input={UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.new(640,0,0)}
scanner.InputBegan:Fire(input)
check(scannerTip.Text~=initial and thumb.Position.X.Scale==.5,"master drag updates calculated tooltip while preserving the tuning thumb")
UIS.InputEnded:Fire(input)
local save,meshButton
for _,button in view.buttons do
 if button.Name=="SaveBus" then save=button elseif button.Name=="RetaliatorMesh" then meshButton=button end
end
save.Activated:Fire()
check(saved and saved.allocations.scanners==100 and near(saved.allocations.drivetrain,0) and near(saved.allocations.turret,0)
 and near(saved.allocations.weapon,0) and saved.tuning.scanners==.5,"Garage redistributes the bus budget and saves the same configuration the server compiles")
check(scannerTip.Text==string.format("Range %.1f studs\nAperture %.1f°",saved.devices.sensor0.range*saved.devices.sensor0.distancePercent/100,saved.devices.sensor0.coneWidth),"Garage tooltip equals server effective lens geometry")
assert(findChild("Device_scanners",function(item)return item.Name=="RemoveScanner" end)).Activated:Fire()
local function dot(angle)
 for _,item in created do if live(item) and item.Name=="ScannerDot"..angle then return item end end
end
assert(dot(45)).Activated:Fire()
check(dot(45).Text=="+","the radar marks the removed bearing as empty")
assert(findChild("Device_scanners",function(item)return item.Name=="PlaceScanner" end)).Activated:Fire()
assert(dot(45)).Activated:Fire()
check(dot(45).Text=="●","the radar places the available lens")
assert(dot(45)).Activated:Fire()
save.Activated:Fire()
check(saved.scannerAngles["45"]==-1 and not saved.devices.sensor45 and saved.allocations.scanners==100
 and saved.devices.sensor0.allocation>100/8,"the Bus radar saves a removed lens and shares the same budget among remaining lenses")
assert(dot(45)).Activated:Fire()
save.Activated:Fire()
check(saved.devices.sensor45~=nil,"placing the lens again restores its scanner device")
input.Position=Vector3.new(scanner.AbsolutePosition.X,0,0)
scanner.InputBegan:Fire(input);UIS.InputEnded:Fire(input)
meshButton.Activated:Fire()
local meshSlider=slider("Allocation_retaliatorMesh")
check(meshSlider~=nil,"equipping the Mesh opens its bus allocation slider")
input.Position=Vector3.new(meshSlider.AbsolutePosition.X+.25*meshSlider.AbsoluteSize.X,0,0)
meshSlider.InputBegan:Fire(input);UIS.InputEnded:Fire(input)
save.Activated:Fire()
check(saved.allocations.retaliatorMesh==25 and Hardware.retaliatorOperational(saved),"the Garage equips and powers the actual device")
meshButton.Activated:Fire();save.Activated:Fire()
check(not slider("Allocation_retaliatorMesh") and saved.devices.retaliatorMesh==nil,"the Garage removes the device and frees its bus allocation")
view:destroy();Instance.new=oldCreate
print("Garage dynamic preview and save passed")
