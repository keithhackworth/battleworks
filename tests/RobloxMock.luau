-- Minimal deterministic stand-ins, not an emulator of Roblox layout or input dispatch.
local os = table.clone(os)
local function signal()
	local listeners = {}
	return {
		Connect = function(_, callback)
			local item = { callback = callback, connected = true }; table.insert(listeners, item)
			return { Disconnect = function()
    if not item.connected then return end
    item.connected = false
    local index = table.find(listeners,item)
    if index then table.remove(listeners,index) end
    item.callback = nil
   end }
		end,
		Fire = function(_, ...)
			for _, item in table.clone(listeners) do if item.connected then item.callback(...) end end
		end,
	}
end
local function vectorType(kind)
	local mt = {}
	local function new(x, y, z) return setmetatable({ X = x, Y = y, Z = z or 0, kind = kind }, mt) end
	mt.__index = function(v, key)
		if key == "Magnitude" then return math.sqrt(v.X ^ 2 + v.Y ^ 2 + v.Z ^ 2) end
		if key == "Unit" then return v / v.Magnitude end
		if key == "Lerp" then return function(a,b,t) return a+(b-a)*t end end
		if key == "Dot" then return function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
		if key == "Cross" then return function(a,b) return new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end end
	end
	mt.__add = function(a, b) return new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
	mt.__sub = function(a, b) return new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
	mt.__mul = function(a, b) return new(a.X * b, a.Y * b, a.Z * b) end
	mt.__div = function(a, b) return new(a.X / b, a.Y / b, a.Z / b) end
	return { new = new, zero = new(0, 0, 0), one = new(1, 1, 1) }
end
local Vector2, Vector3 = vectorType("Vector2"), vectorType("Vector3")
local originalTypeof = typeof
local function typeof(value) return if type(value) == "table" and value.kind then value.kind else originalTypeof(value) end
local Enum = setmetatable({}, { __index = function(self, key)
	local values = setmetatable({}, { __index = function(_, name) return name end }); rawset(self, key, values); return values
end })
local Font = {fromName=function(name,weight) return {Family=name,Weight=weight} end}
local UDim = { new = function(scale, offset) return { Scale = scale, Offset = offset } end }
local UDim2 = { new = function(xs, xo, ys, yo) return { X = UDim.new(xs, xo), Y = UDim.new(ys, yo) } end }
UDim2.fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end
UDim2.fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end
local NumberRange = {new=function(a,b) return {Min=a,Max=b or a} end}
local NumberSequenceKeypoint={new=function(t,v,e) return {Time=t,Value=v,Envelope=e or 0} end}
local NumberSequence={new=function(points) return {Keypoints=points} end}
local ColorSequence={new=function(a,b) return {Start=a,End=b} end}
local TweenInfo = { new = function(...) return {...} end }
local colorMethods = {}
function colorMethods:ToHex()
 return string.format("%02X%02X%02X",self[1],self[2],self[3])
end
function colorMethods:ToHSV()
 local r,g,b=self[1]/255,self[2]/255,self[3]/255
 local high,low=math.max(r,g,b),math.min(r,g,b)
 local delta=high-low
 local h=if delta==0 then 0 elseif high==r then (g-b)/delta
  elseif high==g then 2+(b-r)/delta else 4+(r-g)/delta
 return (h/6)%1,if high==0 then 0 else delta/high,high
end
local colorMeta={__index=colorMethods}
function colorMethods:Lerp(other,alpha)
 local result={}
 for index=1,3 do result[index]=self[index]+(other[index]-self[index])*alpha end
 return setmetatable(result,colorMeta)
end
local Color3 = {
 new=function(r,g,b) return setmetatable({(r or 0)*255,(g or 0)*255,(b or 0)*255},colorMeta) end,
 fromRGB=function(r,g,b) return setmetatable({r,g,b},colorMeta) end,
}
function Color3.fromHSV(h,s,v)
 local function channel(offset)
  local k=(offset+h*6)%6
  return math.round(255*v*(1-s*math.max(0,math.min(k,4-k,1))))
 end
 return Color3.fromRGB(channel(5),channel(3),channel(1))
