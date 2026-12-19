-- Validated editor metadata; it never contains executable world behavior.
local Settings={}
local systemWorlds={default=true,playground=true,traininggrounds=true,training_ground=true,training_grounds=true}
function Settings.isSystemWorld(id)
 return type(id)=="string" and systemWorlds[id:lower()]==true
end
function Settings.isTrainingWorld(id)
 return Settings.isSystemWorld(id) and id:lower()~="default"
end
local Geometry=require(script.Parent.WorldObjectGeometry)
local Tunnel=require(script.Parent.WorldTunnel)
local Heightfield=require(script.Parent.WorldHeightfield)
local Traversal=require(script.Parent.TerrainTraversal)
local Markers=require(script.Parent.GameplayMarkers)
local ZoneGeometry=require(script.Parent.GameplayZoneGeometry)
local defaultChassis=require(script.Parent.ComponentCatalog)["chassis.standard"].Properties
function Settings.deepWater(v,p,chassis)
 if not v.terrain or not v.terrain.water then return false end
 local _,level=Heightfield.surface(v.terrain,v.width,v.depth,p.X,p.Z)
 return level~=nil and Traversal.waterBlocked(level-p.Y,chassis or defaultChassis)
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
Settings.GroundMaterials=table.freeze({"Grass","Concrete","Sand","Slate","Ice","Mud","Asphalt","WoodPlanks"})
local function vector(v,n,limit)
 assert(type(v)=="table" and #v==n,"Invalid world vector")
 for _,x in v do assert(finite(x) and math.abs(x)<=limit,"Invalid world vector value") end
end
function Settings.numbered(v)return #v.spawns==0 or v.spawns[1].slot~=nil end
function Settings.ready(v)
 local count=0;local seen={}
 for _,p in v.spawns do if type(p.slot)=="number" and p.slot%1==0 and p.slot>=1 and p.slot<=5 and not seen[p.slot] then seen[p.slot]=true;count+=1 end end
 assert(count==5 and #v.spawns==5,"World is not playable: five starting zones must be defined first ("..count.."/5 placed). Use Gameplay Markers in the left toolbar. You can still Save this draft.")
 local slots={};for _,p in v.spawns do assert(type(p.slot)=="number" and p.slot%1==0 and p.slot>=1 and p.slot<=5 and not slots[p.slot],"Starting positions must be numbered 1–5 exactly once");slots[p.slot]=true end
end
function Settings.validate(v,draft)
 assert(type(v)=="table","Missing world settings")
 for _,n in {v.width,v.depth} do assert(finite(n) and n>=25 and n<=2000 and n%1==0,"World dimensions must be integers in [25,2000]") end
 assert(v.boundary==true,"World boundaries must be enabled")
 if v.terrain~=nil then Heightfield.validate(v.terrain,v.width,v.depth) end
 Tunnel.validate(v)
 assert(type(v.ground)=="table" and table.find(Settings.GroundMaterials,v.ground.material),"Invalid ground material")
 vector(v.ground.color,3,255); for _,c in v.ground.color do assert(c>=0,"Invalid ground color") end
 assert(type(v.spawns)=="table","Missing starting positions")
 local numbered=Settings.numbered(v)
 assert(if numbered then #v.spawns<=5 and (draft or #v.spawns==5) else #v.spawns==2,"Place all five tank starting positions (1–5) before playing")
 local seen={}
 for _,p in v.spawns do
  local key=if numbered then p.slot else p.tank
  assert((if numbered then type(key)=="number" and key%1==0 and key>=1 and key<=5 else key=="Boomer" or key=="Rattler") and not seen[key],"Duplicate/invalid tank starting position")
  seen[key]=true; vector(p.position,3,2000)
  assert(p.position[2]==0 and math.abs(p.position[1])<=v.width/2-(if numbered then 20 else 7) and math.abs(p.position[3])<=v.depth/2-(if numbered then 20 else 7),"Spawn outside playable ground")
  assert(p.elevation==nil or (finite(p.elevation) and math.abs(p.elevation)<=2000),"Invalid starting elevation")
  assert(finite(p.heading),"Invalid spawn heading")
 end
 for i,p in v.spawns do for j=1,i-1 do local a,b=p.position,v.spawns[j].position;assert((a[1]-b[1])^2+(a[3]-b[3])^2>=(if numbered then 40^2 else 14^2),"Tank starting areas overlap; numbered centers need 40 studs clearance") end end
 assert(type(v.zones)=="table" and #v.zones<=512,"Invalid environmental zones")
 for _,z in v.zones do
  assert(z.kind=="Water" or z.kind=="Mud","Unsupported environmental behavior")
  for _,k in {"x","z","rx","rz","speed"} do assert(finite(z[k]),"Invalid environmental region") end
  assert(z.rx>0 and z.rz>0 and z.rx<=2000 and z.rz<=2000 and z.speed>0 and z.speed<=1,"Invalid region limits")
 end
 return v
end
function Settings.blocked(position,body,radius)
 radius=radius or 6
 local p=body.state.position; local yaw=body.state.yaw or 0
 if body.bottom and body.top and (p.Y+body.bottom>=position.Y+6 or p.Y+body.top<=position.Y) then return false end
 local dx,dz=position.X-p.X,position.Z-p.Z; local c,s=math.cos(yaw),math.sin(yaw)
 return math.abs(c*dx-s*dz)<body.halfX+radius and math.abs(s*dx+c*dz)<body.halfZ+radius
end
-- Follow a selected walkable plane when sampling another point on the deck.
-- The local tolerance selects the intended floor without jumping to a higher
-- overhang or dropping through a hole to a lower level.
function Settings.spawnSurface(support,x,z,height,reference)
 local expected=if reference then Geometry.planeHeight(reference,x,z) else height
 if not expected then return nil end
 local y,surface=support(x,z,expected+.5)
 if y and math.abs(y-expected)<=.5 then return y,surface end
end

-- Check the oriented hull footprint on the authored support plane.
function Settings.spawnSupportOffsets(chassis,yaw)
 local halfWidth,halfLength=chassis.CollisionWidth/2,chassis.CollisionLength/2
 local c,s=math.cos(yaw),math.sin(yaw)
 local offsets={}
 for _,x in {0,-halfWidth,halfWidth} do
  for _,z in {0,-halfLength,halfLength} do
   table.insert(offsets,Vector2.new(c*x+s*z,-s*x+c*z))
  end
 end
 return offsets
end

function Settings.elevatedSupport(bodies,x,y,z)
 for _,offset in {{0,0},{-6,0},{6,0},{0,-6},{0,6}} do
  local supported=false
  for _,body in bodies do
   local geometry=body.surface
   local top=geometry and geometry.up.Y>=Geometry.MinSupportNormal and Geometry.support(geometry,x+offset[1],z+offset[2],y+.05)
   if top and top>=y-.05 then supported=true;break end
  end
  if not supported then return false end
 end
 return true
end

function Settings.hasStartingSupport(spawn,bodies)
 local yaw=math.rad(spawn.heading)
 for _,side in if spawn.slot then {0,-12,12} else {0} do
  if not Settings.elevatedSupport(bodies,spawn.position[1]+math.cos(yaw)*side,spawn.elevation,
   spawn.position[3]-math.sin(yaw)*side) then return false end
 end
 return true
end

function Settings.checkSpawns(v,bodies)
 for _,spawn in v.spawns do
  local p=Vector3.new(spawn.position[1],spawn.elevation or Heightfield.sample(v.terrain,v.width,v.depth,spawn.position[1],spawn.position[3]),spawn.position[3])
  assert(not spawn.elevation or Settings.hasStartingSupport(spawn,bodies),"Elevated starting area needs fitted support under each tank")
  for _,body in bodies do assert(not Settings.blocked(p,body,if Settings.numbered(v) then 20 else 6),"Starting position "..tostring(spawn.slot or spawn.tank).." intersects solid "..tostring(body.id)) end
 end
end
function Settings.spawn(v,kind,index,bodies,chassis)
 local anchor
 local numbered=Settings.numbered(v)
 for _,p in v.spawns do if (numbered and p.slot==(index-1)%5+1) or (not numbered and p.tank==kind) then anchor=p end end
 assert(anchor,"Missing tank spawn")
 -- Additional local player pairs reuse configured headings and find free nearby
 -- positions deterministically; never move into an authored solid obstacle.
 for attempt=0,511 do
  local offset=if numbered then math.max(0,attempt-2)*14 elseif index==1 and attempt==0 then 0 else (index-1+attempt)*14
  local x=anchor.position[1]; local z=anchor.position[3]-offset
  if numbered and attempt<3 then
   local side=({0,-12,12})[attempt+1];local yaw=-math.rad(anchor.heading)
   x=anchor.position[1]+math.cos(yaw)*side;z=anchor.position[3]-math.sin(yaw)*side
  end
  if z< -v.depth/2+7 then z=anchor.position[3]; x+=offset end
  local p=Vector3.new(x,anchor.elevation or Heightfield.sample(v.terrain,v.width,v.depth,x,z),z)
  local clear=math.abs(x)<=v.width/2-7 and math.abs(z)<=v.depth/2-7 and not Settings.deepWater(v,p,chassis)
   and (not anchor.elevation or Settings.elevatedSupport(bodies,x,anchor.elevation,z))
  if clear then for _,body in bodies do if Settings.blocked(p,body) then clear=false; break end end end
  if clear then return p,-math.rad(anchor.heading) end
 end
 error("No safe spawn available for "..kind)
end
-- Sandbox accepts both numbered starts and the gameplay markers authors can
-- place in the same editor. These anchors only exist in runtime settings.
function Settings.sandboxStarts(document)
 local starts=table.clone(document.spawns)
 for _,marker in Markers.list(document) do
  if marker.kind~="TeamSpawn" and marker.kind~="TeamSpawnGroup" and marker.kind~="IndividualSpawn" and marker.kind~="RaceStart" then continue end
  local properties=marker.properties or {}
  for index=1,marker.capacity or 1 do
   local x,z=Markers.spawnXZ(marker,index)
   table.insert(starts,{position={x,0,z},
    heading=marker.heading,elevation=properties.elevation})
  end
 end
 return starts
end

function Settings.spawnBlocked(position,body,radius,elevated)
 radius=radius or 6
 if not Settings.blocked(position,body,radius) then return false end
 local surface=body.surface
 if elevated and surface and surface.vertices and not surface.wall then
  local centerHeight=Geometry.planeHeight(surface,position.X,position.Z)
  if centerHeight then
   -- The prism's highest vertex can be well outside the tank footprint.
   local slope=Vector2.new(surface.up.X,surface.up.Z).Magnitude/surface.up.Y
   local highestNearby=math.min(surface.position.Y+surface.extents.Y,centerHeight+slope*radius)
   if highestNearby<=position.Y+.5 then return false end
  end
 end
 if not body.polygon then return true end
 local x,z=position.X-body.state.position.X,position.Z-body.state.position.Z
 local inside=true
 local previous=body.polygon[#body.polygon]
 for _,point in body.polygon do
  local dx,dz=point.x-previous.x,point.z-previous.z
  local px,pz=x-previous.x,z-previous.z
  local length=dx*dx+dz*dz
  if length>0 then
   local t=math.clamp((px*dx+pz*dz)/length,0,1)
   if (px-dx*t)^2+(pz-dz*t)^2<radius^2 then return true end
   if dx*pz-dz*px<0 then inside=false end
  end
  previous=point
 end
 return inside
end

-- Tank-only test anchors. Never add them to saved settings or the published
-- marker list. Use actual collider bodies so high bridge decks stay passable.
function Settings.sandboxSpawn(v,kind,index,bodies,anchor,chassis)
 local radius=7
 local function candidate(x,z,elevation,heading)
  if math.abs(x)>v.width/2-radius or math.abs(z)>v.depth/2-radius then return end
  local y=elevation or Heightfield.sample(v.terrain,v.width,v.depth,x,z)
  if elevation then
   if not Settings.elevatedSupport(bodies,x,elevation,z) then return end
   -- The saved marker may round a fitted surface slightly down. Seat the
   -- tank on the authoritative center height before testing hull clearance.
   for _,body in bodies do
    local top=body.surface and Geometry.support(body.surface,x,z,elevation+.05)
    if top then y=math.max(y,top) end
   end
   y+=.001
  end
  for _,offset in {{0,0},{-radius,0},{radius,0},{0,-radius},{0,radius}} do
   local px,pz=x+offset[1],z+offset[2]
   local ground,dx,dz=Heightfield.sample(v.terrain,v.width,v.depth,px,pz,true)
   local foot=Vector3.new(px,y,pz)
   if ground>y+2 or (not elevation and (math.abs(ground-y)>2 or ((dx or 0)^2+(dz or 0)^2)>.49))
    or Settings.deepWater(v,foot,chassis) then return end
   if not elevation then
    for _,zone in v.zones do
     if zone.kind=="Water" and ((px-zone.x)/zone.rx)^2+((pz-zone.z)/zone.rz)^2<=1 then return end
    end
   end
  end
  local position=Vector3.new(x,y,z)
  for _,volume in v.sandboxZoneHazards or {} do
   if ZoneGeometry.contains(volume,position) then return end
  end
  for _,body in bodies do if not body.plane and Settings.spawnBlocked(position,body,radius,elevation~=nil) then return end end
  return position,-math.rad(heading)
 end
 if anchor then return candidate(anchor.position[1],anchor.position[3],anchor.elevation,anchor.heading) end
 local preferred
 local starts=v.sandboxStarts or v.spawns
 for _,anchor in starts do
  if anchor.tank==kind or anchor.slot==(index-1)%5+1 then preferred=anchor;break end
 end
 if preferred then
  local p,yaw=candidate(preferred.position[1],preferred.position[3],preferred.elevation,preferred.heading)
  if p then return p,yaw end
 end
 for _,anchor in starts do
  if anchor==preferred then continue end
  local p,yaw=candidate(anchor.position[1],anchor.position[3],anchor.elevation,anchor.heading)
  if p then return p,yaw end
 end
 local p,yaw=candidate(0,0,nil,0)
 if p then return p,yaw end
 -- Bounded center-out square perimeters avoid repeatedly visiting inner cells.
 local extentX,extentZ=v.width/2-radius,v.depth/2-radius
 local spacing=math.max(14,math.max(extentX,extentZ)/24)
 local maxX,maxZ=math.ceil(extentX/spacing),math.ceil(extentZ/spacing)
 local stepX,stepZ=extentX/maxX,extentZ/maxZ
 for ring=1,math.max(maxX,maxZ) do
  if ring<=maxZ then
   for x=-math.min(ring,maxX),math.min(ring,maxX) do
    p,yaw=candidate(x*stepX,-ring*stepZ,nil,0);if p then return p,yaw end
    p,yaw=candidate(x*stepX,ring*stepZ,nil,0);if p then return p,yaw end
   end
  end
  if ring<=maxX then
   for z=-math.min(ring-1,maxZ),math.min(ring-1,maxZ) do
    p,yaw=candidate(-ring*stepX,z*stepZ,nil,0);if p then return p,yaw end
    p,yaw=candidate(ring*stepX,z*stepZ,nil,0);if p then return p,yaw end
   end
  end
 end
end
return Settings
