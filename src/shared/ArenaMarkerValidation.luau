local ContactEffects=require(script.Parent.AssetContactEffects)
local Markers=require(script.Parent.GameplayMarkers)
local Height=require(script.Parent.WorldHeightfield)
local Traversal=require(script.Parent.TerrainTraversal)
local Materials=require(script.Parent.TerrainMaterials)
local Settings=require(script.Parent.WorldSettings)
local Components=require(script.Parent.VehicleComponents)
local Geometry=require(script.Parent.WorldObjectGeometry)
local Contacts=require(script.Parent.VehicleContacts)
local Validation={}

function Validation.course(markers,group)
 local seen={}
 local count=0
 for _,marker in markers do
  if marker.kind=="RaceCheckpoint" and marker.group==group then
   local sequence=marker.properties.sequence
   if seen[sequence] then return false,"Duplicate checkpoint "..sequence.." ("..marker.id..")" end
   seen[sequence]=true;count+=1
  end
 end
 for sequence=1,count do if not seen[sequence] then return false,"Race checkpoints must be contiguous from 1. Missing "..sequence end end
 return true
end

function Validation.collisionBoxes(document,specs)
 local result={}
 for index,spec in specs do
  local collider=spec.interaction
  if collider and collider.solid then
   local entry=document.objects[index]
   local bounds={}
   for axis,size in entry.bounds do bounds[axis]=size*(entry.stretch and entry.stretch[axis] or 1) end
   local f=collider.fractions
   local source=Geometry.from(entry.position,entry.rotation,bounds,entry.scale,{f.X,f.Y,f.Z})
   local boxes=if collider.fit=="faces" then Geometry.faces(source,collider.faces,collider.bases,collider.walls) else Geometry.cells(source,collider.boxes)
   for _,box in boxes do
    local colliderBody
    if box.points then
     local extent=box.extents.Y
     colliderBody=Contacts.polygon(entry.id,box.points,box.position.Y-extent,box.position.Y+extent,box.wall)
     if colliderBody then colliderBody.surface=box end
    end
    table.insert(result,{id=entry.id,name=entry.name,box=box,heading=math.rad(entry.rotation[2]),colliderBody=colliderBody})
   end
  end
 end
 return result
end

