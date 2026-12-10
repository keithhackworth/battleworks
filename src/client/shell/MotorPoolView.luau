local IDE = require(script.Parent.Parent.BWIDE)
local Preview = require(script.Parent.TankInspectionPreview)
local Workbench = require(script.Parent.HardwareWorkbench)
local ColorPicker = require(script.Parent.TankColorPicker)
local Shared = game.ReplicatedStorage.Shared
local Hardware = require(Shared.BWChassis)
local BusLimits = require(Shared.ArenaBusLimits)
local Allocation = require(Shared.BusAllocation)
local Components = require(Shared.VehicleComponents)
local Catalog = require(Shared.ComponentCatalog)
local Paint = require(Shared.TankPaint)
local Assembly = require(Shared.OwnedAssembly)

local lastId
local savedDrafts={}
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
 local previewAssembly,previewThumbnail
 local paintChanged, busChanged, confirmation
 local equipmentDraft, programId, programEdit, transferDraft, configChanged
 local equipmentSlot, confirmTransfer, editor, validation
 local arena=context.params and context.params.arenaLobby and context.params
 local lobbyEnded=false
 local panelConnections={}
 local showSection,checkDraft,draftPayload,applySavedPackage,restoreDraft
 local validationSerial=0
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
 local progression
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
 local menu=make(drawer,"Frame","LoadoutChoices",{BackgroundTransparency=1,Size=UDim2.new(1,-4,0,0),AutomaticSize=Enum.AutomaticSize.Y})
 stack(menu)
 local packageName=control(menu,"TextBox","TankPackageName","")
 packageName.PlaceholderText="Package name";packageName.ClearTextOnFocus=false
 packageName.Size=UDim2.new(1,-4,0,30);packageName.LayoutOrder=-2;packageName.Visible=false
 local packages={selected=nil,confirmDelete=false}
 local source = control(drawer,"TextBox","BunnySource","")
 source.TextEditable=false;source.MultiLine=true;source.ClearTextOnFocus=false;source.Font=Enum.Font.Code
 source.TextXAlignment=Enum.TextXAlignment.Left;source.TextYAlignment=Enum.TextYAlignment.Top
 source.Size=UDim2.new(1,-8,0,0);source.AutomaticSize=Enum.AutomaticSize.Y;source.LayoutOrder=2
 local paintCard = make(drawer,"Frame","PaintSettings",{BackgroundColor3=olive,Size=UDim2.new(1,-4,0,158),LayoutOrder=3})
 local arenaStatus=text(right,"",12)
 arenaStatus.Name="ArenaPreparation"
 arenaStatus.Size=UDim2.new(1,0,0,54)
 arenaStatus.Position=UDim2.fromOffset(0,69)
 arenaStatus.Visible=arena~=nil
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
 local busMaximums=BusLimits.maximums(arena and arena.selection.rules)
 local function busDevices(config)
  local devices=Allocation.editorDevices(busDraft,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
  for id,maximum in if lobbyEnded then {} else busMaximums do
   if devices[id] then devices[id].maximum=maximum end
  end
  return devices
 end
 local function updateBus()
  local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
  if not config then return end
  local devices=busDevices(config)
  if not next(profile.Sensors) then devices.scanners=nil end
  workbench:update(devices,if config.wiring then Hardware.Tiers[config.tier].threads else 1,config,profile,config.wiring==true)
 end
 local function busEdited()
  busChanged=true;validation=nil;validationSerial+=1
  local serial=validationSerial
  feedback.Text="Checking unsaved bus changes…"
  updateBus()
  task.delay(.65,function()
   if live and serial==validationSerial and not busy then checkDraft() end
  end)
 end
 workbench=Workbench.new(busPanel,connect,{
  scroll=drawer,
  active=function() return live and section=="Bus" and tank~=nil and not busy and not confirmation end,
  allocate=function(id,amount)
   local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
   local devices=busDevices(config)
   local requested=if amount==devices[id].maximum then amount else math.floor(amount*10+.5)/10
   Allocation.adjust(devices,id,requested)
   if config.wiring then busDraft.wiring=Hardware.captureWiring(devices)
   else for device,state in devices do busDraft.allocations[device]=state.allocation end end
   busEdited()
  end,
  assign=function(id,bus)
   local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
   local devices=busDevices(config)
   if not Allocation.assign(devices,id,bus,profile.Computer.threads) then
    feedback.Text="The destination bus has insufficient capacity."
    return false
   end
   busDraft.wiring=Hardware.captureWiring(devices)
   busEdited()
   return true
  end,
  scannerPlacement=function(angle,place)
   local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
   local ok,message=Hardware.placeScanner(busDraft,config,angle,place)
   if not ok then return false,message end
   busEdited()
   return true
  end,
  tune=function(id,value) busDraft.tuning[id]=math.floor(value*100+.5)/100;busEdited() end,
 })
 context.scope:add(function()
  live=false;picker:close();workbench:destroy()
  if editor then editor:destroy() end
  for _,connection in panelConnections do connection:Disconnect() end
  if preview then preview:destroy() end
  for _,row in rows do if row.thumbnail then row.thumbnail:destroy() end end
 end)

 local function hasPaintEdits()
  if paintChanged then return true end
  for role,field in fields do if field.Text~=fieldBaseline[role] then return true end end
  return false
 end
 local function dirty() return tank and (configChanged or busChanged or hasPaintEdits() or name.Text~=tank.name) end
 local function layout()
  local width=root.AbsoluteSize.X
  local rail=math.clamp(math.floor(width*.24),72,198)
  inventory.Position=UDim2.fromOffset(3,3);inventory.Size=UDim2.new(0,rail,1,-6)
  right.Position=UDim2.fromOffset(rail+10,3);right.Size=UDim2.new(1,-rail-14,1,-6)
  local banner=if arena then 56 else 0
  local body=math.max(0,root.AbsoluteSize.Y-145-banner)
  if section then
   local thumbnailHeight=if body>=130 then math.clamp(math.floor(body*.16),42,64) else 0
   local thumbnailWidth=math.min(116,math.floor((width-rail-14)*.36))
   stage.Visible=thumbnailHeight>0
   stage.Position=UDim2.new(1,-thumbnailWidth-4,0,72+banner)
   stage.Size=UDim2.fromOffset(thumbnailWidth,thumbnailHeight)
   drawer.Position=UDim2.fromOffset(0,72+banner+thumbnailHeight)
   drawer.Size=UDim2.new(1,0,0,body-thumbnailHeight)
  else
   stage.Visible=true
   stage.Position=UDim2.fromOffset(0,72+banner)
   stage.Size=UDim2.new(1,0,1,-145-banner)
   drawer.Size=UDim2.fromOffset(0,0)
  end
 end
 local function updateFooter()
  layout()
  local ready=tank~=nil
  name.Visible=ready;rename.Visible=ready;actions.Visible=ready
  drawer.Visible=ready and section~=nil and not confirmation
  primary.Visible=ready
  apply.Visible=ready and (confirmation~=nil or section~=nil or dirty()==true)
  cancel.Visible=ready and (confirmation~=nil or section~=nil or dirty()==true)
  primary.Text=if confirmation then confirmation.label elseif arena then "Return to Arena" else "Test on the Training Grounds"
  apply.Text=if confirmation then "Save first" else "Apply"
  cancel.Text=if confirmation or dirty() then "Cancel" else "Close"
  primary.Size=UDim2.new(if apply.Visible then .61 elseif cancel.Visible then .82 else 1,-3,1,0)
  apply.Position=UDim2.new(.61,0,0,0);apply.Size=UDim2.new(.21,-3,1,0)
  cancel.Position=UDim2.new(.82,0,0,0);cancel.Size=UDim2.new(.18,0,1,0)
 end
 local function choice(id,label,handler)
  local button=control(menu,"TextButton",id,label)
  button.Size=UDim2.new(1,-4,0,36)
  button.AutomaticSize=Enum.AutomaticSize.Y
  table.insert(panelConnections,button.Activated:Connect(function() if not busy then handler() end end))
  return button
 end
 local function catalogItem(id)
  for _,item in tank.inventory or {} do if item.id==id then return item end end
 end
 local function trial(slot,instance)
  if slot=="Chassis" and instance and progression then
   local component=catalogItem(instance)
   local entry=component and Catalog[component.catalogId]
   local class=entry and entry.Properties.VisualClass
   local order=require(Shared.TankClasses).Order
   if class and table.find(order,class)>table.find(order,progression.highestClass) then return end
  end
  local desired=table.clone(equipmentDraft)
  if instance then
   for other,value in desired do if other~=slot and value==instance then desired[other]=nil end end
  end
  if slot then desired[slot]=instance end
  local indexed={}
  for _,item in tank.inventory or {} do indexed[item.id]=item end
  if slot=="Chassis" and instance then
   local item=indexed[instance]
   local entry=item and Catalog[item.catalogId]
   local tier=entry and entry.Properties.HardwareTier
   local current=indexed[desired.Computer]
   if tier and (not current or current.catalogId~="computer."..tier) then
    for _,cpu in tank.inventory or {} do
     if cpu.catalogId=="computer."..tier and not cpu.reserved and (not cpu.assigned or cpu.assigned.id==selectedId) then
      desired.Computer=cpu.id
      break
     end
    end
   end
  end
  local ok,assembly,vehicle=pcall(Assembly.resolve,tank.model,desired,indexed)
  if ok then return desired,assembly,vehicle end
 end
 local function nameOf(slot)
  if slot=="retaliatorMesh" then return "Retaliator Mesh" end
  return if Assembly.slotType(slot)=="Sensor" then "Scanner "..slot:sub(7).."°" else slot
 end
 local function specs(item)
  local entry=item and Catalog[item.catalogId]
  if not entry then return "Empty" end
  local parts={entry.DisplayName}
  for _,key in {"Damage","Range","ConeWidth","Speed","ReverseSpeed","Health","threads","Capacity","MinimumAllocation"} do
   local number=entry.Properties[key]
   if type(number)=="number" then table.insert(parts,key.." "..math.round(number*10)/10) end
  end
  return table.concat(parts," · ")
 end
 local function buildPreview(assembly)
  if preview then preview:destroy() end
  previewAssembly=assembly
  previewThumbnail=section~=nil
  preview=Preview.new(stage,tank.model,Components.encodeAssembly(assembly),paintDraft,previewThumbnail,
   function(nextSection,slot)showSection(nextSection,slot)end)
 end
 local function changeEquipment(slot,instance,item)
  local desired,assembly,vehicle=trial(slot,instance)
  if not desired then return end
  equipmentDraft=desired
  if item and item.assigned and item.assigned.id~=selectedId then transferDraft[instance]=item.assigned.id end
  configChanged=true
  if busDraft.wiring and profile.Computer.threads~=vehicle.Computer.threads then
   local old=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
   if old then
    local legacy={devices=old.devices}
    local defaults=Hardware.categoryDraft(legacy)
    busDraft.allocations=defaults.allocations
   end
   busDraft.wiring=nil
  end
  if busDraft.scannerAngles then
   if not Hardware.canPlaceScanners(vehicle,vehicle.Computer.Tier) then busDraft.scannerAngles=nil
   else
    local angles=table.clone(busDraft.scannerAngles)
    for key in angles do if not vehicle.Sensors[tonumber(key)] then angles[key]=nil end end
    -- If an installed lens now occupies a reassigned direction, restore the
    -- affected mappings until all installed lenses have distinct directions.
    local changed=true
    while changed do
     changed=false
     for key,angle in angles do
      if tonumber(key)~=angle and vehicle.Sensors[angle] and not angles[tostring(angle)] then
       angles[key]=nil
       changed=true
      end
     end
    end
    busDraft.scannerAngles=if next(angles) then angles else nil
   end
  end
  profile=vehicle
  if busDraft.wiring then
   for id in busDraft.wiring do if not desired[id] and (id=="retaliatorMesh" or id:match("^sensor%d+$")) then busDraft.wiring[id]=nil end end
  end
  if desired.retaliatorMesh then busDraft.allocations.retaliatorMesh=busDraft.allocations.retaliatorMesh or 0
  else busDraft.allocations.retaliatorMesh=nil end
  if not next(vehicle.Sensors) then busDraft.allocations.scanners=0 end
  confirmTransfer=nil
  buildPreview(assembly)
  checkDraft()
  showSection("Equipment",slot)
 end
 local function editProgram(id)
  local info
  if programEdit and programEdit.id==id then info=programEdit
  elseif id then
   local result=request("ReadOwnedProgram",id)
   if not live then return end
   if not result.ok then feedback.Text=result.message;return end
   info=result.program
  else info={name="New Bunny program",source="print(1)"} end
  if editor then editor:destroy() end
  local player=game:GetService("Players").LocalPlayer
  local gui=player and player:FindFirstChild("PlayerGui")
  if not gui then feedback.Text="Bunny IDE is unavailable.";return end
  editor=IDE.new(gui,nil,nil,nil,nil,function(newSource,newName)
   if not live or #newSource==0 or not newName:find("%S") or #newName>128 then return false,"Enter source and a program name of up to 128 bytes." end
   local binding=editor.programLibrary and editor.programLibrary:binding()
   if binding and binding.source==newSource then
    programEdit=nil;programId=binding.id
   else
    local base=binding or info
    programEdit={id=base.id or id,name=newName,source=newSource,revision=base.revision}
    programId=programEdit.id or false
   end
   configChanged=true
   task.defer(function() if live then checkDraft();showSection("Bunny Code") end end)
   return true
  end)
  editor:openLibrary(info.source,info.name,profile.Computer.threads)
  editor:enableProgramLibrary(function(operation,payload)
   local result=request("ProgramLibrary",operation,payload)
   if result.ok and (operation=="Save" or operation=="Rename" or operation=="Duplicate" or operation=="Delete") then
    local current=request("ReadOwnedTank",selectedId)
    if current.ok and live then tank.profileRevision=current.tank.profileRevision;tank.programs=current.tank.programs end
   end
   return result
  end,function()
   local proposed=draftPayload(false)
   proposed.programEdit=nil
   return selectedId,proposed
  end)
  if id and info.revision then
   editor.programLibrary.bindings.motor_pool={id=id,name=info.name,revision=info.revision,source=info.source}
  end
  editor.programLibrary:inspect()
 end
 local function packageRequest(operation,payload)
  payload=payload or {}
  local id=selectedId
  payload.tankId=id
  payload.arenaLobby=if arena and not lobbyEnded then arena.arenaLobby else nil
  local response=request("TankPackages",operation,payload)
  if not live or id~=selectedId then return {ok=false} end
  if not response.ok then feedback.Text=response.message end
  if response.profileRevision then tank.profileRevision=response.profileRevision end
  return response
 end
 local function packageDetails(info)
  local lines={info.name.." • "..info.class.." • "..info.variant,
   if info.ready then "Ready for selected tank" else info.issue or "Review package readiness",
   if info.programMissing then "BW program missing"
    elseif info.programName then "BW • "..info.programName else "No associated BW program"}
  if info.compatibility then
   table.insert(lines,info.compatibility.status)
   for _,issue in info.compatibility.issues do
    table.insert(lines,(if issue.line then "Line "..issue.line.." • " else "")..issue.message)
   end
  end
  local components={}
  for slot,label in info.componentNames do table.insert(components,nameOf(slot).." • "..label) end
  table.sort(components)
  for _,component in components do table.insert(lines,component) end
  local buses={}
  for device,wire in info.devices or info.bus.wiring or {} do
   table.insert(buses,string.format("Bus %d  •  %s  %g%%",wire.bus,nameOf(device),wire.allocation))
  end
  table.sort(buses)
  for _,bus in buses do table.insert(lines,bus) end
  if info.bus.tuning then
   table.insert(lines,string.format("Scanner tuning %g%%  •  Weapon tuning %g%%",info.bus.tuning.scanners*100,info.bus.tuning.weapon*100))
  end
  if info.paint then table.insert(lines,"Paint • "..info.paint.primary.." / "..info.paint.secondary.." / "..info.paint.trim) end
  return table.concat(lines,"\n")
 end
 local function showPackages()
  contents.Text=""
  packages.confirmDelete=false
  local listing=packageRequest("List")
  if not listing.ok then return end
  local selected
  for _,entry in listing.packages do if entry.id==packages.selected then selected=entry;break end end
  local function fromDraft(operation,entry)
   if hasPaintEdits() and not paintPreview() then feedback.Text="Enter valid paint colors first.";return end
   local response=packageRequest(operation,{id=entry and entry.id,revision=entry and entry.revision,
    name=packageName.Text,draft=draftPayload(true)})
   if response.ok then
    packages.selected=response.id;feedback.Text="Package saved.";showSection("Tank Packages")
   end
  end
  choice("CreateTankPackage","Save current draft as a new package",function()fromDraft("Create") end)
  for _,entry in listing.packages do
   choice("TankPackage_"..entry.id,entry.name.." • "..entry.class.." • "..entry.variant,function()
    packages.selected=entry.id;packageName.Text=entry.name;showSection("Tank Packages")
   end)
  end
  if not selected then
   contents.Text="Enter a name to save the current build, or choose a package to inspect."
   return
  end
  local result=packageRequest("Inspect",{id=selected.id})
  if not result.ok then return end
  local info=result.package
  contents.Text=packageDetails(info)
  if info.ready then
   choice("ApplyTankPackage","Apply "..info.name.." to this tank",function() applySavedPackage(selected) end)
  end
  choice("UpdateTankPackage","Update package from current draft",function() fromDraft("Update",selected) end)
  local function mutate(action,fields)
   fields=fields or {}
   fields.id=selected.id;fields.revision=selected.revision
   local response=packageRequest(action,fields)
   if response.ok then
    packages.selected=if action=="Delete" then nil else response.id
    feedback.Text=if action=="Delete" then "Package deleted." else "Package saved."
    showSection("Tank Packages")
   end
  end
  choice("RenameTankPackage","Rename package",function()mutate("Rename",{name=packageName.Text})end)
  choice("DuplicateTankPackage","Duplicate under entered name",function()mutate("Duplicate",{name=packageName.Text})end)
  choice("DeleteTankPackage","Delete package…",function()
   if packages.confirmDelete then return end
   packages.confirmDelete=true
   choice("ConfirmDeleteTankPackage","Confirm delete “"..info.name.."”",function()mutate("Delete",{confirm=true})end)
   choice("CancelDeleteTankPackage","Cancel deletion",function()showSection("Tank Packages")end)
  end)
  choice("ClearPackageProgram","Remove BW association",function()mutate("Associate",{programId=false})end)
  for _,program in listing.programs do
   choice("Associate_"..program.id,"Associate "..program.name,function()mutate("Associate",{programId=program.id})end)
  end
 end
 local function showProgression()
  local report=request("ReadProgression")
  if not live or section~="Progression" then return end
  if report.ok then progression=report.progression end
  if not progression then contents.Text=report.message or "Progression unavailable.";return end
  local p=progression
  local lines={p.rank.."  •  "..p.xp.." XP",p.highestClass.." class unlocked",
   string.format("%d credits  •  %d earned  •  %d spent",p.credits,p.creditsEarned,p.creditsSpent)}
  local function requirement(title,rule)
   if not rule then table.insert(lines,title.." requirements pending");return end
   table.insert(lines,title.."  •  "..p.xp.." / "..rule.xp.." XP")
   for name,count in rule.stats or {} do
    table.insert(lines,string.format("%s  •  %d / %d",name,p.lifetime[name] or 0,count))
   end
   for _,name in rule.achievements or {} do
    table.insert(lines,name..(if p.achievements[name] then " achieved" else " required"))
   end
  end
  if p.nextRank then requirement("Next rank  •  "..p.nextRank.name,p.nextRank) end
  if p.nextClass then requirement("Next class  •  "..p.nextClass,p.classRequirements) end
  local lifetime={}
  for key,value in p.lifetime do table.insert(lifetime,key.."  •  "..value) end
  for name in p.achievements do table.insert(lifetime,"Achievement  •  "..name) end
  table.sort(lifetime)
  for _,line in lifetime do table.insert(lines,line) end
  for i=#p.recent,math.max(1,#p.recent-3),-1 do
   local entry=p.recent[i]
   table.insert(lines,entry.reason or string.format("Recent results  •  +%d credits  •  +%d XP",entry.credits,entry.xp))
   for _,class in entry.unlocked or {} do table.insert(lines,class.." unlocked") end
  end
  contents.Text=table.concat(lines,"\n")
 end
 showSection=function(nextSection, slot)
  if busy or not tank or confirmation then return end
  section=nextSection
  if previewAssembly and previewThumbnail~=(section~=nil) then buildPreview(previewAssembly) end
  drawer.CanvasPosition=Vector2.zero
  workbench:cancelDrag();picker:close()
  for _,connection in panelConnections do connection:Disconnect() end
  table.clear(panelConnections)
  for _,child in menu:GetChildren() do if child:IsA("TextButton") then child:Destroy() end end
  busPanel.Visible=section=="Bus"
  paintCard.Visible=section=="Appearance"
  packageName.Visible=section=="Tank Packages"
  menu.Visible=section=="Equipment" or section=="Bunny Code" or section=="Bus" or section=="Tank Packages"
  source.Visible=section=="Bunny Code" and (programEdit~=nil or (tank.program~=nil and programId==tank.program.id))
  contents.Visible=menu.Visible or section=="Progression"
  if section=="Progression" then showProgression()
  elseif section=="Tank Packages" then showPackages()
  elseif section=="Equipment" then
   equipmentSlot=if slot=="Scanners" then "sensor0" else slot or equipmentSlot or "Weapon"
   local selected=equipmentSlot
   local index=table.find(Assembly.slots,selected) or 1
   contents.Text=nameOf(selected).."\nInstalled  /  "..specs(catalogItem(equipmentDraft[selected]))
   local older=savedDrafts[selectedId]
   if older and older.revision~=tank.revision and not dirty() then
    choice("ReviewEarlierTankDraft","Review earlier draft",function()
     savedDrafts[selectedId]=nil
     restoreDraft(older)
     local _,assembly,vehicle=trial()
     if assembly then profile=vehicle;buildPreview(assembly) end
     checkDraft()
     showSection("Equipment",selected)
    end)
   end
   choice("PreviousComponent","‹ Previous slot",function()showSection("Equipment",Assembly.slots[(index-2)%#Assembly.slots+1])end)
   choice("NextComponent","Next slot ›",function()showSection("Equipment",Assembly.slots[index%#Assembly.slots+1])end)
   if (Assembly.slotType(selected)=="Sensor" or selected=="retaliatorMesh") and equipmentDraft[selected] then
    choice("RemoveEquipment","Remove "..nameOf(selected),function()changeEquipment(selected,nil)end)
   end
   for _,item in tank.inventory or {} do
    local entry=Catalog[item.catalogId]
    if not entry or entry.Type~=Assembly.slotType(selected) then continue end
    local assigned=item.assigned
    local foreign=assigned and assigned.id~=selectedId
    local planned=trial(selected,item.id)
    local compatible=planned~=nil
    local rule=arena and not lobbyEnded and arena.selection.rules.equipment
    local prohibited=selected=="Weapon" and ((rule=="CannonOnly" and item.catalogId~="weapon.cannon")
     or (rule=="GatlingOnly" and item.catalogId~="weapon.gatling"))
    local installed=equipmentDraft[selected]==item.id
    local state=if item.reserved then "Reserved by match" elseif installed then "Installed in draft"
     elseif foreign then "Installed on "..assigned.name elseif assigned then "Saved on this tank · "..assigned.slot else "Available"
    if not compatible then
     local class=selected=="Chassis" and entry.Properties.VisualClass
     state..=if class and progression then " · Check "..class.." class requirements and mounts" else " · Incompatible with tank"
    end
    if planned and selected=="Chassis" and planned.Computer~=equipmentDraft.Computer then
     state..=" · Stages matching "..entry.Properties.HardwareTier.." computer"
    end
    if prohibited then state..=" · Prohibited by Arena rules" end
    if confirmTransfer==item.id then
     state=if table.find(Assembly.required,selected) then "Confirm swap with "..assigned.name else "Confirm transfer from "..assigned.name
    end
    choice("Equipment_"..item.id,specs(item).."\n"..state,function()
     if installed or item.reserved or prohibited or not compatible then return end
     if foreign and confirmTransfer~=item.id then confirmTransfer=item.id;showSection("Equipment",selected);return end
     changeEquipment(selected,item.id,item)
    end)
   end
   choice("CheckDraft","Check draft",function()checkDraft();showSection(section,equipmentSlot)end)
  elseif section=="Bunny Code" then
   local current=programEdit or (tank.program and programId==tank.program.id and tank.program)
   if not current and programId then
    for _,entry in (validation and validation.programs) or tank.programs or {} do
     if entry.id==programId then current=entry;break end
    end
   end
   local title=current and current.name or "Choose an owned Bunny program"
   contents.Text=title
   source.Text=current and current.source or ""
   choice("NewBunnyProgram","New program in Bunny IDE",function()editProgram(nil)end)
   if current then choice("EditBunnyProgram","Open program in Bunny IDE",function()editProgram(current.id)end) end
   choice("ClearBunnyProgram","Unassign Bunny program",function()
    programId=false;programEdit=nil;configChanged=true;checkDraft();showSection(section)
   end)
   for _,program in (validation and validation.programs) or tank.programs or {} do
    local caption=program.name..(if program.issue then "\n"..program.issue else "")
    choice("Bunny_"..program.id,caption,function()
     programId=program.id;programEdit=nil;configChanged=true;checkDraft();showSection(section)
    end)
    if not current or current.id~=program.id then
     choice("Edit_"..program.id,"Open "..program.name.." in Bunny IDE",function()editProgram(program.id)end)
    end
   end
   choice("CheckDraft","Check draft",function()checkDraft();showSection(section)end)
  elseif section=="Bus" then
   contents.Text=string.format("%s · %d threads · %d ticks/cycle",profile.Computer.Tier,profile.Computer.threads,profile.Computer.ticks)
   local caps={}
   for _,category in BusLimits.categories do
    local maximum=busMaximums[category.id]
    if maximum and busDraft.allocations[category.id]~=nil then table.insert(caps,category.label.." "..maximum.."%") end
   end
   if #caps>0 and not lobbyEnded then
    contents.Text..="\nArena maximums · "..table.concat(caps," · ")
    choice("FitArenaBus","Fit allocations to Arena limits",function()
     if lobbyEnded then return end
     local config=Hardware.fromCategories(busDraft,profile,profile.Computer.Tier)
     if config and config.wiring then
      busDraft=Hardware.categoryDraft(BusLimits.fitStock(config,arena.selection.rules))
      busEdited()
      return
     end
     for id,maximum in busMaximums do
      local current=busDraft.allocations[id]
      if current and current>maximum then busDraft.allocations[id]=maximum end
     end
     busEdited()
    end)
   end
   choice("CheckDraft","Check draft",function()checkDraft();showSection(section)end)
   updateBus()
  end
  updateFooter()
 end
 draftPayload=function(repaint)
  return {bus=busDraft,paint=if repaint then paintDraft else nil,revision=tank.revision,profileRevision=tank.profileRevision,
   equipment=equipmentDraft,programId=programId,programEdit=programEdit,transfers=transferDraft,
   arenaLobby=if arena and not lobbyEnded then arena.arenaLobby else nil}
 end
 checkDraft=function()
  if not tank then return end
  validationSerial+=1
  local serial=validationSerial
  local repaint=hasPaintEdits()
  if repaint and not paintPreview() then
   validation=nil;feedback.Text="Enter three six-digit hex colors.";return
  end
  local result=request("PreviewMotorPoolConfiguration",selectedId,draftPayload(repaint))
  if not live or validationSerial~=serial then return end
  validation=if result.ok then result else nil
  feedback.Text=if result.ok then result.issue or "Draft is valid. Apply to save changes." else result.message
 end
 for index,id in ipairs({"Equipment","Bus","Appearance","Bunny Code","Tank Packages","Progression"}) do
  local button=control(actions,"TextButton",id,if id=="Bus" then "Bus Configuration" else id)
  button.TextScaled=true
  make(button,"UITextSizeConstraint","ActionText",{MinTextSize=9,MaxTextSize=13})
  button.Position=UDim2.new((index-1)/6,0,0,0);button.Size=UDim2.new(1/6,-3,1,0)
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

 local function rememberDraft()
  if not dirty() then return end
  local values={}
  for role,field in fields do values[role]=field.Text end
  savedDrafts[selectedId]={revision=tank.revision,equipment=equipmentDraft,programId=programId,programEdit=programEdit,
   transfers=transferDraft,configChanged=configChanged,bus=busDraft,paint=paintDraft,
   paintChanged=hasPaintEdits(),busChanged=busChanged,name=name.Text,fields=values}
 end
 restoreDraft=function(draft)
  busDraft=draft.bus;paintDraft=draft.paint;paintChanged=draft.paintChanged;busChanged=draft.busChanged
  name.Text=draft.name
  equipmentDraft=draft.equipment;programId=draft.programId;programEdit=draft.programEdit
  transferDraft=draft.transfers;configChanged=draft.configChanged
  local previousBusy=busy;busy=true
  renderPaintFields()
  for role,value in draft.fields do fields[role].Text=value end
  busy=previousBusy
 end
 local function readTank(id,committed)
  busy=true;readSerial+=1;validationSerial+=1
  local serial=readSerial
  local result=if committed then {ok=true,tank=committed} else request("ReadOwnedTank",id)
  if not live or serial~=readSerial then return end
  busy=false
  if not result.ok then feedback.Text=result.message;return end
  tank=result.tank
  selectedId=id;lastId=id
  profile=Components.resolve(Components.decodeAssembly(tank.assembly))
  busDraft=Hardware.categoryDraft(tank.bus)
  paintDraft=tank.paint;busChanged=false;paintChanged=false;name.Text=tank.name
  equipmentDraft=table.clone(tank.equipment or {})
  programId=tank.program and tank.program.id or false
  programEdit=nil;transferDraft={};configChanged=false;validation=nil;confirmTransfer=nil
  local draft=savedDrafts[id]
  local conflict=draft and draft.revision~=tank.revision
  if draft and not conflict then
   savedDrafts[id]=nil
   restoreDraft(draft)
  else renderPaintFields() end
  local _,assembly,vehicle=trial()
  if not assembly then assembly=Components.decodeAssembly(tank.assembly) else profile=vehicle end
  section=nil
  buildPreview(assembly)
  for _,row in rows do row.button.BackgroundColor3=if row.entry.id==id then olive else recess end
  local status=""
  if progression then
   status=string.format("%s · %d XP · %d credits · %s unlocked",progression.rank,progression.xp,progression.credits,progression.highestClass)
   local nextClass=progression.nextClass
   if nextClass then
    local requires=progression.classRequirements
    status..=if requires then string.format(" · %s at %d XP",nextClass,requires.xp)
     else " · "..nextClass.." requirements pending"
   end
  end
  feedback.Text=tank.programError or status
  showSection(nil)
  if arena and not lobbyEnded then checkDraft() end
  if conflict then
   feedback.Text="The saved tank changed. Your earlier draft is available in Equipment."
  end
 end
 context.scope:add(rememberDraft)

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
  if latest.ok then tank.revision=latest.tank.revision;tank.profileRevision=latest.tank.profileRevision end
  feedback.Text="Tank name saved."
  return true
 end
 local function saveConfiguration()
  validationSerial+=1
  local repaint=hasPaintEdits()
  if not configChanged and not busChanged and not repaint then return true end
  if repaint and not paintPreview() then feedback.Text="Enter three six-digit hex colors.";return false end
  local result=request("SaveMotorPoolConfiguration",selectedId,draftPayload(repaint))
  if not live then return false end
  if not result.ok then feedback.Text=result.message;return false end
  tank=result.tank
  busDraft=Hardware.categoryDraft(tank.bus);paintDraft=tank.paint
  busChanged=false;paintChanged=false;configChanged=false;validation=nil
  equipmentDraft=table.clone(tank.equipment or {});transferDraft={};programEdit=nil
  programId=tank.program and tank.program.id or false
  profile=Components.resolve(Components.decodeAssembly(tank.assembly))
  renderPaintFields()
  if preview then preview:setPaint(paintDraft) end
  savedDrafts[selectedId]=nil
  for _,row in rows do
   if row.entry.id==selectedId then
    row.entry.paint=paintDraft;row.entry.assembly=tank.assembly
    if row.thumbnail then row.thumbnail:destroy();row.thumbnail=nil end
   end
  end
  refreshThumbnails()
  feedback.Text=if arena and not lobbyEnded then "Saved and compatible. Return to Arena to confirm readiness." else "Tank configuration saved."
  return true
 end
 local function deploy()
  if arena then
   context.router:navigate("competitions",{arenaLobby=arena.arenaLobby,tankId=selectedId})
   return
  end
  local result=request("ValidateOwnedTank",selectedId)
  if not live then return end
  if not result.ok then feedback.Text=result.message;return end
  local ok,message=context.router:navigate("battle",{tankId=selectedId,returnRoute="motor_pool"})
  if not ok and live then feedback.Text=message end
 end
 local function ask(label,nextStep)
  confirmation={label=label,run=nextStep}
  feedback.Text="This tank has unsaved changes."
  updateFooter()
 end
 applySavedPackage=function(entry)
  local id=selectedId
  local function commitPackage()
   if not live or selectedId~=id then return end
   local response=packageRequest("Apply",{id=entry.id,revision=entry.revision,profileRevision=tank.profileRevision})
   if not response.ok then return end
   savedDrafts[id]=nil
   for _,row in rows do
    if row.entry.id==id then
     row.entry.paint=response.tank.paint;row.entry.assembly=response.tank.assembly
     if row.thumbnail then row.thumbnail:destroy();row.thumbnail=nil end
    end
   end
   readTank(id,response.tank)
   refreshThumbnails()
   feedback.Text="Package applied. Test on the Training Grounds when ready."
  end
  if dirty() then ask("Replace Draft",commitPackage) else commitPackage() end
 end
 local function discard()
  validationSerial+=1
  busDraft=Hardware.categoryDraft(tank.bus);paintDraft=tank.paint;name.Text=tank.name
  busChanged=false;paintChanged=false;configChanged=false;validation=nil
  equipmentDraft=table.clone(tank.equipment or {});transferDraft={};programEdit=nil
  programId=tank.program and tank.program.id or false
  profile=Components.resolve(Components.decodeAssembly(tank.assembly))
  renderPaintFields();buildPreview(Components.decodeAssembly(tank.assembly))
  feedback.Text="Draft discarded."
 end
 local function finish(save)
  local pending=confirmation
  if save then
   if not saveConfiguration() or not saveName() then return end
  end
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
  if live and not confirmation then showSection(section,equipmentSlot) end
 end)
 connect(cancel.Activated,function()
  if busy then return end
  if confirmation then confirmation=nil;feedback.Text="";updateFooter()
  elseif dirty() then discard();showSection(section,equipmentSlot)
  elseif section then showSection(nil) end
 end)
 connect(primary.Activated,function()
  if busy or not tank then return end
  if not confirmation and dirty() then ask(if arena then "Return with Draft" else "Test Saved Build",deploy);return end
  busy=true
  if confirmation then finish(false) else deploy() end
  busy=false
 end)

 if arena then
  local nextPoll,lastSecond=0,nil
  local checking=false
  local public=network and network:FindFirstChild("PlayerWorlds")
  local function updateArena()
   local now=os.time()
   local remaining=math.max(0,arena.deadline-now)
   lobbyEnded=lobbyEnded or remaining==0
   local selection=arena.selection
   local rule=selection.rules
   if lastSecond~=remaining then
    lastSecond=remaining
    local weaponRule={Any="any type",CannonOnly="cannon only",GatlingOnly="Gatling only"}
    local gameplay=if rule.weapons==false then "Weapons disabled" else "Weapons "..(weaponRule[rule.equipment] or tostring(rule.equipment or "per mode"))
    if rule.duration then gameplay..=" · "..rule.duration.."s match" end
    if rule.manual==false then gameplay..=" · Bunny required"
    elseif rule.bunny==false then gameplay..=" · Manual only" end
    arenaStatus.Text=selection.modeName.." / "..selection.worldName.."\n"..gameplay..
     (if lobbyEnded then "\nPreparation ended · return to Arena" else "\n"..remaining.."s to prepare")
   end
   if not lobbyEnded and not checking and public and now>=nextPoll then
    checking=true;nextPoll=now+4
    task.spawn(function()
     local ok,result=pcall(public.InvokeServer,public,"ArenaPublicState")
     checking=false
     if live and ok and result and result.ok and
      (not result.lobby or result.lobby.id~=arena.arenaLobby or result.lobby.phase~="Prepare") then
      lobbyEnded=true;lastSecond=nil
      updateArena()
     end
    end)
   end
  end
  updateArena()
  connect(game:GetService("RunService").Heartbeat,updateArena)
 end
 updateFooter()
 task.defer(function()
  if not live then return end
  local report=request("ReadProgression")
  progression=report.ok and report.progression or nil
  local roster=request("ReadMotorPool",nil,"inspection")
  if not live then return end
  if not roster.ok or #roster.tanks==0 then
   feedback.Text=roster.message or "No owned tanks. Accept an assignment in Training Grounds."
   return
  end
  local initial=roster.tanks[1].id
  local preferred=arena and arena.tankId or lastId
  for index,entry in ipairs(roster.tanks) do
   if entry.id==preferred then initial=entry.id end
   local button=control(inventory,"TextButton","OwnedTank","")
   button.BackgroundColor3=recess;button.Size=UDim2.new(1,-4,0,64);button.LayoutOrder=index
   local image=make(button,"Frame","Thumbnail",{BackgroundTransparency=1,Size=UDim2.fromScale(.40,1)})
   local caption=text(button,entry.name.."\n"..entry.model,11)
   caption.Position=UDim2.fromScale(.41,0);caption.Size=UDim2.fromScale(.58,1);caption.TextXAlignment=Enum.TextXAlignment.Left
   rows[index]={entry=entry,button=button,image=image,caption=caption}
   connect(button.Activated,function()
    if busy or confirmation or entry.id==selectedId then return end
    rememberDraft();readTank(entry.id)
   end)
  end
  refreshThumbnails();readTank(initial)
 end)
end

return {layout="standard",mount=mount,unmount=function()end}
