local Controls=require(script.Parent.Parent.UI.Components.Controls)
local Confirm=require(script.Parent.Parent.UI.ConfirmActions)
local Theme = require(script.Parent.Parent.UI.Theme)
local Style = require(script.Parent.Parent.UI.InteractionStyle)
local Skin = require(script.Parent.WorldEditorSkin)
local Assets = require(script.Parent.MotorPoolAssets)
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
local trainingReturnTank
local savedDrafts={}
local palette = Theme.palettes.Military
local ink,amber,olive,recess=palette.TextPrimary,palette.PrimaryAction,palette.Card,palette.Window

local function make(parent, class, name, properties)
 local instance = Instance.new(class)
 instance.Name = name
 for key, value in properties do instance[key] = value end
 instance.Parent = parent
 return instance
end

local function text(parent, value, size)
 local label=make(parent,"TextLabel","Label",{Text=value,TextWrapped=true,BackgroundTransparency=1})
 Style.text(label,Style.textRole(size or 14),ink)
 return label
end

local function control(parent,class,name,value)
 local item=make(parent,class,name,{Text=value,TextWrapped=true})
 if class=="TextButton" then Style.paintAction(item,"Secondary",palette)
 else
  Style.surface(item,palette.Input,palette.ControlBorder,Style.metrics.controlRadius)
  Style.text(item,"Body",ink)
 end
 return item
end

local function stack(parent)
 make(parent, "UIListLayout", "Sections", {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3)})
end

local function scroll(parent, name, useGrid)
 local view = make(parent, "ScrollingFrame", name, {
  BackgroundColor3 = recess, BackgroundTransparency = .25, BorderSizePixel = 0,
  CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
  ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = amber, CanvasPosition = Vector2.zero,
 })
 if not useGrid then stack(view) end
 return view
end

