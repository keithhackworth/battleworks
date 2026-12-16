local View=require(script.Parent.ShellView)
local Controls=require(script.Parent.Parent.UI.Components.Controls)
local Skin=require(script.Parent.WorldEditorSkin)
local ColorPicker=require(script.Parent.TankColorPicker)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local Palette=require(script.Parent.Parent.UI.Theme).palettes.Engineering
local Workbench=require(script.Parent.HardwareWorkbench)
local BayWorkspace=require(script.Parent.TankBayWorkspace)
local Shared=game.ReplicatedStorage.Shared
local Hardware=require(Shared.BWChassis)
local Components=require(Shared.VehicleComponents)
local Catalog=require(Shared.ComponentCatalog)
local Allocation=require(Shared.BusAllocation)
local Paint=require(Shared.TankPaint)
local State=require(Shared.WorldEditorState)
local Screen={}
local function label(parent,text,x,y,width,height)
 local item=Instance.new("TextLabel")
 item.BackgroundTransparency=1;item.Text=text;item.Font=Enum.Font.GothamMedium
 item.TextColor3=Color3.fromRGB(232,239,223);item.TextSize=13
 item.Position=UDim2.new(x,0,0,y);item.Size=UDim2.new(width,0,0,height);item.Parent=parent
 return item
