local Style=require(script.Parent.Parent.InteractionStyle)
local Theme=require(script.Parent.Parent.Theme)
local M,S=Style.metrics,Style.spacing
local Controls={}

function Controls.create(parent,class,properties)
 local item=Instance.new(class)
 for key,value in properties or {} do item[key]=value end
 item.Parent=parent
 return item
end
local make=Controls.create

function Controls.padding(parent,x,y)
 make(parent,"UIPadding",{
  PaddingLeft=UDim.new(0,x),PaddingRight=UDim.new(0,x),
  PaddingTop=UDim.new(0,y),PaddingBottom=UDim.new(0,y),
 })
end

function Controls.stack(parent,gap,horizontal)
 return make(parent,"UIListLayout",{
  SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,gap),
  FillDirection=if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
 })
end

function Controls.text(parent,value,token,tone)
 local item=make(parent,"TextLabel",{
  Text=value,BackgroundTransparency=1,TextWrapped=true,Size=UDim2.fromScale(1,0),
  AutomaticSize=Enum.AutomaticSize.Y,TextXAlignment=Enum.TextXAlignment.Left,
 })
 Style.text(item,token or "Body",Style.palette(parent)[tone or "TextPrimary"])
 return item
end

function Controls.button(parent,label,variant,activate,options)
 options=options or {}
 local palette=Style.palette(parent)
 local height=if options.touch then M.touch elseif options.size=="Compact" then M.compact
  elseif options.size=="Large" then M.large else M.control
 local button=make(parent,"TextButton",{
  Name=label,Text=label,AutoButtonColor=false,TextWrapped=false,Size=UDim2.fromOffset(0,height),
  AutomaticSize=Enum.AutomaticSize.X,
 })
 Style.text(button,options.token or "ButtonLabel")
 Controls.padding(button,if height==M.compact then M.compactButtonPadding else M.buttonPadding,
  if options.multiline then S.xs else 0)
 make(button,"UISizeConstraint",{
  MinSize=Vector2.new(if options.touch then M.touch else 0,height),
  MaxSize=Vector2.new(math.huge,if options.multiline then math.huge else height),
 })
 local edge=Style.surface(button,palette.Card,palette.ControlBorder,M.controlRadius)
 if options.icon and variant=="Icon" then
  local icon=options.icon(button,M.largeIcon)
  if icon.Image~="" then
   button.TextTransparency=1;button.AutomaticSize=Enum.AutomaticSize.None
   button.Size=UDim2.fromOffset(height,height)
   icon.AnchorPoint=Vector2.new(.5,.5);icon.Position=UDim2.fromScale(.5,.5)
  else icon:Destroy() end
 end
 local enabled,focused=true,false
 local function repaint()
  local state=if not enabled then "Disabled" elseif options.preview then options.preview else Style.buttonState(button)
  button.BackgroundColor3,button.TextColor3=Style.buttonColors(palette,variant,state)
  local focus=enabled and (focused or state=="Focus")
  edge.Color=if focus then palette.Focus else palette.ControlBorder
  edge.Thickness=if focus then M.focusBorder else M.border
 end
 local function enable(value)
  enabled=value
  if not enabled then focused=false end
  button.Active=value;button.Selectable=value;button.Interactable=value
  repaint()
 end
 button:GetPropertyChangedSignal("GuiState"):Connect(repaint)
 button.SelectionGained:Connect(function() focused=true;repaint() end)
 button.SelectionLost:Connect(function() focused=false;repaint() end)
 button.Activated:Connect(function() if enabled and activate then activate(button) end end)
 enable(not options.disabled and options.preview~="Disabled")
 return button,enable,function(nextVariant) variant=nextVariant;repaint() end
end

function Controls.selectionRow(parent,label,selected,activate,leadingIcon,multiline)
 local button=Controls.button(parent,label,if selected then "Selection" else "Secondary",activate,
  {size="Large",multiline=multiline})
 button.AutomaticSize=if multiline then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
 button.Size=UDim2.new(1,0,0,if multiline then 0 else M.large)
 button.TextWrapped=true
 button.TextXAlignment=Enum.TextXAlignment.Left
 if leadingIcon then
  local image=leadingIcon(button,M.largeIcon)
  local inset=M.buttonPadding+M.largeIcon+S.xs
  for _,child in button:GetChildren() do
   if child:IsA("UIPadding") then child.PaddingLeft=UDim.new(0,inset) end
  end
  image.Position=UDim2.new(0,M.buttonPadding-inset,.5,-M.largeIcon/2)
  image.ImageColor3=Style.palette(button).PrimaryAction
 end
 return button
