local Shared = game.ReplicatedStorage.Shared
local Components = require(Shared.VehicleComponents)
local Simulation = require(Shared.TankSimulation)
local Catalog = require(Shared.ComponentCatalog)
local Renderer = require(script.Parent.Parent.TankRenderer)
local Input = game:GetService("UserInputService")

local Preview = {}
Preview.__index = Preview

local function frame(parent, class, name)
 local object = Instance.new(class)
 object.Name = name
 object.Parent = parent
 return object
end

function Preview.new(parent, model, encodedAssembly, paint, thumbnail, onSelect)
 local components = Components.resolve(Components.decodeAssembly(encodedAssembly))
 local viewport = frame(parent, "ViewportFrame", "VehiclePreview")
 viewport.Size = UDim2.fromScale(1, 1)
 viewport.BackgroundTransparency = 1
 viewport.Ambient = Color3.fromRGB(179, 188, 164)
 viewport.LightColor = Color3.fromRGB(253, 242, 211)
 viewport.LightDirection = Vector3.new(-1, -2, -1)
 viewport.Active = not thumbnail
 local world = frame(viewport, "WorldModel", "InspectionWorld")
 local camera = frame(viewport, "Camera", "InspectionCamera")
 camera.FieldOfView = 38
 viewport.CurrentCamera = camera
 local renderer = Renderer.new("Inspection", model, components.Installed.Weapon, {parent = world, components = components})
 local state = Simulation.new(Vector3.zero, model, nil, components)
 renderer:resetPose(state)
 renderer:update(state, 0)
 renderer:setPaint(paint)
 local boundsFrame,bounds=renderer.model:GetBoundingBox()
 local self = setmetatable({viewport = viewport, renderer = renderer, camera = camera, yaw = .73, pitch = .33,
  bounds = bounds, center = boundsFrame.Position, connections = {}, labels = {}, thumbnail = thumbnail}, Preview)
 local function connect(event, handler) table.insert(self.connections, event:Connect(handler)) end

 if not thumbnail then
  local drivetrain=renderer.left or renderer.model:FindFirstChild("ChunkyTire") or renderer.chassis
  local items = {
   {"Chassis", renderer.chassis}, {"Drivetrain", drivetrain}, {"Computer", renderer.chassis},
   {"Weapon", renderer.cannon, nil, function() return renderer.muzzleFrame.Position end},
   {"Scanners", renderer.scannerSensors[1]},
   {"Bus", renderer.chassis},
  }
  for index, item in items do
   local slot, part, action, anchor = item[1], item[2], item[3], item[4]
   local installed = if slot == "Scanners" then next(components.Sensors) ~= nil else components.Installed[slot] ~= nil
   if not installed then continue end
   local entry = Catalog[components.Installed[slot]]
   local title = entry and entry.DisplayName
   if slot == "Scanners" then
    local count, first, mixed = 0, nil, false
    for angle in components.Sensors do
     local id = components.Installed["sensor"..angle]
     count += 1
     if first and first~=id then mixed=true end
     first = first or id
    end
    title = string.format("%d × %s",count,if first and not mixed then Catalog[first].DisplayName else "mixed scanners")
   end
   local button = frame(viewport, "TextButton", slot.."Callout")
   button.Text = title or slot
   button.Font = Enum.Font.GothamMedium
   button.TextSize = 11
   button.TextWrapped = true
   button.TextColor3 = Color3.fromRGB(248, 235, 180)
   button.BackgroundColor3 = Color3.fromRGB(35, 51, 34)
   button.BorderSizePixel = 0
   button.ZIndex = 3
   local line = frame(viewport, "Frame", slot.."Leader")
   line.BorderSizePixel = 0
   line.BackgroundColor3 = Color3.fromRGB(222, 189, 104)
   line.AnchorPoint = Vector2.new(.5, .5)
   line.ZIndex = 2
   local point = anchor or function() return (part or renderer.chassis).Position end
   if slot == "Bus" then point = function() return renderer.chassis.Position + Vector3.new(0, .6, 2) end end
   if slot == "Computer" then point = function() return renderer.chassis.Position + Vector3.new(0, .65, -1.5) end end
   table.insert(self.labels, {button = button, line = line, point = point, index = index})
   connect(button.Activated, function() onSelect(action or "Equipment", slot) end)
  end
  connect(viewport.InputBegan, function(input)
   local touch = input.UserInputType == Enum.UserInputType.Touch
   if self.drag or (not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
   self.drag = {input = input, touch = touch, position = input.Position}
  end)
  connect(Input.InputChanged, function(input)
   local drag = self.drag
   if not drag or (drag.touch and input ~= drag.input) or (not drag.touch and input.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
   local offset = input.Position - drag.position
   drag.position = input.Position
   self.yaw -= offset.X * .012
   self.pitch = math.clamp(self.pitch + offset.Y * .007, .12, .78)
   self:layout()
  end)
  connect(Input.InputEnded, function(input)
   local drag = self.drag
   if drag and (input == drag.input or (not drag.touch and input.UserInputType == Enum.UserInputType.MouseButton1)) then self.drag = nil end
  end)
  connect(Input.WindowFocusReleased, function() self.drag = nil end)
 end
 connect(viewport:GetPropertyChangedSignal("AbsoluteSize"), function() self:layout() end)
 self:layout()
 return self
end

function Preview:focusComponent(kind, angle)
 local renderer=self.renderer
 local pieces={}
 if kind=="Weapon" then
  for _,piece in renderer.details do
   if piece.anchor=="barrel" or piece.anchor=="rotor" then pieces[piece.part]=true end
  end
 elseif kind=="Sensor" then
  local lens=(renderer.scannerLenses or {})[(angle or 0)/45+1]
  if lens then
   pieces[lens]=true
   for _,piece in renderer.details do
    if piece.part.Name=="ScannerSocket" and (piece.part.Position-lens.Position).Magnitude<.5 then pieces[piece.part]=true end
   end
  end
 elseif kind=="Mobility" then
  if renderer.left then pieces[renderer.left]=true end
  for _,tread in renderer.treads do
   if tread.side==-1 then pieces[tread.part]=true;if tread.pad then pieces[tread.pad]=true end end
  end
  for _,piece in renderer.details do
   local part=piece.part
   if part.Position.X<0 and (piece.anchor:find("wheel") or part.Name=="TrackEnd" or part.Name=="RoadWheel"
    or part.Name=="Axle" or part.Name=="WheelGreenHub") then pieces[part]=true end
  end
 end
 if not next(pieces) then return end
 local center,count=Vector3.zero,0
 for part in pieces do center+=part.Position;count+=1 end
 center/=count
 local radius=0
 for part in pieces do radius=math.max(radius,(part.Position-center).Magnitude+part.Size.Magnitude/2) end
 for _,part in renderer.model:GetDescendants() do
  if part:IsA("BasePart") and not pieces[part] then part.Transparency=1 end
 end
 self.focusCenter=center
 self.focusRadius=radius
 self:layout()
end

function Preview:layout()
 local width, height = self.viewport.AbsoluteSize.X, self.viewport.AbsoluteSize.Y
 if width <= 0 or height <= 0 then return end
 local tangent = math.tan(math.rad(self.camera.FieldOfView / 2))
 local labelWidth = math.clamp(math.floor(width * .24), 60, 134)
 local centralWidth = if self.thumbnail then width else math.max(width - labelWidth * 1.65, width * .55)
 local radius = self.focusRadius or self.bounds.Magnitude * .5
 local aperture=math.atan(tangent*math.min(1,centralWidth/height))
 local distance=math.max(radius/math.sin(aperture)*1.04,.5)
 local center = self.focusCenter or self.center
 local pitch, yaw = self.pitch, self.yaw
 local direction = Vector3.new(math.sin(yaw)*math.cos(pitch), math.sin(pitch), -math.cos(yaw)*math.cos(pitch))
 local pose = CFrame.lookAt(center + direction * distance, center)
 self.camera.CFrame = pose
 local focal = height / (2 * tangent)
 for _, item in self.labels do
  local left = item.index <= 3
  local y = math.round(height * (.18 + .31 * ((item.index - 1) % 3)))
  local x = if left then 3 else width - labelWidth - 3
  item.button.Position = UDim2.fromOffset(x, y - 17)
  item.button.Size = UDim2.fromOffset(labelWidth, 34)
  local localPoint = pose:PointToObjectSpace(item.point())
  local depth = math.max(-localPoint.Z, .1)
  local target = Vector2.new(math.clamp(width/2 + localPoint.X*focal/depth, 0, width),
   math.clamp(height/2 - localPoint.Y*focal/depth, 0, height))
  local start = Vector2.new(if left then x + labelWidth else x, y)
  local offset = target - start
  local midpoint = (start + target) / 2
  item.line.Size = UDim2.fromOffset(offset.Magnitude, 1)
  item.line.Position = UDim2.fromOffset(midpoint.X, midpoint.Y)
  item.line.Rotation = math.deg(math.atan2(offset.Y, offset.X))
 end
end

function Preview:setPaint(paint) self.renderer:setPaint(paint) end

function Preview:destroy()
 for _, connection in self.connections do connection:Disconnect() end
 self.viewport:Destroy()
end

return Preview