end
local Instance = {}
local instanceEvents={__index=function(object,key)
 if key=="DescendantAdded" or key=="DescendantRemoving" then
  local event=signal();rawset(object,key,event);return event
 end
end}
function Instance.new(class)
	local object = { ClassName = class, AbsoluteSize = Vector2.new(640, 320), AbsolutePosition = Vector2.zero,
		InputBegan = signal(), InputEnded = signal(), Activated = signal(), Destroying = signal(), ChildAdded = signal(), children = {}, properties = {}, Enabled = true }
 if class=="BindableEvent" then
  object.Event=signal()
  function object.Event:Wait()
   local waiting=coroutine.running()
   local connection
   connection=self:Connect(function(...)
    connection:Disconnect()
    assert(coroutine.resume(waiting,...))
   end)
   return coroutine.yield()
  end
  function object:Fire(...) self.Event:Fire(...) end
 end
 if class=="TextBox" then
  object.FocusLost=signal();object.Focused=signal();object.SelectionGained=signal();object.SelectionLost=signal()
  function object:IsFocused() return self.capturedFocus and not self.releasedFocus end
 end
 if class=="TextButton" then
  object.MouseEnter=signal(); object.MouseLeave=signal(); object.SelectionGained=signal(); object.SelectionLost=signal()
  object.MouseButton1Down=signal();object.MouseButton1Up=signal()
 end
	function object:GetAttribute(key) return (self.attributes or {})[key] end
	function object:SetAttribute(key, value) self.attributes = self.attributes or {}; self.attributes[key] = value end
	function object:GetPropertyChangedSignal(key)
		if not self.properties[key] then self.properties[key] = signal() end
		return self.properties[key]
	end
	function object:GetAttributes() return table.clone(self.attributes or {}) end
 function object:GetAttributeChangedSignal(key) return self:GetPropertyChangedSignal("attribute:"..key) end
 function object:Emit(count) self.emitted=(self.emitted or 0)+count end
	function object:Clear() self.clearCalls=(self.clearCalls or 0)+1 end
	function object:CaptureFocus() self.capturedFocus=true;self.releasedFocus=false end
	function object:ReleaseFocus() self.releasedFocus=true end
	function object:IsA(name) return self.ClassName == name end
 function object:IsDescendantOf(ancestor)
  local parent=self.Parent
  while parent do
   if parent==ancestor then return true end
   parent=parent.Parent
  end
  return false
 end
	function object:GetChildren() return self.children end
 function object:FindFirstChild(name)
  for _,child in self.children do
   if not child.destroyed and child.Name==name then return child end
  end
 end
	function object:GetFullName() return self.Name or self.ClassName end
	function object:GetDescendants()
		local result={}
		local function visit(parent) for _,child in parent.children do if not child.destroyed then table.insert(result,child); visit(child) end end end
		visit(self); return result
	end
	function object:WaitForChild(name) return self[name] end
	function object:Destroy() self.Destroying:Fire(); self.Parent = nil; self.destroyed = true end
	return setmetatable(object,instanceEvents)
end
local workspace = Instance.new("Folder")
workspace:SetAttribute("BattleWorksGameMode","Classic") -- explicit historical-mode regression baseline
local UIS = { PreferredInput = "KeyboardAndMouse", TouchEnabled = true, focusedTextBox = nil }
for _, key in { "InputBegan", "InputChanged", "InputEnded", "TouchMoved", "TouchEnded", "WindowFocusReleased", "WindowFocused", "TextBoxFocused", "TextBoxFocusReleased", "GamepadDisconnected" } do UIS[key] = signal() end
UIS.preferredSignal = signal()
function UIS:GetPropertyChangedSignal() return self.preferredSignal end
function UIS:GetFocusedTextBox() return self.focusedTextBox end
function UIS:IsKeyDown(key) return self.heldKeys and self.heldKeys[key]==true or false end
local GuiService = Instance.new("GuiService")
Enum.ContextActionPriority.High={Value=3000}
local MockActions={BindActionAtPriority=function()end,UnbindAction=function()end}
GuiService.MenuOpened=signal();GuiService.MenuClosed=signal()
GuiService.fullRect = { Min = Vector2.zero, Max = Vector2.new(1920, 1080) }
GuiService.safeRect = GuiService.fullRect
function GuiService:GetInsetArea(kind)
	return if kind == "None" then self.fullRect else self.safeRect
