local Preview=require("TankInspectionPreview")
local Page=require("MotorPoolView")
local Assemblies=require("VehicleAssemblies")
local previewCalls={}
Preview.new=function(parent,model,assembly,paint,thumbnail,onSelect)
 local preview={model=model,paint=paint,thumbnail=thumbnail,onSelect=onSelect}
 function preview:setPaint(value) self.paint=value end
 function preview:destroy() self.destroyed=true end
 table.insert(previewCalls,preview)
 return preview
end

local made={}
local factory=Instance.new
Instance.new=function(class)
 local instance=factory(class)
 table.insert(made,instance)
 return instance
end
local function find(name)
 for i=#made,1,-1 do if made[i].Name==name then return made[i] end end
 error("Missing UI: "..name)
end
local record={
 first={name="Merlin",model="Boomer",revision=1,assembly=Assemblies.Boomer,bus={
  allocations={drivetrain=25,turret=25,weapon=25,scanners=25},tuning={weapon=.5,scanners=.5}},inventory={}},
 second={name="Comet",model="Rattler",revision=1,assembly=Assemblies.Rattler,bus={
  allocations={drivetrain=30,turret=30,weapon=20,scanners=20},tuning={weapon=.5,scanners=.5}},inventory={}},
}
local function clone(value)
 if type(value)~="table" then return value end
 local result={}
 for key,item in value do result[key]=clone(item) end
 return result
end
local single=true
local function roster()
 local rows={}
 for _,id in if single then {"first"} else {"first","second"} do
  local tank=record[id]
  table.insert(rows,{id=id,name=tank.name,model=tank.model,assembly=tank.assembly,paint=tank.paint})
 end
 return rows
end
local lastSaved
local packageRecord,failPackageApply,readsAfterPackage
local requestCount=0
local network={}
local remote={InvokeServer=function(_,action,id,draft)
 requestCount+=1
 if action=="ReadMotorPool" then return {ok=true,tanks=roster()} end
 if action=="TankPackages" then
  if id=="List" then return {ok=true,packages=if packageRecord then {{id="build",name=packageRecord.name,class="Bunny",variant="Tracked",revision=1}} else {},programs={}} end
  local target=assert(record[draft.tankId])
  if id=="Create" then
   packageRecord={name=draft.name,class="Bunny",variant="Tracked",ready=true,bus=clone(draft.draft.bus),
    componentNames={Weapon="Gatling gun"},devices={weapon={bus=1,allocation=25}},programName="Alternate"}
   return {ok=true,id="build",profileRevision=7}
  elseif id=="Inspect" then return {ok=true,package=clone(packageRecord)}
  elseif id=="Apply" then
   if failPackageApply then return {ok=false,message="Package reservation changed."} end
   assert(draft.id=="build" and draft.revision==1 and draft.profileRevision==7)
   target.bus=clone(packageRecord.bus);target.profileRevision=8;target.revision+=1
   readsAfterPackage=0
   return {ok=true,tank=clone(target)}
  elseif id=="Delete" then
   assert(draft.confirm==true);packageRecord=nil;return {ok=true,profileRevision=9}
  end
 end
 if action=="ReadOwnedTank" and readsAfterPackage then readsAfterPackage+=1 end
 local tank=assert(record[id],"unknown tank")
 if action=="PreviewMotorPoolConfiguration" then return {ok=true,programs=clone(tank.programs or {})} end
 if action=="RenameTank" then tank.revision+=1;tank.name=draft;return {ok=true,tanks=roster()} end
 if action=="ValidateOwnedTank" then return {ok=true} end
 if action=="SaveMotorPoolConfiguration" then
  assert(draft.revision==tank.revision)
  tank.bus=clone(draft.bus);tank.paint=clone(draft.paint);tank.revision+=1
  if draft.equipment and next(draft.equipment) then
   tank.equipment=clone(draft.equipment)
   tank.assembly.Weapon=if tank.equipment.Weapon=="spare" then "weapon.gatling" else "weapon.cannon"
  end
  if draft.programId=="alternate" then tank.program={id="alternate",name="Alternate",source="print(2)",revision=1} end
  lastSaved=id
 end
 return {ok=true,tank=clone(tank)}
end}
function network:FindFirstChild() return remote end
game.ReplicatedStorage.FindFirstChild=function() return network end

