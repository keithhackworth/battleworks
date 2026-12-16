local Style=require(script.Parent.Parent.UI.InteractionStyle)
local Palette=require(script.Parent.Parent.UI.Theme).palettes.Engineering
local Shared = game.ReplicatedStorage.Shared
local Hardware = require(Shared.BWChassis)
local Timing = require(Shared.WeaponTiming)
local HeatWeapon = require(Shared.RattlerWeapon)
local Geometry = require(Shared.ScannerGeometry)
local ScannerTiming = require(Shared.ScannerTiming)
local Devices = {}
local background,ink=Palette.Window,Palette.TextPrimary

local function block(parent, color, size, position)
 local frame = Instance.new("Frame")
 frame.BorderSizePixel = 0
 frame.BackgroundColor3 = color
 frame.Size = size
 frame.Position = position
 frame.Parent = parent
 return frame
end

function Devices.label(parent, text, width, height, x, y)
 local label = Instance.new("TextLabel")
 label.BackgroundTransparency = 1
 label.Text = text
 Style.text(label,"Caption",ink)
 label.TextXAlignment = Enum.TextXAlignment.Left
 label.TextWrapped = true
 label.TextSize = 12
 label.Size = UDim2.new(width, 0, 0, height)
 label.Position = UDim2.new(x, 0, 0, y)
 label.Parent = parent
 return label
end

local function line(frame, a, b)
 local delta = b - a
 frame.Size = UDim2.new(delta.Magnitude, 0, 0, 1)
 frame.Position = UDim2.fromScale((a.X + b.X) / 2, (a.Y + b.Y) / 2)
 frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
end

local lensColors = {
 Color3.fromRGB(138, 228, 124), Color3.fromRGB(88, 224, 201),
 Color3.fromRGB(122, 190, 255), Color3.fromRGB(178, 159, 255),
 Color3.fromRGB(249, 153, 221), Color3.fromRGB(248, 151, 120),
 Color3.fromRGB(255, 205, 102), Color3.fromRGB(210, 223, 115),
}
local function scannerButton(parent,name,text,color,size,position)
 local control=Instance.new("TextButton")
 control.Name,control.Text=name,text
 control.BackgroundColor3=color
 control.TextColor3=ink
 control.BorderSizePixel=0
 Style.text(control,"Caption",ink)
 control.Size,control.Position=size,position
 control.Parent=parent
 return control
end

local function scannerPlot(parent,onDot,track)
 local plot = block(parent, background, UDim2.new(.98, 0, 0, 144), UDim2.new(.01, 0, 0, 24))
 local scope = block(plot, background, UDim2.fromScale(1, 1), UDim2.fromScale(.5, .5))
 scope.AnchorPoint = Vector2.new(.5, .5)
 local square = Instance.new("UIAspectRatioConstraint")
 square.AspectRatio = 1
 square.AspectType = Enum.AspectType.FitWithinMaxSize
 square.Parent = scope
 local center = Vector2.new(.5, .5)
 for _, radius in {.14, .28, .42} do
  local ring = block(scope, background, UDim2.fromScale(radius * 2, radius * 2), UDim2.fromScale(.5, .5))
  ring.AnchorPoint = center
  ring.BackgroundTransparency = 1
  local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(.5, 0); corner.Parent = ring
  local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(74, 91, 65); stroke.Parent = ring
 end
 local sectors, dots = {}, {}
 for slot, angle in Hardware.Angles do
  local color = lensColors[slot]
  local heading=Geometry.direction(0,angle)
  local position=UDim2.fromScale(.5+heading.X*.42,.5+heading.Z*.42)
  local tick
  if onDot then
   tick=scannerButton(scope,"ScannerDot"..angle,"",color,UDim2.fromOffset(18,18),position)
   tick.ZIndex=4
   local rounded=Instance.new("UICorner")
   rounded.CornerRadius=UDim.new(.5,0)
   rounded.Parent=tick
   track(tick.Activated,function()onDot(angle)end)
   dots[angle]=tick
  else
   tick=block(scope,color,UDim2.fromOffset(3,3),position)
  end
  tick.AnchorPoint=center
  local beam = {}
  for index = 1, 17 do
   local segment = block(scope, color, UDim2.fromOffset(0, 1), UDim2.fromScale(.5, .5))
   segment.AnchorPoint = center
   if index > 2 and index <= 5 then segment.BackgroundTransparency = .55 end
   beam[index] = segment
  end
  sectors[angle] = beam
 end
 -- Tracks, hull, turret, and forward barrel.
 local track = Color3.fromRGB(159, 165, 125)
 for _, x in {.444, .533} do
  local tread = block(scope, track, UDim2.fromScale(.024, .13), UDim2.fromScale(x, .44)); tread.ZIndex = 2
 end
 local hull = block(scope, Color3.fromRGB(112, 127, 72), UDim2.fromScale(.07, .11), UDim2.fromScale(.465, .45)); hull.ZIndex = 2
 local turret = block(scope, track, UDim2.fromScale(.043, .048), UDim2.fromScale(.478, .474)); turret.ZIndex = 3
 local barrel = block(scope, track, UDim2.fromScale(.014, .085), UDim2.fromScale(.493, .405)); barrel.ZIndex = 3
 local scaleLabel = Devices.label(plot, "", .95, 14, .04, 0)
 scaleLabel.TextSize = 10
 return function(readings, reference, placed, installed)
  scaleLabel.Text = string.format("Rings  %g / %g / %g studs", reference / 3, reference * 2 / 3, reference)
  for slot, angle in Hardware.Angles do
   local dot=dots[angle]
   if dot then
    dot.Interactable=installed==nil or installed[angle]
    dot.Selectable=dot.Interactable
    dot.BackgroundColor3=if placed[angle] then lensColors[slot] else Color3.fromRGB(53,70,67)
    dot.Text=if placed[angle] then "●" else "+"
    dot.TextColor3=if placed[angle] then background else lensColors[slot]
   end
   local lens = readings[angle]
   local visible = lens ~= nil and lens.powered and lens.range > 0 and lens.cone > 0
   local beam = sectors[angle]
   for _, segment in beam do segment.Visible = visible end
   if visible then
    local radius = .42 * lens.range / reference
    local function point(fraction)
     local direction = Geometry.direction(0, angle + (fraction - .5) * lens.cone)
     return center + Vector2.new(direction.X, direction.Z) * radius
    end
    for index = 1, 5 do
     local fraction = if index <= 2 then index - 1 else (index - 2) / 4
     line(beam[index], center, point(fraction))
    end
    local start = point(0)
    for index = 1, 12 do
     local finish = point(index / 12)
     line(beam[index + 5], start, finish)
     start = finish
    end
   end
  end
 end
