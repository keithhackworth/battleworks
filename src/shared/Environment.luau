local DefaultFootprint=require(script.Parent.ComponentCatalog)["chassis.standard"].Properties
-- Deterministic terrain descriptions shared by rendering and authoritative movement.
local Tunnel=require(script.Parent.WorldTunnel)
local Environment = {}
local Playground=require(script.Parent.PlaygroundTerrain)
local Surface=require(script.Parent.SurfacePhysics)
local Motion=require(script.Parent.VehicleMotion)
local WorldGeometry=require(script.Parent.WorldObjectGeometry)
local Heightfield=require(script.Parent.WorldHeightfield)
local Materials=require(script.Parent.TerrainMaterials)
-- Gentle crosswind exceeds passive rolling resistance, not powered ice grip.
Environment.IceWind=table.freeze({direction=Vector3.new(1,0,-0.35).Unit,maxForce=1.2,driftSpeed=1.5})
Environment.WindyIce=table.freeze({staticFriction=Surface.Profiles.Ice.staticFriction,kineticFriction=Surface.Profiles.Ice.kineticFriction,resistance=Surface.Profiles.Ice.resistance,passiveGrip=0.15})
function Environment.applyForces(data,state)
 local wind=data and data.wind
 if not wind then return end
 local v=Motion.ensure(state)
 local along=v.X*wind.direction.X+v.Z*wind.direction.Z
 local strength=wind.maxForce*math.clamp(1-along/wind.driftSpeed,0,1)
 Motion.force(state,wind.direction*strength)
end
function Environment.setPhysicsSurfaces(data,regions)
 data.physicsSurfaces=Surface.prepare(regions)
end
local function noise(i, seed)
	local n = math.sin(i*127.1+seed*311.7)*43758.5453
	return n-math.floor(n)
end
local function inside(zone, x, z)
	return ((x-zone.x)/zone.rx)^2+((z-zone.z)/zone.rz)^2 <= 1
end
function Environment.create(size,weather)
 weather=weather or "Normal"
 assert(weather=="Normal" or weather=="IceWind","Unknown arena weather preset")
	local w,d=size.X,size.Y
	local data={size=size,weather=weather,rocks={},logs={},trees={},zones={
		{kind="Water",x=w*0.28,z=0,rx=w*0.16,rz=d*0.13,speed=0.9},
		{kind="Mud",x=-w*0.27,z=-d*0.04,rx=w*0.17,rz=d*0.14,speed=0.75},
		{kind="Woods",x=w*0.27,z=-d*0.36,rx=w*0.16,rz=d*0.11,speed=1},
	}}
	-- Keep the target row, central passage and southern spawn strip open.
	local function clear(x,z,r)
		return math.abs(x)+r<w/2-6 and math.abs(z)+r<d/2-6
			and math.abs(x)>10+r and z+r<d*0.12
			and math.abs(z+d*65/230)>10+r
	end
	if math.min(w,d)>=60 then
		for i=1,18 do
			local x=-w*0.28+(noise(i,1)-0.5)*w*0.28
			local z=-d*0.28+(noise(i,2)-0.5)*d*0.3
			local rx=2.5+noise(i,3)*2.5; local rz=2.5+noise(i,4)*2.5
			if clear(x,z,math.max(rx,rz)) then
				table.insert(data.rocks,{x=x,z=z,rx=rx,rz=rz,height=1+noise(i,5)*1.8})
			end
		end
		for i=1,5 do
			local x=-w*0.18+(noise(i,6)-0.5)*w*0.14
			local z=-d*0.07+(noise(i,7)-0.5)*d*0.12
			local half=4+noise(i,8)*2
			if clear(x,z,half) then table.insert(data.logs,{x=x,z=z,half=half,radius=0.65+noise(i,9)*0.3}) end
		end
		local woods=data.zones[3]
		for i=1,18 do
			local x=woods.x+(noise(i,10)-0.5)*woods.rx*1.7
			local z=woods.z+(noise(i,11)-0.5)*woods.rz*1.7
			local separated=true
			for _,tree in data.trees do if (tree.x-x)^2+(tree.z-z)^2<100 then separated=false end end
			if separated and clear(x,z,3.5) then table.insert(data.trees,{x=x,z=z,radius=0.9,height=9+noise(i,12)*4}) end
		end
	end
 if weather=="IceWind" then
  Environment.setPhysicsSurfaces(data,{{id="arena-ice",shape="box",x=0,z=0,rx=w/2+10,rz=d/2+10,priority=10,surface=Environment.WindyIce}})
  data.wind=Environment.IceWind
 end
	return data
