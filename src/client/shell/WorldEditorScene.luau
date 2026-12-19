local ContactEffects=require(game.ReplicatedStorage.Shared.AssetContactEffects)
local Shapes=require(game.ReplicatedStorage.Shared.WorldShapes)
local Shared=game.ReplicatedStorage.Shared
local Placement=require(Shared.ModelPlacement)
local Paths=require(Shared.AssetPaths)
local Math=require(Shared.WorldEditorMath)
local Snap=require(Shared.WorldEditorSnap)
local Geometry=require(Shared.WorldObjectGeometry)
local Settings=require(Shared.WorldSettings)
local AudioFill=require(Shared.AudioSurfaceFill)
local Visual=require(Shared.AssetGeometry)
local StartingAreas=require(Shared.StartingAreas)
local Heightfield=require(Shared.WorldHeightfield)
local TerrainSurface=require(Shared.WorldTerrainSurface)
local Traversal=require(Shared.TerrainTraversal)
local Materials=require(Shared.TerrainMaterials)
local Components=require(Shared.VehicleComponents)
local Document=require(Shared.WorldEditorDocument)
local Audio=require(Shared.WorldSound)
local Attachment=require(Shared.AssetAttachment)
local Scene={};Scene.__index=Scene
local snapLabelSize=24
local snapLabelOffset=Vector2.new(-12,-26)
local edgeLimit=32
local function part(parent,name,size,frame,color,transparency)
 local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
 p.Size=size;p.CFrame=frame;p.Color=color;p.Transparency=transparency or 0;p.Parent=parent;return p
end
local Markers=require(Shared.GameplayMarkers)
local ZoneGeometry=require(Shared.GameplayZoneGeometry)
local function drawTerrainZone(model,marker,settings,editable,selected)
 local color=if selected then Color3.fromRGB(255,209,91) elseif marker.team then Markers.teamColor(marker.team)
  else Color3.fromRGB(table.unpack(Markers.types[marker.kind].color))
 local edges=model:GetChildren()
 local count=0
 ZoneGeometry.wire(ZoneGeometry.volume(marker,settings),function(a,b)
  -- Keep individual preview parts within the supported world/part size.
  local segments=math.ceil((b-a).Magnitude/2000)
  for i=1,segments do
   local start,finish=a+(b-a)*(i-1)/segments,a+(b-a)*i/segments
   count+=1
   local edge=edges[count]
   if not edge then edge=part(model,"TerrainZoneBoundary",Vector3.one,CFrame.new(),color,.2) end
   edge.Size=Vector3.new(.18,.18,(finish-start).Magnitude)
   edge.CFrame=CFrame.lookAt((start+finish)/2,finish)
   edge.Color=color;edge.CanQuery=editable
  end
 end)
 for i=count+1,#edges do edges[i]:Destroy() end
end

local function markerVisualKey(marker,height,normal)
 local key={marker.kind,marker.heading,height,marker.position[1],marker.position[3],marker.team or "",marker.capacity or 0,marker.name or ""}
 for _,name in {"sequence","width","depth","height","spacing","radius","text","labelWidth","labelDepth","zoneWidth","zoneDepth","bottomOffset","pitch","roll","verticalMode"} do table.insert(key,marker.properties[name] or 0) end
 if normal then table.insert(key,normal.X);table.insert(key,normal.Y);table.insert(key,normal.Z) end
 return table.concat(key,":")
end

local function markerModel(parent,marker,height,editable,normal,settings)
 local model=Instance.new("Model");model.Name="GameplayMarker";model.Parent=parent
 if editable then model:SetAttribute("EditorObjectId",marker.id) end
 local definition=Markers.types[marker.kind]
 local color=Color3.fromRGB(table.unpack(definition.color))
 if marker.team then color=Markers.teamColor(marker.team) end
 local pose=CFrame.new(marker.position[1],height+.3,marker.position[3])*CFrame.Angles(0,-math.rad(marker.heading),0)
 local props=marker.properties
 local size=if definition.shape=="line" then Vector3.new(props.width,.2,2)
  elseif definition.shape=="group" then Vector3.new((marker.capacity-1)*props.spacing+8,.2,8)
  elseif definition.shape=="zone" then Vector3.new(props.radius*2,.2,props.radius*2)
  elseif definition.shape=="configuration" then Vector3.new(props.zoneWidth,.2,props.zoneDepth)
  elseif definition.shape=="groundLabel" then Vector3.new(props.labelWidth,.2,props.labelDepth) else Vector3.new(8,.2,8)
 if definition.shape=="group" and normal then
  local heading=math.rad(marker.heading)
  local x,z=math.cos(heading),math.sin(heading)
  local right=Vector3.new(x,-(normal.X*x+normal.Z*z)/normal.Y,z).Unit
  local back=right:Cross(normal).Unit
  pose=CFrame.fromMatrix(Vector3.new(marker.position[1],height+.3,marker.position[3]),right,normal,back)
  size=Vector3.new(size.X/Vector2.new(right.X,right.Z).Magnitude,size.Y,size.Z/Vector2.new(back.X,back.Z).Magnitude)
 end
 if definition.shape=="checkpoint" then
  size=Markers.checkpointSize(marker)
  local volume=part(model,"CheckpointVolume",size,Markers.checkpointPose(marker,height),color,.76)
  volume.CanQuery=editable
  size=Vector3.new(size.X,.2,size.Z)
 end
 if Markers.terrainRelative(marker) then
  drawTerrainZone(model,marker,settings,editable)
  return model
 end
 if Markers.isArenaZone(marker) then
  size=Markers.scoringZoneSize(marker)
  local right,up,back=Geometry.axes(Markers.zoneRotation(marker))
  local frame=CFrame.fromMatrix(Markers.scoringZoneCenter(marker,height),right,up,back)
  local volume=part(model,"ArenaZoneVolume",size,frame,color,.68)
  volume.CanQuery=editable
  if definition.shape=="zone" then
   volume.Shape=Enum.PartType.Cylinder
   volume.Size=Vector3.new(size.Y,size.X,size.Z)
   volume.CFrame=frame*CFrame.Angles(0,0,math.pi/2)
  end
  return model
 end
 local base=part(model,"MarkerArea",size,pose,color,.45);base.CanQuery=editable
 if definition.shape=="configuration" or definition.shape=="groundLabel" then
  local gui=Instance.new("SurfaceGui");gui.Face=Enum.NormalId.Top;gui.Parent=base
  local text=Instance.new("TextLabel");text.Size=UDim2.fromScale(.95,.95);text.BackgroundTransparency=1
  text.TextScaled=true;text.TextColor3=Color3.new(1,1,1);text.Font=Enum.Font.RobotoCondensed
  text.Text=if definition.shape=="configuration" then "CONFIGURATION ZONE" else props.text;text.Parent=gui
  return model
 end
 local capacity=if marker.kind=="RaceStart" then Markers.raceLine(marker) else 1
 for index=1,capacity do
  local facing=pose
  if capacity>1 then
   local x,z=Markers.raceSlotXZ(marker,index)
   facing=CFrame.new(x-marker.position[1],0,z-marker.position[3])*pose
  end
  part(model,"Facing",Vector3.new(.5,.23,4),facing*CFrame.new(0,.2,-3),color)
  for _,sign in {-1,1} do
   part(model,"Arrow",Vector3.new(.5,.23,2),facing*CFrame.new(.65*sign,.2,-4.5)*CFrame.Angles(0,-sign*math.pi/4,0),color)
  end
 end
 return model
end
function Scene:shapeOutline(points,plane)
 if self.shapeDraft then self.shapeDraft:Destroy();self.shapeDraft=nil end
 if not points or #points==0 then return end
 local folder=Instance.new("Folder");folder.Name="ShapeOutline";folder.Parent=self.root
 self.shapeDraft=folder
 local color=Color3.fromRGB(255,192,74)
 local previous
 for _,p in points do
  local current=Vector3.new(p[1],plane+.35,p[2])
  part(folder,"OutlinePoint",Vector3.new(.65,.25,.65),CFrame.new(current),color)
  if previous and (current-previous).Magnitude>.001 then
   part(folder,"OutlineEdge",Vector3.new(.2,.15,(current-previous).Magnitude),CFrame.lookAt((previous+current)/2,current),color)
  end
  previous=current
 end
end

