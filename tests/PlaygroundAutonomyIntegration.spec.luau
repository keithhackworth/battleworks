local Terrain=require("PlaygroundTerrain")
local terrain=Terrain.create(Terrain.DefaultSize)
local westZone=terrain.configurationZones[1]
local live={}
local runtimeTanks={}
local BW=require("BWController");local bwInput=BW.input
BW.input=function(tank,...)if tank.personality then runtimeTanks[tank.personality.id]=tank end;return bwInput(tank,...)end
local Sim=require("TankSimulation");local step=Sim.step
Sim.step=function(state,...)if state.personalityId then live[state.personalityId]=state end;return step(state,...)end
advance(4);Sim.step=step;BW.input=bwInput
check(network:GetAttribute("BuildRevision")=="playground-15-auto-v4","startup exposes the packaged revision to connected clients")
local arenaNode
for _,p in created do if p.Name=="Arena"then arenaNode=p end end
check(arenaNode:GetAttribute("StartupLayout")=="ProvingGround"and arenaNode:GetAttribute("StartupPublicTanks")==15 and arenaNode:GetAttribute("StartupAutoTanks")==15,"ready diagnostic reports actual proving layout and live public pool")
local Hardware=require("BWChassis")
local Components=require("VehicleComponents")
local signature={P04="turret",P06="drivetrain",P07="scanners",P10="scanners",P15="scanners"}
local unused={P02="scanners",P03="drivetrain"}
local function checkRoll(personality,actual)
 local total=0
 for _,category in Hardware.Categories do
  local points=actual.allocations[category]
  check(points%1==0 and (if category==unused[personality] then points==0 else points>=5),"whole bus points honor unused devices and active minimum")
  total+=points
 end
 check(total==100 and Hardware.validate(actual),"spawn hardware uses one validated 100-point bus")
 if signature[personality] then
  check(actual.allocations[signature[personality]]==75,"signature device receives 75 points")
 end
 local scannerTotal=0
 for _,angle in Hardware.Angles do scannerTotal+=actual.devices["sensor"..angle].allocation end
 check(math.abs(scannerTotal-actual.allocations.scanners)<1e-8,"the eight lenses share the array allocation")
end
local boxes={};local ids={};local names={};local generalistLeads={}
for _,p in created do if p.Name=="TankHitbox"and not p.destroyed then boxes[p:GetAttribute("TankId")]=p end end
for id,s in snapshots do
 table.insert(ids,id);check(s.public and s.controlMode=="Auto"and s.bwRunning,"all default public tanks start autonomous")
 check(not Terrain.inCourse(terrain,s.position,8),"public tanks spawn clear of the course")
 check(not names[s.personalityId],"one independently assigned personality per tank");names[s.personalityId]=true
 check(require("VehicleComponents").get(live[s.personalityId]).Computer.Tier=="Bunny","single-thread computer")
 local hardware=runtimeTanks[s.personalityId].hardware
 checkRoll(s.personalityId,hardware)
 if not signature[s.personalityId] and not unused[s.personalityId] then
  for category,points in hardware.allocations do
   if points>=50 and points<=70 then generalistLeads[category]=true end
  end
 end
