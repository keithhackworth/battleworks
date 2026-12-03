local Objectives=require(game.ReplicatedStorage.Shared.ArenaObjectives)
local Formats=require(game.ReplicatedStorage.Shared.ArenaFormats)
local Skin=require(script.Parent.WorldEditorSkin)
local Rows=require(script.Parent.WorldPickerRows)
local Fields=require(script.Parent.ArenaModeFields)
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local State=require(game.ReplicatedStorage.Shared.WorldEditorState)
local GuiService=game:GetService("GuiService")
local Input=game:GetService("UserInputService")
local Workspace={}
Workspace.__index=Workspace

local warning=Color3.fromRGB(244,151,126)
local function make(class,parent,props)
 local instance=Instance.new(class)
 for key,value in props do instance[key]=value end
 instance.Parent=parent
 return instance
end
local function frame(parent,name,color)
 return make("Frame",parent,{Name=name,BorderSizePixel=0,BackgroundColor3=color or Skin.recess,
  BackgroundTransparency=if color then 0 else 1})
end
local function label(parent,caption,size,color)
 return make("TextLabel",parent,{Text=caption,BackgroundTransparency=1,Font=Skin.font,TextSize=size or 14,
  TextColor3=color or Skin.ink,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true})
end
local function outline(control,color)
 return make("UIStroke",control,{Color=color or Skin.edge,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
end
local function button(parent,name,caption)
 return make("TextButton",parent,{Name=name,Text=caption,Font=Skin.font,TextSize=13,BackgroundColor3=Skin.olive,
  TextColor3=Skin.ink,BorderSizePixel=0,Selectable=true,TextWrapped=true})
end
local function addList(parent,gap)
 return make("UIListLayout",parent,{Padding=UDim.new(0,gap),SortOrder=Enum.SortOrder.LayoutOrder})
end
local function field(parent,name,text,multiline,editable)
 local box=make("TextBox",parent,{Name=name,ClearTextOnFocus=false,MultiLine=multiline,TextEditable=editable,
  Text=text,Font=Skin.font,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=if multiline then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
  TextWrapped=multiline,TextColor3=if editable then Skin.ink else Skin.muted,BackgroundColor3=Skin.recess,BorderSizePixel=0,TextSize=14})
 make("UIPadding",box,{PaddingLeft=UDim.new(0,7),PaddingRight=UDim.new(0,6),PaddingTop=UDim.new(0,if multiline then 6 else 0)})
 local edge=outline(box)
 box.Focused:Connect(function() edge.Color=Skin.gold end)
 box.FocusLost:Connect(function() edge.Color=edge:GetAttribute("Invalid") and warning or Skin.edge end)
 return box,edge
end

local function controlMark(parent,name,kind,value,callback,accessibleLabel,leftAligned)
 local control=button(parent,name,"")
 control.BackgroundTransparency=1;control.AutoButtonColor=false
 control:SetAttribute("Label",accessibleLabel)
 local wide=kind=="Toggle"
 local round=wide or kind=="Radio"
 local width=if wide then 38 else 17
 local border=frame(control,"Indicator",Skin.recess)
 border.AnchorPoint=Vector2.new(.5,.5);border.Position=if leftAligned then UDim2.new(0,13,.5,0) else UDim2.fromScale(.5,.5);border.Size=UDim2.fromOffset(width,18)
 if round then make("UICorner",border,{CornerRadius=UDim.new(.5,0)}) end
 local edge=outline(border)
 local mark=frame(border,"Mark",Skin.gold)
 if round then make("UICorner",mark,{CornerRadius=UDim.new(.5,0)}) end
 mark.AnchorPoint=Vector2.new(.5,.5);mark.Size=UDim2.fromOffset(if wide then 12 else 9,if wide then 12 else 9)
 local checked,hover,focused=value,false,false
 local function render()
  local disabled=control.Interactable==false
  edge.Color=if disabled then Skin.muted elseif focused or hover then Skin.ink elseif checked then Skin.gold else Skin.edge
  mark.Visible=wide or checked
  mark.BackgroundColor3=if checked and not disabled then Skin.gold else Skin.muted
  mark.Position=UDim2.fromScale(if wide then (if checked then .74 else .26) else .5,.5)
  control:SetAttribute("Checked",checked)
 end
 control.Activated:Connect(function()
  if control.Interactable==false or (kind=="Radio" and checked) then return end
  checked=not checked
  render()
  callback(checked)
 end)
 control.MouseEnter:Connect(function() hover=true;render() end)
 control.MouseLeave:Connect(function() hover=false;render() end)
 control.SelectionGained:Connect(function() focused=true;render() end)
 control.SelectionLost:Connect(function() focused=false;render() end)
 control:GetPropertyChangedSignal("Interactable"):Connect(render)
 render()
 return control
end

local function status(mode,revision,pointer)
 if mode.archived then return "Archived" end
 if pointer then
  if not pointer.active then return "Withdrawn" end
  if revision==pointer.draftRevision then return "Published" end
  return "Published · newer draft"
 end
 return if revision==0 then "New draft" else "Draft"
end

function Workspace.new(dialog,data,mode,revision,schema)
 local self=setmetatable({dialog=dialog,data=data,mode=mode,revision=revision,schema=schema,baseline=Data.copy(mode),
  category="General",errors={},selectionCache={},scrollPositions={}},Workspace)
 self.root=frame(dialog.panel,"GameModeWorkspace",Skin.olive)
 self.root.Size=UDim2.fromScale(1,1)
 local header=frame(self.root,"MetadataHeader",Skin.recess)
 header.Size=UDim2.new(1,0,0,73)
 Skin.metal(header,Skin.olive,.27)
 self.title=label(self.root,"GAME MODE MANAGER",15,Skin.gold)
 self.title.Position=UDim2.fromOffset(12,4);self.title.Size=UDim2.new(1,-60,0,24)
 self.identity=label(self.root,"",14)
 self.identity.Position=UDim2.fromOffset(12,28);self.identity.Size=UDim2.new(1,-24,0,23)
 self.identity.TextWrapped=false;self.identity.TextTruncate=Enum.TextTruncate.AtEnd
 self.publication=label(self.root,"",12,Skin.muted)
 self.publication.Position=UDim2.fromOffset(12,52);self.publication.Size=UDim2.new(1,-24,0,19)
 local close=self:button(self.root,"Close","Close",function() dialog:hide() end)
 close.Position=UDim2.new(1,-65,0,4);close.Size=UDim2.fromOffset(58,25)
 self.rail=Skin.inset(self.root,"Categories")
 self.railButtons={}
 self.railGrid=make("UIGridLayout",self.rail,{CellPadding=UDim2.fromOffset(3,3),SortOrder=Enum.SortOrder.LayoutOrder})
 for index,category in Fields.categories do
  local control=self:button(self.rail,"Category"..index,category,function() self:select(category) end)
  control.LayoutOrder=index
  control.Size=UDim2.new(1,0,0,36)
  self.railButtons[category]=control
 end
 self.scroll=make("ScrollingFrame",self.root,{Name="Configuration",BackgroundColor3=Skin.recess,BorderSizePixel=0,
  ScrollBarThickness=5,ScrollingDirection=Enum.ScrollingDirection.Y,CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y})
 make("UIPadding",self.scroll,{PaddingTop=UDim.new(0,7),PaddingLeft=UDim.new(0,8),PaddingRight=UDim.new(0,9),PaddingBottom=UDim.new(0,7)})
 addList(self.scroll,5)
 self.footer=Skin.inset(self.root,"Actions")
 self.notice=label(self.footer,"",12)
 self.notice.Position=UDim2.fromOffset(5,0);self.notice.Size=UDim2.new(1,-10,0,25)
 self.actions=frame(self.footer,"ActionButtons")
 self.actions.Position=UDim2.fromOffset(4,26);self.actions.Size=UDim2.new(1,-8,1,-30)
 self.grid=make("UIGridLayout",self.actions,{CellPadding=UDim2.fromOffset(4,4),SortOrder=Enum.SortOrder.LayoutOrder})
 self.back=self:button(self.actions,"Back","Back to Modes",function()
  self:confirm(function() dialog:openGames(nil,true) end)
 end)
 self.validate=self:button(self.actions,"Validate","Validate",function() self:validateDraft() end)
 self.save=self:button(self.actions,"SaveDraft","Save Draft",function() self:saveDraft() end)
 self.publish=self:button(self.actions,"Publish","Publish",function() self:lifecycle("ArenaPublishMode","Publication updated.") end,true)
 for index,control in {self.back,self.validate,self.save,self.publish} do control.LayoutOrder=index end
 self.connection=self.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() self:layout() end)
 self:layout()
 self:render()
 if Input.PreferredInput==Enum.PreferredInput.Gamepad then GuiService.SelectedObject=self.railButtons.General end
 return self
end

-- Skin owns the visual states for navigation and commands; row controls use a
-- separate indicator so the label and switch remain distinguishable.
function Workspace:on(signal,callback) return signal:Connect(callback) end
function Workspace:button(parent,name,caption,callback,gold)
 local control=button(parent,name,caption)
 Skin.button(if self.buildingRows then self.rowStyle else self,control,{size=12,gold=gold})
 control.Activated:Connect(function() if control.Interactable~=false then callback() end end)
 return control
end
function Workspace:layout()
 local size=self.root.AbsoluteSize
 local width=size.X
 local compact=width>0 and width<560
 local nav=math.clamp(math.floor(width*.26),103,182)
 local footerHeight=if compact then 90 else 58
 local available=size.Y-footerHeight-82
 local short=size.Y>0 and available<204
 local railHeight=math.clamp(math.floor((available-18)/#Fields.categories),26,36)
 self.rail.Position=UDim2.fromOffset(7,75)
 self.rail.Size=if short then UDim2.new(1,-14,0,55) else UDim2.new(0,nav,1,-footerHeight-82)
 self.railGrid.FillDirectionMaxCells=if short then 4 else 1
 self.railGrid.CellSize=if short then UDim2.new(1/4,-3,0,25) else UDim2.new(1,0,0,railHeight)
 self.scroll.Position=if short then UDim2.fromOffset(7,135) else UDim2.fromOffset(nav+12,75)
 self.scroll.Size=if short then UDim2.new(1,-14,1,-footerHeight-142) else UDim2.new(1,-nav-19,1,-footerHeight-82)
 self.footer.Position=UDim2.new(0,7,1,-footerHeight)
 self.footer.Size=UDim2.new(1,-14,0,footerHeight-4)
 local columns=if compact then 2 else 4
 self.grid.FillDirectionMaxCells=columns
 self.grid.CellSize=UDim2.new(1/columns,-3,0,26)
 for i,heading in self.overrideHeadings or {} do
  local name=if i==1 then "Host" else "World"
  heading.Text=if width>0 and width<530 then name else name.." override"
 end
end
function Workspace:dirty() return not State.equal(self.mode,self.baseline) end
function Workspace:setNotice(message,isError)
 self.notice.Text=message or ""
 self.notice.TextColor3=if isError then warning else Skin.muted
end
function Workspace:updateChrome()
 local pointer=self.data.publications[self.mode.id]
 self.identity.Text=if self.mode.name:find("%S") then self.mode.name else "Untitled game mode"
 self.publication.Text=status(self.mode,self.revision,pointer).."  ·  "..(if self.mode.enabled then "Enabled" else "Disabled")
  ..(if self:dirty() then "  ·  Unsaved changes" else "")
 local categories={}
 for id in self.errors do
  local category=Fields.category(id,self.schema.rules)
  if category then categories[category]=true end
 end
 for category,control in self.railButtons do
  control.Text=category..(if categories[category] then "  !" else "")
  Skin.select(control,self.category==category)
 end
 self.publish.Text=if pointer and pointer.active then "Update Publication" else "Publish"
 local dirty=self:dirty()
 self.publish.Interactable=self.revision>0 and not self.mode.archived and not dirty
 for _,control in self.lifecycleButtons or {} do control.Interactable=not dirty;Skin.refresh(control) end
 Skin.refresh(self.publish)
end
function Workspace:changed(id)
 if id then
  self.errors[id]=nil
  local row=self.rows and self.rows[id]
  if row and row.error then
   row.error.Visible=false
   if row.errorBorder then row.errorBorder:Destroy();row.errorBorder=nil end
   row.frame.Size=UDim2.new(1,0,0,row.height)
   if row.edge then row.edge:SetAttribute("Invalid",false);row.edge.Color=Skin.gold end
  end
 end
 self:updateChrome()
end
function Workspace:confirm(callback)
 if self.dialog.busy then return end
 if not self:dirty() then callback();return end
 if self.confirmation then return end
 self:setNotice("Discard the unsaved changes?",true)
 self.confirmation={}
 for _,control in {self.back,self.validate,self.save,self.publish} do control.Visible=false end
 local function restore()
  for _,control in self.confirmation do control:Destroy() end
  self.confirmation=nil
  for _,control in {self.back,self.validate,self.save,self.publish} do control.Visible=true end
  self:setNotice()
 end
 local keep=self:button(self.actions,"KeepEditing","Keep Editing",restore)
 local discard=self:button(self.actions,"DiscardChanges","Discard Changes",function() restore();callback() end)
 self.confirmation={keep,discard}
end
function Workspace:destroy()
 Skin.release(self)
 if self.rowStyle then Skin.release(self.rowStyle) end
 if self.pickerStyle then Skin.release(self.pickerStyle) end
 self.connection:Disconnect()
 self.root:Destroy()
end
function Workspace:select(category,id)
 self.scrollPositions[self.category]=self.scroll.CanvasPosition
 self.category=category
 self:render()
 local row=id and self.rows[id]
 if row then
  task.defer(function()
   if row.frame.Parent~=self.scroll then return end
   local y=row.frame.AbsolutePosition.Y-self.scroll.AbsolutePosition.Y+self.scroll.CanvasPosition.Y
   self.scroll.CanvasPosition=Vector2.new(0,math.max(0,y-8))
  end)
 end
end
function Workspace:insert(node)
 self.order+=1
 node.LayoutOrder=self.order
 return node
end
function Workspace:heading(caption)
 local heading=self:insert(label(self.scroll,caption:upper(),14,Skin.gold))
 heading.Size=UDim2.new(1,0,0,28)
end
function Workspace:help(caption)
 local description=self:insert(label(self.scroll,caption,12,Skin.muted))
 description.Size=UDim2.new(1,0,0,18)
 description.AutomaticSize=Enum.AutomaticSize.Y
end
function Workspace:row(id,height)
 local row=self:insert(frame(self.scroll,id.."Row"))
 row.Size=UDim2.new(1,0,0,height)
 local data={frame=row,height=height}
 self.rows[id]=data
 local message=self.errors[id]
 if message then
  local errorLabel=label(row,message,12,warning)
  errorLabel.Position=UDim2.fromOffset(2,height);errorLabel.Size=UDim2.new(1,-4,0,34)
  row.Size=UDim2.new(1,0,0,height+34)
  data.error=errorLabel
  data.errorBorder=outline(row,warning)
 end
 return row,data
end
function Workspace:bindField(box,edge,row,id,changed)
 row.edge=edge
 if self.errors[id] then edge.Color=warning;edge:SetAttribute("Invalid",true) end
 box:GetPropertyChangedSignal("Text"):Connect(function() changed(box.Text);self:changed(id) end)
end

function Workspace:general()
 for _,id in Fields.general do
  local isToggle=id=="enabled"
  local multiline=id=="description" or id=="instructions"
  local height=if isToggle then 34 elseif multiline then 87 else 52
  local row,data=self:row(id,height)
  local caption=label(row,Fields.label(id),13)
  caption.Size=UDim2.new(1,-50,0,21)
  if isToggle then
   local control=controlMark(row,"Enabled","Toggle",self.mode.enabled,function(value) self.mode.enabled=value;self:changed(id) end,Fields.label(id))
   control.Position=UDim2.new(1,-50,0,0);control.Size=UDim2.fromOffset(48,29)
   control.Interactable=not self.mode.archived
  else
   local value=self.mode[id] or ""
   local box,edge=field(row,id,value,multiline,true)
   box.Position=UDim2.fromOffset(0,22);box.Size=UDim2.new(1,0,0,height-25)
   self:bindField(box,edge,data,id,function(text) self.mode[id]=if id=="thumbnail" and text=="" then nil else text end)
  end
  if id=="thumbnail" then
   local preview=self:insert(make("ImageLabel",self.scroll,{Name="ThumbnailPreview",BackgroundColor3=Skin.olive,BorderSizePixel=0,
    Size=UDim2.fromOffset(128,72),ScaleType=Enum.ScaleType.Fit}))
   outline(preview)
   local function update()
    local value=self.mode.thumbnail
    preview.Visible=value~=nil and pcall(Data.asset,value)
    preview.Image=if preview.Visible then "rbxassetid://"..value else ""
   end
   row:FindFirstChild(id):GetPropertyChangedSignal("Text"):Connect(update)
   update()
  end
 end
 if not self.schema.playable then self:help("This rule schema supports authoring. Match play is unavailable.") end
 if self.revision>0 then
  self:heading("Mode management")
  self:help("These actions apply to the saved draft. Save pending edits before changing its lifecycle.")
  for _,entry in {{action="ArenaDisableMode",label="Disable Mode",message="Mode disabled."},{action="ArenaArchiveMode",label="Archive Mode",message="Mode archived."}} do
   if self.mode.archived then break end
   local operation=self:insert(self:button(self.scroll,entry.action,entry.label,function()
    self:lifecycle(entry.action,entry.message)
   end))
   operation.Size=UDim2.new(1,0,0,29)
   table.insert(self.lifecycleButtons,operation)
  end
  local duplicate=self:insert(self:button(self.scroll,"Duplicate","Duplicate as New Mode",function()
   local copy=Data.copy(self.mode)
   copy.id="";copy.name=self.mode.name:sub(1,95).." copy";copy.archived=nil;copy.enabled=false
   self:confirm(function()
    self.dialog:editMode(self.data,copy,0)
   end)
  end))
  duplicate.Size=UDim2.new(1,0,0,29)
 end
end

local function column(control,x,width,height,top)
 control.Position=UDim2.new(x,2,0,top or 0)
 control.Size=UDim2.new(width,-4,0,height)
end
local columns={{0,.40},{.40,.28},{.68,.16},{.84,.16}}
function Workspace:ruleGrid()
 local schema=self.schema.rules
 local ids=Fields.rules(self.category,schema)
 if #ids==0 then return end
 if self.category=="Combat & Equipment" and schema.projectileTanks then
  for _,entry in {{"damagePolicies","Damage policies"},{"teamTurrets","Team turret limits"}} do
   local key,caption=entry[1],entry[2]
   local button=self:insert(self:button(self.scroll,key,(if self[key] then "Hide " else "Show ")..caption,function()
    self[key]=not self[key];self:render(true)
   end))
   button.Size=UDim2.new(1,0,0,29)
  end
 end
 local header=self:insert(frame(self.scroll,"RuleColumns",Skin.olive))
 header.Size=UDim2.new(1,0,0,27)
 local narrow=self.root.AbsoluteSize.X>0 and self.root.AbsoluteSize.X<530
 local titles=if narrow then {"Setting","Default value","Host","World"} else {"Setting","Default value","Host override","World override"}
 for i,caption in titles do
  local cell=label(header,caption,if i<3 then 12 else 11,Skin.ink)
  if i>=3 then self.overrideHeadings[i-2]=cell end
  column(cell,columns[i][1],columns[i][2],27)
 end
 self:help("Host override lets a private match host change the rule. World override lets an eligible world override it.")
 for _,id in ids do
  local rule=schema[id]
  if not self.errors[id] then
   if id:match("^turret.*Team[AB]$") and not self.teamTurrets then continue end
   if (id:match("^projectile") or id:match("^collision[AT]") or id:match("^environmentTanks")) and not self.damagePolicies then continue end
  end
  if not Fields.available(self.mode,schema,id) and not self.errors[id] then continue end
  local help,unit=Fields.detail(id,rule)
  local height=if help then 61 else 36
  local row,data=self:row(id,height)
  local caption=label(row,Fields.label(id,rule)..(if unit then " ("..unit..")" else ""),12)
  column(caption,columns[1][1],columns[1][2],36)
  if help then
   local description=label(row,help,12,Skin.muted)
   description.Position=UDim2.fromOffset(2,36);description.Size=UDim2.new(1,-6,0,24)
  end
  local value=Fields.value(self.mode,id,rule)
  local function update(nextValue)
   self.mode.rules[id]=nextValue
   self:changed(id)
  end
  local input
  if rule.kind=="boolean" then
   input=controlMark(row,"Default","Toggle",value,function(on)
    update(on);self:render(true)
   end,Fields.label(id,rule))
  elseif rule.kind=="enum" then
   input=self:button(row,"Default",Fields.option(id,value),function()
    local index=table.find(rule.values,Fields.value(self.mode,id,rule)) or 0
    local nextValue=rule.values[index%#rule.values+1]
    update(nextValue)
    input.Text=Fields.option(id,nextValue)
   end)
  else
   local edge
   input,edge=field(row,"Default",tostring(value),false,true)
   self:bindField(input,edge,data,id,function(text)
    self.mode.rules[id]=if rule.kind=="integer" or rule.kind=="decimal" then (tonumber(text) or text) else text
   end)
  end
  local numeric=rule.kind=="integer" or rule.kind=="decimal"
  local compact=rule.kind~="boolean"
  column(input,columns[2][1],columns[2][2],if compact then 30 else 36,if compact then 3 else 0)
  if numeric then make("UISizeConstraint",input,{MaxSize=Vector2.new(112,30)}) end
  for i,permission in {{flag="privateOverride",name="HostOverride",host=true},{flag="worldOverride",name="WorldOverride",host=false}} do
   if not rule[permission.flag] then continue end
   local checked=Fields.permission(self.mode,id,rule,permission.host)
   local control=controlMark(row,permission.name,"Checkbox",checked,function(on)
    Fields.setPermission(self.mode,schema,id,permission.host,on)
    self:changed(id)
    self:render(true)
   end,permission.name.." / "..Fields.label(id,rule))
   column(control,columns[i+2][1],columns[i+2][2],36)
  end
 end
end
function Workspace:teams()
 local row=self:row("formats",59)
 local caption=label(row,Fields.label("formats"),13)
 caption.Size=UDim2.new(1,0,0,22)
 local formats=Fields.formatOrder(self.schema.formats)
 for index,id in formats do
  local control=self:button(row,id,Fields.format(id),function()
   local existing=table.find(self.mode.formats,id)
   if existing then table.remove(self.mode.formats,existing) else table.insert(self.mode.formats,id) end
   self:changed("formats")
   self:render(true)
  end)
  control.Position=UDim2.new((index-1)/#formats,0,0,23)
  control.Size=UDim2.new(1/#formats,-4,0,30)
  Skin.select(control,table.find(self.mode.formats,id)~=nil)
  control:SetAttribute("Checked",table.find(self.mode.formats,id)~=nil)
 end
 if not self.schema.hostileTeamsOnly then
  for _,entry in {{"Hostile","Hostile teams"},{"Allied","Allied teams"},{"Neutral","Neutral teams"}} do
   local choice=self:insert(self:button(self.scroll,"TeamRelationship",entry[2],function()
    self.mode.teamRelationship=entry[1];self:changed("formats");self:render(true)
   end))
   choice.Size=UDim2.new(1,0,0,26)
   Skin.select(choice,(self.mode.teamRelationship or "Hostile")==entry[1])
  end
 end
 local limits=self.schema.formatLimits
 if not limits then return end
 for index,format in self.mode.formats do
  if type(format)=="string" then continue end
  local id=Formats.id(format)
  local choice=self:insert(self:button(self.scroll,id,Formats.label(id),function()
   table.remove(self.mode.formats,index)
   self:changed("formats");self:render(true)
  end))
  choice.Size=UDim2.new(1,0,0,28)
  Skin.select(choice,true)
  choice:SetAttribute("Checked",true)
 end
 local function addFormat(individual)
  local limit=if individual then limits.individual else limits.perTeam
  if not limit then return end
  self:help(if individual then "No Teams • 1–"..limit.." participants"
   else "Custom format • 1–"..limit.." per team, "..limits.total.." total")
  local controls=self:insert(frame(self.scroll,"CustomFormat"))
  controls.Size=UDim2.new(1,0,0,31)
  self.pendingFormat=self.pendingFormat or {}
  local key=if individual then "individual" else "team"
  local pending=self.pendingFormat[key] or {"",""}
  self.pendingFormat[key]=pending
  local left=field(controls,"First",pending[1],false,true)
  local right=field(controls,"Second",pending[2],false,true)
  left:GetPropertyChangedSignal("Text"):Connect(function() pending[1]=left.Text end)
  right:GetPropertyChangedSignal("Text"):Connect(function() pending[2]=right.Text end)
  left.PlaceholderText=if individual then "Minimum" else "Team A"
  right.PlaceholderText=if individual then "Maximum" else "Team B"
  left.Size=UDim2.new(.29,-4,1,0)
  right.Position=UDim2.fromScale(.29,0);right.Size=left.Size
  local add=self:button(controls,"Add",if individual then "Add No Teams" else "Add Format",function()
   local a,b=tonumber(left.Text),tonumber(right.Text)
   local format=if individual then {teamSizes={},minPlayers=a,maxPlayers=b} else {teamSizes={a,b}}
   if not a or not b or not pcall(Formats.resolve,format,self.schema) then
    self:setNotice("Enter whole numbers within the supported limits.",true)
    return
   end
   local id=Formats.id(format)
   if table.find(Formats.ids(self.mode.formats),id) or (individual and self.noTeamsSelected) then
    self:setNotice("This competition format is already selected.",true)
    return
   end
   table.insert(self.mode.formats,if self.schema.formats[id] then id else format)
   self.pendingFormat[key]=nil
   self:setNotice("");self:changed("formats");self:render(true)
  end)
  add.Position=UDim2.fromScale(.58,0);add.Size=UDim2.fromScale(.42,1)
 end
 self.noTeamsSelected=false
 for _,format in self.mode.formats do
  if type(format)=="table" and #format.teamSizes==0 then self.noTeamsSelected=true;break end
 end
 addFormat(false)
 addFormat(true)
end

local policies={
 {"AnyCompatibleWorld","Any Compatible World","Any eligible world that satisfies the mode’s requirements."},
 {"AssignedWorldsOnly","Assigned Worlds Only","Only worlds explicitly assigned to this mode."},
}
function Workspace:pickAssignedWorlds(selection)
 if self.worldPicker or self.dialog.busy then return end
 local original=selection.worldIds or (selection.worldId and {selection.worldId}) or {}
 local pending=table.clone(original)
 local entries,seen={},{}
 for _,world in self.data.worlds do
  local id=world.id or world.arenaId
  if id and (not world.arenaId or not seen[world.arenaId]) then
   if world.arenaId then seen[world.arenaId]=true end
   table.insert(entries,{id=id,arenaId=world.arenaId,name=world.name,revision=world.revision})
  end
 end
 for _,id in original do if not seen[id] then table.insert(entries,{id=id,arenaId=id,name="Unavailable world"}) end end
 local overlay=frame(self.root,"AssignedWorldPicker",Skin.recess)
 overlay.Size=UDim2.fromScale(1,1);overlay.ZIndex=30;overlay.Active=true
 self.worldPicker=overlay
 local style={on=Workspace.on}
 self.pickerStyle=style
 local function pickerButton(parent,name,caption,callback)
  local control=button(parent,name,caption)
  Skin.button(style,control)
  control.Activated:Connect(callback)
  return control
 end
 local title=Skin.header(overlay,"ASSIGNED WORLDS")
 title.Position=UDim2.fromOffset(12,8);title.Size=UDim2.new(1,-24,0,28)
 local search=field(overlay,"SearchWorlds","",false,true)
 search.PlaceholderText="Search by name or world ID"
 search.Position=UDim2.fromOffset(12,44);search.Size=UDim2.new(1,-24,0,30)
 local columns=frame(overlay,"WorldColumns")
 columns.Position=UDim2.fromOffset(12,82);columns.Size=UDim2.new(1,-24,0,26)
 local list=make("ScrollingFrame",overlay,{Name="WorldResults",Position=UDim2.fromOffset(12,110),Size=UDim2.new(1,-24,1,-213),
  BackgroundColor3=Skin.recess,BorderSizePixel=0,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),
  ScrollingDirection=Enum.ScrollingDirection.Y,ScrollBarThickness=4})
 addList(list,2)
 local status=label(overlay,"",12)
 status.Name="PickerStatus"
 status.Position=UDim2.new(0,12,1,-99);status.Size=UDim2.new(1,-24,0,58)
 local function close()
  self.worldPicker=nil
  Skin.release(style);self.pickerStyle=nil
  overlay:Destroy()
 end
 local cancel=pickerButton(overlay,"Cancel","Cancel",close)
 cancel.Position=UDim2.new(1,-202,1,-37);cancel.Size=UDim2.fromOffset(76,29)
 local accept=pickerButton(overlay,"UseSelectedWorlds","Use Selected Worlds",function()
  close()
  if State.equal(original,pending) then return end
  self.mode.selection={policy="AssignedWorldsOnly",worldIds=pending}
  self:changed("selection");self:render(true)
 end)
 accept.Position=UDim2.new(1,-120,1,-37);accept.Size=UDim2.fromOffset(108,29)
 local key,ascending="name",true
 local function refresh()
  local count=#pending
  local matches=Rows.search(entries,search.Text,key,ascending)
  status.Text=if #entries==0 then "No saved or published worlds."
   elseif #matches==0 then "No worlds match your search."
   else string.format("%d selected · %d shown",count,#matches)
  return matches
 end
 local function render()
  for _,row in list:GetChildren() do if row:IsA("GuiObject") then row:Destroy() end end
  for index,world in refresh() do
   local row=button(list,"AssignedWorldRow","")
   row.Size=UDim2.new(1,-5,0,32);row.LayoutOrder=index
   Skin.button({on=function(_,signal,handler) return signal:Connect(handler) end},row)
   local display=world
   if not world.arenaId then
    display=table.clone(world)
    display.name=world.name.." · Arena setup needed"
   end
   Rows.fill(row,display)
   row:SetAttribute("NeedsArenaSetup",world.arenaId==nil)
   local function selected()
    local assigned=world.arenaId~=nil and table.find(pending,world.arenaId)~=nil
    Skin.select(row,assigned)
    row:SetAttribute("Assigned",assigned)
   end
   selected()
   row.Activated:Connect(function()
    if not world.arenaId then
     status.Text="“"..world.name.."” needs Arena setup. Open it in World Editor, then go to World → Arena Configuration and click Save Arena configuration. Reopen Games to assign it."
     return
    end
    local at=table.find(pending,world.arenaId)
    if at then table.remove(pending,at) else table.insert(pending,world.arenaId) end
    selected();refresh()
   end)
  end
 end
 for _,column in Rows.columns do
  local caption,x,width,id=table.unpack(column)
  local control=pickerButton(columns,id,caption,function()
   ascending=if key==id then not ascending else true
   key=id;render()
  end)
  control.Position=UDim2.new(x,0,0,0);control.Size=UDim2.new(width,-2,1,0)
 end
 search:GetPropertyChangedSignal("Text"):Connect(render)
 render()
end

function Workspace:worlds()
 local selection=self.mode.selection
 local legacy=selection.policy=="RequiredWorld"
 local policy=if legacy then "AssignedWorldsOnly" else selection.policy
 for _,info in policies do
  local current=policy==info[1]
  local row=if current then self:row("selection",48) else self:insert(frame(self.scroll,"PolicyRow"))
  if not current then row.Size=UDim2.new(1,0,0,48) end
  local radio=controlMark(row,info[1],"Radio",current,function()
   self.selectionCache[policy]=selection
   self.mode.selection=self.selectionCache[info[1]] or {policy=info[1],worldIds=if info[1]=="AssignedWorldsOnly" then {} else nil}
   self:changed("selection")
   self:render(true)
  end,info[2],true)
  radio.Size=UDim2.new(1,0,0,48)
  local caption=label(row,info[2],13)
  caption.Position=UDim2.fromOffset(29,0);caption.Size=UDim2.new(1,-29,0,21)
  local detail=label(row,info[3],12,Skin.muted)
  detail.Position=UDim2.fromOffset(29,21);detail.Size=UDim2.new(1,-29,0,27)
 end
 if selection.policy=="AnyCompatibleWorld" then return end
 self:heading("Assigned worlds")
 if legacy then
  self:help("This older assignment uses its published world for live matches. Changing the assignment removes that restriction.")
 end
 local assigned=selection.worldIds or (selection.worldId and {selection.worldId}) or {}
 local names={}
 for _,world in self.data.worlds do if world.arenaId then names[world.arenaId]=world.name end end
 local selected={}
 for _,id in assigned do table.insert(selected,names[id] or id) end
 local picker=self:insert(self:button(self.scroll,"ChooseAssignedWorlds","Choose Worlds…",function() self:pickAssignedWorlds(selection) end))
 picker.Size=UDim2.new(1,0,0,31)
 if #selected==0 then self:help("No worlds selected.")
 else
  self:help("Selected worlds")
  for _,name in selected do
   local row=self:insert(label(self.scroll,name,13))
   row.Name="AssignedWorldSummary"
   row.Size=UDim2.new(1,0,0,22)
   row.AutomaticSize=Enum.AutomaticSize.Y
  end
 end
end

function Workspace:newGoalId(list)
 local used={}
 for _,goal in list do used[goal.id]=true end
 local index=1
 while used["goal_"..index] do index+=1 end
 return "goal_"..index
end

function Workspace:goalControls()
 local function control(name,caption,callback)
  local button=self:insert(self:button(self.scroll,name,caption,callback))
  button.Size=UDim2.new(1,0,0,27)
  return button
 end
 local function change()
  self:changed("goals");self:render(true)
 end
 local tabs={"Goals","World Objectives","Competitive Records"}
 local page=self.goalPage or tabs[1]
 local row=self:row("goals",25)
 label(row,page,13).Size=UDim2.fromScale(1,1)
 local tabsRow=self:insert(frame(self.scroll,"GoalSections"))
 tabsRow.Size=UDim2.new(1,0,0,29)
 for index,tab in tabs do
  local choice=self:button(tabsRow,"GoalSection",tab,function() self.goalPage=tab;self:render(false) end)
  choice.Position=UDim2.new((index-1)/#tabs,0,0,0);choice.Size=UDim2.new(1/#tabs,-3,1,0)
  Skin.select(choice,page==tab)
 end
 if page=="Goals" then
 local handlers=self.schema.goalHandlers or {}
 local list=self.mode.goals
 if list==nil and self.schema.defaultDestructionScoring then
  list={{id="destruction_points",kind="DestructionPoints",name="Tank destruction scoring",description="",scope="EachTeam",parameters={},endsMatch=false}}
 end
 list=list or {}
 local function goalText(goal)
  local params=goal.parameters or {}
  local detail=goal.description
  if detail=="" then
   if goal.kind=="ReachCheckpoints" then
    detail=(params.direction or "Forward").." • "..Objectives.checkpointRepetition(params).." • "..(params.points or 0).." points per crossing"
   elseif goal.kind=="ZoneEntryScoring" then
    detail=(params.points or 1).." points per entry • "..(params.recipient or "OpposingTeam")
   elseif goal.kind=="ZoneOccupancy" then
    detail=(params.condition or "DistinctZones").." • "..(params.duration or 3).." seconds"
   end
  end
  return if detail~="" then goal.name.." — "..detail else goal.name
 end
 local function move(index,target)
  local candidate=table.clone(list)
  candidate[index],candidate[target]=candidate[target],candidate[index]
  local seen={}
  for _,item in candidate do
   for _,id in item.dependsOn or {} do
    if not seen[id] then self:setNotice("Keep prerequisite goals before the goals that depend on them.",true);return end
   end
   seen[item.id]=true
  end
  self.mode.goals=candidate
  if self.selectedGoal==index then self.selectedGoal=target
  elseif self.selectedGoal==target then self.selectedGoal=index end
  change()
 end
 local summaries={}
 local scoringIndex
 local objectiveCount=0
 local function neighbor(index,direction)
  local target=index+direction
  while list[target] and list[target].kind=="DestructionPoints" do target+=direction end
  return if list[target] then target else nil
 end
 for index,goal in list do
  if goal.kind=="DestructionPoints" then scoringIndex=index;continue end
  objectiveCount+=1
  local line=self:insert(frame(self.scroll,"GoalListRow"))
  line.Size=UDim2.new(1,0,0,34)
  local summary=label(line,goalText(goal),13)
  summary.Name="GoalSummary"
  summary.TextWrapped=false;summary.TextTruncate=Enum.TextTruncate.AtEnd
  summary.Size=UDim2.new(1,-156,1,0)
  summary.TextColor3=if self.selectedGoal==index then Skin.gold else Skin.ink
  summaries[index]=summary
  local edit=self:button(line,"EditGoal","Edit",function()
   self.selectedGoal=index;self.pickingGoal=false;self:render(true)
  end)
  edit.Position=UDim2.new(1,-151,0,2);edit.Size=UDim2.fromOffset(49,30)
  Skin.select(edit,self.selectedGoal==index)
  local function icon(name,caption,image,x,enabled,callback)
   local item=button(line,name,caption)
   Skin.button(self.rowStyle,item,{icon=image,iconOnly=true})
   item.Position=UDim2.new(1,x,0,2);item.Size=UDim2.fromOffset(31,30)
   item.Interactable=enabled
   Skin.refresh(item)
   item.Activated:Connect(function() if item.Interactable then callback() end end)
   return item
  end
  local before,after=neighbor(index,-1),neighbor(index,1)
  local up=icon("MoveGoalUp","↑","down",-99,before~=nil,function() move(index,before) end)
  for _,part in up:GetChildren() do if part:IsA("ImageLabel") then part.Rotation=180 end end
  icon("MoveGoalDown","↓","down",-66,after~=nil,function() move(index,after) end)
  icon("DeleteGoal","Delete","delete",-33,true,function()
   for _,other in list do
    local at=other.dependsOn and table.find(other.dependsOn,goal.id)
    if at then table.remove(other.dependsOn,at) end
   end
   table.remove(list,index)
   self.mode.goals=list
   if self.selectedGoal==index then self.selectedGoal=nil
   elseif self.selectedGoal and self.selectedGoal>index then self.selectedGoal-=1 end
   change()
  end)
 end
 control("AddGoal","Add a Goal",function()
  self.pickingGoal=not self.pickingGoal
  if self.pickingGoal then self.selectedGoal=nil end
  self:render(true)
 end)
 if self.pickingGoal then
  local kinds={}
  for kind in handlers do if kind~="DestructionPoints" then table.insert(kinds,kind) end end
  table.sort(kinds,function(a,b) return handlers[a].name<handlers[b].name end)
  for _,kind in kinds do
   local handler=handlers[kind]
   control("ChooseGoal_"..kind,handler.name,function()
    local parameters={}
    for id,parameter in handler.parameters do parameters[id]=parameter.default end
     table.insert(list,{id=self:newGoalId(list),kind=kind,name=handler.name,description="",
     scope=handler.defaultScope or "Everyone",parameters=parameters,endsMatch=kind~="ZoneEntryScoring"})
    self.mode.goals=list;self.selectedGoal=#list;self.pickingGoal=false;change()
   end)
  end
 end
 local goal=list[self.selectedGoal]
 if goal then
  local function input(key,caption,current,update,multiline)
   self:help(caption)
   local box=field(self.scroll,key,tostring(current),multiline==true,true)
   self:insert(box);box.Size=UDim2.new(1,0,0,if multiline then 70 else 29)
   box:GetPropertyChangedSignal("Text"):Connect(function()
    self.mode.goals=list;update(box.Text)
    summaries[self.selectedGoal].Text=goalText(goal)
    self:changed("goals")
   end)
  end
  input("GoalName","Goal name",goal.name,function(value) goal.name=value end)
  input("GoalDescription","Objective description",goal.description,function(value) goal.description=value end,true)
  local scopes={{"TeamA","Team A"},{"TeamB","Team B"},{"EachTeam","Each team"},{"EachParticipant","Each participant"},{"Everyone","All participants"}}
  for _,scope in scopes do
   if goal.kind=="ReachCheckpoints" and scope[1]=="Everyone" then continue end
   local choice=control("GoalScope",scope[2],function() self.mode.goals=list;goal.scope=scope[1];change() end)
   Skin.select(choice,goal.scope==scope[1])
  end
  if goal.kind=="ZoneEntryScoring" then
   self:help("Link a Scoring Zone requirement below. Bind its placed markers in the world's Arena Configuration. Scoring does not require tank destruction.")
  end
  local schema=handlers[goal.kind].parameters
  local parameterIds={}
  for id in schema do table.insert(parameterIds,id) end
  table.sort(parameterIds)
  local valueLabels={Forward="Forward only",Reverse="Reverse only",Both="Both directions",
   Individual="Individual",Team="Team",IndividualAndTeam="Individual and team",Single="Single completion",
   AnyTeam="Any team",TeamA="Team A",TeamB="Team B",EnteringTeam="Entering player's team",OpposingTeam="Opposing team",
   OnceMatch="Once per match",OnceDeployment="Once per deployment",Rearm="Repeat after exiting",
   Any="Any eligible participant",Minimum="Minimum distinct participants",EveryEligible="Every eligible participant",
   AllZones="Every required zone",DistinctZones="Different participants in every zone",ResetTo="Reset to checkpoint",
   NewAttempt="Show the new attempt",Preserve="Preserve progress"}
  local extras={completionPolicy=true,allowBots=true,allowInactive=true,allowDisconnected=true,allowDestroyed=true,
   onDestroyed=true,onRespawn=true,onZone=true,onOutside=true,onOutOfOrder=true,onReverse=true,resetCheckpoint=true}
  if goal.kind=="ReachCheckpoints" or goal.kind=="ZoneOccupancy" then
   control("ObjectivePolicies",if self.objectivePolicies==goal.id then "Hide advanced policies" else "Show advanced policies",function()
    self.objectivePolicies=if self.objectivePolicies==goal.id then nil else goal.id
    self:render(true)
   end)
  end
  for _,id in parameterIds do
   local params=goal.parameters
   if extras[id] and (goal.kind=="ReachCheckpoints" or goal.kind=="ZoneOccupancy") and self.objectivePolicies~=goal.id then continue end
   if goal.kind=="ReachCheckpoints" and id=="progressScope" and goal.scope=="EachParticipant" then continue end
   if goal.kind=="ReachCheckpoints" and id=="resetCheckpoint" then
    local used=false
    for _,value in params do if value=="ResetTo" then used=true;break end end
    if not used then continue end
   end
   if id=="finishCount" and not (goal.endsMatch or params.completeGoal) then continue end
   if id=="decayRate" and params.interruption~="Decay" then continue end
   if id=="cooldown" and params.repeatPolicy~="Rearm" then continue end
   if id=="minimum" and params.condition=="Any" then continue end
   if goal.kind=="DestroyTargets" and ((id=="count" and params.condition~="Count")
    or (id=="healthPercent" and params.condition~="Health") or (id=="preserveSeconds" and params.condition~="Preserve")
    or (id=="points" and params.condition=="Preserve")) then continue end
   if goal.kind=="ReachCheckpoints" and id=="repeatable" then continue end
   if goal.kind=="ZoneEntryScoring" and id=="outsideTime" and goal.parameters.repeatPolicy~="Rearm" then continue end
   local parameter=schema[id]
   local value=if id=="repetition" and goal.kind=="ReachCheckpoints" then Objectives.checkpointRepetition(goal.parameters) else goal.parameters[id]
   if value==nil then value=parameter.default end
   if parameter.kind=="boolean" then
    control("GoalParameter_"..id,parameter.label.." • "..(if value then "Yes" else "No"),function()
     goal.parameters[id]=not value
     if id=="completeGoal" and value and goal.kind=="ReachCheckpoints" then goal.endsMatch=false;goal.finishOutcome=nil end
     change()
    end)
   elseif parameter.kind=="enum" then
    local choice=control("GoalParameter_"..id,parameter.label.." • "..(valueLabels[value] or value),function()
     local index=table.find(parameter.values,value) or 0
     goal.parameters[id]=parameter.values[index%#parameter.values+1]
     if id=="repetition" and goal.parameters.repetition=="Alternating" then goal.parameters.direction="Both" end
     change()
    end)
    if id=="direction" and goal.kind=="ReachCheckpoints" and Objectives.checkpointRepetition(goal.parameters)=="Alternating" then
     choice.Interactable=false
     Skin.refresh(choice)
    end
   else
    input(id,parameter.label,value,function(text) goal.parameters[id]=tonumber(text) or text end)
   end
  end
  if goal.kind~="ReachCheckpoints" or goal.parameters.completeGoal~=false then
  control("GoalFinish",if goal.endsMatch then "Goal contributes to match completion" else "Goal tracks progress only",function()
   self.mode.goals=list;goal.endsMatch=not goal.endsMatch
   if not goal.endsMatch then goal.finishOutcome=nil end
   change()
  end)
  end
  if goal.endsMatch then
   control("GoalOutcome","On match completion • "..(goal.finishOutcome or "Victory"),function()
    goal.finishOutcome=if goal.finishOutcome=="Defeat" then "Victory" else "Defeat";change()
   end)
  end
  if #list>1 then
   self:help("Prerequisites must be earlier in the list. Every assigned participant scope must finish a prerequisite.")
   for index=1,self.selectedGoal-1 do
    local previous=list[index]
    if previous.kind=="DestructionPoints" then continue end
    local toggle=control("GoalPrerequisite",previous.name,function()
     local requirements=goal.dependsOn or {}
     local at=table.find(requirements,previous.id)
     if at then table.remove(requirements,at) else table.insert(requirements,previous.id) end
     goal.dependsOn=requirements;change()
    end)
    Skin.select(toggle,table.find(goal.dependsOn or {},previous.id)~=nil)
   end
  end
  local specification=handlers[goal.kind].objectives
  for _,objective in if specification then self.mode.objectiveRequirements or {} else {} do
   if not table.find(specification.capabilities,objective.capability)
    or (specification.cardinalities and not specification.cardinalities[objective.cardinality]) then continue end
   local toggle=control("GoalObjective",objective.name,function()
    local references=goal.objectives or {}
    local at=table.find(references,objective.id)
    if at then table.remove(references,at) else table.insert(references,objective.id) end
    goal.objectives=references;change()
   end)
   Skin.select(toggle,table.find(goal.objectives or {},objective.id)~=nil)
  end
  control("DuplicateGoal","Duplicate Goal",function()
   local copy=Data.copy(goal)
   copy.id=self:newGoalId(list);copy.name=goal.name:sub(1,95).." copy"
   table.insert(list,copy);self.selectedGoal=#list;change()
  end)
 end
 if objectiveCount>0 then
  self:heading("Completion")
  for _,entry in {{"ALL","All finish goals"},{"ANY","Any finish goal"},{"SEQUENTIAL","Finish goals in order"}} do
   local choice=control("Composition",entry[2],function() self.mode.goalComposition=entry[1];change() end)
   Skin.select(choice,(self.mode.goalComposition or "ALL")==entry[1])
  end
  if not self.schema.hostileTeamsOnly then
   control("GoalOutcome",if self.mode.goalOutcome=="SharedMission" then "Shared mission outcome" else "Outcome by participant scope",function()
    self.mode.goalOutcome=if self.mode.goalOutcome=="SharedMission" then "ByScope" else "SharedMission";change()
   end)
  end
 end
 if handlers.DestructionPoints then
  self:heading("Scoring Rules")
  self:help("Set how tank destructions affect the scoreboard.")
  local toggleRow=self:insert(frame(self.scroll,"DestructionScoring"))
  toggleRow.Size=UDim2.new(1,0,0,29)
  local caption=label(toggleRow,"Tank destruction scoring",13)
  caption.Size=UDim2.new(1,-54,1,0)
  local toggle=controlMark(toggleRow,"Toggle","Toggle",scoringIndex~=nil,function(enabled)
   if enabled then
    table.insert(list,{id=self:newGoalId(list),kind="DestructionPoints",name="Tank destruction scoring",
     description="",scope="EachTeam",parameters={},endsMatch=false})
   else
    local removed=table.remove(list,scoringIndex)
    for _,goal in list do
     local at=goal.dependsOn and table.find(goal.dependsOn,removed.id)
     if at then table.remove(goal.dependsOn,at) end
    end
    if self.selectedGoal and self.selectedGoal>scoringIndex then self.selectedGoal-=1 end
   end
   self.mode.goals=list;change()
  end,"Tank destruction scoring")
  toggle.Position=UDim2.new(1,-50,0,0);toggle.Size=UDim2.fromOffset(48,29)
  if scoringIndex then self:ruleGrid() end
 end
 return
 end
 if page=="World Objectives" then
 self:heading("World objective requirements")
 self:help("Add a requirement here. Then open World Settings → Arena Configuration → Objective Bindings to pick named assets on the saved map.")
 local objectives=self.mode.objectiveRequirements or {}
 for index,objective in objectives do
  self:help(objective.name.." • "..Objectives.capabilities[objective.capability].." • "..Objectives.targetLabel(objective))
  if objective.cardinality~="One" and objective.capability~="Checkpoint" then
   local countRow=self:insert(frame(self.scroll,"ObjectiveMinimumRow"))
   countRow.Size=UDim2.new(1,0,0,29)
   label(countRow,"Minimum targets",13).Size=UDim2.new(1,-74,1,0)
   local current=objective.minimum or 1
   local count=field(countRow,"ObjectiveMinimum_"..objective.id,tostring(current),false,true)
   count.Position=UDim2.new(1,-70,0,0);count.Size=UDim2.fromOffset(70,29)
   count.FocusLost:Connect(function()
    local nextCount=tonumber(count.Text)
    if not nextCount or nextCount%1~=0 or nextCount<1 or nextCount>64 then
     count.Text=tostring(current)
     self:setNotice("Enter a minimum of 1–64 targets.",true)
     return
    end
    count.Text=tostring(nextCount)
    if nextCount==current then return end
    current=nextCount
    objective.minimum=nextCount
    self:setNotice("")
    self:changed("goals")
   end)
  end
  control("RemoveObjective","Remove "..objective.name,function() table.remove(objectives,index);change() end)
 end
 local pending=self.objectiveInput or {name="",minimum="",capability=1,cardinality=1}
 self.objectiveInput=pending
 local name=field(self.scroll,"ObjectiveName",pending.name,false,true)
 name:GetPropertyChangedSignal("Text"):Connect(function() pending.name=name.Text end)
 self:insert(name);name.Size=UDim2.new(1,0,0,29);name.PlaceholderText="New objective name"
 local capabilities={"Destructible","Destination","Checkpoint","Finish","ScoringZone","OccupancyZone"}
 local cardinalities={"One","Many","Ordered","Group"}
 local capabilityIndex,cardinalityIndex=pending.capability,pending.cardinality
 local minimum=field(self.scroll,"MinimumTargets",pending.minimum,false,true)
 minimum:GetPropertyChangedSignal("Text"):Connect(function() pending.minimum=minimum.Text end)
 self:insert(minimum);minimum.Size=UDim2.new(1,0,0,29);minimum.PlaceholderText="Minimum targets (defaults to 1)"
 minimum.Visible=cardinalities[cardinalityIndex]~="One"
 local function targetKind()
  local capability=capabilities[capabilityIndex]
  return if capability=="Destructible" or capability=="ScoringZone" or capability=="OccupancyZone" then "Many"
   elseif capability=="Checkpoint" then (if cardinalityIndex==3 then "Ordered" else "Route") else cardinalities[cardinalityIndex]
 end
 local function targetLabel()
  return Objectives.targetLabel({capability=capabilities[capabilityIndex],cardinality=targetKind()})
 end
 local typeButton,cardinalityButton
 local function updateTargets()
  cardinalityButton.Text=targetLabel()
  cardinalityButton.Interactable=capabilities[capabilityIndex]~="Destructible" and capabilities[capabilityIndex]~="ScoringZone" and capabilities[capabilityIndex]~="OccupancyZone"
  minimum.Visible=targetKind()~="One" and capabilities[capabilityIndex]~="Checkpoint"
 end
 typeButton=control("ObjectiveCapability",Objectives.capabilities[capabilities[capabilityIndex]],function()
  capabilityIndex=capabilityIndex%#capabilities+1
  pending.capability=capabilityIndex
  typeButton.Text=Objectives.capabilities[capabilities[capabilityIndex]]
  updateTargets()
 end)
 cardinalityButton=control("ObjectiveCardinality",targetLabel(),function()
  cardinalityIndex=if capabilities[capabilityIndex]=="Checkpoint" then (if cardinalityIndex==3 then 1 else 3) else cardinalityIndex%#cardinalities+1
  pending.cardinality=cardinalityIndex
  updateTargets()
 end)
 updateTargets()
 control("AddObjective","Add Objective Requirement",function()
  if not name.Text:find("%S") or #name.Text>100 then self:setNotice("Enter an objective name of 1–100 characters.",true);return end
  local used={}
  for _,item in objectives do used[item.id]=true end
  local index=1
  while used["objective_"..index] do index+=1 end
  local capability,cardinality=capabilities[capabilityIndex],targetKind()
  if cardinality=="Ordered" and capability~="Checkpoint" then self:setNotice("Ordered targets require race checkpoints.",true);return end
  local count=if minimum.Visible and minimum.Text~="" then tonumber(minimum.Text) else nil
  if minimum.Visible and minimum.Text~="" and (not count or count%1~=0 or count<1 or count>64) then
   self:setNotice("Enter a minimum of 1–64 targets.",true);return
  end
  table.insert(objectives,{id="objective_"..index,name=name.Text,capability=capability,cardinality=cardinality,minimum=if capability=="Checkpoint" then 2 else count})
  self.mode.objectiveRequirements=objectives
  self.objectiveInput=nil
  self:setNotice("");change()
 end)
 return
 end
 self:heading("Competitive records")
 self:help("Official competitive matches only. Record storage is not available yet.")
 local records=self.mode.competitiveRecords or {metric="HighestScore",personalBest=false,leaderboard=false}
 for _,entry in {{"HighestScore","Highest score"},{"FastestCompletion","Fastest successful completion"},{"LongestSurvival","Longest survival"},{"MostObjectives","Most objectives completed"}} do
  local choice=control("RecordMetric",entry[2],function() records.metric=entry[1];self.mode.competitiveRecords=records;change() end)
  Skin.select(choice,records.metric==entry[1])
 end
 for _,entry in {{"personalBest","Personal bests"},{"leaderboard","Global leaderboard"}} do
  local row=self:insert(frame(self.scroll,"RecordOption"))
  row.Size=UDim2.new(1,0,0,26)
  local mark=controlMark(row,entry[1],"Checkbox",records[entry[1]],function(on)
   records[entry[1]]=on;self.mode.competitiveRecords=records;self:changed("goals")
  end,entry[2],true)
  mark.Size=UDim2.fromScale(1,1)
  local caption=label(row,entry[2],13)
  caption.Position=UDim2.fromOffset(29,0);caption.Size=UDim2.new(1,-29,1,0)
 end
end

function Workspace:render(keepScroll)
 local scroll=self.scroll
 local selected=GuiService.SelectedObject
 local previousRow,previousControl
 if selected and selected.Parent and selected:IsDescendantOf(scroll) then
  previousRow=selected.Parent.Name
  previousControl=selected.Name
 end
 if self.rowStyle then Skin.release(self.rowStyle) end
 self.rowStyle={on=Workspace.on}
 self.buildingRows=true
 local position=if keepScroll then scroll.CanvasPosition else self.scrollPositions[self.category] or Vector2.zero
 for _,control in scroll:GetChildren() do if control:IsA("GuiObject") then control:Destroy() end end
 self.rows={};self.lifecycleButtons={};self.overrideHeadings={};self.order=0
 self:heading(self.category)
 if self.category=="General" then self:general()
 elseif self.category=="World Selection" then self:worlds()
 else
  if self.category=="Teams & Players" then self:teams() end
  if self.category=="Goals" then
   self:goalControls()
  else self:ruleGrid() end
 end
 if self.category=="World Selection" and self.validation then
  self:heading("World compatibility")
  self:help(self.validation)
 end
 scroll.CanvasPosition=position
 self.buildingRows=false
 if previousControl then
  local row=scroll:FindFirstChild(previousRow)
  local control=row and row:FindFirstChild(previousControl)
  GuiService.SelectedObject=if control and control.Selectable then control else self.railButtons[self.category]
 end
 self:updateChrome()
end

function Workspace:showErrors(errors)
 self.errors=errors
 for _,category in Fields.categories do
  local ordered=if category=="General" then Fields.general
   elseif category=="World Selection" then {"selection"} elseif category=="Teams & Players" then {"formats"} elseif category=="Goals" then {"goals"} else {}
  ordered=table.clone(ordered)
  for _,id in Fields.rules(category,self.schema.rules) do table.insert(ordered,id) end
  for _,id in ordered do
   if errors[id] then
    self:setNotice("Review the marked fields.",true)
    self:select(category,id)
    return
   end
  end
 end
end
function Workspace:request(action,payload,success)
 if self.dialog.busy then return end
 self:setNotice("Working…")
 self.dialog:send(action,payload,success,nil,function(message)
  local id,explanation=Fields.serverError(message,self.schema.rules)
  if id then self:showErrors({[id]=explanation}) else self:setNotice(explanation,true) end
 end)
end
function Workspace:check()
 local errors=Fields.errors(self.mode,self.schema.rules)
 if next(errors) then self:showErrors(errors);return false end
 self.errors={}
 self:updateChrome()
 return true
end
function Workspace:validateDraft()
 if not self:check() then return end
 self:request("ArenaValidateMode",{mode=Data.copy(self.mode)},function(response)
  local lines={}
  for _,world in response.worlds do
   local entries={world.name}
   if world.error then table.insert(entries,world.error) end
   local formats=world.status and world.status.formats or {}
   for _,id in Fields.formatOrder(formats) do
    local format=formats[id]
    local detail=({automatic="Automatically compatible",assigned="Explicitly assigned",compatible="Compatible",
     missingConfiguration="Missing configuration",incompatible="Incompatible",disabled="Disabled"})[format.status] or "Compatibility checked"
    if #format.issues>0 then detail..=" · "..table.concat(format.issues,"; ") end
    table.insert(entries,Fields.format(id).." · "..detail)
   end
   table.insert(lines,table.concat(entries,"\n"))
  end
  local _,info=Fields.serverError(if #lines>0 then table.concat(lines,"\n\n") else "No configured Arena worlds to check.",self.schema.rules)
  self.validation=info
  self:setNotice("Configuration is valid. See World Selection for compatibility.")
  if self.category=="World Selection" then self:render(true) end
 end)
end
function Workspace:saveDraft()
 if not self:check() then return end
 local submitted=Data.copy(self.mode)
 self:request("ArenaSaveMode",{mode=submitted,revision=self.revision},function(response)
  local draft=response.draft
  self.revision=draft.revision
  self.baseline=Data.copy(draft.value)
  if State.equal(self.mode,submitted) then self.mode=Data.copy(draft.value)
  else self.mode.id=draft.value.id end
  self:setNotice("Draft saved.")
  self:render(true)
 end)
end
function Workspace:lifecycle(action,message)
 if self:dirty() then self:setNotice("Save pending changes first.",true);return end
 local pointer=self.data.publications[self.mode.id]
 self:request(action,{id=self.mode.id,revision=self.revision,publicationRevision=pointer and pointer.revision or 0},function(result)
  if result.publication then
   self.data.publications[self.mode.id]=result.publication
   self:updateChrome()
   self:setNotice(message)
  else self.dialog:openGames(message,true) end
 end)
end

return Workspace