function Scene:drawMotion(points,closed,selected)
 self.motionMarkers=self.motionMarkers or {}
 self.motionLines=self.motionLines or {}
 local color=if closed then Color3.fromRGB(122,234,161) else Color3.fromRGB(102,206,255)
 for i,point in points do
  local marker=self.motionMarkers[i]
  if not marker then
   marker=part(self.world,"MotionWaypoint",Vector3.one*1.5,CFrame.new(),color)
   marker.Shape=Enum.PartType.Ball;marker.Material=Enum.Material.Neon
   self.motionMarkers[i]=marker
  end
  marker.Position=point;marker.Transparency=0
  marker.Color=if i==selected then Color3.fromRGB(255,182,77) else color
  if i>1 then
   local line=self.motionLines[i-1]
   if not line then line=part(self.world,"MotionSegment",Vector3.one,CFrame.new(),color);line.Material=Enum.Material.Neon;self.motionLines[i-1]=line end
   local previous=points[i-1];local length=(point-previous).Magnitude
   line.Transparency=if length>.001 then 0 else 1
   if length>.001 then
    line.Size=Vector3.new(.24,.24,length)
    line.CFrame=CFrame.lookAt((point+previous)/2,point)
    line.Color=color
   end
  end
 end
 for i=#points+1,#self.motionMarkers do self.motionMarkers[i].Transparency=1 end
 for i=math.max(1,#points),#self.motionLines do self.motionLines[i].Transparency=1 end
end

function Scene:edgeMarkers(kind,candidates,chosen,pin)
 self.edgeLabels=self.edgeLabels or {}
 local labels=self.edgeLabels[kind] or {}
 self.edgeLabels[kind]=labels
 for i,candidate in candidates or {} do
  local label=labels[i]
  if not label then
   label=Instance.new("TextLabel");label.Name=kind.."CollisionEdge";label.Text="●"
   label.AnchorPoint=Vector2.new(.5,.5);label.Size=UDim2.fromOffset(18,18)
   label.BackgroundTransparency=1;label.TextStrokeTransparency=.1;label.ZIndex=5
   label.Parent=self.viewport;labels[i]=label
  end
  label.Position=UDim2.fromOffset(candidate.pixel.X,candidate.pixel.Y)
  local active=(chosen and chosen.edge==candidate.edge) or (pin and pin.edgeIndex==candidate.edge.index)
  label.TextColor3=if active then Color3.fromRGB(100,245,145) else Color3.fromRGB(90,210,255)
  label.TextSize=if active then 17 else 12
  label.Visible=true
 end
 for i=(candidates and #candidates or 0)+1,#labels do labels[i].Visible=false end
 self.edgeLines=self.edgeLines or {}
 local line=self.edgeLines[kind]
 if chosen then
  local camera=self.camera.CFrame
  local a=Math.project(camera,self.viewport.AbsoluteSize,chosen.edge.a,self.camera.FieldOfView)
  local b=Math.project(camera,self.viewport.AbsoluteSize,chosen.edge.b,self.camera.FieldOfView)
  if a and b then
   if not line then
    line=Instance.new("Frame");line.Name=kind.."CollisionLine";line.AnchorPoint=Vector2.new(.5,.5)
    line.BackgroundColor3=Color3.fromRGB(100,245,145);line.BorderSizePixel=0;line.ZIndex=4
    line.Parent=self.viewport;self.edgeLines[kind]=line
   end
   local delta=b-a
   line.Position=UDim2.fromOffset((a.X+b.X)/2,(a.Y+b.Y)/2)
   line.Size=UDim2.fromOffset(delta.Magnitude,2)
   line.Rotation=math.deg(math.atan2(delta.Y,delta.X))
   line.Visible=true
   return
  end
 end
 if line then line.Visible=false end
end
function Scene:projectEdges(edges,pixel)
 return Snap.screenEdges(edges,function(point)
  return Math.project(self.camera.CFrame,self.viewport.AbsoluteSize,point,self.camera.FieldOfView)
 end,pixel,edgeLimit)
end
function Scene:clearEdgeTargets()
 self.edgeTargetId=nil;self:edgeMarkers("Target")
end
function Scene.new(viewport,assets,document)
 local world=Instance.new("WorldModel");world.Name="PrivateEditorWorld";world.Parent=viewport
 local camera=Instance.new("Camera");camera.FieldOfView=48;camera.FieldOfViewMode=Enum.FieldOfViewMode.Vertical;camera.Parent=viewport;viewport.CurrentCamera=camera
 local root=Instance.new("Folder");root.Name="Objects";root.Parent=world
 local gizmos=Instance.new("Folder");gizmos.Name="Anchors";gizmos.Parent=world
 local snapGizmos=Instance.new("Folder");snapGizmos.Name="SnapHandles";snapGizmos.Parent=world
 local self=setmetatable({world=world,camera=camera,root=root,gizmos=gizmos,snapGizmos=snapGizmos,models={},assets=assets,document=document,mode="Move",wire={},snapEnds={},snapLabels={},soundMarkers={},markerBadges={},durabilityBadges={},viewport=viewport},Scene)
 for _,endpoint in {"A","B","C","D"} do
  local p=part(snapGizmos,"Snap"..endpoint,Vector3.new(2,2,2),CFrame.new(),if endpoint=="A" then Color3.fromRGB(80,215,255) else Color3.fromRGB(255,183,92),1)
  p.Shape=Enum.PartType.Ball;p.Material=Enum.Material.Neon;p:SetAttribute("EditorHandle","Snap"..endpoint);self.snapEnds[endpoint]=p
  local label=Instance.new("TextLabel");label.Name="SnapLabel"..endpoint;label.Text=endpoint;label.Size=UDim2.fromOffset(snapLabelSize,snapLabelSize);label.BackgroundTransparency=1;label.TextColor3=p.Color;label.TextSize=18;label.Font=Enum.Font.GothamBold;label.TextStrokeTransparency=.2;label.Visible=false;label.ZIndex=4;label.Parent=viewport;self.snapLabels[endpoint]=label
 end
 local s=document.settings
 self.floor=part(world,"EditorGround",Vector3.new(s.width,1,s.depth),CFrame.new(0,-.5,0),Color3.fromRGB(table.unpack(s.ground.color)));self.floor.Material=Enum.Material[s.ground.material];self.floor.CanQuery=true
 self.spawnModels={}
 self:setMode("Move")
 return self
end
function Scene:template(item) return self.assets and Paths.resolve(self.assets:FindFirstChild("Templates"),item.model) end
function Scene:make(entry,item,parent)
 if not item then return nil,"Asset is missing from the editor catalog: "..entry.asset end
 local template=not entry.shape and self:template(item)
 if not entry.shape and not template then return nil,"Native template unavailable: "..item.model end
 local model,reason=Placement.place(self.assets and self.assets:FindFirstChild("Templates"),{id=entry.id,shape=entry.shape,tint=entry.tint,template=item.model,terrainSettings=self.document.settings,bounds=entry.bounds,position=Vector3.new(table.unpack(entry.position)),rotation=Vector3.new(table.unpack(entry.rotation)),scale=entry.scale,stretch=entry.stretch,resizeAxes=item.resizeAxes},nil,parent or self.root)
 if model then
  model:SetAttribute("EditorObjectId",entry.id)
  for _,p in model:GetDescendants() do if p:IsA("BasePart") then
   p.CanQuery=entry.shape~=nil or Visual.visible(p)
   if entry.transparent then p.LocalTransparencyModifier=.65 end
   if Audio.isAsset(entry.asset) then
    p.Color=Color3.fromRGB(66,167,247);p.Transparency=.5
   end
  end end
 end
 return model,reason
end
function Scene:syncSoundTrail(record)
 local trail=record.entry.sound.trail
 local brush=record.model:FindFirstChild("Geometry")
 if not brush then return end
 local hidden=record.soundHidden
 brush.LocalTransparencyModifier=if hidden or trail then 1 else 0
 brush.CanQuery=not hidden and trail==nil
 if not trail or hidden then
  if record.trailFolder then record.trailFolder:Destroy();record.trailFolder=nil end
  return
 end
 local frame,size=brush.CFrame,brush.Size
 if record.trailFolder and record.trailData==trail and record.trailCount==#trail and record.trailFrame==frame and record.trailSize==size then return end
 if not record.trailFolder then
  record.trailFolder=Instance.new("Folder");record.trailFolder.Name="SoundTrail";record.trailFolder.Parent=self.root
  record.trailFolder:SetAttribute("EditorObjectId",record.entry.id)
  record.trailParts={}
 end
 local first=if record.trailData==trail and record.trailFrame==frame and record.trailSize==size and #record.trailParts<=#trail then #record.trailParts+1 else 1
 for i=first,#trail do
  local volume=record.trailParts[i]
  if not volume then
   volume=part(record.trailFolder,"SoundVolume",size,frame,Color3.fromRGB(66,167,247),.65)
   volume.CanQuery=true
   record.trailParts[i]=volume
  end
  volume.Size=size;volume.CFrame=frame*CFrame.new(Audio.trailOffset(trail[i],size))
 end
 for i=#record.trailParts,#trail+1,-1 do record.trailParts[i]:Destroy();record.trailParts[i]=nil end
 record.trailData,record.trailCount,record.trailFrame,record.trailSize=trail,#trail,frame,size
end
function Scene:sync(document,catalog,preview)
 self.document=document
 local settings=document.settings
 if self.traversability and not preview then
  local zones,keys={},{settings.ground.material}
  for _,entry in document.objects do
   local item=catalog.byPath[entry.asset]
   if item.zone then
    local zone={x=entry.position[1],z=entry.position[3],rx=entry.bounds[1]*entry.scale/2,rz=entry.bounds[3]*entry.scale/2,
     profile=Materials.forGround(settings.ground.material,item.zone)}
    table.insert(zones,zone);table.insert(keys,table.concat({item.zone,zone.x,zone.z,zone.rx,zone.rz},":"))
   end
  end
  local key=table.concat(keys,";")
  if self.overlayZoneKey~=key then
   self.overlayZoneKey=key;self.overlayZones=zones
   if self.terrainOverlay then self.terrainOverlay:destroy();self.terrainOverlay=nil end
  end
 end
 self:syncTerrain(settings)
 local size=Vector3.new(settings.width,1,settings.depth)
 if self.floor.Size~=size then
  self.floor.Size=size
  if self.gridStep then self:grid(true,self.gridStep) end
 end
 local material=Enum.Material[settings.ground.material]
 if self.floor.Material~=material then self.floor.Material=material end
 local color=Color3.fromRGB(table.unpack(settings.ground.color))
 if self.floor.Color~=color then self.floor.Color=color end
 local retained={}
 local previewParent
 if type(preview)=="table" then
  for _,entry in document.objects do if entry.id==preview.id then previewParent=entry;break end end
 end
 for _,entry in document.objects do
  retained[entry.id]=true
  local record=self.models[entry.id]
  local color=if entry.shape then entry.shape.color else entry.tint
  local shapeColor=color and table.concat(color,",")..":"..tostring(entry.shape and entry.shape.transparency)
  local stretchKey=if entry.stretch then table.concat(entry.stretch,",") else ""
  local terrainKey
  if entry.shape and entry.shape.followTerrain then
   terrainKey=table.concat(entry.position,",")..":"..table.concat(entry.rotation,",")..":"..settings.width..":"..settings.depth
  end
  if record and (record.entry.asset~=entry.asset or record.shapeColor~=shapeColor or record.terrainKey~=terrainKey or (terrainKey and record.terrainGeneration~=self.terrainGeneration) or record.transparent~=entry.transparent or (entry.shape and (record.stretchKey~=stretchKey or record.objectScale~=entry.scale))) then
   if record.badge then record.badge:Destroy();self.soundMarkers[entry.id]=nil end
   if record.trailFolder then record.trailFolder:Destroy() end
   if record.traversalMarker then record.traversalMarker:Destroy() end
   record.model:Destroy()
   record=nil
  end
  if not record then
   local item=catalog.byPath[entry.asset];local model,err=self:make(entry,item)
   assert(model,err);record={model=model,scale=if entry.shape then 1 else self:template(item):GetScale(),shapeColor=shapeColor,terrainKey=terrainKey,terrainGeneration=self.terrainGeneration,transparent=entry.transparent};self.models[entry.id]=record
  end
  record.entry=entry;record.item=catalog.byPath[entry.asset]
  if Audio.isAsset(entry.asset) then
   if not record.badge then
    local badge=Instance.new("TextLabel");badge.Name="SoundMarker"
    badge.AnchorPoint=Vector2.new(.5,.5);badge.Size=UDim2.fromOffset(130,24)
    badge.TextSize=13;badge.ZIndex=3;badge.BackgroundTransparency=.2
    badge.BackgroundColor3=Color3.fromRGB(23,62,79);badge.TextColor3=Color3.fromRGB(205,241,255)
    badge.Parent=self.viewport;record.badge=badge;self.soundMarkers[entry.id]=record
   end
   record.badge.Text=if entry.attachment then "🔊  ↳ "..entry.attachment.parent else "🔊"
   local hidden=self.soundBlocksHidden==true
   if record.soundHidden~=hidden then
    record.soundHidden=hidden;record.badge.Visible=false
    for _,p in Visual.parts(record.model) do
     p.LocalTransparencyModifier=if hidden then 1 else 0
     p.CanQuery=not hidden
    end
   end
  end
  if previewParent and entry.attachment and entry.attachment.parent==previewParent.id then
   entry=table.clone(entry);Attachment.apply(previewParent,entry)
  end
  if record.stretchKey~=stretchKey or record.x~=entry.position[1] or record.y~=entry.position[2] or record.z~=entry.position[3] or record.pitch~=entry.rotation[1] or record.yaw~=entry.rotation[2] or record.roll~=entry.rotation[3] or record.objectScale~=entry.scale then
   local pose={position=Vector3.new(table.unpack(entry.position)),rotation=Vector3.new(table.unpack(entry.rotation)),scale=entry.scale,
    stretch=entry.stretch,resizeAxes=record.item.resizeAxes,bounds=entry.bounds}
   if not terrainKey then
    if entry.shape then Shapes.pose(record.model,pose) else Placement.pose(record.model,record.scale,pose) end
   end
   record.stretchKey=stretchKey
   record.snapGeometry=nil
   record.snapSource=nil
   record.x=entry.position[1];record.y=entry.position[2];record.z=entry.position[3];record.pitch=entry.rotation[1];record.yaw=entry.rotation[2];record.roll=entry.rotation[3];record.objectScale=entry.scale
   record.traversalDirty=true
  end
  local traction=settings.terrain and settings.terrain.traction
  if entry.sound then self:syncSoundTrail(record) end
  if self.traversability and ContactEffects.blocks(entry) and (record.traversalDirty or not record.traversalChecked or record.traversalTraction~=traction or record.assetTraction~=entry.traction) then
   self:markStructure(record,traction)
  elseif (not self.traversability or not ContactEffects.blocks(entry)) and record.traversalChecked then
   if record.traversalMarker then record.traversalMarker:Destroy();record.traversalMarker=nil end
   record.traversalChecked=false
  end
 end
 for id,record in self.models do if not retained[id] then
  if record.traversalMarker then record.traversalMarker:Destroy() end
  if record.badge then record.badge:Destroy();self.soundMarkers[id]=nil end
  if record.trailFolder then record.trailFolder:Destroy() end
  record.model:Destroy();self.models[id]=nil
 end end
 local starts={}
 for _,spawn in document.spawns do if spawn.slot and not self.markersHidden then
  starts[spawn.id]=true
  local height=spawn.elevation or Heightfield.sample(settings.terrain,settings.width,settings.depth,spawn.position[1],spawn.position[3])
  local key=table.concat(spawn.position,",")..":"..spawn.heading..":"..spawn.slot..":"..height
  local old=self.spawnModels[spawn.id]
  if not old or old.key~=key then
   local model
   if old and old.heading==spawn.heading and old.slot==spawn.slot then
    model=old.model;model:PivotTo(CFrame.new(spawn.position[1]-old.x,height-old.height,spawn.position[3]-old.z)*model:GetPivot())
   else if old then old.model:Destroy() end;model=StartingAreas.make(self.root,spawn,true,height) end
   self.spawnModels[spawn.id]={key=key,spawn=true,model=model,entry=spawn,x=spawn.position[1],z=spawn.position[3],height=height,heading=spawn.heading,slot=spawn.slot}
  end
 end end
 if not self.markersHidden then
  for _,marker in Markers.list(document) do
   if self.hiddenZones and self.hiddenZones[marker.id] then continue end
   starts[marker.id]=true
   local height=if Markers.terrainRelative(marker) then Heightfield.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3]) else marker.properties.elevation or Heightfield.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
   local normal
   if marker.kind=="TeamSpawnGroup" then height,normal=self:groupSupport(marker,height) end
   local key=markerVisualKey(marker,height,normal)
   local old=self.spawnModels[marker.id]
   local signature
   if Markers.terrainRelative(marker) then
    signature=if old and old.key==key and old.terrainGeneration==self.terrainGeneration then old.terrainSignature
     else ZoneGeometry.terrainSignature(ZoneGeometry.volume(marker,settings))
   end
   if not old or old.key~=key or old.terrainSignature~=signature then
    local model
    if old and signature and old.terrainSignature then
     model=old.model
     drawTerrainZone(model,marker,settings,true,self.selectedTerrainZone==model)
    else
     if old then old.model:Destroy() end
     model=markerModel(self.root,marker,height,true,normal,settings)
    end
    local record={key=key,spawn=true,model=model,entry=marker,height=height,terrainSignature=signature,terrainGeneration=self.terrainGeneration}
    local badge=self.markerBadges[marker.id]
    if not badge then
     badge=Instance.new("TextLabel");badge.Name="GameplayMarkerLabel";badge.AnchorPoint=Vector2.new(.5,1)
     badge.Size=UDim2.fromOffset(150,20);badge.TextSize=13;badge.Font=Enum.Font.GothamBold
     badge.BackgroundColor3=Color3.fromRGB(24,31,23);badge.BackgroundTransparency=.22;badge.BorderSizePixel=0
     badge.TextColor3=Color3.fromRGB(255,255,245);badge.ZIndex=4;badge.Parent=self.viewport
     self.markerBadges[marker.id]=badge
    end
    badge.Text=Markers.label(marker)
    self.spawnModels[marker.id]=record
   else
    old.entry=marker;old.terrainGeneration=self.terrainGeneration
   end
  end
 end
 for id,record in self.spawnModels do
  if starts[id] then continue end
  record.model:Destroy();self.spawnModels[id]=nil
  if self.markerBadges[id] then self.markerBadges[id]:Destroy();self.markerBadges[id]=nil end
 end
 self:syncCheckpointPaths()
 self:syncDurabilityLabels()