end
function Environment.tunnels(data)
 local settings=data and data.terrainSettings
 if not settings or not settings.tunnels then return nil end
 if not data.tunnels then
  data.tunnels=Tunnel.compile(settings)
  for _,t in data.tunnels do t.material=Materials.withTraction(Materials.fromMaterial("Grass"),{Grass=t.traction}) end
 end
 return data.tunnels
end
function Environment.tunnelFloor(data,x,z,y)
 local tunnels=Environment.tunnels(data)
 if tunnels then return Tunnel.floor(tunnels,x,z,y) end
end
function Environment.terrainHeight(data,point,stats)
 if stats then stats.terrainSampleQueries+=1 end
 local x,z=point.X,point.Z
 local floor=Environment.tunnelFloor(data,x,z,point.Y+.08)
 if floor then return floor end
 if data.playground and not data.playground.authored then return Playground.sample(data.playground,x,z) end
 local settings=data.terrainSettings
 if settings then return Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z) end
 return 0
end
function Environment.sample(data,x,z,maxHeight,stats)
 if stats and not (data.playground and not data.playground.authored) then stats.terrainSampleQueries+=1 end
 if maxHeight then
  local floor,tunnel=Environment.tunnelFloor(data,x,z,maxHeight)
  if tunnel then return floor,"Tunnel",1,nil,tunnel.material end
 end
	local height,kind,speed=0,if data.weather=="IceWind" then "Ice" else "Grass",1
 if data.playground and not data.playground.authored then return Playground.sample(data.playground,x,z,stats),"Grass",1 end
 if data.terrainSettings then
  local settings=data.terrainSettings
  height=Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z)
 end
 local supportingSurface,painted,paintSpeed,paintKind
 if data.terrainSettings then
  local settings=data.terrainSettings
  local paint,water,paintTraction,cellSpeed=Heightfield.surface(settings.terrain,settings.width,settings.depth,x,z)
  paintKind,paintSpeed=paint,cellSpeed
  if paint then kind=paint;painted=Materials.withPaintTraction(Materials.fromMaterial(paint),settings.terrain,paintTraction) end
  if water and water>height+.01 and (not maxHeight or maxHeight>=height) then
   kind="Water";speed=.9;painted=Materials.withTraction(Materials.fromMaterial("Mud"),settings.terrain.traction)
  end
 end
	for _,zone in data.zones do
		if inside(zone,x,z) and data.weather~="IceWind" then kind=zone.kind; speed=zone.speed end
	end
	for _,rock in data.rocks do
		local q=((x-rock.x)/rock.rx)^2+((z-rock.z)/rock.rz)^2
		if q<1 then height=math.max(height,rock.height*math.sqrt(1-q)); kind="Rock" end
	end
	for _,log in data.logs do
		local q=(z-log.z)/log.radius
		if math.abs(x-log.x)<=log.half and math.abs(q)<1 then
			height=math.max(height,log.radius*math.sqrt(1-q*q)); kind="Log"
		end
	end
 if data.worldObjects and maxHeight then
	 local h,surface=data.worldObjects:support(x,z,maxHeight,stats)
  if h and h>=height then height=h;kind="Structure";speed=1;supportingSurface=surface;painted=nil end
 end
 local settings=data.terrainSettings
 local traction=settings and settings.terrain.traction
 if not painted and settings and kind~="Structure" and kind~="Rock" and kind~="Log" then
  local profile=Materials.forGround(settings.ground.material,kind)
  if Materials.TunableTraction[profile.surfaceType] then painted=Materials.withTraction(profile,traction) end
 end
	local speedLimit
 if settings and settings.terrain and kind~="Structure" and kind~="Log" then
  local material=if kind=="Water" or kind=="Rock" or kind=="Mud" then kind
   else paintKind or Materials.fromMaterial(settings.ground.material).surfaceType
  local defaults=settings.terrain.speed
  speedLimit=if paintSpeed~=nil and material==paintKind then paintSpeed else defaults and defaults[material]
 end
 return height,kind,speed,supportingSurface,painted,speedLimit
end
function Environment.blocked(data,x,z,radius)
	for _,tree in data.trees do
		if (x-tree.x)^2+(z-tree.z)^2<(radius+tree.radius)^2 then return true end
	end
	return false
