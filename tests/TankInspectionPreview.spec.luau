local lookup=mt.__index
mt.__index=function(self,key)
 if key=="PointToObjectSpace" then
  return function(cf,point)
   local delta=point-cf.Position
   return Vector3.new(delta:Dot(cf.RightVector),delta:Dot(cf.UpVector),-delta:Dot(cf.LookVector))
  end
 end
 return lookup(self,key)
end
Instance.new=function(class)
 local object=saveInstance(class)
 local original=getmetatable(object)
 setmetatable(object,{
  __index=function(self,key)
   if key=="Position" and self.CFrame then return self.CFrame.Position end
   return original.__index(self,key)
  end,
  __newindex=function(self,key,value)
   if key=="Parent" and value and value.children then table.insert(value.children,self) end
   rawset(self,key,value)
  end,
 })
 function object:FindFirstChild(name)
  for _,child in self.children do if child.Name==name then return child end end
 end
 if class=="Model" then
  function object:GetBoundingBox() return CFrame.new(),Vector3.new(10,6,15) end
 end
 table.insert(created,object)
 return object
end

local Preview=require("TankInspectionPreview")
local Components=require("VehicleComponents")
local Assemblies=require("VehicleAssemblies")
local parent=Instance.new("Frame")
local assembly=Components.copy(Assemblies.Rattler)
assembly.Weapon="weapon.gatling"
local sensor=assembly.Sensor or assembly.Sensors[0]
assembly.Sensor=sensor
assembly.Sensors={[0]=sensor}
local paint={primary="405070",secondary="508044",trim="FFD050"}
local section,slot
local view=Preview.new(parent,"Rattler",Components.encodeAssembly(assembly),paint,false,function(action,component) section=action;slot=component end)
check(view.renderer.model.Parent.Name=="InspectionWorld" and view.renderer.weaponId=="weapon.gatling",
 "the inspection mounts the actual equipped renderer inside a private WorldModel")
check(#view.renderer.scannerSensors==1 and view.renderer.wheels and not view.renderer.healthLabel,
 "the inspection shows saved physical equipment without battlefield overlays")
check(view.renderer.paintKey=="405070508044FFD050","inspection uses the production three-color paint mapping")
local old=view.camera.CFrame.Position
local gesture={UserInputType=Enum.UserInputType.MouseButton1,Position=Vector3.zero}
view.viewport.InputBegan:Fire(gesture)
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=Vector3.new(36,3,0)})
check((old-view.camera.CFrame.Position).Magnitude>1,"mouse drag orbits the actual vehicle")
UIS.InputEnded:Fire(gesture)
old=view.camera.CFrame.Position
local touch={UserInputType=Enum.UserInputType.Touch,Position=Vector3.zero}
view.viewport.InputBegan:Fire(touch)
touch.Position=Vector3.new(-24,4,0)
UIS.InputChanged:Fire(touch)
UIS.InputEnded:Fire(touch)
check((old-view.camera.CFrame.Position).Magnitude>1 and not view.drag,"touch drag orbits the vehicle and releases on touch end")
view.viewport:FindFirstChild("ComputerCallout").Activated:Fire()
check(section=="Equipment" and slot=="Computer","processor callout opens its equipment configuration")
view:destroy()
check(view.viewport.destroyed,"closing inspection removes the private viewport")
local thumbnail=Preview.new(parent,"Rattler",Components.encodeAssembly(assembly),paint,true)
local thumbnailPose=thumbnail.camera.CFrame.Position
thumbnail.viewport.InputBegan:Fire(gesture)
UIS.InputChanged:Fire({UserInputType=Enum.UserInputType.MouseMovement,Position=Vector3.new(36,3,0)})
check(not thumbnail.viewport.Active and #thumbnail.labels==0 and not thumbnail.viewport:FindFirstChild("ComputerLeader")
 and not thumbnail.viewport:FindFirstChild("ComputerCallout"),"the static thumbnail has no interactive labels or leader lines")
check((thumbnail.camera.CFrame.Position-thumbnailPose).Magnitude<.001 and not thumbnail.drag,"thumbnail input cannot orbit the camera")
thumbnail:destroy()

CFrame.new=saveNew;CFrame.Angles=saveAngles;CFrame.lookAt=saveLookAt
Instance.new=saveInstance
print("Production tank inspection assembly, paint, orbit, and callouts passed")