end
function Scene:syncDurabilityLabels()
 local linked={}
 for id,record in self.models do
  if record.entry.destructible then
   for _,member in (record.entry.durability or {}).linked or {} do linked[member]=linked[member] or id end
  end
 end
 for id,badge in self.durabilityBadges do
  local record=self.models[id]
  if self.markersHidden or not record or not record.entry.destructible then
   badge:Destroy()
   self.durabilityBadges[id]=nil
  end
 end
 if self.markersHidden then return end
 for id,record in self.models do
  if not record.entry.destructible then continue end
  local badge=self.durabilityBadges[id]
  if not badge then
   badge=Instance.new("TextLabel");badge.Name="DestructibleAssetLabel";badge.AnchorPoint=Vector2.new(.5,1)
   badge.Size=UDim2.fromOffset(170,20);badge.TextSize=12;badge.Font=Enum.Font.GothamBold
   badge.BackgroundColor3=Color3.fromRGB(55,35,27);badge.TextColor3=Color3.fromRGB(255,210,174)
   badge.BackgroundTransparency=.2;badge.BorderSizePixel=0;badge.ZIndex=4;badge.Parent=self.viewport
   self.durabilityBadges[id]=badge
  end
  badge.Text=if linked[id] then "Linked to "..linked[id] elseif #((record.entry.durability or {}).linked or {})>0 then "Releases linked sections" else "Destructible · "..record.entry.hp.." HP"
 end
