local UIS=game:GetService("UserInputService")
local GuiService=game:GetService("GuiService")
local Shared=game.ReplicatedStorage.Shared
local Command=require(Shared.InputCommand)
local Components=require(Shared.VehicleComponents)
local Mouse=require(script.Parent.MouseAim)
local Targets=require(script.Parent.AimTargetSelector)
local Provider={};Provider.__index=Provider
function Provider.new(restoreFocus)
 local self=setmetatable({held={},focused=true,active=false,mouseMode="Mouse Points",delta=Vector2.zero,armed=false},Provider)
 UIS.InputBegan:Connect(function(input,processed)
  local key=input.KeyCode
  if not self.focused and restoreFocus and not processed and input.UserInputType==Enum.UserInputType.Keyboard and not UIS:GetFocusedTextBox()
   and (key==Enum.KeyCode.W or key==Enum.KeyCode.A or key==Enum.KeyCode.S or key==Enum.KeyCode.D or key==Enum.KeyCode.N) then
   -- Studio can deliver the first key after a viewport resize without WindowFocused.
   self.focused=true
   restoreFocus()
  end
  if not self.active and not self.externalOrbit then return end
  if input.KeyCode==Enum.KeyCode.LeftAlt or input.KeyCode==Enum.KeyCode.RightAlt then self.freeCursor=true;self:reset();self:cursor();return end
  if processed or self.uiBlocked or self.freeCursor then return end
  if input.UserInputType==Enum.UserInputType.MouseButton2 then
   self.orbiting=true;self.delta=Vector2.zero;self:cursor();return
  end
  if not self.active then return end
  self.held[input.KeyCode]=true;self.held[input.UserInputType]=true
 end)
 UIS.InputChanged:Connect(function(input,processed)
  if (self.active or self.externalOrbit) and self.focused and (self.orbiting or not processed) and not self.uiBlocked and not self.freeCursor and input.UserInputType==Enum.UserInputType.MouseMovement then
   if self.orbiting then self.orbitDelta=(self.orbitDelta or Vector2.zero)+Vector2.new(input.Delta.X,input.Delta.Y)
   elseif self.active then self.delta+=Vector2.new(input.Delta.X,input.Delta.Y) end
  end
 end)
 UIS.InputEnded:Connect(function(input)
  self.held[input.KeyCode]=nil;self.held[input.UserInputType]=nil
  if input.UserInputType==Enum.UserInputType.MouseButton2 then self.orbiting=false;self:cursor()end
  if input.KeyCode==Enum.KeyCode.LeftAlt or input.KeyCode==Enum.KeyCode.RightAlt then self.freeCursor=false;self:reset();self:cursor()end
 end)
 UIS.WindowFocusReleased:Connect(function()self.focused=false;self.freeCursor=false;self:reset();self:cursor()end)
 UIS.WindowFocused:Connect(function()self.focused=true;self:cursor()end)
 UIS.TextBoxFocused:Connect(function()self:reset();self:cursor()end)
 return self
end
function Provider:cursor()
 local direct=self.active and self.mouseMode=="Mouse Direct" and not self.zoneCursor
 local lock=self.focused and (direct or (self.orbiting and (self.active or self.externalOrbit))) and not self.freeCursor and not self.uiBlocked and not UIS:GetFocusedTextBox()
 if lock and not self.locked then self.oldBehavior=UIS.MouseBehavior;self.oldIcon=UIS.MouseIconEnabled;self.locked=true end
 if lock then
  UIS.MouseBehavior=if direct then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.LockCurrentPosition
  UIS.MouseIconEnabled=false
 elseif self.locked then UIS.MouseBehavior=self.oldBehavior or Enum.MouseBehavior.Default;UIS.MouseIconEnabled=self.oldIcon~=false;self.locked=false end
end
function Provider:reset()self.held={};self.delta=Vector2.zero;self.center=nil;self.armed=false;self.recenter=false;self.orbiting=false;self.orbitDelta=Vector2.zero end
function Provider:setExternalOrbit(enabled)
 if self.externalOrbit==enabled then return end
 self.externalOrbit=enabled
 if not enabled and not self.active then self:reset();self:cursor()end
end
function Provider:takeOrbitDelta()
 local delta=self.orbitDelta or Vector2.zero
 self.orbitDelta=Vector2.zero
 return delta
end
function Provider:setMode(mode)
 assert(table.find(Mouse.Modes,mode),"Unknown mouse aiming mode")
 self.mouseMode=mode;self:reset();self:cursor()
end
function Provider:setUIBlocked(blocked)self.uiBlocked=blocked;self:reset();self:cursor()end
function Provider:setZoneCursor(enabled)
 if (self.zoneCursor==true)==enabled then return end
 self.zoneCursor=enabled;self.delta=Vector2.zero;self:cursor()
end
function Provider:setActive(active)self.active=active;self.freeCursor=false;self:reset();self:cursor()end
function Provider:sample(camera,context,dt)
 local command=Command.neutral();self:cursor()
 if not self.active or not self.focused or self.uiBlocked or self.freeCursor or UIS:GetFocusedTextBox()then self.delta=Vector2.zero;return command end
 local function down(key)return if self.held[key]then 1 else 0 end
 command.throttle=down(Enum.KeyCode.W)-down(Enum.KeyCode.S);command.steer=down(Enum.KeyCode.A)-down(Enum.KeyCode.D)
 if self.orbiting then return command end
 command.fire=self.held[Enum.UserInputType.MouseButton1]==true
 if self.zoneCursor and self.mouseMode=="Mouse Direct" then self.delta=Vector2.zero;return command end
 local mouse=UIS:GetMouseLocation()+GuiService:GetInsetArea(Enum.ScreenInsets.None).Min
 if self.mouseMode=="Mouse Points"then
  command.aimMode="World"
  local ray=camera:ScreenPointToRay(mouse.X,mouse.Y)
  local arena=workspace.FindFirstChild and workspace:FindFirstChild("Arena")
  command.aim=Targets.select(workspace,arena,ray,context and context.id)
 elseif self.mouseMode=="Mouse Direct"then
  local state=context and context.state
  local speed=if state then Components.get(state).Turret.TraverseSpeed*(state.turretPerformance or 1)else Components.get("Boomer").Turret.TraverseSpeed
  command.turretX,command.turretY=Mouse.direct(self.delta,dt or 1/30,math.max(speed,.001))
 else
  self.center=self.center or camera.ViewportSize/2
  if self.recenter then
   local viewport=camera.ViewportSize
   local mx,my=math.min(Mouse.DeadZone,viewport.X/2),math.min(Mouse.DeadZone,viewport.Y/2)
   self.center=Vector2.new(math.clamp(mouse.X,mx,viewport.X-mx),math.clamp(mouse.Y,my,viewport.Y-my))
   self.armed=(mouse-self.center).Magnitude<=Mouse.DeadZone;self.recenter=false
  end
  if (mouse-self.center).Magnitude<=Mouse.DeadZone then self.armed=true end
  if self.armed then command.turretX,command.turretY=Mouse.joystick(mouse,self.center)end
  self.pointer=mouse
 end
 self.delta=Vector2.zero
 return command
end
return Provider