function Validation.teamSpawns(document,markers,vehicles,collisionBoxes,raceSlots)
 local settings=document.settings
 local field=settings.terrain
 vehicles=vehicles or {Components.default("Boomer"),Components.default("Rattler")}
 local clearance,heightClearance,halfWidth,halfDepth=0,0,0,0
 for _,vehicle in vehicles do
  local size=vehicle.Chassis.Hitbox
  clearance=math.max(clearance,Vector2.new(size.X,size.Z).Magnitude/2)
  heightClearance=math.max(heightClearance,size.Y)
  halfWidth=math.max(halfWidth,vehicle.Chassis.CollisionWidth/2)
  halfDepth=math.max(halfDepth,vehicle.Chassis.CollisionLength/2)
 end
 local positions={}
 local cell=if raceSlots then 2*math.sqrt(halfWidth^2+halfDepth^2)+1 else clearance*2
 local bodies=collisionBoxes or {}
 for _,object in if collisionBoxes then {} else document.objects do
  if ContactEffects.blocks(object) then
   local bounds={}
   for i,size in object.bounds do bounds[i]=size*(object.stretch and object.stretch[i] or 1) end
   table.insert(bodies,{id=object.id,name=object.name,box=Geometry.from(object.position,object.rotation,bounds,object.scale),heading=math.rad(object.rotation[2])})
  end
 end
 for _,marker in markers do
  if marker.kind~="TeamSpawn" and marker.kind~="TeamSpawnGroup" and marker.kind~="IndividualSpawn" and marker.kind~="RaceStart" and marker.kind~="RaceRecovery" then continue end
  for slot=1,if raceSlots then raceSlots[marker.id] else marker.capacity or 1 do
   local x,z
   if raceSlots then x,z=Markers.raceSlotXZ(marker,slot) else x,z=Markers.spawnXZ(marker,slot) end
   local anchor=marker.properties.elevation
   local supporting={}
   local function fitted(px,pz,maxHeight)
    local terrain=Height.sample(field,settings.width,settings.depth,px,pz)
    local best,surface
    for _,body in bodies do
     local height=Geometry.support(body.box,px,pz,maxHeight)
     if height and height>=terrain and (not best or height>best) then best,surface=height,body.box end
    end
    return best,surface
   end
   local center,centerSurface
   if anchor then
    local referenceY,reference=Settings.spawnSurface(fitted,marker.position[1],marker.position[3],anchor)
    center,centerSurface=Settings.spawnSurface(fitted,x,z,referenceY or anchor,reference)
    if centerSurface then supporting[centerSurface]=true end
   else
    center=Height.sample(field,settings.width,settings.depth,x,z)
   end
   local function supportAt(px,pz)
    if not anchor then
     local terrain,dx,dz=Height.sample(field,settings.width,settings.depth,px,pz,true)
     return terrain,dx,dz,false
    end
    local height,surface=Settings.spawnSurface(fitted,px,pz,center,centerSurface)
    if not height then return nil end
    supporting[surface]=true
    local up=surface.up
    return height,-up.X/up.Y,-up.Z/up.Y,true
   end
   local function fail(reason,key,other,required)
    return false,(marker.name or marker.id).." / position "..slot..": "..reason,
     {code="clearance",entity=marker.id,slot=slot,key=key,other=other,required=required,x=x,z=z}
   end
   if math.abs(x)+clearance>settings.width/2 or math.abs(z)+clearance>settings.depth/2 then return fail("move the tank footprint inside the boundary","bounds",nil,{settings.width/2-clearance,settings.depth/2-clearance}) end
   local y=center
   if not y then return fail("choose an elevation with fitted solid support","elevation") end
   local body=if raceSlots then Contacts.box(marker.id,Vector3.new(x,y,z),halfWidth,halfDepth,0,heightClearance,-math.rad(marker.heading)) else nil
   local cx,cz=math.floor(x/cell),math.floor(z/cell)
   for i=cx-1,cx+1 do for j=cz-1,cz+1 do
    for _,previous in positions[i..":"..j] or {} do
     local overlap=if body then Contacts.overlap(body,previous.body)
      else math.abs(y-previous.y)<heightClearance and (Vector2.new(x,z)-previous.point).Magnitude<cell
     if overlap then return fail("increase spacing from "..previous.id,"spacing",previous.id,cell) end
    end
   end end
   local key=cx..":"..cz
   positions[key]=positions[key] or {}
   table.insert(positions[key],{id=marker.id,point=Vector2.new(x,z),y=y,body=body})
   for _,vehicle in vehicles do
    local offsets=if anchor then Settings.spawnSupportOffsets(vehicle.Chassis,-math.rad(marker.heading))
     else {Vector2.zero,Vector2.new(clearance,0),Vector2.new(-clearance,0),Vector2.new(0,clearance),Vector2.new(0,-clearance)}
    for _,offset in offsets do
     local px,pz=x+offset.X,z+offset.Y
     if math.abs(px)>settings.width/2 or math.abs(pz)>settings.depth/2 then return fail("move the tank footprint inside the boundary","bounds",nil,{settings.width/2-clearance,settings.depth/2-clearance}) end
     local elevation,dx,dz,structure=supportAt(px,pz)
     if not elevation then return fail("provide support under the entire tank footprint","support") end
     local profile
     if structure then profile=Materials.fromMaterial("Concrete")
     elseif field then
      local material,_,traction=Height.surface(field,settings.width,settings.depth,px,pz)
      profile=Materials.withPaintTraction(Materials.fromMaterial(material or settings.ground.material),field,traction)
     end
     local rating=if profile then Traversal.classify(math.atan(dx),math.atan(dz),profile) else "Easy"
     if Settings.deepWater(settings,Vector3.new(px,elevation,pz),vehicle.Chassis) then return fail("choose shallower water or dry ground","water") end
     if rating=="Impossible" or rating=="Treads" and vehicle.Mobility.Kind~="Tracked" then return fail("choose terrain traversable by the permitted tanks","terrain") end
    end
   end
   local position=Vector3.new(x,if anchor then y+.001 else y,z)
   for _,body in bodies do
    if supporting[body.box] then continue end
    local blocked=if body.box.points then body.colliderBody and Settings.spawnBlocked(position,body.colliderBody,clearance,anchor~=nil)
     else Geometry.spawnBlocked(body.box,body.heading,{position.X,position.Y,position.Z},clearance)
    if blocked then return fail("tank spawn needs clearance from solid asset "..(body.name or body.id),"blocked",body.id) end
   end
  end
 end
 return true
end
return Validation
