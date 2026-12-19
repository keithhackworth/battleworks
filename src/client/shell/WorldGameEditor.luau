-- Contextual controls over the active game record and the existing Arena schema.
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Config=require(Shared.WorldGameConfig)
local Markers=require(Shared.GameplayMarkers)
local Objectives=require(Shared.ArenaObjectives)
local Formats=require(Shared.ArenaFormats)
local Opponents=require(Shared.WorldGameOpponents)
local Classes=require(Shared.TankClasses)
local Components=require(Shared.ComponentCatalog)
local Sections=require(script.Parent.WorldGameRuleSections)
local Skin=require(script.Parent.WorldEditorSkin)
local Controls=require(script.Parent.Parent.UI.Components.Controls)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
local Windows=require(script.Parent.Parent.UI.Components.Windows)
local UIS=game:GetService("UserInputService")
local TextService=game:GetService("TextService")
local Editor={}
Editor.__index=Editor
local tabs=Sections.tabs
local structuredTabs={["Autonomous Opponents"]="Controls",["Competition formats and teams"]="Match",["Authored objectives"]="Objectives",["Competitive records"]="Scoring",["Objective victory"]="Scoring"}
local scopes={"EachParticipant","EachTeam","TeamA","TeamB","Everyone"}
local simpleParameters={
 ZoneEntryScoring={"points","recipient","enteringTeam","repeatPolicy","outsideTime"},
 ReachCheckpoints={"points","attribution","repetition","direction","completeGoal"},
 ZoneOccupancy={"condition","duration","minimum","points","repeatPolicy"},
 DestroyTargets={"condition","count","completionPoints"},
}
local markerGoal={ScoringZone="ZoneEntryScoring",OccupancyZone="ZoneOccupancy",RaceCheckpoint="ReachCheckpoints"}
local goalLabels={DestructionPoints="Tank destruction scoring",DestroyTargets="Asset condition"}
local behaviorLabels={ALL="All victory objectives",ANY="Any victory objective",SEQUENTIAL="Victory objectives in order",
 SharedMission="Shared result",ByScope="Result by team or player",TeamA="Team A",TeamB="Team B",
 EachTeam="Each team",EachParticipant="Each participant",Everyone="Everyone",None="None",CannonOnly="Cannons only",GatlingOnly="Gatling only"}
local function sorted(record)
 local keys={}
 for key in record or {} do table.insert(keys,key) end
 table.sort(keys)
 return keys
end
local function find(list,id)
 for index,item in list or {} do if item.id==id then return item,index end end
end

function Editor.new(contexts)
 local owner=contexts.editor
 return setmetatable({contexts=contexts,owner=owner,dialog=owner.view.arenaDialog,settingsViews={}},Editor)
end

function Editor:active()
 if self.dialog.editingGlobal then return {id="global",name="Global defaults",definition={rules=(self.contexts.defaults or {}).rules}} end
 return self.contexts:current()
end

function Editor:mode()
 return Config.makeMode(self:active(),self.contexts.defaults)
end

function Editor:change(change,objects)
 self.contexts:collect()
 local game=Data.copy(self:active())
 if not game then return end
 change(game,Config.editDefinition(game))
 self.contexts:edit(game,objects)
 return game
end

function Editor:caption(value,game)
 if value=="TeamA" then return Config.teamName(game,"alpha") end
 if value=="TeamB" then return Config.teamName(game,"bravo") end
 return behaviorLabels[value] or tostring(value):gsub("(%l)(%u)","%1 %2")
end

function Editor:canBindAsset(entry)
 local item=entry and entry.asset and self.owner.catalog.byPath[entry.asset]
 return item~=nil and item.collider~=nil and not item.zone and not entry.sound
end

function Editor:refresh(entry)
 local view=self.owner.view
 local game=self.contexts:current()
 view.gameReadiness.Visible=game~=nil
 view.gameRules.Visible=game~=nil
 view.hint.Visible=game==nil
 view.gameObjectRules.Visible=game~=nil and entry~=nil
  and (self:canBindAsset(entry) or Config.markerCapabilities[entry.kind]~=nil or entry.kind=="RaceStart" or entry.kind=="RaceRecovery" or entry.kind=="TeamSpawn" or entry.kind=="TeamSpawnGroup")
 if not game then return end
 local world=self.owner.state.document
 self.readiness=Config.readiness(world,game,self.schema,self.contexts.defaults)
 local count=#self.readiness.missing+#self.readiness.invalid
 view.gameReadiness.Text=if count==0 then "Setup checklist" else "Setup · "..count.." to review"
end

function Editor:testInput()
 local envelope=self.contexts:envelope()
 local game=find(envelope.games,self.contexts.active)
 if not game then return nil end
 envelope.games={game}
 return {authoring=envelope,gameId=game.id}
end

function Editor:openGlobal()
 local dialog=self.dialog
 if self.contexts.active or not dialog:hide() then return end
 dialog.editingGlobal=true
 dialog.frame.Visible=true
 self:globalProfile()
end

function Editor:open(page,selectedId)
 if not self.contexts:current() or not self.dialog:hide() then return end
 self.dialog.editingGameRules=true
 self.dialog.frame.Visible=true
 self.dialog:clear()
 self.dialog.title.Text=if page=="Selection" then "GAMEPLAY RULES" else "GAME RULES"
 self.dialog.status.Text=""
 if self.schema then self:page(page or "Match",selectedId);return end
 self.dialog:send("ArenaGameAuthoringSchema",{},function(response)
  self.schema=response.schema
  self:refresh(self.owner:selected())
  self:page(page or "Match",selectedId)
 end)
end

local function container(dialog,bare)
 local frame=Instance.new("Frame")
 frame.Size=UDim2.new(1,-8,0,0)
 frame.AutomaticSize=Enum.AutomaticSize.Y
 frame.BackgroundTransparency=1
 frame.Parent=dialog.list
 dialog:add(frame)
 if bare then return frame end
 local layout=Instance.new("UIListLayout")
 layout.Padding=UDim.new(0,3)
 layout.SortOrder=Enum.SortOrder.LayoutOrder
 layout.Name="UIListLayout"
 layout.Parent=frame
 return frame
end

local function inside(dialog,parent,render)
 local list,order=dialog.list,dialog.order
 dialog.list,dialog.order=parent,0
 render()
 dialog.list,dialog.order=list,order
end

-- Keep related controls together and reflow the entire row on narrow panes.
local function columns(dialog,count,minimum,numericTail)
 local row=container(dialog)
 row.Name="RuleColumns"
 local layout=row:FindFirstChild("UIListLayout")
 local cells={}
 inside(dialog,row,function()
  for index=1,count do cells[index]=container(dialog) end
 end)
 local function fit()
  local wide=row.AbsoluteSize.X>=count*minimum
  layout.FillDirection=if wide then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
  layout.Padding=UDim.new(0,6)
  for index,cell in cells do
   if not wide then cell.Size=UDim2.fromScale(1,0)
   elseif numericTail then
    cell.Size=if index==2 then UDim2.fromOffset(numericTail,0) else UDim2.new(1,-numericTail-6,0,0)
   else cell.Size=UDim2.new(1/count,-6,0,0) end
  end
 end
 row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
 fit()
 return cells
end

local function border(control,color)
 local stroke=Instance.new("UIStroke")
 stroke.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
 stroke.Color=color or Skin.edge
 stroke.Parent=control
 if control:IsA("TextBox") then
  control.Focused:Connect(function() stroke.Color=Skin.gold end)
  control.FocusLost:Connect(function() stroke.Color=color or Skin.edge end)
 end
 local corner=Instance.new("UICorner")
 corner.Name="UICorner"
 corner.CornerRadius=UDim.new(0,4)
 corner.Parent=control
end

local function sectionCard(dialog)
 local card=container(dialog)
 card.BackgroundTransparency=0
 card.BackgroundColor3=Color3.fromRGB(29,33,22)
 border(card)
 local padding=Instance.new("UIPadding")
 padding.PaddingLeft=UDim.new(0,7)
 padding.PaddingRight=UDim.new(0,1)
 padding.PaddingTop=UDim.new(0,5)
 padding.PaddingBottom=UDim.new(0,5)
 padding.Parent=card
 return card
end

local function compactAction(dialog,label,callback,variant)
 local button=dialog:action(label,callback)
 button.Size=UDim2.new(1,-8,0,28)
 button.TextWrapped=true
 button.AutomaticSize=Enum.AutomaticSize.Y
 button.TextXAlignment=Enum.TextXAlignment.Left
 if variant then Style.paintAction(button,variant) else border(button) end
 local padding=Instance.new("UIPadding")
 padding.PaddingLeft=UDim.new(0,7)
 padding.PaddingRight=UDim.new(0,7)
 padding.Parent=button
 return button
end

local function section(dialog,title,render)
 local card=sectionCard(dialog)
 inside(dialog,card,function()
  local heading=dialog:label(title:upper())
  heading.TextColor3=Skin.gold
  heading.Size=UDim2.new(1,-8,0,22)
  render()
 end)
end

function Editor:detail(title,back,backLabel)
 local dialog=self.dialog
 dialog:clear()
 self.openChoices=nil
 dialog.status.Text=""
 dialog.title.Text=title
 dialog:beginRulesLayout(true)
 dialog.ruleSaveStatus.Text=self.owner.view.saveStatus.Text
 if back then self:detailAction(backLabel or "Back",back) end
end

function Editor:detailAction(label,callback,variant)
 local dialog=self.dialog
 inside(dialog,dialog.ruleDetailActions,function()
  local control=compactAction(dialog,label,callback,variant)
  local order=#dialog.ruleDetailActions:GetChildren()-1
  control.LayoutOrder=order
  control.Size=UDim2.new(.5,-3,0,28)
  control.AutomaticSize=Enum.AutomaticSize.None
  control.TextWrapped=false
  control.TextTruncate=Enum.TextTruncate.AtEnd
  control.TextXAlignment=Enum.TextXAlignment.Center
 end)
end

function Editor:setting(label,helpText,render)
 local controls=self:help(label,helpText,true)
 inside(self.dialog,controls,render)
end

function Editor:valueRow(label,helpText,spec,value,save,options)
 options=options or {}
 options.compact=true
 self:setting(label,helpText,function() self:field(label,spec,value,save,options) end)
end

local function switch(dialog,label,value,save)
 local thumb
 local function paint(control)
  control.BackgroundColor3=if value then Color3.fromRGB(84,117,50) else Skin.recess
  thumb.Position=UDim2.fromOffset(if value then 23 else 4,4)
  control:SetAttribute("Checked",value)
 end
 local control=dialog:action("",function(button)
  value=not value
  paint(button)
  save(value)
 end)
 control.Name=label
 control.AutoButtonColor=false
 control.Size=UDim2.fromOffset(41,22)
 border(control)
 control:FindFirstChild("UICorner").CornerRadius=UDim.new(1,0)
 thumb=Instance.new("Frame")
 thumb.Size=UDim2.fromOffset(14,14)
 thumb.BackgroundColor3=Skin.ink
 thumb.BorderSizePixel=0
 thumb.Parent=control
 local corner=Instance.new("UICorner")
 corner.CornerRadius=UDim.new(1,0)
 corner.Parent=thumb
 paint(control)
 return control
end

function Editor:dropdown(label,value,choices,caption,save,compact)
 local dialog=self.dialog
 local function title() return if compact then caption(value).."  ▾" else label.." · "..caption(value) end
 local menu
 local selected=dialog:action(title(),function(control)
  if self.openChoices and self.openChoices~=menu and self.openChoices.Parent then self.openChoices.Visible=false end
  menu.Visible=not menu.Visible
  self.openChoices=if menu.Visible then menu else nil
  control:SetAttribute("Expanded",menu.Visible)
 end)
 selected.TextWrapped=true
 selected.TextXAlignment=Enum.TextXAlignment.Left
 selected.Size=UDim2.new(1,-8,0,if compact then 28 else 44)
 if compact then
  selected.AutomaticSize=Enum.AutomaticSize.Y
  border(selected)
  local padding=Instance.new("UIPadding")
  padding.PaddingLeft=UDim.new(0,7)
  padding.PaddingRight=UDim.new(0,7)
  padding.Parent=selected
 end
 menu=container(dialog)
 menu.Visible=false
 inside(dialog,menu,function()
  for _,choice in choices do
   local option=dialog:action(caption(choice),function()
    local changed=choice~=value
    value=choice
    menu.Visible=false
    selected:SetAttribute("Expanded",false)
    selected.Text=title()
    if changed then save(choice) end
   end)
   option.Size=UDim2.new(1,-8,0,if compact then 28 else 40)
   if compact then border(option) end
   option.TextWrapped=true
   if compact then option.AutomaticSize=Enum.AutomaticSize.Y end
  end
 end)
 return selected
end

local function slider(dialog,value,save,spec,unit,field)
 local track=dialog:action("",function() end)
 track.Size=UDim2.new(1,-8,0,26)
 border(track)
 track.Active=true
 local fill=Instance.new("Frame")
 fill.BackgroundColor3=Color3.fromRGB(116,146,61)
 fill.BorderSizePixel=0
 fill.Parent=track
 local thumb=Instance.new("Frame")
 thumb.AnchorPoint=Vector2.new(.5,.5)
 thumb.Size=UDim2.fromOffset(12,12)
 thumb.BackgroundColor3=Skin.gold
 thumb.BorderSizePixel=0
 thumb.Parent=track
 border(thumb,Skin.gold)
 local label
 if not field then
  label=Instance.new("TextLabel")
  label.Size=UDim2.fromScale(1,1)
  label.BackgroundTransparency=1
  label.TextColor3=Skin.ink
  label.Font=Skin.font
  label.TextSize=14
  label.Parent=track
 end
 fill.AnchorPoint=Vector2.new(0,.5)
 fill.Position=UDim2.new(0,7,.5,0)
 local function preview(amount)
  local fraction=(amount-spec.min)/(spec.max-spec.min)
  fill.Size=UDim2.new(fraction,-14*fraction,0,6)
  thumb.Position=UDim2.new(fraction,7-14*fraction,.5,0)
  if label then label.Text=string.format("%g%s",amount,unit or "") end
 end
 preview(value)
 local dragging=false
 track.InputBegan:Connect(function(input)
  if dragging then return end
  local mouse=input.UserInputType==Enum.UserInputType.MouseButton1
  if not mouse and input.UserInputType~=Enum.UserInputType.Touch then return end
  dragging=true
  local amount=value
  local function sample(x)
   amount=math.round(spec.min+math.clamp((x-track.AbsolutePosition.X-7)/math.max(1,track.AbsoluteSize.X-14),0,1)*(spec.max-spec.min))
   preview(amount)
   if field then field.Text=tostring(amount) end
  end
  local moved,ended,removed
  local scroll=track:FindFirstAncestorWhichIsA("ScrollingFrame")
  local wasScrolling=scroll and scroll.ScrollingEnabled
  if scroll then scroll.ScrollingEnabled=false end
  local function stop()
   dragging=false
   moved:Disconnect();ended:Disconnect();removed:Disconnect()
   if scroll then scroll.ScrollingEnabled=wasScrolling end
  end
  sample(input.Position.X)
  moved=UIS.InputChanged:Connect(function(event)
   if event==input or (mouse and event.UserInputType==Enum.UserInputType.MouseMovement) then sample(event.Position.X) end
  end)
  ended=UIS.InputEnded:Connect(function(event)
   if event~=input and not (mouse and event.UserInputType==Enum.UserInputType.MouseButton1) then return end
   stop()
   if event.UserInputState==Enum.UserInputState.Cancel then
    preview(value)
    if field then field.Text=tostring(value) end
   elseif amount~=value then save(amount) end
  end)
  removed=track.Destroying:Connect(stop)
 end)
