local Controls=require(script.Parent.Controls)
local Style=require(script.Parent.Parent.InteractionStyle)
local Theme=require(script.Parent.Parent.Theme)
local GuiService=game:GetService("GuiService")
local Input=game:GetService("UserInputService")
local M,S=Style.metrics,Style.spacing
local make=Controls.create
local Windows={}
local modalSerial=0

local function clampPosition(shell,parent,x,y)
 shell.Position=UDim2.fromOffset(
  math.clamp(x,0,math.max(0,parent.AbsoluteSize.X-shell.AbsoluteSize.X)),
  math.clamp(y,0,math.max(0,parent.AbsoluteSize.Y-shell.AbsoluteSize.Y))
 )
end

function Windows.open(parent,options)
 local modal=options.kind=="Modal"
 local palette=Style.palette(parent)
 local previous=GuiService.SelectedObject
 local previousField=Input:GetFocusedTextBox()
 local overlay=make(parent,"Frame",{Name=options.name or options.kind,Size=UDim2.fromScale(1,1),Visible=true,Active=true,
  BackgroundColor3=Theme.semantic.Backdrop,
  BackgroundTransparency=if modal then 1-Theme.backdropOpacity else 1,
  BorderSizePixel=0,ZIndex=options.overlayZIndex or (if modal then 20 else 1),
 })
 if modal and previousField then previousField:ReleaseFocus() end
 local shell=make(overlay,"Frame",{Name=options.title,AnchorPoint=Vector2.new(.5,.5),
  Position=UDim2.fromScale(.5,.5),
  Size=UDim2.new(1,-S.lg,1,-S.lg),Active=true,
 })
 if modal then
  shell.SelectionGroup=true
  shell.SelectionBehaviorUp=Enum.SelectionBehavior.Stop
  shell.SelectionBehaviorDown=Enum.SelectionBehavior.Stop
  shell.SelectionBehaviorLeft=Enum.SelectionBehavior.Stop
  shell.SelectionBehaviorRight=Enum.SelectionBehavior.Stop
 end
 make(shell,"UISizeConstraint",{MaxSize=Vector2.new(if modal then M.modalWidth else (options.width or 1024),
  if modal then 380 else 820)})
 Style.surface(shell,palette.Window,palette.Border,M.windowRadius)
 local connections={}
 local function connect(event,callback)
  table.insert(connections,event:Connect(callback))
 end
 local window={root=overlay,frame=shell}
 local closed=false
 local function finish(restore)
  if closed then return end
  closed=true
  for _,connection in connections do connection:Disconnect() end
  if restore and modal then
   if previous and previous.Parent and previous.Selectable then GuiService.SelectedObject=previous end
   if previousField and previousField.Parent and previousField.Visible then previousField:CaptureFocus() end
  end
  if options.closed then options.closed() end
 end
 function window:close(restoreFocus)
  if closed then return end
  finish(restoreFocus~=false)
  overlay:Destroy()
 end
 overlay.Destroying:Connect(function() finish(false) end)
 local function dismiss()
  if options.cancel then options.cancel(window) else window:close() end
 end
 local titleHeight=if options.touch then math.max(M.title,M.touch+S.xs) else M.title
 local titleBar=make(shell,"Frame",{Size=UDim2.new(1,0,0,titleHeight),Active=true})
 Style.surface(titleBar,palette.Panel,palette.Border,M.windowRadius)
 local title=Controls.text(titleBar,options.title,"WindowTitle")
 title.Position=UDim2.fromOffset(M.windowPadding,0)
 title.Size=UDim2.new(1,-104,1,0);title.AutomaticSize=Enum.AutomaticSize.None
 local close=Controls.button(titleBar,"Close","Secondary",dismiss,{touch=options.touch})
 close.AnchorPoint=Vector2.new(1,.5);close.Position=UDim2.new(1,-S.sm,.5,0)
 local firstAction
 if options.actions and #options.actions>0 then
  local footer=make(shell,"Frame",{AnchorPoint=Vector2.new(0,1),Position=UDim2.fromScale(0,1),
   Size=UDim2.fromScale(1,0),AutomaticSize=Enum.AutomaticSize.Y})
  Style.surface(footer,palette.Panel,palette.Border,M.windowRadius)
  Controls.padding(footer,M.windowPadding,S.sm)
  local actions=Controls.toolbar(footer,true)
  for _,action in options.actions do
   local button=Controls.button(actions,action.label,action.variant,function() action.run(window) end,{touch=options.touch})
   firstAction=firstAction or button
  end
  make(footer,"UISizeConstraint",{MinSize=Vector2.new(0,M.footer)})
  window.footer=footer
 end
 local content=make(shell,"Frame",{BackgroundTransparency=1})
 window.content=content
 local tabs
 if options.tabs then
  tabs=Controls.scroll(shell,true)
  tabs.Position=UDim2.new(0,M.windowPadding,0,titleHeight+S.xs)
  tabs.Size=UDim2.new(1,-2*M.windowPadding,0,(if options.touch then M.touch else M.compact)+M.scrollbar)
  Controls.stack(tabs,M.buttonGap,true)
  window.tabs=tabs
 end
 local toolbar
 if options.toolbar then
  toolbar=Controls.toolbar(shell)
  toolbar.Position=UDim2.fromOffset(M.windowPadding,titleHeight+S.xs+(if tabs then tabs.Size.Y.Offset+S.xs else 0))
  toolbar.Size=UDim2.new(1,-2*M.windowPadding,0,0)
  window.toolbar=toolbar
 end
 local function layout()
  local top=titleHeight+M.windowPadding+(if tabs then tabs.Size.Y.Offset+S.xs else 0)
   +(if toolbar then toolbar.AbsoluteSize.Y+S.xs else 0)
  local bottom=(if window.footer then window.footer.AbsoluteSize.Y else 0)+M.windowPadding
  content.Position=UDim2.new(0,M.windowPadding,0,top)
  content.Size=UDim2.new(1,-2*M.windowPadding,1,-top-bottom)
 end
 if toolbar then connect(toolbar:GetPropertyChangedSignal("AbsoluteSize"),layout) end
 if window.footer then connect(window.footer:GetPropertyChangedSignal("AbsoluteSize"),layout) end
 layout()
 if modal then
  if previous then GuiService.SelectedObject=firstAction or close end
  -- Keep selection within the active modal even when a different UI changes it.
  connect(GuiService:GetPropertyChangedSignal("SelectedObject"),function()
   local selected=GuiService.SelectedObject
   if selected and not selected:IsDescendantOf(shell) then GuiService.SelectedObject=firstAction or close end
  end)
 end
 if modal then
  local actions=game:GetService("ContextActionService")
  modalSerial+=1
  local binding="BattleWorksModalDismiss"..modalSerial
  actions:BindActionAtPriority(binding,function(_,state)
   if state==Enum.UserInputState.Begin then dismiss() end
   return Enum.ContextActionResult.Sink
  end,false,Enum.ContextActionPriority.High.Value,Enum.KeyCode.Escape,Enum.KeyCode.ButtonB)
  table.insert(connections,{Disconnect=function() actions:UnbindAction(binding) end})
 end
 if options.draggable and not modal then
  local pointer,origin,position
  local moved=false
  titleBar.InputBegan:Connect(function(event)
   if event.UserInputType~=Enum.UserInputType.MouseButton1 and event.UserInputType~=Enum.UserInputType.Touch then return end
   pointer=event;origin=event.Position;position=shell.AbsolutePosition-overlay.AbsolutePosition
  end)
  connect(Input.InputChanged,function(event)
   if not pointer or (event~=pointer and (pointer.UserInputType~=Enum.UserInputType.MouseButton1
    or event.UserInputType~=Enum.UserInputType.MouseMovement)) then return end
   shell.AnchorPoint=Vector2.zero
   local delta=event.Position-origin
   clampPosition(shell,overlay,position.X+delta.X,position.Y+delta.Y)
   moved=true
  end)
  connect(Input.InputEnded,function(event) if event==pointer then pointer=nil end end)
  connect(overlay:GetPropertyChangedSignal("AbsoluteSize"),function()
   if moved then clampPosition(shell,overlay,shell.Position.X.Offset,shell.Position.Y.Offset) end
  end)
 end
 return window
end

return Windows
