local Bay = {}
Bay.__index = Bay

local tabs = {"Hardware", "Bus", "Appearance"}
local blue = Color3.fromRGB(21, 43, 63)
local inactive = Color3.fromRGB(28, 55, 78)
local selected = Color3.fromRGB(47, 83, 110)
local gold = Color3.fromRGB(239, 179, 92)

local function frame(parent, name, color)
 local item = Instance.new("Frame")
 item.Name = name
 item.BorderSizePixel = 0
 item.BackgroundColor3 = color
 item.Parent = parent
 return item
end

local function list(parent, padding)
 local layout = Instance.new("UIListLayout")
 layout.SortOrder = Enum.SortOrder.LayoutOrder
 layout.Padding = UDim.new(0, padding)
 layout.Parent = parent
end

function Bay.new(view, connect, onTab)
 local self = setmetatable({view = view, panels = {}, buttons = {}, scroll = {}, tab = "Hardware"}, Bay)
 view.frame.BackgroundColor3 = Color3.fromRGB(13, 30, 46)
 local accent = view.chrome.accent
 accent.BackgroundColor3 = gold
 accent.Position = UDim2.fromOffset(8, 37)
 accent.Size = UDim2.new(1, -16, 0, 2)
 accent.Visible = true
 local content = view.content
 content.Name = "ConfigurationContent"
 self.nav = frame(view.frame, "ConfigurationTabs", blue)
 list(self.nav, 4)
 for _, id in tabs do
  local button = view:button("Tab"..id, id, function()
   if self.confirming or not self.buttons[id].Visible or self.tab == id then return end
   self.scroll[self.tab] = content.CanvasPosition
   self.tab = id
   onTab()
   content.CanvasPosition = self.scroll[id] or Vector2.zero
  end)
  button.Parent = self.nav
  button.Size = UDim2.new(1, 0, 0, 36)
  button.TextXAlignment = Enum.TextXAlignment.Center
  view.buttonPadding[button].PaddingLeft = UDim.new(0, 0)
  button.TextSize = 12
  self.buttons[id] = button
 end
 for _, id in {"Hardware", "Bus", "Appearance", "Assignment", "Loading"} do
  local panel = frame(content, id.."Contents", blue)
  panel.BackgroundTransparency = 1
  panel.Size = UDim2.new(1, -5, 0, 0)
  panel.AutomaticSize = Enum.AutomaticSize.Y
  panel.Visible = false
  list(panel, 7)
  self.panels[id] = panel
 end

 self.actions = frame(view.frame, "ConfigurationActions", blue)
 self.actions.Position = UDim2.new(0, 8, 1, -82)
 self.actions.Size = UDim2.new(1, -16, 0, 76)
 local function layout()
  local width = view.frame.AbsoluteSize.X
  local navWidth = math.clamp(math.floor(width * .23), 76, 138)
  self.nav.Position = UDim2.fromOffset(8, 42)
  self.nav.Size = UDim2.new(0, navWidth, 1, -130)
  local tabHeight = math.clamp(math.floor((view.frame.AbsoluteSize.Y - 138) / #tabs), 24, 36)
  for _, button in self.buttons do button.Size = UDim2.new(1, 0, 0, tabHeight) end
  content.Position = UDim2.fromOffset(navWidth + 15, 42)
  content.Size = UDim2.new(1, -navWidth - 23, 1, -130)
 end
 connect(view.frame:GetPropertyChangedSignal("AbsoluteSize"), layout)
 layout()
 return self
end

function Bay:add(id, control)
 control.Parent = self.panels[id]
 return control
end

function Bay:setTabs(available, confirming)
 local content = self.view.content
 if self.confirming ~= confirming then
  if confirming then
   self.scroll[self.tab] = content.CanvasPosition
   self.beforeConfirmation = self.tab
   content.CanvasPosition = Vector2.zero
  elseif self.beforeConfirmation then
   content.CanvasPosition = self.scroll[self.beforeConfirmation] or Vector2.zero
   self.beforeConfirmation = nil
  end
 end
 self.confirming = confirming
 if not available[self.tab] then
  for _, id in tabs do
   if available[id] then
    self.tab = id
    content.CanvasPosition = self.scroll[id] or Vector2.zero
    break
   end
  end
 end
 local active = if confirming then "Assignment" elseif available[self.tab] then self.tab else "Loading"
 for _, id in tabs do
  local button = self.buttons[id]
  button.Visible = available[id] == true
  button.BackgroundColor3 = if active == id then selected else inactive
  button.TextColor3 = if active == id then gold else Color3.fromRGB(235, 240, 225)
 end
 for id, panel in self.panels do panel.Visible = id == active end
 return active
end

function Bay:placeActions(status, entries)
 status.Parent = self.actions
 status.Position = UDim2.fromOffset(6, 0)
 status.AutomaticSize = Enum.AutomaticSize.None
 status.Size = UDim2.new(1, -12, 0, 32)
 status.TextSize = 12
 local total = 0
 for _, entry in entries do
  entry[1].Parent = self.actions
  if entry[1].Visible then total += entry[2] end
 end
 local offset = 0
 for _, entry in entries do
  local button, weight = entry[1], entry[2]
  if button.Visible then
   local fraction = weight / total
   button.Position = UDim2.new(offset, 3, 0, 34)
   button.Size = UDim2.new(fraction, -6, 0, 37)
   offset += fraction
  end
  self.view.buttonPadding[button].PaddingLeft = UDim.new(0, 0)
  button.TextWrapped = true
  button.TextXAlignment = Enum.TextXAlignment.Center
  button.TextSize = 11
 end
end

function Bay:reset()
 table.clear(self.scroll)
 self.tab = "Hardware"
 self.confirming = false
 self.beforeConfirmation = nil
end

return Bay