end

function Editor:field(label,spec,value,save,options)
 local dialog=self.dialog
 options=options or {}
 if value==nil then value=spec.default end
 if spec.kind=="boolean" then
  if options.compact then switch(dialog,options.id or label,value==true,save)
  else dialog:toggle(label,value==true,save) end
 elseif spec.kind=="enum" then
  local selector=self:dropdown(label,value,spec.values,options.caption or function(choice) return self:caption(choice,self:active()) end,save,options.compact)
  if options.id then selector.Name=options.id end
 elseif spec.kind=="integer" or spec.kind=="decimal" then
  local suffix=if options.unit then " ("..options.unit..")" else ""
  local numericParent=dialog.list
  local trackParent
  if options.compact and options.slider then
   local cells=columns(dialog,2,85,92)
   trackParent,numericParent=cells[1],cells[2]
  elseif options.slider then slider(dialog,value,save,spec,options.unit) end
  local field
  local function saveNumber(number,input)
   if number~=value then
    value=number
    save(number,input)
   end
  end
  local function numericInput()
   local inputRow
   if options.compact then
    inputRow=container(dialog,true)
    inputRow.AutomaticSize=Enum.AutomaticSize.None
    inputRow.Size=UDim2.new(1,0,0,26)
   end
   if inputRow then
    inside(dialog,inputRow,function()
     field=dialog:input(label..suffix,value,function() end,false)
     field.Size=UDim2.fromOffset(64,26)
     border(field)
     if options.unit then
      local unit=dialog:label(options.unit)
      unit.Position=UDim2.fromOffset(70,0)
      unit.Size=UDim2.new(1,-70,0,26)
     end
    end)
   else
    field=dialog:input(label..suffix,value,function() end)
   end
   field.TextXAlignment=Enum.TextXAlignment.Center
  end
  if trackParent then inside(dialog,numericParent,numericInput) else numericInput() end
  if trackParent then inside(dialog,trackParent,function()
   slider(dialog,value,saveNumber,spec,options.unit,field)
  end) end
  local feedback=dialog:label("")
  feedback.TextColor3=Skin.error
  feedback.Visible=false
  field.FocusLost:Connect(function(_,input)
   if not field.Parent then return end
   local number=tonumber(field.Text)
   if not Data.finite(number) or number<spec.min or number>spec.max or (spec.kind=="integer" and number%1~=0) then
    feedback.Text=string.format("Enter %s from %g to %g%s.",if spec.kind=="integer" then "a whole number" else "a number",spec.min,spec.max,if options.unit then " "..options.unit else "")
    feedback.Visible=true
    field.Text=tostring(value)
    return
   end
   feedback.Visible=false
   saveNumber(number,input)
  end)
 end
end

function Editor:duration(value,spec,save)
 local wholeMinutes=math.floor(value/60)
 local remainingSeconds=value%60
 local cells=columns(self.dialog,2,110)
 inside(self.dialog,cells[1],function()
  local maximum=math.floor((spec.max-remainingSeconds)/60)
  local control=self:help("Minutes","Whole minutes of regulation time. The available range is 0 to "..maximum.." minutes with the current seconds value.",true)
  inside(self.dialog,control,function()
   self:field("Minutes",{kind="integer",min=0,max=maximum},wholeMinutes,function(minutes,input)
    save(minutes*60+remainingSeconds,input)
   end,{compact=true,unit="min"})
  end)
 end)
 inside(self.dialog,cells[2],function()
  local maximum=math.min(59,spec.max-wholeMinutes*60)
  local control=self:help("Seconds","Additional seconds after the whole minutes. The available range is 0 to "..maximum.." seconds with the current minutes value.",true)
  inside(self.dialog,control,function()
   self:field("Seconds",{kind="integer",min=0,max=maximum},remainingSeconds,function(seconds,input)
    save(wholeMinutes*60+seconds,input)
   end,{compact=true,unit="s"})
  end)
 end)
end

function Editor:nameField(label,value,limit,save,optional,compact,height)
 local field=self.dialog:input(label,value,function() end,not compact)
 if compact then
  field.Size=UDim2.new(1,-8,0,height or 28)
  field.TextXAlignment=Enum.TextXAlignment.Left
  field.TextWrapped=height~=nil
  if height then field.TextYAlignment=Enum.TextYAlignment.Top end
  border(field)
  local padding=Instance.new("UIPadding")
  padding.PaddingLeft=UDim.new(0,7)
  padding.PaddingTop=UDim.new(0,if height then 5 else 0)
  padding.Parent=field
 end
 field.FocusLost:Connect(function()
  local nextName=field.Text:match("^%s*(.-)%s*$")
  if #nextName>limit or (nextName=="" and not optional) or nextName:find("%c") then
   field.Text=value or ""
   self.dialog.status.Text="Enter a valid "..label:lower().."."
   return
  end
  if nextName~=(value or "") then value=nextName;save(if nextName~="" then nextName else nil) end
  self.dialog.status.Text=""
 end)
end

function Editor:writeRule(id,value)
 if self.dialog.editingGlobal then
  self.contexts:editDefaults(function(defaults)
   defaults.rules=defaults.rules or {}
   defaults.rules[id]=value
  end)
  return
 end
 self:change(function(_,definition) definition.rules[id]=value end)
end

local function ruleCaption(editor,game,key,value)
 if key:find("ObjectiveGroup",1,true) or key=="raceRoute" or key=="raceFinish" or key=="raceFailureZone" then
  if value=="" then return if key:find("ObjectiveGroup",1,true) then "Any bound objective group" else "Unbound" end
  local target=find(editor:mode().objectiveRequirements,value)
  return target and target.name or "Missing target group"
 end
 if key=="raceCourseInfo" and value=="None" then return "No preloaded course information" end
 if value=="Any" and key~="equipment" then return if key:find("Assets",1,true) then "All destructible assets" else "All tanks" end
 if (key=="duration" or key=="scoreLimit") and value==0 then return "No limit" end
 if type(value)=="boolean" then return if value then "On" else "Off" end
 if type(value)=="number" then
  local unit=if key:match("^bus") then "%" else Sections.units[key]
  return tostring(value)..(if unit then " "..unit else "")
 end
 return Sections.options[value] or editor:caption(value,game)
end

local function weaponChoice(value)
 local family=if value=="CannonOnly" then "Cannon" elseif value=="GatlingOnly" then "Gatling" else nil
 local names={}
 for _,item in Components do
  if item.Type=="Weapon" and (not family or item.Properties.WeaponType==family) then table.insert(names,item.DisplayName) end
 end
 table.sort(names)
 local label=Sections.options[value]
 return if #names>0 then label.." · "..table.concat(names,", ") else label
end

