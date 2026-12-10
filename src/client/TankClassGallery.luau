-- Home owns the gallery and its keyboard bindings. Each viewport uses a private camera.
local RunService=game:GetService("RunService")
local Players=game:GetService("Players")
local Input=game:GetService("UserInputService")
local WorldRequest=require(script.Parent.shell.WorldRequest)
local Gallery={}

local function createPanel(context,onClose)
local Shared=game.ReplicatedStorage.Shared
local Classes=require(Shared.TankClasses)
local Components=require(Shared.VehicleComponents)
local Simulation=require(Shared.TankSimulation)
local Renderer=require(script.Parent.TankRenderer)
local Armor=require(script.Parent.ArmorSurface)
local disposed=false
local gui=Instance.new("Frame")
gui.Name="TankClassGallery"
gui.Size=UDim2.fromScale(1,1)
gui.BackgroundTransparency=1
gui.ZIndex=20
gui.Parent=context.content

local function make(class,name,parent,x,y,w,h)
 local item=Instance.new(class)
 item.Name=name
 item.Position=UDim2.fromScale(x,y)
 item.Size=UDim2.fromScale(w,h)
 item.Parent=parent
 return item
end
local root=make("Frame","Comparison",gui,0,0,1,1)
root.BackgroundColor3=Color3.fromRGB(19,24,35)
root.Active=true
local tiles=make("Frame","Models",root,.02,.12,.96,.85)
tiles.BackgroundTransparency=1
local function button(name,parent,x,y,w,h,handler)
 local item=make("TextButton",name,parent,x,y,w,h)
 item.Text=name; item.TextScaled=true
 item.Font=Enum.Font.GothamMedium
 item.BackgroundColor3=Color3.fromRGB(42,53,68)
 item.TextColor3=Color3.fromRGB(235,241,251)
 item.Activated:Connect(handler)
 return item
end

local mobilityIds={"mobility.wheels","mobility.tracks"}
local paint={primary="556D83",secondary="9CABB8",trim="E4E6EA"}
local weapons={"weapon.cannon","weapon.gatling"}
local weaponIndex,uniform=1,false
local selection,drag
local mode="gallery"
local row=1
local preparing,prepared=false,false
local yaw,pitch=.60,.28
local cameraUpdates={}
local poseConnection
local galleryConnections={}
local function stopPose()
 if poseConnection then poseConnection:Disconnect();poseConnection=nil end
end
local rebuild
local function close()
 if disposed then return end
 disposed=true
 stopPose()
 for _,connection in galleryConnections do connection:Disconnect() end
 table.clear(galleryConnections)
 gui:Destroy()
 table.clear(cameraUpdates)
 drag=nil
 onClose()
end

local weaponButton=button("Cannon",root,.02,.022,.14,.07,function()
 weaponIndex=3-weaponIndex
 rebuild()
end)
local paintButton=button("Factory paint",root,.17,.022,.14,.07,function()
 uniform=not uniform
 rebuild()
end)
local function show(nextMode)
 mode=nextMode
 selection=nil;drag=nil
 rebuild()
end
button("Gallery",root,.32,.022,.12,.07,function() show("gallery") end)
button("Shared scale",root,.45,.022,.14,.07,function() show("scale") end)
button("Scorpion benchmark",root,.60,.022,.23,.07,function() show("benchmark") end)
button("Close [F8]",root,.84,.022,.14,.07,close)

local function scene(parent,x,y,w,h,groundWidth)
 local view=make("ViewportFrame","Tank",parent,x,y,w,h)
 view.BackgroundColor3=Color3.fromRGB(30,40,54)
 view.BorderSizePixel=0
 view.Ambient=Color3.fromRGB(163,174,192)
 view.LightColor=Color3.fromRGB(255,240,224)
 view.LightDirection=Vector3.new(-1,-2,-1)
 local world=Instance.new("WorldModel"); world.Parent=view
 local floor=Instance.new("Part")
 floor.Name="DisplayFloor"; floor.Size=Vector3.new(groundWidth,.4,30)
 floor.Position=Vector3.new(0,-.21,0); floor.Anchored=true
 floor.CanCollide=false; floor.CanTouch=false; floor.CanQuery=false
 floor.Color=Color3.fromRGB(51,62,76); floor.Material=Enum.Material.SmoothPlastic
 floor.Parent=world
 return view,world
end