end

function Scene:previewDestruction(id,state,catalog)
 if self.durabilityPreviewModel then self.durabilityPreviewModel:Destroy();self.durabilityPreviewModel=nil end
 if self.durabilityPreviewParts then
  for part,transparency in self.durabilityPreviewParts do
   if part.Parent then part.LocalTransparencyModifier=transparency end
  end
 end
 self.durabilityPreviewParts=nil
 local record=id and self.models[id]
 if not record or not record.entry.destructible then return end
 local durability=record.entry.durability or {}
 if state=="Destroyed" and durability.replacement then
  local item=catalog.byPath[durability.replacement]
  if item then
   local entry=table.clone(record.entry)
   entry.asset=durability.replacement;entry.stretch=nil;entry.shape=nil
   local preview=self:make(entry,item)
   if preview then
    self.durabilityPreviewModel=preview
    for _,part in preview:GetDescendants() do if part:IsA("BasePart") then part.CanQuery=false end end
   end
  end
 end
 local parts={}
 for _,part in record.model:GetDescendants() do
  if part:IsA("BasePart") then
   parts[part]=part.LocalTransparencyModifier or 0
   part.LocalTransparencyModifier=if state=="Damaged" then .3 elseif durability.behavior=="DisableSupport" then 0 else 1
  end
 end
 self.durabilityPreviewParts=parts
end
function Scene:syncCheckpointPaths()
 local ordered={}
 for id,record in self.spawnModels do
  local marker=record.entry
  if marker.kind=="RaceCheckpoint" or marker.kind=="RaceFinish" then
   table.insert(ordered,{id=id,key=(marker.modeId or "").."/"..(marker.group or "main"),sequence=marker.properties.sequence or 513,
    position=Vector3.new(record.x or marker.position[1],record.height+1.5,record.z or marker.position[3])})
  end
 end
 table.sort(ordered,function(a,b)
  if a.key~=b.key then return a.key<b.key end
  if a.sequence~=b.sequence then return a.sequence<b.sequence end
  return a.id<b.id
 end)
 local signature={}
 for _,stage in ordered do table.insert(signature,stage.key.."/"..stage.sequence.."/"..stage.id.."/"..tostring(stage.position)) end
 local key=table.concat(signature,";")
 if key==self.checkpointPathKey then return end
 self.checkpointPathKey=key
 if self.checkpointPaths then self.checkpointPaths:Destroy();self.checkpointPaths=nil end
 if #ordered<2 then return end
 local folder=Instance.new("Folder");folder.Name="CheckpointTraversal";folder.Parent=self.root
 self.checkpointPaths=folder
 local color=Color3.fromRGB(247,186,59)
 local previous
 for _,stage in ordered do
  if previous and previous.key==stage.key then
   if previous.sequence==stage.sequence then continue end
   local delta=stage.position-previous.position
   if delta.Magnitude>.1 then
    local frame=CFrame.lookAt((previous.position+stage.position)/2,stage.position)
    part(folder,"CheckpointConnection",Vector3.new(.24,.24,delta.Magnitude),frame,color,.25)
    local head=CFrame.lookAt(previous.position+delta*.72,stage.position)
    for _,side in {-1,1} do
     local tail=head:PointToWorldSpace(Vector3.new(side*.8,0,1.4))
     part(folder,"CheckpointDirection",Vector3.new(.24,.24,(tail-head.Position).Magnitude),
      CFrame.lookAt((tail+head.Position)/2,head.Position),color,.1)
    end
   end
  end
  previous=stage
 end
end
function Scene:markStructure(record,traction)
 record.traversalDirty=false;record.traversalChecked=true
 record.traversalTraction=traction
 record.assetTraction=record.entry.traction
 local native=Placement.stretchPart(record.model)
 if not native then return end
 local slope=math.acos(math.clamp(native.CFrame.UpVector.Y,0,1))
 local material=Materials.fromMaterial(native.Material)
 local profile=if record.assetTraction~=nil then Materials.withAssetTraction(material,record.assetTraction) else Materials.withTraction(material,traction)
 local color=TerrainSurface.TraversalColors[Traversal.classify(slope,0,profile)]
 if not color then
  if record.traversalMarker then record.traversalMarker:Destroy();record.traversalMarker=nil end
  return
 end
 local marker=record.traversalMarker or part(self.world,"PlacedTraversability",Vector3.one,CFrame.new(),color,.38)
 marker.Color=color;marker.Material=Enum.Material.Neon
 marker.Size=Vector3.new(native.Size.X,.05,native.Size.Z)
 marker.CFrame=native.CFrame*CFrame.new(0,native.Size.Y/2+.06,0)
 record.traversalMarker=marker
end
function Scene:syncTerrain(settings,dirty)
 if dirty or self.paintTerrainSource~=settings.terrain or self.paintTerrainTunnels~=settings.tunnels then
  self.paintTerrainSource=settings.terrain
  self.paintTerrainTunnels=settings.tunnels
  self.terrainGeneration=(self.terrainGeneration or 0)+1
 end
 local rebuild=self.terrainData~=settings.terrain or self.tunnelData~=settings.tunnels or (settings.terrain and (not self.terrain or self.terrain.settings~=settings))
 if rebuild then
  if self.terrain then self.terrain:destroy();self.terrain=nil end
  self.terrainData=settings.terrain;self.tunnelData=settings.tunnels
  if settings.terrain then self.terrain=TerrainSurface.new(self.world,settings,false);self.terrain:all() end
 elseif dirty and self.terrain then
  for _,chunk in dirty do self.terrain:chunk(chunk[1],chunk[2]) end
 end
 self.floor.Transparency=if self.terrain then 1 else 0
 self.floor.CanQuery=self.terrain==nil
 local hidden=self.terrainHidden==true
 self.floor.LocalTransparencyModifier=if hidden then 1 else 0
 if self.terrain and (rebuild or dirty or self.lastTerrainHidden~=hidden) then
  for _,part in self.terrain.folder:GetChildren() do
   if part:IsA("BasePart") then part.LocalTransparencyModifier=if hidden then 1 else 0 end
  end
 end
 self.lastTerrainHidden=hidden
 if dirty then
  for _,record in self.spawnModels do
   if not Markers.terrainRelative(record.entry) then continue end
   local signature=ZoneGeometry.terrainSignature(ZoneGeometry.volume(record.entry,settings))
   if signature~=record.terrainSignature then
    local marker=record.entry
    record.height=Heightfield.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
    drawTerrainZone(record.model,marker,settings,true,self.selectedTerrainZone==record.model)
    record.terrainSignature=signature
    record.key=markerVisualKey(marker,record.height)
   end
   record.terrainGeneration=self.terrainGeneration
  end
 end
 if self.traversability and not hidden then
  if not self.terrainOverlay or self.overlaySource~=settings.terrain or self.overlayWidth~=settings.width or self.overlayDepth~=settings.depth
   or self.overlayMaterial~=settings.ground.material or self.overlayTunnels~=settings.tunnels then
   if self.terrainOverlay then self.terrainOverlay:destroy() end
   local config=table.clone(settings)
   config.traversalZones=self.overlayZones
   config.terrain=settings.terrain or Heightfield.new(settings.width,settings.depth)
   self.terrainOverlay=TerrainSurface.new(self.world,config,false,true);self.terrainOverlay:all()
   self.overlayTunnels=settings.tunnels;self.overlaySource=settings.terrain;self.overlayWidth=settings.width;self.overlayDepth=settings.depth;self.overlayMaterial=settings.ground.material
  elseif dirty then
   for _,chunk in dirty do self.terrainOverlay:chunk(chunk[1],chunk[2]) end
  end
 elseif self.terrainOverlay then self.terrainOverlay:destroy();self.terrainOverlay=nil end
end
function Scene.buildTankScale(viewport)
 local chassis=Components.get("Boomer").Chassis
 local size=chassis.Hitbox
 local camera=Instance.new("Camera")
 camera.FieldOfView=36
 camera.FieldOfViewMode=Enum.FieldOfViewMode.Vertical
 camera.CFrame=CFrame.lookAt(Vector3.new(18,14,-19),Vector3.new(0,size.Y*.45,-1))
 camera.Parent=viewport;viewport.CurrentCamera=camera
 local function piece(name,dimensions,x,y,z,color)
  part(viewport,name,dimensions,CFrame.new(x,y,z),color)
 end
 local hull=Color3.fromRGB(112,184,197)
 local tracks=Color3.fromRGB(56,86,101)
 piece("Footprint",Vector3.new(chassis.CollisionWidth,.04,chassis.CollisionLength),0,-.04,0,tracks)
 for _,side in {-1,1} do
  piece("Track",Vector3.new(size.X*.18,size.Y*.42,size.Z),side*size.X*.41,size.Y*.21,0,tracks)
 end
 piece("Hull",Vector3.new(size.X*.65,size.Y*.42,size.Z*.78),0,size.Y*.43,0,hull)
 piece("Turret",Vector3.new(size.X*.45,size.Y*.36,size.Z*.39),0,size.Y*.82,0,hull)
 piece("Barrel",Vector3.new(.65,.65,size.Z*.48),0,size.Y*.82,-size.Z*.40,hull)
 return chassis.CollisionWidth,chassis.CollisionLength
