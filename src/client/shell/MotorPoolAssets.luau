local Controls=require(script.Parent.Parent.UI.Components.Controls)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local ColorPicker=require(script.Parent.TankColorPicker)
local Skin=require(script.Parent.WorldEditorSkin)
local Shared=game.ReplicatedStorage.Shared
local Catalog=require(Shared.ComponentCatalog)
local Paint=require(Shared.TankPaint)
local Components=require(Shared.VehicleComponents)
local Preview=require(script.Parent.TankInspectionPreview)

local equipmentCategories={"Equipment","Weapons","Sensors","Mobility","Hardware","Skins","Cosmetics","Kill Videos","Tank Tread Animations","BW Programs"}
local planned={Skins=true,Cosmetics=true,["Kill Videos"]=true,["Tank Tread Animations"]=true}
local categoryFor={Weapon="Weapons",Sensor="Sensors",ReactiveSensor="Sensors",Mobility="Mobility",Computer="Hardware",Bus="Hardware"}
local groups={"tanks","equipment","programs"}
local titles={tanks="Tanks",equipment="Equipment",programs="BW Programs"}
local military=require(script.Parent.Parent.UI.Theme).palettes.Military
local palette={selection=military.Selection,panel=military.Card}
local categoryIcons={Equipment="assets",Weapons="hazard",Sensors="view",Mobility="move",Hardware="physics",
 Skins="item",Cosmetics="assets",["Kill Videos"]="play",["Tank Tread Animations"]="motion",["BW Programs"]="item"}
local function outline(parent,color)
 local border=Instance.new("UIStroke")
 border.Color=color;border.Thickness=1;border.ApplyStrokeMode=Enum.ApplyStrokeMode.Border;border.Parent=parent
 local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,5);corner.Parent=parent
 return border
end
local function icon(parent,name,size,position)
 local image=Skin.icon(parent,name,size,position);image.ImageColor3=Skin.gold
 return image
end
local function specification(entry)
 if not entry then return "" end
 local values={}
 for _,spec in {{"Range","Range"," studs"},{"ConeWidth","Cone","°"},{"Speed","Speed"," studs/s"},
  {"Capacity","Capacity",""},{"threads","BW threads",""},{"Damage","Damage",""},{"Health","Armor"," HP"},
  {"ReverseSpeed","Reverse"," studs/s"},{"MinimumAllocation","Minimum","%"},{"Acquisition","Acquisition"," s"}} do
  local value=entry.Properties[spec[1]]
  if type(value)=="number" then table.insert(values,spec[2].." "..value..spec[3]) end
 end
 return if #values>0 then table.concat(values,"  ·  ") else entry.Type
end

local function equipmentPreview(parent,entry,item,angle)
 if not entry or not (entry.Type=="Weapon" or entry.Type=="Sensor" or entry.Type=="Mobility") then return end
 angle=angle or (item.assigned and item.assigned.slot and tonumber(item.assigned.slot:match("^sensor(%d+)$"))) or 0
 local candidate=Components.classAssembly("Bunny",if entry.Type=="Mobility" then item.catalogId else "mobility.tracks",
  if entry.Type=="Weapon" then item.catalogId else "weapon.cannon")
 if entry.Type=="Sensor" then candidate.Sensors={[angle]=item.catalogId} end
 if not pcall(Components.resolve,candidate) then return end
 local preview=Preview.new(parent,candidate.Id,Components.encodeAssembly(candidate),nil,true)
 preview:focusComponent(entry.Type,angle)
 return preview
end

local Assets={}

