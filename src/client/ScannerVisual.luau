-- Decorations use completed server observations: explicit BW or driver-only sweep.
local Config=require(game.ReplicatedStorage.Shared.ScannerConfig)
local Geometry=require(game.ReplicatedStorage.Shared.ScannerGeometry)
local Visual={}
function Visual.build(renderer,detail)
 renderer.scannerSensors={}
 renderer.scannerLenses={}
 local bunny=renderer.visualClass=="Bunny"
 local width=if bunny then 2.30 else renderer.mobility.trackX-.30
 local length=if bunny then 3.15 else renderer.mobility.straight/2+.52
 for i=1,Config.SensorCount do
  if not renderer.components.Sensors[(i-1)*45] then continue end
  local angle=(i-1)*math.pi*2/Config.SensorCount
  local x,z=math.sin(angle)*width,-math.cos(angle)*length
  local side=math.abs(math.sin(angle))
  local y=if bunny then .18+.28*side else .60+.36*side
  if z>0 then y+=.17 end
  if renderer.scorpionBenchmark then
   x=math.sin(angle)*1.50
   z=-math.cos(angle)*3.05
   y=if z < -2.6 then .10 elseif z < -2 then .35 elseif z > 2 then .99 else .92
  end
  if renderer.scannerMount then
   local mount=renderer.scannerMount
   x=math.sin(angle)*mount[1];z=-math.cos(angle)*mount[2]
   y=mount[3]-2.1
   if z < -.5 then y+=z*.20 end
  end
  -- Low-profile inserts preserve the eight original compass directions.
  local frame=CFrame.new(x,y,z)*CFrame.Angles(0,-angle,0)
  local lens
  if renderer.scorpionBenchmark or renderer.scannerMount then
   detail("ScannerSocket",Vector3.new(.56,.16,.48),Color3.fromRGB(45,52,61),"body",frame)
   lens=detail("ScannerSensor",Vector3.new(.36,.115,.29),Color3.fromRGB(77,120,136),"body",frame*CFrame.new(0,.09,-.04))
  else
   detail("ScannerSocket",Vector3.new(.69,.25,.62),Color3.fromRGB(45,52,61),"body",frame,Enum.PartType.Ball)
   lens=detail("ScannerSensor",Vector3.one*Config.LensSize,Color3.fromRGB(77,120,136),"body",frame*CFrame.new(0,.14,-.13),Enum.PartType.Ball)
  end
  table.insert(renderer.scannerSensors,lens)
  renderer.scannerLenses[i]=lens
 end
end
local function priority(event)
	return if event.kind=="tank" then (if event.affiliation=="enemy" then 4 else 3) elseif (event.kind=="wall" or event.kind=="object") then 2 else 1
end
function Visual.update(renderer,state,dt)
	renderer.sensorClock=(renderer.sensorClock or 0)+dt
	if state.health<=0 then
		renderer.sensorReadings={}
		for _,lens in renderer.scannerSensors do lens.Material=Enum.Material.SmoothPlastic; lens.Size=if renderer.scannerMount then Vector3.new(.36,.115,.29) else Vector3.one*Config.LensSize end
		return
	end
	local readings=renderer.sensorReadings or {}; renderer.sensorReadings=readings
	local seen={}
	local function observe(event)
		if not event or seen[event.serial] then return end
		seen[event.serial]=true
		local cached=readings[event.serial]
		if not cached then cached={event=event,remaining=event.remaining}; readings[event.serial]=cached end
		cached.remaining=math.max(0,math.min(cached.remaining,event.remaining)-dt)
	end
	observe(state.scanVisual)
	for _,event in state.scanBW or {} do observe(event) end
	if state.manualScannerActive then for _,event in state.scanManual or {} do observe(event) end end
	local selected={}
	for serial,cached in readings do
		if not seen[serial] then readings[serial]=nil; continue end
		if cached.remaining<=0 then continue end
		local event=cached.event
		local index=Geometry.sensorIndex(event.scannerMount or event.angle)
		local previous=selected[index]
		if not previous or priority(event)>priority(previous.event) or (priority(event)==priority(previous.event) and event.proximity>=previous.event.proximity) then selected[index]=cached end
	end
	for i,lens in renderer.scannerLenses or renderer.scannerSensors do
		local cached=selected[i]
		lens.Material=if cached then Enum.Material.Neon else Enum.Material.SmoothPlastic
		lens.Size=if renderer.scannerMount then Vector3.new(.36,.115,.29)*(if cached then 1.18 else 1)
   else Vector3.one*(if cached then Config.ActiveLensSize else Config.LensSize)
		if not cached then lens.Color=Color3.fromRGB(77,120,136); continue end
		local reading=cached.event
		local fade=math.min(1,cached.remaining/0.4)
		local proximity=reading.proximity
		if reading.kind=="tank" and reading.affiliation=="enemy" then
			lens.Color=Color3.fromRGB(77+(255-77)*fade,120+(160-145*proximity-120)*fade,136+(55-35*proximity-136)*fade)
			local noise=math.sin(renderer.sensorClock*91)+math.sin(renderer.sensorClock*137)*0.5
			local jolt=(if renderer.scannerMount then .18 else 1)*Config.MaxTremble*proximity^2*fade*noise
			lens.CFrame=lens.CFrame*CFrame.new(jolt,jolt*0.7,0)*CFrame.Angles(jolt,0,-jolt)
		elseif reading.kind=="tank" then lens.Color=Color3.fromRGB(77-27*fade,120+90*fade,136+94*fade)
		elseif reading.kind=="object" then lens.Color=Color3.fromRGB(77+178*fade,120+100*fade,136-101*fade)
		elseif reading.kind=="wall" then lens.Color=Color3.fromRGB(77+88*fade,120+49*fade,136+39*fade)
		else lens.Color=Color3.fromRGB(77+18*fade,120+(30+math.sin(renderer.sensorClock*15)*30)*fade,136+84*fade) end
	end
end
return Visual