end
local OverlapParams = { new = function() return {} end }
local RaycastParams = { new = function() return {} end }
local CFrame = {
	new = function(position) return { Position = position } end,
	lookAt = function(position, target) return { Position = position, LookVector = (target - position).Unit } end,
}
local defaultControls = { controlsEnabled = true, disableCount = 0, enableCount = 0 }
function defaultControls:Disable() self.controlsEnabled = false; self.disableCount += 1 end
function defaultControls:Enable() self.controlsEnabled = true; self.enableCount += 1 end
local playerGui = Instance.new("PlayerGui")
local defaultTouchGui = Instance.new("ScreenGui"); defaultTouchGui.Name = "TouchGui"; defaultTouchGui.Parent = playerGui
playerGui.children = { defaultTouchGui }
local playerScripts = Instance.new("PlayerScripts"); playerScripts.PlayerModule = "PlayerModule"
local player = Instance.new("Player"); player.PlayerGui = playerGui; player.PlayerScripts = playerScripts
local Players = { LocalPlayer = player }
local Shared = { AssetPaths="AssetPaths", WorldSettings="WorldSettings", VehicleMotion="VehicleMotion", SurfacePhysics="SurfacePhysics", VehicleContacts="VehicleContacts", BWFunctionAnalysis="BWFunctionAnalysis", ComponentCatalog="ComponentCatalog", VehicleAssemblies="VehicleAssemblies", VehicleComponents="VehicleComponents", BWHandbook="BWHandbook", BWChassis="BWChassis", BWExecution="BWExecution", BWDevices="BWDevices", BWEditorText="BWEditorText", BWCommands="BWCommands", BWLexer="BWLexer", BWExpression="BWExpression", ScannerConfig="ScannerConfig", ScannerGeometry="ScannerGeometry", BWValue="BWValue", DamageEffectsConfig="DamageEffectsConfig", DamageEffects="DamageEffects", BWConfig="BWConfig", BWParser="BWParser", BWTankAdapter="BWTankAdapter", BWRuntime="BWRuntime", MovementTelemetry = "MovementTelemetry", ProjectileTrajectory = "ProjectileTrajectory", TurretRecoil = "TurretRecoil", RattlerDrive = "RattlerDrive", ArenaLayout = "ArenaLayout", WeaponWindup = "WeaponWindup", RattlerRecoil = "RattlerRecoil", TankDefinitions = "TankDefinitions", RattlerWeapon = "RattlerWeapon", TankSelection = "TankSelection", Environment = "Environment", InputCommand = "InputCommand", TankConfig = "TankConfig", TankSimulation = "TankSimulation" }
local Client = { WorldObjects="WorldObjects", StudioAssetPlacement="StudioAssetPlacement", BWEditorController="BWEditorController", BWHandbookView="BWHandbookView", ScannerVisual="ScannerVisual", DirectionalScanner="DirectionalScanner", SmokeVisual="SmokeVisual", DamageVisual="DamageVisual", BWController="BWController", TankCombatVisual="TankCombatVisual", BWIDE="BWIDE", SpeedDebugHud = "SpeedDebugHud", TankRenderer = "TankRenderer", TankRenderers = "TankRenderers", TankSelector = "TankSelector", RattlerVisual = "RattlerVisual", TerrainEffects = "TerrainEffects", Analog = "Analog", TouchInput = "TouchInput", KeyboardMouseInput = "KeyboardMouseInput", GamepadInput = "GamepadInput", BarrelAnimation = "BarrelAnimation", CameraMath = "CameraMath", CameraTestPanel = "CameraTestPanel", BattlefieldCameraConfig = "BattlefieldCameraConfig" }
-- Deterministic text-measurement fixture; native glyph metrics remain Studio-only.
local TextService={GetTextSize=function(_,source,size,font,bounds)
 local columns=math.max(1,math.floor(bounds.X/(size*.6))); local lines=0; local widest=0
 for line in (source.."\n"):gmatch("([^\n]*)\n") do
  local length=utf8.len(line) or #line
  lines+=math.max(1,math.ceil(length/columns)); widest=math.max(widest,math.min(length,columns)*size*.6)
 end
 return Vector2.new(widest,lines*size*1.2)
end}
local mockGuidSequence = 0
local MockHttpService = {}
function MockHttpService:GenerateGUID()
 mockGuidSequence += 1
 return string.format("00000000-0000-0000-0000-%012d", mockGuidSequence)
end
local game = { ReplicatedStorage = { Shared = Shared } }
function game:GetService(name) return ({ HttpService=MockHttpService, TextService=TextService, ContextActionService=MockActions, UserInputService = UIS, GuiService = GuiService, Players = Players, RunService = { IsStudio = function() return true end, RenderStepped=signal() } })[name] end
local task = { spawn = function(callback) callback() end, defer = function(callback) callback() end, delay = function(_,callback) callback() end }
local function warn(...) print(...) end
