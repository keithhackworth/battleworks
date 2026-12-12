local Shared = game.ReplicatedStorage.Shared
local Hardware = require(Shared.BWChassis)
local Allocation = require(Shared.BusAllocation)
local Style = require(script.Parent.Parent.UI.InteractionStyle)
local Devices = require(script.Parent.HardwareDeviceViews)
local Input = game:GetService("UserInputService")
local Run = game:GetService("RunService")

local Workbench = {}
Workbench.__index = Workbench
local unusedColor = Color3.fromRGB(100, 104, 99)
local theme=require(script.Parent.Parent.UI.Theme)
local palette=theme.palettes.Engineering
local background,panel=palette.Window,palette.Panel
local colors = {
 drivetrain = theme.semantic.Drivetrain,
 turret = theme.semantic.Turret,
 weapon = theme.semantic.Weapon,
 scanners = theme.semantic.Scanners,
 retaliatorMesh = Color3.fromRGB(185, 142, 216),
}
local names = {drivetrain = "Drivetrain", turret = "Turret", weapon = "Weapon", scanners = "Scanners", retaliatorMesh = "Retaliator Mesh"}
local order = {"drivetrain", "turret", "weapon", "scanners", "retaliatorMesh"}

local function frame(parent, name, color, size)
 local item = Instance.new("Frame")
 item.Name = name
 item.BackgroundColor3 = color
 item.BorderSizePixel = 0
 item.Size = size
 item.Parent = parent
 return item
end

local function list(parent, padding)
 local layout = Instance.new("UIListLayout")
 layout.SortOrder = Enum.SortOrder.LayoutOrder
 layout.Padding = UDim.new(0, padding)
 layout.Parent = parent
 return layout
end

local function column(parent, name, title, x, inline, backgroundColor)
 local side = frame(parent, name, backgroundColor, UDim2.new(.5, -4, if inline then 0 else 1, 0))
 side.Position = UDim2.new(x, if x == 0 then 0 else 4, 0, 0)
 local heading = Devices.label(side, title, .94, 32, .04, 0)
 heading.Font = Enum.Font.GothamBold
 Style.text(heading,"Heading3",palette.TextPrimary)
 local body = Instance.new(if inline then "Frame" else "ScrollingFrame")
 body.Name = "Items"
 body.BackgroundTransparency = 1
 body.BorderSizePixel = 0
 body.Position = UDim2.fromOffset(4, 33)
 if inline then
  side.AutomaticSize = Enum.AutomaticSize.Y
  body.Size = UDim2.new(1, -8, 0, 0)
  body.AutomaticSize = Enum.AutomaticSize.Y
 else
  body.Size = UDim2.new(1, -8, 1, -33)
  body.AutomaticCanvasSize = Enum.AutomaticSize.Y
  body.CanvasSize = UDim2.fromOffset(0, 0)
  body.CanvasPosition = Vector2.zero
  body.ScrollBarThickness = 4
 end
 body.Parent = side
 list(body, 6)
 return body
end

local function button(parent, title, color, size, position)
 local item = Instance.new("TextButton")
 item.Text = title
 item.Font = Enum.Font.GothamBold
 item.TextSize = 12
 Style.text(item,"Caption",palette.TextPrimary)
 Style.surface(item,color)
 item.Size = size
 item.Position = position
 item.Parent = parent
 return item
end

local symbols = {
 drivetrain = {{0,2,3,12},{8,2,3,12},{4,5,3,6}},
 turret = {{0,5,12,7},{4,2,4,8},{5,0,2,5}},
 weapon = {{0,6,11,4},{7,4,2,8},{0,7,3,2}},
 scanners = {{5,5,4,4},{0,6,3,2},{11,6,3,2},{6,0,2,3},{6,11,2,3}},
 retaliatorMesh = {{1,1,3,3},{9,1,3,3},{1,9,3,3},{9,9,3,3},{5,5,3,3}},
}
local function icon(parent, kind, color, x)
 local symbol = frame(parent, "ComponentIcon", panel, UDim2.fromOffset(14,14))
 symbol.BackgroundTransparency=1
 symbol.Position=UDim2.new(x,0,0,6)
 for _,part in symbols[kind] or {{2,2,10,10}} do
  local shape=frame(symbol,"Symbol",color,UDim2.fromOffset(part[3],part[4]))
  shape.Position=UDim2.fromOffset(part[1],part[2])
 end