local destination
local function enter(params)
 local resources={}
 local scope={add=function(_,resource) table.insert(resources,resource) end}
 local content=Instance.new("Frame");content.Name="MotorPoolTestContent"
 Page.mount({content=content,scope=scope,params=params,router={navigate=function(_,route,params) destination={route=route,params=params};return true end}})
 return function()
  for index=#resources,1,-1 do
   local resource=resources[index]
   if type(resource)=="function" then resource() else resource:Disconnect() end
  end
 end
end
local close=enter()
assert(find("TankName").Text=="Merlin" and previewCalls[#previewCalls].model=="Boomer","the only tank is automatically selected")
close()
single=false
close=enter()
local target=find("OwnedTank")
target.Activated:Fire()
assert(find("TankName").Text=="Comet" and previewCalls[#previewCalls].model=="Rattler","selecting another tank refreshes the whole inspection")
find("TankName").Text="Comet II"
find("SaveTankName").Activated:Fire()
assert(record.second.name=="Comet II","rename persists for the selected tank")
find("Appearance").Activated:Fire()
local scene=previewCalls[#previewCalls]
find("primary").Text="#112233"
find("primary"):GetPropertyChangedSignal("Text"):Fire()
assert(scene.paint.primary=="112233","the same viewport updates before saving")
assert(scene.thumbnail,"a configuration tab uses a static preview without callouts")

local content=find("MotorPoolTestContent")
for _,size in {Vector2.new(1024,800),Vector2.new(285,500),Vector2.new(470,254)} do
 content.AbsoluteSize=size
 content:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 assert(size.Y+find("VehicleStage").Size.Y.Offset>0 and size.X+find("Inspection").Size.X.Offset>120,
  "the preview retains usable space in the tested layout")
 assert(find("VehicleStage").Size.Y.Offset<=64 and find("Configuration").Size.Y.Offset>=0,"the thumbnail caps its height and leaves the drawer usable")
end
local before=requestCount
find("Bus").Activated:Fire()
find("Equipment").Activated:Fire()
assert(requestCount==before,"switching sections performs no writes")
assert(previewCalls[#previewCalls]==scene,"switching between tabs reuses the thumbnail")

find("TestTrainingGrounds").Activated:Fire()
assert(not destination and find("TestTrainingGrounds").Text=="Test Saved Build")
find("ApplyTankConfiguration").Activated:Fire()
assert(lastSaved=="second" and record.second.paint.primary=="112233")
assert(destination.route=="battle" and destination.params.tankId=="second" and destination.params.returnRoute=="motor_pool","test uses the selected owned tank and returns to Motor Pool")
close()
close=enter()
assert(find("TankName").Text=="Comet II" and previewCalls[#previewCalls].paint.primary=="112233","return restores the last selection and refreshes saved data")
close()
local tank=record.first
tank.assembly=clone(Assemblies.Boomer)
tank.equipment={}
for _,slot in {"Chassis","Drivetrain","Mobility","Turret","Weapon","Computer","Bus"} do
 tank.equipment[slot]="owned_"..slot
 table.insert(tank.inventory,{id=tank.equipment[slot],catalogId=tank.assembly[slot],assigned={id="first",slot=slot}})
end
table.insert(tank.inventory,{id="spare",catalogId="weapon.gatling"})
tank.programs={{id="alternate",name="Alternate"}}
close=enter({tankId="first"})
find("OwnedTank").Activated:Fire() -- Comet or no-op if already selected.
local firstButton
for _,button in made do
 if button.Name=="OwnedTank" and button.LayoutOrder==1 then firstButton=button end
end
firstButton.Activated:Fire()
local scene=previewCalls[#previewCalls]
scene.onSelect("Equipment","Weapon")
find("Equipment_spare").Activated:Fire()
assert(record.first.equipment.Weapon=="owned_Weapon","Equipment selection only stages a draft")
find("CloseTankConfiguration").Activated:Fire()
find("ApplyTankConfiguration").Activated:Fire()
assert(record.first.equipment.Weapon=="owned_Weapon","Cancel leaves saved equipment intact")
find("Equipment_spare").Activated:Fire()
find("Bunny Code").Activated:Fire()
find("Bunny_alternate").Activated:Fire()
find("ApplyTankConfiguration").Activated:Fire()
assert(record.first.equipment.Weapon=="spare" and record.first.program.id=="alternate","Apply sends equipment and Bunny assignment together")
find("Tank Packages").Activated:Fire()
find("TankPackageName").Text="Assault package"
find("CreateTankPackage").Activated:Fire()
assert(packageRecord and packageRecord.name=="Assault package","Motor Pool creates a package from the selected draft")
find("TankPackage_build").Activated:Fire()
find("Appearance").Activated:Fire()
find("primary").Text="#ABC123"
find("primary"):GetPropertyChangedSignal("Text"):Fire()
find("Tank Packages").Activated:Fire()
failPackageApply=true
find("ApplyTankPackage").Activated:Fire()
assert(find("TestTrainingGrounds").Text=="Replace Draft","overwriting a dirty draft asks first")
assert(find("VehicleStage").Size.Y.Offset<=64,"tab confirmation keeps the corner thumbnail small")
find("TestTrainingGrounds").Activated:Fire()
assert(find("primary").Text=="#ABC123","a rejected package apply keeps the unsaved editor draft")
failPackageApply=false
find("ApplyTankPackage").Activated:Fire()
find("TestTrainingGrounds").Activated:Fire()
assert(record.first.profileRevision==8 and readsAfterPackage==0,"package application renders the committed response without a second profile read")
find("Tank Packages").Activated:Fire()
find("TankPackage_build").Activated:Fire()
find("DeleteTankPackage").Activated:Fire()
assert(packageRecord~=nil,"clicking Delete waits for confirmation")
find("ConfirmDeleteTankPackage").Activated:Fire()
assert(packageRecord==nil and record.first.program.id=="alternate","confirmation deletes the package only")

close()
-- Account activity changes the profile revision without replacing this tank.
close=enter({tankId="first"})
find("Appearance").Activated:Fire()
find("primary").Text="#447799";find("primary"):GetPropertyChangedSignal("Text"):Fire()
close()
record.first.profileRevision+=1
close=enter({tankId="first"})
assert(find("primary").Text=="#447799","account library writes preserve the returning tank draft")
destination=nil
find("TestTrainingGrounds").Activated:Fire()
find("TestTrainingGrounds").Activated:Fire()
assert(destination.route=="battle" and find("primary").Text=="#447799",
 "testing the saved configuration leaves the unapplied draft intact")
close()
record.first.revision+=1
close=enter({tankId="first"})
find("Equipment").Activated:Fire()
find("ReviewEarlierTankDraft").Activated:Fire()
assert(find("primary").Text=="#447799","an intervening tank revision keeps the old draft available for deliberate review")
find("CloseTankConfiguration").Activated:Fire()
close()
local oldService=game.GetService
local heartbeat=signal()
function game:GetService(service)
 if service=="RunService" then return {Heartbeat=heartbeat} end
 return oldService(self,service)
end
close=enter({arenaLobby="still-preparing",tankId="first",deadline=os.time()-1,
 selection={modeName="Team Deathmatch",worldName="Fixture field",rules={equipment="CannonOnly",duration=300}}})
assert(find("ArenaPreparation").Text:find("Preparation ended") and find("ArenaPreparation").Text:find("Fixture field"))
assert(find("TestTrainingGrounds").Text=="Return to Arena" and find("TankName").Text=="Merlin")
find("TestTrainingGrounds").Activated:Fire()
assert(destination.route=="competitions" and destination.params.tankId=="first" and destination.params.arenaLobby=="still-preparing")
close()
local delay=task.delay
local dismissNotice
task.delay=function(seconds,callback)
 if seconds==2 then dismissNotice=callback else delay(seconds,callback) end
end
close=enter({arenaLobby="bus-cap",tankId="first",deadline=os.time()+60,
 selection={modeName="Team Deathmatch",worldName="Fixture field",rules={busTurretMaximum=20.04,busDrivetrainMaximum=0}}})
find("Bus").Activated:Fire()
local function raiseAllocation(id)
 local row=find("Allocation_"..id)
 for _,control in made do
  if control.Parent==row and control:IsA("TextButton") and control.Text=="+" then control.Activated:Fire();return end
 end
 error("Missing allocation button")
end
local function notice(id)
 local row=find("Allocation_"..id)
 for _,control in made do
  if control.Parent==row and control.Name=="ArenaBusLimitNotice" then return control end
 end
 error("Missing limit notice")
end
raiseAllocation("turret")
assert(notice("turret").Visible and notice("turret").Text=="This game limits this device to 20.04% of the bus")
assert(dismissNotice);dismissNotice()
assert(not notice("turret").Visible)
raiseAllocation("drivetrain")
assert(notice("drivetrain").Visible and notice("drivetrain").Text=="This game limits this device to 0% of the bus")
find("ApplyTankConfiguration").Activated:Fire()
assert(record.first.bus.allocations.turret==20.04 and record.first.bus.allocations.drivetrain==0)
close()
dismissNotice()
task.delay=delay
do
 local Components=require("VehicleComponents")
 local Classes=require("TankClasses")
 local Hardware=require("BWChassis")
 single=true
 for _,class in Classes.Order do
  for _,mobility in {"mobility.wheels","mobility.tracks"} do
   made={}
   local record=record.first
   local assembly=Components.classAssembly(class,mobility,"weapon.cannon")
   local profile=Components.resolve(assembly)
   record.assembly=assembly
   record.equipment={};record.inventory={}
   for _,slot in require("OwnedAssembly").slots do
    local catalogId=profile.Installed[slot]
    if catalogId then
     record.equipment[slot]=slot
     table.insert(record.inventory,{id=slot,catalogId=catalogId,assigned={id="first",slot=slot}})
    end
   end
   record.bus=Hardware.categoryDraft(assert(Hardware.fromCategories({
    allocations={drivetrain=20,turret=20,weapon=20,scanners=20},tuning={weapon=.5,scanners=.5},
   },profile,profile.Computer.Tier)))
   close=enter({tankId="first"})
   find("Bus").Activated:Fire()
   local count=profile.Computer.threads
   for bus=1,count do assert(find("Bus"..bus),"installed bus is visible in the workbench") end
   for _,item in made do assert(item.Name~="Bus"..(count+1),"workbench does not invent an extra bus") end
   if count>1 then
    local row=find("Allocation_drivetrain")
    for _,item in made do
     if item.Parent==row and item.Text=="Move to bus ›" then item.Activated:Fire();break end
    end
    local picker=find("Destination")
    for _,item in made do
     if item.Parent and item.Parent.Parent==picker and item.Text==tostring(count) then item.Activated:Fire();break end
    end
    find("ApplyTankConfiguration").Activated:Fire()
    assert(record.bus.wiring.drivetrain.bus==count,"the workbench saves a real assignment to the last bus")
   end
   close()
  end
 end
 print("Motor Pool showed the correct bus count for all ten assemblies and saved independent assignments")
end
game.GetService=oldService
Instance.new=factory
print("Motor Pool selection, preview paint, saved draft, and routed deployment passed")