end
function Scene:updateSoundMarkers()
 local viewport,camera=self.viewport,self.camera
 local size=viewport.AbsoluteSize
 for _,record in self.soundMarkers do
  local badge=record.badge
  if badge and not record.soundHidden then
   local part=record.model:FindFirstChild("Geometry")
   local center=(part and part.Position) or record.model:GetPivot().Position
   local pixel=Math.project(camera.CFrame,size,center,camera.FieldOfView)
   local visible=pixel~=nil and pixel.X>=0 and pixel.X<=size.X and pixel.Y>=0 and pixel.Y<=size.Y
   badge.Visible=visible
   if visible then badge.Position=UDim2.fromOffset(pixel.X,pixel.Y) end
  end
 end
end
function Scene:updateMarkerLabels()
 local size=self.viewport.AbsoluteSize
 for id,badge in self.markerBadges do
  local record=self.spawnModels[id]
  local ground=record.entry.position
  local point=if Markers.isArenaZone(record.entry) then Markers.scoringZoneCenter(record.entry,record.height)
   else Vector3.new(ground[1],record.height+2,ground[3])
  local pixel=Math.project(self.camera.CFrame,size,point,self.camera.FieldOfView)
  badge.Visible=pixel~=nil and pixel.X>=0 and pixel.X<=size.X and pixel.Y>=0 and pixel.Y<=size.Y
  if badge.Visible then badge.Position=UDim2.fromOffset(pixel.X,pixel.Y) end
 end
 for id,badge in self.durabilityBadges do
  local point=self.models[id].model:GetPivot().Position+Vector3.new(0,2,0)
  local pixel=Math.project(self.camera.CFrame,size,point,self.camera.FieldOfView)
  badge.Visible=pixel~=nil and pixel.X>=0 and pixel.X<=size.X and pixel.Y>=0 and pixel.Y<=size.Y
  if badge.Visible then badge.Position=UDim2.fromOffset(pixel.X,pixel.Y) end
 end
end
function Scene:updateTankScale(view,offset,distance)
 local size=self.viewport.AbsoluteSize
 if size.X<=0 or size.Y<=0 then return end
 local camera=view.tankScaleViewport.CurrentCamera
 if self.scaleCameraOffset~=offset then
  self.scaleCameraOffset=offset
  camera.CFrame=CFrame.lookAt(offset,Vector3.zero)
 end
 local editorFov=self.camera.FieldOfView
 if self.scaleViewportSize==size and self.scaleDistance==distance and self.scaleEditorFov==editorFov then return end
 self.scaleViewportSize=size;self.scaleDistance=distance;self.scaleEditorFov=editorFov
 local halfTangent=math.tan(math.rad(editorFov)/2)
 -- Keep the same pixel focal length as the main viewport. The card can
 -- grow to fit close-ups without making the tank itself larger or smaller.
 local radius=10
 local projected=math.ceil(size.Y*radius/(math.max(1,distance-radius)*halfTangent))
 local minHeight=math.max(32,math.ceil(size.Y/45))
 local height=math.clamp(projected,minHeight,math.max(minHeight,math.floor(size.Y*.35)-40))
 local availableWidth=math.max(1,size.X-20)
 local minWidth=math.min(112,availableWidth)
 local maxWidth=math.min(availableWidth,math.max(minWidth,math.floor(size.X*.3)))
 local width=math.clamp(projected,minWidth,maxWidth)
 local cardSize=UDim2.fromOffset(width,height+40)
 if view.tankScaleCard.Size~=cardSize then view.tankScaleCard.Size=cardSize end
 local fieldOfView=math.deg(2*math.atan(halfTangent*height/size.Y))
 if camera.FieldOfView~=fieldOfView then camera.FieldOfView=fieldOfView end
end
function Scene:brushFootprint(point,radius)
 if not point then
  if self.brushRing then self.brushRing.Parent=nil end
  return
 end
 local segments=64
 if not self.brushRing then
  self.brushRing=Instance.new("Folder");self.brushRing.Name="TerrainBrushFootprint";self.brushLines={}
  for i=1,segments do
   local line=part(self.brushRing,"BrushEdge",Vector3.one,CFrame.new(),Color3.fromRGB(255,163,49))
   line.Material=Enum.Material.Neon;self.brushLines[i]=line
  end
 end
 if self.brushRing.Parent~=self.world then self.brushRing.Parent=self.world end
 local settings=self.document.settings
 local function ringPoint(index)
  local angle=index*2*math.pi/segments
  return Vector2.new(point.X+math.cos(angle)*radius,point.Z+math.sin(angle)*radius)
 end
 local function surface(p)
  return Vector3.new(p.X,.18+Heightfield.sample(settings.terrain,settings.width,settings.depth,p.X,p.Y),p.Y)
 end
 local previous=ringPoint(0)
 for i,line in self.brushLines do
  local nextPoint=ringPoint(i)
  local delta=nextPoint-previous
  local from,to=0,1
  for _,axis in {"X","Y"} do
   local half=(if axis=="X" then settings.width else settings.depth)/2
   local start,step=previous[axis],delta[axis]
   if math.abs(step)>1e-8 then
    local a,b=(-half-start)/step,(half-start)/step
    from,to=math.max(from,math.min(a,b)),math.min(to,math.max(a,b))
   elseif math.abs(start)>half then to=-1 end
  end
  if from<to then
   local a,b=surface(previous+delta*from),surface(previous+delta*to)
   line.Size=Vector3.new(.18,.13,(b-a).Magnitude)
   line.CFrame=CFrame.lookAt((a+b)*.5,b)
   line.Transparency=0
  else line.Transparency=1 end
  previous=nextPoint
 end
end
function Scene:startPreview(spawn,valid)
 if not spawn then if self.startGhost then self.startGhost:Destroy();self.startGhost=nil end;return end
 local settings=self.document.settings
 local x,z=spawn.position[1],spawn.position[3]
 local height=spawn.elevation or (spawn.properties and spawn.properties.elevation) or Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z)
 local normal
 if spawn.kind=="TeamSpawnGroup" then height,normal=self:groupSupport(spawn,height) end
 local position=Vector3.new(x,height,z)
 if not Markers.terrainRelative(spawn) and self.startGhost and self.startGhostSlot==(spawn.slot or spawn.kind) and self.startGhostValid==valid and self.startGhostNormal==normal then
  self.startGhost:PivotTo(CFrame.new(position-self.startGhostPosition)*self.startGhost:GetPivot())
  self.startGhostPosition=position
  return
 end
 if self.startGhost then self.startGhost:Destroy() end
 self.startGhost=if spawn.kind then markerModel(self.world,spawn,position.Y,false,normal,settings) else StartingAreas.make(self.world,spawn,false,position.Y)
 self.startGhostSlot=spawn.slot or spawn.kind;self.startGhostValid=valid;self.startGhostPosition=position;self.startGhostNormal=normal
 for _,p in self.startGhost:GetDescendants() do if p:IsA("BasePart") then p.Transparency=.4;if not valid then p.Color=Color3.fromRGB(245,90,75) end end end
end
function Scene:placementTargets(point,origin,direction,tolerance)
 if not self.placementOverlap then
  local overlap=OverlapParams.new()
  overlap.FilterType=Enum.RaycastFilterType.Include
  overlap.FilterDescendantsInstances={self.root}
  self.placementOverlap=overlap
  local ray=RaycastParams.new()
  ray.FilterType=Enum.RaycastFilterType.Include
  ray.FilterDescendantsInstances={self.root}
  self.placementRay=ray
 end
 local boxes,seen={},{}
 local hit=self.world:Raycast(origin,direction*5000,self.placementRay)
 local aim=if hit then hit.Position else point
 local function add(part)
  local parent=part
  while parent and parent.Parent~=self.root do parent=parent.Parent end
  local id=parent and parent:GetAttribute("EditorObjectId")
  local record=id and self.models[id]
  if not record or seen[id] or record.entry.sound then return end
  seen[id]=true
  local frame,size=Visual.measure(record.model,record.model:GetPivot())
  table.insert(boxes,Geometry.fromBox(frame,size))
 end
 if hit then add(hit.Instance) end
 for _,part in self.world:GetPartBoundsInRadius(aim,tolerance,self.placementOverlap) do add(part) end
 return boxes,aim
end