local function mount(world,class,mobility,x,heading)
 local assembly=Components.classAssembly(class,mobilityIds[mobility],weapons[weaponIndex])
 local profile=Components.resolve(assembly)
 local state=Simulation.new(Vector3.new(x,0,0),assembly.Id,nil,profile)
 state.yaw=heading or 0; state.turretYaw=state.yaw
 local renderer=Renderer.new(class,assembly.Id,assembly.Weapon,{
  parent=world,components=profile,visualClass=class,scorpionBenchmark=true,
 })
 renderer:resetPose(state)
 renderer:update(state,0)
 renderer:setPaint(if uniform then paint else nil)
 return renderer,state,profile
end

local function caption(parent,title,x,y,w,h)
 local label=make("TextLabel","Title",parent,x,y,w,h)
 label.Text=title;label.TextScaled=true;label.BackgroundTransparency=1
 label.TextColor3=Color3.fromRGB(235,241,251)
 return label
end

local function tile(class,mobility,x,y,w,h)
 local holder=make("Frame",class,tiles,x,y,w,h)
 holder.BackgroundColor3=Color3.fromRGB(30,40,54)
 holder.BorderSizePixel=0
 local view,world=scene(holder,0,.10,1,.90,30)
 local renderer,state,profile=mount(world,class,mobility,0)
 local camera=Instance.new("Camera")
 camera.FieldOfView=36; camera.Parent=view; view.CurrentCamera=camera
 local function frameCamera()
  local center=Vector3.new(0,2,-.65)
  local aspect=view.AbsoluteSize.X/math.max(1,view.AbsoluteSize.Y)
  if aspect<=0 then return end
  local a,b=if selection then yaw else .60,if selection then pitch else .28
  local direction=Vector3.new(math.sin(a)*math.cos(b),math.sin(b),-math.cos(a)*math.cos(b))
  camera.CFrame=CFrame.lookAt(center+direction*((if selection then 23 else 28)/math.min(1,aspect)),center)
 end
 table.insert(cameraUpdates,frameCamera)
 view:GetPropertyChangedSignal("AbsoluteSize"):Connect(frameCamera)
 frameCamera()
 local title=class.." · "..(if mobility==1 then "Wheels" else "Treads")
 caption(holder,if selection then title.."  |  Drag to orbit" else title,0,0,1,.10)
 if not selection then
  local open=button("Inspect",holder,0,.88,1,.12,function() selection={class,mobility}; yaw=.60; pitch=.28; rebuild() end)
  open.BackgroundTransparency=.2
 else
  if class then
   local sweep
   sweep=button("Sweep mounts",holder,.68,.89,.31,.10,function()
    if poseConnection then
     stopPose()
     state.turretYaw=0;state.turretPitch=0;state.steeringAngle=0
     renderer:resetPose(state);renderer:update(state,0)
     sweep.Text="Sweep mounts"
     return
    end
    sweep.Text="Reset mounts"
    local time=0
    poseConnection=RunService.RenderStepped:Connect(function(dt)
     time+=dt
     state.turretYaw=time*.72
     local cycle=(math.sin(time*1.35)+1)/2
     state.turretPitch=profile.Turret.MinPitch+(profile.Turret.MaxPitch-profile.Turret.MinPitch)*cycle
     if renderer.wheels then state.steeringAngle=math.sin(time)*profile.Mobility.MaxSteer end
     renderer:update(state,dt)
    end)
   end)
  end
  view.Active=true
  view.InputBegan:Connect(function(input)
   if input.UserInputType==Enum.UserInputType.MouseButton1 then drag=input.Position end
  end)
 end
end

local function lineup(benchmark)
 local count=if benchmark then 2 else #Classes.Order
 local spacing=if benchmark then 15 else 13
 local width=count*spacing
 local view,world=scene(tiles,0,.08,1,.84,width+8)
 for i=1,count do
  local class=if benchmark then "Scorpion" else Classes.Order[i]
  local mobility=if benchmark then i else row
  mount(world,class,mobility,(i-(count+1)/2)*spacing,-.37)
  local title=if benchmark then (if i==1 then "Scorpion · Wheels" else "Scorpion · Treads") else class
  caption(tiles,title,(i-1)/count,.92,1/count,.07)
 end
 local camera=Instance.new("Camera")
 camera.FieldOfView=12
 camera.Parent=view;view.CurrentCamera=camera
 local function frameCamera()
  local aspect=view.AbsoluteSize.X/math.max(1,view.AbsoluteSize.Y)
  if aspect<=0 then return end
  local halfHeight=math.max(6.8,width/2/aspect)
  local distance=halfHeight/math.tan(math.rad(camera.FieldOfView/2))
  local center=Vector3.new(0,1.9,-.6)
  camera.CFrame=CFrame.lookAt(center+Vector3.new(0,.24,-.971)*distance,center)
 end
 view:GetPropertyChangedSignal("AbsoluteSize"):Connect(frameCamera)
 frameCamera()
 if benchmark then
  caption(tiles,"Scorpion benchmark · Shared ground and scale",.16,0,.68,.07)
 else
  button(if row==1 then "Showing wheels" else "Showing treads",tiles,.36,0,.28,.07,function()
   row=3-row; rebuild()
  end)
 end