function Editor:weaponPolicy(value,choices,save)
 local dialog=self.dialog
 local cells=columns(dialog,#choices,125)
 for index,choice in choices do
  inside(dialog,cells[index],function()
   local selected=choice==value
   local control=dialog:action((if selected then "●  " else "○  ")..weaponChoice(choice),function()
    if not selected then save(choice) end
   end)
   control.Name="WeaponPolicy_"..choice
   control.TextWrapped=true
   control.TextXAlignment=Enum.TextXAlignment.Left
   control.Size=UDim2.new(1,-4,0,28)
   control.AutomaticSize=Enum.AutomaticSize.Y
   control.BackgroundColor3=if selected then Skin.active else Skin.recess
   border(control,if selected then Skin.gold else Skin.edge)
  end)
 end
end

local targetKinds={raceRoute="Checkpoint",raceFinish="Finish",raceFailureZone="ScoringZone"}
function Editor:targetRule(key,id,value,label,mode,back,compact,redraw)
 local dialog=self.dialog
 local capability=targetKinds[key] or "Destructible"
 local choices={}
 if key=="raceFailureZone" or capability=="Destructible" then table.insert(choices,"") end
 for _,item in mode.objectiveRequirements or {} do
  if item.capability~=capability then continue end
  if key=="raceRoute" and item.cardinality~="Route" and item.cardinality~="Ordered" then continue end
  if key=="raceFinish" and item.cardinality~="One" then continue end
  table.insert(choices,item.id)
 end
 local function caption(choice)
  local item=find(mode.objectiveRequirements,choice)
  if choice=="" then return if capability=="Destructible" then "Any bound objective group" else "No failure zone" end
  return item and item.name or "Missing target group"
 end
 if #choices>0 then
  self:dropdown(label,value,choices,caption,function(choice) self:writeRule(id,choice);(redraw or back)() end,compact)
 else dialog:label(label.." · Choose targets") end
 local current=find(mode.objectiveRequirements,value)
 if not current and capability~="Destructible" then
  compactAction(dialog,"Set up "..label:lower(),function()
   local target=self.contexts:nextId("race_")
   self:change(function(game,definition)
    Config.requirement(game,target,label,capability,if key=="raceRoute" then "Route" elseif key=="raceFinish" then "One" else "Many")
    definition.rules[id]=target
   end)
   self:targets(target,back)
  end)
 elseif current and capability~="Destructible" then
  compactAction(dialog,"Choose markers",function() self:targets(current.id,back) end)
 end
end

function Editor:help(label,text,compact,fullWidth)
 local dialog=self.dialog
 local row=dialog:add(Instance.new("Frame"))
 row.Size=UDim2.new(1,-8,0,26)
 row.AutomaticSize=Enum.AutomaticSize.Y
 row.BackgroundTransparency=1
 row.Parent=dialog.list
 local caption=Instance.new("TextLabel")
 caption.Name="SettingLabel"
 caption.TextWrapped=true
 caption.TextXAlignment=Enum.TextXAlignment.Left
 caption.TextYAlignment=Enum.TextYAlignment.Top
 caption.BackgroundTransparency=1
 caption.TextColor3=Skin.ink
 caption.Font=Skin.font
 caption.TextSize=14
 caption.Text=label
 caption.Parent=row
 local icon=Instance.new("TextButton")
 icon.Name="SettingHelp"
 icon.Size=UDim2.fromOffset(18,18)
 icon.AnchorPoint=Vector2.new(0,0)
 icon.Text="?"
 icon.TextColor3=Skin.gold
 icon.BorderSizePixel=0
 border(icon)
 icon.BackgroundColor3=Skin.olive
 icon.Selectable=true
 icon.Parent=row
 local function show(pin)
  local tip=dialog.ruleHelp
  if not tip then
   tip=Instance.new("TextLabel")
   tip.Name="GameRuleHelp"
   tip.ZIndex=100
   tip.Size=UDim2.new(1,-24,0,0)
   border(tip,Skin.gold)
   tip.AutomaticSize=Enum.AutomaticSize.Y
   tip.Position=UDim2.fromOffset(12,36)
   tip.BackgroundColor3=Skin.recess
   tip.TextColor3=Skin.ink
   tip.TextWrapped=true
   tip.TextXAlignment=Enum.TextXAlignment.Left
   tip.Font=Skin.font
   tip.TextSize=15
   local padding=Instance.new("UIPadding")
   padding.PaddingLeft=UDim.new(0,8)
   padding.PaddingRight=UDim.new(0,8)
   padding.PaddingTop=UDim.new(0,6)
   padding.PaddingBottom=UDim.new(0,6)
   padding.Parent=tip
   tip.Parent=dialog.panel
   dialog.ruleHelp=tip
  end
  if pin and tip.Visible and dialog.ruleHelpPinned==icon then
   dialog.ruleHelpPinned=nil
   tip.Visible=false
   return
  end
  if pin then dialog.ruleHelpPinned=icon end
  local panel=dialog.panel
  local width=math.max(100,math.min(420,panel.AbsoluteSize.X-24))
  local height=TextService:GetTextSize(text,tip.TextSize,tip.Font,Vector2.new(width-16,4096)).Y+12
  local relative=icon.AbsolutePosition-panel.AbsolutePosition
  local x=math.clamp(relative.X,8,math.max(8,panel.AbsoluteSize.X-width-8))
  local y=relative.Y+icon.AbsoluteSize.Y+4
  if y+height>panel.AbsoluteSize.Y-8 then y=relative.Y-height-4 end
  tip.Size=UDim2.fromOffset(width,0)
  tip.Position=UDim2.fromOffset(x,math.clamp(y,8,math.max(8,panel.AbsoluteSize.Y-height-8)))
  tip.Text=text
  tip.Visible=true
 end
 icon.MouseEnter:Connect(function() if not dialog.ruleHelpPinned then show(false) end end)
 icon.MouseLeave:Connect(function()
  if dialog.ruleHelp and not dialog.ruleHelpPinned then dialog.ruleHelp.Visible=false end
 end)
 icon.Activated:Connect(function() show(true) end)
 icon.Destroying:Connect(function()
  if dialog.ruleHelpPinned==icon then dialog.ruleHelpPinned=nil end
  if dialog.ruleHelp and not dialog.ruleHelpPinned then dialog.ruleHelp.Visible=false end
 end)
 local body
 if compact then
  body=Instance.new("Frame")
  body.BackgroundTransparency=1
  body.AutomaticSize=Enum.AutomaticSize.Y
  body.Parent=row
  local layout=Instance.new("UIListLayout")
  layout.Padding=UDim.new(0,2)
  layout.SortOrder=Enum.SortOrder.LayoutOrder
  layout.Parent=body
 end
 local textWidth=math.ceil(TextService:GetTextSize(label,caption.TextSize,caption.Font,Vector2.new(4096,4096)).X)+2
 local function fit()
  local width=row.AbsoluteSize.X
  if width<=0 then width=dialog.list.AbsoluteSize.X-8 end
  local labelColumn=if dialog.ruleDetailActions then math.clamp(width*.3,142,226) else math.clamp(width*.39,142,355)
  local split=compact and not fullWidth and width>=285
  if split then width=labelColumn end
  local captionWidth=math.min(textWidth,math.max(1,width-28))
  local measured=TextService:GetTextSize(label,caption.TextSize,caption.Font,Vector2.new(captionWidth,4096))
  local height=math.max(24,math.ceil(measured.Y)+3)
  caption.Size=UDim2.fromOffset(captionWidth,height)
  caption.Position=UDim2.fromOffset(0,3)
  icon.Position=UDim2.fromOffset(captionWidth+4,3)
  if body then
   body.Size=if split then UDim2.new(1,-labelColumn,0,0) else UDim2.fromScale(1,0)
   body.Position=if split then UDim2.fromOffset(labelColumn,0) else UDim2.fromOffset(0,height+5)
  end
 end
 row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
 fit()
 return body
end

function Editor:settings(page)
 local dialog=self.dialog
 local game=self:active()
 local global=self.contexts:global()
 local viewKey=(global.gameplay.sourceIdentity or global.id).."/"..game.id
 local view=self.settingsViews[viewKey]
 if not view then
  view={expanded={},query="",only=false}
  self.settingsViews[viewKey]=view
 end
 local redraw,filter
 inside(dialog,dialog.ruleToolbar,function()
 local search=dialog:input("Search settings",view.query,function(query)
  view.query=query
  view.searchExpanded={}
  if redraw then redraw() end
 end,false)
 search.Position=UDim2.fromOffset(0,0)
 search.Size=UDim2.new(.64,-4,0,30)
 border(search)
 search.Name="GameRuleSearch"
 filter=dialog:action("Modified only",function()
  view.only=not view.only
  redraw()
 end)
 filter.Name="GameRuleModified"
 filter.Position=UDim2.new(.64,4,0,0)
 filter.Size=UDim2.new(.36,-4,0,30)
 filter.TextTruncate=Enum.TextTruncate.AtEnd
 border(filter)
 for index,caption in {"Expand all","Collapse all"} do
  local control=dialog:action(caption,function()
   for _,section in Sections.list do
    if section.tab==page or view.query:match("%S") then view.expanded[section.name]=index==1 end
   end
   if page=="Objectives" and not dialog.editingGlobal then
    for _,goal in self:mode().goals or {} do view.expanded["objective:"..goal.id]=index==1 end
   end
   view.searchExpanded=view.searchExpanded or {}
   for name,category in structuredTabs do if category==page then view.expanded[name]=index==1 end end
   if view.query:match("%S") then
    for _,section in Sections.list do view.searchExpanded[section.name]=index==1 end
    for name in structuredTabs do view.searchExpanded[name]=index==1 end
   end
   redraw()
  end)
  local width=if dialog.editingGlobal then .25 else .18
  control.Size=UDim2.new(width,-4,0,26)
  control.Position=UDim2.new((index-1)*width,0,0,34)
 end
 if not dialog.editingGlobal then
  for index,caption in {"Undo","Redo"} do
   local control=dialog:action(caption,function()
    self.owner:history(index==2)
    redraw()
   end)
   control.Position=UDim2.new(.36+(index-1)*.14,0,0,34)
   control.Size=UDim2.new(.14,-4,0,26)
  end
 end
 local status=if dialog.editingGlobal then dialog:action("Back to World Settings",function() self:globalProfile() end)
  else dialog:action("Setup checklist",function() self:page("Readiness") end)
 local left=if dialog.editingGlobal then .5 else .64
 status.Position=UDim2.new(left,0,0,34)
 status.Size=UDim2.new(1-left,0,0,26)
 status.TextTruncate=Enum.TextTruncate.AtEnd
 dialog.ruleReadiness=status
 end)
 if not dialog.editingGlobal then
  inside(dialog,dialog.panel,function()
   dialog.ruleReset=dialog:action("↶  Reset category",function(control)
    if not control.Active then return end
    self:change(function(_,definition)
     for _,section in Sections.list do
      if section.tab~=page then continue end
      for _,scope in if section.scoped then Sections.scopes else {""} do
       for _,key in Sections.keys(section,scope) do definition.rules[key..scope]=nil end
      end
     end
    end)
    redraw()
   end)
   dialog.ruleReset.Position=UDim2.new(1,-236,1,-33)
   dialog.ruleReset.Size=UDim2.fromOffset(132,28)
   border(dialog.ruleReset)
  end)
 end
 local content=container(dialog)
 local scroll=dialog.list
 local redrawRevision=0
 redraw=function()
  if not content.Parent then return end
  local position=scroll.CanvasPosition
  redrawRevision+=1
  local revision=redrawRevision
  if not dialog.editingGlobal then
   self:refresh(self.owner:selected())
   local issues=#self.readiness.missing+#self.readiness.invalid
   dialog.ruleReadiness.Text=if issues==0 then "Setup checklist · Ready" else "Setup checklist · "..issues.." to review"
  end
  for _,child in content:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
  local current=self:active()
  local mode=self:mode()
  local values,localRules,globals=Sections.values(self.schema.rules,current,if dialog.editingGlobal then nil else self.contexts.defaults)
  local hasTeams,hasIndividual,solo=false,false,true
  for _,format in mode.formats do
   if type(format)~="table" or #format.teamSizes>0 then hasTeams=true;solo=false
   else hasIndividual=true;solo=solo and format.maxPlayers==1 end
  end
  local counts={}
  for _,section in Sections.list do
   local entry=counts[section.tab] or {modified=0,invalid=false}
   counts[section.tab]=entry
   for _,scope in if section.scoped then Sections.scopes else {""} do
    for _,key in Sections.keys(section,scope) do
     if localRules[key..scope]~=nil then entry.modified+=1 end
     if Sections.issue(key,values,hasIndividual,solo) then entry.invalid=true end
    end
   end
  end
  local total=0
  for _,entry in counts do total+=entry.modified end
  if dialog.ruleReset then
   dialog.ruleReset.Text="↶  Reset category"
   dialog.ruleReset.Active=(counts[page] and counts[page].modified>0) or false
   dialog.ruleReset.TextColor3=if dialog.ruleReset.Active then Skin.gold else Skin.muted
  end
  dialog.ruleCount.Text=total.." modified"
  filter.Text=(if view.only then "✓  " else "□  ").."Modified only ("..total..")"
  filter.BackgroundColor3=if view.only then Skin.active else Skin.recess
  for _,category in tabs do
   local tab=dialog.ruleNav:FindFirstChild(category)
   local count=counts[category]
   if tab and count then
    tab.Text=category..(if count.modified>0 then " ("..count.modified..")" else "")..(if count.invalid then " !" else "")
   end
  end
  local query=view.query:lower():match("^%s*(.-)%s*$")
  local searching=query~=""
  local function teamName(scope)
   if scope=="" then return if hasTeams then "All teams" else "All participants" end
   return Config.teamName(current,if scope=="TeamA" then "alpha" else "bravo")
  end
  local function matches(text) return text:lower():find(query,1,true)~=nil end
  local function isApplicable(key,scope)
   return Sections.applicable(key,scope,values,not hasTeams,solo)
  end
  local function rowLabel(key,id)
   return Sections.labels[key] or self.schema.rules[id].label
  end
  inside(dialog,content,function()
   local shown=0
   local function structuredSection(name,defaultOpen,render,id)
    id=id or name
    shown+=1
    local expansion=if searching then (view.searchExpanded or {}) else view.expanded
    if searching then view.searchExpanded=expansion end
    local expanded=expansion[id]
    if expanded==nil then expanded=searching or defaultOpen end
    local card=sectionCard(dialog)
    inside(dialog,card,function()
     local heading=dialog:action((if expanded then "▾ " else "▸ ")..name,function()
      expansion[id]=not expanded
      redraw()
     end)
     heading.TextXAlignment=Enum.TextXAlignment.Left
     heading.BackgroundColor3=Skin.olive
     heading.TextColor3=Skin.gold
     heading.TextWrapped=true
     heading.AutomaticSize=Enum.AutomaticSize.Y
     if expanded then render() end
    end)
   end
   local definition=current.definition or {}
   local function relevant(category,terms,modified)
    return (not view.only or modified) and (if searching then matches(terms) else page==category)
   end
   if not dialog.editingGlobal and relevant("Match","competition formats participants roster team capacity 1v1 2v2 3v3 solo",definition.formats~=nil or next(current.teamNames or {})~=nil) then
    structuredSection("Competition formats and teams",true,function() self:format(redraw) end)
   end
   if not dialog.editingGlobal and relevant("Controls","autonomous opponents tank class packages BW programs minimum human players fill seats",current.autonomous~=nil) then
    structuredSection("Autonomous Opponents",true,function() self:autonomous(redraw) end)
   end
   local lanes={}
   for _,section in Sections.list do
    if section.tab~=page and not searching then continue end
    local scopes=if section.scoped then Sections.scopes else {""}
    local rows,context,matchedKeys={},{},{}
    local matrix=section.matrix and (hasTeams or searching or view.only or view.dormant)
    local active,dormant=0,0
    for _,candidate in scopes do
     for _,key in Sections.keys(section,candidate) do
      local id=key..candidate
      local spec=self.schema.rules[id]
      if not spec then continue end
      local explicit=localRules[id]~=nil
      local applicable=isApplicable(key,candidate)
      local issue=Sections.issue(key,values,hasIndividual,solo)
      if explicit then
       if applicable then active+=1 else dormant+=1 end
      end
      local label=rowLabel(key,id)
      local matching=not searching or matches(label) or matches(section.name) or matches(Sections.help[key]) or matches(Sections.keywords[key] or "") or (candidate~="" and matches(teamName(candidate)))
      local selected=matrix or candidate==""
      local visible=applicable or issue or key=="spawnProtection" or (explicit and (view.only or searching or view.dormant))
      if selected then
       local row={key=key,id=id,spec=spec,label=label,scope=candidate,active=applicable,explicit=explicit,issue=issue}
       context[id]=row
       if matching and visible and (not view.only or explicit) then
        rows[id]=row
        matchedKeys[key]=true
       end
      end
     end
    end
    if searching and not next(rows) then continue end
    if view.only and active+dormant==0 then continue end
    if not searching and not view.only and section.tab=="Objectives" and section.name~="Race course"
     and not values.raceEnabled and active+dormant==0 then continue end
    shown+=1
    local expanded=view.expanded[section.name]
    if searching then
     local state=view.searchExpanded and view.searchExpanded[section.name]
     expanded=state~=false
    end
    if expanded==nil then expanded=section.open==true or view.only end
    local counts=string.format("%d active override%s",active,if active==1 then "" else "s")
    if dormant>0 then counts..=" · "..dormant.." dormant" end
    local card
    if section.lane and not searching and not view.only then
     local group=lanes[section.lane]
     if not group then
      group=columns(dialog,2,390)
      lanes[section.lane]=group
     end
     inside(dialog,group[section.column],function() card=sectionCard(dialog) end)
    else card=sectionCard(dialog) end
    inside(dialog,card,function()
     local header=dialog:action((if expanded then "▾ " else "▸ ")..section.name.." · "..counts,function()
      if searching then
       view.searchExpanded=view.searchExpanded or {}
       view.searchExpanded[section.name]=not expanded
      else view.expanded[section.name]=not expanded end
      redraw()
     end)
     header.TextWrapped=true
     header.TextXAlignment=Enum.TextXAlignment.Left
     header.Size=UDim2.new(1,-8,0,27)
     header.AutomaticSize=Enum.AutomaticSize.Y
     header.BackgroundColor3=Skin.olive
     header.TextColor3=Skin.gold
     if not expanded then return end
     if section.name=="Scoring events" then
      local heading=self:help("Scoring event","Point awards and friendly destruction penalties use the current destruction-scoring objective.",true)
      inside(dialog,heading,function() dialog:label("Points").TextColor3=Skin.gold end)
     elseif section.name=="Bus limits" then
      dialog:label("0% blocks allocation. 100% adds no Arena cap. The scanner cap applies to all scanners combined.").TextColor3=Skin.muted
     elseif section.name=="Projectile targeting" or section.name=="Collision targeting" then
      dialog:label("Team scope applies to the tank causing the damage.").TextColor3=Skin.muted
     elseif section.name=="Environmental targeting" then
      dialog:label("Team scope applies to the tank taking the damage.").TextColor3=Skin.muted
     end
     if dormant>0 and not searching and not view.only then
      self:valueRow("Show dormant overrides","Displays saved overrides for inactive rules so they can be reviewed or reset.",
       {kind="boolean"},view.dormant==true,function(enabled) view.dormant=enabled;redraw() end)
     end
     local function renderRow(row,caption)
      local key,id=row.key,row.id
      local label=row.label
      if row.scope~="" then label=label.." · "..teamName(row.scope) end
      local rowValue=values[id]
      local inherited=if globals[id]~=nil then "Inherited from Global" else "Runtime default"
      local origin=if row.explicit then (if dialog.editingGlobal then "Global default" else "Game override") else inherited
      local fallback
      if row.scope~="" and key~="turretTeamOverride" and (rowValue=="Default" or rowValue==""
       or (key:match("^turret") and not values["turretTeamOverride"..row.scope])) then
       fallback="Shared: "..ruleCaption(self,current,key,Sections.effective(key,row.scope,values))
      end
      local controls=self:help(caption or label,Sections.helpText(key,row.spec,row.scope,dialog.editingGlobal),true,key=="equipment")
      inside(dialog,controls,function()
       if row.active then
        local function write(value,input)
         dialog.status.Text=""
         if id=="raceEnabled" and not dialog.editingGlobal then self:change(function(draft) Config.enableRace(draft,value,self.contexts.defaults) end)
         else self:writeRule(id,value) end
         -- A numeric commit can be triggered by pressing another control. Leave
         -- that control in place through release so the intended click completes.
         local pointer=input and (input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch)
         if pointer and input.UserInputState~=Enum.UserInputState.End and input.UserInputState~=Enum.UserInputState.Cancel then
          local changed
          changed=input:GetPropertyChangedSignal("UserInputState"):Connect(function()
           if input.UserInputState==Enum.UserInputState.End or input.UserInputState==Enum.UserInputState.Cancel then
            changed:Disconnect()
            task.delay(0,redraw)
           end
          end)
         else task.delay(0,redraw) end
        end
        if row.spec.kind=="id" and dialog.editingGlobal then
         dialog:label((if rowValue=="" then "No shared target." else "Shared binding "..rowValue..".").." Bind targets in each game.")
        elseif row.spec.kind=="id" then
         self:targetRule(key,id,rowValue,label,mode,function() self:page(page) end,true,redraw)
        elseif id=="duration" then
         self:duration(rowValue,row.spec,write)
        elseif key=="equipment" then
         self:weaponPolicy(rowValue,row.spec.values,write)
        else
         self:field(label,row.spec,rowValue,write,{
          id=id,
          unit=Sections.unit(key),slider=Sections.control(key,row.spec)=="Slider and number",compact=true,
          caption=function(value) return ruleCaption(self,current,key,value) end,
         })
        end
       elseif key=="spawnProtection" then
        controls.Parent:FindFirstChild("SettingLabel").TextColor3=Skin.muted
        dialog:label(ruleCaption(self,current,key,rowValue).." · First deployment only").TextColor3=Skin.muted
        origin..=" · Editing disabled while respawn is off"
       else
        dialog:label(ruleCaption(self,current,key,rowValue)).TextColor3=Skin.muted
        origin..=" · Dormant"
       end
       if row.explicit then
        local reset=dialog:action("↶  "..origin,function()
         self:writeRule(id,nil)
         redraw()
        end)
        reset.Name="Reset_"..id
        reset.TextColor3=Skin.gold
        reset.BackgroundTransparency=1
        reset.TextSize=12
        reset.Size=UDim2.new(1,-8,0,22)
        reset.AutomaticSize=Enum.AutomaticSize.Y
        reset.TextWrapped=true
        reset.TextXAlignment=Enum.TextXAlignment.Left
       else
        local hint=dialog:label(origin)
        hint.Size=UDim2.new(1,-8,0,17)
        hint.TextSize=12
        hint.TextColor3=Skin.muted
       end
       if fallback then dialog:label(fallback).TextColor3=Skin.muted end
       if row.issue then dialog:label(row.issue).TextColor3=Skin.error end
      end)
     end

     if matrix then
      -- Retain the other active cells in a matching matrix so that shared
      -- values and team overrides can still be compared while filtering.
      if section.tab=="Controls" and not searching and not view.only then
       matchedKeys.turretLevelMinimum=true
       matchedKeys.turretOverrideMaximum=true
       matchedKeys.turretMaximumElevation=true
      end
      for _,candidate in scopes do
       local scopeRows={}
       for _,key in Sections.keys(section,candidate) do
        local row=context[key..candidate]
        if row and matchedKeys[key] and (row.active or rows[row.id] or hasTeams or candidate=="") then
         table.insert(scopeRows,row)
        end
       end
       if #scopeRows==0 then continue end
       local group=container(dialog)
       group.BackgroundColor3=Skin.recess
       group.BackgroundTransparency=0
       border(group)
       local padding=Instance.new("UIPadding")
       padding.PaddingLeft=UDim.new(0,6)
       padding.PaddingTop=UDim.new(0,3)
       padding.PaddingBottom=UDim.new(0,3)
       padding.Parent=group
       inside(dialog,group,function()
        local heading=dialog:label(teamName(candidate))
        heading.TextColor3=Skin.gold
        heading.Size=UDim2.new(1,-8,0,20)
        local cells=columns(dialog,#scopeRows,145)
        for index,row in scopeRows do
         inside(dialog,cells[index],function() renderRow(row,Sections.matrixLabels[row.key] or row.label) end)
        end
       end)
      end
     else
      local rendered={}
      for _,key in section.ids do
       if rendered[key] then continue end
       local pair
       for _,candidate in section.pairs or {} do if candidate[1]==key then pair=candidate;break end end
       if pair and (matchedKeys[pair[1]] or matchedKeys[pair[2]]) then
        local cells=columns(dialog,#pair,225)
        for index,component in pair do
         local row=context[component]
         inside(dialog,cells[index],function() renderRow(row) end)
         rendered[component]=true
        end
       elseif rows[key] then
        renderRow(rows[key])
       end
      end
     end
    end)
   end
   if not dialog.editingGlobal then
    if relevant("Match","game details description instructions thumbnail",definition.description~=nil or definition.instructions~=nil or definition.thumbnail~=nil) then
     compactAction(dialog,"Game details",function() self:gameDetails() end)
     shown+=1
    end
    if not searching and relevant("Objectives","",definition.goals~=nil or definition.goalComposition~=nil or definition.goalOutcome~=nil) then
     structuredSection("Authored objectives",true,function() self:goals(structuredSection,redraw,function()
      view.query="";view.only=false;view.expanded["Objective victory"]=true
      self:page("Scoring")
     end) end)
    elseif searching then
     for _,goal in mode.goals or {} do
      local spec=self.schema.goalHandlers[goal.kind]
      if not spec then continue end
      local terms=goal.name.." "..spec.name.." "..(goal.description or "")
      for key,parameter in spec.parameters do
       terms..=" "..(parameter.label or "").." "..Sections.objectiveHelp(goal.kind,key,parameter)
      end
      if matches(terms) then
       dialog:action("Objectives · "..goal.name,function() self:goal(goal.id,true) end)
       shown+=1
      end
     end
     if relevant("Objectives","goals objectives victory defeat targets checkpoints occupancy destruction",definition.goals~=nil) then
      dialog:action("Authored objectives",function()
       view.query="";self:page("Objectives")
      end)
      shown+=1
     end
    end
    if relevant("Scoring","victory conditions objective composition outcome completion",definition.goalComposition~=nil or definition.goalOutcome~=nil) then
     structuredSection("Objective victory",true,function() self:victory(mode) end)
    end
    if relevant("Scoring","competitive record metric leaderboard personal bests highest score fastest completion",definition.competitiveRecords~=nil) then
     structuredSection("Competitive records",false,function() self:records() end)
    end
   end
   if shown==0 and (searching or view.only) then dialog:label(if searching then "No matching settings." else "No overridden settings in this category.") end
  end)
  scroll.CanvasPosition=position
  task.defer(function()
   if content.Parent==scroll and redrawRevision==revision then scroll.CanvasPosition=position end
  end)
 end
 redraw()
end

local function opponentDraft(game)
 game.autonomous=game.autonomous or {enabled=false,fill=true,minHumans=1,policy="Stock",classes={},packages={},programs={}}
 return game.autonomous
end

function Editor:autonomous(redraw)
 local current=self:active().autonomous or opponentDraft({})
 local function write(key,value)
  self:change(function(game) opponentDraft(game)[key]=value end)
  redraw()
 end
 local function row(label,help,spec,key,options)
  self:valueRow(label,help,spec,current[key],function(value) write(key,value) end,options)
 end
 local boolean={kind="boolean"}
 row("Enable autonomous opponents","Apply this game's autonomous opponent settings.",boolean,"enabled")
 if not current.enabled then return end
 row("Fill unoccupied seats","Fill available team seats or reach the selected No Teams format's maximum.",boolean,"fill")
 row("Minimum human players","Require this many human players before starting the match.",{kind="integer",min=1,max=12},"minHumans")
 if not current.fill then return end
 row("Tank class policy","Fixed uses one class. Minimum and Maximum match the lowest or highest human tank class. Random draws from eligible classes. Random tanks uses stock Boomer and Rattler tanks. Other class policies use stock builds when no packages are selected.",{kind="enum",values=Opponents.policies},"policy",{caption=function(value) return Opponents.labels[value] end})
 local classOptions={kind="enum",values={"",table.unpack(Classes.Order)}}
 local caption={caption=function(value) return if value=="" then "Choose a class" else value end}
 local function classRow(label,help,key)
  self:valueRow(label,help,classOptions,current[key] or (if key=="class" and Opponents.usesStock(current) then "Bunny" else ""),function(value) write(key,if value=="" then nil else value) end,caption)
 end
 if current.policy=="Fixed" then
  classRow("Fixed class","Use this class for every autonomous opponent.","class")
 elseif current.policy=="Random" then
  for _,class in Classes.Order do
   self:valueRow(class,"Include this class in the random selection.",boolean,table.find(current.classes,class)~=nil,function(enabled)
    local selected=Data.copy(current.classes)
    if enabled then table.insert(selected,class) else table.remove(selected,table.find(selected,class)) end
    write("classes",selected)
   end)
  end
 elseif current.policy~="Stock" then
  classRow("Fallback class","Use this class when none of the human tanks has a recognized class.","fallback")
 end
 for _,choice in {{"packages","tank packages"},{"programs","BW programs"}} do
  if choice[1]=="packages" and current.policy=="Stock" then continue end
  self:setting(choice[2],if choice[1]=="packages" then "Optional. With no packages selected, stock tanks are used for the chosen classes." else "Choose the BW programs that drive the tanks. Configurations and programs are frozen when you publish.",function()
   compactAction(self.dialog,"Choose "..choice[2].." · "..#current[choice[1]].." selected",function() self:opponentPicker(choice[1]) end)
  end)
 end
end

function Editor:opponentPicker(key)
 local dialog=self.dialog
 local packages=key=="packages"
 local title=if packages then "CHOOSE TANK PACKAGES" else "CHOOSE BW PROGRAMS"
 local function back() self:page("Controls") end
 self:detail(title,back,"Game Rules")
 local draft=self:active().autonomous
 local usesStock=Opponents.usesStock(draft)
 dialog:send("ArenaAutonomousLibrary",{packages=if packages or usesStock then nil else draft.packages,
  stockRules=if not packages and usesStock then self:mode().rules else nil,classes=Opponents.classes(draft)},function(library)
  local function render(scroll)
   self:detail(title,back,"Game Rules")
   local current=self:active().autonomous
   local allowed=Opponents.classes(current)
   local present={}
   local function toggle(id)
    self:change(function(game)
     local selections=game.autonomous[key]
     local index=table.find(selections,id)
     if index then table.remove(selections,index)
     elseif #selections<64 then
      if packages and game.autonomous.policy=="Fixed" and not game.autonomous.class then game.autonomous.class="Bunny" end
      table.insert(selections,id)
     end
    end)
    render(dialog.list.CanvasPosition)
   end
   dialog:label(if packages then "Choose saved builds or packages containing owned tanks for every eligible class."
    elseif Opponents.usesStock(current) then "Choose programs compatible with the stock tanks. No tank package is required. Each opponent draws independently."
    else "Choose programs compatible with your selected packages. Each opponent draws independently.")
   if packages and #library[key]==0 then dialog:label("No packages saved. In Motor Pool, save a deployable build or create a package containing tanks.") end
   for _,item in library[key] do
    local selected=table.find(current[key],item.id)~=nil
    present[item.id]=true
    local matching=false
    for _,class in item.classes or (if item.class then {item.class} else {}) do
     if table.find(allowed,class) then matching=true;break end
    end
    local label=item.name..(if item.collection then " · Package"..(if #(item.classes or {})>0 then " · "..table.concat(item.classes,", ") else "") elseif item.class then " · "..item.class else "")
    if packages and not selected and not matching then
     dialog:label(label..(if item.collection and #(item.classes or {})==0 then " · No available tanks in this package" else " · Choose a matching tank class in Controls"))
    elseif not packages and item.compatible==false and not selected then
     dialog:label(label.." · "..item.reason)
    else
     dialog:add(Controls.selectionRow(dialog.list,(if selected then "Remove · " else "Add · ")..label,selected,function()
      if not dialog.busy then toggle(item.id) end
     end))
    end
    if not packages then
     compactAction(dialog,"Inspect "..item.name,function()
      local position=dialog.list.CanvasPosition
      dialog:send("ArenaAutonomousLibrary",{program=item.id},function(result)
       self:detail(result.program.name,function() render(position) end,"BW programs")
       dialog:label(result.program.source)
      end)
     end)
    end
   end
   for _,id in current[key] do
    if not present[id] then compactAction(dialog,"Remove unavailable selection",function() toggle(id) end) end
   end
   if scroll then task.defer(function()
    if dialog.title.Text==title then dialog.list.CanvasPosition=scroll end
   end) end
  end
  render()
 end)
end

function Editor:format(redraw)
 local dialog=self.dialog
 local mode=self:mode()
 local limits=self.schema.formatLimits
 local presets={"one_vs_one","two_vs_two","three_vs_three"}
 local ids=Formats.ids(mode.formats)
 local options=table.clone(presets)
 local hasTeams=false
 local alpha,bravo,minimum,maximum=1,1,1,2
 for _,entry in mode.formats do
  local id=Formats.id(entry)
  if not table.find(presets,id) then table.insert(options,id) end
  local shape=Formats.resolve(entry,self.schema)
  if shape.maxPlayers then minimum,maximum=shape.minPlayers,shape.maxPlayers
  else
   hasTeams=true
   if type(entry)=="table" then alpha,bravo=shape.teams.alpha,shape.teams.bravo end
  end
 end
 local teamsPanel,racersPanel
 local function commit(entries,enableRace)
  dialog.status.Text=""
  self:change(function(game,definition)
   definition.formats=entries
   if enableRace and not mode.rules.raceEnabled then Config.enableRace(game,true,self.contexts.defaults) end
  end)
  redraw()
 end
 local formats=self:help("Supported formats","Each enabled format is selectable in the published game and checked against its available starts. For a race without teams, open Individual racing (no teams) and choose Use No Teams only.",true)
 inside(dialog,formats,function()
  local cells=columns(dialog,3,67)
  for index,id in options do
   local cell=cells[(index-1)%3+1]
   local at=table.find(ids,id)
   inside(dialog,cell,function()
    local button=dialog:action((if at then "✓  " else "□  ")..Formats.label(id),function()
     if at and #ids==1 then
      if hasTeams then
       teamsPanel.Visible=false
       racersPanel.Visible=true
       dialog.status.Text="To replace the last team format, choose Use No Teams only."
      else
       dialog.status.Text="Enable another format before removing this one."
      end
      return
     end
     local entries=Data.copy(mode.formats)
     if at then table.remove(entries,at) else table.insert(entries,id) end
     commit(entries)
    end)
    button.Name="Format_"..id
    button.Size=UDim2.new(1,0,0,27)
    button.BackgroundColor3=if at then Skin.active else Skin.recess
    border(button)
   end)
  end
 end)
 local function capacity(label,value,limit,write,helpText)
  self:valueRow(label,helpText.." Range 1 to "..limit.." players.",{kind="integer",min=1,max=limit},value,write)
 end
 local function add(entry,noTeamsOnly)
  local ok,reason=pcall(Formats.resolve,entry,self.schema)
  if not ok then dialog.status.Text=tostring(reason):gsub("^.-:%d+:%s*","");return end
  if noTeamsOnly then commit({entry},true);return end
  if table.find(ids,Formats.id(entry)) then return end
  local entries=Data.copy(mode.formats)
  if #entry.teamSizes==0 then
   for index=#entries,1,-1 do
    local existing=entries[index]
    if type(existing)=="table" and #existing.teamSizes==0 then table.remove(entries,index) end
   end
  end
  table.insert(entries,entry)
  commit(entries)
 end
 local editorButtons=columns(dialog,2,160)
 inside(dialog,editorButtons[1],function()
  compactAction(dialog,"Custom team sizes…",function()
   teamsPanel.Visible=not teamsPanel.Visible
   racersPanel.Visible=false
  end)
 end)
 inside(dialog,editorButtons[2],function()
  compactAction(dialog,"Individual racing (no teams)…",function()
   racersPanel.Visible=not racersPanel.Visible
   teamsPanel.Visible=false
  end).TextWrapped=true
 end)
 teamsPanel=sectionCard(dialog)
 teamsPanel.Visible=false
 inside(dialog,teamsPanel,function()
  local heading=dialog:label("Team capacity")
  heading.TextColor3=Skin.gold
  capacity(Config.teamName(self:active(),"alpha"),alpha,limits.perTeam,function(n) alpha=n end,
   "Sets the number of players in the first team for the new custom format.")
  capacity(Config.teamName(self:active(),"bravo"),bravo,limits.perTeam,function(n) bravo=n end,
   "Sets the number of players in the second team for the new custom format.")
  compactAction(dialog,"Add custom teams",function() add({teamSizes={alpha,bravo}}) end)
 end)
 racersPanel=sectionCard(dialog)
 racersPanel.Visible=false
 inside(dialog,racersPanel,function()
  local cells=columns(dialog,2,145)
  inside(dialog,cells[1],function()
   capacity("Minimum racers",minimum,limits.individual,function(n) minimum=n end,
    "Sets the fewest racers required to start this individual format.")
  end)
  inside(dialog,cells[2],function()
   capacity("Maximum racers",maximum,limits.individual,function(n) maximum=n end,
    "Sets the most racers allowed in this individual format. It must be at least the minimum.")
  end)
  local function individual(noTeamsOnly)
   add({teamSizes={},minPlayers=minimum,maxPlayers=maximum},noTeamsOnly)
  end
  compactAction(dialog,"Add individual racing",function() individual(false) end)
  if hasTeams then
   compactAction(dialog,"Use No Teams only",function() individual(true) end)
  end
 end)
 if hasTeams then
  local cells=columns(dialog,2,180)
  for index,team in {"alpha","bravo"} do
   inside(dialog,cells[index],function()
    local name=if index==1 then "Team A name" else "Team B name"
    local controls=self:help(name,"Names the team in spawn diagnostics, the match HUD and published game. Blank uses the standard team name.",true)
    inside(dialog,controls,function()
     self:nameField(name,Config.teamName(self:active(),team),40,function(value)
      self:change(function(game) game.teamNames=game.teamNames or {};game.teamNames[team]=value end)
     end,true,true)
    end)
   end)
  end
 end
end

function Editor:thumbnailField(helpText,current,save)
 local dialog=self.dialog
 self:setting("Roblox thumbnail asset ID",helpText,function()
  local thumbnail=dialog:input("Roblox thumbnail asset ID",current,function() end,false)
  border(thumbnail)
  thumbnail.FocusLost:Connect(function()
   local value=thumbnail.Text:match("^%s*(.-)%s*$")
   local id=if value~="" then value else nil
   if not pcall(Data.asset,id) then
    thumbnail.Text=current or ""
    dialog.status.Text="Enter a numeric thumbnail asset ID up to 20 digits."
    return
   end
   save(id)
   current=id
   dialog.status.Text=""
  end)
 end)
end

function Editor:globalProfile()
 local dialog=self.dialog
 local policy=(self.contexts.defaults or {}).world or {}
 local world=self.contexts:global()
 self:detail("WORLD SETTINGS / GLOBAL")
 local function setPolicy(key,value)
  self.contexts:editDefaults(function(defaults)
   defaults.world=defaults.world or {}
   defaults.world[key]=value
  end)
 end
 section(dialog,"World identity",function()
  self:setting("World name","Identifies the shared world in My Worlds and published game listings.",function()
   self:nameField("World name",world.name,100,function(value)
    self.owner:perform(function() world.name=value;self.owner.view.name.Text=value end,"World name updated.")
   end,false,true)
  end)
  self:setting("World description","Describes the setting shared by all games in this world.",function()
   self:nameField("Describe the world…",world.description,1000,function(value)
    self.owner:perform(function() world.description=value or "" end,"World description updated.")
   end,true,true,54)
  end)
  self:thumbnailField("Supplies the default thumbnail for game publications that have no game-specific thumbnail.",policy.thumbnail,function(id)
   if id~=policy.thumbnail then policy=table.clone(policy);policy.thumbnail=id;setPolicy("thumbnail",id) end
  end)
 end)
 section(dialog,"Publication eligibility",function()
  self:valueRow("Allow private competition","Allows participants to start a private competition using this world or a game published with this policy.",
   {kind="boolean"},policy.privateCompetition~=false,function(value) setPolicy("privateCompetition",value) end)
  self:valueRow("Allow official catalog publication","Allows eligible games to publish new official versions. Existing pinned versions retain their original policy.",
   {kind="boolean"},policy.officialCatalog~=false,function(value) setPolicy("officialCatalog",value) end)
 end)
 compactAction(dialog,"Inherited rule defaults",function()
  if self.schema then self:page("Match")
  else dialog:send("ArenaGameAuthoringSchema",{},function(response) self.schema=response.schema;self:page("Match") end) end
 end)
end

function Editor:gameDetails()
 local dialog=self.dialog
 local mode=self:mode()
 self:detail("GAME DETAILS",function() self:page("Match") end)
 local function write(key,value)
  self:change(function(_,definition) definition[key]=value end)
 end
 section(dialog,"Player-facing details",function()
  self:setting("Game description","Describes the published game in selection and in the match interface.",function()
   self:nameField("Describe the game…",mode.description,1000,function(value) write("description",value) end,true,true,54)
  end)
  self:setting("Player instructions","Provides match-specific directions to participants.",function()
   self:nameField("Describe how to play…",mode.instructions,5000,function(value) write("instructions",value) end,true,true,54)
  end)
  self:thumbnailField("Overrides the Global thumbnail shown for this published game. Blank uses the Global thumbnail.",mode.thumbnail,function(id) write("thumbnail",id) end)
 end)
end

function Editor:records()
 local mode=self:mode()
 local records=Data.copy(mode.competitiveRecords) or {metric="HighestScore",personalBest=false,leaderboard=false}
 local function write(key,value)
  records[key]=value
  self:change(function(_,definition) definition.competitiveRecords=Data.copy(records) end)
 end
 self:valueRow("Record metric","Selects the performance measure reported by eligible official matches. A runtime must provide the selected measure.",
  {kind="enum",values={"HighestScore","FastestCompletion","LongestSurvival","MostObjectives"}},records.metric,function(value) write("metric",value) end)
 self:valueRow("Personal bests","Requests personal-best eligibility for the result of an unmodified official competitive match.",
  {kind="boolean"},records.personalBest,function(value) write("personalBest",value) end)
 self:valueRow("Global leaderboard","Requests leaderboard eligibility for the result of an unmodified official competitive match.",
  {kind="boolean"},records.leaderboard,function(value) write("leaderboard",value) end)
end

function Editor:publication()
 local dialog=self.dialog
 local library=self.owner.library
 local game=self:active()
 local world=self.contexts:global()
 if not game or not library then return end
 local gameId,worldId=game.id,world.id
 if not library:isAutosaved(worldId) then
  dialog.status.Text="Save this world in My Worlds before publishing."
  return
 end
 local epoch=dialog.epoch
 dialog.status.Text="Saving the revisions to publish…"
 library:flush(function(ok,revision)
  if dialog.epoch~=epoch or not dialog.frame.Visible or not self:active() or self:active().id~=gameId or self.contexts:global().id~=worldId then return end
  local sidecar=library.authoringSaved[worldId]
  if not ok or not sidecar then
   dialog.status.Text=if ok then "Save the game configuration before publishing." else tostring(revision)
   return
  end
  local request={worldId=worldId,worldRevision=revision,gameRevision=sidecar.revision,gameId=gameId}
  dialog:send("ArenaGamePublication",request,function(result)
   self:detail("PUBLISH "..game.name,function() self:page("Readiness") end)
   local current=result.publication
   local function publish()
    request.publicationRevision=current and current.revision or 0
    dialog:send("ArenaPublishGame",request,function(reply)
     self:page("Readiness")
     local scope=reply.catalogScope
     local catalog=if scope=="Studio review" then "Studio review session only" elseif scope=="Studio" then "Studio catalog" elseif scope=="Live" then "Live catalog" else nil
     dialog.status.Text="Published · Version "..reply.publication.revision..(if catalog then " · "..catalog else "")
    end)
   end
   section(dialog,"Publication revisions",function()
    local scope=result.catalogScope
    if scope=="Studio" then
     dialog:label("Publishing here makes the game available to Battle Arena in Studio for this experience.")
    elseif scope=="Studio review" then
     dialog:label("Publication is available only during this Studio review session.")
    elseif scope=="Live" then
     dialog:label("Publishing here makes the game available to Battle Arena in the live experience.")
    end
    local function formatNames(ids)
     local labels={}
     for _,id in ids or {} do table.insert(labels,Formats.label(id)) end
     return #labels>0 and table.concat(labels,", ") or "Unavailable"
    end
    if current then
     local summary=current.summary
     dialog:label("Published version "..current.revision.." · "..formatNames(summary.formats))
     dialog:label("Published from Global revision "..summary.worldRevision.." and games revision "..summary.gameRevision..".")
    else
     dialog:label("This named game has no publication in this catalog.")
    end
    dialog:label("Formats in the saved draft · "..formatNames(Formats.ids(self:mode().formats)))
    dialog:label("Publish Global revision "..revision.." and games revision "..sidecar.revision..".")
    compactAction(dialog,if current then "Publish new version" else "Publish game",publish)
   end)

  end)
 end)
end

function Editor:readinessIssue(issue)
 local dialog,owner=self.dialog,self.owner
 if issue.code=="autonomous" then
  section(dialog,"Autonomous Opponents",function()
   dialog:label(issue.message)
   compactAction(dialog,"Open Controls",function() self:page("Controls") end)
  end)
  return
 end
 local requirement=issue.requirement
 local targetKind=issue.kind
 if requirement then
  for _,kind in Markers.order do
   if Config.markerCapabilities[kind]==requirement.capability then targetKind=kind;break end
  end
 end
 local markerType=targetKind and Markers.types[targetKind]
 local entry=issue.entity and owner.state:find(issue.entity)
 local name=entry and (entry.name or (entry.kind and Markers.types[entry.kind].label) or "Selected asset")
 local title=if entry and entry.kind then Markers.types[entry.kind].label elseif markerType then markerType.label
  elseif entry then "Asset properties" elseif requirement then "Asset targets" else "Game Rules"
 local related=issue.other and owner.state:find(issue.other)
 local other=related and (related.name or (related.kind and Markers.types[related.kind].label) or "a nearby solid asset")
 local function goalAction()
  local goal=find(self:mode().goals,issue.goal)
  if goal then compactAction(dialog,"Open "..goal.name,function() self:goal(goal.id) end) end
 end
 local function locate()
  if dialog:hide() then owner:locateGameSetupEntity(entry.id) end
 end
 local function add(kind,properties)
  compactAction(dialog,"Add Zone · "..Markers.types[kind].label,function()
   if dialog:hide() then owner:armMarkerPlacement(kind,properties) end
  end)
 end
 local function targets()
  compactAction(dialog,"Choose targets · "..requirement.name,function()
   self:targets(requirement.id,function() self:page("Readiness") end)
  end)
 end
 local function display(value)
  if value==nil or value=="" then return "Blank" end
  if type(value)=="boolean" then return if value then "On" else "Off" end
  if type(value)~="string" and type(value)~="number" then return "Invalid value" end
  return Sections.options[value] or tostring(value)
 end
 section(dialog,title,function()
  if issue.format and issue.code~="deployment" then dialog:label(issue.format) end
  if name then compactAction(dialog,"Select "..name,locate) end
  if issue.code=="deployment" then
   local team=if issue.team then Config.teamName(self:active(),issue.team) else "No Teams"
   local field=markerType.fields.team.label
   local value=if issue.team then team.." ("..issue.team..")" else "blank"
   if targetKind=="RaceStart" then
    dialog:label(issue.format.." · "..team.." needs one Race start line. Set "..field.." to "..value..". The line automatically forms a grid for the racers.")
   else
    dialog:label(string.format("%s · %s\nDeployment positions: %d present, at least %d required. Add %d starting positions. Set %s to %s.",
    issue.format,team,issue.current,issue.required,issue.required-issue.current,field,value))
   end
   add(targetKind,issue.team and {team=issue.team})
   if targetKind=="TeamSpawn" and issue.required-issue.current>1 then
    add("TeamSpawnGroup",{team=issue.team,capacity=issue.required-issue.current})
   end
  elseif issue.code=="overlap" then
   local position=entry and string.format(" (%.2f, %.2f)",entry.position[1],entry.position[3]) or ""
   dialog:label("Position X / Position Z"..position..": this zone overlaps "..(other or "another zone")..". Move it until the zones are separated. Keep course gates across the drivable route.")
  elseif issue.code=="recovery" then
   if issue.key=="checkpoint" then
    dialog:label("Recovery checkpoint is "..(issue.other and "outside the ordered course" or "blank or unavailable")..". In Object actions → Gameplay rules, choose a checkpoint bound to Ordered checkpoint course.")
   elseif issue.key=="duplicate" then
    dialog:label("Recovery checkpoint: "..(other or "the selected checkpoint").." already has a recovery point for its stage. Remove this recovery point or choose another stage and move the point behind its checkpoint.")
   else
    dialog:label("Position X / Position Z: move this recovery point behind "..(other or "its checkpoint").." on the approach side, within "..issue.required.." studs.")
   end
  elseif issue.code=="clearance" and entry then
   local axis="Position X / Position Z"
   local guidance={
    elevation="Set Support elevation (blank for terrain) to the fitted top of solid support, or clear it to follow the terrain.",
    support="Move the start onto a surface that supports the whole tank footprint.",
    water="Move the start to shallower water or dry ground.",
    terrain="Move the start to level, traversable ground suitable for the permitted tanks.",
    blocked="Move the start away from "..(other or "the blocking solid asset").." until there is room for the tank.",
   }
   if issue.key=="bounds" then
    guidance.bounds=string.format("Move the tank footprint inside the world. This position must be within ±%.2f studs on X and ±%.2f studs on Z.",math.floor(issue.required[1]*100)/100,math.floor(issue.required[2]*100)/100)
   elseif issue.key=="spacing" then
    local same=issue.entity==issue.other
    if same then axis=Markers.types[entry.kind].fields.spacing.label end
    guidance.spacing=string.format(if same then "Increase spacing to at least %.2f studs." else "Separate the starting positions by at least %.2f studs at the same elevation.",math.ceil(issue.required*100)/100)
    if other and not same then guidance.spacing..=" The other position belongs to "..other.."." end
   end
   local current=if issue.key=="elevation" then display(Markers.get(entry,"elevation"))
    elseif issue.key=="spacing" and issue.entity==issue.other then display(Markers.get(entry,"spacing"))
    else string.format("X %.2f, Z %.2f",issue.x,issue.z)
   if issue.key=="elevation" then axis=Markers.types[entry.kind].fields.elevation.label end
   dialog:label(string.format("Deployment position %d · %s\nCurrent value: %s. %s",issue.slot,axis,current,guidance[issue.key]))
  elseif issue.code=="team" and entry then
   dialog:label(Markers.types[entry.kind].fields.team.label.." · Current value: "..display(issue.current)..". Assign this start to Team A (alpha) or Team B (bravo).")
  elseif issue.code=="contactTeam" then
   dialog:label("Contact Effects → Team to award points to: "..display(issue.current)..". Choose a team in this format, or set the contact points to 0.")
  elseif issue.code=="specificRace" then
   dialog:label("Racing requires Race start zones. Delete this Specific Tank Start from the game and add a Race start with the correct team, or leave the team blank for No Teams.")
   add("RaceStart",issue.team and {team=issue.team})
  elseif issue.code=="occupancyCapacity" then
   dialog:label(string.format("Eligible participants: %d available, %d required. Review Applies to and Eligible team. Reduce Minimum distinct participants, choose an occupancy requirement that fits this roster, or increase the format capacity.",issue.current,issue.required))
   goalAction()
  elseif issue.code=="resetCheckpoint" then
   dialog:label(string.format("Reset checkpoint: %d. Choose a checkpoint number from 1 to %d, or change the incident setting so it no longer resets to that checkpoint.",issue.current,issue.required))
   goalAction()
  elseif issue.code=="assetCount" then
   dialog:label(string.format("Destruction targets: %d distinct assets selected, %d required. Bind additional destructible assets or reduce the required count under Completion requirements.",issue.current,issue.required))
   goalAction()
  elseif issue.code=="raceLimit" then
   dialog:label("Reduce Laps to finish, Attempts per racer, the number of course gates or the format capacity until the timing history fits.")
   compactAction(dialog,"Open Objectives",function() self:page("Objectives") end)
  elseif issue.code=="bindingCount" then
   local typeName=markerType and markerType.label or "eligible destructible asset"
   local missingZones=math.max(0,issue.required-issue.available)
   local amount=if Objectives.targetKind(requirement)=="One" then "exactly one" else "at least "..issue.required
   dialog:label(string.format("%s\nTargets: %d selected. Select %s %s. %s",requirement.name,
    issue.current,amount,typeName,if missingZones>0 and targetKind then "Add "..missingZones.." before choosing targets." elseif missingZones>0 then "Choose an existing asset that can be made destructible, or place a new destructible asset." else "Choose from the existing targets."))
   if missingZones>0 and targetKind then
    add(targetKind,issue.properties)
   end
   targets()
  elseif issue.code=="wrongTarget" then
   if entry and entry.kind==targetKind and entry.modeId then
    dialog:label(Markers.types[entry.kind].fields.modeId.label.." assigns this zone to another game. Clear the field for a shared zone or select a target available in this game.")
   elseif entry and entry.asset and requirement.capability=="Destructible" then
    dialog:label((Objectives.destructibleIssue(entry) or "Choose a supported solid asset.").." Then check the target selection.")
   else
    dialog:label(if entry then "This selection has the wrong type for "..requirement.name..". Remove it from the targets and choose a "..(markerType and markerType.label or "destructible asset").."."
    else "A target for "..requirement.name.." is missing. Remove the missing target and select an existing "..(markerType and markerType.label or "destructible asset")..".")
   end
   if targetKind and issue.available==0 then add(targetKind) end
   targets()
  elseif issue.code=="group" or issue.code=="sequence" or issue.code=="duplicateStage" then
   local key=if issue.code=="duplicateStage" then "checkpointGroup" else issue.code
   local field=markerType.fields[key].label
   local guidance=if issue.code=="duplicateStage" then "In Choose targets, keep one checkpoint from this group for this stage."
    elseif issue.required~=nil then "Set it to "..display(issue.required).." to match the selected route order or group."
    else "Enter the same sequence name on all selected checkpoints, for example main."
   dialog:label(field.." · Current value: "..display(issue.current)..". "..guidance)
   targets()
  else
   local text=issue.message
   if issue.spec then
    local field=issue.spec
    local values={}
    for _,value in field.values or {} do table.insert(values,display(value)) end
    local acceptable=if field.min then string.format("%s to %s%s",field.min,field.max,if field.kind=="integer" then " (whole numbers)" else "")
     elseif field.values then table.concat(values,", ") elseif field.kind=="boolean" then "On or Off" else "an available selection"
    text=((if issue.goal then Sections.objectiveLabels[issue.key] else Sections.labels[issue.key]) or field.label).." · Current value: "..display(issue.current)..". Choose "..acceptable.."."
   elseif issue.current then text..=" Current values: "..display(issue.current).."." end
   dialog:label(text)
   if issue.add then add(issue.kind) end
   compactAction(dialog,"Open Game Rules",function()
    if issue.goal then self:goal(issue.goal)
    else
     local tab=if issue.code=="raceRules" then "Objectives" else "Match"
     for _,group in Sections.list do
      for _,key in group.ids do
       if issue.key==key or issue.key==key.."TeamA" or issue.key==key.."TeamB" then tab=group.tab;break end
      end
     end
     self:page(tab)
    end
   end)
  end
 end)
end

local function typeCaption(entry)
 return entry.name..(if entry.approved then "" else " (Pending Approval)")
end

function Editor:setGameType(entry,apply,page)
 self:change(function(game,definition)
  game.gameTypeId=entry.id
  if apply then
   for id,value in entry.defaults or {} do definition.rules[id]=value end
  end
 end)
 self.newTypeGame=nil
 self:refresh(self.owner:selected())
 self:page(page)
end

function Editor:chooseGameType(page,newGame)
 local dialog=self.dialog
 local gameId=self:active().id
 local function back() self:page(page) end
 local function choose(entry)
  if newGame then self:setGameType(entry,true,page);return end
  self:detail("CHANGE GAME TYPE",back,"Cancel")
  dialog:label(typeCaption(entry))
  dialog:action("Apply Game Type Defaults",function() self:setGameType(entry,true,page) end)
  dialog:action("Change Type Only — Keep Existing Rules",function() self:setGameType(entry,false,page) end)
 end
 local function render(response)
  self.gameTypes={}
  for _,entry in response.gameTypes do self.gameTypes[entry.id]=entry end
  self:detail("GAME TYPE",back,"Cancel")
  local rows={}
  local search=dialog:input("Search game types","",function(query)
   for _,row in rows do row.control.Visible=row.name:find(query:lower(),1,true)~=nil end
  end)
  local function create()
   self:detail("NEW GAME TYPE",function() render(response) end,"Cancel")
   local name=dialog:input("Name","",function() end)
   local description=dialog:input("Description (optional)","",function() end)
   local capture=false
   dialog:toggle("Capture current rule values",false,function(value) capture=value end)
   dialog:action("Create and select",function()
    local defaults
    if capture then
     local values={}
     for id,spec in self.schema.rules do values[id]=spec.default end
     for id,value in self:mode().rules do values[id]=value end
     defaults=Config.typeDefaults(values,self.schema.rules)
    end
    dialog:send("ArenaGameTypeCreate",{name=name.Text,description=description.Text,defaults=defaults},function(reply)
     if self.contexts.active~=gameId then return end
     self.gameTypes[reply.gameType.id]=reply.gameType
     choose(reply.gameType)
    end)
   end)
  end
  dialog:action("+ New Type",create)
  for _,entry in response.gameTypes do
   local label=typeCaption(entry)
   local control=dialog:action(label,function() choose(entry) end)
   table.insert(rows,{control=control,name=label:lower()})
   if entry.id==self:active().gameTypeId then
    dialog:action("Apply Game Type Defaults",function() self:setGameType(entry,true,page) end)
   end
   if response.administrator and not entry.approved then
    dialog:action("Review "..entry.name,function()
     self:detail("REVIEW GAME TYPE",function() render(response) end,"Back")
     dialog:label(typeCaption(entry))
     dialog:label(entry.description or "")
     dialog:label("Creator user ID "..entry.creator)
     for _,id in sorted(entry.defaults) do
      dialog:label(self.schema.rules[id].label.." · "..tostring(entry.defaults[id]))
     end
     for _,proposal in response.proposals or {} do
      if proposal.gameTypeId~=entry.id then continue end
      dialog:action("Reclassify "..proposal.worldName.." / "..proposal.name,function()
       self:detail("RECLASSIFY "..proposal.name,function() render(response) end,"Cancel")
       for _,choice in response.gameTypes do
        if not choice.approved then continue end
        dialog:action(choice.name,function()
         dialog:send("ArenaGameTypeReclassify",{id=proposal.id,revision=proposal.revision,gameTypeId=choice.id},render)
        end)
       end
      end)
     end
     dialog:action("Approve Game Type",function()
      dialog:send("ArenaGameTypeApprove",{id=entry.id},render)
     end)
    end)
   end
  end
  search:CaptureFocus()
 end
 dialog:send("ArenaGameTypeList",{review=true},function(response)
  if self.contexts.active==gameId then render(response) end
 end)
end

function Editor:page(page,selectedId)
 if page=="Scoring & objectives" or page=="Racing" then page="Objectives" end
 local dialog=self.dialog
 local game=self:active()
 if not game then return end
 self.contexts:collect()
 game=self:active()
 self.openChoices=nil
 dialog:clear();dialog.status.Text=""
 dialog.title.Text=if table.find(tabs,page) and not dialog.editingGlobal then "GAME RULES   /   "..page:upper().."   ·   "..game.name else game.name.." / "..page:upper()
 if page=="Selection" then self:selection(selectedId);return end
 if page=="Readiness" then
  self:detail("SETUP CHECKLIST · "..game.name,function() self:page("Match") end,"Game Rules")
  self:refresh(self.owner:selected())
  for _,issue in self.readiness.details do self:readinessIssue(issue) end
  if self.readiness.ready then
   local status=dialog:label("Checking deployment and zone layout for the enabled match formats…")
   local input=self:testInput()
   input.readiness=true
   dialog:send("ArenaTestOptions",input,function(response)
    if not status:IsDescendantOf(dialog.list) or self.contexts.active~=game.id then return end
    local mode=response.modes and response.modes[1]
    if not mode then status.Text="Use Test → Test this game to check deployment and zone layout when Arena testing is available.";return end
    local passed=true
    for _,id in Formats.ids(self:mode().formats) do
     local format=mode.formats[id]
     if not format then passed=false;continue end
     if format.eligible then continue end
     passed=false
     for _,detail in format.diagnostics or {} do
      detail.format=Formats.label(id)
      self:readinessIssue(detail)
     end
     if #(format.diagnostics or {})<#format.issues then
      dialog:label(Formats.label(id).." needs further review. Open Game Rules and check the format, objectives, and zone assignments before testing.")
     end
    end
    status.Text=if passed then "Setup checks passed for the enabled formats." else "Review the format checks below."
   end,nil,function(message)
    if status.Parent and message:find("Autonomous Opponents",1,true) then
     status.Text=""
     self:readinessIssue({code="autonomous",message=message})
     dialog.status.Text=""
    elseif status.Parent then
     status.Text="The draft checklist passed. Review the Race course, match format and objectives if Arena cannot check the draft, then run Test this game."
     dialog.status.Text=""
    end
   end)
  end
  self:detailAction("Review publication",function() self:publication() end)
  return
 end
 local nav=dialog:beginRulesLayout(false,not dialog.editingGlobal)
 if dialog.ruleType then
  inside(dialog,dialog.ruleType,function()
   local entry=self.gameTypes and self.gameTypes[game.gameTypeId]
   local button=dialog:action("Game Type · "..(if entry then typeCaption(entry) elseif game.gameTypeId then "Choose or view type" else "Automatic"),function()
    self:chooseGameType(page,self.newTypeGame==game.id)
   end)
   button.Size=UDim2.fromScale(1,1)
   button.TextTruncate=Enum.TextTruncate.AtEnd
   if game.gameTypeId and not entry and not self.gameTypes then
    dialog:send("ArenaGameTypeList",{},function(response)
     self.gameTypes={}
     for _,item in response.gameTypes do self.gameTypes[item.id]=item end
     local current=self.gameTypes[game.gameTypeId]
     if current and button.Parent then button.Text="Game Type · "..typeCaption(current) end
    end)
   end
  end)
 end
 local global=self.contexts:global()
 local viewKey=(global.gameplay.sourceIdentity or global.id).."/"..game.id
 inside(dialog,nav,function()
  for _,category in tabs do
   local tab=dialog:action(category,function()
    if category~=page then self:page(category) end
   end)
   tab.Name=category
   tab.Size=UDim2.new(1,-5,0,38)
   border(tab,if category==page then Skin.gold else Skin.edge)
   Skin.icon(tab,Sections.tabIcons[category] or "item",UDim2.fromOffset(16,16),UDim2.new(0,-21,.5,-8))
   local padding=Instance.new("UIPadding")
   padding.PaddingLeft=UDim.new(0,27)
   padding.Parent=tab
   tab.TextXAlignment=Enum.TextXAlignment.Left
   tab.TextTruncate=Enum.TextTruncate.AtEnd
   if category==page then tab.BackgroundColor3=Skin.active end
  end
 end)
 self.ruleScroll=self.ruleScroll or {}
 self.ruleScroll[viewKey]=self.ruleScroll[viewKey] or {}
 local positions=self.ruleScroll[viewKey]
 dialog.ruleOnExit=function() positions[page]=dialog.list.CanvasPosition end
 dialog.ruleSaveStatus.Text=self.owner.view.saveStatus.Text
 self:settings(page)
 local position=positions[page]
 if position then
  dialog.list.CanvasPosition=position
  task.defer(function() if dialog.ruleNav==nav then dialog.list.CanvasPosition=position end end)
 end
end

local function destructionGoal()
 return {id="tank_destruction",kind="DestructionPoints",name="Tank destruction scoring",description="",
  scope="EachTeam",parameters={},endsMatch=false,objectives={}}
end

function Editor:goals(section,redraw,victory)
 local dialog=self.dialog
 local mode=self:mode()
 local scoring=mode.goals==nil and self.schema.defaultDestructionScoring
 for _,goal in mode.goals or {} do if goal.kind=="DestructionPoints" then scoring=true;break end end
 self:valueRow("Tank destruction scoring","Awards destruction points using the Scoring category. When disabled, the destruction scoring objective contributes no points.",
  {kind="boolean"},scoring==true,function(on)
  self:change(function(_,definition)
   definition.goals=definition.goals or {}
   if on then table.insert(definition.goals,1,destructionGoal())
   else
    for index=#definition.goals,1,-1 do
     if definition.goals[index].kind=="DestructionPoints" then
      local removed=table.remove(definition.goals,index)
      for _,goal in definition.goals do
       local at=table.find(goal.dependsOn or {},removed.id)
       if at then table.remove(goal.dependsOn,at) end
      end
     end
    end
   end
  end)
  redraw()
 end)
 for _,goal in mode.goals or {} do
  if goal.kind=="DestructionPoints" then continue end
  section(goal.name,false,function() self:goal(goal.id,false,redraw) end,"objective:"..goal.id)
 end
 compactAction(dialog,"Add objective",function() self:goalPicker() end)
 compactAction(dialog,"Victory conditions  →  Scoring",victory)
end

function Editor:victory(mode)
 local cells=columns(self.dialog,2,190)
 inside(self.dialog,cells[1],function()
  local controls=self:help("Complete","Selects whether all, any, or an ordered sequence of victory objectives is required to finish.",true)
  inside(self.dialog,controls,function()
   self:field("Complete",{kind="enum",values={"ALL","ANY","SEQUENTIAL"},default="ALL"},mode.goalComposition,function(value)
    self:change(function(_,definition) definition.goalComposition=value end)
   end,{compact=true})
  end)
 end)
 inside(self.dialog,cells[2],function()
  local controls=self:help("Outcome","Applies the result to the scope of each objective or shares a single mission result with everyone.",true)
  inside(self.dialog,controls,function()
   self:field("Outcome",{kind="enum",values={"ByScope","SharedMission"},default="ByScope"},mode.goalOutcome,function(value)
    self:change(function(_,definition) definition.goalOutcome=value end)
   end,{compact=true})
  end)
 end)
end

function Editor:goalPicker(selected)
 local dialog=self.dialog
 self:detail("ADD OBJECTIVE",function() self:page(if selected then "Selection" else "Objectives",selected and selected.id) end)
 section(dialog,"Objective type",function()
  local kind=selected and selected.kind
  local capability=kind and Config.markerCapabilities[kind] or (selected and "Destructible")
  for _,id in sorted(self.schema.goalHandlers) do
   local spec=self.schema.goalHandlers[id]
   if id~="DestructionPoints" and (not selected or (spec.objectives and table.find(spec.objectives.capabilities,capability))) then
    compactAction(dialog,goalLabels[id] or spec.name,function() self:createGoal(id,selected) end)
   end
  end
 end)
end

local function promote(object)
 object.destructible=true
 if not object.solid or (object.durability and object.durability.objective==false) then
  object.durability=object.durability or {}
  object.durability.objective=true
 end
end

function Editor:setTargets(requirement,targets)
 self:change(function(draft)
  draft.bindings=draft.bindings or {}
  draft.bindings[requirement.id]=Data.copy(targets)
 end,if requirement.capability=="Destructible" then function(document)
  for _,object in document.objects do if table.find(targets,object.id) then promote(object) end end
 end else nil)
end

function Editor:createGoal(kind,selected)
 local spec=self.schema.goalHandlers[kind]
 local existing=self:active().definition or {}
 if #(existing.goals or {})>=64 or (spec.objectives and #(existing.objectiveRequirements or {})>=32) then
  self.dialog.status.Text="This game has reached its objective or target group limit."
  return
 end
 local id=self.contexts:nextId("goal_")
 local scope=spec.defaultScope or "EachTeam"
 local format=self:mode().formats[1]
 if type(format)=="table" and #format.teamSizes==0 and scope~="Everyone" then scope="EachParticipant" end
 self:change(function(game,definition)
  if not definition.goals then
   definition.goals=if self.schema.defaultDestructionScoring then {destructionGoal()} else {}
  end
  local goal={id=id,kind=kind,name=goalLabels[kind] or spec.name,description="",scope=scope,parameters={},endsMatch=false,objectives={}}
  if kind=="ZoneEntryScoring" then goal.parameters.recipient="Individual" end
  if kind=="ZoneOccupancy" then goal.parameters.repeatPolicy="Rearm" end
  if spec.objectives and spec.objectives.min>0 then
   local capability=if selected then (Config.markerCapabilities[selected.kind] or "Destructible") else spec.objectives.capabilities[1]
   local requirement=Config.requirement(game,id.."_t",goal.name,capability,if capability=="Checkpoint" then "Route" elseif capability=="Finish" then "One" else "Many")
   table.insert(goal.objectives,requirement.id)
   if selected then game.bindings=game.bindings or {};game.bindings[requirement.id]={selected.id} end
  end
  table.insert(definition.goals,goal)
 end,if selected and self:canBindAsset(selected) then function(document)
  for _,object in document.objects do if object.id==selected.id then promote(object) end end
 end else nil)
 self:goal(id)
end

function Editor:confirmGoalDeletion(goal,delete)
 local dialog=self.dialog
 if dialog.objectiveDelete then return end
 local game=self:active()
 local dependencies={}
 for _,other in game.definition.goals do
  if table.find(other.dependsOn or {},goal.id) then table.insert(dependencies,other.name) end
 end
 local content="Delete “"..goal.name.."” from "..game.name.."?"
 if #dependencies>0 then
  content..="\n\nThese objectives will lose this prerequisite:\n"..table.concat(dependencies,"\n")
 end
 if goal.endsMatch then content..="\n\nThis objective will be removed from the match’s victory conditions." end
 local window=Windows.open(dialog.frame,{kind="Modal",name="DeleteObjective",title="Delete objective?",overlayZIndex=35,
  touch=UIS.TouchEnabled,closed=function() dialog.objectiveDelete=nil end,actions={
   {label="Cancel",variant="Secondary",run=function(modal) modal:close() end},
   {label="Delete",variant="Destructive",run=function(modal)
    modal:close()
    if self.contexts.active==game.id and find(self:active().definition.goals,goal.id) then delete() end
   end},
  }})
 dialog.objectiveDelete=window
 local scroll=Controls.scroll(window.content)
 scroll.Size=UDim2.fromScale(1,1)
 Controls.text(scroll,content,"Body")
end

function Editor:goal(id,advanced,redraw,position)
 local definition=self:active().definition
 local goal,index=find(definition.goals,id)
 if not goal then self:page("Objectives");return end
 local dialog=self.dialog
 local spec=self.schema.goalHandlers[goal.kind]
 if not redraw then
  self:detail(goal.name,function() self:page("Objectives") end,"Back to objectives")
 end
 local function reload()
  if redraw then redraw() else self:goal(id,advanced,nil,dialog.list.CanvasPosition) end
 end
 local function edit(key,value)
  self:change(function(_,draft) find(draft.goals,id)[key]=value end)
 end
 local function remove()
  self:change(function(game) Config.deleteGoal(game,id) end)
  if redraw then redraw() else self:page("Objectives") end
 end
 local function confirm() self:confirmGoalDeletion(goal,remove) end
 if not redraw then self:detailAction("Delete",confirm,"Destructive") end
 section(dialog,"General",function()
  self:setting("Objective name","Identifies this objective in the HUD, validation messages and prerequisite picker.",function()
   self:nameField("Objective name",goal.name,100,function(value) edit("name",value) end,false,true)
  end)
  self:setting("Description","Describes the objective to players in the match and can explain how to complete it.",function()
   self:nameField("Describe the objective…",goal.description,1000,function(value) edit("description",value or "") end,true,true,54)
  end)
  if goal.kind~="DestructionPoints" then
   self:valueRow("Applies to","Determines whose progress completes this objective and which scope receives the result.",
    {kind="enum",values=if goal.kind=="ReachCheckpoints" then {"EachParticipant","EachTeam","TeamA","TeamB"} else scopes},
    goal.scope,function(value) edit("scope",value) end)
  end
 end)
 local effective={}
 for key,field in spec.parameters do
  local authored=goal.parameters[key]
  effective[key]=if authored==nil then field.default else authored
 end
 if goal.kind=="ReachCheckpoints" then effective.repetition=Objectives.checkpointRepetition(goal.parameters) end
 local basic=simpleParameters[goal.kind] or sorted(spec.parameters)
 local function parameter(key,showDormant)
  local field=spec.parameters[key]
  local applicable=Sections.objectiveApplicable(goal.kind,key,effective)
  if not field or not (applicable or (showDormant and key~="repeatable" and goal.parameters[key]~=nil)) then return end
  local helpText=Sections.objectiveHelp(goal.kind,key,field)
  if not applicable then helpText..=" Its saved value applies when the related policy enables it." end
  self:valueRow(Sections.objectiveLabels[key] or field.label,helpText,field,effective[key],function(value)
   self:change(function(_,draft)
    local params=find(draft.goals,id).parameters
    params[key]=value
    if key=="repetition" then params.repeatable=nil end
   end)
   if key=="condition" or key=="interruption" or key=="repeatPolicy" or key=="completeGoal" then reload() end
  end,{unit=Sections.objectiveUnit(goal.kind,key),caption=if goal.kind=="ZoneOccupancy" and key=="repeatPolicy"
    then function(choice) return if choice=="Rearm" then "Recurring while occupied" else "Once" end else nil})
 end
 section(dialog,"Completion requirements",function()
  for _,key in basic do parameter(key,advanced) end
  if goal.kind~="DestructionPoints" then
   self:valueRow("Can finish the match","Lets this objective participate in match-ending victory conditions. Disable it to track progress or score without ending the match.",
    {kind="boolean"},goal.endsMatch,function(value)
     self:change(function(_,draft)
      local current=find(draft.goals,id)
      current.endsMatch=value
      if not value then current.finishOutcome=nil end
      if value and (current.kind=="ReachCheckpoints" or current.kind=="ZoneEntryScoring") then current.parameters.completeGoal=true end
     end)
     reload()
    end)
   if goal.endsMatch then
    self:valueRow("On completion","Controls whether completing a match-ending objective gives its scope victory or defeat.",
     {kind="enum",values={"Victory","Defeat"},default="Victory"},goal.finishOutcome,function(value) edit("finishOutcome",value) end)
   end
  end
 end)
 if #(goal.objectives or {})>0 or spec.objectives then
  section(dialog,"Target groups",function()
   for groupIndex,targetId in goal.objectives or {} do
    local target=find(definition.objectiveRequirements,targetId)
    if target then
     local count=#((self:active().bindings or {})[targetId] or {})
     compactAction(dialog,string.format("Targets %d · %s · %d selected",groupIndex,Objectives.capabilities[target.capability],count),function()
      self:targets(targetId,function() self:goal(id,advanced) end)
     end)
    end
    local compatible=target and spec.objectives and table.find(spec.objectives.capabilities,target.capability)
     and (not spec.objectives.cardinalities or spec.objectives.cardinalities[target.cardinality])
    if not compatible or #(goal.objectives or {})>(spec.objectives and spec.objectives.max or 0) then
     compactAction(dialog,if target then "Remove target group · "..target.name else "Remove unavailable target group",function()
      self:change(function(_,draft)
       local current=find(draft.goals,id)
       local position=table.find(current.objectives,targetId)
       if position then table.remove(current.objectives,position) end
      end)
      reload()
     end)
    end
   end
   if spec.objectives and #(goal.objectives or {})<spec.objectives.max then
    compactAction(dialog,"Add target group",function() self:targetKinds(id,spec.objectives.capabilities,advanced) end)
   end
  end)
 end
 local advancedButton=compactAction(dialog,if advanced then "▾  Advanced objective settings" else "Advanced objective settings",function()
  self:goal(id,not advanced,nil,if not redraw then dialog.list.CanvasPosition else nil)
 end)
 advancedButton.BackgroundColor3=Skin.olive
 advancedButton.TextColor3=Skin.gold
 if advanced then
  for _,group in Sections.objectiveGroups do
   local visible={}
   for _,key in sorted(spec.parameters) do
    if table.find(basic,key) or key=="repeatable" or Sections.objectiveGroup(key)~=group then continue end
    if Sections.objectiveApplicable(goal.kind,key,effective) or goal.parameters[key]~=nil then table.insert(visible,key) end
   end
   if #visible>0 then section(dialog,group,function() for _,key in visible do parameter(key,true) end end) end
  end
  if index>1 or #(goal.dependsOn or {})>0 then
   section(dialog,"Prerequisites",function()
    for _,dependency in goal.dependsOn or {} do
     local prerequisite,position=find(definition.goals,dependency)
     if not position or position>=index then
      compactAction(dialog,if prerequisite then "Remove prerequisite · "..prerequisite.name else "Remove unavailable prerequisite",function()
       self:change(function(_,draft)
        local current=find(draft.goals,id)
        local at=table.find(current.dependsOn,dependency)
        if at then table.remove(current.dependsOn,at) end
       end)
       reload()
      end)
     end
    end
    for n=1,index-1 do
     local prerequisite=definition.goals[n]
     self:valueRow("After "..prerequisite.name,"Requires the earlier objective to complete before this objective becomes eligible.",{kind="boolean"},
      table.find(goal.dependsOn or {},prerequisite.id)~=nil,function(on)
       self:change(function(_,draft)
        local current=find(draft.goals,id)
        current.dependsOn=current.dependsOn or {}
        local at=table.find(current.dependsOn,prerequisite.id)
        if on and not at then table.insert(current.dependsOn,prerequisite.id) elseif at and not on then table.remove(current.dependsOn,at) end
       end)
      end)
    end
   end)
  end
  if #definition.goals>1 then
   section(dialog,"Objective order",function()
    local cells=columns(dialog,2,125)
    for column,offset in {-1,1} do
     if index+offset<1 or index+offset>#definition.goals then continue end
     inside(dialog,cells[column],function()
      compactAction(dialog,if offset<0 then "Move earlier" else "Move later",function() self:moveGoal(id,offset);reload() end)
     end)
    end
   end)
  end
 end
 if redraw then
  compactAction(dialog,"Open objective",function() self:goal(id) end)
  compactAction(dialog,"Delete objective",confirm,"Destructive")
 elseif position then
  local footer=dialog.ruleFooter
  dialog.list.CanvasPosition=position
  task.defer(function() if dialog.ruleFooter==footer then dialog.list.CanvasPosition=position end end)
 end
end

function Editor:moveGoal(id,offset)
 self:change(function(_,draft)
  local _,index=find(draft.goals,id)
  draft.goals[index],draft.goals[index+offset]=draft.goals[index+offset],draft.goals[index]
 end)
end

function Editor:targetKinds(goalId,capabilities,advanced)
 local dialog=self.dialog
 if #(self:active().definition.objectiveRequirements or {})>=32 then dialog.status.Text="This game already has 32 target groups.";return end
 local function back() self:goal(goalId,advanced) end
 self:detail("TARGET TYPE",back)
 section(dialog,"Compatible targets",function()
  for _,capability in capabilities do
   compactAction(dialog,Objectives.capabilities[capability],function()
    local id=self.contexts:nextId("target_")
    self:change(function(game,definition)
     local goal=find(definition.goals,goalId)
     Config.requirement(game,id,goal.name.." · "..Objectives.capabilities[capability],capability,
      if capability=="Checkpoint" then "Route" elseif capability=="Finish" then "One" else "Many")
     goal.objectives=goal.objectives or {}
     table.insert(goal.objectives,id)
    end)
    self:targets(id,back)
   end)
  end
 end)
end

function Editor:targets(id,back)
 local dialog=self.dialog
 local game=self:active()
 local requirement=find(game.definition.objectiveRequirements,id)
 local chosen=Data.copy((game.bindings or {})[id] or {})
 local ordered=requirement.cardinality=="Route" or requirement.cardinality=="Ordered"
 local entries,otherMarkers={},{}
 local targetType=Objectives.capabilities[requirement.capability]
 for _,object in self.owner.state.document.objects do
  if requirement.capability=="Destructible" and self:canBindAsset(object) then
   local item=self.owner.catalog.byPath[object.asset]
   table.insert(entries,{id=object.id,name=object.name or item.name or "Asset",position=object.position,promote=Objectives.destructibleIssue(object)~=nil})
  end
 end
 for _,marker in (self.owner.state.document.gameplay or {}).markers or {} do
  if marker.modeId and marker.modeId~=game.id then continue end
  local capability=Config.markerCapabilities[marker.kind]
  if capability==requirement.capability then
   table.insert(entries,{id=marker.id,name=marker.name or targetType,sequence=marker.properties.sequence,position=marker.position})
  elseif requirement.capability~="Destructible" and capability and marker.name then
   table.insert(otherMarkers,{name=marker.name,kind=if marker.kind=="ObjectiveZone" then "Objective zone" else Objectives.capabilities[capability]})
  end
 end
 table.sort(entries,function(a,b)
  if ordered and (a.sequence or 0)~=(b.sequence or 0) then return (a.sequence or 0)<(b.sequence or 0) end
  return a.name<b.name or (a.name==b.name and a.id<b.id)
 end)
 local counts={}
 for _,entry in entries do counts[entry.name]=(counts[entry.name] or 0)+1 end
 local byId={}
 for _,entry in entries do
  byId[entry.id]=entry
  if counts[entry.name]>1 then entry.name..=string.format(" · %.0f, %.0f",entry.position[1],entry.position[3]) end
 end
 local query=""
 local function render(keepScroll)
  local position=dialog.list.CanvasPosition
  self:detail(requirement.name.." / TARGETS",back,"Cancel")
  local rows={}
  local feedback
  local function matches(name)
   local term=query:lower():match("^%s*(.-)%s*$")
   return name:lower():find(term,1,true)~=nil
  end
  local function updateSearch()
   local found=false
   for _,row in rows do
    row.control.Visible=matches(row.name)
    found=found or row.control.Visible
   end
   if not feedback then return end
   feedback.Visible=not found
   if found then return end
   if query:match("%S") then
    for _,marker in otherMarkers do
     if matches(marker.name) then
      feedback.Text=string.format("“%s” uses the %s marker type. Choose %s in Gameplay Markers to place a compatible target.",marker.name,marker.kind,targetType)
      return
     end
    end
   end
   feedback.Text=if #entries==0 then (if requirement.capability=="Destructible" then "No compatible destructible assets in this game."
    else "No "..targetType.." markers in this game. Choose "..targetType.." in Gameplay Markers to place one.")
    else "No "..targetType.." targets match your search."
  end
  local function toggle(entry)
   local at=table.find(chosen,entry.id)
   if at then table.remove(chosen,at)
   elseif requirement.cardinality=="One" then chosen={entry.id}
   elseif #chosen<512 then table.insert(chosen,entry.id) end
   render(true)
  end
  section(dialog,if ordered then "Checkpoint route" else "Target selection",function()
   self:setting("Search targets",if ordered then "Pick checkpoints in traversal order. Use the arrow buttons to move selected checkpoints earlier." else
    "Select the assets or markers used by this rule. The selection is committed when you apply targets.",function()
    local input=dialog:input("Search by name",query,function(text)
     query=text
     updateSearch()
    end,false)
    border(input)
   end)
   if requirement.cardinality~="One" and #entries>0 then
    compactAction(dialog,"Select all matching",function()
     for _,entry in entries do
      if #chosen<512 and matches(entry.name) and not table.find(chosen,entry.id) then table.insert(chosen,entry.id) end
     end
     render(true)
    end)
   end
   feedback=dialog:label("")
   feedback.TextColor3=Skin.muted
  end)
  if #entries>0 then
   section(dialog,"Available targets",function()
    for _,entry in entries do
     local at=table.find(chosen,entry.id)
     local caption=(if at then (if ordered then tostring(at).." · " else "✓  ") else "□  ")..entry.name
     if entry.promote then caption..=" · Enables destructibility" end
     local row=container(dialog,true)
     row.AutomaticSize=Enum.AutomaticSize.None
     row.Size=UDim2.new(1,-8,0,31)
     row.Visible=matches(entry.name)
     inside(dialog,row,function()
      local control=compactAction(dialog,caption,function() toggle(entry) end)
      control.AutomaticSize=Enum.AutomaticSize.None
      control.TextWrapped=false
      control.TextTruncate=Enum.TextTruncate.AtEnd
      control.BackgroundColor3=if at then Skin.active else Skin.recess
      if ordered and at and at>1 then
       control.Size=UDim2.new(1,-40,0,28)
       local earlier=compactAction(dialog,"↑",function()
        chosen[at],chosen[at-1]=chosen[at-1],chosen[at]
        render(true)
       end)
       earlier.Name="Move "..entry.name.." earlier"
       earlier.Size=UDim2.fromOffset(30,28)
       earlier.Position=UDim2.new(1,-30,0,0)
       earlier.TextXAlignment=Enum.TextXAlignment.Center
      end
     end)
     table.insert(rows,{name=entry.name,control=row})
    end
   end)
  end
  updateSearch()
  local missing={}
  for index,target in chosen do if not byId[target] then table.insert(missing,index) end end
  if #missing>0 then
   section(dialog,"Missing targets",function()
    for _,index in missing do
     compactAction(dialog,"Remove missing target",function() table.remove(chosen,index);render(true) end).TextColor3=Skin.error
    end
   end)
  end
  self:detailAction("Apply targets",function()
   self:setTargets(requirement,chosen)
   back()
  end)
  if keepScroll then
   dialog.list.CanvasPosition=position
   local footer=dialog.ruleFooter
   task.defer(function() if dialog.ruleFooter==footer then dialog.list.CanvasPosition=position end end)
  end
 end
 render()
end

function Editor:selection(id)
 local entry=self.owner.state:find(id)
 if not entry then return end
 local dialog=self.dialog
 local game=self:active()
 local definition=game.definition or {}
 self:detail(entry.name or (entry.kind and (Config.markerCapabilities[entry.kind] or "Race start")) or "Selected asset",function() self:page("Match") end,"Game Rules")
 section(dialog,"Objective bindings",function()
  local associated=false
  for _,goal in definition.goals or {} do
   for _,requirement in goal.objectives or {} do
    if table.find((game.bindings or {})[requirement] or {},id) then
     compactAction(dialog,goal.name,function() self:goal(goal.id) end)
     associated=true;break
    end
   end
  end
  if not associated then dialog:label("No objective uses this object yet.") end
  local capability=Config.markerCapabilities[entry.kind] or (self:canBindAsset(entry) and "Destructible")
  local compatible={}
  for _,requirement in definition.objectiveRequirements or {} do
   if requirement.capability==capability and not table.find((game.bindings or {})[requirement.id] or {},id) then
    table.insert(compatible,requirement)
   end
  end
  if #compatible>0 then
   compactAction(dialog,"Use in an existing rule",function()
    self:detail("BIND SELECTED OBJECT",function() self:page("Selection",id) end,"Cancel")
    section(dialog,"Compatible rules",function()
     for _,requirement in compatible do
      local caption=requirement.name
      if requirement.capability=="Destructible" and Objectives.destructibleIssue(entry) then caption..=" · Enables destructibility" end
      compactAction(dialog,caption,function()
       local targets=Data.copy((self:active().bindings or {})[requirement.id] or {})
       if requirement.cardinality=="One" then targets={id} else table.insert(targets,id) end
       self:setTargets(requirement,targets)
       self:page("Selection",id)
      end)
     end
    end)
   end)
  end
 end)
 section(dialog,"Object configuration",function()
  if entry.kind=="TeamSpawn" or entry.kind=="TeamSpawnGroup" or entry.kind=="RaceStart" then
   local values=if entry.kind=="RaceStart" then {"alpha","bravo","Individual"} else {"alpha","bravo"}
   local current=entry.team or "Individual"
   self:valueRow("Starting team","Determines which team can deploy at this marker. Individual starts have no team.",{kind="enum",values=values},current,function(team)
    self:change(function() end,function(document)
     for _,marker in document.gameplay.markers or {} do
      if marker.id==id then marker.team=if team=="Individual" then nil else team end
     end
    end)
   end,{caption=function(team) return if team=="Individual" then "Individual" else Config.teamName(self:active(),team) end})
  end
  if entry.kind=="RaceRecovery" then
   local route=self:mode().rules.raceRoute
   local bound=route and (game.bindings or {})[route] or {}
   local markers=Markers.list(self.owner.state.document)
   local stages={}
   for _,marker in markers do
    if marker.kind=="RaceCheckpoint" and table.find(bound,marker.id) then
     stages[Objectives.checkpointKey(marker.id,marker.properties.checkpointGroup)]=true
    end
   end
   local options,labels={""},{[""]="Choose a checkpoint"}
   for _,marker in markers do
    if marker.kind=="RaceCheckpoint" and (not marker.modeId or marker.modeId==game.id)
     and stages[Objectives.checkpointKey(marker.id,marker.properties.checkpointGroup)] then
     table.insert(options,marker.id)
     labels[marker.id]=Markers.label(marker)
    end
   end
   local checkpoint=entry.properties.checkpointId or ""
   self:valueRow("Recovery checkpoint","Choose a checkpoint already bound to the ordered race course.",
    {kind="enum",values=options},checkpoint,function(value)
     self:change(function() end,function(document)
      for _,marker in Markers.list(document) do
       if marker.id==id then Markers.set(marker,"checkpointId",value);break end
      end
     end)
    end,{caption=function(value) return labels[value] or "Unavailable checkpoint" end})
  end
  local suggested=markerGoal[entry.kind] or (self:canBindAsset(entry) and "DestroyTargets")
  if suggested then
   compactAction(dialog,"Add "..(goalLabels[suggested] or self.schema.goalHandlers[suggested].name),function()
    self:createGoal(suggested,entry)
   end)
   compactAction(dialog,"More objective types",function() self:goalPicker(entry) end)
  end
  if entry.kind=="RaceCheckpoint" or entry.kind=="RaceFinish" or entry.kind=="RaceStart" then
   compactAction(dialog,"Race settings",function() self:page("Racing") end)
   local rules=definition.rules or {}
   local target=if entry.kind=="RaceCheckpoint" then rules.raceRoute elseif entry.kind=="RaceFinish" then rules.raceFinish else nil
   if target and rules.raceEnabled then
    compactAction(dialog,"Use in the race",function()
     self:change(function(draft)
      draft.bindings=draft.bindings or {}
      local values=draft.bindings[target] or {}
      if entry.kind=="RaceFinish" then values={id} elseif not table.find(values,id) then table.insert(values,id) end
      draft.bindings[target]=values
     end)
     self:page("Racing")
    end)
   end
  end
  if entry.kind=="ScoringZone" and definition.rules and definition.rules.raceEnabled and not (definition.rules.raceFailureZone and definition.rules.raceFailureZone~="") then
   compactAction(dialog,"Use as race failure zone",function()
    self:change(function(draft,rules)
     Config.requirement(draft,"race_failure","Race failure zone","ScoringZone","Many")
     rules.rules.raceFailureZone="race_failure"
     draft.bindings=draft.bindings or {};draft.bindings.race_failure={id}
    end)
    self:page("Racing")
   end)
  end
 end)
end

return Editor