function Scene:placementGhosts(entries,item,valid,inheritAppearance)
 if self.ghostPath~=item.model then self:clearGhost();self.ghostPath=item.model end
 self.ghosts=self.ghosts or {}
 local template=self:template(item)
 if not template then return end
 local ok,problem=pcall(function()
  for i,entry in entries do
   local record=self.ghosts[i]
   if not record then
    local model,message=self:make(entry,item,self.world)
    assert(model,message)
    local parts=Visual.parts(model)
    local nativeColors={}
    for _,p in parts do
     nativeColors[p]=p.Color
     p.CanQuery=false;p.CanTouch=false;p.CanCollide=false
    end
    record={model=model,parts=parts,nativeColors=nativeColors}
    self.ghosts[i]=record
   end
   local poseKey=table.concat(entry.position,",")..":"..table.concat(entry.rotation,",")..":"..entry.scale..":"..table.concat(entry.stretch or {},",")
   if record.poseKey~=poseKey then
    Placement.pose(record.model,template:GetScale(),{position=Vector3.new(table.unpack(entry.position)),
     rotation=Vector3.new(table.unpack(entry.rotation)),scale=entry.scale,stretch=entry.stretch,resizeAxes=item.resizeAxes})
    record.poseKey=poseKey
   end
   local lookKey=tostring(valid)..":"..tostring(inheritAppearance)..":"..tostring(entry.transparent)..":"..table.concat(entry.tint or {},",")
   if record.lookKey~=lookKey then
    local color=if not valid then Color3.fromRGB(244,95,78) elseif entry.tint then Color3.fromRGB(table.unpack(entry.tint))
     elseif Audio.isAsset(item.model) then Color3.fromRGB(66,167,247) else Color3.fromRGB(94,224,171)
    for _,p in record.parts do
     p.Transparency=math.max(.6,p.Transparency or 0)
     p.LocalTransparencyModifier=if entry.transparent then .65 else 0
     p.Color=if valid and inheritAppearance and not entry.tint then record.nativeColors[p] else color
    end
    record.lookKey=lookKey
   end
   record.model.Parent=self.world
  end
  for i=#entries+1,#self.ghosts do self.ghosts[i].model.Parent=nil end
  self.ghostModel=entries[1] and self.ghosts[1].model or nil
 end)
 if not ok then self:clearGhost();return false,problem end
 return true
end

function Scene:clearGhost()
 for _,record in self.ghosts or {} do record.model:Destroy() end
 self.ghosts=nil;self.ghostPath=nil;self.ghostModel=nil
end
function Scene:setMode(mode,rotationAxis,markerRotation)
 self.mode=mode
 self.requestedRotationAxis=rotationAxis or "Yaw"
 self.rotationAxis=if markerRotation then "Yaw" else self.requestedRotationAxis
 for _,p in self.gizmos:GetChildren() do p:Destroy() end
 self.anchors={}
 local function anchor(code,color)
  local p=part(self.gizmos,code,Vector3.new(1.8,1.8,1.8),CFrame.new(),color);p.Material=Enum.Material.Neon;p.Shape=Enum.PartType.Ball;p.CanQuery=true;p:SetAttribute("EditorHandle",code)
  self.anchors[code]=p
 end
 if mode=="Move" then anchor("MoveX",Color3.fromRGB(248,105,90));anchor("MoveY",Color3.fromRGB(120,232,174));anchor("MoveZ",Color3.fromRGB(85,170,255))
 elseif mode=="Rotate" then
  local prefix=if self.rotationAxis=="Pitch" then "RotatePitch" elseif self.rotationAxis=="Roll" then "RotateRoll" else "Rotate"
  local color=if self.rotationAxis=="Pitch" then Color3.fromRGB(248,105,90) elseif self.rotationAxis=="Roll" then Color3.fromRGB(85,170,255) else Color3.fromRGB(245,194,75)
  for i=1,16 do anchor(prefix..i,color) end
 elseif mode=="Scale" then
  anchor("Scale",Color3.fromRGB(120,232,174))
  anchor("ScaleX",Color3.fromRGB(248,105,90));anchor("ScaleY",Color3.fromRGB(120,232,174));anchor("ScaleZ",Color3.fromRGB(85,170,255))
 elseif mode=="Resize" then
  anchor("ResizeX",Color3.fromRGB(248,105,90));anchor("ResizeY",Color3.fromRGB(120,232,174));anchor("ResizeZ",Color3.fromRGB(85,170,255))
 end
end
local function sourceEdges(record,profile)
 if not record.snapSource or record.snapSourceProfile~=profile then
  record.snapSource=Snap.sourceOptions(record.entry,profile);record.snapSourceProfile=profile
 end
 return record.snapSource
end
function Scene:selection(id,distance)
 local record=id and (self.models[id] or self.spawnModels[id])
 local relative=record and Markers.terrainRelative(record.entry)
 local selectedModel=if relative then record.model else nil
 if self.selectedTerrainZone~=selectedModel then
  if self.selectedTerrainZone and self.selectedTerrainZone.Parent then
   for _,p in self.selectedTerrainZone:GetChildren() do
    if p:IsA("BasePart") then p.Color=self.selectedTerrainZoneColor end
   end
  end
  self.selectedTerrainZone=selectedModel
  if selectedModel then
   self.selectedTerrainZoneColor=Color3.fromRGB(table.unpack(Markers.types[record.entry.kind].color))
   if record.entry.team then self.selectedTerrainZoneColor=Markers.teamColor(record.entry.team) end
   for _,p in selectedModel:GetChildren() do
    if p:IsA("BasePart") then p.Color=Color3.fromRGB(255,209,91) end
   end
  end
 end
 if record and record.soundHidden then record=nil end
 local zone=record and Markers.isArenaZone(record.entry)
 local headingOnly=record and record.spawn and not zone
 if self.mode=="Rotate" then
  local axis=if headingOnly then "Yaw" else self.requestedRotationAxis
  if self.rotationAxis~=axis then self:setMode("Rotate",self.requestedRotationAxis,headingOnly) end
 end
 local size=math.clamp(distance*.012,1,3)
 for _,p in self.gizmos:GetChildren() do
  local enabled=record~=nil and (not record.spawn or zone or (self.mode=="Move" and (p.Name~="MoveY" or Markers.canMoveGateVertically(record.entry))) or self.mode=="Rotate")
  local axis=Math.resizeAxis(p.Name)
  if axis and record then
   enabled=if record.spawn then zone or Markers.raceResizeField(record.entry,axis)~=nil
    else (self.mode~="Scale" or Document.isPrimitive(record.item)) and Document.canResize(record.item,axis,record.entry)
  end
  p.Transparency=if enabled then 0 else 1;p.CanQuery=enabled
 end
 for endpoint,p in self.snapEnds do p.Transparency=1;p.CanQuery=false;self.snapLabels[endpoint].Visible=false end
 local pin=self.snapPins and self.snapPins[id]
 self.sourceChoices=nil
 if self.snapEnabled and record and not record.spawn and record.item and self.sourcePixel and not self.draggingSnap then
  self.sourceChoices=sourceEdges(record,record.item.collider)
  if self.sourceChoices then
   local choice,candidates=self:projectEdges(self.sourceChoices,self.sourcePixel)
   self:edgeMarkers("Source",candidates,choice,pin)
  else self:edgeMarkers("Source") end
 else self:edgeMarkers("Source") end
 if not record then for _,p in self.wire do p.Transparency=1 end;return end
 if self.snapEnabled and not record.spawn then
  local ends=Snap.ends(record.entry,if pin then pin.side else self.snapSide,record.item and record.item.collider)
  for endpoint,p in self.snapEnds do
   if not ends[endpoint] then continue end
   local pinned=pin and ((not pin.edgeIndex and pin.endpoint==endpoint) or (pin.second and not pin.second.edgeIndex and pin.second.endpoint==endpoint))
   p.Color=if pinned then Color3.fromRGB(100,245,145) elseif endpoint=="A" then Color3.fromRGB(80,215,255) else Color3.fromRGB(255,183,92)
   p.Transparency=0;p.CanQuery=true;p.Size=Vector3.new(size*1.3,size*1.3,size*1.3);p.CFrame=CFrame.new(ends[endpoint])
   local pixel=Math.project(self.camera.CFrame,self.viewport.AbsoluteSize,ends[endpoint],self.camera.FieldOfView)
   local label=self.snapLabels[endpoint];label.Visible=pixel~=nil
   if pixel then label.Position=UDim2.fromOffset(pixel.X+snapLabelOffset.X,pixel.Y+snapLabelOffset.Y);label.TextColor3=p.Color end
  end
 end
 local box,bounds
 if zone then
  local right,up,back=Geometry.axes(Markers.zoneRotation(record.entry))
  box=CFrame.fromMatrix(Markers.scoringZoneCenter(record.entry,record.height),right,up,back)
  bounds=Markers.scoringZoneSize(record.entry)
 elseif self.mode=="Resize" and record.spawn and Markers.raceResizeField(record.entry,1) then
  local gate=record.model:FindFirstChild(if record.entry.kind=="RaceStart" then "MarkerArea" else "CheckpointVolume")
  box,bounds=gate.CFrame,gate.Size
 elseif record.entry.shape then
  local shape=Snap.box(record.entry)
  box,bounds=CFrame.fromMatrix(shape.position,shape.right,shape.up,shape.back),shape.size
 else box,bounds=Visual.measure(record.model) end
 local center=box.Position
 local reach=math.max(bounds.X,bounds.Y,bounds.Z)/2+size*2
 for code,p in self.anchors do
  p.Size=Vector3.new(size,size,size)
  local offset
  local axis=Math.resizeAxis(code)
  if axis then
   local axes={box.RightVector,box.UpVector,box.LookVector*-1}
   local extents={bounds.X,bounds.Y,bounds.Z}
   offset=axes[axis]*(extents[axis]/2+size*2)
  elseif self.localMove and (zone or Document.isPrimitive(record.item)) and self.mode=="Move" then
   local right,up,back=Geometry.axes(if zone then Markers.zoneRotation(record.entry) else record.entry.rotation)
   offset=({MoveX=right,MoveY=up,MoveZ=back})[code]*reach
  elseif code=="MoveY" then offset=Vector3.new(0,reach,0)
  elseif code:find("X",1,true) then offset=Vector3.new(reach,0,0)
  elseif code:find("Z",1,true) then offset=Vector3.new(0,0,reach)
  elseif code=="Scale" then offset=Vector3.new(reach,0,reach)
  else
   local i=tonumber(code:match("%d+"));local a=i*math.pi/8
   local kind=if self.rotationAxis=="Pitch" then "RotatePitch" elseif self.rotationAxis=="Roll" then "RotateRoll" else "Rotate"
   local u,v=Math.rotationBasis({rotation=if zone then Markers.zoneRotation(record.entry) else {record.pitch or 0,record.yaw or 0,record.roll or 0}},kind,self.worldRotate and (zone or Document.isPrimitive(record.item)))
   offset=(u*math.cos(a)+v*math.sin(a))*reach
  end
  local anchor=center+offset
  if relative and axis then
   local flat=ZoneGeometry.volume(record.entry,self.document.settings)
   anchor=ZoneGeometry.warp(flat,flat.center+offset)
  end
  p.CFrame=CFrame.new(anchor)
 end
 if relative then
  for _,p in self.wire do p.Transparency=1 end
  return
 end
 local index=0
 -- Actual wire geometry renders in ViewportFrames, unlike Studio Handles.
 for axis=1,3 do
  local other={};for a=1,3 do if a~=axis then table.insert(other,a) end end
  for _,u in {-1,1} do for _,v in {-1,1} do
   index+=1
   if not self.wire[index] then self.wire[index]=part(self.world,"SelectionOutline",Vector3.new(1,1,1),CFrame.new(),Color3.fromRGB(255,209,91));self.wire[index].Material=Enum.Material.Neon end
   local dimensions={.12,.12,.12};dimensions[axis]=({bounds.X,bounds.Y,bounds.Z})[axis]+.18
   local at={0,0,0};local extents={bounds.X,bounds.Y,bounds.Z};at[other[1]]=u*extents[other[1]]/2;at[other[2]]=v*extents[other[2]]/2
   local p=self.wire[index];p.Transparency=0;p.Size=Vector3.new(table.unpack(dimensions));p.CFrame=box*CFrame.new(table.unpack(at))
  end end
 end