end

local function kindOf(id)
 return if id:match("^sensor%d+$") then "scanners" else id
end

local function nameOf(id)
 local angle = id:match("^sensor(%d+)$")
 return if angle then "Scanner "..angle.."°" else names[id] or id
end

local function deviceOrder(a, b)
 local left, right = table.find(order, kindOf(a)) or #order + 1, table.find(order, kindOf(b)) or #order + 1
 if left ~= right then return left < right end
 local angleA, angleB = tonumber(a:match("^sensor(%d+)$")), tonumber(b:match("^sensor(%d+)$"))
 if angleA and angleB then return angleA < angleB end
 return a < b
end

function Workbench.new(parent, connect, callbacks)
 local self = setmetatable({callbacks = callbacks, widgets = {}, connections = {}}, Workbench)
 local inline = callbacks.scroll ~= nil
 self.panelColor = callbacks.panelColor or panel
 self.backgroundColor = callbacks.backgroundColor or background
 self.frame = frame(parent, "EngineeringWorkbench", self.backgroundColor, UDim2.fromScale(1, if inline then 0 else 1))
 if inline then self.frame.AutomaticSize = Enum.AutomaticSize.Y end
 self.left = column(self.frame, "BusConfiguration", "BUS CONFIGURATION", 0, inline, self.backgroundColor)
 self.right = column(self.frame, "DeviceConfiguration", "DEVICE CONFIGURATION", .5, inline, self.backgroundColor)
 if inline and callbacks.allowCompactStack then
  local arrangement=Instance.new("UIListLayout")
  arrangement.SortOrder=Enum.SortOrder.LayoutOrder
  arrangement.Padding=UDim.new(0,6);arrangement.Parent=self.frame
  self.left.Parent.LayoutOrder=1;self.right.Parent.LayoutOrder=2
  local function reflow()
   local compact=self.frame.AbsoluteSize.X<550
   arrangement.FillDirection=if compact then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
   for _,body in {self.left,self.right} do
    body.Parent.Size=UDim2.new(if compact then 1 else .5,if compact then 0 else -3,0,0)
   end
  end
  connect(self.frame:GetPropertyChangedSignal("AbsoluteSize"),reflow)
  reflow()
 end
 connect(Input.InputChanged, function(input)
  local drag = self.drag
  if not drag then return end
  if (drag.touch and drag.input == input) or (not drag.touch and input.UserInputType == Enum.UserInputType.MouseMovement) then
   self:moveDrag(input.Position.X)
  end
 end)
 connect(Input.InputEnded, function(input)
  if self.drag and (self.drag.input == input or not self.drag.touch and input.UserInputType == Enum.UserInputType.MouseButton1) then self:cancelDrag() end
 end)
 connect(Input.WindowFocusReleased, function() self:cancelDrag() end)
 connect(Run.RenderStepped, function(dt)
  if not self.frame.Visible or not callbacks.active() or not self.deviceViews then return end
  for _, device in self.deviceViews do if device.animate then device.animate(dt) end end
 end)
 return self
end

function Workbench:cancelDrag()
 local drag=self.drag
 if drag then drag.scroll.ScrollingEnabled=drag.wasScrolling end
 self.drag=nil
end

function Workbench:track(signal, handler)
 table.insert(self.connections, signal:Connect(handler))
end

function Workbench:moveDrag(x)
 local drag = self.drag
 if not drag or not self.callbacks.active() or drag.track.AbsoluteSize.X <= 0 then return end
 drag.change(math.clamp((x - drag.track.AbsolutePosition.X) / drag.track.AbsoluteSize.X, 0, 1))
end

