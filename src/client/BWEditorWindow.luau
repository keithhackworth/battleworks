-- Pointer-only title-bar dragging. Does not compete with editing/gameplay keys.
local Window={}
function Window.attach(gui,frame,handle,connect)
 local UIS=game:GetService("UserInputService")
 local drag
 local function finish()drag=nil end
 local function clamp(point)
  local viewport,size=gui.AbsoluteSize,frame.AbsoluteSize
  local origin=gui.AbsolutePosition or Vector2.zero
  return Vector2.new(math.clamp(point.X,origin.X,origin.X+math.max(0,viewport.X-size.X)),
   math.clamp(point.Y,origin.Y,origin.Y+math.max(0,viewport.Y-size.Y)))
 end
 connect(gui:GetPropertyChangedSignal("AbsoluteSize"),function()
  finish()
  if not frame.Visible then return end
  local position=frame.Position
  local current=frame.AbsolutePosition
  local safe=clamp(current)
  frame.Position=UDim2.new(position.X.Scale,position.X.Offset+safe.X-current.X,
   position.Y.Scale,position.Y.Offset+safe.Y-current.Y)
 end)
 connect(handle.InputBegan,function(input)
  local kind=input.UserInputType
  if not frame.Visible or(kind~=Enum.UserInputType.MouseButton1 and kind~=Enum.UserInputType.Touch)then return end
  drag={input=input,touch=kind==Enum.UserInputType.Touch,pointer=input.Position,position=frame.Position,origin=frame.AbsolutePosition}
 end)
 connect(UIS.InputChanged,function(input)
  if not drag then return end
  if (drag.touch and input~=drag.input)or(not drag.touch and input.UserInputType~=Enum.UserInputType.MouseMovement)then return end
  local delta=input.Position-drag.pointer
  local safe=clamp(drag.origin+Vector2.new(delta.X,delta.Y))
  frame.Position=UDim2.new(drag.position.X.Scale,drag.position.X.Offset+safe.X-drag.origin.X,
   drag.position.Y.Scale,drag.position.Y.Offset+safe.Y-drag.origin.Y)
 end)
 connect(UIS.InputEnded,function(input)
  if drag and ((drag.touch and input==drag.input)or(not drag.touch and input.UserInputType==Enum.UserInputType.MouseButton1))then finish()end
 end)
 connect(UIS.WindowFocusReleased,finish)
 return {stop=finish}
end
return Window
