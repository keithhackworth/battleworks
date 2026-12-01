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
local requestCount=0
local network={}
local remote={InvokeServer=function(_,action,id,draft)
 requestCount+=1
 if action=="ReadMotorPool" then return {ok=true,tanks=roster()} end
 local tank=assert(record[id],"unknown tank")
 if action=="RenameTank" then tank.revision+=1;tank.name=draft;return {ok=true,tanks=roster()} end
 if action=="ValidateOwnedTank" then return {ok=true} end
 if action=="SaveMotorPoolConfiguration" then
  assert(draft.revision==tank.revision)
  tank.bus=clone(draft.bus);tank.paint=clone(draft.paint);tank.revision+=1
  lastSaved=id
 end
 return {ok=true,tank=clone(tank)}
end}
function network:FindFirstChild() return remote end
game.ReplicatedStorage.FindFirstChild=function() return network end

local destination
local function enter()
 local resources={}
 local scope={add=function(_,resource) table.insert(resources,resource) end}
 local content=Instance.new("Frame");content.Name="MotorPoolTestContent"
 Page.mount({content=content,scope=scope,router={navigate=function(_,route,params) destination={route=route,params=params};return true end}})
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
local content=find("MotorPoolTestContent")
for _,size in {Vector2.new(1024,800),Vector2.new(285,500),Vector2.new(470,254)} do
 content.AbsoluteSize=size
 content:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 assert(size.Y+find("VehicleStage").Size.Y.Offset>0 and size.X+find("Inspection").Size.X.Offset>120,
  "the preview retains usable space in the tested layout")
end
local before=requestCount
find("Bus").Activated:Fire()
find("Equipment").Activated:Fire()
assert(requestCount==before,"switching sections performs no writes")
find("TestTrainingGrounds").Activated:Fire()
assert(not destination and find("TestTrainingGrounds").Text=="Discard & Test")
find("ApplyTankConfiguration").Activated:Fire()
assert(lastSaved=="second" and record.second.paint.primary=="112233")
assert(destination.route=="battle" and destination.params.tankId=="second" and destination.params.returnRoute=="motor_pool","test uses the selected owned tank and returns to Motor Pool")
close()
close=enter()
assert(find("TankName").Text=="Comet II" and previewCalls[#previewCalls].paint.primary=="112233","return restores the last selection and refreshes saved data")
close()
Instance.new=factory
print("Motor Pool selection, preview paint, saved draft, and routed deployment passed")