local function mount(context)
 local live = true
 local busy = false
 local selectedId, tank, profile, busDraft, paintDraft, preview, section
 local previewAssembly,previewThumbnail
 local paintChanged, busChanged, confirmation, inheritDraft
 local discardPrompt
 local equipmentDraft, programId, programEdit, transferDraft, configChanged
 local equipmentSlot, equipmentSelection, equipmentDetail, equipmentPreview, confirmTransfer, editor, validation
 local tankTabs={}
 local categoriesBack
 local arena=context.params and context.params.arenaLobby and context.params
 local arenaFormat=context.params and context.params.arenaFormat
 local arenaOrigin=arena~=nil or arenaFormat~=nil or (context.params and context.params.arenaPrivate==true)
 local lobbyEnded=false
 local panelConnections={}
 local showSection,checkDraft,draftPayload,applySavedPackage,restoreDraft,updateFooter
 local validationSerial=0
 local readSerial=0
 local rows = {}
 local root = context.content
 Style.setTheme(root,"Military")
 local resume=trainingReturnTank
 trainingReturnTank=nil
 local workspace=if arenaOrigin or resume then "Tank" else "My Tanks"
 local galleryColumns=1
 local navigation,workspaceFrame,heading,openWorkspace
 local masthead,sectionPlate,menuExit
 local previousWorkspace="My Tanks"
 local backToWorkspace,returnFromConfiguration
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
 local plating=Skin.inset(root,"MotorPoolPlate")
 plating.Size=UDim2.fromScale(1,1)
 Skin.metal(plating,Color3.fromRGB(108,110,66),.82)
 local mastheadTitle
 masthead,mastheadTitle=Skin.header(root,"BATTLEWORKS     /     MOTOR POOL")
 Style.text(mastheadTitle,"WindowTitle",ink)
 mastheadTitle.Size=UDim2.new(1,-153,1,0)
 menuExit=control(masthead,"TextButton","ReturnMainNavigation","‹  MAIN MENU")
 Style.surface(menuExit,Style.panel,Skin.edge)
 menuExit.Size=UDim2.fromOffset(112,27);menuExit.Position=UDim2.new(1,-141,.5,-13)
 connect(menuExit.Activated,function()context.router:navigate("home")end)
 local function updateMenuExit()
  menuExit.Visible=context.content:GetAttribute("UsesPersistentCase")~=true and context.content:GetAttribute("HasDogTagNavigation")~=true
  mastheadTitle.Size=UDim2.new(1,if menuExit.Visible then -153 else -36,1,0)
 end
 connect(context.content:GetAttributeChangedSignal("HasDogTagNavigation"),updateMenuExit)
 updateMenuExit()
 navigation=make(root,"ScrollingFrame","MotorPoolNavigation",{BackgroundColor3=recess,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,238),ScrollBarThickness=2,ScrollingDirection=Enum.ScrollingDirection.Y})
 make(navigation,"UIStroke","RailBorder",{Color=Skin.edge,Thickness=1})
 sectionPlate,heading=Skin.header(root,"MY TANKS")
 Style.text(heading,"Heading3",ink)
 sectionPlate.ZIndex=2
 backToWorkspace=control(root,"TextButton","ReturnMotorPoolWorkspace","‹ Back")
 backToWorkspace.ZIndex=3
 connect(backToWorkspace.Activated,function()
  if arenaOrigin then
   if returnFromConfiguration and not confirmation then returnFromConfiguration() end
  elseif openWorkspace then openWorkspace(previousWorkspace) end
 end)
 workspaceFrame=make(root,"Frame","MotorPoolWorkspace",{BackgroundColor3=recess,BorderSizePixel=0})
 local inventory = scroll(root, "OwnedTanks",true)
 local grid=make(inventory,"UIGridLayout","TankGallery",{CellPadding=UDim2.fromOffset(8,8),CellSize=UDim2.new(1,-8,0,150),SortOrder=Enum.SortOrder.LayoutOrder})
 local navButtons={}
 local navIcons={"start","assets","folder","item","world"}
 for index,caption in {"My Tanks","Inventory","Packages","Fleet Themes","Platoons"} do
  local item=control(navigation,"TextButton",caption,if caption=="Platoons" then "Platoons  ·  Future" else caption)
  item.Size=UDim2.new(1,-12,0,37);item.Position=UDim2.fromOffset(6,8+(index-1)*43)
  Style.text(item,"ButtonLabel",ink)
  item.Text=""
  local icon=Skin.icon(item,navIcons[index],UDim2.fromOffset(24,24),UDim2.fromOffset(7,6))
  icon.ImageColor3=Skin.gold
  local captionLabel=text(item,if caption=="Platoons" then "Platoons · Future" else caption,14)
  captionLabel.TextXAlignment=Enum.TextXAlignment.Left
  captionLabel.Position=UDim2.fromOffset(36,0);captionLabel.Size=UDim2.new(1,-40,1,0)
  local border=make(item,"UIStroke","Selection",{Color=Skin.edge,Thickness=1})
  item.TextColor3=if caption=="Platoons" then Color3.fromRGB(154,154,123) else ink
  item.Active=caption~="Platoons";item.Selectable=caption~="Platoons"
  navButtons[caption]={button=item,stroke=border,label=captionLabel,icon=icon}
  connect(item.Activated,function()if caption~="Platoons" and openWorkspace then openWorkspace(caption) end end)
 end
 local empty=text(inventory,"Loading your tanks…",15)
 empty.Size=UDim2.new(1,-8,0,58)
 local right = make(root,"Frame","Inspection",{BackgroundTransparency=1})
 local name = control(right,"TextBox","TankName","")
 name.ClearTextOnFocus = false
 name.PlaceholderText = "Tank name"
 name.Position = UDim2.fromOffset(0,0); name.Size = UDim2.new(1,-60,0,30)
 local rename = control(right,"TextButton","SaveTankName","Save")
 rename.Position = UDim2.new(1,-55,0,0); rename.Size = UDim2.fromOffset(55,30)
 local actions=Controls.scroll(right,true)
 actions.Name="InspectionActions"
 actions.Position=UDim2.fromOffset(0,34)
 actions.Size=UDim2.new(1,0,0,34)
 Controls.stack(actions,Style.spacing.sm,true)
 local stage = make(right,"Frame","VehicleStage",{BackgroundTransparency=1,Position=UDim2.fromOffset(0,72)})
 local overview=scroll(right,"TankOverview")
 local summary=text(overview,"",13)
 summary.Size=UDim2.new(1,-12,0,0);summary.AutomaticSize=Enum.AutomaticSize.Y
 summary.TextXAlignment=Enum.TextXAlignment.Left;summary.TextYAlignment=Enum.TextYAlignment.Top
 local drawer = scroll(right,"Configuration")
 local equipmentView,installedList,availableList,presentEquipment=Controls.masterDetail(right)
 equipmentView.Name="EquipmentWorkspace"
 equipmentView.Visible=false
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
 source.TextEditable=false;source.MultiLine=true;source.ClearTextOnFocus=false;Style.text(source,"Code",Theme.palettes.Engineering.TextPrimary)
 source.TextXAlignment=Enum.TextXAlignment.Left;source.TextYAlignment=Enum.TextYAlignment.Top
 source.Size=UDim2.new(1,-8,0,0);source.AutomaticSize=Enum.AutomaticSize.Y;source.LayoutOrder=2
 local paintCard = make(drawer,"Frame","PaintSettings",{BackgroundColor3=olive,Size=UDim2.new(1,-4,0,158),LayoutOrder=3})
 local inherit=control(drawer,"TextButton","InheritFleetTheme","")
 inherit.Size=UDim2.new(1,-8,0,34);inherit.LayoutOrder=4
 local futureAppearance=text(drawer,"Skins, cosmetics, tread animations, and kill videos are planned.",12)
 futureAppearance.Size=UDim2.new(1,-8,0,38);futureAppearance.LayoutOrder=5
 local arenaBanner,arenaNumber
 local arenaStatus
 local bannerHeight=0
 if arena then
  bannerHeight=Style.metrics.touch+2*Style.spacing.md
  arenaBanner,arenaNumber=Controls.countdown(root)
  arenaStatus=Controls.text(root,"","FieldLabel")
  arenaStatus.Name="ArenaPreparation"
 end
 local feedback = text(right, "Loading Motor Pool…", 12)
 feedback.Position=UDim2.new(0,0,1,-71);feedback.Size=UDim2.new(1,0,0,26)
 local footer = make(right,"Frame","MotorPoolActions",{BackgroundTransparency=1,Position=UDim2.new(0,0,1,-42),Size=UDim2.new(1,0,0,40)})
 local primary = control(footer,"TextButton","TestTrainingGrounds","Test on the Training Grounds")
 local apply = control(footer,"TextButton","ApplyTankConfiguration","Apply")
 Style.paintAction(apply,"Primary",palette)
 local cancel = control(footer,"TextButton","CloseTankConfiguration","Close")
 Style.paintAction(primary,"Secondary",palette)
 local fields, fieldBaseline = {}, {}
 local picker
 local function readPaintFields()
  local values={}
  for role,field in fields do values[role]=field.Text end
  return Paint.normalize(values)
 end
 local function paintPreview()
  local valid=readPaintFields()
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
  field.ClearTextOnFocus=false;Style.text(field,"Telemetry",ink)
  field.Position=UDim2.new(.35,0,0,y);field.Size=UDim2.new(.57,0,0,23)
  fields[role]=field
  connect(field:GetPropertyChangedSignal("Text"),function()
   if live and tank and not busy and field.Text~=fieldBaseline[role] then
    inheritDraft=false;paintChanged=true;paintPreview()
    inherit.Text="Individual paint  ·  Use fleet theme"
    updateFooter()
   end
  end)
  local custom = control(paintCard,"TextButton","Custom_"..role,"CUSTOM")
  custom.TextSize=11;custom.Position=UDim2.new(.96,-56,0,y+26);custom.Size=UDim2.fromOffset(56,19)
  connect(custom.Activated,function()
   if tank and not busy then picker:open(role,Paint.hex(field.Text) or (paintDraft or Paint.Default)[role]) end
  end)
  local marks={}
  local function selectSwatch()
   local selectedHex=Paint.hex(field.Text)
   for hex,mark in marks do mark(hex==selectedHex) end
  end
  for slot,hex in ipairs(Paint.Swatches) do
   local fraction=(slot-1)/#Paint.Swatches
   local swatch,mark=Style.swatch(paintCard,hex,Paint.color(hex),palette)
   marks[hex]=mark
   swatch.Position=UDim2.new(.04+.92*fraction,-60*fraction,0,y+26)
   swatch.Size=UDim2.new(.92/#Paint.Swatches,-60/#Paint.Swatches-2,0,19)
   connect(swatch.Activated,function() if not busy then picker:close();field.Text="#"..hex;selectSwatch();paintPreview() end end)
  end
  connect(field:GetPropertyChangedSignal("Text"),selectSwatch)
  selectSwatch()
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
  updateFooter()
  task.delay(.65,function()
   if live and serial==validationSerial and not busy then checkDraft() end
  end)
 end
 workbench=Workbench.new(busPanel,connect,{
  scroll=drawer,
  pickerParent=root,pickerModal=true,
  allowCompactStack=true,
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
   local ok,message
   if config.wiring then
    local devices=busDevices(config)
    local id="sensor"..angle
    ok,message=Allocation.toggleScanner(busDraft,devices,id,place,Hardware.default(config.tier,profile).devices[id].allocation)
    if ok then busDraft.wiring=Hardware.captureWiring(devices) end
   else ok,message=Hardware.placeScanner(busDraft,config,angle,place) end
   if not ok then return false,message end
   busEdited()
   return true
  end,
  tune=function(id,value) busDraft.tuning[id]=math.floor(value*100+.5)/100;busEdited() end,
 })
 context.scope:add(function()
  live=false;picker:close();workbench:destroy()
  if equipmentPreview then equipmentPreview:destroy() end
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
 local function hasConfigurationEdits() return configChanged or busChanged or hasPaintEdits() end
 local function dirty() return tank and (hasConfigurationEdits() or name.Text~=tank.name) end
 local function largeAppearance() return section=="Appearance" and root.AbsoluteSize.X>=760 end
 local function layout()
  local width=root.AbsoluteSize.X
  local compact=width<610
  local rail=if compact then 52 else math.clamp(math.floor(width*.16),126,162)
  local left=rail+18
  masthead.Position=UDim2.fromOffset(6,6);masthead.Size=UDim2.new(1,-12,0,38)
  navigation.Position=UDim2.fromOffset(7,52);navigation.Size=UDim2.new(0,rail,1,-60)
  sectionPlate.Position=UDim2.fromOffset(left,52);sectionPlate.Size=UDim2.new(1,-left-8,0,32)
  sectionPlate.Visible=true
  navigation.Visible=true
  if context.setNavigationPreference then
   context.setNavigationPreference(if arenaOrigin or workspace=="Tank" then "Retracted" else "Expanded")
  end
  backToWorkspace.Visible=arenaOrigin==true or workspace=="Tank"
  backToWorkspace.Position=UDim2.new(1,-112,0,55);backToWorkspace.Size=UDim2.fromOffset(75,25)
  heading.Size=UDim2.new(1,-(if backToWorkspace.Visible then 124 else 42),1,0)
  heading.Text=if workspace=="Tank" then "MY TANKS  /  "..(tank and tank.name or "") else workspace:upper()
  inventory.Visible=workspace=="My Tanks"
  right.Visible=workspace=="Tank"
  workspaceFrame.Visible=not inventory.Visible and not right.Visible
  if arena then
   local digits=Style.metrics.touch*2
   arenaBanner.Position=UDim2.fromOffset(left,91)
   arenaBanner.Size=UDim2.fromOffset(digits,0)
   arenaStatus.Position=UDim2.fromOffset(left+digits+Style.spacing.sm,91)
   arenaStatus.Size=UDim2.new(1,-left-digits-Style.spacing.md,0,0)
  end
  inventory.Position=UDim2.fromOffset(left,91+bannerHeight)
  inventory.Size=UDim2.new(1,-left-8,1,-100-bannerHeight)
  workspaceFrame.Position=inventory.Position;workspaceFrame.Size=inventory.Size
  galleryColumns=math.clamp(math.floor((width-left)/190),1,4)
  grid.CellSize=UDim2.new(1/galleryColumns,-8,0,150)
  for id,item in navButtons do
   local active=id==workspace or (workspace=="Tank" and id=="My Tanks")
   Style.paintAction(item.button,if active then "Selection" else "Secondary",palette)
   item.stroke.Color=if active then Skin.gold else Skin.edge
   item.label.Visible=not compact
   item.icon.Position=if compact then UDim2.new(.5,-12,0,6) else UDim2.fromOffset(7,6)
  end
  right.Position=inventory.Position;right.Size=inventory.Size
  local body=math.max(0,root.AbsoluteSize.Y-245-bannerHeight)
  overview.Visible=section==nil and tank~=nil
  equipmentView.Visible=section=="Equipment" and not confirmation and tank~=nil
  equipmentView.Position=UDim2.fromOffset(0,72)
  equipmentView.Size=UDim2.new(1,0,0,body)
  local equipmentCompact=width-left-8<570
  presentEquipment(equipmentCompact,equipmentDetail==true)
  if categoriesBack then categoriesBack.Visible=equipmentCompact end
  if section=="Equipment" then
   stage.Visible=false
  elseif largeAppearance() then
   stage.Visible=true
   stage.Position=UDim2.fromOffset(0,72);stage.Size=UDim2.new(.57,-5,0,body)
   drawer.Position=UDim2.new(.57,0,0,72);drawer.Size=UDim2.new(.43,0,0,body)
  elseif section then
   local thumbnailHeight=if body>=130 then math.clamp(math.floor(body*.16),42,64) else 0
   local thumbnailWidth=math.min(116,math.floor((width-rail-14)*.36))
   stage.Visible=thumbnailHeight>0
   stage.Position=UDim2.new(1,-thumbnailWidth-4,0,72)
   stage.Size=UDim2.fromOffset(thumbnailWidth,thumbnailHeight)
   drawer.Position=UDim2.fromOffset(0,72+thumbnailHeight)
   drawer.Size=UDim2.new(1,0,0,body-thumbnailHeight)
  else
   stage.Visible=true
   stage.Position=UDim2.fromOffset(0,72)
   local wide=root.AbsoluteSize.X>=620
   stage.Size=UDim2.new(if wide then .67 else 1,0,if wide then 1 else .54,-145)
   overview.Position=if wide then UDim2.new(.68,0,0,72) else UDim2.new(0,0,.54,-65)
   overview.Size=if wide then UDim2.new(.32,0,1,-145) else UDim2.new(1,0,.44,-30)
   drawer.Size=UDim2.fromOffset(0,0)
  end
 end
 updateFooter=function()
  layout()
  local ready=tank~=nil
  name.Visible=ready;rename.Visible=ready;actions.Visible=ready
  drawer.Visible=ready and section~=nil and section~="Equipment" and not confirmation
  primary.Visible=ready
  apply.Visible=ready and (confirmation~=nil or section~=nil or dirty()==true)
  cancel.Visible=ready and (confirmation~=nil or section~=nil or dirty()==true)
  primary.Text=if confirmation then confirmation.label elseif arenaOrigin then "Return to Arena" else "Test on the Training Grounds"
  apply.Text=if confirmation then "Save first" else "Apply"
  cancel.Text=if confirmation then "Cancel" else "Close"
  local canApply=ready and (confirmation~=nil or hasConfigurationEdits())==true
  apply.Active=canApply;apply.Interactable=canApply;apply.Selectable=canApply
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
 local function mountName(slot)
  if slot=="retaliatorMesh" then return "Retaliator Mesh" end
  if Assembly.slotType(slot)~="Sensor" then return slot end
  return "Scanner "..slot:sub(7).."°"
 end
 local function nameOf(slot)
  local title=mountName(slot)
  if Assembly.slotType(slot)~="Sensor" then return title end
  local bearing=slot:sub(7)
  local direction=busDraft.scannerAngles and busDraft.scannerAngles[bearing]
  if direction==-1 then return title.." · Unplaced" end
  return if direction and direction~=tonumber(bearing) then title.." · Aimed "..direction.."°" else title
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
  showSection("Equipment",slot)
  checkDraft()
 end
 local function editProgram(id,libraryOnly)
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
   if libraryOnly then return false,"Use Save or Save As in the BW Program Library." end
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
  editor:openLibrary(info.source,info.name,profile and profile.Computer.threads)
  editor:enableProgramLibrary(function(operation,payload)
   local result=request("ProgramLibrary",operation,payload)
   if result.ok and (operation=="Save" or operation=="Rename" or operation=="Duplicate" or operation=="Delete") then
    local current=selectedId and request("ReadOwnedTank",selectedId)
    if current and current.ok and live then tank.profileRevision=current.tank.profileRevision;tank.programs=current.tank.programs end
   end
   return result
  end,function()
   if libraryOnly or not tank then return nil end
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
  payload.arenaLobby=if arena then arena.arenaLobby else nil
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
  local collections=request("TankPackages","CollectionList").collections or {}
  local membership={}
  for _,entry in collections do
   if table.find(entry.members.tanks,selectedId) then table.insert(membership,entry.name) end
  end
  choice("ViewPackageMembership",if #membership>0 then "Member of "..table.concat(membership,", ").."  ›" else "Manage asset packages  ›",function()
   openWorkspace("Packages")
  end)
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
 local equipmentCategories={"Chassis","Bus","Computer","Drivetrain","Mobility","Turret","Weapon"}
 for _,angle in Hardware.Angles do table.insert(equipmentCategories,"sensor"..angle) end
 table.insert(equipmentCategories,"retaliatorMesh")
 local categoryIcon={Chassis="assets",Bus="physics",Computer="item",Drivetrain="motion",Mobility="move",
  Sensor="view",ReactiveSensor="view",Turret="rotate",Weapon="hazard"}

 local function renderEquipment(slot,instance)
  if equipmentPreview then equipmentPreview:destroy();equipmentPreview=nil end
  local oldCategory=equipmentSlot
  equipmentSlot=if slot=="Scanners" then "sensor0" else slot or equipmentSlot or "Weapon"
  if oldCategory~=equipmentSlot then equipmentSelection=nil;confirmTransfer=nil end
  if instance then equipmentSelection=instance;confirmTransfer=nil end
  local selected=equipmentSlot
  local detailPosition=if oldCategory==selected then availableList.CanvasPosition else Vector2.zero
  local masterPosition=installedList.CanvasPosition
  for _,pane in {installedList,availableList} do
   for _,child in pane:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
  end
  local function row(parent,id,label,selectedRow,callback,iconName,multiline)
   local button=Controls.selectionRow(parent,label,selectedRow,callback,iconName and function(container,size)
    return Skin.icon(container,iconName,UDim2.fromOffset(size,size))
   end,multiline)
   button.Name=id
   return button
  end
  local function label(parent,value,token)
   return Controls.text(parent,value,token)
  end
  local older=savedDrafts[selectedId]
  label(installedList,"Installed Equipment","Heading3")
  if hasConfigurationEdits() then Controls.status(installedList,"Warning","Unapplied changes") end
  if older and older.revision~=tank.revision and not dirty() then
   local review=Controls.button(installedList,"Review earlier draft","Secondary",function()
    if busy then return end
    savedDrafts[selectedId]=nil
    restoreDraft(older)
    local _,assembly,vehicle=trial()
    if assembly then profile=vehicle;buildPreview(assembly) end
    renderEquipment(selected)
    updateFooter()
    checkDraft()
   end)
   review.Name="ReviewEarlierTankDraft"
  end
  for _,category in equipmentCategories do
   local installed=catalogItem(equipmentDraft[category])
   local entry=Catalog[if installed then installed.catalogId else profile.Installed[category]]
   local title=nameOf(category)
   row(installedList,"Installed_"..category,title.."\n"..(entry and entry.DisplayName or "Not installed"),category==selected,function()
    if busy then return end
    equipmentDetail=true
    renderEquipment(category)
    updateFooter()
   end,categoryIcon[Assembly.slotType(category)] or "item")
  end
  local back=Controls.button(availableList,"Back to categories","Secondary",function()
   equipmentDetail=false
   updateFooter()
  end)
  -- The back action is only needed while the category list is hidden.
  back.Name="EquipmentCategories"
  categoriesBack=back
  label(availableList,"Available Equipment","Heading3")
  local mounted=catalogItem(equipmentDraft[selected])
  local mountedEntry=Catalog[if mounted then mounted.catalogId else profile.Installed[selected]]
  label(availableList,nameOf(selected).."  ·  "..(mountedEntry and "Installed "..mountedEntry.DisplayName or "Nothing installed"),"Body")
  local candidates={}
  local draftSlots={}
  for draftSlot,id in equipmentDraft do draftSlots[id]=draftSlot end
  local alternatives=0
  local selectedItem
  for _,item in tank.inventory or {} do
   local entry=Catalog[item.catalogId]
   if not entry or entry.Type~=Assembly.slotType(selected) then continue end
   local assigned=item.assigned
   local foreign=assigned and assigned.id~=selectedId
   local planned=trial(selected,item.id)
   local rule=arena and not lobbyEnded and arena.selection.rules.equipment
   local prohibited=selected=="Weapon" and ((rule=="CannonOnly" and item.catalogId~="weapon.cannon")
    or (rule=="GatlingOnly" and item.catalogId~="weapon.gatling"))
   local draftSlot=draftSlots[item.id]
   local installed=draftSlot==selected
   local allowed=not installed and not item.reserved and not prohibited and planned~=nil
   local operation=if installed then nil elseif draftSlot then "move"
    elseif foreign then (if table.find(Assembly.required,selected) then "swap" else "transfer") else nil
   local restriction=if item.reserved then "Unavailable · Reserved by match"
    elseif prohibited then "Unavailable · Arena rules" elseif not planned then "Unavailable · Check mounting and class requirements"
    else nil
   local state=if installed then "Installed in this slot"
    elseif draftSlot then "This tank · "..nameOf(draftSlot)
    elseif foreign then (assigned.name or "Another tank").." · "..(assigned.slot and mountName(assigned.slot) or "Installed")
    else (restriction or "Available")
   if restriction and (draftSlot or foreign) then state..=" · "..restriction end
   if planned and selected=="Chassis" and planned.Computer~=equipmentDraft.Computer then
    state..=" · Stages matching "..entry.Properties.HardwareTier.." computer"
   end
   local candidate={item=item,entry=entry,allowed=allowed,operation=operation,state=state}
   table.insert(candidates,candidate)
   if not installed then alternatives+=1 end
   if equipmentSelection==item.id then selectedItem=candidate end
  end
  local toolbar=Controls.toolbar(availableList)
  local equipLabel=if selectedItem and selectedItem.operation and confirmTransfer==equipmentSelection then
   "Confirm "..selectedItem.operation else "Equip Selected"
  local equip=Controls.button(toolbar,equipLabel,"Primary",function()
   if busy or not selectedItem or not selectedItem.allowed then return end
   local item=selectedItem.item
   if selectedItem.operation and confirmTransfer~=item.id then
    confirmTransfer=item.id
    renderEquipment(selected)
    updateFooter()
    return
   end
   changeEquipment(selected,item.id,item)
  end,{disabled=not selectedItem or not selectedItem.allowed})
  equip.Name="EquipSelected"
  if (Assembly.slotType(selected)=="Sensor" or selected=="retaliatorMesh") and mounted then
   Controls.button(toolbar,"Remove installed","Secondary",function()
    if not busy then changeEquipment(selected,nil) end
   end)
  end
  if alternatives==0 then label(availableList,"You own no alternative equipment for this category.","Caption") end
  if selectedItem then
   local well=Controls.create(availableList,"Frame",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,110)})
   equipmentPreview=Assets.equipmentPreview(well,selectedItem.entry,selectedItem.item,tonumber(selected:match("^sensor(%d+)$")))
   if not equipmentPreview then well:Destroy() end
  end
  for _,candidate in candidates do
   local item,entry=candidate.item,candidate.entry
   local active=equipmentSelection==item.id
   local state=(if active then "Selected · " else "")..candidate.state
   local stats=Assets.specification(entry)
   row(availableList,"Equipment_"..item.id,entry.DisplayName.."\n"..state.."\n"..stats,active,function()
    if busy then return end
    equipmentSelection=item.id
    confirmTransfer=nil
    renderEquipment(selected)
    updateFooter()
   end,nil,true)
  end
  installedList.CanvasPosition=masterPosition
  availableList.CanvasPosition=detailPosition
 end

 showSection=function(nextSection, slot,instance)
  if busy or not tank or confirmation then return end
  local previousSection=section
  section=nextSection
  if section~="Equipment" and equipmentPreview then equipmentPreview:destroy();equipmentPreview=nil end
  if previousSection~="Equipment" then equipmentDetail=false end
  for id,tab in tankTabs do
   local selected=id==(section or "Overview")
   tab.paint(if selected then "Selection" else "Secondary")
   tab.underline.Visible=selected
  end
  if previewAssembly and previewThumbnail~=(section~=nil) then buildPreview(previewAssembly) end
  drawer.CanvasPosition=Vector2.zero
  workbench:cancelDrag();workbench:closeBusPicker();picker:close()
  for _,connection in panelConnections do connection:Disconnect() end
  table.clear(panelConnections)
  for _,child in menu:GetChildren() do if child:IsA("TextButton") then child:Destroy() end end
  busPanel.Visible=section=="Bus"
  paintCard.Visible=section=="Appearance"
  inherit.Visible=paintCard.Visible
  futureAppearance.Visible=paintCard.Visible
  local usingFleet=if inheritDraft~=nil then inheritDraft else tank.inheritsFleet
  inherit.Text=if usingFleet then "Inherits fleet theme  ·  Use individual paint" else "Individual paint  ·  Use fleet theme"
  local lines={"TANK OVERVIEW","",(profile.Chassis.VisualClass or "Bunny").."  ·  "..profile.Mobility.Kind.."  ·  "..tank.model,
   "","EQUIPMENT"}
  for _,slot in {"Weapon","Drivetrain","Turret","Computer","Bus"} do
   local entry=Catalog[profile.Installed[slot]]
   if entry then table.insert(lines,slot.."  ·  "..entry.DisplayName) end
  end
  table.insert(lines,"")
  table.insert(lines,profile.Computer.threads.." buses  ·  "..profile.Computer.threads.." BW threads")
  table.insert(lines,if tank.program then tank.program.name else "No BW program assigned")
  table.insert(lines,if usingFleet then "Fleet paint" else "Individual paint")
  summary.Text=table.concat(lines,"\n")
  packageName.Visible=section=="Tank Packages"
  menu.Visible=section=="Bunny Code" or section=="Bus" or section=="Tank Packages"
  source.Visible=section=="Bunny Code" and (programEdit~=nil or (tank.program~=nil and programId==tank.program.id))
  contents.Visible=menu.Visible or section=="Progression"
  if section=="Progression" then showProgression()
  elseif section=="Tank Packages" then showPackages()
  elseif section=="Equipment" then
   if slot and previousSection~="Equipment" then equipmentDetail=true end
   renderEquipment(slot,instance)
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
   updateBus()
  end
  updateFooter()
 end
 draftPayload=function(repaint)
  return {bus=busDraft,paint=if repaint then paintDraft else nil,revision=tank.revision,profileRevision=tank.profileRevision,
   equipment=equipmentDraft,programId=programId,programEdit=programEdit,transfers=transferDraft,inheritFleet=inheritDraft,
   arenaLobby=if arena then arena.arenaLobby else nil}
 end
 checkDraft=function()
  if not tank then return end
  validationSerial+=1
  local serial=validationSerial
  local repaint=hasPaintEdits() and inheritDraft~=true
  if repaint and not paintPreview() then
   validation=nil;feedback.Text="Enter three six-digit hex colors.";return
  end
  local result=request("PreviewMotorPoolConfiguration",selectedId,draftPayload(repaint))
  if not live or validationSerial~=serial then return end
  validation=if result.ok then result else nil
  feedback.Text=if result.ok then result.issue or (if hasConfigurationEdits() then "Unapplied changes · Draft is valid. Apply to save." else "Tank configuration is valid.") else result.message
  updateFooter()
 end
 for index,id in ipairs({"Overview","Equipment","Bus","Bunny Code","Appearance","Tank Packages","Progression"}) do
  local label=if id=="Bus" then "Bus Configuration" elseif id=="Bunny Code" then "BW Code" elseif id=="Tank Packages" then "Package Membership" else id
  local button,_,paint=Controls.button(actions,label,if id=="Overview" then "Selection" else "Secondary",function()
   showSection(if id=="Overview" then nil else id)
  end,{size="Compact",token="TabLabel"})
  button.Name=id;button.LayoutOrder=index
  tankTabs[id]={paint=paint,underline=Controls.tabUnderline(button,id=="Overview")}
 end
 connect(root:GetPropertyChangedSignal("AbsoluteSize"),layout)

 local function renderPaintFields()
  for role,field in fields do
   fieldBaseline[role]="#"..(paintDraft or Paint.Default)[role]
   field.Text=fieldBaseline[role]
  end
 end
 local function refreshThumbnails()
  local top=math.floor(inventory.CanvasPosition.Y/158)*galleryColumns+1
  local bottom=top+(math.max(1,math.ceil(inventory.AbsoluteSize.Y/158))+1)*galleryColumns
  for index,row in ipairs(rows) do
   local visible=inventory.Visible and index>=top and index<=bottom and row.entry.assembly~=nil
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
   paintChanged=hasPaintEdits(),inheritDraft=inheritDraft,busChanged=busChanged,name=name.Text,fields=values}
 end
 restoreDraft=function(draft)
  inheritDraft=draft.inheritDraft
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
  inheritDraft=nil
  selectedId=id;lastId=id
  equipmentSlot=nil;equipmentSelection=nil;equipmentDetail=false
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
  for _,row in rows do Style.paintAction(row.button,if row.entry.id==id then "Selection" else "Secondary",palette) end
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
 local showAssets,closeAssets
 local function openTank(id,tab,slot,instance)
  if busy or confirmation then return end
  if selectedId~=id or workspace~="Tank" then rememberDraft();readTank(id) end
  if workspace~="Tank" then previousWorkspace=workspace end
  if selectedId~=id then return end
  workspace="Tank";layout();refreshThumbnails();showAssets(nil)
  if tab then
   if slot=="Sensor" then slot="sensor0" elseif slot=="ReactiveSensor" then slot="retaliatorMesh" end
   showSection(tab,slot,instance)
  end
 end
 showAssets,closeAssets=Assets.mount(workspaceFrame,{make=make,scroll=scroll,control=control,text=text},request,openTank,function(programIdToOpen)
  editProgram(programIdToOpen,true)
 end,function(palette)
  for _,row in rows do
   if row.entry.inheritsFleet then
    row.entry.paint=palette
    if row.thumbnail then row.thumbnail:setPaint(palette) end
   end
  end
 end)
 context.scope:add(closeAssets)
 openWorkspace=function(nextWorkspace)
  if busy or confirmation then return end
  picker:close();workbench:cancelDrag();workbench:closeBusPicker()
  workspace=nextWorkspace
  layout();refreshThumbnails()
  showAssets(if nextWorkspace=="My Tanks" then nil else nextWorkspace)
 end
 connect(inherit.Activated,function()
  if not tank or busy then return end
  local usingFleet=if inheritDraft~=nil then inheritDraft else tank.inheritsFleet
  inheritDraft=not usingFleet
  configChanged=true
  paintDraft=if inheritDraft then tank.fleetTheme else tank.individualPaint
  renderPaintFields()
  if preview then preview:setPaint(paintDraft) end
  showSection("Appearance")
 end)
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
  local repaint=hasPaintEdits() and inheritDraft~=true
  if not configChanged and not busChanged and not repaint then return true end
  if repaint then
   local valid=readPaintFields()
   if not valid then feedback.Text="Enter three six-digit hex colors.";return false end
   paintDraft=valid
  end
  local result=request("SaveMotorPoolConfiguration",selectedId,draftPayload(repaint))
  if not live then return false end
  if not result.ok then feedback.Text=result.message;return false end
  tank=result.tank
  inheritDraft=nil
  busDraft=Hardware.categoryDraft(tank.bus);paintDraft=tank.paint
  busChanged=false;paintChanged=false;configChanged=false;validation=nil
  equipmentDraft=table.clone(tank.equipment or {});transferDraft={};programEdit=nil
  programId=tank.program and tank.program.id or false
  profile=Components.resolve(Components.decodeAssembly(tank.assembly))
  renderPaintFields()
  savedDrafts[selectedId]=nil
  for _,row in rows do
   if row.entry.id==selectedId then
    row.entry.paint=paintDraft;row.entry.assembly=tank.assembly;row.entry.inheritsFleet=tank.inheritsFleet
    if row.thumbnail then row.thumbnail:destroy();row.thumbnail=nil end
   end
  end
  if preview then preview:setPaint(paintDraft) end
  refreshThumbnails()
  feedback.Text=if arena and not lobbyEnded then "Saved and compatible. Return to Arena to confirm readiness." else "Tank configuration saved."
  return true
 end
 local function deploy()
  if arenaFormat then
   context.router:navigate("competitions",{arenaFormat=arenaFormat,tankId=selectedId,arenaGameType=context.params.arenaGameType,arenaGameTypeName=context.params.arenaGameTypeName})
   return
  end
  if arena then
   context.router:navigate("competitions",{arenaLobby=arena.arenaLobby,tankId=selectedId})
   return
  end
  if arenaOrigin then
   context.router:navigate("competitions",{tankId=selectedId})
   return
  end
  local result=request("ValidateOwnedTank",selectedId)
  if not live then return end
  if not result.ok then feedback.Text=result.message;return end
  trainingReturnTank=selectedId
  local ok,message=context.router:navigate("battle",{tankId=selectedId,returnRoute="motor_pool"})
  if not ok then trainingReturnTank=nil end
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
  inheritDraft=nil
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
 context.confirmNavigation=function(proceed)
  if busy or confirmation or discardPrompt then return end
  if dirty() then ask("Leave Motor Pool",proceed) else proceed() end
 end
 connect(rename.Activated,function()
  if busy or not tank then return end
  busy=true;saveName();busy=false
 end)
 connect(apply.Activated,function()
  if busy or not tank or (not confirmation and not hasConfigurationEdits()) then return end
  picker:close()
  busy=true
  local ok,issue=pcall(function()
   if confirmation then finish(true) else saveConfiguration() end
  end)
  busy=false
  if not ok then
   warn("Motor Pool save completion failed",issue)
   if live then feedback.Text="Could not refresh the tank configuration. Reopen the tank to check the saved settings." end
  end
  if live and not confirmation then showSection(section,equipmentSlot) end
 end)
 connect(cancel.Activated,function()
  if busy then return end
  if confirmation then confirmation=nil;feedback.Text="";updateFooter()
  elseif arenaOrigin then returnFromConfiguration()
  elseif dirty() then
   if discardPrompt then return end
   discardPrompt=Confirm.show(right,"DiscardTankDraft","Discard unapplied changes to "..tank.name.."?",{
    {label="Discard changes",role="destructive",run=function()discard();showSection(nil)end},
    {label="Keep editing"},
   },function()discardPrompt=nil end)
  elseif section then showSection(nil) end
 end)
 returnFromConfiguration=function()
  if busy or discardPrompt or (not tank and not arenaOrigin) then return end
  if not confirmation and dirty() then ask(if arenaOrigin then "Return with Draft" else "Test Saved Build",deploy);return end
  busy=true
  if confirmation then finish(false) else deploy() end
  busy=false
 end
 connect(primary.Activated,returnFromConfiguration)

 if arena then
  local nextPoll,lastSecond=0,nil
  local checking=false
  local public=network and network:FindFirstChild("PlayerWorlds")
  local function updateArena()
   local now=os.time()
   local remaining=Controls.secondsUntil(arena.deadline)
   local ended=lobbyEnded or remaining==0
   if lastSecond~=remaining then
    lastSecond=remaining
    arenaNumber.Text=tostring(remaining)
    local selection=arena.selection
    arenaStatus.Text=selection.worldName.." · "..selection.modeName..
     (if ended then "\nPreparation ended" else "\nPrepare your tank")
   end
   if not checking and public and now>=nextPoll then
    checking=true;nextPoll=now+1
    task.spawn(function()
     local ok,result=pcall(public.InvokeServer,public,"ArenaPublicState")
     if live and ok and result and result.ok and
      (not result.lobby or result.lobby.id~=arena.arenaLobby or result.lobby.phase~="Prepare") then
      lobbyEnded=true;lastSecond=nil
      local privateOK,state=pcall(public.InvokeServer,public,"ArenaPrivateState")
      local match=privateOK and state and state.ok and state.lobby and state.lobby.match
      local returned=not result.entry or (result.lobby and result.lobby.id~=arena.arenaLobby)
      if live and ((match and match.id==arena.arenaLobby) or (privateOK and state and state.ok and returned and not result.lobby)) then
       rememberDraft()
       deploy()
      end
     end
     checking=false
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
   workspace="My Tanks";layout()
   empty.Text=roster.message or "No owned tanks. Accept an assignment in Training Grounds."
   return
  end
  empty:Destroy()
  local initial=roster.tanks[1].id
  local preferred=arenaOrigin and context.params.tankId or resume or lastId
  for index,entry in ipairs(roster.tanks) do
   if entry.id==preferred then initial=entry.id end
   local button=control(inventory,"TextButton","OwnedTank","")
   button.BackgroundColor3=recess;button.Size=UDim2.new(1,-4,0,64);button.LayoutOrder=index
   local image=make(button,"Frame","Thumbnail",{BackgroundTransparency=1,Size=UDim2.new(1,0,0,104)})
   local vehicle=entry.assembly and Components.resolve(Components.decodeAssembly(entry.assembly))
   local caption=text(button,entry.name.."\n"..(if vehicle then (vehicle.Chassis.VisualClass or "Bunny").." · "..vehicle.Mobility.Kind.." · "..entry.model
    .."\n"..Catalog[vehicle.Installed.Weapon].DisplayName.." · "..vehicle.Computer.threads.." BW" else entry.model),11)
   caption.Position=UDim2.fromOffset(6,103);caption.Size=UDim2.new(1,-12,0,45);caption.TextXAlignment=Enum.TextXAlignment.Left
   make(button,"UIStroke","CardBorder",{Color=amber,Transparency=.68,Thickness=1})
   rows[index]={entry=entry,button=button,image=image,caption=caption}
   connect(button.Activated,function()
    if busy or confirmation then return end
    openTank(entry.id)
   end)
  end
  layout();refreshThumbnails()
  readTank(initial)
 end)
end

return {layout="standard",immersive=true,mount=mount,unmount=function()end}