end

function Devices.scanners(card,_,placement)
 local placed,installed,mode={},{},nil
 local note
 local function selectMode(nextMode)
  mode=nextMode
  note.Text=if mode=="add" then "Choose an empty dot." elseif mode=="remove" then "Choose a filled dot." else "Tap a dot to place or remove a scanner."
 end
 local function onDot(angle)
  if not placement.active() then return end
  if placement.power and not placed[angle] and not installed[angle] then return end
  local place=not placed[angle]
  if (mode=="add" and not place) or (mode=="remove" and place) then return end
  local ok,message=placement.change(angle,place)
  if not ok then note.Text=message
  elseif placement.power then note.Text="Tap an installed scanner dot to toggle power."
  else selectMode(nil) end
 end
 local draw = scannerPlot(card,placement and onDot,placement and placement.track)
 local stats = Devices.label(card, "", .92, 32, .04, 168)
 local timing = Devices.label(card, "", .92, 18, .04, 202)
 local legendTop=222
 if placement then
  timing.Size=UDim2.new(.71,-8,0,18)
  timing.TextSize=11
  note=Devices.label(card,"",.92,26,.04,223)
  note.TextSize=11
  if placement.power then
   note.Text="Tap an installed scanner dot to toggle power."
  else
   local minus=scannerButton(card,"RemoveScanner","−",background,UDim2.fromOffset(24,20),UDim2.new(.97,-51,0,202))
   local plus=scannerButton(card,"PlaceScanner","+",background,UDim2.fromOffset(24,20),UDim2.new(.97,-24,0,202))
   selectMode(nil)
   placement.track(minus.Activated,function()
    if placement.active() then selectMode(if mode=="remove" then nil else "remove") end
   end)
   placement.track(plus.Activated,function()
    if placement.active() then selectMode(if mode=="add" then nil else "add") end
   end)
  end
  legendTop=251
 end
 local lenses = {}
 for slot, angle in Hardware.Angles do
  local label = Devices.label(card, "", .48, 19, .04 + ((slot - 1) % 2) * .48, legendTop + math.floor((slot - 1) / 2) * 20)
  label.TextColor3 = lensColors[slot]
  label.TextSize = 11
  label.TextWrapped = false
  lenses[angle] = label
 end
 return {
  height = legendTop+82, tuning = {"Wide Scan", "Focused Scan"},
  update = function(config, profile)
   local readings = {}
   placed,installed={},{}
   local reference, count, minRange, maxRange, minCone, maxCone, slowest = 210, 0, math.huge, 0, math.huge, 0, 0
   for _,sensor in profile.Sensors do
    local maxRange=Hardware.scannerGeometry(sensor,100,1)
    reference=math.max(reference,math.ceil(maxRange*sensor.DistancePercent/3000)*30)
   end
   for _, angle in Hardware.Angles do
    local name = "sensor"..angle
    local lens, sensor = config.devices[name], Hardware.scannerAt(config,profile,angle)
    local label = lenses[angle]
    label.Text = string.format("%d°  ·  %s", angle, if sensor then "Off" else "Empty")
    installed[angle]=sensor~=nil
    if sensor then placed[angle]=not placement or not placement.power or (lens and lens.allocation>0) end
    if not (lens and sensor) then continue end
    local duration = ScannerTiming.acquisition(sensor, Hardware.effective(config, name, profile))
    if not duration then continue end
    local range, cone = lens.range * lens.distancePercent / 100, lens.coneWidth
    readings[angle] = {powered = true, range = range, cone = cone}
    count += 1
    slowest = math.max(slowest, duration)
    minRange, maxRange = math.min(range, minRange), math.max(range, maxRange)
    minCone, maxCone = math.min(cone, minCone), math.max(cone, maxCone)
    label.Text = string.format("%d°  ·  %g st / %g°", angle, math.round(range*10)/10, math.round(cone*10)/10)
   end
   draw(readings, reference, placed,placement and placement.power and installed or nil)
   local function span(low, high)
    return if high - low < .001 then string.format("%.1f", high) else string.format("%.1f–%.1f", low, high)
   end
   timing.Text = if count == 0 then "0 powered" elseif placement then string.format("%d powered · %.2f s slowest",count,slowest) else string.format("%d powered · %.2f s slowest acquisition", count, slowest)
   stats.Text = if count == 0 then "Scanner array inactive" else string.format("Range %s studs\nAperture %s°", span(minRange, maxRange), span(minCone, maxCone))
  end,
 }
