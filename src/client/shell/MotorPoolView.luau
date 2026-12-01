local Preview = require(script.Parent.TankInspectionPreview)
local Workbench = require(script.Parent.HardwareWorkbench)
local ColorPicker = require(script.Parent.TankColorPicker)
local Shared = game.ReplicatedStorage.Shared
local Hardware = require(Shared.BWChassis)
local Allocation = require(Shared.BusAllocation)
local Components = require(Shared.VehicleComponents)
local Catalog = require(Shared.ComponentCatalog)
local Paint = require(Shared.TankPaint)

local lastId
local savedDraft
local ink = Color3.fromRGB(242, 238, 212)
local amber = Color3.fromRGB(241, 181, 75)
local olive = Color3.fromRGB(56, 68, 45)
local recess = Color3.fromRGB(34, 45, 31)

local function make(parent, class, name, properties)
 local instance = Instance.new(class)
 instance.Name = name
 for key, value in properties do instance[key] = value end
 instance.Parent = parent
 return instance
end

local function text(parent, value, size)
 return make(parent, "TextLabel", "Label", {
  Text = value, TextColor3 = ink, TextSize = size or 13, TextWrapped = true,
  Font = Enum.Font.GothamMedium, BackgroundTransparency = 1,
 })
end

local function control(parent, class, name, value)
 return make(parent, class, name, {
  Text = value, Font = Enum.Font.GothamMedium, TextSize = 13, TextWrapped = true,
  TextColor3 = ink, BackgroundColor3 = olive, BorderSizePixel = 0,
 })
end

local function stack(parent)
 make(parent, "UIListLayout", "Sections", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3)})
end

local function scroll(parent, name)
 local view = make(parent, "ScrollingFrame", name, {
  BackgroundColor3 = recess, BackgroundTransparency = .25, BorderSizePixel = 0,
  CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
  ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = amber, CanvasPosition = Vector2.zero,
 })
 stack(view)
 return view
end

