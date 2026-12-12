local Run=game:GetService("RunService")
local Players=game:GetService("Players")
local Controls=require(script.Parent.Components.Controls)
local Windows=require(script.Parent.Components.Windows)
local Style=require(script.Parent.InteractionStyle)
local Theme=require(script.Parent.Theme)
local Shell=script.Parent.Parent.shell
local Request=require(Shell.WorldRequest)
local Skin=require(Shell.WorldEditorSkin)
local M,S=Style.metrics,Style.spacing
local make=Controls.create
local Gallery={}

local function ordered(record)
 local keys={}
 for key in record do table.insert(keys,key) end
 table.sort(keys)
 return keys
end
local function icon(name)
 return function(parent,size)
  return Skin.icon(parent,name,UDim2.fromOffset(size,size),UDim2.fromScale(0,0))
 end
end

local function open(gui,onClose)
 local root=make(gui,"Frame",{BackgroundTransparency=.08,Size=UDim2.fromScale(1,1),Active=true})
 local theme,compact,tab="Engineering",false,"Typography"
 local draft,saved,auto,filter,allocation="Practice","Practice",false,"All programs",.25
 local activeProgram="Practice"
 local current,modal,closing
 local function dismiss()
  if closing then return end
  closing=true
  gui:Destroy()
  onClose()
 end
 local function rebuild()
  if current then local previous=current;current=nil;previous:close() end
  Style.setTheme(root,theme)
  root.BackgroundColor3=Theme.palettes[theme].Window
  local narrow=compact or root.AbsoluteSize.X<640
  local touch=narrow or game:GetService("UserInputService").TouchEnabled
  local window=Windows.open(root,{kind="Workspace",title="UI Design Gallery",tabs=true,toolbar=true,
   width=if compact then 390 else 1024,touch=touch,draggable=not narrow,cancel=dismiss})
  current=window
  local scroll=Controls.scroll(window.content)
  scroll.Size=UDim2.fromScale(1,1)
  Controls.padding(scroll,S.xs,S.xs)
  Controls.stack(scroll,M.formGap)
  local choices=window.toolbar
  Controls.toolbarButton(choices,theme,"Secondary",function()
   theme=if theme=="Engineering" then "Military" else "Engineering"
   rebuild()
  end,touch)
  Controls.toolbarButton(choices,if compact then "Compact" else "Desktop","Secondary",function()
   compact=not compact
   rebuild()
  end,touch)
  local body=make(scroll,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
  Controls.stack(body,M.sectionGap)
  local function button(parent,label,variant,action,options)
   options=options or {};options.touch=touch and not options.measure
   return Controls.button(parent,label,variant,action,options)
  end
  local function typography()
   local samples={Heading1="Motor Pool",Heading2="Installed Equipment",Heading3="Device Configuration",
    WindowTitle="Configure Tank",TabLabel="Programs",ButtonLabel="Apply",Body="Select a program to load.",
    FieldLabel="Tank name",Caption="4 scanners mounted",FinePrint="Revision 01",Code="move = forward(20)",
    Telemetry="Bus 1   25.0%"}
   local left,right=Controls.split(body,260,260,.5)
   local function group(parent,title,keys)
    local card=Controls.card(parent,title)
    for _,token in keys do
     local spec=Style.typography[token]
     Controls.text(card,("%s  /  %s %s %d"):format(token,spec[3] or "Montserrat",spec[2],spec[1]),"Caption","TextSecondary")
     Controls.text(card,samples[token],token)
    end
   end
   group(left,"Headings",{"Heading1","Heading2","Heading3","WindowTitle"})
   group(left,"Technical text",{"Code","Telemetry"})
   group(right,"Standard UI text",{"TabLabel","ButtonLabel","Body","FieldLabel"})
   group(right,"Supporting text",{"Caption","FinePrint"})
  end
  local function palette()
   local themed=Theme.palettes[theme]
   local function swatches(title,colors,keys)
    local card=Controls.card(body,title)
    local grid=Controls.grid(card,145,M.large+S.sm,6)
    for index,key in keys do
     local tile=Controls.column(grid,M.labelGap)
     tile.LayoutOrder=index;tile.AutomaticSize=Enum.AutomaticSize.None
     local swatch=make(tile,"Frame",{Size=UDim2.new(1,0,0,M.icon)})
     Style.surface(swatch,colors[key],themed.ControlBorder,M.controlRadius)
     Controls.text(tile,key,"Caption")
     Controls.text(tile,"#"..colors[key]:ToHex():upper(),"Telemetry","TextSecondary")
    end
   end
   swatches("Surfaces and boundaries",themed,{"Window","Panel","Card","Input","Border","ControlBorder","Hover"})
   swatches("Text and interaction",themed,{"TextPrimary","TextSecondary","TextMuted","PrimaryAction","OnPrimary",
    "Selection","OnSelection","DisabledSurface","DisabledText","Focus"})
   swatches("Feedback and backdrop",Theme.semantic,{"Information","Success","Warning","Danger",
    "DestructiveAction","PositiveAction","OnDanger","OnPositive","Backdrop"})
   swatches("Devices",Theme.semantic,{"Drivetrain","Turret","Weapon","Scanners"})
  end
  local function measuredButtons(parent)
   local toolbar=Controls.toolbar(parent)
   for _,size in {"Compact","Standard","Large"} do
    local expected=({Compact=M.compact,Standard=M.control,Large=M.large})[size]
    local sample=button(toolbar,size,"Secondary",nil,{size=size,measure=true})
    local function read()
     local height=sample.AbsoluteSize.Y
     if height<=0 then return end
     local rendered=math.round(height)
     local caption=string.format("%s / %d px",size,rendered)
     if rendered~=expected then caption..=string.format(" (expected %d)",expected) end
     if sample.Text~=caption then sample.Text=caption end
    end
    sample:GetPropertyChangedSignal("AbsoluteSize"):Connect(read);read()
   end
  end
  local function buttons()
   measuredButtons(Controls.card(body,"Button sizes"))
   local card=Controls.card(body,"Variants and states")
   local states={"Normal","Hover","Pressed","Focus","Disabled"}
   local area=Controls.scroll(card,true)
   local height=if touch then M.touch else M.control
   area.Size=UDim2.new(1,0,0,(#ordered(Style.variants)+1)*(height+M.labelGap)+M.scrollbar)
   local tableBody=Controls.column(area,M.labelGap)
   tableBody.Size=UDim2.fromOffset(690,0)
   local function row(label)
    local line=Controls.column(tableBody)
    Controls.stack(line,M.buttonGap,true).VerticalAlignment=Enum.VerticalAlignment.Center
    local key=Controls.text(line,label,"FieldLabel")
    key.Size=UDim2.fromOffset(108,0)
    return line
   end
   local heading=row("Variant")
   for _,state in states do
    local label=Controls.text(heading,state,"Caption","TextSecondary")
    label.Size=UDim2.fromOffset(104,0);label.TextXAlignment=Enum.TextXAlignment.Center
   end
   for _,variant in ordered(Style.variants) do
    local line=row(variant)
    for _,state in states do
     local caption=if variant=="Icon" then "Undo" else "Action"
     local example=button(line,caption,variant,nil,{preview=if state~="Normal" then state else nil,
      icon=if variant=="Icon" then icon("undo") else nil})
     example.AutomaticSize=Enum.AutomaticSize.None
     example.Size=UDim2.fromOffset(104,height)
    end
   end
   local icons=Controls.card(body,"Registered icons")
   local grid=Controls.grid(icons,88,height+M.compact,9)
   for index,name in {"undo","redo","delete","view","start","folder","play","physics","move"} do
    local cell=Controls.column(grid,M.labelGap)
    cell.LayoutOrder=index;cell.AutomaticSize=Enum.AutomaticSize.None
    button(cell,name,"Icon",nil,{icon=icon(name)})
    Controls.text(cell,name,"Caption","TextSecondary")
   end
  end
  local show
  local function programs()
   local master,detail=Controls.split(body,205,325,.31)
   local library=Controls.card(master,"Program library")
   local selection=Controls.card(detail,"Selected program")
   local name=Controls.text(selection,activeProgram,"Heading2")
   Controls.status(selection,"Success","Compatible with the selected tank")
   Controls.text(selection,"1 execution thread. Directional scanner on Bus 1.","Caption","TextSecondary")
   local actions=Controls.toolbar(selection)
   button(actions,"Use Program","Primary",function() draft=activeProgram end)
   button(actions,"Edit in BW Code","Secondary",function() draft=activeProgram;show("BW Code") end)
   local list=Controls.column(library,M.labelGap)
   local function populate(activeFilter)
    filter=activeFilter
    for _,child in list:GetChildren() do if child:IsA("GuiButton") then child:Destroy() end end
    local records=if filter=="Compatible" then {"Practice","Patrol"}
     elseif filter=="Warnings" then {"Recon"} else {"Practice","Patrol","Recon"}
    name.Text=activeProgram
    local states={}
    for _,program in records do
     local _,_,paint=button(list,program,if activeProgram==program then "Selection" else "Secondary",function()
      activeProgram=program;name.Text=program
      for id,update in states do update(if id==program then "Selection" else "Secondary") end
     end)
     states[program]=paint
    end
   end
   local filters={"All programs","Compatible","Warnings"}
   Controls.dropdown(library,"Compatibility",filters,table.find(filters,filter) or 1,populate,touch)
   list.LayoutOrder=1
   populate(filter)
  end
  local function hardware()
   local shared=game.ReplicatedStorage.Shared
   local assemblies=require(shared.VehicleAssemblies)
   local Preview=require(Shell.TankInspectionPreview)
   local main,side=Controls.split(body,310,245,.61)
   local card=Controls.card(main,"Installed equipment")
   for _,entry in {{"Chassis","Bunny","assets"},{"Mobility","Wheels","move","Change"},
    {"Weapon","Cannon","hazard","Change"},{"Scanners","Directional scanner","view","Configure"}} do
    local row=Controls.toolbar(card)
    local mark=icon(entry[3])(row,M.icon)
    mark.ImageColor3=Style.palette(row).TextSecondary
    local caption=Controls.text(row,entry[1].." / "..entry[2],"FieldLabel")
    caption.Size=UDim2.new(1,-128,0,0)
    if entry[4] then Controls.toolbarButton(row,entry[4],"Secondary",function()
     if entry[4]=="Configure" then show("Bus") end
    end,touch) end
   end
   Controls.button(card,"Apply","Primary",nil,{disabled=true,touch=touch})
   local previewCard=Controls.card(side,"Bunny / Wheeled")
   local viewport=make(previewCard,"Frame",{Size=UDim2.new(1,0,0,176),BackgroundTransparency=1})
   local preview=Preview.new(viewport,"Boomer",assemblies.Boomer,nil,true)
   viewport.Destroying:Connect(function() preview:destroy() end)
  end
  local function equipmentLayout()
   local stage=make(body,"Frame",{Name="EquipmentMasterDetailExample",BackgroundTransparency=1,
    Size=UDim2.new(1,0,0,372)})
   local _,installed,available,present=Controls.masterDetail(stage)
   local items={
    {"Mobility","Tracks","move","Wheels"},
    {"Scanner · 0°","Directional Scanner","view"},
    {"Weapon","Cannon","hazard","Gatling Gun"},
   }
   local category,showDetail=3,false
   local function render()
    for _,pane in {installed,available} do
     for _,child in pane:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
    end
    Controls.text(installed,"Installed Equipment","Heading3")
    for index,item in items do
     Controls.selectionRow(installed,item[1].."\n"..item[2],index==category,function()
      category=index;showDetail=true;render()
     end,icon(item[3]))
    end
    if narrow then button(available,"Back to categories","Secondary",function()showDetail=false;render()end) end
    local item=items[category]
    Controls.text(available,"Available Equipment","Heading3")
    Controls.text(available,item[1].." · Installed "..item[2],"Body")
    if item[4] then
     button(available,item[4].." · Available","Selection",function()end)
     button(available,"Equip Selected","Primary",function()
      item[2],item[4]=item[4],item[2]
      render()
     end)
    else
     Controls.text(available,"You own no alternative equipment for this category.","Caption")
    end
    present(narrow,showDetail)
   end
   render()
  end
  local function bus()
   local main,side=Controls.split(body,305,235,.62)
   local card=Controls.card(main,"Bus 1 / Device allocation")
   local _,update=Controls.allocation(card,{{name="Drivetrain",color="Drivetrain",value=.25},
    {name="Turret",color="Turret",value=.18},{name="Weapon",color="Weapon",value=.30},
    {name="Scanners",color="Scanners",value=allocation}})
   local device=Controls.card(side,"Directional scanner")
   Controls.status(device,"Information","Assigned to Bus 1")
   Controls.slider(device,"Allocation",allocation,.05,function(value)
    allocation=math.min(value,.27);update({.25,.18,.30,allocation})
    return allocation
   end,touch)
  end
  local function code()
   local main,side=Controls.split(body,320,245,.64)
   local editor=Controls.card(main,"Source")
   local console=Controls.card(side,"Console")
   local log=Controls.text(console,"Ready","Telemetry")
   local toolbar=Controls.toolbar(editor)
   local file,edit
   Controls.toolbarButton(toolbar,"File","Secondary",function()file.Visible=not file.Visible;edit.Visible=false end,touch)
   Controls.toolbarButton(toolbar,"Edit","Secondary",function()edit.Visible=not edit.Visible;file.Visible=false end,touch)
   local label=Controls.text(editor,draft..(if draft==saved then "" else " • Unsaved"),"FieldLabel")
   file=Controls.card(editor);file.Visible=false
   for _,action in {"New","Open / Load","Save","Save As"} do
    Controls.toolbarButton(file,action,"Secondary",function()
     if action=="Open / Load" then show("Programs")
     elseif action=="New" then draft="Working source"
     elseif action=="Save" then saved=draft end
     label.Text=draft..(if saved==draft then "" else " • Unsaved")
    end,touch)
   end
   Controls.checkbox(file,"Autosave as I test",auto,function(value)auto=value end,touch)
   edit=Controls.card(editor);edit.Visible=false
   for _,action in {"Undo","Redo","Paste: align"} do Controls.toolbarButton(edit,action,"Secondary",nil,touch) end
   local source=Controls.scroll(editor)
   source.Size=UDim2.new(1,0,0,180)
   Controls.text(source,"# Practice\nwith thread(1):\n    move = forward(20)\n    wait_for(move)\n","Code")
   Controls.status(console,"Information","Local preview")
   local footer=Controls.toolbar(body,true)
   button(footer,"Run","Positive",function() log.Text="0.00  Program started\n1.00  Movement complete" end)
   button(footer,"Stop","Stop",function() log.Text="Program stopped" end)
  end
  local function windows()
   local card=Controls.card(body,"Workspace and modal")
   Controls.text(card,"Drag the desktop title bar. Open the modal to test Cancel, Discard, and Apply & Close.")
   local function notify(message) Controls.notification(card,"Information",message) end
   button(card,"Open confirmation","Primary",function()
    local validation
    if modal then return end
    modal=Windows.open(root,{kind="Modal",title="Unsaved Changes",compact=narrow,touch=touch,
     closed=function() modal=nil end,actions={
      {label="Cancel",variant="Secondary",run=function(dialog) dialog:close() end},
      {label="Discard",variant="Destructive",run=function(dialog)
       draft=saved;dialog:close();notify("Draft discarded")
      end},
      {label="Apply & Close",variant="Primary",run=function(dialog)
       if draft:match("^%s*$") then validation.Text="Enter a program name before applying.";return end
       saved=draft;dialog:close();notify("Draft applied")
      end},
     }})
    local area=Controls.scroll(modal.content);area.Size=UDim2.fromScale(1,1)
    Controls.stack(area,M.formGap)
    Controls.text(area,"You have unapplied changes to this tank.")
    validation=Controls.text(area,"","Caption")
   end)
   for _,item in {{"Information","Ready for review"},{"Success","Configuration valid"},
    {"Warning","Program uses fewer threads than installed"},{"Danger","Invalid configuration"}} do
    Controls.status(body,item[1],item[2])
   end
  end
  local function density()
   local left,right=Controls.split(body,260,325,.41)
   local tokens=Controls.panel(left,"Spacing tokens")
   for _,key in {"xxs","xs","sm","md","lg","xl"} do
    local row=Controls.create(tokens,"Frame",{Size=UDim2.new(1,0,0,M.compact),BackgroundTransparency=1})
    local track=Controls.create(row,"Frame",{Position=UDim2.fromOffset(0,S.xs),Size=UDim2.fromOffset(S.xl,M.icon)})
    Style.fill(track,Style.palette(row).Input)
    local sample=Controls.create(track,"Frame",{Size=UDim2.fromOffset(S[key],M.icon)})
    Style.fill(sample,Style.palette(row).Focus)
    local label=Controls.text(row,key:upper().." / "..S[key].." px","Telemetry")
    label.Position=UDim2.fromOffset(S.xl+S.sm,S.xs)
    label.Size=UDim2.new(1,-S.xl-S.sm,0,0)
   end
   measuredButtons(Controls.panel(left,"Rendered button heights"))
   local form=Controls.panel(right,"Structured form")
   local first,second=Controls.split(form,140,170,.5)
   Controls.field(first,"Tank name","Bunny",touch)
   Controls.dropdown(second,"Sensor",{"Directional scanner","Wide-angle scanner"},1,function()end,touch)
   Controls.checkbox(form,"Enable scanner preview",true,function()end,touch)
   Controls.status(form,"Success","Configuration valid")
   local panel=Controls.panel(right,"Panel and compact card")
   local card=Controls.card(panel,"Directional scanner")
   Controls.text(card,"Bus 1 / Front mount","Caption","TextSecondary")

   local desktop,mobile=Controls.split(body,260,260,.5)
   local function toolbarSample(parent,title,large)
    local example=Controls.panel(parent,title)
    local actions=Controls.toolbar(example)
    Controls.toolbarButton(actions,"Undo","Secondary",nil,large)
    Controls.toolbarButton(actions,"Redo","Secondary",nil,large)
    Controls.toolbarButton(actions,"Apply","Primary",nil,large)
   end
   toolbarSample(desktop,"Desktop toolbar / 28 px",false)
   toolbarSample(mobile,"Touch toolbar / 48 px",true)

   local stage=make(body,"Frame",{Size=UDim2.new(1,0,0,if narrow then 510 else 340),BackgroundTransparency=1})
   local workspace=Windows.open(stage,{kind="Workspace",title="Bus Configuration",tabs=true,touch=touch,
    cancel=function()end,actions={{label="Reset",variant="Secondary",run=function()end},
     {label="Apply to Tank",variant="Primary",run=function()end}}})
   Controls.tabs(workspace.tabs,{"Hardware","Bus","Appearance"},"Bus",function()end,touch)
   local viewport=Controls.scroll(workspace.content)
   viewport.Size=UDim2.fromScale(1,1)
   local busPane,devicePane=Controls.split(viewport,280,205,.62)
   local busCard=Controls.panel(busPane,"Bus 1")
   local _,update=Controls.allocation(busCard,{{name="Drivetrain",color="Drivetrain",value=.25},
    {name="Turret",color="Turret",value=.18},{name="Weapon",color="Weapon",value=.30},
    {name="Scanners",color="Scanners",value=.22}})
   local device=Controls.panel(devicePane,"Scanner")
   Controls.slider(device,"Allocation",.22,.01,function(value)
    local allowed=math.min(value,.27)
    update({.25,.18,.30,allowed})
    return allowed
   end,touch)
  end
  local function shellNavigation()
   local Standard=require(script.Parent.Layouts.Standard)
   local Routes=require(script.Parent.Routes)
   local Responsive=require(script.Parent.Responsive)
   local shared=game.ReplicatedStorage.Shared
   local assets=require(shared.UIAssets)
   local assemblies=require(shared.VehicleAssemblies)
   local Preview=require(Shell.TankInspectionPreview)
   local overview=Controls.column(body,M.formGap)
   local actions=Controls.toolbar(overview)
   local readout=Controls.text(overview,"","Caption","TextSecondary")
   local stage=make(overview,"Frame",{Size=UDim2.new(1,0,0,440),ClipsDescendants=true})
   local constraint=make(stage,"UISizeConstraint")
   local phonePreview=false
   local function fitStage()
    local available=window.content.AbsoluteSize.Y-actions.AbsoluteSize.Y-readout.AbsoluteSize.Y-3*M.formGap
    local height=math.max(if narrow then 400 else 440,available)
    stage.Size=UDim2.new(1,0,0,height)
    constraint.MaxSize=Vector2.new(if phonePreview then 285 else math.huge,height)
   end
   local contentResize=window.content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStage)
   actions:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStage)
   readout:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStage)
   Style.surface(stage,Style.palette(stage).Window,Style.palette(stage).Border,M.windowRadius)
   local experience,heartbeat,dialog
   local tickLabel,showScenario
   local workingDraft=false
   local present,clock= "Expanded",0
   local function unload()
    if dialog then dialog:close();dialog=nil end
    if heartbeat then heartbeat:Disconnect();heartbeat=nil end
    if experience then experience:destroy();experience=nil end
    tickLabel=nil
   end
   local function confirm(destination)
    if dialog then return end
    experience:setNavigationLocked(true)
    local function leave(window,outcome)
     window:close()
     showScenario("page","Expanded")
     readout.Text=outcome.." / Preview destination: "..destination
    end
    local choices={{label="Stay",variant="Secondary",run=function(window) window:close() end}}
    if workingDraft then
     table.insert(choices,{label="Discard",variant="Destructive",run=function(window) leave(window,"Draft discarded") end})
     table.insert(choices,{label="Apply & Leave",variant="Primary",run=function(window) leave(window,"Demo draft applied") end})
    else
     table.insert(choices,{label="Leave preview",variant="Primary",run=function(window) leave(window,"Activity left") end})
    end
    dialog=Windows.open(root,{kind="Modal",title="Leave activity?",touch=touch,
     closed=function()
      dialog=nil
      if experience then experience:setNavigationLocked(false) end
     end,actions=choices})
    Controls.text(dialog.content,if workingDraft then "You have unapplied scanner changes."
     else "The gameplay preview continues until you confirm leaving.")
   end
   showScenario=function(surface,initial,phone,withModal)
    unload()
    phonePreview=phone==true
    fitStage()
    local active=surface=="gameplay"
    workingDraft=surface=="workspace"
    experience=Standard.new(stage,{theme=Theme,assets=assets,items=Routes.items,
     persistentNavigation=true,surface=surface,presentation=initial,
     onPresentation=function(state)
      present=state
      readout.Text=state.." / "..(if active then "Gameplay preview continues" else "Use the case to toggle the rail")
     end,
     onSelect=function(item)
      if surface=="page" then
       readout.Text="Preview destination: "..item.text.." / "..present
      else confirm(item.text) end
      return false
     end,
    },{margin=S.xs,columnGap=S.sm})
    experience.root.Visible=true
    experience:setHeader({title="BattleWorks",pageTitle="Home"})
    experience:setSelected(if active then "battle" elseif surface=="workspace" then "motor_pool" else "home")
    if active then
     local preview=Preview.new(experience.content,"Boomer",assemblies.Boomer,nil,true)
     preview.viewport.Destroying:Connect(function() preview:destroy() end)
     local hud=Controls.card(experience.content)
     hud.AnchorPoint=Vector2.new(1,1);hud.Position=UDim2.new(1,-S.sm,1,-S.sm);hud.Size=UDim2.fromOffset(145,0)
     tickLabel=Controls.text(hud,"","Telemetry")
     local elapsed=0
     heartbeat=Run.Heartbeat:Connect(function(dt)
      elapsed+=dt
      local nextTick=math.floor(elapsed)
      if clock==nextTick and tickLabel.Text~="" then return end
      clock=nextTick
      tickLabel.Text=string.format("Simulated BW  %ds",clock)
     end)
    elseif surface=="workspace" then
     local workspace=Windows.open(experience.content,{kind="Workspace",title="Configure Tank",tabs=true,
      touch=touch,cancel=function() confirm("Home") end})
     local working=Controls.card(workspace.content,"Working configuration")
     Controls.status(working,"Warning","Unapplied scanner changes")
     Controls.tabs(workspace.tabs,{"Hardware","Bus","BW Code"},"Bus",function()end,touch)
    else
     local page=Controls.scroll(experience.content)
     page.Size=UDim2.fromScale(1,1)
     Controls.padding(page,S.sm,S.sm)
     Controls.stack(page,M.formGap)
     Controls.text(page,"Personnel","Heading1")
     local main,side=Controls.split(page,245,205,.56)
     local roster=Controls.panel(main,"Training readiness")
     Controls.status(roster,"Success","Assigned vehicle ready")
     Controls.text(roster,"Bunny / Wheeled","Heading2")
     local ready=Controls.panel(main,"Current assignment")
     Controls.text(ready,"Training Grounds","FieldLabel")
     Controls.text(ready,"Free practice / Sandbox", "Caption","TextSecondary")
     local equipment=Controls.panel(side,"Vehicle inspection")
     local bay=make(equipment,"Frame",{Size=UDim2.new(1,0,0,175),BackgroundTransparency=1})
     local preview=Preview.new(bay,"Boomer",assemblies.Boomer,nil,true)
     bay.Destroying:Connect(function() preview:destroy() end)
     Controls.text(equipment,"Cannon / Directional scanner","Caption","TextSecondary")
    end
    experience:resize(Responsive.measure(stage.AbsoluteSize,Theme))
    if withModal then confirm("Home") end
   end
   for _,scenario in {
    {"Expanded page","page","Expanded"}, {"Retracted gameplay","gameplay","Retracted"},
    {"Retracted workspace","workspace","Retracted"}, {"Gameplay overlay","gameplay","Expanded"},
    {"Compact","page","Expanded",true}, {"Modal over navigation","workspace","Expanded",false,true},
   } do
    Controls.toolbarButton(actions,scenario[1],"Secondary",function() showScenario(scenario[2],scenario[3],scenario[4],scenario[5]) end,touch)
   end
   stage:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
    if experience then experience:resize(Responsive.measure(stage.AbsoluteSize,Theme)) end
   end)
   stage.Destroying:Connect(function() contentResize:Disconnect();unload() end)
   showScenario("page","Expanded")
  end
  local panels={Typography=typography,Palette=palette,Buttons=buttons,Programs=programs,
   Hardware=hardware,["Equipment Layout"]=equipmentLayout,Bus=bus,["BW Code"]=code,Windows=windows,["Shell & Navigation"]=shellNavigation,["Spacing & Density"]=density}
  show=function(name)
   tab=name
   for _,child in body:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
   scroll.CanvasPosition=Vector2.zero
   panels[name]()
  end
  Controls.tabs(window.tabs,{"Typography","Palette","Buttons","Programs","Hardware","Equipment Layout","Bus","BW Code","Windows","Shell & Navigation","Spacing & Density"},tab,show,touch)
  show(tab)
 end
 local lastNarrow
 root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
  local narrow=root.AbsoluteSize.X<640
  if narrow==lastNarrow then return end
  lastNarrow=narrow
  if modal then modal:close() end
  rebuild()
 end)
 lastNarrow=root.AbsoluteSize.X<640
 rebuild()
 return dismiss