end
function Screen.new(context)
 local inWorld=context.inWorld==true
 local hardwareTouch=inWorld and game:GetService("UserInputService").TouchEnabled
 local actionHeight=if hardwareTouch then Style.metrics.touch else Style.metrics.compact
 local equipmentRowHeight=math.max(40,actionHeight+Style.spacing.sm)
 local view=View.new(context,if inWorld then "Tank Configuration" else "Garage","")
 view.frame.AnchorPoint=Vector2.new(.5,.5)
 view.frame.Position=UDim2.fromScale(.5,.5)
 view.frame.Size=UDim2.fromScale(.98,.96)
 view.frame.BackgroundColor3=Color3.fromRGB(26,36,25)
 view.chrome.limit.MaxSize=Vector2.new(1180,900)
 for _,item in {view.chrome.hint,view.chrome.accent,view.chrome.eyebrow,view.chrome.footer} do item.Visible=false end
 local heading=view.chrome.heading
 if context.embedded then heading.Visible=false end
 heading.Position=UDim2.fromOffset(12,1);heading.Size=UDim2.new(1,if inWorld then -24 else -116,0,42);heading.TextSize=20
 local workspace=Instance.new("Frame")
 workspace.Name="EngineeringPanels";workspace.BackgroundTransparency=1
 workspace.Position=UDim2.fromOffset(12,43);workspace.Parent=view.frame
 local choices,index,draft,profile={},1,nil,nil
 local actual
 local paintDraft,paintEdited
 local paintCard,paintFields,colorPicker,paintTitle
 local selectedKind,selectedWeapon
 local paintPreviewFrame,paintPreview,paintPreviewKey
 local function updatePaintPreview()
  if not paintPreview then return end
  local colors={}
  for role,field in paintFields do colors[role]=field.Text end
  paintPreview:setPaint(Paint.normalize(colors) or paintDraft)
 end
 local renameField,renameButton,renameStatus
 local requesting
 local revision=0
 local function connect(event,handler) table.insert(view.connections,event:Connect(handler)) end
 local function refresh() end
 local function updateApply() end
 local bay
 if inWorld then
  bay=BayWorkspace.new(view,connect,function()
   if colorPicker then colorPicker:close() end
   refresh()
  end,context.embedded,context.footer)
  if context.embedded then
   view.frame.Size=UDim2.fromScale(1,1)
   view.chrome.accent.Visible=false
  end
  workspace.Size=UDim2.new(1,0,0,0)
  workspace.Position=UDim2.fromOffset(0,0)
  workspace.AutomaticSize=Enum.AutomaticSize.Y
  bay:add("Bus",workspace)
 else
  local expanded=false
  local function layout()
   local available=math.max(0,view.frame.AbsoluteSize.Y-105)
   local minimum=math.min(70,available*.45)
   local normal=math.clamp(math.floor(available*.26),minimum,175)
   local tools=if expanded then math.max(normal,math.min(260,math.floor(available*.57))) else normal
   workspace.Size=UDim2.new(1,-24,1,-105-tools)
   view.content.Position=UDim2.new(0,12,1,-56-tools)
   view.content.Size=UDim2.new(1,-24,0,math.max(0,tools-5))
  end
  local setup
  setup=view:button("ExpandTankSetup","Tank setup",function()
   expanded=not expanded
   setup.Text=if expanded then "Compact setup" else "Tank setup"
   layout()
  end)
  setup.Parent=view.frame;setup.Position=UDim2.new(1,-104,0,9)
  setup.Size=UDim2.fromOffset(92,25);setup.TextSize=11
  connect(view.frame:GetPropertyChangedSignal("AbsoluteSize"),layout)
  layout()
 end
 local remote=context.garageRequest
 local function request(...)
  if not remote then return {ok=false,message="Garage unavailable in this session."} end
  local ok,result=pcall(remote,...)
  if not ok or type(result)~="table" then return {ok=false,message="Garage request failed. Try again."} end
  return result
 end
 local status
 local workbench
 local function busConfig()
  return actual or Hardware.fromCategories(draft,profile,choices[index].tier)
 end
 local function renderBus()
  local config=busConfig()
  if not config then return end
  local devices=Allocation.editorDevices(draft,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
  if not next(profile.Sensors) then devices.scanners=nil end
  workbench:update(devices,if config.wiring then Hardware.Tiers[config.tier].threads else 1,config,profile,config.wiring==true)
 end
 workbench=Workbench.new(workspace,connect,{
  scroll=bay and view.content,
  pickerParent=view.frame,
  allowCompactStack=context.embedded==true,
  backgroundColor=bay and Color3.fromRGB(16,35,51),
  panelColor=bay and Color3.fromRGB(31,52,68),
  active=function()
   local choice=choices[index]
   return view.frame.Visible and draft~=nil and not requesting and (not bay or (bay.tab=="Bus" and not bay.confirming))
    and (not choice.owned or choice.canEditPaint==true)
  end,
  allocate=function(name,amount)
   local config=busConfig()
   local devices=Allocation.editorDevices(draft,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
   Allocation.adjust(devices,name,math.floor(amount*10+.5)/10)
   if config.wiring then draft.wiring=Hardware.captureWiring(devices)
   else for id,device in devices do draft.allocations[id]=device.allocation end end
   actual=nil;status.Text="";renderBus();updateApply()
   workbench:focusDevice(name)
  end,
  assign=function(name,bus)
   local config=busConfig()
   local devices=Allocation.editorDevices(draft,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
   if not Allocation.assign(devices,name,bus,Hardware.Tiers[config.tier].threads) then
    status.Text="The destination bus has insufficient capacity."
    return false
   end
   draft.wiring=Hardware.captureWiring(devices)
   actual=nil;status.Text="";renderBus();updateApply()
   return true
  end,
  scannerPlacement=function(angle,place)
   local config=busConfig()
   local ok,message
   if config.wiring then
    local devices=Allocation.editorDevices(draft,config,Hardware.RetaliatorMesh.Properties.MinimumAllocation)
    local id="sensor"..angle
    ok,message=Allocation.toggleScanner(draft,devices,id,place,Hardware.default(config.tier,profile).devices[id].allocation)
    if ok then draft.wiring=Hardware.captureWiring(devices) end
   else ok,message=Hardware.placeScanner(draft,config,angle,place) end
   if not ok then return false,message end
   actual=nil;status.Text="";renderBus();updateApply()
   return true
  end,
  tune=function(name,value)
   draft.tuning[name]=math.floor(value*100+.5)/100
   actual=nil;status.Text="";renderBus();updateApply()
  end,
 })
 local function select(choice)
  draft=Hardware.categoryDraft(choice.draft)
  actual=choice.current and choice.current.allocations and choice.current
  paintDraft=choice.paint
  paintEdited=false
  if colorPicker then colorPicker:close() end
  if paintFields then
   for role,field in paintFields do field.Text="#"..(paintDraft or Paint.Default)[role] end
  end
  if renameField then
   renameField.Text=choice.name or ""
   renameStatus.Text=""
  end
  selectedKind,selectedWeapon=choice.kind,choice.weapon
  profile=if choice.assembly then Components.resolve(Components.decodeAssembly(choice.assembly)) else Components.forWeapon(choice.kind,choice.weapon)
 end
 local picker=view:button("Loadout","Load loadouts",function()
  if requesting then return end
  if inWorld and draft then return end
  if #choices>0 then index=index%#choices+1 else view:loadChoices();return end
  select(choices[index])
  refresh()
 end)
 local mobility,weapon,installed
 local equipmentRows,configurationActions={},{}
 local function preview(kind,id)
  if not draft or requesting or workbench.drag then return end
  local assembly=Components.zoneAssembly(choices[index].assembly,kind,id)
  if not assembly then return end
  selectedKind,selectedWeapon=kind,id
  profile=Components.resolve(assembly);actual=nil;refresh()
 end
 if inWorld then
  Style.setTheme(view.frame,"Engineering")
  view.frame.BackgroundTransparency=0
  bay:add("Loading",picker)
  picker.Size=UDim2.new(1,-4,0,36)
  mobility=view:button("ZoneDrivetrain","Drivetrain",function()
   preview(if selectedKind=="Boomer" then "Rattler" else "Boomer",selectedWeapon)
  end)
  weapon=view:button("ZoneWeapon","Weapon",function()
   preview(selectedKind,if selectedWeapon=="weapon.cannon" then "weapon.gatling" else "weapon.cannon")
  end)
  installed=Controls.column(view.content,Style.spacing.xs)
  installed.Name="InstalledEquipment"
  bay:add("Hardware",installed)
  local slots={"Chassis","Drivetrain","Mobility","Turret","Weapon","Computer","Bus","Scanners"}
  local icons={"assets","move","move","rotate","hazard","physics","item","view"}
  for index,slot in slots do
   local row=Controls.create(installed,"Frame",{Name=slot.."EquipmentRow",LayoutOrder=index,
    Size=UDim2.new(1,0,0,equipmentRowHeight)})
   Style.surface(row,Palette.Panel,Palette.Border,Style.metrics.controlRadius)
   local icon=Skin.icon(row,icons[index],UDim2.fromOffset(Style.metrics.icon,Style.metrics.icon),UDim2.fromOffset(8,12))
   icon.ImageColor3=Palette.TextSecondary
   local caption=Controls.text(row,slot,"Caption","TextSecondary")
   caption.Position=UDim2.fromOffset(32,4);caption.Size=UDim2.new(1,-130,0,0)
   local value=Controls.text(row,"","FieldLabel")
   value.Position=UDim2.fromOffset(32,20);value.Size=UDim2.new(1,-44,0,0)
   value.TextWrapped=false;value.TextTruncate=Enum.TextTruncate.AtEnd
   local action=if slot=="Mobility" then mobility elseif slot=="Weapon" then weapon else nil
   if not action and context.openBus and (slot=="Bus" or slot=="Scanners") then
    action=Controls.toolbarButton(row,"Configure","Secondary",context.openBus)
    configurationActions[action]=true
   end
   if action then
    action.Parent=row;action.Text=if configurationActions[action] then "Configure" else "Change"
    action.AnchorPoint=Vector2.new(1,.5);action.Position=UDim2.new(1,-8,.5,0)
    action.Size=UDim2.fromOffset(84,actionHeight);action.AutomaticSize=Enum.AutomaticSize.None
   end
   equipmentRows[slot]={value=value,action=action}
  end
 end
 if inWorld then
  view.order+=1
  renameField=Instance.new("TextBox");renameField.Name="OwnedTankName";renameField.LayoutOrder=view.order
  renameField.Size=UDim2.new(1,-4,0,36);renameField.PlaceholderText="Tank name"
  renameField.ClearTextOnFocus=false;renameField.Font=Enum.Font.GothamMedium;renameField.TextSize=16
  renameField.TextColor3=Color3.fromRGB(242,241,222);renameField.BackgroundColor3=Color3.fromRGB(32,47,52)
  bay:add("Appearance",renameField)
  renameButton=view:button("RenameOwnedTank","Save tank name",function()
   local choice=choices[index]
   if requesting or not choice or not choice.canRename then return end
   requesting=true
   local version=revision
   local result=request("Rename",choice.id,renameField.Text)
   if version~=revision then return end
   requesting=false
   if result.ok then
    choice.name=result.name;renameField.Text=result.name
   end
   renameStatus.Text=result.message or ""
   renameStatus.Visible=renameStatus.Text~=""
  end)
  bay:add("Appearance",renameButton)
  renameStatus=bay:add("Appearance",view:paragraph("OwnedTankRenameStatus",""))
  if context.embedded then
   view.order+=1
   paintPreviewFrame=Instance.new("Frame")
   paintPreviewFrame.Name="AppearanceTankPreview";paintPreviewFrame.LayoutOrder=view.order
   paintPreviewFrame.Size=UDim2.new(1,-8,0,148);paintPreviewFrame.BackgroundColor3=Color3.fromRGB(10,25,42)
   paintPreviewFrame.Visible=false;bay:add("Appearance",paintPreviewFrame)
  end
  view.order+=1
  paintCard=Instance.new("Frame");paintCard.Name="TankPaint";paintCard.LayoutOrder=view.order
  local paintHeight=228
  paintCard.Size=UDim2.new(1,-4,0,paintHeight);Style.surface(paintCard)
  bay:add("Appearance",paintCard)
  paintTitle=label(paintCard,"Tank and ammunition colors",.04,3,.88,21)
  paintTitle.Font=Enum.Font.GothamBold
  label(paintCard,"Choose a swatch, select CUSTOM, or enter hex.",.04,24,.92,24).TextWrapped=true
  paintFields={}
  local customWidth, customGap = 56, 4
  local swatchCount = #Paint.Swatches
  for index,role in ipairs(Paint.Roles) do
   local y=52+(index-1)*57
   label(paintCard,role:sub(1,1):upper()..role:sub(2),.04,y,.30,26)
   local field=Instance.new("TextBox");field.Name=role;field.ClearTextOnFocus=false
   field.Font=Enum.Font.Code;field.TextSize=13;field.TextColor3=Color3.fromRGB(242,241,222)
   field.BackgroundColor3=Color3.fromRGB(13,30,46);field.BorderSizePixel=0
   field.Position=UDim2.new(.35,0,0,y);field.Size=UDim2.new(.34,0,0,26);field.Parent=paintCard
   paintFields[role]=field
   connect(field:GetPropertyChangedSignal("Text"),function()updatePaintPreview();updateApply()end)
   local open=Instance.new("TextButton");open.Name="Custom_"..role;open.Text="CUSTOM"
   open.Font=Enum.Font.GothamMedium;open.TextSize=11;open.TextColor3=Color3.fromRGB(242,241,222)
   open.BackgroundColor3=Color3.fromRGB(40,64,76);open.BorderSizePixel=0
   open.Position=UDim2.new(.96,-customWidth,0,y+29);open.Size=UDim2.fromOffset(customWidth,21);open.Parent=paintCard
   connect(open.Activated,function()
    if not draft or requesting then return end
    colorPicker:open(role,Paint.hex(field.Text) or (paintDraft or Paint.Default)[role])
   end)
   connect(field.FocusLost,function()
    if field.Text~="#"..(paintDraft or Paint.Default)[role] then paintEdited=true end
   end)
   local marks={}
   local function selectSwatch()
    local selectedHex=Paint.hex(field.Text)
    for hex,mark in marks do mark(hex==selectedHex) end
   end
   for swatchIndex,hex in ipairs(Paint.Swatches) do
    local swatch,mark=Style.swatch(paintCard,hex,Paint.color(hex),Palette)
    marks[hex]=mark
    local fraction = (swatchIndex-1)/swatchCount
    local reserved = customWidth+customGap
    swatch.Position=UDim2.new(.04+.92*fraction,-reserved*fraction,0,y+29)
    swatch.Size=UDim2.new(.92/swatchCount,-reserved/swatchCount-2,0,21);swatch.Parent=paintCard
    connect(swatch.Activated,function() colorPicker:close();field.Text="#"..hex;paintEdited=true;selectSwatch() end)
   end
   connect(field:GetPropertyChangedSignal("Text"),selectSwatch)
   selectSwatch()
  end
  colorPicker=ColorPicker.new(paintCard,view.content,connect,function(role,hex)
   paintFields[role].Text=hex
   paintEdited=true
  end,paintHeight)
 end
 local mesh=view:button("RetaliatorMesh","Equip Retaliator Mesh",function()
  if not draft or requesting or workbench.drag then return end
  draft.allocations.retaliatorMesh=if draft.allocations.retaliatorMesh==nil then 0 else nil
  if draft.wiring then draft.wiring.retaliatorMesh=nil end
  actual=nil;status.Text="";refresh()
 end)
 local meshRow,meshValue
 if installed then
  meshRow=Controls.create(installed,"Frame",{Name="RetaliatorMeshEquipmentRow",LayoutOrder=9,Size=UDim2.new(1,0,0,equipmentRowHeight)})
  Style.surface(meshRow,Palette.Panel,Palette.Border,Style.metrics.controlRadius)
  local icon=Skin.icon(meshRow,"assets",UDim2.fromOffset(16,16),UDim2.fromOffset(8,12))
  icon.ImageColor3=Palette.TextSecondary
  local caption=Controls.text(meshRow,"Retaliator Mesh","Caption","TextSecondary")
  caption.Position=UDim2.fromOffset(32,4);caption.Size=UDim2.new(1,-130,0,0)
  meshValue=Controls.text(meshRow,"","FieldLabel")
  meshValue.Position=UDim2.fromOffset(32,20);meshValue.Size=UDim2.new(1,-130,0,0)
  mesh.Parent=meshRow;mesh.AnchorPoint=Vector2.new(1,.5)
  mesh.Position=UDim2.new(1,-8,.5,0);mesh.Size=UDim2.fromOffset(84,actionHeight)
 elseif bay then bay:add("Hardware",mesh) end
 status=view:paragraph("GarageStatus","")
 status.Parent=view.frame;status.Position=UDim2.new(0,12,1,-60)
 status.AutomaticSize=Enum.AutomaticSize.None;status.Size=UDim2.new(1,-24,0,24);status.TextSize=11
 local function pendingPayload(choice)
  local payload=table.clone(draft)
  if not inWorld then return payload end
  payload.kind=selectedKind;payload.weapon=selectedWeapon
  if choice.canEditPaint then
   local entered={}
   for role,field in paintFields do
    entered[role]=field.Text
    if field.Text~="#"..(paintDraft or Paint.Default)[role] then paintEdited=true end
   end
   if paintEdited then
    payload.paint=Paint.normalize(entered)
    if not payload.paint then
     status.Text="Enter three six-digit hex colors, such as #79968A."
     return nil
    end
   end
  end
  return payload
 end
 local function applyDraft()
  if not draft or requesting then return end
  local choice=choices[index]
  local version=revision
  local payload=pendingPayload(choice)
  if not payload then return end
  requesting=true
  local result=request("Save",choice.id,payload)
  if version~=revision then return end
  requesting=false
  if result.ok then
   actual=nil
   choice.kind=result.kind or selectedKind or choice.kind
   choice.weapon=result.weapon or selectedWeapon or choice.weapon
   if result.kind then
    choice.kind=result.kind;choice.weapon=result.weapon
    choice.assembly=result.assembly and Components.decodeAssembly(result.assembly)
   end
   choice.draft=result.draft;draft=Hardware.categoryDraft(result.draft)
   if inWorld then
    paintDraft=result.paint;choice.paint=paintDraft;paintEdited=false
    for role,field in paintFields do field.Text="#"..(paintDraft or Paint.Default)[role] end
   end
   refresh()
  end
  status.Text=if not result.ok then result.message elseif result.ownedSaved then "Saved to your owned tank." elseif result.message then result.message elseif inWorld then "Applied to this tank for this session." else "Saved. Applies when you take manual control."
  return result.ok==true
 end
 local save=view:button("SaveBus",if inWorld then "Apply to this tank" else "Save setup for this session",function()
  if not inWorld or view:hasPendingConfiguration() then applyDraft() end
 end,true)
 function view:hasPendingConfiguration()
  local choice=choices[index]
  if not draft or not choice then return false end
  if inWorld and (selectedKind~=choice.kind or selectedWeapon~=choice.weapon) then return true end
  if choice.canEditPaint then
   for role,field in paintFields do
    if Paint.hex(field.Text)~=(paintDraft or Paint.Default)[role] then return true end
   end
  end
  return not State.equal(draft,Hardware.categoryDraft(choice.draft))
 end
 function view:applyPendingConfiguration()
  return applyDraft()
 end
 local assignment,assignmentName,confirmAssignment,cancelAssignment,assignmentSummary
 local confirming=false
 updateApply=function()
  if not inWorld then return end
  local choice=choices[index]
  local pending=choice~=nil and not requesting and not confirming and (not choice.owned or choice.canEditPaint==true)
   and view:hasPendingConfiguration()
  save.Active=pending;save.Interactable=pending;save.Selectable=pending
 end
 if inWorld then
  assignment=view:button("AcceptTankAssignment","Accept Tank Assignment",function()
   if requesting or not choices[index] or not choices[index].canAcceptAssignment then return end
   confirming=true
   assignmentName.Text=selectedKind
   refresh()
  end)
  assignmentSummary=bay:add("Assignment",view:paragraph("AssignmentConfirmation",""))
  bay:add("Assignment",view:paragraph("AssignmentNameLabel","Give your tank a name"))
  view.order+=1
  assignmentName=Instance.new("TextBox");assignmentName.Name="TankAssignmentName";assignmentName.LayoutOrder=view.order
  assignmentName.Size=UDim2.new(1,-4,0,36);assignmentName.PlaceholderText="Tank name"
  assignmentName.ClearTextOnFocus=false;assignmentName.Font=Enum.Font.GothamMedium;assignmentName.TextSize=16
  assignmentName.TextColor3=Color3.fromRGB(242,241,222);assignmentName.BackgroundColor3=Color3.fromRGB(32,47,52)
  bay:add("Assignment",assignmentName)
  confirmAssignment=view:button("ConfirmTankAssignment","Confirm permanent assignment",function()
   if not confirming or requesting then return end
   local payload=pendingPayload(choices[index])
   if not payload then return end
   payload.name=assignmentName.Text
   requesting=true
   local version=revision
   local result=request("AcceptAssignment",choices[index].id,payload)
   if version~=revision then return end
   requesting=false
   status.Text=result.message or ""
   if result.ok and result.assigned then
    local choice=choices[index]
    choice.draft=Hardware.categoryDraft(draft)
    choice.kind=selectedKind;choice.weapon=selectedWeapon
    if payload.paint then paintDraft=payload.paint;paintEdited=false end
    choice.canAcceptAssignment=false;confirming=false
    refresh()
   end
  end,true)
  cancelAssignment=view:button("CancelTankAssignment","Cancel assignment",function()
   if requesting then return end
   confirming=false;refresh()
  end)
 end
 if context.embedded then Style.paintAction(save,"Primary",Palette) end
 local close=if inWorld then view:button("CloseConfiguration","Close",context.home)
  elseif not context.usesPersistentCase then view:back() else nil
 if context.embedded then close.Visible=false end
 local function placeAction(button,x,width)
  button.Parent=view.frame
  button.Position=UDim2.new(x,12,1,-34)
  button.Size=UDim2.new(width,-16,0,29)
  button.TextSize=12
 end
 if not bay then
  if close then placeAction(save,0,.62);placeAction(close,.62,.38)
  else placeAction(save,.38,.62) end
 end
 refresh=function()
  local choice=choices[index]
  if renameField then
   local canRename=choice~=nil and choice.canRename==true
   renameField.Visible=canRename;renameButton.Visible=canRename
   renameStatus.Visible=canRename and renameStatus.Text~=""
  end
  if paintCard then
   paintCard.Visible=choice~=nil and draft~=nil and choice.canEditPaint==true
   paintTitle.Text=if choice and not choice.owned then "Temporary tank colors" else "Tank and ammunition colors"
  end
  if assignment then
   local eligible=choice~=nil and choice.canAcceptAssignment==true
   assignment.Visible=eligible and not confirming
   local visible=eligible and confirming
   assignmentName.Visible=visible;assignmentSummary.Visible=visible;confirmAssignment.Visible=visible;cancelAssignment.Visible=visible
   if visible then
    local drive=if selectedKind=="Boomer" then "Tracks" else "Wheels"
    assignmentSummary.Text="YOUR FIRST TANK — Recruit, this is your permanent starter tank. Accepting consumes your one-time assignment. "
     ..drive.." / "..profile.Weapon.WeaponType..". Once assigned, equipment changes require upgrades."
   end
  end
  local ready=choice~=nil and draft~=nil
  local canSave=ready and (not choice.owned or choice.canEditPaint==true)
  save.Visible=canSave and not confirming
 updateApply()
  local active
  if bay then
   active=bay:setTabs({
    Hardware=ready,
    Bus=ready,
    Appearance=ready and (choice.canEditPaint==true or choice.canRename==true),
   },confirming)
   if active~="Bus" then workbench:cancelDrag();workbench:closeBusPicker() end
   if paintPreviewFrame and active=="Appearance" and ready then
    paintPreviewFrame.Visible=true
    local key=tostring(choice.assembly)..":"..tostring(selectedKind)..":"..tostring(selectedWeapon)
    if key~=paintPreviewKey then
     if paintPreview then paintPreview:destroy();paintPreview=nil end
     paintPreviewKey=key
     local assembly=if choice.owned then choice.assembly else Components.zoneAssembly(choice.assembly,selectedKind,selectedWeapon)
     if assembly then
      local ok,result=pcall(function()
       return require(script.Parent.TankInspectionPreview).new(paintPreviewFrame,selectedKind,Components.encodeAssembly(assembly),paintDraft,true)
      end)
      if ok then paintPreview=result else
       for _,child in paintPreviewFrame:GetChildren() do child:Destroy() end
       paintPreviewFrame.Visible=false
      end
     end
    end
    updatePaintPreview()
   end
   local hasActions=bay:placeActions(status,{{save,2},{assignment,2.8},{confirmAssignment,3},{cancelAssignment,1.3},{close,1.1}})
   if context.onFooterChanged then context.onFooterChanged(hasActions) end
  end
  if not ready then
   workspace.Visible=false;mesh.Visible=false
   if installed then installed.Visible=false;mesh.Visible=false end
   return
  end
  workspace.Visible=true
  if not bay then picker.Text=(choice.label or choice.kind).." / "..profile.Weapon.WeaponType.."  ›" end
  if installed then
   installed.Visible=true
   local scannerCount=0
   for _ in profile.Sensors do scannerCount+=1 end
   for slot,row in equipmentRows do
    local entry=Catalog[profile.Installed[slot]]
    row.value.Text=if slot=="Scanners" then string.format("%d mounted",scannerCount)
     elseif entry then entry.DisplayName else "Unavailable"
    local editable=row.action and (configurationActions[row.action] or not choice.owned)
    if row.action then row.action.Visible=editable end
    row.value.Size=UDim2.new(1,if editable then -130 else -44,0,0)
   end
  end
  mesh.Visible=choice.allowRetaliatorMesh~=false
  local equipped=draft.allocations.retaliatorMesh~=nil
  if meshRow then
   meshRow.Visible=mesh.Visible
   meshValue.Text=if equipped then "Installed" else "Not installed"
   mesh.Text=if equipped then "Remove" else "Equip"
  else mesh.Text=if equipped then "Remove Retaliator Mesh" else "Equip Retaliator Mesh" end
  if not bay or active=="Bus" then renderBus() end
 end
 function view:selectConfigurationTab(tab)
  if not bay or bay.confirming then return false end
  bay.scroll[bay.tab]=view.content.CanvasPosition
  bay.tab=tab;refresh()
  view.content.CanvasPosition=bay.scroll[bay.tab] or Vector2.zero
  return true
 end
 function view:loadChoices()
  requesting=true
  local version=revision
  local result=request("Read")
  if version~=revision then return end
  requesting=false
  if result.ok and #result.choices>0 then
   for _,choice in result.choices do
    if choice.assembly then choice.assembly=Components.decodeAssembly(choice.assembly) end
   end
   choices=result.choices;index=math.min(index,#choices)
   select(choices[index])
   status.Text=result.message or ""
  else
   status.Text=result.message or "No loadouts available."
   picker.Text="Retry loading loadouts"
  end
  refresh()
 end
 function view:enter()
  View.enter(self)
  if bay then bay:reset();confirming=false;draft=nil;choices={};index=1;picker.Text="Loading tank…";refresh() end
  if not draft then self:loadChoices() end
 end
 function view:exit()
  if colorPicker then colorPicker:close() end
  revision+=1;requesting=false
  workbench:cancelDrag()
  workbench:closeBusPicker()
  View.exit(self)
 end
 function view:destroy()
  if paintPreview then paintPreview:destroy() end
  workbench:destroy()
  View.destroy(self)
 end
 refresh()
 return view
end
return Screen