local function mount(context)
 local live = true
 local busy = false
 local selectedId, tank, profile, busDraft, paintDraft, preview, section
 local paintChanged, busChanged, confirmation
 local readSerial=0
 local rows = {}
 local root = context.content
 local function connect(event, handler) return context.scope:add(event:Connect(handler)) end
 local network = game.ReplicatedStorage:FindFirstChild("TankNetwork")
 local remote = network and network:FindFirstChild("GarageConfiguration")
 local function request(...)
  if remote then
   local ok, result = pcall(remote.InvokeServer, remote, ...)
   if ok and type(result)=="table" then return result end
  end
  return {ok=false,message="Motor Pool is unavailable. Try again."}
 end
 local inventory = scroll(root, "OwnedTanks")
 local right = make(root,"Frame","Inspection",{BackgroundTransparency=1})
 local name = control(right,"TextBox","TankName","")
 name.ClearTextOnFocus = false
 name.PlaceholderText = "Tank name"
 name.Position = UDim2.fromOffset(0,0); name.Size = UDim2.new(1,-60,0,30)
 local rename = control(right,"TextButton","SaveTankName","Save")
 rename.Position = UDim2.new(1,-55,0,0); rename.Size = UDim2.fromOffset(55,30)
 local actions = make(right,"Frame","InspectionActions",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,34),Size=UDim2.new(1,0,0,34)})
 local stage = make(right,"Frame","VehicleStage",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,72)})
 local drawer = scroll(right,"Configuration")
 local busPanel = make(drawer,"Frame","BusSettings",{BackgroundTransparency=1,Size=UDim2.new(1,-4,0,0),AutomaticSize=Enum.AutomaticSize.Y})
 local contents = text(drawer,"")
 contents.Size=UDim2.new(1,-8,0,0);contents.AutomaticSize=Enum.AutomaticSize.Y;contents.LayoutOrder=-1
 contents.TextXAlignment=Enum.TextXAlignment.Left;contents.TextYAlignment=Enum.TextYAlignment.Top
 local source = control(drawer,"TextBox","BunnySource","")
 source.TextEditable=false;source.MultiLine=true;source.ClearTextOnFocus=false;source.Font=Enum.Font.Code
 source.TextXAlignment=Enum.TextXAlignment.Left;source.TextYAlignment=Enum.TextYAlignment.Top
 source.Size=UDim2.new(1,-8,0,0);source.AutomaticSize=Enum.AutomaticSize.Y
 local paintCard = make(drawer,"Frame","PaintSettings",{BackgroundColor3=olive,Size=UDim2.new(1,-4,0,158),LayoutOrder=3})
 local feedback = text(right, "Loading Motor Pool…", 12)
 feedback.Position=UDim2.new(0,0,1,-71);feedback.Size=UDim2.new(1,0,0,26)
 local footer = make(right,"Frame","MotorPoolActions",{BackgroundTransparency=1,Position=UDim2.new(0,0,1,-42),Size=UDim2.new(1,0,0,40)})
 local primary = control(footer,"TextButton","TestTrainingGrounds","Test on the Training Grounds")
 local apply = control(footer,"TextButton","ApplyTankConfiguration","Apply")
 local cancel = control(footer,"TextButton","CloseTankConfiguration","Close")
 primary.BackgroundColor3=amber;primary.TextColor3=recess
 local fields, fieldBaseline = {}, {}
 local picker
 local function paintPreview()
  local values={}
  for role,field in fields do values[role]=field.Text end
  local valid=Paint.normalize(values)
  if valid then
   paintDraft=valid;paintChanged=true
   if preview then preview:setPaint(valid) end
  end
  return valid
 end
 for index,role in Paint.Roles do
  local y=6+(index-1)*49
  local label=text(paintCard,role:sub(1,1):upper()..role:sub(2))
  label.Position=UDim2.new(.04,0,0,y);label.Size=UDim2.new(.29,0,0,23);label.TextXAlignment=Enum.TextXAlignment.Left
  local field=control(paintCard,"TextBox",role,"")
  field.ClearTextOnFocus=false;field.Font=Enum.Font.Code
  field.Position=UDim2.new(.35,0,0,y);field.Size=UDim2.new(.57,0,0,23)
  fields[role]=field
  connect(field:GetPropertyChangedSignal("Text"),function()
   if live and tank and not busy and field.Text~=fieldBaseline[role] then
    paintChanged=true;paintPreview()
   end
  end)
  local custom = control(paintCard,"TextButton","Custom_"..role,"CUSTOM")
  custom.TextSize=11;custom.Position=UDim2.new(.96,-56,0,y+26);custom.Size=UDim2.fromOffset(56,19)
  connect(custom.Activated,function()
   if tank and not busy then picker:open(role,Paint.hex(field.Text) or (paintDraft or Paint.Default)[role]) end
  end)
  for slot,hex in ipairs(Paint.Swatches) do
   local fraction=(slot-1)/#Paint.Swatches
   local swatch=control(paintCard,"TextButton",hex,"")
   swatch.BackgroundColor3=Paint.color(hex)
   swatch.Position=UDim2.new(.04+.92*fraction,-60*fraction,0,y+26)
   swatch.Size=UDim2.new(.92/#Paint.Swatches,-60/#Paint.Swatches-2,0,19)
   connect(swatch.Activated,function() if not busy then picker:close();field.Text="#"..hex;paintPreview() end end)
  end
 end
 picker=ColorPicker.new(paintCard,drawer,connect,function(role,value) fields[role].Text=value;paintPreview() end,158)
 local workbench
 local function updateBus()
  local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
  if not config then return end
  local devices=Allocation.categoryDevices(busDraft,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
  if not next(profile.Sensors) then devices.scanners=nil end
  workbench:update(devices,1,config,profile,false)
 end
 workbench=Workbench.new(busPanel,connect,{
  scroll=drawer,
  active=function() return live and section=="Bus" and tank~=nil and not busy and not confirmation end,
  allocate=function(id,amount)
   local devices=Allocation.categoryDevices(busDraft,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
   Allocation.adjust(devices,id,math.floor(amount*10+.5)/10)
   for device,state in devices do busDraft.allocations[device]=state.allocation end
   busChanged=true;updateBus()
  end,
  tune=function(id,value) busDraft.tuning[id]=math.floor(value*100+.5)/100;busChanged=true;updateBus() end,
 })
 context.scope:add(function()
  live=false;picker:close();workbench:destroy()
  if preview then preview:destroy() end
  for _,row in rows do if row.thumbnail then row.thumbnail:destroy() end end
 end)

 local function hasPaintEdits()
  if paintChanged then return true end
  for role,field in fields do if field.Text~=fieldBaseline[role] then return true end end
  return false
 end
 local function dirty() return tank and (busChanged or hasPaintEdits() or name.Text~=tank.name) end
 local function layout()
  local width=root.AbsoluteSize.X
  local rail=math.clamp(math.floor(width*.24),72,198)
  inventory.Position=UDim2.fromOffset(3,3);inventory.Size=UDim2.new(0,rail,1,-6)
  right.Position=UDim2.fromOffset(rail+10,3);right.Size=UDim2.new(1,-rail-14,1,-6)
  local drawerHeight=if section and not confirmation then math.clamp(math.floor((root.AbsoluteSize.Y-145)*.46),0,290) else 0
  stage.Size=UDim2.new(1,0,1,-145-drawerHeight)
  drawer.Position=UDim2.new(0,0,1,-73-drawerHeight);drawer.Size=UDim2.new(1,0,0,drawerHeight)
 end
 local function updateFooter()
  layout()
  local ready=tank~=nil
  name.Visible=ready;rename.Visible=ready;actions.Visible=ready
  drawer.Visible=ready and section~=nil and not confirmation
  primary.Visible=ready
  apply.Visible=ready and (confirmation~=nil or section=="Bus" or section=="Appearance")
  cancel.Visible=ready and (confirmation~=nil or section~=nil)
  primary.Text=if confirmation then confirmation.label else "Test on the Training Grounds"
  apply.Text=if confirmation then "Save first" else "Apply"
  cancel.Text=if confirmation then "Cancel" else "Close"
  primary.Size=UDim2.new(if apply.Visible then .61 elseif cancel.Visible then .82 else 1,-3,1,0)
  apply.Position=UDim2.new(.61,0,0,0);apply.Size=UDim2.new(.21,-3,1,0)
  cancel.Position=UDim2.new(.82,0,0,0);cancel.Size=UDim2.new(.18,0,1,0)
 end
 local function showSection(nextSection, slot)
  if busy or not tank or confirmation then return end
  section=nextSection
  drawer.CanvasPosition=Vector2.zero
  workbench:cancelDrag();picker:close()
  busPanel.Visible=section=="Bus"
  paintCard.Visible=section=="Appearance"
  source.Visible=section=="Bunny Code" and tank.program~=nil
  contents.Visible=section=="Equipment" or section=="Bunny Code" or section=="Bus"
  if section=="Equipment" then
   local lines={}
   local matching={}
   local function line(item)
    local installed=item.assigned
    local entry=Catalog[item.catalogId]
    local title=entry and entry.DisplayName or "Unknown equipment"
    local state=if not installed then "Available in inventory" elseif installed.id~=selectedId then "Assigned to "..installed.name else "Installed · "..installed.slot
    if item.compatible==false then state..=" · Incompatible with this assembly" end
    return title.."  /  "..state
   end
   if slot then
    for _,item in tank.inventory do
     if item.assigned and item.assigned.id==selectedId and (item.assigned.slot==slot or (slot=="Scanners" and item.assigned.slot:match("^sensor"))) then
      matching[item.id]=true
      table.insert(lines,line(item))
     end
    end
   end
   if #lines>0 then table.insert(lines,"") end
   for _,item in tank.inventory do if not matching[item.id] then table.insert(lines,line(item)) end end
   table.insert(lines,"\nEquipment changes require an authorized upgrade or installation workflow.")
   contents.Text=table.concat(lines,"\n")
  elseif section=="Bunny Code" then
   local title=tank.program and tank.program.name or "No assigned Bunny program."
   contents.Text=if tank.programError then title.."\n"..tank.programError else title
   source.Text=tank.program and tank.program.source or ""
  elseif section=="Bus" then
   contents.Text=string.format("%s · %d threads · %d ticks/cycle",profile.Computer.Tier,profile.Computer.threads,profile.Computer.ticks)
   updateBus()
  end
  updateFooter()
 end
 for index,id in ipairs({"Equipment","Bus","Appearance","Bunny Code"}) do
  local button=control(actions,"TextButton",id,if id=="Bus" then "Bus Configuration" else id)
  button.TextScaled=true
  make(button,"UITextSizeConstraint","ActionText",{MinTextSize=9,MaxTextSize=13})
  button.Position=UDim2.new((index-1)/4,0,0,0);button.Size=UDim2.new(.25,-3,1,0)
  connect(button.Activated,function() showSection(id) end)
 end
 connect(root:GetPropertyChangedSignal("AbsoluteSize"),layout)

 local function renderPaintFields()
  for role,field in fields do
   fieldBaseline[role]="#"..(paintDraft or Paint.Default)[role]
   field.Text=fieldBaseline[role]
  end
 end
 local function refreshThumbnails()
  local top=math.floor(inventory.CanvasPosition.Y/67)+1
  local bottom=top+math.max(1,math.ceil(inventory.AbsoluteSize.Y/67))+1
  for index,row in ipairs(rows) do
   local visible=index>=top and index<=bottom and row.entry.assembly~=nil
   if visible and not row.thumbnail then
    row.thumbnail=Preview.new(row.image,row.entry.model,row.entry.assembly,row.entry.paint,true)
   elseif not visible and row.thumbnail then row.thumbnail:destroy();row.thumbnail=nil end
  end
 end
 connect(inventory:GetPropertyChangedSignal("CanvasPosition"),refreshThumbnails)
 connect(inventory:GetPropertyChangedSignal("AbsoluteSize"),refreshThumbnails)

 local function readTank(id)
  busy=true;readSerial+=1
  local serial=readSerial
  local result=request("ReadOwnedTank",id)
  if not live or serial~=readSerial then return end
  busy=false
  if not result.ok then feedback.Text=result.message;return end
  tank=result.tank
  selectedId=id;lastId=id
  profile=Components.resolve(Components.decodeAssembly(tank.assembly))
  busDraft=Hardware.categoryDraft(tank.bus)
  paintDraft=tank.paint;busChanged=false;paintChanged=false;name.Text=tank.name
  if savedDraft and savedDraft.id==id and savedDraft.revision==tank.revision then
   busDraft=savedDraft.bus;paintDraft=savedDraft.paint;paintChanged=savedDraft.paintChanged;busChanged=savedDraft.busChanged
   name.Text=savedDraft.name
  end
  renderPaintFields()
  if savedDraft and savedDraft.id==id then
   if savedDraft.revision==tank.revision then
    for role,value in savedDraft.fields do
     fieldBaseline[role]=value
     fields[role].Text=value
    end
   end
   savedDraft=nil
  end
  if preview then preview:destroy() end
  preview=Preview.new(stage,tank.model,tank.assembly,paintDraft,false,showSection)
  for _,row in rows do row.button.BackgroundColor3=if row.entry.id==id then olive else recess end
  feedback.Text=tank.programError or ""
  showSection(nil)
 end
 context.scope:add(function()
  if dirty() then
   local values={}
   for role,field in fields do values[role]=field.Text end
   savedDraft={id=selectedId,revision=tank.revision,bus=busDraft,paint=paintDraft,paintChanged=hasPaintEdits(),busChanged=busChanged,name=name.Text,fields=values}
  end
 end)

 local function saveName()
  if name.Text==tank.name then return true end
  local result=request("RenameTank",selectedId,name.Text)
  if not live then return false end
  if not result.ok then feedback.Text=result.message;return false end
  for _,entry in result.tanks do
   if entry.id==selectedId then
    tank.name=entry.name;name.Text=entry.name
    for _,row in rows do
     if row.entry.id==selectedId then row.caption.Text=entry.name.."\n"..entry.model end
    end
   end
  end
  local latest=request("ReadOwnedTank",selectedId)
  if not live then return false end
  if latest.ok then tank.revision=latest.tank.revision end
  feedback.Text="Tank name saved."
  return true
 end
 local function saveConfiguration()
  local repaint=hasPaintEdits()
  if not busChanged and not repaint then return true end
  if repaint and not paintPreview() then feedback.Text="Enter three six-digit hex colors.";return false end
  local result=request("SaveMotorPoolConfiguration",selectedId,{bus=busDraft,paint=if repaint then paintDraft else nil,revision=tank.revision})
  if not live then return false end
  if not result.ok then feedback.Text=result.message;return false end
  tank=result.tank
  busDraft=Hardware.categoryDraft(tank.bus);paintDraft=tank.paint
  busChanged=false;paintChanged=false
  renderPaintFields()
  if preview then preview:setPaint(paintDraft) end
  if savedDraft and savedDraft.id==selectedId then savedDraft=nil end
  for _,row in rows do
   if row.entry.id==selectedId then
    row.entry.paint=paintDraft
    if row.thumbnail then row.thumbnail:setPaint(paintDraft) end
   end
  end
  feedback.Text="Tank configuration saved."
  return true
 end
 local function deploy()
  local result=request("ValidateOwnedTank",selectedId)
  if not live then return end
  if not result.ok then feedback.Text=result.message;return end
  local ok,message=context.router:navigate("battle",{tankId=selectedId,returnRoute="motor_pool"})
  if not ok and live then feedback.Text=message end
 end
 local function ask(label, nextStep)
  confirmation={label=label,run=nextStep}
  feedback.Text="This tank has unsaved changes."
  updateFooter()
 end
 local function discard()
  busDraft=Hardware.categoryDraft(tank.bus);paintDraft=tank.paint;name.Text=tank.name
  busChanged=false;paintChanged=false
  renderPaintFields();preview:setPaint(paintDraft)
 end
 local function finish(save)
  local pending=confirmation
  if save then
   if not saveConfiguration() or not saveName() then return end
  else discard() end
  if not live then return end
  confirmation=nil
  updateFooter()
  pending.run()
 end
 connect(rename.Activated,function()
  if busy or not tank then return end
  busy=true;saveName();busy=false
 end)
 connect(apply.Activated,function()
  if busy or not tank then return end
  busy=true
  if confirmation then finish(true) else saveConfiguration() end
  busy=false
 end)
 connect(cancel.Activated,function()
  if busy then return end
  if confirmation then confirmation=nil;feedback.Text="";updateFooter()
  elseif section then showSection(nil) end
 end)
 connect(primary.Activated,function()
  if busy or not tank then return end
  if not confirmation and dirty() then ask("Discard & Test",deploy);return end
  busy=true
  if confirmation then finish(false) else deploy() end
  busy=false
 end)

 updateFooter()
 task.defer(function()
  if not live then return end
  local roster=request("ReadMotorPool",nil,"inspection")
  if not live then return end
  if not roster.ok or #roster.tanks==0 then
   feedback.Text=roster.message or "No owned tanks. Accept an assignment in Training Grounds."
   return
  end
  local initial=roster.tanks[1].id
  for index,entry in ipairs(roster.tanks) do
   if entry.id==lastId then initial=entry.id end
   local button=control(inventory,"TextButton","OwnedTank","")
   button.BackgroundColor3=recess;button.Size=UDim2.new(1,-4,0,64);button.LayoutOrder=index
   local image=make(button,"Frame","Thumbnail",{BackgroundTransparency=1,Size=UDim2.fromScale(.40,1)})
   local caption=text(button,entry.name.."\n"..entry.model,11)
   caption.Position=UDim2.fromScale(.41,0);caption.Size=UDim2.fromScale(.58,1);caption.TextXAlignment=Enum.TextXAlignment.Left
   rows[index]={entry=entry,button=button,image=image,caption=caption}
   connect(button.Activated,function()
    if busy or confirmation or entry.id==selectedId then return end
    if dirty() then ask("Discard & Switch",function() readTank(entry.id) end)
    else readTank(entry.id) end
   end)
  end
  refreshThumbnails();readTank(initial)
 end)
end

return {layout="standard",mount=mount,unmount=function()end}