end

function rebuild()
 stopPose()
 tiles:ClearAllChildren()
 table.clear(cameraUpdates)
 weaponButton.Text=if weaponIndex==1 then "Cannon" else "Gatling"
 paintButton.Text=if uniform then "Matched paint" else "Factory paint"
 if selection then
  tile(selection[1],selection[2],.15,0,.70,1)
 elseif mode=="benchmark" or mode=="scale" then
  lineup(mode=="benchmark")
 else
  for column,class in Classes.Order do
   for mobility=1,2 do tile(class,mobility,(column-1)*.20,(mobility-1)*.50,.19,.48) end
  end
 end
 if not prepared and not preparing then
  preparing=true
  task.spawn(function()
   Armor.prepareStudio()
   prepared=true;preparing=false
   if not disposed then rebuild() end
  end)
 end
end

 table.insert(galleryConnections,Input.InputChanged:Connect(function(input)
  if not drag or input.UserInputType~=Enum.UserInputType.MouseMovement then return end
  local delta=input.Position-drag
  drag=input.Position
  yaw-=delta.X*.012
  pitch=math.clamp(pitch+delta.Y*.008,-.08,1.12)
  for _,update in cameraUpdates do update() end
 end))
 table.insert(galleryConnections,Input.InputEnded:Connect(function(input)
  if input.UserInputType==Enum.UserInputType.MouseButton1 then drag=nil end
 end))
 table.insert(galleryConnections,Input.WindowFocusReleased:Connect(function() drag=nil end))
 rebuild()
 return close
end

local function attach(context,playerGui)
 local scope=context.scope
 local close
 local function eligible()
  return not scope.closed and context.router:current()=="home"
   and context.content.Visible and playerGui:GetAttribute("BattleWorksGameplayActive")~=true
 end
 local open=Instance.new("TextButton")
 open.Name="OpenTankClasses";open.Text="Tank classes"
 open.Font=Enum.Font.GothamMedium;open.TextSize=14
 open.TextColor3=Color3.fromRGB(235,241,251)
 open.BackgroundColor3=Color3.fromRGB(42,53,68)
 open.AnchorPoint=Vector2.new(1,0);open.Position=UDim2.new(1,-12,0,12)
 open.Size=UDim2.fromOffset(130,32);open.Parent=context.content
 scope:add(open)
 local function toggle()
  if not eligible() then return end
  if close then close();return end
  open.Visible=false
  close=createPanel(context,function()
   close=nil
   open.Visible=eligible()
  end)
 end
 scope:add(open.Activated:Connect(toggle))
 scope:add(Input.InputBegan:Connect(function(input,processed)
  if not processed and not Input:GetFocusedTextBox() and input.KeyCode==Enum.KeyCode.F8 then toggle() end
 end))
 scope:add(playerGui:GetAttributeChangedSignal("BattleWorksGameplayActive"):Connect(function()
  if close and not eligible() then close() end
  open.Visible=eligible() and close==nil
 end))
 scope:add(function() if close then close() end end)
end

function Gallery.mount(context)
 if not RunService:IsStudio() then return end
 task.defer(function()
  if context.scope.closed then return end
  local playerGui=Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
  local network=game.ReplicatedStorage:FindFirstChild("TankNetwork")
  if not playerGui or not network then return end
  local ok,response=pcall(WorldRequest,network,"ArenaPermissions")
  if ok and type(response)=="table" and response.ok==true and response.developer==true
   and not context.scope.closed and context.router:current()=="home"
   and playerGui:GetAttribute("BattleWorksGameplayActive")~=true then
   attach(context,playerGui)
  end
 end)
end
return Gallery