end
for _,category in Hardware.Categories do check(generalistLeads[category],"initial generalists cover every lead category")end
table.sort(ids);check(#ids==15,"default pool has all fifteen personalities")
for i,id in ids do
 local s=snapshots[id]
 check(Terrain.safe(terrain,s.position,7),"random spawn is safe solid land")
 for j=i+1,#ids do check((s.position-snapshots[ids[j]].position).Magnitude>=14,"random pool spawns do not overlap")end
end
local reboot=runtimeTanks.P15;local oldRuntime=reboot.bw
oldRuntime.elapsed=180
advance(3)
check(not reboot.state.bwRunning and reboot.state.controlMode=="Auto","native180s execution guard still stops autonomous invocation")
advance(65)
check(reboot.bw~=oldRuntime and reboot.state.bwRunning,"Auto restarts a fresh bounded invocation after timeout")
local a,b=ids[1],ids[2]
local function enter(player,id,requestId)
 local s=snapshots[id];roots[player.UserId].CFrame=CFrame.new(s.position+Vector3.new(0,3,0))
 remote.OnServerEvent:Fire(player,"Enter",requestId,id,s.controlEpoch)
 advance(4)
end
local injured=runtimeTanks[snapshots[a].personalityId]
injured.state.health=25;injured.state.damageByWeapon={Cannon=75};injured.state.immobilized=true;injured.state.immobilizedRemaining=2
injured.state.cooldown=2
local beforeEntry=injured.state.position;local entryGeneration=injured.state.generation
enter(first,a,1)
check(snapshots[a].health==require("VehicleComponents").get(injured.state).Chassis.Health and not snapshots[a].immobilized,"successful entry restores actual chassis max HP and clears damage immobilization")
check(injured.state.cooldown>1 and injured.state.generation==entryGeneration and (injured.state.position-beforeEntry).Magnitude<1,"entry repair preserves cooldown/generation/location")
check(controls[101].selected==a and controls[101].controlMode=="Manual"and not snapshots[a].bwRunning,"entry automatically selects Manual and terminates personality")
local epoch=controls[101].epoch
local cfg
for _,event in privateRuntime do if event.recipient==first and event.args[1]==a then cfg=event.args[2].configuration end end
-- Use the actual diagnostics emitted by the production server.
if not cfg then advance(15);for _,event in privateRuntime do if event.recipient==first and event.args[1]==a then cfg=event.args[2].configuration end end end
local actualSource
for _,event in privateRuntime do if event.recipient==first and event.args[1]==a and event.args[2].source then actualSource=event.args[2].source end end
check(actualSource and actualSource.kind=="Personality"and actualSource.text==runtimeTanks[snapshots[a].personalityId].personality.source,"occupied tank privately delivers exact expanded personality source even after entering Manual")
check(actualSource.text:find("function travel(",1,true)and actualSource.text:find("# P01 Marauder",1,true)and require("BWParser").parse(actualSource.text),"Marauder source is one complete valid public BW program with travel definition and personality body")
check(cfg and cfg.tier=="Bunny"and Hardware.validate(cfg),"real diagnostic configuration is valid Bunny hardware")
for name,device in cfg.devices do
 check(device.bus==1 and device.allocation==injured.spawnHardware.devices[name].allocation,"diagnostics report the current rolled allocation")
end

remote.OnServerEvent:Fire(second,"Auto",1,a,epoch);advance(3)
check(snapshots[a].controlMode=="Manual","nonoccupant cannot change control mode")
injured.state.health=60
remote.OnServerEvent:Fire(second,"Enter",2,a,epoch);advance(3)
check(snapshots[a].health==60,"failed entry cannot repair an occupied tank")
-- Allow action cooldown without stepping physics to avoid incidental combat.
local oldClock=os.clock;local wall=oldClock()+1;os.clock=function()return wall end
remote.OnServerEvent:Fire(first,"Auto",2,a,epoch);advance(4)
check(controls[101].controlMode=="Auto"and snapshots[a].bwRunning and snapshots[a].health==60,"mode change starts personality without granting another repair")
local autoEpoch=controls[101].epoch
check(autoEpoch>epoch,"mode change fences old manual packets")
local move=require("InputCommand").neutral();move.throttle=1;move.fire=true
input.OnServerEvent:Fire(first,move,a,epoch);advance(3)
check(snapshots[a].controlMode=="Auto","stale manual lease cannot seize autonomous control")
wall+=1;remote.OnServerEvent:Fire(first,"Manual",3,a,autoEpoch);advance(4)
check(controls[101].controlMode=="Manual"and not snapshots[a].bwRunning,"Manual stops all BW work")
wall+=1
-- Move to safe land before testing the established exit/ejection path.
live[snapshots[a].personalityId].position=Vector3.new(110,0,-17)
remote.OnServerEvent:Fire(first,"Exit",4,a,controls[101].epoch);advance(4)
check(not controls[101].selected and snapshots[a].controlMode=="Auto"and snapshots[a].bwRunning,"vacating restores personality without ownership")
enter(first,b,5)
check(controls[101].selected==b and snapshots[b].controlMode=="Manual","switching tanks always returns to Manual")
local generation=snapshots[b].generation;local personality=snapshots[b].personalityId
local previous=runtimeTanks[personality].spawnHardware.allocations
royale:release(royale.members[101],"Test vacates tank before autonomous death.",false,true)
local execution=network:FindFirstChild("PlaygroundBWExecution")
BW.input=function(tank,...)if tank.id==b then runtimeTanks[personality]=tank end;return bwInput(tank,...)end
-- The offline runner has a fixed heap. Age the wreck with interpreters paused,
-- then resume them to check that the replacement actually runs its personality.
execution.OnServerEvent:Fire(first,false)
live[personality].health=0;advance(305)
execution.OnServerEvent:Fire(first,true);advance(5);BW.input=bwInput
local replacement=runtimeTanks[personality].spawnHardware
checkRoll(personality,replacement)
local changed=false
for _,category in Hardware.Categories do if previous[category]~=replacement.allocations[category] then changed=true end end
check(changed,"replenishment rerolls the bus while preserving the personality's rules")
check(snapshots[b].generation>generation and snapshots[b].personalityId==personality and snapshots[b].controlMode=="Auto"and snapshots[b].bwRunning,"replenishment preserves personality and starts Auto with fresh state")
check(not royale.members[101].tank,"unoccupied autonomous replacement remains available")
enter(second,a,3)
runtimeTanks[snapshots[a].personalityId].state.position=Vector3.new(110,0,-12)
players.PlayerRemoving:Fire(second);advance(4)
check(not snapshots[a].occupantUserId and snapshots[a].controlMode=="Auto"and snapshots[a].bwRunning,"disconnect releases tank back to Auto")
check(execution and execution:GetAttribute("Enabled")==true,"Studio starts with live BW execution ON")
local auto=runtimeTanks[snapshots[a].personalityId]
local manual=runtimeTanks[snapshots[b].personalityId]
roots[101],humanoids[101]=character(first)
first.CharacterAdded:Fire(first.Character)
wall+=1;enter(first,b,6)
check(controls[101].selected==b and manual.state.controlMode=="Manual","manual tank is occupied during the diagnostic")
auto.state.position=Vector3.new(110,0,-17)
check(BW.start(auto,"marker = 42\nforward()\nlook = Scanner(0)\nwait_for_clock(get_clock().time + 10)"),"fixture schedules persistent drive, scan and clock wait")
local runtime=auto.bw
for _=1,40 do
 if auto.tickCommand.throttle>0 and runtime.scanCount>0 then break end
 advance(1)
end
check(auto.tickCommand.throttle>0 and runtime.scanCount==1,"continuous BW drive and scanner request are active before pause")
local pending={remaining=0.5};auto.pendingShot=pending
local tankState,hardware,health=auto.state,auto.hardware,auto.state.health
local elapsed,clock,completed=runtime.elapsed,runtime.time,runtime.devices.devices.sensor0.scanSuccesses
local shotsBefore=auto.state.weaponShotSerial
execution.OnServerEvent:Fire({UserId=first.UserId},false)
execution.OnServerEvent:Fire(first,"false")
check(execution:GetAttribute("Enabled")==true,"toggle rejects a different sender object and non-boolean input")
execution.OnServerEvent:Fire(first,false)
check(execution:GetAttribute("Enabled")==false and auto.tickCommand.throttle==0 and not auto.tickCommand.fire,"server OFF immediately clears autonomous intent")
local manualInput=require("InputCommand").neutral();manualInput.throttle=1;manualInput.turretX=.5
wall+=1
input.OnServerEvent:Fire(first,manualInput,b,controls[101].epoch)
advance(55)
check(auto.state==tankState and auto.hardware==hardware and auto.state.health==health and auto.bw==runtime and runtime.variables.marker==42,"OFF preserves the physical tank, hardware, and invocation")
check(runtime.elapsed==elapsed and runtime.time==clock and runtime.devices.devices.sensor0.scanSuccesses==completed,"OFF freezes interpreter clock and pending scanner")
check(auto.tickCommand.throttle==0 and auto.tickCommand.steer==0 and auto.tickCommand.turretX==0 and auto.tickCommand.turretY==0 and not auto.tickCommand.fire,"OFF emits neutral drive, steering, turret and fire input")
check(auto.pendingShot==pending and pending.remaining==0.5 and auto.state.weaponShotSerial==shotsBefore,"an accepted cannon preparation never advances or fires while OFF")
check(manual.tickCommand.throttle==1 and manual.tickCommand.turretX==.5,"manual player movement and turret commands still dispatch while OFF")
local populated=0;for _ in snapshots do populated+=1 end
check(populated==15,"OFF retains the 15-tank pool")
execution.OnServerEvent:Fire(first,true)
advance(2)
check(execution:GetAttribute("Enabled")==true and auto.bw==runtime and runtime.elapsed>elapsed and runtime.time-clock<.1,"ON resumes the same invocation with no clock jump")
check(auto.tickCommand.throttle>0 and manual.tickCommand.throttle==1,"continuous BW and regular manual input both run after resume")
local sensor=auto.hardware.devices.sensor0
advance(math.ceil(60*sensor.acquisition/Hardware.effective(auto.hardware,"sensor0",Components.get(auto.state)))+10)
check(runtime.devices.devices.sensor0.scanSuccesses==1 and runtime.variables.look~=nil,"the same queued scan completes after resume")
local garage=network:FindFirstChild("GarageConfiguration")
check(not garage.OnServerInvoke(first,"Read").ok,"Garage cannot change equipment while occupying a public tank")
local loadout=snapshots[b].tankType.."/"..snapshots[b].weaponId
wall+=1;remote.OnServerEvent:Fire(first,"Menu",7);advance(4)
local choices=garage.OnServerInvoke(first,"Read")
check(choices.ok and #choices.choices==20,"Playground Garage lists registered chassis and weapon combinations")
local setup={allocations={drivetrain=5,turret=15,weapon=50,scanners=30},tuning={weapon=1,scanners=0}}
check(garage.OnServerInvoke(first,"Save",loadout,setup).ok,"public tank preference is saved in the server session")
wall+=1;remote.OnServerEvent:Fire(first,"Join",8);advance(4);enter(first,b,9)
check(controls[101].selected==b and snapshots[b].weaponPerformance==.75,"the matching public tank uses the saved power when manually occupied")
wall+=1;remote.OnServerEvent:Fire(first,"Auto",10,b,controls[101].epoch);advance(4)
check(snapshots[b].controlMode=="Auto" and snapshots[b].weaponPerformance==Hardware.weaponStats(replacement,Components.get(manual.state)),"built-in Auto restores the tank's spawn roll")
wall+=1;remote.OnServerEvent:Fire(first,"Manual",11,b,controls[101].epoch);advance(4)
local zoneEpoch=controls[101].epoch
check(not garage.OnServerInvoke(first,"ReadZone",b,nil,zoneEpoch).ok,"live settings are unavailable outside the zone")
manual.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
require("VehicleMotion").setVelocity(manual.state,Vector3.zero)
manual.pendingShot={remaining=.001};advance(4)
check(snapshots[b].configurationZone=="config:west" and manual.pendingShot==nil,"zone entry cancels pending fire before projectile release")
local zoneReading=garage.OnServerInvoke(first,"ReadZone",b,nil,zoneEpoch)
check(zoneReading.ok and zoneReading.choices[1].weapon==snapshots[b].weaponId and zoneReading.choices[1].draft.allocations.weapon==50,"zone settings read the held tank's exact weapon and configuration")
check(not garage.OnServerInvoke(first,"SaveZone",b,setup,zoneEpoch-1).ok,"stale leases cannot configure a tank")
check(not garage.OnServerInvoke(first,"SaveZone",b,{allocations={drivetrain=100,turret=100,weapon=0,scanners=0},tuning={weapon=.5,scanners=.5}},zoneEpoch).ok,"zone applies the shared allocation cap")
local updated={allocations={drivetrain=5,turret=0,weapon=90,scanners=5},tuning={weapon=1,scanners=1}}
updated.paint={primary="#344e60",secondary="79968a",trim="ffbd59"}
local badPaint=table.clone(updated);badPaint.paint={primary="bad",secondary="79968A",trim="FFBD59"}
check(not garage.OnServerInvoke(first,"SaveZone",b,badPaint,zoneEpoch).ok and manual.state.paint==nil,"invalid paint is rejected before applying settings")
check(garage.OnServerInvoke(first,"SaveZone",b,updated,zoneEpoch).ok,"valid zone settings apply without changing the lease")
advance(4)
check(controls[101].epoch==zoneEpoch and snapshots[b].weaponPerformance==.99 and snapshots[b].turretPerformance==0,"live weapon and turret state immediately reflect applied hardware")
local palette=garage.OnServerInvoke(first,"ReadZone",b,nil,zoneEpoch).choices[1].paint
check(palette and palette.primary=="344E60" and palette.secondary=="79968A" and palette.trim=="FFBD59" and snapshots[b].paint.trim=="FFBD59","public tank uses confirmed temporary paint while occupied")
check(garage.OnServerInvoke(first,"ReadZone",b,nil,zoneEpoch).choices[1].paint.trim=="FFBD59","bay reloads the session palette")
bwRun.OnServerEvent:Fire(first,"fire()",1,b,zoneEpoch);advance(4)
check(not snapshots[b].bwRunning and snapshots[b].controlMode=="Manual","BW cannot execute while the tank remains in a zone")
wall+=1;remote.OnServerEvent:Fire(first,"Auto",12,b,zoneEpoch);advance(4)
check(controls[101].mode=="Tank" and controls[101].epoch==zoneEpoch and snapshots[b].controlMode=="Manual","Auto cannot take over an occupied zone")
local health=manual.state.health
check(not require("LocalBattle").damage({multiplayer=true},manual,auto,25,"Cannon",manual.state.position) and manual.state.health==health,"an incoming projectile impact cannot damage a protected tank")
manual.state.cooldown=0;manual.rattler.cooldown=0;manual.rattler.shotClock=0
wall+=1;input.OnServerEvent:Fire(first,require("InputCommand").neutral(),b,zoneEpoch)
wall+=1;input.OnServerEvent:Fire(first,move,b,zoneEpoch);local serial=manual.state.weaponShotSerial
advance(20)
check(manual.state.weaponShotSerial==serial and manual.pendingShot==nil and not manual.state.firing,"held fire cannot prepare or launch from the zone")
wall+=1;remote.OnServerEvent:Fire(first,"Exit",13,b,zoneEpoch);advance(4)
check(snapshots[b].controlMode=="Parked" and not snapshots[b].bwRunning and not snapshots[b].paint,"vacating inside parks the tank and retains factory paint")
wall+=1;enter(first,b,14)
check(snapshots[b].controlMode=="Manual" and snapshots[b].weaponPerformance==.99 and snapshots[b].paint.trim=="FFBD59","a new manual lease restores the operator’s bus and paint")
manual.state.position=Vector3.new(westZone.x+westZone.halfX+12,westZone.y,westZone.z);require("VehicleMotion").setVelocity(manual.state,Vector3.zero);advance(4)
check(not snapshots[b].configurationZone and not garage.OnServerInvoke(first,"SaveZone",b,updated,controls[101].epoch).ok,"leaving the zone revokes the live settings permission")
check(require("LocalBattle").damage({multiplayer=true},manual,auto,25,"Cannon",manual.state.position),"the same damage path resumes once the tank exits")
BW.stop(auto,"Parked test target.")
auto.state.controlMode="Parked";auto.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
require("VehicleMotion").setVelocity(auto.state,Vector3.zero)
advance(4)
local targetHealth=auto.state.health
local impacted=false
local oldCast=workspace.Spherecast
workspace.Spherecast=function(_,origin,_,delta,params)
 if not impacted and params.FilterDescendantsInstances[1]==manual.hitbox and delta.Magnitude<2 then
  impacted=true
  return {Instance=auto.hitbox,Position=origin+delta.Unit*.01,Distance=.01}
 end
end
local fire=require("InputCommand").neutral();fire.fire=true
wall+=1;input.OnServerEvent:Fire(first,require("InputCommand").neutral(),b,controls[101].epoch)
wall+=1;input.OnServerEvent:Fire(first,fire,b,controls[101].epoch)
serial=manual.state.weaponShotSerial or 0;advance(40)
check((manual.state.weaponShotSerial or 0)>serial,"normal firing resumes with a fresh trigger after leaving")
workspace.Spherecast=oldCast
local rounds={}
for _,part in created do
 if part.Parent and part.Parent.Name=="Shell_"..b and part.Color then rounds[part.Name]=part.Color end
end
check(rounds.Body and rounds.Body[1]==52 and rounds.Nose and rounds.Nose[2]==150 and rounds.Band and rounds.Band[3]==89,
 "public tank projectiles use the returning operator’s paint")
check(impacted and targetHealth>0 and auto.state.health==targetHealth,"an actual in-flight shell hits and is consumed without harming the protected tank")
check(snapshots[b].weaponPerformance==.99,"new bus tuning remains active in combat")
players.PlayerRemoving:Fire(first);advance(4)
check(not snapshots[b].paint,"disconnect preserves factory paint")
roots[101],humanoids[101]=character(first)
players.PlayerAdded:Fire(first);enterPlayground(first);advance(4)
wall+=1;enter(first,b,1)
check(not snapshots[b].paint,"reconnecting with a saved claim palette leaves training tanks at factory paint")
manual.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
require("VehicleMotion").setVelocity(manual.state,Vector3.zero)
advance(4)
local assignmentEpoch=controls[101].epoch
local assignmentBay=garage.OnServerInvoke(first,"ReadZone",b,nil,assignmentEpoch)
check(assignmentBay.ok and assignmentBay.choices[1].canAcceptAssignment and assignmentBay.choices[1].canEditPaint
 and not assignmentBay.choices[1].paint,"eligible recruit can paint a training tank after reconnecting")
local publicName=manual.state.tankName
local swap=assignmentBay.choices[1].draft
swap.kind=if manual.kind=="Boomer" then "Rattler" else "Boomer"
swap.weapon=if manual.state.weaponId=="weapon.cannon" then "weapon.gatling" else "weapon.cannon"
check(garage.OnServerInvoke(first,"SaveZone",b,swap,assignmentEpoch).ok and manual.kind==swap.kind,
 "training fixture changes the public tank's equipment before assignment")
local appliedLoadout=Hardware.categoryDraft(manual.hardware)
check(royale:release(royale.members[101],"Stepped out after applying custom loadout."),
 "operator can leave the customized training tank")
check(manual.kind==manual.slot.kind and manual.assembly==manual.slot.assembly,
 "vacant training tank uses the stock drivetrain and weapon")
advance(4)
wall+=1;enter(first,b,royale.members[101].lastRequest+1)
assignmentEpoch=controls[101].epoch
check(manual.kind==swap.kind and manual.state.weaponId==swap.weapon
 and manual.hardware.allocations.weapon==appliedLoadout.allocations.weapon
 and manual.hardware.tuning.scanners==appliedLoadout.tuning.scanners,
 "the same operator recovers drivetrain, weapon, allocation and tuning on re-entry")
assignmentBay=garage.OnServerInvoke(first,"ReadZone",b,nil,assignmentEpoch)
local assignment=assignmentBay.choices[1].draft
assignment.name="Merlin"
assignment.source="with thread(2):\n    fire()"
check(not garage.OnServerInvoke(first,"AcceptAssignmentZone",b,assignment,assignmentEpoch).ok
 and royale.members[101].tank==manual,"incompatible code fails before consuming ownership or releasing control")
assignment.source='print("Merlin ready")\nforward(1)'
local hitbox=manual.hitbox
local originalKind,originalWeapon=manual.slot.kind,manual.slot.assembly.Weapon
local accepted=garage.OnServerInvoke(first,"AcceptAssignmentZone",b,assignment,assignmentEpoch)
local ownedRuntime=royale.members[101].tank
check(accepted.ok and accepted.assigned and controls[101].mode=="Tank" and ownedRuntime and ownedRuntime~=manual
 and ownedRuntime.ownedTankId,"confirmed assignment transfers the recruit to their separate owned tank")
check(manual.hitbox==hitbox and manual.slot.tank==manual and manual.kind==originalKind
 and manual.state.weaponId==originalWeapon and manual.state.tankName==publicName and not manual.state.paint and not manual.occupantBWSource,"same public tank resets to its original configuration")
local stored=profileMemory:read("player:101")
local progress=garage.OnServerInvoke(first,"ReadProgression",102,{credits=90000,highestClass="Scorpion"})
check(progress.ok and progress.progression.rank=="Recruit" and progress.progression.credits==0
 and progress.progression.highestClass=="Bunny","the progression endpoint ignores another actor and client-supplied awards")
check(not garage.OnServerInvoke(first,"AwardCredits",102,{credits=90000}).ok,
 "the client has no progression mutation endpoint")

local ownedId=stored.starterAssignment.tankId
local ownedTank=stored.tanks[ownedId]
check(ownedTank.name=="Merlin" and ownedTank.model==swap.kind and stored.programLibrary[ownedTank.software.programId].source==assignment.source
 and ownedTank.appearance.colorOverrides.trim=="FFBD59","owned tank, exact source and current paint are saved atomically")
local roster=garage.OnServerInvoke(first,"ReadMotorPool")
check(roster.ok and roster.tanks[1].id==ownedId,"assigned tank appears in Motor Pool")
check(garage.OnServerInvoke(first,"RenameTank",ownedId,"Merlin II").ok
 and profileMemory:read("player:101").tanks[ownedId].name=="Merlin II"
 and ownedRuntime.state.tankName=="Merlin II","Motor Pool renames the same permanent tank")
royale:release(royale.members[101],"Exited owned tank.")
check(ownedRuntime.state.paint.trim=="FFBD59" and ownedRuntime.prompt.Enabled and not ownedRuntime.occupant,
 "stepping out preserves the paint and leaves the owned tank available")
advance(4)
wall+=1;enter(first,ownedRuntime.id,royale.members[101].lastRequest+1)
check(royale.members[101].tank==ownedRuntime,"owner can re-enter the same parked tank")
royale:menu(royale.members[101])
wall+=1;enterPlayground(first);advance(4)
local redeployed=royale.members[101].tank
check(redeployed and redeployed.ownedTankId==ownedId and redeployed.state.paint.trim=="FFBD59",
 "revisiting Training Grounds starts seated in the sole owned tank")
check(snapshots[redeployed.id].tankName=="Merlin II" and controls[101].canSwitchMode,
 "owned deployment replicates the saved name and enables the Auto/Manual control")
do
 local delivery
 for _,event in privateRuntime do
  local reading=event.args[2]
  if event.recipient==first and event.args[1]==redeployed.id and reading.source then delivery=reading.source end
 end
 check(delivery and delivery.program and delivery.program.id==ownedTank.software.programId and delivery.text==assignment.source,
  "the owner receives the assigned program identity with its source")
end
local member=royale.members[101]
local savedBus=redeployed.hardware
wall+=1
check(royale:request(first,"Auto",member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch)
 and redeployed.state.controlMode=="Auto" and redeployed.bwSource==assignment.source and redeployed.hardware==savedBus,
 "owned Auto starts the saved Bunny program with the same configured bus")
wall+=1
check(royale:request(first,"Manual",member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch)
 and redeployed.state.controlMode=="Manual" and not redeployed.state.bwRunning,"owned tank returns to manual control")
local ownedSource=redeployed.ownedSource
redeployed.ownedSource=nil
wall+=1
check(royale:request(first,"Auto",member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch)
 and redeployed.state.controlMode=="Auto" and redeployed.state.bwProgramName=="Basic Driving Drill"
 and redeployed.hardware==savedBus,"an owned tank without a program can run the basic driving drill using its existing bus")
advance(8)
check(redeployed.state.bwRunning and redeployed.tickCommand.throttle>0,"the basic drill drives the tank")
wall+=1
check(royale:request(first,"Manual",member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch)
 and redeployed.state.controlMode=="Manual","Manual cancels the basic driving drill")
redeployed.ownedSource=ownedSource
;(function()
 local source="owner_session_marker = 42\nwait_for_clock(get_clock().time + 10)"
 local firstLease=redeployed.state.controlEpoch
 wall+=1
 check(royale:request(first,"Auto",member.lastRequest+1,redeployed.id,firstLease,source),
  "Auto starts the current editor draft without a prior Run")
 advance(12)
 check(redeployed.bw.variables.owner_session_marker==42 and redeployed.ownedSource==ownedSource,
  "Auto executes the draft and preserves the assigned program")
 royale:release(member,"Owner stepped out.")
 advance(4)
 wall+=1;enter(first,redeployed.id,member.lastRequest+1)
 local newLease=redeployed.state.controlEpoch
 check(member.tank==redeployed and newLease~=firstLease and redeployed.state.controlMode=="Manual",
  "the same owned tank re-enters Manual with a fresh lease")
 local staleRequest=member.lastRequest+1
 check(not royale:request(first,"Auto",staleRequest,redeployed.id,firstLease)
  and controls[101].requestId==staleRequest,"a stale mode request is rejected and acknowledged")
 wall+=1
 check(royale:request(first,"Auto",member.lastRequest+1,redeployed.id,newLease)
  and redeployed.bwSource==source and redeployed.hardware.tuning.weapon==savedBus.tuning.weapon,
  "Auto after re-entry runs the owner's accepted source on the saved bus")
 wall+=1
 check(royale:request(first,"Manual",member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch),
  "Manual works again after re-entry")
end)()
do
 local source="started = 1\nwait_for_clock(get_clock().time + 30)"
 local position=Vector3.new(110,0,40)
 local function action(name)
  wall+=1
  return royale:request(first,name,member.lastRequest+1,redeployed.id,redeployed.state.controlEpoch)
 end
 local function reenter()
  roots[101].CFrame=CFrame.new(redeployed.state.position+Vector3.new(0,3,0))
  check(action("Enter") and member.tank==redeployed and redeployed.state.controlMode=="Manual",
   "entry restores Manual on the same tank")
 end
 redeployed.ownedSource=source;redeployed.occupantBWSource=nil
 redeployed.state.position=position
 check(action("Exit") and not member.tank and redeployed.state.controlMode=="Auto" and redeployed.bwSource==source,
  "voluntary exit starts the persistent assignment instead of the previous editor draft")
 reenter()
 redeployed.occupantBWSource=nil
 check(action("Auto"),"the assigned program can also run while seated")
 local running=redeployed.bw
 check(action("Exit") and redeployed.bw==running and BW.running(redeployed),
  "exiting with the assignment already running keeps the same interpreter")
 local savedFindSpawn=redeployed.findSpawn
 redeployed.findSpawn=function() return position,0 end
 for _=1,2 do
  local vm,generation=redeployed.bw,redeployed.state.generation
  vm.variables.started=99
  redeployed.state.health=0
  royale:destroyed(redeployed,nil,true)
  check(vm.status=="stopped" and redeployed.bw==nil,"death disposes the prior autonomous interpreter")
  redeployed.retireAt=0;royale:step(false);advance(4)
  check(redeployed.state.generation==generation+1 and redeployed.state.controlMode=="Auto"
   and redeployed.bw~=vm and redeployed.bw.variables.started==1 and redeployed.bwSource==source,
   "unoccupied owned tanks repeatedly restart the assigned program from the beginning")
 end
 reenter()
 redeployed.occupantBWSource=nil
 check(action("Auto"),"occupied tank starts Auto for coordinated respawn")
 redeployed.state.health=0;royale:destroyed(redeployed,nil,true)
 royale:tryRespawn(member)
 check(member.tank==redeployed and redeployed.state.controlMode=="Auto" and BW.running(redeployed),
  "coordinated respawn reseats an autonomous operator with fresh execution")
 check(action("Manual"),"manual control resumes after respawn")
 redeployed.state.health=0;royale:destroyed(redeployed,nil,true)
 royale:tryRespawn(member)
 check(member.tank==redeployed and redeployed.state.controlMode=="Manual" and redeployed.bw==nil,
  "manual tank respawns without launching its assignment")
 redeployed.ownedSource=nil
 check(action("Exit") and not BW.running(redeployed),"a tank without an assignment remains stationary after exit")
 redeployed.ownedSource=ownedSource;redeployed.findSpawn=savedFindSpawn
 reenter()
end
redeployed.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
require("VehicleMotion").setVelocity(redeployed.state,Vector3.zero)
advance(4)
local ownedBay=garage.OnServerInvoke(first,"ReadZone",redeployed.id,nil,controls[101].epoch)
local choice=ownedBay.ok and ownedBay.choices[1]
check(choice and choice.owned and choice.canEditPaint and not choice.canAcceptAssignment and choice.paint.trim=="FFBD59",
 "the owned tank configuration bay loads its saved paint and hides starter assignment")
local renameEpoch=controls[101].epoch
check(choice.canRename and choice.name=="Merlin II","owned bay exposes the current name alongside paint controls")
check(not garage.OnServerInvoke(first,"RenameZone",redeployed.id,"Wrong lease",renameEpoch-1).ok,
 "a stale control lease cannot rename the tank")
local renamed=garage.OnServerInvoke(first,"RenameZone",redeployed.id,"  Merlin III  ",renameEpoch)
check(renamed.ok and renamed.name=="Merlin III" and redeployed.state.tankName=="Merlin III"
 and profileMemory:read("player:101").tanks[ownedId].name=="Merlin III",
 "blue bay filters and persists the new name and updates the deployed nameplate")
local mounts=choice.assembly.Sensors
check(next(mounts)~=nil,"owned bay includes mounted sensors")
for angle in mounts do check(type(angle)=="string","sensor mount keys survive Roblox remote serialization") end
local resolved=Components.resolve(Components.decodeAssembly(choice.assembly))
for angle,id in mounts do check(resolved.Installed["sensor"..angle]==id,"client resolves each mounted sensor at its original angle") end
local palette={primary="A8393D",secondary="394D2F",trim="D8C8A2"}
local colorDraft=table.clone(choice.draft)
colorDraft.paint=palette
local Persistence=require("PlayerTankPersistence")
local saveOwnedConfiguration=Persistence.saveOwnedConfiguration
Persistence.saveOwnedConfiguration=function() error("injected owned save failure") end
local failed=garage.OnServerInvoke(first,"SaveZone",redeployed.id,colorDraft,controls[101].epoch)
Persistence.saveOwnedConfiguration=saveOwnedConfiguration
check(not failed.ok and redeployed.state.paint.trim=="FFBD59","failed owned save leaves live paint unchanged")
local applied=garage.OnServerInvoke(first,"SaveZone",redeployed.id,colorDraft,controls[101].epoch)
local recolored=profileMemory:read("player:101")
check(applied.ok and applied.ownedSaved and redeployed.state.paint.trim==palette.trim
 and recolored.tanks[ownedId].appearance.colorOverrides.trim==palette.trim
 and recolored.appearanceDefaults.trim=="FFBD59","retry applies and persists only the owned tank's colors")
royale:release(royale.members[101],"Try a public tank.")
manual.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
require("VehicleMotion").setVelocity(manual.state,Vector3.zero)
roots[101].CFrame=CFrame.new(manual.state.position+Vector3.new(0,3,0))
wall+=1
check(royale:enter(first,b,manual.state.controlEpoch),"owner can try a public tank")
check(not manual.state.paint and redeployed.state.paint.trim==palette.trim,"public tank keeps factory paint while the owned tank keeps its palette")
do
local publicEpoch=manual.state.controlEpoch
local publicBay=garage.OnServerInvoke(first,"ReadZone",b,nil,publicEpoch)
check(publicBay.ok and publicBay.choices[1].canEditPaint and not publicBay.choices[1].canAcceptAssignment,
 "public bay shows temporary paint for a player whose claim was consumed")
local publicDraft=publicBay.choices[1].draft
publicDraft.paint={primary="123456",secondary="654321",trim="ABCDEF"}
check(garage.OnServerInvoke(first,"SaveZone",b,publicDraft,publicEpoch).ok and manual.state.paint.trim=="ABCDEF" and redeployed.state.paint.trim==palette.trim,
 "painting a public tank leaves the owner's tank untouched")
check(profileMemory:read("player:101").appearanceDefaults.trim=="FFBD59",
 "temporary paint after claiming does not change persistent defaults")
publicDraft.paint=nil
check(garage.OnServerInvoke(first,"SaveZone",b,publicDraft,publicEpoch).ok and manual.state.paint.trim=="ABCDEF",
 "bus-only changes preserve temporary paint")
local member=royale.members[101]
local spawn=manual.findSpawn
local original={primary="303030",secondary="404040",trim="505050"}
manual.temporaryPaint.original=original
manual.findSpawn=function() return Vector3.new(westZone.x,westZone.y,westZone.z),0 end
for cycle=1,2 do
 manual.state.health=0
 royale:destroyed(manual,nil,true)
 royale:tryRespawn(member)
 check(member.tank==manual and manual.state.paint==original and not manual.temporaryPaint,
  "a destroyed borrowed tank respawns with its original palette")
 check(not member.trainingLoadouts[manual].paint and redeployed.state.paint.trim==palette.trim,
  "respawn clears temporary cached paint and preserves owned paint")
 if cycle==1 then
  royale:release(member,"Exited respawned tank.")
  roots[101].CFrame=CFrame.new(manual.state.position+Vector3.new(0,3,0))
  wall+=1
  check(royale:enter(first,b,manual.state.controlEpoch) and manual.state.paint==original,
   "borrowing again does not recover paint from the destroyed deployment")
  publicDraft.paint={primary="123456",secondary="654321",trim="ABCDEF"}
  check(garage.OnServerInvoke(first,"SaveZone",b,publicDraft,manual.state.controlEpoch).ok and manual.state.paint.trim=="ABCDEF",
   "the next borrow can apply fresh temporary paint")
 end
end
manual.findSpawn=spawn
manual.state.paint=nil
royale:release(royale.members[101],"Exited public tank.")
check(not manual.state.paint and not manual.temporaryPaint,"exiting the public tank restores original paint")
end
do
roots[102],humanoids[102]=character(second)
players.PlayerAdded:Fire(second)
enterPlayground(second)
roots[102].CFrame=CFrame.new(redeployed.state.position+Vector3.new(0,3,0))
wall+=1
check(royale:enter(second,redeployed.id,redeployed.state.controlEpoch),"another player can borrow the owned tank")
local borrowedEpoch=redeployed.state.controlEpoch
local borrowed=garage.OnServerInvoke(second,"ReadZone",redeployed.id,nil,borrowedEpoch)
check(borrowed.ok and not borrowed.choices[1].canEditPaint and not borrowed.choices[1].canRename and not borrowed.choices[1].canAcceptAssignment,
 "an unused claim cannot expose color controls for another player's tank")
check(not garage.OnServerInvoke(second,"RenameZone",redeployed.id,"Borrowed name",borrowedEpoch).ok,
 "borrowers cannot rename an owned tank")
check(redeployed.state.paint.trim==palette.trim and redeployed.state.tankName=="Merlin III"
 and controls[102].canSwitchMode,"borrowing keeps the owner's paint and nameplate and exposes Auto/Manual")
redeployed.state.position=Vector3.new(westZone.x+westZone.halfX+12,westZone.y,westZone.z)
wall+=1
local borrower=royale.members[102]
check(royale:request(second,"Auto",borrower.lastRequest+1,redeployed.id,borrowedEpoch)
 and redeployed.state.controlMode=="Auto","borrower can run the tank's assigned program")
royale:release(borrower,"Returned borrowed tank.")
check(redeployed.state.paint.trim==palette.trim and redeployed.state.tankName=="Merlin III",
 "leaving the borrowed tank preserves both paint and nameplate")
end
do
 local member=royale.members[101]
 check(royale:menu(member),"owner returns to Motor Pool")
 local inspection=garage.OnServerInvoke(first,"ReadOwnedTank",ownedId)
 check(inspection.ok and inspection.tank.name=="Merlin III" and inspection.tank.program.source==assignment.source
  and #inspection.tank.inventory>0,"Motor Pool inspects the real owned tank and its saved program")
 check(not garage.OnServerInvoke(second,"ReadOwnedTank",ownedId).ok,"another player cannot inspect private configuration")
 local motorDraft={bus=Hardware.categoryDraft(inspection.tank.bus),paint={primary="221144",secondary="558866",trim="FF7733"},revision=inspection.tank.revision}
 local drive=motorDraft.bus.allocations.drivetrain
 motorDraft.bus.allocations.drivetrain=0
 check(not garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,motorDraft).ok,
  "Motor Pool rejects bus edits that disable hardware required by the assigned program")
 motorDraft.bus.allocations.drivetrain=drive
 motorDraft.bus.tuning.weapon=.83
 motorDraft.bus.scannerAngles={["45"]=180,["315"]=270}
 local applied=garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,motorDraft)
 check(applied.ok and applied.tank.paint.trim=="FF7733" and applied.tank.bus.tuning.weapon==.83
  and applied.tank.bus.scannerAngles["45"]==180 and applied.tank.bus.scannerAngles["315"]==270,
  "Motor Pool saves bus and paint without using a configuration bay")
 check(not garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,motorDraft).ok,"an outdated Motor Pool draft cannot overwrite a newer save")
 check(garage.OnServerInvoke(first,"ValidateOwnedTank",ownedId).ok,"saved owned configuration is deployment ready")
 local saved=applied.tank
 local fullDraft={revision=saved.revision,profileRevision=saved.profileRevision,
  equipment=table.clone(saved.equipment),bus=Hardware.categoryDraft(saved.bus),
  programId=saved.program.id,programEdit={name="Private fork",source=assignment.source}}
 local forged=table.clone(fullDraft);forged.equipment=table.clone(fullDraft.equipment);forged.equipment.Weapon="not-owned"
 check(not garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,forged).ok,"full draft rejects a forged physical instance")
 local preview=garage.OnServerInvoke(first,"PreviewMotorPoolConfiguration",ownedId,fullDraft)
 check(preview.ok and not preview.issue and #preview.programs==#saved.programs,
  "server validates the complete editable draft while listing only saved programs")
 local unchanged=garage.OnServerInvoke(first,"ReadOwnedTank",ownedId).tank
 check(unchanged.revision==saved.revision and unchanged.program.id==saved.program.id,"preview leaves ownership and assignment unchanged")
 local updated=garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,fullDraft)
 check(updated.ok and updated.tank.program.name=="Private fork" and updated.tank.program.id~=saved.program.id,
  "saved Bunny source and selected assignment commit together")
 local ownedProgram=garage.OnServerInvoke(first,"ReadOwnedProgram",updated.tank.program.id)
 check(ownedProgram.ok and ownedProgram.program.source==assignment.source and
  not garage.OnServerInvoke(second,"ReadOwnedProgram",updated.tank.program.id).ok,"program source belongs to the authenticated owner")

 do
  local function pkg(operation,payload)
   payload.tankId=ownedId
   return garage.OnServerInvoke(first,"TankPackages",operation,payload)
  end
  local baseline=updated.tank
  local payload={equipment=baseline.equipment,bus=Hardware.categoryDraft(baseline.bus),paint=baseline.paint,
   programId=baseline.program.id,revision=baseline.revision,profileRevision=baseline.profileRevision}
  local read,update=profileMemory.read,profileMemory.update
  local lost=false
  profileMemory.update=function(self,key,transform)
   local committed=update(self,key,transform)
   if committed then lost=true;error("write acknowledgement lost") end
   return committed
  end
  profileMemory.read=function(self,key)
   if lost then error("confirmation read unavailable") end
   return read(self,key)
  end
  local uncertain=pkg("Create",{name="Assault",draft=payload})
  profileMemory.read,profileMemory.update=read,update
  check(not uncertain.ok and lost,"the package write can commit before its acknowledgement is lost")
  local created=pkg("Create",{name="Assault",draft=payload})
  check(created.ok and #pkg("List",{}).packages==1,"retry confirms the same committed package without creating another")
  local copied=pkg("Duplicate",{id=created.id,revision=1,name="Recon"})
  check(copied.ok and copied.id~=created.id,"multiple packages share a saved program without copying it")
  local firstPackage=pkg("Inspect",{id=created.id}).package
  check(firstPackage.ready and firstPackage.programId==baseline.program.id and firstPackage.bus.tuning.weapon==.83
   and firstPackage.equipment.Weapon==baseline.equipment.Weapon,"package inspection exposes actual source association, tuning, and equipment")
  payload.profileRevision=copied.profileRevision
  payload.bus.tuning.weapon=.5;payload.paint={primary="AA1100",secondary="002244",trim="332211"}
  local changed=garage.OnServerInvoke(first,"SaveMotorPoolConfiguration",ownedId,payload)
  check(changed.ok and changed.tank.bus.tuning.weapon==.5,"the active configuration can diverge from the package")
  local invalid=pkg("Apply",{id=created.id,revision=0,profileRevision=changed.tank.profileRevision})
  check(not invalid.ok and garage.OnServerInvoke(first,"ReadOwnedTank",ownedId).tank.paint.trim=="332211",
   "a failed application preserves the working configuration")
  local vacant=assert(royale.options.joinOwned(member,ownedId))
  local borrower=royale.members[102]
  local attempted,admitted=false,false
  roots[102].CFrame=CFrame.new(vacant.state.position+Vector3.new(0,3,0))
  wall+=1
  profileMemory.update=function(self,key,transform)
   attempted=true
   admitted=royale:enter(borrower.player,vacant.id,vacant.state.controlEpoch)
   return update(self,key,transform)
  end
  local restored=pkg("Apply",{id=created.id,revision=1,profileRevision=changed.tank.profileRevision})
  profileMemory.update=update
  check(attempted and not admitted,"a borrower cannot acquire the tank during its owner’s package commit")
  check(restored.ok and restored.tank.paint.trim=="FF7733" and restored.tank.bus.tuning.weapon==.83
   and restored.tank.program.id==baseline.program.id and restored.tank.equipment.Weapon==baseline.equipment.Weapon,
   "package apply atomically restores configuration through Motor Pool")
  lost=false
  profileMemory.update=function(self,key,transform)
   local committed=update(self,key,transform)
   if committed then lost=true;error("write acknowledgement lost") end
   return committed
  end
  profileMemory.read=function(self,key)
   if lost then error("confirmation read unavailable") end
   return read(self,key)
  end
  local programDraft={name="Scratch",source="print(1)"}
  local uncertainProgram=garage.OnServerInvoke(first,"ProgramLibrary","Save",programDraft)
  profileMemory.read,profileMemory.update=read,update
  check(not uncertainProgram.ok and lost,"a saved program can outlive a lost acknowledgement")
  local scratch=garage.OnServerInvoke(first,"ProgramLibrary","Save",programDraft).program
  local count=0
  for _,program in profileMemory:read("player:101").programLibrary do if program.name=="Scratch" then count+=1 end end
  check(scratch and count==1,"retry confirms the same saved program")
  local linked=pkg("Associate",{id=copied.id,revision=1,programId=scratch.id})
  check(linked.ok,"a package can change its association independently")
  local edited=garage.OnServerInvoke(first,"ProgramLibrary","Save",{id=scratch.id,revision=1,source="with thread("})
  check(edited.ok and pkg("Inspect",{id=copied.id}).package.compatibility.status=="Incompatible"
   and not pkg("Inspect",{id=copied.id}).package.ready,"a package revalidates the latest associated revision")
  check(garage.OnServerInvoke(first,"ProgramLibrary","Delete",{id=scratch.id,revision=2,confirm=true}).ok
   and pkg("Inspect",{id=copied.id}).package.programMissing,"deleting a dependency preserves the package with a missing status")
  check(pkg("Associate",{id=copied.id,revision=2,programId=false}).ok,"missing program associations can be repaired")
  local renamed=pkg("Rename",{id=copied.id,revision=3,name="Recon backup"})
  check(renamed.ok and pkg("Inspect",{id=copied.id}).package.name=="Recon backup","package rename retains identity")
  check(not pkg("Delete",{id=copied.id,revision=4}).ok and pkg("Delete",{id=copied.id,revision=4,confirm=true}).ok,
   "package removal requires confirmation")
  check(garage.OnServerInvoke(first,"ReadOwnedProgram",baseline.program.id).ok
   and garage.OnServerInvoke(first,"ReadOwnedTank",ownedId).tank.equipment.Weapon==baseline.equipment.Weapon,
   "deleting a package leaves owned programs and physical inventory intact")
  check(not garage.OnServerInvoke(second,"TankPackages","Inspect",{id=created.id,tankId=ownedId}).ok,"another account cannot inspect a package")
  local reloaded=require("PlayerTankPersistence").new(profileMemory,function()return "read-only" end):load(101)
  check(reloaded.record.tankPackages[created.id].name=="Assault","package metadata and configuration survive a fresh profile load")
 end

 wall+=1
 check(royale:join(member,ownedId,"TrainingGrounds") and member.tank and member.tank.ownedTankId==ownedId
  and member.tank.state.paint.trim=="FF7733" and member.tank.hardware.tuning.weapon==.83 and member.tank.ownedSource==assignment.source
  and member.tank.hardware.devices.sensor180 and member.tank.hardware.devices.sensor270 and not member.tank.hardware.devices.sensor45
  and controls[101].canSwitchMode,
  "explicit Training Grounds deployment seats the selected tank with its saved bus, paint and program")
end
;(function()
 local member=royale.members[102]
 manual.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
 roots[102].CFrame=CFrame.new(manual.state.position+Vector3.new(0,3,0))
 wall+=1
 check(royale:enter(second,manual.id,manual.state.controlEpoch),"second recruit enters a public personality tank")
 local epoch=manual.state.controlEpoch
 local bay=garage.OnServerInvoke(second,"ReadZone",manual.id,nil,epoch)
 check(bay.ok,"stock assignment bay opens: "..tostring(bay.message))
 local draft=bay.choices[1].draft
 draft.name="Stock assignment"
 local source=manual.personality.source
 local claimed=garage.OnServerInvoke(second,"AcceptAssignmentZone",manual.id,draft,epoch)
 check(claimed.ok,"claim without an editor override preserves the personality: "..tostring(claimed.message))
 local record=profileMemory:read("player:102")
 local saved=record.tanks[record.starterAssignment.tankId]
 local archived=false
 for _,program in record.programLibrary do if program.source==source then archived=true end end
 check(archived and not saved.software.programId and member.tank.ownedTankId==record.starterAssignment.tankId,
  "the exact stock source is saved in the library when it requires more scanners than the starter has")
end)()

;(function()
 local driver,other=royale.members[101],royale.members[102]
 if driver.tank then royale:release(driver,"Test public wiring.") end
 if other.tank then royale:release(other,"Test public wiring.") end
 local assembly=Components.classAssembly("Scorpion","mobility.wheels","weapon.gatling")
 local slot={id="public:wiring",index=#royale.slots+1,epoch=0,generation=-1,kind=assembly.Id,assembly=assembly}
 royale:spawn(slot)
 local tank=assert(slot.tank)
 roots[101].CFrame=CFrame.new(tank.state.position+Vector3.new(0,3,0))
 wall+=1
 check(not royale:enter(first,tank.id,tank.state.controlEpoch),"Training Grounds rejects a locked advanced class")
 for _,actor in {first,second} do
  profileMemory:update("player:"..actor.UserId,function(record)
   record.progression.highestClass="Scorpion";record.revision+=1
   return record
  end)
  check(garage.OnServerInvoke(actor,"ReadProgression").ok,"profile refresh picks up the earned class")
 end
 local function takeSeat(member)
  tank.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
  require("VehicleMotion").setVelocity(tank.state,Vector3.zero)
  roots[member.player.UserId].CFrame=CFrame.new(tank.state.position+Vector3.new(0,3,0))
  wall+=1
  check(royale:enter(member.player,tank.id,tank.state.controlEpoch),"operator enters the eight-bus training tank")
 end
 takeSeat(driver)
 local wiring={drivetrain={bus=1,allocation=30},weapon={bus=2,allocation=20},turret={bus=3,allocation=20}}
 for bus,angle in Hardware.Angles do wiring["sensor"..angle]={bus=bus,allocation=bus+1} end
 local draft={allocations={drivetrain=30,turret=20,weapon=20,scanners=0},tuning={weapon=.61,scanners=.73},wiring=wiring}
 local applied=garage.OnServerInvoke(first,"SaveZone",tank.id,draft,tank.state.controlEpoch)
 check(applied.ok,"the real bay accepts per-device wiring")
 royale:release(driver,"Return the tank to stock.")
 takeSeat(other)
 check(tank.hardware.devices.sensor315.allocation~=9 or tank.hardware.devices.sensor315.bus~=8,
  "another operator receives stock wiring")
 royale:release(other,"Return the tank to its previous operator.")
 takeSeat(driver)
 local restored=garage.OnServerInvoke(first,"ReadZone",tank.id,nil,tank.state.controlEpoch)
 check(restored.ok and restored.choices[1].current.tier=="Octa"
  and restored.choices[1].current.tuning.scanners==.73,"reopened bay reports the restored computer and tuning")
 for key,expected in wiring do
  local actual=restored.choices[1].current.devices[key]
  check(actual.bus==expected.bus and actual.allocation==expected.allocation,"the applied bus and allocation return for "..key)
 end
end)()

;(function()
 local member=royale.members[101]
 if member.tank then royale:release(member,"Test same-class independence.") end
 local assembly=Components.classAssembly("Mantis","mobility.wheels","weapon.gatling")
 local function spawn(id)
  local slot={id=id,index=#royale.slots+1,epoch=0,generation=-1,kind=assembly.Id,assembly=assembly}
  royale:spawn(slot)
  return assert(slot.tank)
 end
 local firstMantis,secondMantis=spawn("public:mantis-first"),spawn("public:mantis-second")
 local stockBus,stockPaint=secondMantis.hardware.tuning.scanners,secondMantis.state.paint
 local function enterBay(tank)
  tank.state.position=Vector3.new(westZone.x,westZone.y,westZone.z)
  require("VehicleMotion").setVelocity(tank.state,Vector3.zero)
  roots[101].CFrame=CFrame.new(tank.state.position+Vector3.new(0,3,0))
  wall+=1
  check(royale:enter(first,tank.id,tank.state.controlEpoch),"enter a distinct Mantis")
  local response=garage.OnServerInvoke(first,"ReadZone",tank.id,nil,tank.state.controlEpoch)
  check(response.ok,"read the occupied Mantis configuration")
  return response.choices[1]
 end
 local draft=enterBay(firstMantis).draft
 local adjusted=if stockBus==.19 then .82 else .19
 draft.tuning.scanners=adjusted
 draft.paint={primary="123456",secondary="654321",trim="ABCDEF"}
 local saved=garage.OnServerInvoke(first,"SaveZone",firstMantis.id,draft,firstMantis.state.controlEpoch)
 check(saved.ok and firstMantis.state.paint.trim=="ABCDEF","paint applies to the occupied Mantis")
 check(secondMantis.state.paint==stockPaint and secondMantis.hardware.tuning.scanners==stockBus,
  "the other Mantis retains its own paint and bus while first is configured")
 royale:release(member,"Switch to another Mantis.")
 local untouched=enterBay(secondMantis)
 check(untouched.paint==stockPaint and untouched.current.tuning.scanners==stockBus,
  "entering another identical Mantis does not import the first tank's paint or bus")
 royale:release(member,"Return to configured Mantis.")
 local restored=enterBay(firstMantis)
 check(restored.paint.trim=="ABCDEF" and restored.current.tuning.scanners==adjusted,
  "returning to the same Mantis recovers its applied paint and bus")
 royale:release(member,"End same-class isolation test.")
end)()


;(function()
 local update=profileMemory.update
 profileMemory.update=function(self,key,transform)
  local result=update(self,key,transform)
  if result then players.PlayerRemoving:Fire(first) end
  return result
 end
 garage.OnServerInvoke(first,"ProgramLibrary","Save",{name="Leaving draft",source="print(100)"})
 profileMemory.update=update
 roots[101],humanoids[101]=character(first)
 players.PlayerAdded:Fire(first)
 local listing=garage.OnServerInvoke(first,"ProgramLibrary","List")
 local found
 for _,entry in listing.programs do if entry.name=="Leaving draft" then found=entry.id end end
 check(found and garage.OnServerInvoke(first,"ProgramLibrary","Read",{id=found}).program.source=="print(100)",
  "reconnect recovers a program committed during departure")
end)()

os.clock=oldClock
print("Playground fifteen-personality integration passed: "..count.." assertions")
end
CFrame.new,CFrame.Angles,CFrame.lookAt=saveNew,saveAngles,saveLookAt
Instance.new,game.GetService=saveInstance,saveService