function Workbench:slider(parent, scroll, color, y, change, step, read)
 local less = button(parent, "−", self.panelColor, UDim2.fromOffset(25, 24), UDim2.new(.05, 0, 0, y))
 local more = button(parent, "+", self.panelColor, UDim2.fromOffset(25, 24), UDim2.new(.95, -25, 0, y))
 local track = frame(parent, "Slider", unusedColor, UDim2.new(.9, -60, 0, 16))
 track.Position = UDim2.new(.05, 30, 0, y + 4)
 track.Active = true
 local fill = frame(track, "Value", color, UDim2.fromScale(0, 1))
 local thumb = frame(track, "Thumb", palette.Focus, UDim2.fromOffset(5, 20))
 thumb.AnchorPoint = Vector2.new(.5, .5)
 self:track(less.Activated, function() if self.callbacks.active() then change(math.clamp(read() - step, 0, 1)) end end)
 self:track(more.Activated, function() if self.callbacks.active() then change(math.clamp(read() + step, 0, 1)) end end)
 self:track(track.InputBegan, function(input)
  local touch = input.UserInputType == Enum.UserInputType.Touch
  if self.drag or not self.callbacks.active() or (not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1) then return end
  self.drag = {input=input,track=track,change=change,touch=touch,scroll=scroll,wasScrolling=scroll.ScrollingEnabled}
  scroll.ScrollingEnabled=false
  self:moveDrag(input.Position.X)
 end)
 return function(fraction)
  fill.Size = UDim2.fromScale(fraction, 1)
  thumb.Position = UDim2.fromScale(fraction, .5)
 end
end

function Workbench:allocate(id, amount)
 local device = self.currentDevices[id]
 local maximum = device.maximum
 if maximum and amount > maximum + 1e-8 then
  local row = self.rows[id]
  if not self.drag or not self.drag.reportedLimit then
   if self.drag then self.drag.reportedLimit = true end
   row.limitNotice.Text = string.format("This game limits this device to %g%% of the bus", maximum)
   row.noticeVersion = (row.noticeVersion or 0) + 1
   local version = row.noticeVersion
   row.title.Visible, row.limitNotice.Visible = false, true
   task.delay(2, function()
    if row.limitNotice.Parent and row.noticeVersion == version then
     row.title.Visible, row.limitNotice.Visible = true, false
    end
   end)
  end
  amount = maximum
 elseif self.drag then
  self.drag.reportedLimit = false
 end
 if amount ~= device.allocation then self.callbacks.allocate(id, amount) end
end