end
function Scene:setSnap(enabled,pins,side)self.snapEnabled=enabled;self.snapPins=pins;self.snapSide=side or 0 end
function Scene:collisionSnap(record,hitOnly)
 local profile=record.item and record.item.collider
 if not Snap.hasGeometry(profile) then return nil end
 if not record.snapGeometry or record.snapProfile~=profile then
  record.snapGeometry=Snap.collisionGeometry(record.entry,profile,true);record.snapProfile=profile
 end
 if not hitOnly and not record.snapGeometry.edges then
  record.snapGeometry.edges=sourceEdges(record,profile)
 end
 return record.snapGeometry
end
local function markerColliders(scene,record)
 local entry,profile=record.entry,record.item and record.item.collider
 if not profile or not ContactEffects.blocks(entry) then return nil end
 if profile.fit=="faces" then return scene:collisionSnap(record,true).faces end
 local box=Geometry.from(entry.position,entry.rotation,Snap.bounds(entry),entry.scale,
  {profile.widthFraction,profile.heightFraction,profile.depthFraction})
 return Geometry.cells(box,profile.boxes)
end

function Scene:groupSupport(marker,height)
 local x,z=marker.position[1],marker.position[3]
 local settings=self.document.settings
 if not marker.properties.elevation then
  local y,dx,dz=Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z,true)
  local normal=Vector3.new(-(dx or 0),1,-(dz or 0)).Unit
  return y,if normal.Y>=Geometry.MinSupportNormal then normal else nil
 end
 local function fitted(px,pz,maxHeight)
  local terrain=Heightfield.sample(settings.terrain,settings.width,settings.depth,px,pz)
  local best,surface
  for _,record in self.models do
   for _,face in markerColliders(self,record) or {} do
    local y=Geometry.support(face,px,pz,maxHeight)
    if y and y>=terrain and (not best or y>best) then best,surface=y,face end
   end
  end
  return best,surface
 end
 local y,reference=Settings.spawnSurface(fitted,x,z,height)
 if y and reference then return y,reference.up end
 return height,nil
end

function Scene:markerSupport(origin,direction,terrain,snap,coordinates)
 local nearest=if terrain then (terrain-origin).Magnitude else 5000
 local settings=self.document.settings
 local colliders,models={},{}
 for _,record in self.models do
  local faces=markerColliders(self,record)
  if not faces then continue end
  colliders[record]=faces
  if record.model then models[record.model]=record end
 end
 local function fittedPoint(record,point)
  local x,z
  if coordinates then x,z=coordinates(point) else x,z=snap(point.X),snap(point.Z) end
  local y=Heightfield.sample(settings.terrain,settings.width,settings.depth,x,z)+.05
  local found=false
  for _,face in colliders[record] do
   if not Snap.isSupportFace(face) then continue end
   local height=Geometry.support(face,x,z,math.huge)
   if height and height>y then y=height;found=true end
  end
  if found then return Vector3.new(x,y,z) end
 end
 if self.world and next(models) then
  local include={}
  for model in models do table.insert(include,model) end
  local params=RaycastParams.new()
  params.FilterType=Enum.RaycastFilterType.Include
  params.FilterDescendantsInstances=include
  params.RespectCanCollide=false
  local hit=self.world:Raycast(origin,direction*nearest,params)
  local instance=hit and hit.Instance
  while instance and instance~=self.world do
   local record=models[instance]
   if record then return fittedPoint(record,hit.Position),true end
   instance=instance.Parent
  end
 end
 local selected,point
 for record,faces in colliders do
  for _,face in faces do
   if not Snap.isSupportFace(face) then continue end
   local divisor=face.up:Dot(direction)
   if divisor>=-1e-8 then continue end
   local top=if face.vertices then face.vertices[1] else face.position+face.up*face.size.Y/2
   local distance=(top-origin):Dot(face.up)/divisor
   if distance<0 or distance>=nearest then continue end
   local hit=origin+direction*distance
   if not Geometry.support(face,hit.X,hit.Z,hit.Y+.05) then continue end
   selected,point,nearest=record,hit,distance
  end
 end
 if selected then return fittedPoint(selected,point),true end
end
function Scene:nearbySnap(entry,point)
 local record=self.models[entry.id]
 local geometry=record and self:collisionSnap(record)
 if geometry then return Snap.collisionTarget(entry,geometry,point,Snap.Radius) end
 if entry.asset:sub(1,8)=="Builtin/" then return Snap.target(entry,point,Snap.Radius) end
end
local function hasSoundSurface(record)
 local profile=record.item and record.item.collider
 return ContactEffects.blocks(record.entry) and profile and profile.fit=="faces"
end
function Scene:soundSurface(origin,direction)
 local nearest,limit=nil,5000
 for _,record in self.models do
  if hasSoundSurface(record) then
   local hit,distance=Snap.collisionHit(self:collisionSnap(record,true),origin,direction,limit,true)
   if hit then nearest,limit=hit,distance end
  end
 end
 if nearest then return nearest.point,nearest.face end
end
function Scene:fillSoundSurface(origin,direction,size)
 local seed,face=self:soundSurface(origin,direction)
 if not seed then return nil,"Click a drivable collision surface." end
 local faces={}
 for _,record in self.models do
  if hasSoundSurface(record) then
   for _,candidate in self:collisionSnap(record,true).faces do
    if Snap.isSupportFace(candidate) then table.insert(faces,candidate) end
   end
  end
 end
 local points=AudioFill.sample(AudioFill.connected(faces,face),seed,size,Audio.MaxTrailPoints)
 if not points then return nil,"Fill exceeds one audio section at this brush size. Enlarge the selected Paint Audio brush or paint a smaller region." end
 return points