end

function Gallery.mount(context)
 if not Run:IsStudio() then return end
 task.defer(function()
  local playerGui=Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
  local network=game.ReplicatedStorage:FindFirstChild("TankNetwork")
  if not playerGui or not network or context.scope.closed then return end
  local function eligible()
   return not context.scope.closed and context.router:current()=="home" and context.content.Visible
    and playerGui:GetAttribute("BattleWorksGameplayActive")~=true
  end
  local ok,response=pcall(Request,network,"ArenaPermissions")
  if not ok or type(response)~="table" or response.ok~=true or response.developer~=true or not eligible() then return end
  local close
  local host=context.content:FindFirstAncestorWhichIsA("ScreenGui")
  if not host then return end
  local errorMessage
  local button
  button=Controls.button(context.content,"UI Design Gallery","Secondary",function()
   if close or not eligible() then return end
   if errorMessage then errorMessage:Destroy();errorMessage=nil end
   local gui=make(nil,"ScreenGui",{
    Name="BattleWorksDesignGallery",DisplayOrder=host.DisplayOrder+1,ResetOnSpawn=false,
    ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
   })
   local opened,result=pcall(open,gui,function() close=nil end)
   if not opened then
    gui:Destroy()
    warn("[BattleWorks UI] Design Gallery failed to open:",result)
    errorMessage=Controls.status(context.content,"Danger","UI Design Gallery could not open. See Studio Output for details.")
    errorMessage.AnchorPoint=Vector2.new(1,0)
    errorMessage.Position=UDim2.new(1,-S.md,0,2*M.large+2*S.sm)
    errorMessage.Size=UDim2.new(.65,-S.md,0,0)
    errorMessage.ZIndex=button.ZIndex
    return
   end
   close=result
   gui.Parent=playerGui
  end)
  button.ZIndex=5
  button.AnchorPoint=Vector2.new(1,0)
  button.Position=UDim2.new(1,-S.md,0,M.large+S.sm)
  context.scope:add(button)
  context.scope:add(playerGui:GetAttributeChangedSignal("BattleWorksGameplayActive"):Connect(function()
   button.Visible=eligible()
   if close and not eligible() then close() end
  end))
  context.scope:add(function() if close then close() end end)
 end)
end

return Gallery
