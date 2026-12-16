local Preview=require("TankInspectionPreview")
local Page=require("MotorPoolView")
local Assemblies=require("VehicleAssemblies")
local previewCalls={}
local failPaintRefresh=false
Preview.new=function(parent,model,assembly,paint,thumbnail,onSelect)
 local preview={model=model,paint=paint,thumbnail=thumbnail,onSelect=onSelect}
 function preview:focusComponent() end
 function preview:setPaint(value)
  if failPaintRefresh then failPaintRefresh=false;error("injected preview failure") end
  self.paint=value
 end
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
local libraryCollection,fleetSaved
local requestCount=0
local publicPhase,assignedMatch
local network={}
local remote={InvokeServer=function(_,action,id,draft)
 requestCount+=1
 if action=="ArenaPublicState" then return {ok=publicPhase~=nil,entry=publicPhase~=nil,lobby=publicPhase and {id="timed-preparation",phase=publicPhase}} end
 if action=="ArenaPrivateState" then return {ok=true,lobby=assignedMatch and {match={id=assignedMatch,state="Countdown"}}} end
 if action=="ReadMotorPool" then return {ok=true,tanks=roster(),
  inventory={{id="gatling",catalogId="weapon.gatling"},{id="cannon",catalogId="weapon.cannon"},{id="cannon_spare",catalogId="weapon.cannon",assigned={id="second",name="Comet",slot="Weapon"}}},programs={{id="practice",name="Practice"}}} end
 if action=="SaveFleetTheme" then fleetSaved=clone(id);return {ok=true,paint=id} end
 if action=="TankPackages" then
  if id=="CollectionList" then return {ok=true,collections=if libraryCollection then {libraryCollection} else {}} end
  if id=="CollectionSave" then
   libraryCollection=clone(draft);libraryCollection.id="collection_one";libraryCollection.revision=1
   return {ok=true,id=libraryCollection.id}
  end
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
  tank.bus=clone(draft.bus);tank.paint=clone(draft.paint or tank.paint);tank.revision+=1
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

local destination,confirmNavigation
local function enter(params,onNavigationPreference)
 local resources={}
 local scope={add=function(_,resource) table.insert(resources,resource) end}
 local content=Instance.new("Frame");content.Name="MotorPoolTestContent"
 local context={content=content,scope=scope,params=params,setNavigationPreference=onNavigationPreference,router={navigate=function(_,route,params) destination={route=route,params=params};return true end}}
 Page.mount(context)
 confirmNavigation=context.confirmNavigation
 return function()
  for index=#resources,1,-1 do
   local resource=resources[index]
   if type(resource)=="function" then resource() else resource:Disconnect() end
  end
 end
end
local close=enter()
local compactMenu=find("ReturnMainNavigation")
local shellContent=find("MotorPoolTestContent")
assert(compactMenu.Visible,"compact Motor Pool provides a Main Menu exit")
shellContent:SetAttribute("HasDogTagNavigation",true)
shellContent:GetAttributeChangedSignal("HasDogTagNavigation"):Fire()
assert(not compactMenu.Visible,"wide Motor Pool uses the shell dog tags without a duplicate exit")
shellContent:SetAttribute("HasDogTagNavigation",false)
shellContent:GetAttributeChangedSignal("HasDogTagNavigation"):Fire()
assert(compactMenu.Visible,"the exit returns when the dog-tag rail is hidden")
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
 assert(find("Configuration").Size.Y.Offset>=0,"the paint drawer remains usable")
 if size.X<760 then assert(find("VehicleStage").Size.Y.Offset<=64,"compact paint layouts use a thumbnail")
 else assert(find("VehicleStage").Size.Y.Offset>64,"wide paint layouts have a large tank preview") end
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
table.insert(tank.inventory,{id="comet_weapon",catalogId="weapon.cannon",assigned={id="second",name="Comet",slot="Weapon"}})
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
assert(find("Installed_Chassis").Text:find("Chassis",1,true) and find("Installed_sensor0"))
local activeTabs=0
for _,underline in made do
 if underline.Name=="SelectedUnderline" and underline.Parent and underline.Parent.Parent==find("InspectionActions") and underline.Visible then
  activeTabs+=1
  assert(underline.Parent==find("Equipment"))
 end
end
assert(activeTabs==1)
assert(not find("VehicleStage").Visible and not find("ApplyTankConfiguration").Active)
local root=find("MotorPoolTestContent")
root.AbsoluteSize=Vector2.new(420,620)
root:GetPropertyChangedSignal("AbsoluteSize"):Fire()
assert(not find("MasterList").Visible and find("DetailList").Visible)
find("EquipmentCategories").Activated:Fire()
assert(find("MasterList").Visible and not find("DetailList").Visible)
find("Installed_Weapon").Activated:Fire()
assert(find("Equipment_comet_weapon").Text:find("Comet · Weapon",1,true),"compact equipment rows show the donor tank and slot")
assert(find("Equipment_comet_weapon").AutomaticSize==Enum.AutomaticSize.Y)
root.AbsoluteSize=Vector2.new(1050,720)
root:GetPropertyChangedSignal("AbsoluteSize"):Fire()
assert(find("MasterList").Visible and find("DetailList").Visible)
find("Equipment_spare").Activated:Fire()
assert(not find("ApplyTankConfiguration").Active,"Selecting is read-only")
find("EquipSelected").Activated:Fire()
assert(find("Installed_Weapon").Text:find("Gatling",1,true) and find("ApplyTankConfiguration").Active)
assert(record.first.equipment.Weapon=="owned_Weapon","Equipping only stages a draft")
find("CloseTankConfiguration").Activated:Fire()
find("Discard changes").Activated:Fire()
assert(not find("EquipmentWorkspace").Visible,"discard and close returns to the tank overview")
find("ApplyTankConfiguration").Activated:Fire()
assert(record.first.equipment.Weapon=="owned_Weapon","Close leaves saved equipment intact")
find("Equipment").Activated:Fire()
find("Equipment_spare").Activated:Fire()
find("EquipSelected").Activated:Fire()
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
find("Discard changes").Activated:Fire()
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
assert(find("Countdown").Text=="0" and find("Countdown").TextSize==48)
assert(find("TestTrainingGrounds").Text=="Return to Arena" and find("TankName").Text=="Merlin")
find("ReturnMotorPoolWorkspace").Activated:Fire()
assert(destination.route=="competitions" and destination.params.tankId=="first" and destination.params.arenaLobby=="still-preparing")
close()
local originalTime=os.time
local now=originalTime()
os.time=function() return now end
publicPhase="Prepare"
assignedMatch=nil
close=enter({arenaLobby="timed-preparation",tankId="first",deadline=now+30,
 selection={modeName="Team Battle",worldName="Fixture field",rules={equipment="CannonOnly"}}})
assert(find("Countdown").Text=="30")
find("Appearance").Activated:Fire()
find("primary").Text="#113355"
find("primary"):GetPropertyChangedSignal("Text"):Fire()
local saved=record.first.paint and record.first.paint.primary
now+=30
publicPhase="Allocating"
assignedMatch="timed-preparation"
heartbeat:Fire()
assert(destination and destination.route=="competitions" and destination.params.arenaLobby=="timed-preparation")
assert((record.first.paint and record.first.paint.primary)==saved,"automatic match handoff leaves the draft uncommitted")
close()
os.time=originalTime
publicPhase=nil
assignedMatch=nil
close=enter({tankId="first"})
find("Appearance").Activated:Fire()
assert(find("primary").Text=="#113355","unapplied Arena configuration survives in Motor Pool")
find("CloseTankConfiguration").Activated:Fire()
find("Discard changes").Activated:Fire()
close()
local preferences={}
close=enter({arenaFormat="two_vs_two",tankId="first"},function(value) table.insert(preferences,value) end)
assert(preferences[#preferences]=="Retracted")
find("Inventory").Activated:Fire()
assert(find("MotorPoolWorkspace").Visible)
for _,value in preferences do assert(value=="Retracted","Arena-origin Inventory does not expand the dog tags") end
for _,button in made do
 if button.Name=="OwnedTank" and button.LayoutOrder==1 then button.Activated:Fire() end
end
destination=nil
find("Appearance").Activated:Fire()
find("primary").Text="#887766"
find("primary"):GetPropertyChangedSignal("Text"):Fire()
find("ReturnMotorPoolWorkspace").Activated:Fire()
assert(not destination and find("TestTrainingGrounds").Text=="Return with Draft")
find("ReturnMotorPoolWorkspace").Activated:Fire()
assert(not destination,"a second Back cannot bypass draft confirmation")
find("ApplyTankConfiguration").Activated:Fire()
assert(destination.route=="competitions" and destination.params.arenaFormat=="two_vs_two"
 and destination.params.tankId=="first" and record.first.paint.primary=="887766")
close()
close=enter({arenaPrivate=true,tankId="first"})
find("Equipment").Activated:Fire()
find("CloseTankConfiguration").Activated:Fire()
assert(destination.route=="competitions" and not destination.params.arenaFormat and destination.params.tankId=="first")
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
   if class=="Bunny" and mobility=="mobility.tracks" then
    find("Equipment").Activated:Fire()
    find("Installed_sensor180").Activated:Fire()
    assert(find("Equipment_sensor0").Text:find("This tank · Scanner 0°",1,true),"a mounted scanner shows its current slot")
    find("Equipment_sensor0").Activated:Fire()
    find("EquipSelected").Activated:Fire()
    assert(find("EquipSelected").Text=="Confirm move" and not find("ApplyTankConfiguration").Active)
    find("EquipSelected").Activated:Fire()
    assert(find("Installed_sensor0").Text:find("Not installed",1,true))
    find("Installed_sensor0").Activated:Fire()
    assert(find("Equipment_sensor0").Text:find("This tank · Scanner 180°",1,true),"assignment follows the draft move")
    find("CloseTankConfiguration").Activated:Fire()
    find("Discard changes").Activated:Fire()
   end
   find("Bus").Activated:Fire()
   local count=profile.Computer.threads
   for bus=1,count do assert(find("Bus"..bus),"installed bus is visible in the workbench") end
   for _,item in made do assert(item.Name~="Bus"..(count+1),"workbench does not invent an extra bus") end
   if count==1 then
    for _,angle in {45,90,315} do find("ScannerDot"..angle).Activated:Fire() end
    find("ApplyTankConfiguration").Activated:Fire()
    local saved=assert(Hardware.fromCategories(record.bus,profile,"Bunny"))
    assert(saved.allocations.scanners==20 and saved.devices.sensor0.allocation==20 and not saved.devices.sensor45,
     "Motor Pool stages and saves scanner redistribution at the unchanged allocation")
   else
    local row=find("Allocation_drivetrain")
    for _,item in made do
     if item.Parent==row and item.Text=="Move to bus ›" then item.Activated:Fire();break end
    end
    local picker=find("Destination")
    local root=find("MotorPoolTestContent")
    assert(picker.Parent==root and root:GetAttribute("BattleWorksRouteModal"),"bus options own a separate modal")
    local options=find("Bus "..count).Parent
    for bus=1,count do assert(find("Bus "..bus).Parent==options) end
    assert(find("Close").Parent~=options,"the close control is in the fixed header")
    if count==8 then
     local grid
     for _,child in made do if child.Parent==options and child.ClassName=="UIGridLayout" then grid=child end end
     for _,width in {190,380} do
      options.AbsoluteSize=Vector2.new(width,200)
      options:GetPropertyChangedSignal("AbsoluteSize"):Fire()
      local cell=grid.CellSize.X
      local columns=grid.FillDirectionMaxCells
      assert(columns>=1 and columns<=4 and cell.Scale*width+cell.Offset<=width,
       "bus choices reflow within compact and desktop modal widths")
     end
    end
    find("Close").Activated:Fire()
    assert(not root:GetAttribute("BattleWorksRouteModal"),"dismissing the selector releases navigation")
    for _,item in made do
     if item.Parent==row and item.Text=="Move to bus ›" then item.Activated:Fire();break end
    end
    find("Bus "..count).Activated:Fire()
    assert(not root:GetAttribute("BattleWorksRouteModal"),"assignment releases navigation")
    if count==8 then
     local originalBus,firstAmount=record.bus.wiring and record.bus.wiring.sensor0.bus,record.bus.wiring and record.bus.wiring.sensor0.allocation
     assert(originalBus and firstAmount>0)
     local dot0,dot315=find("ScannerDot0"),find("ScannerDot315")
     dot0.Activated:Fire(Enum.UserInputType.MouseButton1)
     dot315.Activated:Fire(Enum.UserInputType.Touch)
     assert(dot0.Text=="+" and dot315.Text=="+","the radial graph reflects clicks and taps immediately")
     local segment
     for _,item in made do
      if item.Name=="sensor0" and item.Parent and item.Parent.Name=="Bandwidth" then segment=item end
     end
     assert(segment and segment.Size.X.Scale==0,"the scanner immediately stops using bus capacity")
     find("ApplyTankConfiguration").Activated:Fire()
     assert(record.bus.wiring.sensor0.allocation==0 and record.bus.wiring.sensor315.allocation==0)
     close()
     close=enter({tankId="first"})
     find("Bus").Activated:Fire()
     assert(find("ScannerDot0").Text=="+" and find("ScannerDot315").Text=="+")
     find("ScannerDot0").Activated:Fire()
     find("ScannerDot315").Activated:Fire()
     find("ApplyTankConfiguration").Activated:Fire()
     assert(record.bus.wiring.sensor0.bus==originalBus and record.bus.wiring.sensor0.allocation>0
      and record.bus.wiring.sensor315.allocation>0)
    else
     find("ApplyTankConfiguration").Activated:Fire()
    end
    assert(record.bus.wiring.drivetrain.bus==count,"the workbench saves a real assignment to the last bus")
   end
   close()
  end
 end
 print("Motor Pool showed the correct bus count for all ten assemblies and saved independent assignments")
end
do
 table.insert(record.first.inventory,{id="cannon",catalogId="weapon.cannon"})
 local done=enter()
 find("Inventory").Activated:Fire()
 find("Category_Weapons").Activated:Fire()
 local manifest=find("InventoryManifestScroll")
 manifest.CanvasPosition=Vector2.new(0,95)
 find("InventoryAsset_gatling").Activated:Fire()
 assert(find("Equip_gatling_first"),"selecting an item updates inspection")
 assert(find("InventoryManifestScroll")==manifest and manifest.CanvasPosition.Y==95,
  "selecting an inventory item keeps the mounted list and its scroll offset")
 find("InventoryAsset_cannon").Activated:Fire()
 assert(find("InventoryCategories").ScrollingDirection==Enum.ScrollingDirection.X)
 assert(find("EquipmentInstance_cannon_spare"),"grouped inventory exposes each owned instance")
 for _,element in made do assert(element.Name~="InventoryAsset_cannon_spare","identical equipment shares one catalog row") end
 find("EquipmentInstance_cannon_spare").Activated:Fire()
 assert(find("Equip_cannon_spare_first"),"equipment handoff preserves the chosen instance")
 assert(find("InventoryManifestScroll")==manifest and manifest.CanvasPosition.Y==95,"choosing an owned instance also preserves the results scroll")
 find("EquipmentInstance_cannon").Activated:Fire()

 find("Equip_cannon_first").Activated:Fire()
 assert(find("EquipmentWorkspace").Visible and find("Equipment_cannon").Text:find("Selected",1,true),"inventory opens the equipment workspace with the chosen instance selected")
 find("ReturnMotorPoolWorkspace").Activated:Fire()
 assert(find("MotorPoolWorkspace").Visible,"return preserves the inventory workspace")
 find("Packages").Activated:Fire()
 find("CreateCollection").Activated:Fire()
 find("CollectionName").Text="Training kit"
 find("Select_first").Activated:Fire()
 find("Browse_equipment").Activated:Fire()
 find("Select_cannon").Activated:Fire()
 find("Browse_programs").Activated:Fire()
 find("Select_practice").Activated:Fire()
 find("SaveCollection").Activated:Fire()
 assert(libraryCollection.name=="Training kit" and libraryCollection.members.tanks[1]=="first"
  and libraryCollection.members.equipment[1]=="cannon" and libraryCollection.members.programs[1]=="practice")
 find("Fleet Themes").Activated:Fire()
 local colorField=find("Fleet_primary")
 local swatch=find("FleetSwatch_"..require("TankPaint").Swatches[1])
 local exact=swatch.BackgroundColor3
 swatch.GuiState=Enum.GuiState.Hover
 swatch:GetPropertyChangedSignal("GuiState"):Fire()
 assert(swatch.BackgroundColor3==exact and swatch.AutoButtonColor==false,"fleet swatch stays true to its color on hover")
 find("FleetCustom_primary").Activated:Fire()
 assert(find("TankColorPicker").Visible,"Fleet Themes opens the shared custom color picker")
 local plane=find("SaturationValue")
 plane.InputBegan:Fire({UserInputType=Enum.UserInputType.MouseButton1,Position=plane.AbsolutePosition})
 assert(colorField.Text~="" and colorField.Text==find("ColorPreview").Text,"custom color updates the active fleet field")
 find("Done").Activated:Fire()
 assert(not find("TankColorPicker").Visible,"Done closes the shared color picker")
 colorField.Text="#123456"
 find("SaveFleetTheme").Activated:Fire()
 assert(fleetSaved.primary=="123456","fleet controls submit only a normalized palette")
 for cycle,hex in {"112244","223355","334466"} do
  find("Appearance_first").Activated:Fire()
  find("primary").Text="#"..hex
  find("primary"):GetPropertyChangedSignal("Text"):Fire()
  failPaintRefresh=cycle==2
  find("ApplyTankConfiguration").Activated:Fire()
  assert(record.first.paint.primary==hex,"Individual Paint commit survives a preview refresh failure")
  find("ReturnMotorPoolWorkspace").Activated:Fire()
  assert(find("Fleet_primary").Parent~=nil and find("MotorPoolWorkspace").Visible)
  local navigated=false
  confirmNavigation(function() navigated=true end)
  assert(navigated,"returning to Fleet Themes releases shell navigation")
 end
 done()
 print("Motor Pool workspace navigation, equipment handoff, cross-category package selection, and fleet palette passed")
end
game.GetService=oldService
Instance.new=factory
print("Motor Pool selection, preview paint, saved draft, and routed deployment passed")