function Assets.mount(frame,ui,request,openTank,openPrograms,onFleetSave)
 local selected,category,packageCategory,editing,deletePending,search,selectedAsset
 local connections,previews={},{}
 local clearInventoryDetail
 local alive=true
 local fleetPage=1
 local inventoryPage,categoryScroll,selectedInstanceId=1,0,nil
 local cachedRoster,cachedCollections
 local fleetDraft,packageNameField,fleetPicker
 local function clear()
  if clearInventoryDetail then clearInventoryDetail();clearInventoryDetail=nil end
  if fleetPicker then fleetPicker:close();fleetPicker=nil end
  if editing and packageNameField then editing.name=packageNameField.Text end
  packageNameField=nil
  for _,connection in connections do connection:Disconnect() end
  for _,preview in previews do preview:destroy() end
  table.clear(connections);table.clear(previews)
  for _,child in frame:GetChildren() do child:Destroy() end
 end
 local function connect(event,handler)
  table.insert(connections,event:Connect(handler))
 end
 local function button(parent,name,title,callback,scope)
  local item=ui.control(parent,"TextButton",name,title)
  item.Size=UDim2.new(1,-12,0,34)
  if scope then table.insert(scope,item.Activated:Connect(callback)) else connect(item.Activated,callback) end
  return item
 end
 local function label(parent,title,height)
  local item=ui.text(parent,title)
  item.Size=UDim2.new(1,-12,0,height or 35)
  item.TextXAlignment=Enum.TextXAlignment.Left
  if title~="" and title==title:upper() then item.TextColor3=military.PrimaryAction end
  return item
 end
 local function column(name,x,width)
  local pane=ui.scroll(frame,name)
  pane.Position=UDim2.fromScale(x,0)
  pane.Size=UDim2.new(width,-6,1,0)
  return pane
 end
 local function field(parent,name,placeholder,value)
  local item=ui.control(parent,"TextBox",name,value or "")
  item.PlaceholderText=placeholder;item.ClearTextOnFocus=false
  item.Size=UDim2.new(1,-12,0,34)
  return item
 end
 local function tankCard(parent,tank,paint)
  if not tank.assembly or #previews>=8 then return end
  local stage=ui.make(parent,"Frame","TankPreview",{BackgroundTransparency=1,Size=UDim2.new(1,-8,0,112)})
  table.insert(previews,Preview.new(stage,tank.model,tank.assembly,paint,true))
 end
 local function assetName(group,item)
  if group~="equipment" then return item.name end
  local entry=Catalog[item.catalogId]
  return entry and entry.DisplayName or item.catalogId
 end
 local route,show
 local searches={}
 local serial=0
 local function listings()
  local roster=request("ReadMotorPool",nil,"inspection")
  return roster,request("TankPackages","CollectionList").collections or {}
 end
 local function matches(name,query) return not query or name:lower():find(query:lower(),1,true)~=nil end
 local function model(parent,entry,item)
  local preview=equipmentPreview(parent,entry,item)
  if preview then table.insert(previews,preview) end
  return preview~=nil
 end
 local function inventory(roster,collections)
  local filters=Skin.inset(frame,"InventoryFilters")
  filters.Size=UDim2.new(1,-2,0,110)
  local searchIcon=Skin.icon(filters,"view",UDim2.fromOffset(19,19),UDim2.fromOffset(14,12))
  searchIcon.ImageColor3=Skin.gold
  local query=field(filters,"SearchInventory","Search your equipment and programs",search)
  query.Position=UDim2.fromOffset(40,7);query.Size=UDim2.new(1,-50,0,30)
  query.TextXAlignment=Enum.TextXAlignment.Left
  connect(query.FocusLost,function()
   if query.Text~=(search or "") then search=query.Text;inventoryPage=1;show(route,true) end
  end)
  local categories=ui.make(filters,"ScrollingFrame","InventoryCategories",{
   Position=UDim2.fromOffset(8,46),Size=UDim2.new(1,-16,0,56),CanvasSize=UDim2.fromOffset(#equipmentCategories*101,0),
   ScrollingDirection=Enum.ScrollingDirection.X,ScrollBarThickness=3,ScrollBarImageColor3=Skin.gold,
   BackgroundTransparency=1,BorderSizePixel=0,
  })
  categories.CanvasPosition=Vector2.new(categoryScroll,0)
  connect(categories:GetPropertyChangedSignal("CanvasPosition"),function()categoryScroll=categories.CanvasPosition.X end)
  category=category or "Equipment"
  for i,name in equipmentCategories do
   local active=category==name
   local tab=button(categories,"Category_"..name,"",function()category=name;inventoryPage=1;show(route,true)end)
   tab.Position=UDim2.fromOffset((i-1)*101,0);tab.Size=UDim2.fromOffset(96,48)
   Style.paintAction(tab,if active then "Selection" else "Secondary",military,"TabLabel")
   Controls.tabUnderline(tab,active)
   icon(tab,categoryIcons[name] or "item",UDim2.fromOffset(20,20),UDim2.new(.5,-10,0,4))
   local title=ui.text(tab,if name=="Tank Tread Animations" then "Tread Animations" else name,12)
   Style.text(title,"Caption",military.TextPrimary);title.Position=UDim2.fromOffset(2,25);title.Size=UDim2.new(1,-4,0,18)
   if planned[name] then title.TextColor3=Skin.muted end
  end

  local narrow=frame.AbsoluteSize.X>0 and frame.AbsoluteSize.X<555 and frame.AbsoluteSize.Y>=400
  local function region(name,caption,x,y,width,height)
   local panel=Skin.inset(frame,name)
   panel.Position=UDim2.new(x,x==0 and 1 or 6,y,y==0 and 118 or 60)
   panel.Size=UDim2.new(width,-9,height,if narrow then -106 else -120)
   local head=Skin.header(panel,caption)
   head.Position=UDim2.fromOffset(5,5);head.Size=UDim2.new(1,-10,0,27)
   local pane=ui.scroll(panel,name.."Scroll")
   pane.Position=UDim2.fromOffset(6,39);pane.Size=UDim2.new(1,-12,1,-46)
   pane.BackgroundTransparency=1
   return pane
  end
  local results=region("InventoryManifest",category:upper(),0,0,if narrow then 1 else .61,if narrow then .63 else 1)
  local detail=region("InventoryInspection","ASSET INSPECTION",if narrow then 0 else .61,if narrow then .63 else 0,if narrow then 1 else .39,if narrow then .37 else 1)
  if narrow then
   results.Parent.Size=UDim2.new(1,-9,.54,-65)
   detail.Parent.Position=UDim2.new(0,1,.54,60)
   detail.Parent.Size=UDim2.new(1,-9,.46,-63)
  end
  if planned[category] then label(results,category.." are planned. No assets are available here yet.",58);return end
  if category=="BW Programs" then button(results,"OpenBWPrograms","Open BW Program Library",openPrograms) end
  local group=if category=="BW Programs" then "programs" else "equipment"
  local grouped,items={},{}
  for _,item in roster[group=="programs" and "programs" or "inventory"] or {} do
   local entry=Catalog[item.catalogId or ""]
   local itemCategory=entry and (categoryFor[entry.Type] or "Equipment")
   local name=assetName(group,item)
   if (group=="equipment" and category~="Equipment" and category~=itemCategory) or not matches(name,search) then continue end
   local key=item.catalogId or item.id
   if not grouped[key] then
    grouped[key]={key=key,name=name,catalog=entry,instances={},installed=0}
    table.insert(items,grouped[key])
   end
   local row=grouped[key]
   table.insert(row.instances,item)
   if item.assigned then row.installed+=1 end
  end
  table.sort(items,function(a,b)return a.name==b.name and a.key<b.key or a.name<b.name end)
  for _,row in items do table.sort(row.instances,function(a,b)return a.id<b.id end) end
  local selected=grouped[selectedAsset] or items[1]
  if not selected then label(results,"No owned assets match this search.");return end
  selectedAsset=selected.key
  local cards={}
  local detailConnections={}
  local detailPreview
  local renderDetail
  clearInventoryDetail=function()
   for _,connection in detailConnections do connection:Disconnect() end
   table.clear(detailConnections)
   if detailPreview then detailPreview:destroy();detailPreview=nil end
   for _,child in detail:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
  end
  local pageSize=5
  local pages=math.max(1,math.ceil(#items/pageSize))
  inventoryPage=math.clamp(inventoryPage,1,pages)
  for i=(inventoryPage-1)*pageSize+1,math.min(inventoryPage*pageSize,#items) do
   local row=items[i]
   local item=row.instances[1]
   local active=row==selected
   local card=button(results,"InventoryAsset_"..item.id,"",function()
    if row==selected then return end
    selected=row
    selectedAsset=row.key
    selectedInstanceId=nil
    for key,view in cards do
     view.button.BackgroundColor3=if key==selectedAsset then palette.selection else palette.panel
     view.border.Color=if key==selectedAsset then Skin.gold else Skin.edge
    end
    renderDetail()
   end)
   card.Size=UDim2.new(1,-8,0,84);card.BackgroundColor3=if active then palette.selection else palette.panel
   cards[row.key]={button=card,border=outline(card,if active then Skin.gold else Skin.edge)}
   local well=Skin.inset(card,"EquipmentWell")
   well.BackgroundColor3=military.Input
   well.Position=UDim2.fromOffset(6,6);well.Size=UDim2.fromOffset(83,72)
   if not model(well,row.catalog,item) then icon(well,categoryIcons[categoryFor[row.catalog and row.catalog.Type] or "BW Programs"] or "item",
    UDim2.fromOffset(32,32),UDim2.new(.5,-16,.5,-16)) end
   local title=ui.text(card,row.name,16)
   Style.text(title,"Heading3",military.TextPrimary);title.TextXAlignment=Enum.TextXAlignment.Left
   title.Position=UDim2.fromOffset(99,7);title.Size=UDim2.new(1,-107,0,24)
   local meta=ui.text(card,if row.catalog then ("%d owned   ·   %d installed"):format(#row.instances,row.installed) else "BW program",13)
   Style.text(meta,"Caption",military.TextSecondary);meta.TextXAlignment=Enum.TextXAlignment.Left
   meta.Position=UDim2.fromOffset(99,33);meta.Size=UDim2.new(1,-107,0,20)
   local specs=ui.text(card,specification(row.catalog),12)
   specs.TextColor3=Skin.muted;specs.TextXAlignment=Enum.TextXAlignment.Left;specs.TextWrapped=false;specs.TextTruncate=Enum.TextTruncate.AtEnd
   specs.Position=UDim2.fromOffset(99,54);specs.Size=UDim2.new(1,-107,0,20)
  end
  if inventoryPage>1 then button(results,"PreviousInventoryPage","‹  Previous page",function()inventoryPage-=1;show(route,true)end) end
  if inventoryPage<pages then button(results,"NextInventoryPage","Next page  ›",function()inventoryPage+=1;show(route,true)end) end
  local function detailButton(name,title,activate)
   return button(detail,name,title,activate,detailConnections)
  end
  renderDetail=function(keepPosition)
   local position=if keepPosition then detail.CanvasPosition else Vector2.zero
   clearInventoryDetail()
   local selectedInstance=selected.instances[1]
   for _,item in selected.instances do if item.id==selectedInstanceId then selectedInstance=item;break end end
   selectedInstanceId=selectedInstance.id
   label(detail,selected.name,32)
   local stage=Skin.inset(detail,"AssetPreview")
   stage.Size=UDim2.new(1,-8,0,144)
   detailPreview=equipmentPreview(stage,selected.catalog,selectedInstance)
   if not detailPreview then icon(stage,categoryIcons[category] or "item",UDim2.fromOffset(48,48),UDim2.new(.5,-24,.5,-24)) end
   local stats=specification(selected.catalog)
   if stats~="" then label(detail,stats,42) end
   if group=="programs" then
    detailButton("EditInventoryProgram","Open in BW Editor",function()openPrograms(selectedInstance.id)end)
    local programName=field(detail,"ManageBWProgramName","Program name",selectedInstance.name)
    local status=label(detail,"",40)
    local pendingDelete=false
    local function manage(operation)
     local result=request("ProgramLibrary",operation,{id=selectedInstance.id,revision=selectedInstance.revision,
      name=programName.Text,confirm=operation=="Delete"})
     if result.ok then
      if result.program then selectedAsset=result.program.id;selectedInstanceId=result.program.id end
      show(route)
     else status.Text=result.message end
    end
    detailButton("RenameInventoryProgram","Rename",function()manage("Rename")end)
    detailButton("DuplicateInventoryProgram","Duplicate",function()manage("Duplicate")end)
    local remove
    remove=detailButton("DeleteInventoryProgram","Delete…",function()
     if pendingDelete then manage("Delete");return end
     pendingDelete=true;remove.Text="Confirm delete"
     status.Text="Delete this library copy? Working source is retained."
    end)
    detailButton("CancelInventoryProgramDelete","Cancel deletion",function()
     pendingDelete=false;remove.Text="Delete…";status.Text=""
    end)

   else
    label(detail,"OWNED INSTANCES  ·  "..#selected.instances)
    for i,item in selected.instances do
     local location=if item.assigned then item.assigned.name.." · "..item.assigned.slot else "Available"
     local instance=detailButton("EquipmentInstance_"..item.id,("%02d   %s"):format(i,location),function()
      if selectedInstanceId~=item.id then selectedInstanceId=item.id;renderDetail(true) end
     end)
     instance.TextXAlignment=Enum.TextXAlignment.Left
     instance.BackgroundColor3=if item==selectedInstance then palette.selection else palette.panel
     outline(instance,if item==selectedInstance then Skin.gold else Skin.edge)
    end
    label(detail,"CONFIGURE SELECTED INSTANCE")
    for _,tank in roster.tanks or {} do
     local installed=selectedInstance.assigned and selectedInstance.assigned.id==tank.id
     detailButton("Equip_"..selectedInstance.id.."_"..tank.id,(if installed then "Manage on " else "Configure on ")..tank.name,
      function()openTank(tank.id,"Equipment",if installed then selectedInstance.assigned.slot else selected.catalog.Type,selectedInstance.id)end)
    end
   end
   for _,collection in collections do
    if table.find(collection.members[group],selectedInstance.id) then label(detail,"Package  ·  "..collection.name) end
   end
   detail.CanvasPosition=position
  end
  renderDetail()
 end
 local function packages(roster,collections)
  local rail=column("PackageList",0,.29)
  local body=column("PackageDetails",.30,if editing then .42 else .70)
  local current
  for _,entry in collections do if entry.id==selected then current=entry end end
  current=current or collections[1]
  if current then selected=current.id end
  if not editing then
   button(rail,"CreateCollection","Create Package",function()
    editing={name="",members={tanks={},equipment={},programs={}}};search=nil;show(route)
   end)
   for _,entry in collections do button(rail,"Collection_"..entry.id,entry.name,function()
    selected=entry.id;editing=nil;deletePending=nil;show(route)
   end) end
   local tank=(roster.tanks or {})[1]
   if tank then button(rail,"ViewSavedBuilds","Deployable builds ›",function()openTank(tank.id,"Tank Packages")end) end
  end
  local available={tanks=roster.tanks or {},equipment=roster.inventory or {},programs=roster.programs or {}}
  local lookup={}
  for group,items in available do
   lookup[group]={}
   for _,item in items do lookup[group][item.id]=item end
  end
  if editing then
   label(body,if editing.id then "EDIT PACKAGE" else "CREATE PACKAGE")
   local name=field(body,"CollectionName","Package name",editing.name)
   packageNameField=name
   local query=field(body,"SearchPackageAssets","Search available assets",search)
   local function keep() editing.name=name.Text end
   packageCategory=packageCategory or "tanks"
   for _,group in groups do
    local active=group==packageCategory
    local tab=button(rail,"Browse_"..group,titles[group],function()
     keep();packageCategory=group;search=nil;show(route)
    end)
    Style.paintAction(tab,if active then "Selection" else "Secondary",military,"TabLabel")
    Controls.tabUnderline(tab,active)
   end
   connect(query.FocusLost,function()if query.Text~=(search or "") then keep();search=query.Text;show(route) end end)
   local status=label(body,"")
   button(body,"SaveCollection","Save Package",function()
    keep()
    local result=request("TankPackages","CollectionSave",editing)
    if result.ok then selected=result.id;editing=nil;search=nil;show(route)
    else status.Text=result.message end
   end)
   button(body,"CancelCollection","Cancel",function()editing=nil;search=nil;show(route)end)
   local review=column("PackageSelectedAssets",.73,.27)
   label(review,"SELECTED ASSETS")
   for _,group in groups do for _,id in editing.members[group] do
    local item=lookup[group][id]
    button(review,"Remove_"..id,"−  "..(if item then assetName(group,item) else "Unavailable asset"),function()
     keep();table.remove(editing.members[group],table.find(editing.members[group],id));show(route)
    end)
   end end
   label(body,titles[packageCategory]:upper())
   for _,item in available[packageCategory] do
    local title=assetName(packageCategory,item)
    if not matches(title,search) then continue end
    local list=editing.members[packageCategory]
    button(body,"Select_"..item.id,(if table.find(list,item.id) then "✓  " else "+  ")..title,function()
     keep();local index=table.find(list,item.id)
     if index then table.remove(list,index) else table.insert(list,item.id) end
     show(route)
    end)
   end
  elseif current then
   label(body,current.name,48)
   local status=label(body,"")
   button(body,"EditCollection","Edit / Rename",function()
    editing={id=current.id,revision=current.revision,name=current.name,members={}}
    for _,group in groups do editing.members[group]=table.clone(current.members[group]) end
    search=nil;show(route)
   end)
   button(body,"DeleteCollection",if deletePending then "Confirm delete package" else "Delete package…",function()
    if not deletePending then deletePending=true;show(route);return end
    local result=request("TankPackages","CollectionDelete",{id=current.id,revision=current.revision,confirm=true})
    if result.ok then selected=nil;deletePending=nil;show(route) else status.Text=result.message end
   end)
   if deletePending then button(body,"CancelDeleteCollection","Cancel deletion",function()deletePending=nil;show(route)end) end
   for _,group in groups do
    label(body,titles[group]:upper())
    for _,id in current.members[group] do
     local item=lookup[group][id]
     if item and group=="tanks" then tankCard(body,item,item.paint) end
     label(body,if item then assetName(group,item) else "Unavailable asset")
    end
   end
  else label(body,"Create a package to group owned tanks, equipment, and BW programs.",65) end
 end
 local function fleet(roster)
  local controls=column("FleetPaint",0,.35)
  local fleetPreview=column("FleetPreview",.36,.64)
  local paints=fleetDraft or table.clone(roster.fleetTheme or Paint.Default)
  fleetDraft=paints
  local fields={}
  local status
  local function repaint()
   for role,item in fields do paints[role]=item.Text end
   local valid=Paint.normalize(paints)
   if valid then for _,preview in previews do
    if preview.inheritsFleet then preview:setPaint(valid) end
   end end
   return valid
  end
  for _,role in Paint.Roles do
   label(controls,role:upper())
   local item=field(controls,"Fleet_"..role,"Hex color","#"..paints[role])
   fields[role]=item
   connect(item.FocusLost,repaint)
   local swatches=ui.make(controls,"Frame","FleetSwatches",{Size=UDim2.new(1,-12,0,Style.metrics.compact),BackgroundTransparency=1})
   local actionWidth=70
   local entries={}
   local function syncSelection()
    local selectedHex=Paint.hex(item.Text)
    for hex,mark in entries do mark(hex==selectedHex) end
   end
   for i,hex in Paint.Swatches do
    local swatch,mark=Style.swatch(swatches,"FleetSwatch_"..hex,Paint.color(hex),military)
    entries[hex]=mark
    local fraction=(i-1)/#Paint.Swatches
    swatch.Size=UDim2.new(1/#Paint.Swatches,-actionWidth/#Paint.Swatches-2,1,0)
    swatch.Position=UDim2.new(fraction,-actionWidth*fraction,0,0)
    connect(swatch.Activated,function()
     fleetPicker:close();item.Text="#"..hex;syncSelection();repaint()
    end)
   end
   connect(item:GetPropertyChangedSignal("Text"),syncSelection)
   syncSelection()
   local custom=button(swatches,"FleetCustom_"..role,"Custom…",function()
    fleetPicker:open(role,Paint.hex(item.Text) or Paint.Default[role])
   end)
   custom.Position=UDim2.new(1,-actionWidth+Style.spacing.xs,0,0)
   custom.Size=UDim2.fromOffset(actionWidth-Style.spacing.xs,Style.metrics.compact)
  end
  local pickerHost=ui.make(controls,"Frame","FleetColorPickerHost",{Size=UDim2.new(1,-4,0,0),BackgroundTransparency=1})
  fleetPicker=ColorPicker.new(pickerHost,controls,connect,function(role,hex)
   fields[role].Text=hex
   repaint()
  end,0)
  status=label(controls,"")
  button(controls,"SaveFleetTheme","Save Fleet Theme",function()
   local valid=repaint()
   if not valid then status.Text="Enter three six-digit hex colors.";return end
   local result=request("SaveFleetTheme",valid)
   if result.ok then
    fleetDraft=table.clone(result.paint or valid)
    onFleetSave(fleetDraft)
   end
   status.Text=if result.ok then "Fleet theme saved." else result.message
  end)
  local tanks=roster.tanks or {}
  local pages=math.max(1,math.ceil(#tanks/8))
  fleetPage=math.clamp(fleetPage,1,pages)
  if pages>1 then
   label(fleetPreview,string.format("Fleet preview  ·  %d / %d",fleetPage,pages))
   if fleetPage>1 then button(fleetPreview,"PreviousFleetPage","‹ Previous tanks",function()fleetPage-=1;show(route)end) end
   if fleetPage<pages then button(fleetPreview,"NextFleetPage","More tanks ›",function()fleetPage+=1;show(route)end) end
  end
  for index=(fleetPage-1)*8+1,math.min(fleetPage*8,#tanks) do
   local tank=tanks[index]
   local before=#previews
   tankCard(fleetPreview,tank,tank.paint)
   if #previews>before then previews[#previews].inheritsFleet=tank.inheritsFleet==true end
   local id=tank.id
   button(fleetPreview,"Appearance_"..id,tank.name.."  ·  "..(if tank.inheritsFleet then "Inherits fleet" else "Individual paint"),
    function()openTank(id,"Appearance")end)
  end
 end
 show=function(nextRoute,reuse)
  if not alive then return end
  if route~=nextRoute then
   if route then searches[route]=search end
   search=nextRoute and searches[nextRoute]
  end
  route=nextRoute
  serial+=1
  local version=serial
  clear()
  if not nextRoute then return end
  local roster,collections
  if reuse and cachedRoster then roster,collections=cachedRoster,cachedCollections
  else roster,collections=listings() end
  if not alive or version~=serial then return end
  cachedRoster,cachedCollections=roster,collections
  if not roster.ok then label(column("MotorPoolStatus",0,1),roster.message);return end
  if route=="Inventory" then inventory(roster,collections)
  elseif route=="Packages" then packages(roster,collections)
  elseif route=="Fleet Themes" then fleet(roster) end
 end
 return show,function()alive=false;clear()end
end

Assets.equipmentPreview=equipmentPreview
Assets.specification=specification
return Assets