function Workbench:rebuild(devices, busCount, tuning, movable, scannerAngles)
 self:cancelDrag()
 for _, connection in self.connections do connection:Disconnect() end
 for _, widget in self.widgets do widget:Destroy() end
 table.clear(self.connections)
 table.clear(self.widgets)
 self.buses, self.rows, self.deviceViews = {}, {}, {}
 local ids = {}
 for id in devices do table.insert(ids, id) end
 table.sort(ids, deviceOrder)
 local groups = {}
 for bus = 1, busCount do
  local card = frame(self.left, "Bus"..bus, self.panelColor, UDim2.new(1, -5, 0, 0))
  card.LayoutOrder = bus
  card.AutomaticSize = Enum.AutomaticSize.Y
  list(card, 0)
  table.insert(self.widgets, card)
  local header = frame(card, "BusHeader", self.panelColor, UDim2.new(1, 0, 0, 53))
  header.LayoutOrder = 0
  local title = Devices.label(header, "", .94, 26, .04, 0)
  title.Font = Enum.Font.GothamBold
  local bar = frame(header, "Bandwidth", unusedColor, UDim2.new(.92, 0, 0, 14))
  bar.Position = UDim2.new(.04, 0, 0, 31)
  local connection = frame(header, "BusTerminal", unusedColor, UDim2.fromOffset(2, 8))
  connection.Position = UDim2.new(.06, 0, 0, 45)
  self.buses[bus] = {card = card, bar = bar, title = title, ids = {}}
 end
 for index, id in ids do
  local device = devices[id]
  local bus = self.buses[device.bus]
  local kind = kindOf(id)
  local color = colors[kind] or unusedColor
  groups[kind] = true
  table.insert(bus.ids, id)
  local segment = frame(bus.bar, id, color, UDim2.fromScale(0, 1))
  local row = frame(bus.card, "Allocation_"..id, self.panelColor, UDim2.new(1, 0, 0, if movable then 76 else 56))
  row.LayoutOrder = index
  local trunk = frame(row, "BusWire", unusedColor, UDim2.fromOffset(2, 15))
  trunk.Position = UDim2.fromScale(.06, 0)
  local cable = frame(row, "Connection", color, UDim2.new(.09, 0, 0, 3))
  cable.Position = UDim2.new(.06, 0, 0, 13)
  icon(row,kind,color,.15)
  local title = Devices.label(row,"",.84,26,.15,0)
  title.Position=UDim2.new(.15,17,0,0);title.Size=UDim2.new(.84,-18,0,26)
  local limitNotice = Devices.label(row, "", .84, 26, .15, 0)
  limitNotice.Name = "ArenaBusLimitNotice"
  limitNotice.Position, limitNotice.Size = title.Position, title.Size
  limitNotice.TextColor3 = Color3.fromRGB(255, 133, 133)
  limitNotice.TextSize = 11
  limitNotice.TextWrapped, limitNotice.Visible = true, false
  local update = self:slider(row, self.callbacks.scroll or self.left, color, 27, function(value) self:allocate(id, value * 100) end,
   .01, function() return self.currentDevices[id].allocation / 100 end)
  if movable then
   local assignment = button(row, "Move to bus ›", background, UDim2.new(.9, 0, 0, 22), UDim2.new(.05, 0, 0, 51))
   self:track(assignment.Activated, function()
    if self.callbacks.active() then self:chooseBus(id, row, busCount) end
   end)
  end
  self.rows[id] = {title = title, limitNotice = limitNotice, slider = update, segment = segment, trunk = trunk, row = row}
 end
 for _, bus in self.buses do
  for index, id in bus.ids do
   if index < #bus.ids then
    local trunk = self.rows[id].trunk
    trunk.Size = UDim2.new(0, 2, 1, 0)
   end
  end
 end
 for index, kind in order do
  local factory = Devices[kind]
  if not groups[kind] or not factory then continue end
  local card = frame(self.right, "Device_"..kind, self.panelColor, UDim2.new(1, -5, 0, 0))
  card.LayoutOrder = index
  table.insert(self.widgets, card)
  icon(card,kind,colors[kind],.035)
  local heading = Devices.label(card,"",1,24,0,0)
  heading.Position=UDim2.fromOffset(21,0);heading.Size=UDim2.new(1,-25,0,24)
  heading.Font = Enum.Font.GothamBold
 Style.text(heading,"Heading3",palette.TextPrimary)
  local accent = frame(card, "DeviceColor", colors[kind], UDim2.fromOffset(3, 16))
  accent.Position = UDim2.new(0, 2, 0, 4)
  local placement
  if kind=="scanners" and scannerAngles then
   placement={
    track=function(signal,handler) self:track(signal,handler) end,
    active=self.callbacks.active,
    change=self.callbacks.scannerPlacement,
   }
  end
  local device = factory(card, colors[kind], placement)
  device.heading = heading
  device.card = card
  self.deviceViews[kind] = device
  local hasTuning = self.callbacks.tune and device.tuning and tuning and tuning[kind] ~= nil
  card.Size = UDim2.new(1, -5, 0, device.height + (if hasTuning then 53 else 0))
  if hasTuning then
   local low = Devices.label(card, device.tuning[1], .46, 22, .05, device.height)
   local high = Devices.label(card, device.tuning[2], .46, 22, .49, device.height)
   high.TextXAlignment = Enum.TextXAlignment.Right
   device.slider = self:slider(card, self.callbacks.scroll or self.right, colors[kind], device.height + 22, function(value)
    self.callbacks.tune(kind, if device.reverse then 1 - value else value)
   end, .01, function()
    local value = self.currentTuning[kind]
    return if device.reverse then 1 - value else value
   end)
  end
 end
end

function Workbench:closeBusPicker()
 if not self.busPicker then return end
 for _, connection in self.pickerConnections do connection:Disconnect() end
 self.busPicker:Destroy()
 self.busPicker = nil
end

