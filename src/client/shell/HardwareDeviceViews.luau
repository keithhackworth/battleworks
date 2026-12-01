local Shared = game.ReplicatedStorage.Shared
local Hardware = require(Shared.BWChassis)
local Timing = require(Shared.WeaponTiming)
local HeatWeapon = require(Shared.RattlerWeapon)
local Geometry = require(Shared.ScannerGeometry)
local SensorConfig = require(Shared.ScannerConfig)
local Devices = {}
local background = Color3.fromRGB(20, 29, 24)
local ink = Color3.fromRGB(236, 234, 209)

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
 label.Font = Enum.Font.GothamMedium
 label.TextColor3 = ink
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

local function scannerPlot(parent, color)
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
 local sectors = {}
 for _, angle in Hardware.Angles do
  local heading=Geometry.direction(0,angle)
  local tick=block(scope,Color3.fromRGB(119,133,102),UDim2.fromOffset(3,3),
   UDim2.fromScale(.5+heading.X*.42,.5+heading.Z*.42))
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
 return function(config, reference)
  scaleLabel.Text = string.format("Rings  %g / %g / %g studs", reference / 3, reference * 2 / 3, reference)
  for _, angle in Hardware.Angles do
   local lens = config.devices["sensor"..angle]
   local visible = lens ~= nil and lens.allocation > 0 and (lens.coneWidth or 0) > 0
   local beam = sectors[angle]
   for _, segment in beam do segment.Visible = visible end
   if visible then
    local radius = .42 * lens.range * lens.distancePercent / 100 / reference
    local function point(fraction)
     local direction = Geometry.direction(0, angle + (fraction - .5) * lens.coneWidth)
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

function Devices.scanners(card, color)
 local draw = scannerPlot(card, color)
 local stats = Devices.label(card, "", .92, 46, .04, 170)
 local timing = Devices.label(card, "", .92, 30, .04, 216)
 return {
  height = 250, tuning = {"Wide Scan", "Focused Scan"},
  update = function(config, profile)
   local reference = 210
   for _, sensor in profile.Sensors do reference = math.max(reference, math.ceil(sensor.Range / 30) * 30) end
   draw(config, math.min(SensorConfig.MaxHardwareRange, reference))
   local count, minRange, maxRange, minCone, maxCone, slowest = 0, math.huge, 0, math.huge, 0, 0
   for _, angle in Hardware.Angles do
    local name = "sensor"..angle
    local lens = config.devices[name]
    if lens then
     local power = Hardware.effective(config, name, profile)
     if power > 0 then
      count += 1
      local range = lens.range * lens.distancePercent / 100
      minRange, maxRange = math.min(range, minRange), math.max(range, maxRange)
      minCone, maxCone = math.min(lens.coneWidth, minCone), math.max(lens.coneWidth, maxCone)
      slowest = math.max(slowest, lens.acquisition / power)
     end
    end
   end
   if count == 0 then
    stats.Text = "Scanner array inactive"
    timing.Text = "0 powered lenses"
    return
   end
   local function span(low, high)
    return if high - low < .001 then string.format("%.1f", high) else string.format("%.1f–%.1f", low, high)
   end
   stats.Text = string.format("Range %s studs\nAperture %s°", span(minRange, maxRange), span(minCone, maxCone))
   timing.Text = string.format("%d powered lenses · %.2f s slowest acquisition", count, slowest)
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
