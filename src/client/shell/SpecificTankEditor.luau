local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Starts=require(Shared.SpecificTankStart)
local Components=require(Shared.VehicleComponents)
local Classes=require(Shared.TankClasses)
local Catalog=require(Shared.ComponentCatalog)
local Hardware=require(Shared.BWChassis)
local Allocation=require(Shared.BusAllocation)
local Workbench=require(script.Parent.HardwareWorkbench)
local Preview=require(script.Parent.TankInspectionPreview)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local IDE=require(script.Parent.Parent.BWIDE)
local Editor={}

function Editor.open(parent,value,apply,closed)
 local draft=Data.copy(value)
 local frame=Instance.new("Frame")
 frame.Name="SpecificTankConfiguration"
 frame.Size=UDim2.fromScale(1,1)
 Style.surface(frame,Style.navy)
 frame.Active=true
 frame.ZIndex=20
 frame.Parent=parent
 local connections={}
 local function connect(signal,callback)
  table.insert(connections,signal:Connect(callback))
 end
 local function button(parent,name,text,callback)
  local control=Instance.new("TextButton")
  control.Name=name;control.Text=text
  Style.control(control,if name=="Apply" then "primary" else "panel")
  control.TextSize=13
  control.Size=UDim2.new(1,-8,0,26)
  control.Parent=parent
  connect(control.Activated,callback)
  return control
 end
 local controls=Instance.new("ScrollingFrame")
 controls.Size=UDim2.new(.29,0,1,-38)
 controls.AutomaticCanvasSize=Enum.AutomaticSize.Y
 controls.CanvasSize=UDim2.fromOffset(0,0)
 controls.BackgroundTransparency=1
 controls.Parent=frame
 controls.ScrollBarThickness=4;controls.ScrollBarImageColor3=Style.edge
 local list=Instance.new("UIListLayout");list.Padding=UDim.new(0,4);list.Parent=controls
 local engineering=Instance.new("Frame")
 engineering.Position=UDim2.fromScale(.30,0)
 engineering.Size=UDim2.new(.70,0,1,-38)
 engineering.BackgroundTransparency=1
 engineering.Parent=frame
 local workbench,ide,refresh,preview,previewAssembly
 local previewFrame=Instance.new("Frame")
 previewFrame.Size=UDim2.new(1,-8,0,120);previewFrame.BackgroundTransparency=1;previewFrame.Parent=controls
 local assembly,profile,config
 local status=Instance.new("TextLabel")
 status.Size=UDim2.new(.65,0,0,30);status.Position=UDim2.new(.34,0,1,-34)
 status.BackgroundTransparency=1;status.TextColor3=Color3.fromRGB(255,216,140);status.TextWrapped=true
 status.Parent=frame
 local function close()
  if not frame.Parent then return end
  if ide then ide:destroy() end
  if preview then preview:destroy() end
  workbench:destroy()
  for _,connection in connections do connection:Disconnect() end
  frame:Destroy()
  closed()
 end
 local function cycle(values,current)
  return values[(table.find(values,current) or 0)%#values+1]
 end
 local function replace(nextAssembly)
  local ok,newProfile=pcall(Components.resolve,nextAssembly)
  if not ok then status.Text=tostring(newProfile);return end
  draft.assembly=Components.encodeAssembly(nextAssembly)
  local old= draft.bus
  if not Hardware.fromCategories(old,newProfile,newProfile.Computer.Tier) then
   draft.bus=Hardware.categoryDraft(Hardware.forTank(newProfile))
  end
  refresh()
 end
 local class=button(controls,"Class","",function()
  replace(Components.classAssembly(cycle(Classes.Order,profile.Chassis.VisualClass),assembly.Mobility,assembly.Weapon))
 end)
 local mobility=button(controls,"Mobility","",function()
  local nextAssembly=Components.zoneAssembly(assembly,if assembly.Mobility=="mobility.tracks" then "Rattler" else "Boomer",assembly.Weapon)
  if nextAssembly then replace(nextAssembly) end
 end)
 local controlsByComponent={}
 for _,slot in {"Drivetrain","Turret","Weapon","Bus"} do
  local ids={}
  for id,entry in Catalog do if entry.Type==slot then table.insert(ids,id) end end
  table.sort(ids)
  controlsByComponent[slot]=button(controls,slot,"",function()
   local nextAssembly=Data.copy(assembly)
   nextAssembly[slot]=cycle(ids,assembly[slot])
   replace(nextAssembly)
  end)
 end
 local sensors={}
 for _,angle in Hardware.Angles do
  local ids={"Empty"}
  for id,entry in Catalog do if entry.Type=="Sensor" then table.insert(ids,id) end end
  table.sort(ids)
  sensors[angle]=button(controls,"Sensor"..angle,"",function()
   local nextAssembly=Data.copy(assembly)
   nextAssembly.Sensors=nextAssembly.Sensors or {}
   local current=cycle(ids,nextAssembly.Sensors[angle] or "Empty")
   nextAssembly.Sensors[angle]=if current~="Empty" then current else nil
   local bus=Data.copy(draft.bus)
   if bus.wiring and current=="Empty" then bus.wiring["sensor"..angle]=nil end
   if not next(nextAssembly.Sensors) then bus.allocations.scanners=0 end
   draft.bus=bus
   replace(nextAssembly)
  end)
 end
 local affiliation=button(controls,"Affiliation","",function()draft.affiliation=cycle(Starts.Affiliations,draft.affiliation);refresh()end)
 local controller=button(controls,"Controller","",function()
  draft.controller=cycle(Starts.Controllers,draft.controller)
  if draft.controller~="BW" then draft.autoStart=false end
  refresh()
 end)
 local auto=button(controls,"AutoStart","",function()
  if draft.controller=="BW" then draft.autoStart=not draft.autoStart;refresh() end
 end)
 button(controls,"EditBW","Edit BW source",function()
  if ide then ide:destroy() end
  local gui=parent:FindFirstAncestorWhichIsA("PlayerGui")
  if not gui then return end
  ide=IDE.new(gui,nil,nil,nil,nil,function(source)
   draft.source=source
   return true
  end)
  ide:openLibrary(draft.source,"Specific Tank Start",profile.Computer.threads)
 end)
 local save=button(frame,"Apply","Apply",function()if apply(draft) then close() end end)
 save.Size=UDim2.new(.16,0,0,30);save.Position=UDim2.new(0,0,1,-34)
 local cancel=button(frame,"Cancel","Cancel",close)
 cancel.Size=save.Size;cancel.Position=UDim2.new(.17,0,1,-34)
 local function devices()
  return Allocation.editorDevices(draft.bus,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
 end
 workbench=Workbench.new(engineering,connect,{
  active=function() return frame.Parent~=nil and config~=nil end,
  allocate=function(id,value)
   local editorDevices=devices()
   Allocation.adjust(editorDevices,id,math.floor(value*10+.5)/10)
   if config.wiring then draft.bus.wiring=Hardware.captureWiring(editorDevices)
   else for key,device in editorDevices do draft.bus.allocations[key]=device.allocation end end
   refresh()
  end,
  assign=function(id,bus)
   local editorDevices=devices()
   if not Allocation.assign(editorDevices,id,bus,profile.Computer.threads) then status.Text="The destination bus has insufficient capacity.";return false end
   draft.bus.wiring=Hardware.captureWiring(editorDevices);refresh();return true
  end,
  tune=function(id,value) draft.bus.tuning[id]=value;refresh() end,
 })
 refresh=function()
  assembly=Components.decodeAssembly(draft.assembly)
  profile=Components.resolve(assembly)
  config=Hardware.fromCategories(draft.bus,profile,profile.Computer.Tier)
  if previewAssembly~=draft.assembly then
   if preview then preview:destroy() end
   preview=Preview.new(previewFrame,assembly.Id,draft.assembly,nil,true)
   previewAssembly=draft.assembly
  end
  class.Text="Class  •  "..profile.Chassis.VisualClass
  mobility.Text="Mobility  •  "..profile.Mobility.Kind
  for slot,control in controlsByComponent do control.Text=slot.."  •  "..Catalog[assembly[slot]].DisplayName end
  for angle,control in sensors do
   local id=profile.Installed["sensor"..angle]
   control.Text=angle.."°  •  "..(if id then Catalog[id].DisplayName else "Empty")
  end
  affiliation.Text="Affiliation  •  "..draft.affiliation
  controller.Text="Controller  •  "..draft.controller
  auto.Text="Auto-start BW  •  "..(if draft.autoStart then "On" else "Off")
  status.Text=if config then "" else "Review the bus configuration."
  if config then workbench:update(devices(),profile.Computer.threads,config,profile,config.wiring==true) end
 end
 refresh()
 return close
end
return Editor