end
function Scene:snapTarget(origin,direction,ignore,previous,pixel)
 local include={self.floor}
 local selected,contact
 local limit=5000
 for id,record in self.models do
  if id~=ignore then
   local geometry=self:collisionSnap(record,true)
   if geometry and #geometry.faces>0 then
    local hit,distance=Snap.collisionHit(geometry,origin,direction,limit)
    if hit then selected=record;contact=hit;limit=distance end
   end
   if not geometry or #geometry.faces==0 or geometry.explicit then table.insert(include,record.model) end
  end
 end
 local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include;params.FilterDescendantsInstances=include;params.RespectCanCollide=false
 local hit=self.world:Raycast(origin,direction*5000,params)
 local onCollision=contact and (not hit or limit<=(hit.Position-origin).Magnitude)
 local hitRecord
 local instance=hit and hit.Instance
 while instance and instance~=self.world do
  local id=instance:GetAttribute("EditorObjectId")
  if id then hitRecord=self.models[id];break end
  instance=instance.Parent
 end
 if pixel then
  local hovered=if onCollision then selected else hitRecord or (self.edgeTargetId and self.models[self.edgeTargetId])
  local geometry=hovered and hovered.entry.id~=ignore and self:collisionSnap(hovered)
  local choice,candidates
  if geometry then choice,candidates=self:projectEdges(geometry.edges,pixel) end
  -- Authored connectors can extend into empty space beyond the model's ray hit.
  if not onCollision and not hitRecord and not choice then
   local best=math.huge
   local sight=if hit then (hit.Position-origin).Magnitude else limit
   for id,record in self.models do
    local profile=record.item and record.item.collider
    if id==ignore or not profile or not profile.snap then continue end
    local authored=self:collisionSnap(record)
    local pick,markers=self:projectEdges(authored.edges,pixel)
    if pick and pick.distance<best and (pick.point-origin).Magnitude<=sight+Snap.Radius then
     hovered,choice,candidates=record,pick,markers;best=pick.distance
    end
   end
  end
  if candidates and #candidates>0 then
   self.edgeTargetId=hovered.entry.id;self:edgeMarkers("Target",candidates,choice)
   if choice then return Snap.edgeTarget(hovered.entry,choice) end
  else self:clearEdgeTargets() end
 end
 if onCollision then
  return Snap.collisionTarget(selected.entry,self:collisionSnap(selected),contact.point,Snap.Radius,contact.normal)
 end
 if not hit then return nil end
 if hit.Instance==self.floor then return {point={hit.Position.X,0,hit.Position.Z},normal={0,1,0},targetId="ground",kind="ground"} end
 if hitRecord then
  local entry=hitRecord.entry
  local geometry=self:collisionSnap(hitRecord)
  if geometry and geometry.explicit then return Snap.collisionTarget(entry,geometry,hit.Position,Snap.Radius) end
  if not geometry and entry.asset:sub(1,8)=="Builtin/" then return Snap.target(entry,hit.Position,Snap.Radius,previous) end
  return {point={hit.Position.X,hit.Position.Y,hit.Position.Z},normal=if hit.Normal then {hit.Normal.X,hit.Normal.Y,hit.Normal.Z} else {0,1,0},targetId=entry.id,kind="surface"}
 end
end
function Scene:snapFeedback(target,valid)
 if not target then
  if self.snapContact then self.snapContact.Transparency=1;self.snapEdge.Transparency=1 end
  return
 end
 if not self.snapFeedbackFolder then
  local folder=Instance.new("Folder");folder.Name="SnapPreview";folder.Parent=self.world;self.snapFeedbackFolder=folder
  self.snapContact=part(folder,"SnapContact",Vector3.new(.6,.6,.6),CFrame.new(),Color3.fromRGB(100,245,145))
  self.snapContact.Shape=Enum.PartType.Ball;self.snapContact.Material=Enum.Material.Neon
  self.snapEdge=part(folder,"SnapEdge",Vector3.new(.14,.14,1),CFrame.new(),self.snapContact.Color,1);self.snapEdge.Material=Enum.Material.Neon
 end
 local color=if valid then Color3.fromRGB(100,245,145) else Color3.fromRGB(245,90,75)
 local point=Vector3.new(table.unpack(target.point))
 self.snapContact.CFrame=CFrame.new(point);self.snapContact.Color=color;self.snapContact.Transparency=0
 self.snapEdge.Transparency=1
 if target.edge then
  local a,b=Vector3.new(table.unpack(target.edge[1])),Vector3.new(table.unpack(target.edge[2]))
  if (b-a).Magnitude>.001 then self.snapEdge.Size=Vector3.new(.14,.14,(b-a).Magnitude);self.snapEdge.CFrame=CFrame.lookAt((a+b)/2,b);self.snapEdge.Color=color;self.snapEdge.Transparency=0 end
 end
end
function Scene:grid(enabled,step)
 local w,d=self.document.settings.width,self.document.settings.depth
 if enabled and self.gridFolder and self.gridStep==step and self.gridWidth==w and self.gridDepth==d then return end
 self.gridStep=if enabled then step else nil
 self.gridWidth,self.gridDepth=w,d
 if self.gridFolder then self.gridFolder:Destroy();self.gridFolder=nil end
 if not enabled then return end
 local folder=Instance.new("Folder");folder.Name="Grid";folder.Parent=self.world;self.gridFolder=folder
 step*=math.max(1,math.ceil(math.max(w,d)/(step*40)))
 for x=-math.floor(w/2/step)*step,w/2,step do part(folder,"GridLine",Vector3.new(.035,.02,d),CFrame.new(x,.02,0),Color3.fromRGB(190,215,195),.65) end
 for z=-math.floor(d/2/step)*step,d/2,step do part(folder,"GridLine",Vector3.new(w,.02,.035),CFrame.new(0,.02,z),Color3.fromRGB(190,215,195),.65) end
end
function Scene:pick(origin,direction,pixel,viewportSize)
 local function kind(code)
  if code:sub(1,11)=="RotatePitch" then return "RotatePitch" end
  if code:sub(1,10)=="RotateRoll" then return "RotateRoll" end
  return if code:sub(1,6)=="Rotate" then "Rotate" else code
 end
 -- Use a small pixel hit area for visible anchors. A thin ring/axis handle
 -- should not lose to the object's mesh or require a pixel-perfect click.
 if pixel and viewportSize then
  local chosen,best,bestDepth,bestPriority=nil,math.huge,math.huge,-1
  local pickable=table.clone(self.anchors)
  for endpoint,p in self.snapEnds do pickable["Snap"..endpoint]=p end
  for code,p in pickable do
   if p.CanQuery and p.Transparency<1 then
    local at,depth=Math.project(self.camera.CFrame,viewportSize,p.CFrame.Position,self.camera.FieldOfView)
    if at and at.X>=0 and at.Y>=0 and at.X<=viewportSize.X and at.Y<=viewportSize.Y then
     local distance=(at-pixel).Magnitude
     local radius=math.max(10,p.Size.X*viewportSize.Y/(4*depth*math.tan(math.rad(self.camera.FieldOfView)/2))+3)
     -- A buried sphere may only be visible through its overlay arrow. Include
     -- that rendered label before querying bodies, so it cannot select the
     -- overlapping object instead of dragging this selected object's handle.
     local label=self.snapLabels[code:match("^Snap([ABCD])$")]
     local relative=pixel-at-snapLabelOffset
     local onLabel=label and label.Visible and relative.X>=0 and relative.Y>=0 and relative.X<=snapLabelSize and relative.Y<=snapLabelSize
     local priority=if distance<=6 then 2 elseif onLabel then 1 else 0
     if onLabel then distance=math.min(distance,(relative-Vector2.new(snapLabelSize/2,snapLabelSize/2)).Magnitude) end
     if (distance<=radius or onLabel) and (priority>bestPriority or (priority==bestPriority and (distance<best or (distance==best and depth<bestDepth)))) then chosen=code;best=distance;bestDepth=depth;bestPriority=priority end
    end
   end
  end
  if self.sourceChoices then
   local choice=self:projectEdges(self.sourceChoices,pixel)
   if choice and (not chosen or choice.priority>bestPriority or (choice.priority==bestPriority and choice.distance<best)) then
    return nil,"Snap"..choice.edge.side,choice
   end
  end
  if chosen then return nil,kind(chosen) end
 end
 local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include;params.RespectCanCollide=false
 -- Test gizmos separately so the model body cannot steal an anchor click.
 params.FilterDescendantsInstances={self.gizmos,self.snapGizmos}
 local hit=self.world:Raycast(origin,direction*5000,params)
 if hit then
  local handle=hit.Instance:GetAttribute("EditorHandle")
  if handle then return nil,kind(handle) end
 end
 params.FilterDescendantsInstances={self.root}
 hit=self.world:Raycast(origin,direction*5000,params)
 if hit then
  local p=hit.Instance
  while p and p~=self.world do local id=p:GetAttribute("EditorObjectId");if id then return id,nil,nil,hit.Position end;p=p.Parent end
 end
 -- Native query misses can occur in a ViewportFrame. A rectangular Part
 -- has exact analytic geometry, so recover the click without guessing mesh bounds.
 local closest,distance=nil,math.huge
 for id,record in self.models do
  for _,part in Visual.parts(record.model) do
   if part:IsA("Part") and part.Shape==Enum.PartType.Block and part.CanQuery then
    local t=Math.blockHit(part.CFrame,part.Size,origin,direction)
    if t and (t<distance or (t==distance and id<closest)) then closest,distance=id,t end
   end
  end
 end
 for id,record in self.spawnModels do
  if Markers.terrainRelative(record.entry) then
   local volume=ZoneGeometry.volume(record.entry,self.document.settings)
   local fraction=ZoneGeometry.entry(volume,origin,origin+direction*5000)
   local t=fraction and fraction*5000
   if t and t<distance then closest,distance=id,t end
  end
 end
 if closest then return closest,nil,nil,origin+direction*distance end
end
function Scene:destroy()
 self:clearGhost()
 for _,badge in self.markerBadges do badge:Destroy() end
 for _,badge in self.durabilityBadges do badge:Destroy() end
 for _,record in self.models do if record.badge then record.badge:Destroy() end end
 if self.tankScale then self.tankScale:Destroy() end
 if self.terrain then self.terrain:destroy() end
 if self.terrainOverlay then self.terrainOverlay:destroy() end
 if self.brushRing then self.brushRing:Destroy() end
 self.world:Destroy();self.camera:Destroy();for _,label in self.snapLabels do label:Destroy() end
 for _,labels in self.edgeLabels or {} do for _,label in labels do label:Destroy() end end
 for _,line in self.edgeLines or {} do line:Destroy() end
end
return Scene