function Workbench:focusDevice(id)
 if self.callbacks.scroll then return end
 local kind=kindOf(id)
 if self.focusedDevice==kind then return end
 local device=self.deviceViews and self.deviceViews[kind]
 if not device then return end
 self.focusedDevice=kind
 local y=device.card.AbsolutePosition.Y-self.right.AbsolutePosition.Y+self.right.CanvasPosition.Y
 self.right.CanvasPosition=Vector2.new(0,math.max(0,y))
end

function Workbench:destroy()
 self:cancelDrag()
 self:closeBusPicker()
 for _, connection in self.connections do connection:Disconnect() end
 table.clear(self.connections)
 self.frame:Destroy()
end

function Workbench:chooseBus(id, row, busCount)
 local buses={}
 for bus=1,busCount do buses[bus]=bus end
 self:chooseOption(id,row,buses,self.currentDevices[id].bus,function(bus)return self.callbacks.assign(id,bus)end)
end

function Workbench:chooseOption(id, row, options, selected, choose)
 if self.busPicker then
  self:closeBusPicker()
  if self.pickerDevice == id then return end
 end
 self.pickerDevice = id
 local picker = frame(row, "Destination", background, UDim2.new(.9, 0, 0, 27))
 picker.Position=UDim2.new(.05,0,0,49)
 picker.ZIndex = 4
 self.busPicker, self.pickerConnections = picker, {}
 local destinations = Instance.new("ScrollingFrame")
 destinations.BackgroundTransparency = 1
 destinations.BorderSizePixel = 0
 destinations.Size = UDim2.new(1,-24,1,0)
 destinations.CanvasSize = UDim2.fromOffset(#options * 40, 0)
 destinations.ScrollBarThickness = 3
 destinations.ScrollingDirection = Enum.ScrollingDirection.X
 destinations.Parent = picker
 local cancel=button(picker,"×",panel,UDim2.fromOffset(23,23),UDim2.new(1,-23,0,0))
 cancel.ZIndex=5
 table.insert(self.pickerConnections,cancel.Activated:Connect(function() self:closeBusPicker() end))
 for index,option in options do
  local destination = button(destinations, tostring(option), if option==selected then panel else background,
   UDim2.fromOffset(38, 23), UDim2.fromOffset((index - 1) * 40, 0))
  destination.ZIndex = 5
  table.insert(self.pickerConnections, destination.Activated:Connect(function()
   if self.callbacks.active() and choose(option) then self:closeBusPicker() end
  end))
 end
end

function Workbench:update(devices, busCount, config, profile, movable)
 local scannerAngles=self.callbacks.scannerPlacement~=nil and Hardware.canPlaceScanners(profile,config.tier) and config.allocations~=nil
 local topology = {tostring(busCount), tostring(movable), tostring(config.tuning ~= nil), tostring(scannerAngles)}
 for id, device in devices do table.insert(topology, id..":"..device.bus) end
 table.sort(topology)
 local key = table.concat(topology, ";")
 self.currentDevices, self.currentTuning = devices, config.tuning
 if self.topology ~= key then
  self:closeBusPicker()
  self.focusedDevice=nil
  self:rebuild(devices, busCount, config.tuning, movable, scannerAngles)
  self.topology = key
 end
 local totals = {}
 for busIndex, bus in self.buses do
  local used = 0
  for _, id in bus.ids do
   local amount = devices[id].allocation
   local row = self.rows[id]
   row.title.Text = string.format("%s  %.1f%%", nameOf(id), amount)
   row.slider(amount / 100)
   row.segment.Position = UDim2.fromScale(used / 100, 0)
   row.segment.Size = UDim2.fromScale(amount / 100, 1)
   used += amount
   local kind = kindOf(id)
   totals[kind] = (totals[kind] or 0) + amount
  end
  bus.title.Text = string.format("BUS %d  ·  %.1f%% unused", busIndex, math.max(0, 100 - used))
 end
 for kind, device in self.deviceViews do
  local total = totals[kind] or 0
  device.heading.Text = string.format("%s  ·  %.1f%%%s", names[kind], total, if total>100 then " combined" else "")
  if device.slider then
   local value = config.tuning[kind]
   device.slider(if device.reverse then 1 - value else value)
  end
  device.update(config, profile)
 end
end

return Workbench