end
function Environment.pose(data,position,yaw,footprint,stats)
 local shape=footprint or DefaultFootprint
 if data.playground and not data.playground.authored then return Playground.pose(data.playground,position,yaw,shape,stats)end
 local floor,tunnel=Environment.tunnelFloor(data,position.X,position.Z,position.Y+.01)
 if tunnel then
  local s,c=math.sin(yaw),math.cos(yaw)
  return floor,math.atan(-tunnel.slope*(s*tunnel.x+c*tunnel.z)),math.atan(tunnel.slope*(c*tunnel.x-s*tunnel.z)),"Tunnel",1,tunnel.material
 end
 local structural=data.worldObjects and data.worldObjects.footprintSupport
 local structureHeight,structurePitch,structureRoll,structureMaterial,platform,supportAsset
 if structural then
  structureHeight,structurePitch,structureRoll,structureMaterial,platform,supportAsset=data.worldObjects:footprintSupport(position,yaw,shape,stats)
 end
 local length,width=shape.ContactLength,shape.ContactWidth
	local x,z=position.X,position.Z
	local s,c=math.sin(yaw),math.cos(yaw)
 -- Procedural rocks/logs keep their suspension sampling. Structural faces
 -- have already been evaluated over the entire footprint; sampling them a
 -- second time here would reintroduce the center/cross seam and cliff bug.
 local maxHeight=if structural then nil else position.Y+WorldGeometry.MaxStep
 local points={{x,z},{x-s*length/2,z-c*length/2},{x+s*length/2,z+c*length/2},{x+c*width/2,z-s*width/2},{x-c*width/2,z+s*width/2}}
 local heights,surfaces={},{}
 local kind,speed,painted
 for i,point in points do
  local h,k,v,surface,profile=Environment.sample(data,point[1],point[2],maxHeight,stats)
  heights[i]=h;surfaces[i]=surface
  if i==1 then kind=k;speed=v;painted=profile end
 end
 -- The step limit selects a reachable surface, not a maximum height for
 -- every point along that same slope. Feet ahead on an incline can naturally
 -- be more than one step above the chassis center.
 local reference=surfaces[1]
 if not reference then
  local best=heights[1]
  for i=2,5 do
   if surfaces[i] then
    local projected=WorldGeometry.planeHeight(surfaces[i],x,z)
    if projected and projected>=best and projected<=maxHeight+.001 then reference=surfaces[i];best=projected end
   end
  end
 end
 if reference then
  kind="Structure";speed=1
  for i,point in points do
   local projected=WorldGeometry.planeHeight(reference,point[1],point[2])
   local h,_,_,surface=Environment.sample(data,point[1],point[2],math.max(maxHeight,projected+WorldGeometry.MaxStep),stats)
   -- A real contact under another part of the footprint can support a track
   -- over a narrow board edge or short join. Once all contacts leave, no
   -- reference survives and ordinary gravity resumes. Overhead structures
   -- cannot become references without first passing the original step limit.
   heights[i]=if surface then h else math.max(h,projected)
  end
 end
 local center,front,rear,right,left=table.unpack(heights)
 local terrainHeight=math.max(center,(front+rear+right+left)/4)
 local tunnels=Environment.tunnels(data)
 if tunnels then
  local roof,shape=Tunnel.roof(tunnels,x,z,position.Y+WorldGeometry.MaxStep)
  if roof and roof>terrainHeight and (not structureHeight or roof>structureHeight) then
   return roof,math.atan(-shape.slope*(s*shape.x+c*shape.z)),0,"Structure",1,Materials.fromMaterial("Concrete")
  end
 end
 local traction=data.terrainSettings and data.terrainSettings.terrain.traction
 if structureHeight and structureHeight>=terrainHeight then
  return structureHeight,structurePitch,structureRoll,"Structure",1,structureMaterial and Materials.withTraction(structureMaterial,traction),platform,supportAsset
 end
 local material=if reference then reference.material and Materials.withTraction(reference.material,traction)
  elseif data.terrainSettings then painted or Materials.withTraction(Materials.forGround(data.terrainSettings.ground.material,kind),data.terrainSettings.terrain.traction)
  elseif kind=="Rock" or kind=="Log" then Materials.fromMaterial("Rock") else nil
	return terrainHeight, math.atan2(front-rear,length),
		math.atan2(right-left,width),kind,speed,material
end
return Environment