end

function Controls.tooltip(anchor,message)
 local palette=Style.palette(anchor)
 local tip=make(anchor,"Frame",{Position=UDim2.new(1,S.sm,0,0),Size=UDim2.fromOffset(160,0),
  AutomaticSize=Enum.AutomaticSize.Y,ZIndex=10,Visible=false})
 Style.surface(tip,palette.Panel,palette.ControlBorder,M.controlRadius)
 Controls.padding(tip,S.sm,S.sm)
 Controls.text(tip,message,"Caption").ZIndex=tip.ZIndex+1
 local hovered,focused=false,false
 anchor.MouseEnter:Connect(function() hovered=true;tip.Visible=true end)
 anchor.MouseLeave:Connect(function() hovered=false;tip.Visible=focused end)
 anchor.SelectionGained:Connect(function() focused=true;tip.Visible=true end)
 anchor.SelectionLost:Connect(function() focused=false;tip.Visible=hovered end)
 return tip
end

function Controls.scroll(parent,horizontal)
 local palette=Style.palette(parent)
 local axis=if horizontal then Enum.AutomaticSize.X else Enum.AutomaticSize.Y
 return make(parent,"ScrollingFrame",{
  BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.fromOffset(0,0),
  AutomaticCanvasSize=axis,ScrollingDirection=if horizontal then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
  ScrollBarThickness=M.scrollbar,ScrollBarImageColor3=palette.ControlBorder,
  VerticalScrollBarInset=Enum.ScrollBarInset.ScrollBar,
  HorizontalScrollBarInset=Enum.ScrollBarInset.ScrollBar,
 })
end

local function section(parent,heading,kind,padding,gap)
 local palette=Style.palette(parent)
 local frame=Controls.column(parent,gap)
 Style.surface(frame,palette[kind],palette.Border,M.cardRadius)
 Controls.padding(frame,padding,padding)
 if heading then Controls.text(frame,heading,"Heading3") end
 return frame
end

function Controls.card(parent,heading)
 return section(parent,heading,"Card",M.cardPadding,M.labelGap)
end

function Controls.secondsUntil(deadline)
 local now=if workspace.GetServerTimeNow then workspace:GetServerTimeNow() else os.time()
 return math.max(0,math.ceil(deadline-now))
end

function Controls.countdown(parent,heading)
 local card=Controls.card(parent,heading)
 card.Name="CountdownCard"
 local number=Controls.text(card,"","Countdown")
 number.Name="Countdown"
 number.TextXAlignment=Enum.TextXAlignment.Center
 return card,number
end

function Controls.panel(parent,heading)
 return section(parent,heading,"Panel",M.panelPadding,M.formGap)
end

function Controls.toolbarButton(parent,label,variant,activate,touch)
 return Controls.button(parent,label,variant,activate,{size="Compact",touch=touch})
end

-- Small geometric symbols use the same native renderer in both themes.
local function strokes(parent,color,kind)
 local mark=make(parent,"Frame",{Size=UDim2.fromOffset(M.icon,M.icon),BackgroundTransparency=1})
 local function line(x,y,length,rotation)
  local part=make(mark,"Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(x,y),
   Size=UDim2.fromOffset(length,M.focusBorder),Rotation=rotation})
  Style.fill(part,color)
 end
 if kind=="Check" then line(.34,.62,6,45);line(.59,.49,10,-45)
 elseif kind=="Down" then line(.38,.49,6,45);line(.62,.49,6,-45)
 elseif kind=="Danger" then line(.5,.5,10,45);line(.5,.5,10,-45)
 else
  line(.5,.38,7,90);line(.5,.75,M.focusBorder,0)
 end
 return mark
end

function Controls.status(parent,kind,message)
 local row=Controls.column(parent,0)
 local mark=strokes(row,assert(Theme.semantic[kind],kind),if kind=="Success" then "Check" else kind)
 mark.Position=UDim2.fromOffset(0,S.xs)
 local label=Controls.text(row,message,"Body")
 label.Position=UDim2.fromOffset(M.icon+S.sm,0)
 label.Size=UDim2.new(1,-M.icon-S.sm,0,0)
 label.Name=kind
 return row,label
