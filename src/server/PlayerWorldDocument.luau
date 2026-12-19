local ContactEffects=require(game.ReplicatedStorage.Shared.AssetContactEffects)
-- Trust boundary for player-authored v2 documents. Uses the existing schema,
-- native catalog, placement loader and interaction system; accepts no code.
local Shared=game.ReplicatedStorage.Shared
local Document=require(Shared.WorldEditorDocument)
local Settings=require(Shared.WorldSettings)
local Paths=require(Shared.AssetPaths)
local Placement=require(Shared.ModelPlacement)
local Visual=require(Shared.AssetGeometry)
local Fit=require(script.Parent.MeshCollisionFit)
local Shapes=require(Shared.WorldShapes)
local Adapter={}
local function keys(value,allowed)
 assert(type(value)=="table","Expected a world record")
 for key in value do assert(allowed[key],"Unsupported world property: "..tostring(key)) end
end
local function array(value,limit)
 assert(type(value)=="table" and #value<=limit,"World array exceeds its limit")
 for k in value do assert(type(k)=="number" and k%1==0 and k>=1 and k<=#value,"Invalid world array") end
end
function Adapter.validate(raw,items,assets,assetCatalog)
 keys(raw,{schemaVersion=true,id=true,name=true,description=true,settings=true,objects=true,spawns=true,gameplay=true})
 assert(raw.schemaVersion==2,"Expected authoring schema v2")
 assert(type(raw.description)=="string" and #raw.description<=1000,"Description exceeds 1000 characters")
 keys(raw.settings,{width=true,depth=true,ground=true,boundary=true,terrain=true,tunnels=true})
 keys(raw.settings.ground,{material=true,color=true});array(raw.settings.ground.color,3)
 array(raw.objects,512);array(raw.spawns,5);assert(type(raw.gameplay)=="table","Missing gameplay metadata")
 local settings={width=raw.settings.width,depth=raw.settings.depth,ground=raw.settings.ground,boundary=raw.settings.boundary,terrain=raw.settings.terrain,tunnels=raw.settings.tunnels,spawns=raw.spawns,zones={}}
 local ids={}
 for _,spawn in raw.spawns do
  keys(spawn,{id=true,tank=true,slot=true,position=true,heading=true,elevation=true});array(spawn.position,3)
  assert(type(spawn.id)=="string" and spawn.id:match("^[a-zA-Z][a-zA-Z0-9_-]*$") and #spawn.id<=64 and not ids[spawn.id],"Invalid spawn ID")
  ids[spawn.id]=true
 end
 Settings.validate(settings,true)
 local catalog=Document.catalog(items)
 Document.resolveAttachments(raw)
 local specs={}
 for _,object in raw.objects do
  keys(object,{id=true,shape=true,name=true,type=true,asset=true,position=true,rotation=true,scale=true,stretch=true,solid=true,destructible=true,hp=true,bounds=true,motion=true,spin=true,regenerates=true,durability=true,regenerationDelay=true,traction=true,transparent=true,tint=true,contactEffects=true,sound=true,attachment=true})
  array(object.position,3);array(object.rotation,3)
  local item=catalog.byPath[object.asset]
  assert(item and item.id==object.type,"Asset is not available in this experience")
  local model,faces,walls
  if assetCatalog and item.model~=Shapes.asset then
   model=assetCatalog:prepare(item)
   assert(model,item.loadError or "Asset is not available in this experience")
  else
   assert(item.available,"Asset is not available in this experience")
  end
  assert((item.model==Shapes.asset)==(object.shape~=nil),"Invalid authored shape")
  local size
  if object.shape then
   local bounds
   bounds,faces,walls=Shapes.compile(object.shape)
   size=Vector3.new(table.unpack(bounds))
  elseif model then
   size=Vector3.new(table.unpack(item.size))
  else
   model=assert(Paths.resolve(assets,item.model),"Native asset unavailable")
   local _
   _,size=Visual.measure(model)
  end
  -- Never trust client-supplied dimensions for spawn/boundary validation.
  object.bounds={size.X,size.Y,size.Z}
  if object.stretch then array(object.stretch,3) end
  if object.stretch and model then
   item.stretchable=Placement.stretchPart(model)~=nil and not item.zone
   item.resizeAxes=Placement.resizeAxes(model,item.resizeAxes)
  end
  if not assetCatalog and item.collider and item.collider.fit=="mesh" then item.collider.boxes=Fit.profile(model) end
  if item.collider and not faces then Visual.checkFaceProfile(size,item.collider)end
  Document.checkEntry(raw,catalog,object)
  if object.stretch and item.resizeAxes then Placement.checkResizeSize(model,object.scale,object.stretch) end
  local spec={id=object.id,name=object.name,shape=object.shape,bounds=object.bounds,asset=item.model,source=item.source,template=item.model,
   objectType=if object.shape then "DrawnShape" else (item.category or "Asset"),assetId=object.type,assetPath=object.asset,assetSource=item.source,
   position=Vector3.new(table.unpack(object.position)),rotation=Vector3.new(table.unpack(object.rotation)),scale=object.scale,stretch=object.stretch,resizeAxes=item.resizeAxes,motion=object.motion,spin=object.spin,traction=object.traction,transparent=object.transparent,tint=object.tint,contactEffects=object.contactEffects,sound=object.sound,attachment=object.attachment}
  if object.shape and object.shape.followTerrain then
   spec.terrainSettings=settings
  elseif item.collider then
   local c=item.collider
   spec.interaction={solid=ContactEffects.blocks(object),destructible=object.destructible,hp=object.hp,durability=if object.destructible then object.durability else nil,regenerates=object.regenerates,regenerationDelay=object.regenerationDelay,fractions=Vector3.new(c.widthFraction,c.heightFraction,c.depthFraction),fit=c.fit,boxes=c.boxes,faces=faces or c.faces,bases=c.bases,walls=walls or c.walls,sourceSize=c.sourceSize}
  end
  table.insert(specs,spec)
  if item.zone then table.insert(settings.zones,{kind=item.zone,x=object.position[1],z=object.position[3],rx=size.X*object.scale/2,rz=size.Z*object.scale/2,speed=if item.zone=="Water" then .9 else .75}) end
 end
 Settings.validate(settings,true)
 local document=Document.export(raw,catalog)
 local markers=require(Shared.GameplayMarkers)
 local height=require(Shared.WorldHeightfield)
 settings.configurationZones={}
 settings.groundLabels={}
 for _,marker in markers.list(document) do
  local x,z=marker.position[1],marker.position[3]
  local y=marker.properties.elevation or height.sample(settings.terrain,settings.width,settings.depth,x,z)
  if marker.kind=="ConfigurationZone" then
   table.insert(settings.configurationZones,{id=marker.id,x=x,y=y,z=z,halfX=marker.properties.zoneWidth/2,halfZ=marker.properties.zoneDepth/2,
    yaw=-math.rad(marker.heading)})
  elseif marker.kind=="GroundLabel" then
   table.insert(settings.groundLabels,{x=x,y=y,z=z,width=marker.properties.labelWidth,depth=marker.properties.labelDepth,
    yaw=-math.rad(marker.heading),text=marker.properties.text})
  end
 end
 return document,specs,settings
end
return Adapter