end

function Devices.weapon(card, color)
 local lane = block(card, background, UDim2.new(.92, 0, 0, 35), UDim2.new(.04, 0, 0, 25))
 lane.ClipsDescendants = true
 block(lane, Color3.fromRGB(76, 91, 67), UDim2.new(.89, 0, 0, 1), UDim2.fromScale(.09, .5))
 block(lane, Color3.fromRGB(146, 151, 119), UDim2.new(.1, 0, 0, 10), UDim2.new(0, 0, .5, -5))
 local rounds = {}
 for i = 1, 16 do
  local part = block(lane, color, UDim2.fromOffset(9, 4), UDim2.new(0, 0, .5, -2))
  part.Visible = false
  rounds[i] = {part = part}
 end
 local stats = Devices.label(card, "", .92, 47, .04, 63)
 local detail = Devices.label(card, "", .92, 28, .04, 109)
 local speed, interval, clock, power = 0, nil, 0, 0
 local installed, heatPreview
 local previewDistance = 100
 return {
  height = 140, tuning = {"Rapid Fire", "High Velocity"}, reverse = true,
  update = function(config, profile)
   local rate, windup, velocity = Hardware.weaponStats(config, profile)
   local weapon=profile.Weapon
   local cooldown = Timing.interval(weapon, rate)
   local preparation = Timing.preparation(weapon, windup)
   local heat = weapon.Operation == "Heat"
   if installed~=weapon or not interval then
    installed=weapon
    heatPreview=if heat then HeatWeapon.new(weapon) else nil
    clock=preparation or 0
   end
   power=rate
   speed = if cooldown then velocity else 0
   -- Cannon cooldown begins with preparation, so they run concurrently.
   interval = cooldown and math.max(cooldown, preparation or 0)
   stats.Text = if cooldown then string.format("%s %.2f s\nProjectile %.1f studs/s", if heat then "Shot interval" else "Reload", cooldown, velocity) else "Weapon inactive"
   detail.Text = if not cooldown then "" elseif heat then string.format("Overheat cooldown %.2f s", weapon.OverheatCooldown) elseif preparation then string.format("Windup %.2f s", preparation) else ""
   if not interval then
    for _, round in rounds do round.distance=nil;round.part.Visible=false end
   end
  end,
  animate = function(dt)
   if not interval then return end
   local launch
   if heatPreview then
    launch=HeatWeapon.step(heatPreview,true,true,dt,power)
   else
    clock-=dt
    launch=clock<=0
    if launch then clock=interval end
   end
   local free
   for _, round in rounds do
    if round.distance then
     round.distance+=speed*dt
     if round.distance>=previewDistance then round.distance=nil;round.part.Visible=false end
    end
    if round.distance then
     round.part.Position=UDim2.new(.1+round.distance/previewDistance*.9,0,.5,-2)
    elseif not free then
     free=round
    end
   end
   if launch and free then
    free.distance=0
    free.part.Position=UDim2.new(.1,0,.5,-2)
    free.part.Visible=true
   end
  end,
 }

end

function Devices.drivetrain(card)
 local stats = Devices.label(card, "", .92, 42, .04, 23)
 return {height = 72, update = function(config, profile)
  local forward, reverse, turn = Hardware.driveRates(profile, Hardware.effective(config, "drivetrain", profile))
  stats.Text = string.format("Forward %.1f · Reverse %.1f studs/s\nRated turn %.1f°/s", forward, reverse, math.deg(turn))
 end}
end

function Devices.turret(card)
 local stats = Devices.label(card, "", .92, 33, .04, 23)
 return {height = 60, update = function(config, profile)
  stats.Text = string.format("Yaw / pitch %.1f°/s", math.deg(profile.Turret.TraverseSpeed * Hardware.effective(config, "turret", profile)))
 end}
end

function Devices.retaliatorMesh(card)
 local stats = Devices.label(card, "", .92, 32, .04, 23)
 return {height = 60, update = function(config)
  stats.Text = if Hardware.retaliatorOperational(config) then "Operational · OnDamageTaken" else string.format("Inactive · needs %g%%", Hardware.RetaliatorMesh.Properties.MinimumAllocation)
 end}
end

return Devices