end

function Controls.notification(parent,kind,message)
 local banner=Controls.card(parent)
 Controls.status(banner,kind,message)
 Controls.button(banner,"Dismiss","Secondary",function() banner:Destroy() end,{touch=true})
 return banner
end

function Controls.field(parent,label,value,touch,helper)
 local block=make(parent,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
 local palette=Style.palette(block)
 Controls.stack(block,M.labelGap)
 Controls.text(block,label,"FieldLabel")
 local field=make(block,"TextBox",{
  Name=label,Text=value,ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left,
  Size=UDim2.new(1,0,0,if touch then M.touch else M.field),Selectable=true,
 })
 Style.text(field,"Body")
 local edge=Style.surface(field,palette.Input,palette.ControlBorder,M.controlRadius)
 Controls.padding(field,S.md,0)
 local function focus()
  local active=field:IsFocused() or game:GetService("GuiService").SelectedObject==field
  edge.Color=if active then palette.Focus else palette.ControlBorder
  edge.Thickness=if active then M.focusBorder else M.border
 end
 field.Focused:Connect(focus);field.FocusLost:Connect(focus)
 field.SelectionGained:Connect(focus);field.SelectionLost:Connect(focus)
 if helper then Controls.text(block,helper,"Caption","TextSecondary") end
 return field,block
end

function Controls.checkbox(parent,label,value,changed,touch)
 local paint
 local button=Controls.button(parent,"","Secondary",function()
  value=not value
  paint()
  changed(value)
 end,{touch=touch})
 local palette=Style.palette(parent)
 local row=make(button,"Frame",{BackgroundTransparency=1,Size=UDim2.new(0,0,1,0),AutomaticSize=Enum.AutomaticSize.X})
 button.BackgroundTransparency=1
 local outline=button:FindFirstChildOfClass("UIStroke")
 outline.Transparency=1
 button.SelectionGained:Connect(function() outline.Transparency=0 end)
 button.SelectionLost:Connect(function() outline.Transparency=1 end)
 local layout=Controls.stack(row,S.sm,true)
 layout.VerticalAlignment=Enum.VerticalAlignment.Center
 local box=make(row,"Frame",{Size=UDim2.fromOffset(M.checkbox,M.checkbox)})
 Style.surface(box,palette.Input,palette.ControlBorder,M.controlRadius)
 local mark=strokes(box,palette.Focus,"Check")
 local caption=Controls.text(row,"","FieldLabel")
 caption.Size=UDim2.fromOffset(0,0);caption.AutomaticSize=Enum.AutomaticSize.XY;caption.TextWrapped=false
 paint=function()
  mark.Visible=value
  caption.Text=label
  button.Name=label..(if value then " (checked)" else " (unchecked)")
 end
 paint()
 return button
end

function Controls.dropdown(parent,label,choices,index,changed,touch)
 local column=make(parent,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
 Controls.stack(column,M.labelGap)
 Controls.text(column,label,"FieldLabel")
 local list
 local opener=Controls.button(column,choices[index],"Secondary",function()
  list.Visible=not list.Visible
 end,{touch=touch})
 opener.AutomaticSize=Enum.AutomaticSize.None
 opener.Size=UDim2.new(1,0,0,if touch then M.touch else M.field)
 opener.TextXAlignment=Enum.TextXAlignment.Left
 local caret=strokes(opener,Style.palette(parent).TextPrimary,"Down")
 caret.AnchorPoint=Vector2.new(1,.5);caret.Position=UDim2.fromScale(1,.5)
 list=Controls.card(column)
 list.Visible=false
 for _,choice in choices do
  Controls.button(list,choice,"Secondary",function()
   opener.Text=choice
   local gui=game:GetService("GuiService")
   if gui.SelectedObject and gui.SelectedObject:IsDescendantOf(list) then gui.SelectedObject=opener end
   list.Visible=false
   changed(choice)
  end,{touch=touch})
 end
 return column
end

function Controls.slider(parent,label,value,step,changed,touch,format,committed)
 local card=Controls.card(parent,label)
 local palette=Style.palette(parent)
 local reading=Controls.text(card,"","Telemetry")
 reading.TextXAlignment=Enum.TextXAlignment.Right
 local track=make(card,"TextButton",{Text="",AutoButtonColor=false,Selectable=false,
  Size=UDim2.new(1,0,0,if touch then M.touch else M.control)})
 Style.surface(track,palette.Input,palette.ControlBorder,M.controlRadius)
 local fill=make(track,"Frame",{AnchorPoint=Vector2.new(0,.5),Position=UDim2.fromScale(0,.5),
  BackgroundColor3=palette.Selection,BorderSizePixel=0})
 local thumb=make(track,"Frame",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(M.icon,M.icon)})
 Style.surface(thumb,palette.Focus,palette.ControlBorder,M.cardRadius)
 local inset=M.icon/2
 local function set(nextValue,notify)
  value=math.clamp(nextValue,0,1)
  if notify then value=changed(value) or value end
  fill.Size=UDim2.new(value,inset*(1-2*value),0,S.sm)
  thumb.Position=UDim2.new(value,inset*(1-2*value),.5,0)
  reading.Text=if format then format(value) else string.format("%d%%",math.round(value*100))
 end
 local input=game:GetService("UserInputService")
 local pointer
 local function point(x)
  if track.AbsoluteSize.X>0 then set(math.round((x-track.AbsolutePosition.X-inset)/math.max(1,track.AbsoluteSize.X-2*inset)/step)*step,true) end
 end
 track.InputBegan:Connect(function(event)
  if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then
   pointer=event;point(event.Position.X)
  end
 end)
 local moving=input.InputChanged:Connect(function(event)
  if pointer and (pointer==event or (pointer.UserInputType==Enum.UserInputType.MouseButton1
   and event.UserInputType==Enum.UserInputType.MouseMovement)) then point(event.Position.X) end
 end)
 local ended=input.InputEnded:Connect(function(event)
  if event~=pointer then return end
  pointer=nil
  if committed then committed(value) end
 end)
 track.Destroying:Connect(function() moving:Disconnect();ended:Disconnect() end)
 local row=Controls.toolbar(card)
 Controls.toolbarButton(row,"Decrease","Secondary",function() set(value-step,true);if committed then committed(value) end end,touch)
 Controls.toolbarButton(row,"Increase","Secondary",function() set(value+step,true);if committed then committed(value) end end,touch)
 set(value,false)
 return card,function(nextValue) set(nextValue,false) end
end

function Controls.tabUnderline(button,selected)
 local palette=Style.palette(button)
 local line=make(button,"Frame",{Name="SelectedUnderline",AnchorPoint=Vector2.new(0,1),
  Position=UDim2.fromScale(0,1),Size=UDim2.new(1,0,0,M.focusBorder),Visible=selected})
 Style.fill(line,if palette==Theme.palettes.Military then palette.PrimaryAction else palette.Focus)
 return line
end

-- The two panes own their scrolling and remain mounted when compact navigation changes.
function Controls.masterDetail(parent)
 local root=make(parent,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
 local master,detail=Controls.scroll(root),Controls.scroll(root)
 master.Name="MasterList"
 detail.Name="DetailList"
 for _,pane in {master,detail} do
  Style.surface(pane,Style.palette(root).Panel,Style.palette(root).ControlBorder,M.controlRadius)
  Controls.padding(pane,S.md,S.md)
  Controls.stack(pane,S.sm)
 end
 local function present(compact,showDetail)
  master.Visible=not compact or not showDetail
  detail.Visible=not compact or showDetail
  master.Size=if compact then UDim2.fromScale(1,1) else UDim2.new(.39,-S.sm,1,0)
  detail.Position=if compact then UDim2.fromOffset(0,0) else UDim2.fromScale(.39,0)
  detail.Size=if compact then UDim2.fromScale(1,1) else UDim2.fromScale(.61,1)
 end
 return root,master,detail,present
end

function Controls.tabs(parent,names,selected,onSelect,touch)
 local states,buttons,enabled={},{},{}
 local function selectTab(name)
  for other,update in states do update(if other==name then "Selection" else "Secondary") end
 end
 for _,name in names do
  local button,enable,paint=Controls.button(parent,name,if selected==name then "Selection" else "Secondary",function()
   selectTab(name)
   onSelect(name)
  end,{touch=touch,size="Compact",token="TabLabel"})
  local selectedLine=Controls.tabUnderline(button,selected==name)
  buttons[name],enabled[name]=button,enable
  states[name]=function(variant)
   paint(variant)
   selectedLine.Visible=variant=="Selection"
  end
 end
 return buttons,selectTab,enabled
end

function Controls.column(parent,gap)
 local pane=make(parent,"Frame",{BackgroundTransparency=1,Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
 if gap and gap>0 then Controls.stack(pane,gap) end
 return pane
end

function Controls.toolbar(parent,trailing)
 local row=Controls.column(parent)
 local layout=Controls.stack(row,M.buttonGap,true)
 layout.Wraps=true
 layout.HorizontalAlignment=if trailing then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
 layout.VerticalAlignment=Enum.VerticalAlignment.Center
 return row,layout
end

function Controls.columnCount(width,minimum,gap,limit)
 return math.clamp(math.floor((width+gap)/(minimum+gap)),1,limit)
end

function Controls.grid(parent,minimum,height,limit)
 local grid=Controls.column(parent)
 local layout=make(grid,"UIGridLayout",{SortOrder=Enum.SortOrder.LayoutOrder,CellPadding=UDim2.fromOffset(M.cardGap,M.cardGap)})
 local function measure()
  local count=Controls.columnCount(grid.AbsoluteSize.X,minimum,M.cardGap,limit)
  layout.FillDirectionMaxCells=count
  layout.CellSize=UDim2.new(1/count,-M.cardGap*(count-1)/count,0,height)
 end
 grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
 measure()
 return grid
end

function Controls.split(parent,firstMin,secondMin,share)
 local row=Controls.column(parent)
 local arrangement=Controls.stack(row,M.cardGap,true)
 local first,second=Controls.column(row,M.cardGap),Controls.column(row,M.cardGap)
 second.LayoutOrder=1
 local function measure()
  local width=row.AbsoluteSize.X
  local stacked=width<firstMin+secondMin+M.cardGap
  arrangement.FillDirection=if stacked then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
  if stacked then
   first.Size=UDim2.fromScale(1,0);second.Size=UDim2.fromScale(1,0)
  else
   local available=width-M.cardGap
   local left=math.clamp(math.floor(available*share),firstMin,available-secondMin)
   first.Size=UDim2.fromScale(left/width,0)
   second.Size=UDim2.new(1-left/width,-M.cardGap,0,0)
  end
 end
 row:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
 measure()
 return first,second
end

function Controls.allocation(parent,segments)
 local palette=Style.palette(parent)
 local series=Controls.column(parent,M.labelGap)
 local track=make(series,"Frame",{Size=UDim2.new(1,0,0,M.checkbox),ClipsDescendants=true})
 Style.surface(track,palette.Input,palette.ControlBorder,M.controlRadius)
 local total=0
 local pieces={}
 for _,device in segments do
  local segment=make(track,"Frame")
  Style.fill(segment,assert(Theme.semantic[device.color],device.color))
  table.insert(pieces,segment)
 end
 local used=Controls.text(series,"","Telemetry")
 local legend=Controls.grid(series,145,M.compact,4)
 local labels={}
 for index,device in segments do
  local entry=make(legend,"Frame",{LayoutOrder=index,BackgroundTransparency=1})
  local swatch=make(entry,"Frame",{Position=UDim2.fromOffset(0,S.xs),Size=UDim2.fromOffset(M.icon,M.icon)})
  Style.surface(swatch,Theme.semantic[device.color],palette.ControlBorder,M.controlRadius)
  local caption=Controls.text(entry,"","Caption")
  caption.Position=UDim2.fromOffset(M.icon+S.sm,S.xs)
  caption.Size=UDim2.new(1,-M.icon-S.sm,0,0)
  labels[index]=caption
 end
 local function update(values)
  total=0
  for index,entry in segments do
   local value=values[index]
   local piece=pieces[index]
   piece.Position=UDim2.fromScale(total,0);piece.Size=UDim2.fromScale(value,1)
   labels[index].Text=string.format("%s  %d%%",entry.name,math.round(value*100))
   total+=value
  end
  used.Text=string.format("%d%% allocated / 100%% capacity",math.round(total*100))
 end
 local initial={}
 for index,entry in segments do initial[index]=entry.value end
 update(initial)
 return series,update
end

return Controls
