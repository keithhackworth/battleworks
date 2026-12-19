-- Imported scenery uses the same fixed-body solver and projectile hit stream as
-- arena cover. Native mesh physics stays disabled; trusted fitted proxy cells query.
local Contacts=require(game.ReplicatedStorage.Shared.VehicleContacts)
local Geometry=require(game.ReplicatedStorage.Shared.WorldObjectGeometry)
local Visual=require(game.ReplicatedStorage.Shared.AssetGeometry)
local Fit=require(script.Parent.MeshCollisionFit)
local Footprint=require(game.ReplicatedStorage.Shared.FootprintSupport)
local CollisionIndex=require(script.Parent.WorldCollisionIndex)
local Materials=require(game.ReplicatedStorage.Shared.TerrainMaterials)
local Motion=require(game.ReplicatedStorage.Shared.WorldMotion)
local VehicleMotion=require(game.ReplicatedStorage.Shared.VehicleMotion)
local Shared=game.ReplicatedStorage.Shared
local Placement=require(Shared.ModelPlacement)
local Durability=require(Shared.AssetDurability)
local Objects={}; Objects.__index=Objects
local Document=require(game.ReplicatedStorage.Shared.WorldEditorDocument)
local SoundBlocks=require(script.Parent.WorldSoundBlocks)
local ContactRuntime=require(script.Parent.AssetContactRuntime)
local ContactEffects=require(game.ReplicatedStorage.Shared.AssetContactEffects)
local MaxKinematicCorrection=1.25
local function setCollisionIdentity(body,spec,index,model)
 body.assetPath=spec.asset or spec.template or model.Name or spec.id
 body.placementId=spec.id
 body.primitiveId=index
end
-- A scripted mover can translate at up to 60 studs/sec, with bounded
-- rotational travel. Limit solver amplification above the safety envelope.
local KinematicReleaseSpeed=90
local function motionEnergyPerMass(state,linear,angular)
 return linear:Dot(linear)+angular.Y^2*state.yawInertia/state.motionMass
end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local function liveSolid(record)
 return record.solid and not record.destroyed and not not record.proxy.Parent
  and (not (record.motion or record.wasParented) or not not record.model.Parent)
end
function Objects:buildSpatialIndex()
 if not self.spatial then
  self.spatial=CollisionIndex.new()
  self.spatial:build(self.records,liveSolid)
  self.spatialOrderDirty=true
 end
 return self.spatial
end
function Objects:updateSpatial(record,moved)
 if self.spatial then self.spatial:update(record,liveSolid(record),moved) end
end
function Objects.new(assets,builtins)
 return setmetatable({records={},placements={},regenerating={},moving={},activeMotion={},savedMotion=setmetatable({},{__mode="k"}),byPart={},seen=setmetatable({},{__mode="k"}),effects=setmetatable({},{__mode="k"}),assets=assets,builtins=builtins},Objects)
end
function Objects:sync(record)
 self:updateSpatial(record)
 local live=not record.destroyed
 for _,proxy in record.proxies do
  proxy.CanQuery=live and (record.solid or record.destructible)
  proxy:SetAttribute("ScannerGroundSupport",live and record.solid)
  if self.characterCollision then
   proxy.CanCollide=live and record.solid
   if record.motion then proxy:SetAttribute("CharacterMovingPlatform",proxy.CanCollide) end
  end
 end
 for part,transparency in record.visuals do
  part.Transparency=if live or record.durability.behavior=="DisableSupport" then transparency else 1
 end
 if record.replacement then
  record.replacement:PivotTo(record.model:GetPivot()*record.replacementOffset)
  for part,transparency in record.replacementVisuals do part.Transparency=if live then 1 else transparency end
 end
 record.model:SetAttribute("WorldObjectId",record.id)
 local publicHealth=record.durability.visibility==nil
 record.model:SetAttribute("Health",if publicHealth then record.health else nil)
 record.model:SetAttribute("MaxHealth",if publicHealth then record.maxHealth else nil)
 record.model:SetAttribute("Destructible",record.destructible); record.model:SetAttribute("Destroyed",record.destroyed)
 record.model:SetAttribute("Solid",record.solid and live)
end
function Objects:add(model,spec)
 if spec.sound or spec.attachment or spec.motion or spec.spin then
  self.placements[spec.id]={model=model,rest=model:GetPivot()}
 else
  -- Static placements can still be attachment parents.
  self.placements[spec.id]={model=model}
 end
 if model.Destroying then model.Destroying:Connect(function()
  local placement=self.placements[spec.id]
  if not placement or placement.model~=model then return end
  self.placements[spec.id]=nil
  if placement.record then self:removeCollision(placement.record) end
  if self.sounds then self.sounds.subjects[spec.id]=nil end
 end) end
 local v=spec.interaction
 assert(not spec.sound or not v,"Sound Blocks cannot participate in world collision")
 if not v then
  self:addMotion(model,spec)
  if spec.contactEffects then
   self.contactRuntime=self.contactRuntime or ContactRuntime.new()
   local frame,size=Visual.measure(model)
   self.contactRuntime:add(spec.id,model,frame,size,spec.contactEffects)
  end
  if spec.sound then
   self.sounds=self.sounds or SoundBlocks.new(self.placements)
   self.sounds:add(model,spec)
  end
  if spec.transparent then
   for _,part in Visual.parts(model) do part.Transparency=1 end
  end
  return nil
 end
 assert(type(v.solid)=="boolean" and type(v.destructible)=="boolean" and finite(v.hp) and v.hp>=0,"Invalid world-object flags/health")
 assert(v.regenerates==nil or type(v.regenerates)=="boolean","Invalid regeneration setting")
 assert(v.regenerationDelay==nil or (finite(v.regenerationDelay) and v.regenerationDelay>=0 and v.regenerationDelay<=Document.MaxRegenerationDelay),"Invalid regeneration delay")
 assert(typeof(v.fractions)=="Vector3","Missing trunk collider fractions")
 for _,n in {v.fractions.X,v.fractions.Y,v.fractions.Z} do assert(finite(n) and n>0 and n<=1,"Invalid trunk collider fraction") end
 assert(not self.records[spec.id],"Duplicate world-object ID")
 local bounds,size
 if spec.shape then
  local b=spec.bounds
  local f=spec.stretch or {1,1,1}
  bounds,size=model:GetPivot(),Vector3.new(b[1]*f[1],b[2]*f[2],b[3]*f[3])*spec.scale
 else bounds,size=Visual.measure(model) end
 local width,height,depth=size.X*v.fractions.X,size.Y*v.fractions.Y,size.Z*v.fractions.Z
 assert(width>0 and height>0 and depth>0,"Trunk collider has no volume")
 local visuals={}
 for _,part in model:GetDescendants() do if part:IsA("BasePart") then visuals[part]=if spec.transparent then 1 else (part.Transparency or 0) end end
 local proxies,bodies,geometries={},{},{}
 if v.fit=="faces" then
  if not spec.shape then Visual.checkFaceProfile(size,v,spec.stretch) end
  assert(v.fractions.X==1 and v.fractions.Y==1 and v.fractions.Z==1,"Face profiles require full dimensions")
  geometries=Geometry.faces(Geometry.fromBox(bounds,size),v.faces,v.bases,v.walls)
  for index,geometry in geometries do
   if spec.shape and geometry.wall then continue end -- the cap prisms already contain the volume
   local e=geometry.extents
   local body=Contacts.polygon("world:"..spec.id..":"..index,geometry.points,geometry.position.Y-e.Y,geometry.position.Y+e.Y,geometry.wall)
   if body then body.surface=geometry;setCollisionIdentity(body,spec,index,model);table.insert(bodies,body)end
  end
  -- Native mesh queries provide projectile/scanner hits, rather than an
  -- oversized invisible query box. Movement uses the trusted face prisms.
  proxies=Visual.parts(model)
  for _,p in proxies do p:SetAttribute("WorldObjectId",spec.id);p:SetAttribute("ScannerObjectName",model.Name or spec.id)end
 else
 local cells=v.boxes or (if v.fit=="mesh" then Fit.profile(model) else nil)
 cells=cells or {{center={0,0,0},size={1,1,1}}}
 assert(#cells>0 and #cells<=64,"Invalid fitted collider cell count")
 for index,cell in cells do
  local c,d=cell.center,cell.size
  assert(type(c)=="table" and type(d)=="table" and #c==3 and #d==3,"Invalid fitted collider")
  for i=1,3 do assert(finite(c[i]) and math.abs(c[i])<=.501 and finite(d[i]) and d[i]>0 and d[i]<=1.001,"Invalid fitted collider dimensions") end
  local proxy=Instance.new("Part"); proxy.Name="WorldObstacleHitbox"
  proxy.Size=Vector3.new(width*d[1],height*d[2],depth*d[3])
  proxy.CFrame=bounds*CFrame.new(width*c[1],-size.Y/2+height/2+height*c[2],depth*c[3])
  proxy.Shape=Enum.PartType.Block;proxy.Anchored=true;proxy.Transparency=1
  proxy.CanCollide=false;proxy.CanTouch=false;proxy.CanQuery=false
  proxy:SetAttribute("WorldObjectId",spec.id);proxy:SetAttribute("ScannerObjectName",model.Name or spec.id);proxy.Parent=model
  local geometry=Geometry.fromBox(proxy.CFrame,proxy.Size)
  local planar=Geometry.planar(geometry,math.rad(spec.rotation.Y))
  local body=Contacts.box("world:"..spec.id..(if #cells>1 then ":"..index else ""),proxy.CFrame.Position,planar.hx,planar.hz,planar.bottom-proxy.CFrame.Position.Y,planar.top-proxy.CFrame.Position.Y,planar.yaw)
  body.surface=geometry
  setCollisionIdentity(body,spec,index,model)
  table.insert(proxies,proxy);table.insert(bodies,body);table.insert(geometries,geometry)
 end
 end
 local material=Materials.withAssetTraction(Materials.fromMaterial((model.PrimaryPart or Visual.parts(model)[1]).Material),spec.traction)
 for _,geometry in geometries do geometry.material=material; geometry.assetId=spec.id end
 local durability=v.durability or {}
 Durability.validate(durability,v.hp)
 local initial=durability.initialHealth or v.hp
 local record={durability=durability,initialHealth=initial,id=spec.id,name=spec.name or spec.id,model=model,proxy=proxies[1],proxies=proxies,body=bodies[1],bodies=bodies,geometry=geometries[1],geometries=geometries,visuals=visuals,solid=ContactEffects.blocks({solid=v.solid,contactEffects=spec.contactEffects}),destructible=v.destructible,regenerates=v.regenerates~=false,regenerationDelay=v.regenerationDelay or Document.DefaultRegenerationDelay,maxHealth=v.hp,health=initial,destroyed=v.destructible and initial<=0}
 if durability.replacement then
  local replacement,reason=Placement.place(self.assets,{id=spec.id.."_wreck",template=durability.replacement,
   asset=durability.replacement,position=spec.position,rotation=spec.rotation,scale=spec.scale},model,model,self.builtins)
  assert(replacement,reason)
  record.replacement=replacement
  record.replacementOffset=model:GetPivot():ToObjectSpace(replacement:GetPivot())
  record.replacementVisuals={}
  for _,part in Visual.parts(replacement) do
   record.replacementVisuals[part]=if spec.transparent then 1 else part.Transparency
   part.CanQuery=false;part.CanCollide=false;part.CanTouch=false
  end
 end
 for _,proxy in proxies do self.byPart[proxy]=record end
 self.records[record.id]=record;self.placements[record.id].record=record
 self.spatialOrderDirty=true
 self:addMotion(model,spec,record)
 if durability.sources and table.find(durability.sources,"Collision") then
  self.hasImpactAssets=true
  for _,body in bodies do body.contactAsset=spec.id end
 end
 if spec.contactEffects then
  self.contactRuntime=self.contactRuntime or ContactRuntime.new()
  self.contactRuntime:add(spec.id,model,bounds,size,spec.contactEffects,record)
  for _,body in bodies do body.contactAsset=spec.id end
 end
 record.wasParented=model.Parent~=nil
 local function changedParent()
  if self.records[record.id]~=record then return end
  if model.Parent then record.wasParented=true end
  self:updateSpatial(record)
 end
 if model.GetPropertyChangedSignal then record.modelParentConnection=model:GetPropertyChangedSignal("Parent"):Connect(changedParent) end
 if record.proxy.GetPropertyChangedSignal and record.proxy~=model then
  record.proxyParentConnection=record.proxy:GetPropertyChangedSignal("Parent"):Connect(changedParent)
 end
 self:sync(record); return record
end
function Objects:removeCollision(record)
 if self.records[record.id]~=record then return end
 if self.spatial then self.spatial:remove(record) end
 if record.modelParentConnection then record.modelParentConnection:Disconnect() end
 if record.proxyParentConnection then record.proxyParentConnection:Disconnect() end
 for _,proxy in record.proxies do self.byPart[proxy]=nil end
 self.regenerating[record]=nil
 self.records[record.id]=nil
 self.spatialOrderDirty=true
end
function Objects:addMotion(model,spec,record)
 local path=spec.motion and spec.motion.enabled and Motion.compile(spec.motion)
 local r=spec.rotation
 local spin=spec.spin and Motion.compileSpin(spec.spin,CFrame.Angles(math.rad(r.X),math.rad(r.Y),math.rad(r.Z)))
 if not path and not spin then return end
 local entry={id=spec.id,model=model,record=record,attached=spec.attachment~=nil,path=path,spin=spin,spinClock=0,spinAngle=0,origin=spec.position,yaw=math.rad(spec.rotation.Y),pivot=model:GetPivot(),geometries={},bodies={},clock=0,radius=1}
 if spin then local bounds=Visual.measure(model);entry.spinCenter=bounds.Position end
 if record then
  local volume=0
  record.motion=entry
  for i,geometry in record.geometries do
   local rest=table.clone(geometry)
   if geometry.vertices then rest.vertices=table.clone(geometry.vertices);rest.points=table.clone(geometry.points) end
   entry.geometries[i]=rest
   geometry.platform=entry
   local size=geometry.size or geometry.extents*2
   volume+=size.X*size.Y*size.Z
   entry.radius=math.max(entry.radius,(geometry.position-entry.origin).Magnitude+geometry.extents.Magnitude)
  end
  entry.pushStrength=math.clamp((volume/500)^(1/3),.2,1)
  for i,body in record.bodies do
   local rest={position=body.state.position,yaw=body.state.yaw}
   if body.polygon then
    rest.points={}
    for j,p in body.polygon do rest.points[j]=Vector3.new(p.x,0,p.z) end
   end
   entry.bodies[i]=rest
  end
 end
 self.placements[spec.id].motion=entry
 table.insert(self.moving,entry)
end
-- Keep the same collision cells and faces. During the contact solve only their
-- numeric poses change. Replicate the accepted native pose once per fixed step.
local function pose(self,entry,offset,angle,spinAngle,stats,deferSpatial)
 if stats then stats.movingPoseUpdates+=1 end
 local record=entry.record
 local rotation=Motion.orientation(angle,entry.spin,spinAngle)
 local frame=Motion.frame(entry.origin,offset,angle,entry.spin,spinAngle,entry.spinCenter)
 entry.frame=frame;entry.orientation=rotation
 if not record then return end
 for i,geometry in record.geometries do
  local rest=entry.geometries[i]
  geometry.position=frame:PointToWorldSpace(rest.position)
  geometry.up=rotation:PointToWorldSpace(rest.up)
  if rest.vertices then
   for j,p in rest.vertices do geometry.vertices[j]=frame:PointToWorldSpace(p) end
   local hx,hy,hz=0,0,0
   for j,p in rest.points do
    local point=frame:PointToWorldSpace(p);geometry.points[j]=point
    local d=point-geometry.position
    hx,hy,hz=math.max(hx,math.abs(d.X)),math.max(hy,math.abs(d.Y)),math.max(hz,math.abs(d.Z))
   end
   geometry.extents=Vector3.new(hx,hy,hz)
  else
   geometry.right=rotation:PointToWorldSpace(rest.right);geometry.back=rotation:PointToWorldSpace(rest.back)
   geometry.extents=Geometry.extents(geometry)
  end
 end
 for i,body in record.bodies do
  local rest=entry.bodies[i]
  body.state.position=frame:PointToWorldSpace(rest.position)
  if entry.spin and (math.abs(entry.spin.axis.X)>1e-6 or math.abs(entry.spin.axis.Z)>1e-6) then
   -- The tank solver is planar. A conservative projection contains the
   -- tilted collider while support and projectile queries use its real pose.
   local g=body.surface
   body.state.position=g.position;body.state.yaw=0;body.polygon=nil
   body.halfX,body.halfZ=g.extents.X,g.extents.Z
   body.bottom,body.top=-g.extents.Y,g.extents.Y
  elseif rest.points then
   local hx,hz=0,0
   for j,p in rest.points do
    local v=rotation:PointToWorldSpace(p)
    body.polygon[j].x,body.polygon[j].z=v.X,v.Z
    hx,hz=math.max(hx,math.abs(v.X)),math.max(hz,math.abs(v.Z))
   end
   body.halfX,body.halfZ=hx,hz
  else
   local planar=Geometry.planar(body.surface,rest.yaw+angle+(if entry.spin then entry.spin.axis.Y*spinAngle else 0))
   body.halfX,body.halfZ,body.state.yaw=planar.hx,planar.hz,planar.yaw
  end
 end
 if not deferSpatial then self:updateSpatial(record,true) end
end
local function deltaAt(entry,point)
 local delta=entry.change
 if entry.spin then
  local d=point-entry.frame.Position
  local r=entry.orientation
  local localPoint=Vector3.new(d:Dot(r.RightVector),d:Dot(r.UpVector),-d:Dot(r.LookVector))
  return entry.endFrame:PointToWorldSpace(localPoint)-point
 end
 if entry.turn==0 then return delta end
 local p=point-entry.origin-entry.offset
 local c,s=math.cos(entry.turn),math.sin(entry.turn)
 return delta+Vector3.new((c-1)*p.X+s*p.Z,0,-s*p.X+(c-1)*p.Z)
end
local function setKinematic(entry,dt)
 for _,body in entry.record.bodies do
  local p=body.state.position
  local delta=deltaAt(entry,p)
  local radius=2*(body.halfX+body.halfZ)+.5
  body.kinematic=true
  body.kinematicStrength=entry.pushStrength
  body.kinematicMinX=p.X+math.min(0,delta.X)-radius
  body.kinematicMaxX=p.X+math.max(0,delta.X)+radius
  body.kinematicMinZ=p.Z+math.min(0,delta.Z)-radius
  body.kinematicMaxZ=p.Z+math.max(0,delta.Z)+radius
  body.state.linearVelocity=delta/dt
  body.state.angularVelocity=Vector3.new(0,(entry.turn+(if entry.spin then entry.spin.axis.Y*entry.spinTurn else 0))/dt,0)
  if body.contactAsset then
   body.effectVelocity=function(point)
    local localPoint=entry.frame:PointToObjectSpace(point)
    return (entry.effectEnd:PointToWorldSpace(localPoint)-entry.effectStart:PointToWorldSpace(localPoint))/dt
   end
  end
 end
end
function Objects:prepareMotion(dt,stats)
 table.clear(self.activeMotion)
 self.motionElapsed=0
 self.motionDt=dt
 local solid=false
 for i=#self.moving,1,-1 do
  local entry=self.moving[i]
  local record=entry.record
  if not entry.model.Parent then
   if record then self:removeCollision(record) end
   table.remove(self.moving,i)
   continue
  end
  if record and record.destroyed then continue end
  if entry.offset==nil or dt==0 then
   local offset,yaw=Vector3.zero,nil
   if entry.path then offset,yaw=Motion.sample(entry.path,entry.clock) end
   entry.offset,entry.angle=offset,if yaw then yaw-entry.yaw else 0
   pose(self,entry,entry.offset,entry.angle,entry.spinAngle,stats)
   if not entry.attached then entry.model:PivotTo(entry.frame*entry.pivot) end
   if dt==0 then continue end
  end
  local offset,yaw=Vector3.zero,nil
  if entry.path then offset,yaw=Motion.sample(entry.path,entry.clock+dt) end
  local angle=if yaw then yaw-entry.yaw else entry.angle
  local turn=(angle-entry.angle+math.pi)%(2*math.pi)-math.pi
  -- Limit corner turns by the radius of the actual collision profile.
  local limit=math.min(.08,dt*math.min(4.8,15/entry.radius))
  entry.turn=math.clamp(turn,-limit,limit)
  entry.change=offset-entry.offset
  entry.previousClock=entry.clock
  if entry.path then entry.clock=(entry.clock+dt)%entry.path.period end
  entry.spinTurn=0;entry.previousSpinClock=entry.spinClock
  if entry.spin then
   local spin=entry.spin
   entry.spinClock,entry.spinTurn=Motion.advanceSpin(spin,entry.spinClock,dt,if record and record.solid then limit else math.huge)
   entry.endFrame=Motion.frame(entry.origin,offset,entry.angle+entry.turn,spin,entry.spinAngle+entry.spinTurn,entry.spinCenter)
  end
  if entry.change.Magnitude<1e-6 and math.abs(entry.turn)+math.abs(entry.spinTurn)<1e-6 then
   entry.change=nil
   continue
  end
  table.insert(self.activeMotion,entry)
  if record and record.solid then
   solid=true
   if self.contactRuntime then
    entry.effectStart=entry.frame
    entry.effectEnd=Motion.frame(entry.origin,offset,entry.angle+entry.turn,entry.spin,entry.spinAngle+entry.spinTurn,entry.spinCenter)
   end
   setKinematic(entry,dt)
   self:updateSpatial(record,true)
  end
 end
 return solid
end
function Objects:advanceMotion(dt,stats,deferSpatial)
 self.motionElapsed+=dt
 local fraction=math.min(1,self.motionElapsed/self.motionDt)
 for _,entry in self.activeMotion do
  if entry.record and entry.record.solid then
   pose(self,entry,entry.offset+entry.change*fraction,entry.angle+entry.turn*fraction,entry.spinAngle+entry.spinTurn*fraction,stats,deferSpatial)
  end
 end
end
function Objects:finishMotion(accepted,stats)
 for _,entry in self.activeMotion do
  local solid=entry.record and entry.record.solid
  if accepted or not solid then
   entry.offset+=entry.change
   entry.angle=(entry.angle+entry.turn+math.pi)%(2*math.pi)-math.pi
   entry.spinAngle=(entry.spinAngle+entry.spinTurn)%(2*math.pi)
   if not solid then pose(self,entry,entry.offset,entry.angle,entry.spinAngle,stats) end
   if not entry.attached then entry.model:PivotTo(entry.frame*entry.pivot) end
  else
   entry.clock=entry.previousClock;entry.spinClock=entry.previousSpinClock
   pose(self,entry,entry.offset,entry.angle,entry.spinAngle,stats)
  end
  if solid then
   for _,body in entry.record.bodies do
    body.kinematic=nil
    body.effectVelocity=nil
    body.state.linearVelocity=Vector3.zero
    body.state.angularVelocity=Vector3.zero
   end
   self:updateSpatial(entry.record,true)
  end
  entry.change=nil
 end
 table.clear(self.activeMotion)
end
-- Install a start pose before spawn validation. Offline callers also use this
-- to advance scenes with no tanks.
function Objects:stepMotion(dt)
 self:prepareMotion(dt)
 if #self.activeMotion>0 then
  self:advanceMotion(dt)
  self:finishMotion(true)
 end
end
local savedFields={"position","yaw","linearVelocity","angularVelocity","motionForwardTravel","motionYawTravel",
 "motionCorrection","motionDebugContact","motionDebugLimitedBy","motionDebugLostTime"}
local function advanceWorld(self,dt)
 self:advanceMotion(dt,self.contactStats,true)
end
function Objects:solveContacts(bodies,obstacles,dt,terrainBlocked,supportAfter,stats,indexed)
 local source=if indexed then self else nil
 self.contactStats=stats
 if stats then
  stats.movingPoseUpdates=stats.movingPoseUpdates or 0
  stats.terrainSampleQueries=stats.terrainSampleQueries or 0
 end
 local solid=self:prepareMotion(dt,stats)
 if not solid then
  Contacts.solve(bodies,obstacles,dt,stats,nil,nil,source)
  if #self.activeMotion>0 then self:advanceMotion(dt,stats);self:finishMotion(true,stats) end
  self.contactStats=nil
  return true
 end
 for _,body in bodies do
  local state=body.state
  VehicleMotion.ensure(state)
  local saved=self.savedMotion[state]
  if not saved then saved={};self.savedMotion[state]=saved end
  for _,field in savedFields do saved[field]=state[field] end
  body.kinematicLimit=math.max(KinematicReleaseSpeed^2,motionEnergyPerMass(state,saved.linearVelocity,saved.angularVelocity))
  local platform=body.platform
  if platform and platform.change then
   local velocity=deltaAt(platform,state.motionStepStart or state.position)/dt
   body.carryVelocity=velocity
   body.carryYaw=(platform.turn+(if platform.spin then platform.spin.axis.Y*platform.spinTurn else 0))/dt
   body.platformLift=velocity.Y
   body.kinematicAffected=true
   VehicleMotion.setVelocity(state,VehicleMotion.ensure(state)+Vector3.new(velocity.X,0,velocity.Z))
   VehicleMotion.setYawVelocity(state,state.angularVelocity.Y+body.carryYaw)
  end
 end
 local accepted=Contacts.solve(bodies,obstacles,dt,stats,advanceWorld,self,source)
 if accepted then
  -- Each mover kept its fixed contact sweep throughout CCD. Refresh the
  -- pose-dependent support bounds before the terrain acceptance check.
  for _,entry in self.activeMotion do
   if entry.record and entry.record.solid then self:updateSpatial(entry.record,true) end
  end
  for _,body in bodies do
   local state=body.state
   if body.kinematicAffected then
    local saved=self.savedMotion[state]
    local split=(state.motionCorrection or Vector3.zero)-(saved.motionCorrection or Vector3.zero)
    if split.Magnitude>MaxKinematicCorrection or (terrainBlocked and terrainBlocked(state,body,stats)) then accepted=false;break end
   end
  end
 end
 -- Penetration correction is positional, so a contradictory squeeze may
 -- converge poorly. Reject the kinematic tick before replicating anything.
 self:finishMotion(accepted,stats)
 if not accepted then
  for _,body in bodies do
   local state=body.state
   local saved=self.savedMotion[state]
   for _,field in savedFields do state[field]=saved[field] end
   body.effectHits=nil;body.collisionSpeed=nil
   body.platformLift=nil;body.carryVelocity=nil;body.carryYaw=nil;body.kinematicLimit=nil
   VehicleMotion.sync(state)
  end
  Contacts.solve(bodies,obstacles,dt,stats,nil,nil,source)
  self.contactStats=nil
  return false
 end
 for _,body in bodies do
  local carry=body.carryVelocity
  if carry then
   local state=body.state
   local v=VehicleMotion.ensure(state)
   if supportAfter(body,stats)==body.platform then
    VehicleMotion.setVelocity(state,v-Vector3.new(carry.X,0,carry.Z))
    VehicleMotion.setYawVelocity(state,state.angularVelocity.Y-body.carryYaw)
   else
    VehicleMotion.setVelocity(state,v+Vector3.new(0,carry.Y,0))
   end
  end
  if body.kinematicAffected then Contacts.limitKinematicVelocity(body) end
 end
 self.contactStats=nil
 return true
end
local function supportOrder(a,b)
 if a.record.spatialOrder~=b.record.spatialOrder then return a.record.spatialOrder<b.record.spatialOrder end
 return a.order<b.order
end
function Objects:queryGeometry(minX,maxX,minZ,maxZ,out,stats)
 local index=self:buildSpatialIndex()
 if self.spatialOrderDirty then
  local order=0
  for _,record in self.records do order+=1;record.spatialOrder=order end
  self.spatialOrderDirty=false
 end
 local candidates=index:query(minX,maxX,minZ,maxZ,stats)
 table.sort(candidates,supportOrder)
 table.clear(out)
 for _,candidate in candidates do
  local geometry=candidate.geometry
  if not liveSolid(candidate.record) then continue end
  local p,e=geometry.position,geometry.extents
  if not e or (p.X+e.X>=minX and p.X-e.X<=maxX and p.Z+e.Z>=minZ and p.Z-e.Z<=maxZ) then
   table.insert(out,geometry)
  end
 end
 if stats then stats.indexCandidatesReturned=(stats.indexCandidatesReturned or 0)+#out end
 return out
end
function Objects:queryContacts(minX,maxX,minZ,maxZ,out,stats)
 local index=self:buildSpatialIndex()
 local start=#out
 local candidates=index:query(minX,maxX,minZ,maxZ,stats)
 for _,candidate in candidates do
  local body=candidate.body
  if not body or not liveSolid(candidate.record) then continue end
  local p,r=body.state.position,body.halfX+body.halfZ
  local overlaps=if body.kinematic then body.kinematicMaxX>=minX and body.kinematicMinX<=maxX
   and body.kinematicMaxZ>=minZ and body.kinematicMinZ<=maxZ
   else p.X+r>=minX and p.X-r<=maxX and p.Z+r>=minZ and p.Z-r<=maxZ
  if overlaps then table.insert(out,body) end
 end
 if stats then stats.indexCandidatesReturned=(stats.indexCandidatesReturned or 0)+#out-start end
end
function Objects:spatialBodyCount()
 return self:buildSpatialIndex().count
end
function Objects:drainSpatialStats(stats)
 if self.spatial then self.spatial:drain(stats) end
end

local function floorAt(boxes,x,z,maxHeight,stats)
 local height,surface
 for _,geometry in boxes do
  if stats then stats.worldObjectGeometryChecks=(stats.worldObjectGeometryChecks or 0)+1 end
  local y=Geometry.support(geometry,x,z,maxHeight)
  if y then
   if stats then stats.worldObjectGeometryCandidates=(stats.worldObjectGeometryCandidates or 0)+1 end
   if not height or y>height then height,surface=y,geometry end
  end
 end
 return height,surface
end

function Objects:footprintSupport(position,yaw,shape,stats)
 local c,s=math.abs(math.cos(yaw)),math.abs(math.sin(yaw))
 local rx=(c*shape.ContactWidth+s*shape.ContactLength)/2+.001
 local rz=(s*shape.ContactWidth+c*shape.ContactLength)/2+.001
 local boxes=self.supportScratch or {};self.supportScratch=boxes
 self:queryGeometry(position.X-rx,position.X+rx,position.Z-rz,position.Z+rz,boxes,stats)
 if stats then
  stats.worldObjectSupportQueries=(stats.worldObjectSupportQueries or 0)+1
  stats.worldObjectGeometryChecks=(stats.worldObjectGeometryChecks or 0)+#boxes
  stats.worldObjectGeometryCandidates=(stats.worldObjectGeometryCandidates or 0)+#boxes
 end
 if #boxes>0 then return Footprint.solve(boxes,position,yaw,shape) end
end

function Objects:support(x,z,maxHeight,stats)
 local boxes=self.supportScratch or {};self.supportScratch=boxes
 self:queryGeometry(x-.001,x+.001,z-.001,z+.001,boxes,stats)
 if stats then stats.worldObjectSupportQueries=(stats.worldObjectSupportQueries or 0)+1 end
 return floorAt(boxes,x,z,maxHeight,stats)
end

-- A scan completes synchronously. Retain its own local support snapshot.
function Objects:groundRegion(center,radius)
 local boxes=self:queryGeometry(center.X-radius,center.X+radius,center.Z-radius,center.Z+radius,{})
 return {
  footprintSupport=function(_,position,yaw,shape)
   if #boxes>0 then return Footprint.solve(boxes,position,yaw,shape) end
  end,
  support=function(_,x,z,maxHeight) return floorAt(boxes,x,z,maxHeight) end,
 }
end
function Objects:obstacles()
 local out={}
 for _,record in self.records do if liveSolid(record) then for _,body in record.bodies do table.insert(out,body) end end end
 return out
end
function Objects:sandboxHazards(bodies)
 for _,asset in self.contactRuntime and self.contactRuntime.assets or {} do
  local effect=asset.config
  if asset.volume or effect.damage=="None" or (effect.damage~="Destroy" and effect.amount<=0)
   or (asset.record and asset.record.destroyed) then continue end
  local box=Geometry.planar(Geometry.fromBox(asset.model:GetPivot()*asset.relative,asset.half*2))
  table.insert(bodies,{state={position=Vector3.new(box.x,box.y,box.z),yaw=box.yaw},
   halfX=box.hx,halfZ=box.hz,bottom=box.bottom-box.y,top=box.top-box.y})
 end
end
-- Intersect the descending heading with live upper faces, just above contact.
-- Pick the first along the shot, rather than the highest object anywhere below.
-- Geometry behind/above the shot, steep walls and destroyed props do not qualify.
function Objects:projectileGround(origin,direction,range,radius,baseline)
 local ground,nearest=nil,math.huge
 if direction.Y>=-1e-7 then return nil end
 for _,record in self.records do
  if liveSolid(record) then
   for _,box in record.geometries do
   local plane=Geometry.planeHeight(box,origin.X,origin.Z)
   if plane then
    local slope=direction.Y+(box.up.X*direction.X+box.up.Z*direction.Z)/box.up.Y
    if slope< -1e-7 then
     local distance=(plane+(radius or 0)+.05-origin.Y)/slope
     if distance>=0 and distance<=range and distance<nearest then
      local point=origin+direction*distance
      local top=Geometry.support(box,point.X,point.Z,math.huge)
      if top and top>=baseline-.001 then ground=top;nearest=distance end
     end
    end
   end
  end
  end
 end
 return ground
end
function Objects:impact(hit,damage,projectile,source,authorize)
 local record=hit and self.byPart[hit.Instance]
 if not record or record.destroyed or not record.destructible or not finite(damage) or damage<=0 then return nil end
 if projectile and self.seen[projectile] then return nil end
 if projectile then self.seen[projectile]=true end
 source=source or "Projectile"
 if (record.durability.sources and not table.find(record.durability.sources,source)) or (authorize and not authorize(record)) then
  return nil,nil,nil,nil,nil,"Damage prohibited"
 end
 damage*=1-(record.durability.resistance or 0)/100
 if damage<=0 then return nil,nil,nil,nil,nil,"Asset resists damage" end
 local before=record.health
 record.health=math.max(0,before-damage); record.destroyed=record.health<=0
 if record.destroyed and record.regenerates then self.regenerating[record]=record.regenerationDelay end
 -- Turn off queries/blocking before the next projectile in the same server tick.
 self:sync(record)
 local collapsed
 if record.destroyed then
  collapsed={}
  local function release(parent)
   for _,id in parent.durability.linked or {} do
    local child=self.records[id]
    if not child or child.destroyed or not child.destructible then continue end
    local health=child.health
    child.health=0;child.destroyed=true
    if child.regenerates then self.regenerating[child]=child.regenerationDelay end
    self:sync(child)
    table.insert(collapsed,{record=child,before=health,parent=parent.id})
    release(child)
   end
  end
  release(record)
 end
 return record,before,record.health,record.destroyed,collapsed
end
function Objects:stepRegeneration(dt,blocked,restored)
 for record,remaining in self.regenerating do
  if not record.model.Parent then
   self.regenerating[record]=nil
  else
   remaining=math.max(0,remaining-dt)
   if remaining<=1e-6 and (not record.solid or not blocked or not blocked(record)) then
    self.regenerating[record]=nil
    record.health=record.durability.restoreHealth or record.maxHealth;record.destroyed=false
    self:sync(record)
    if restored then restored(record) end
   else
    self.regenerating[record]=remaining
   end
  end
 end
end
function Objects:trackEffect(part) self.effects[part]=true end
function Objects:reset()
 table.clear(self.regenerating)
 if self.contactRuntime then self.contactRuntime:reset() end
 for _,entry in self.moving do entry.clock=0;entry.spinClock=0;entry.spinAngle=0 end
 for part in self.effects do part:Destroy() end; table.clear(self.effects)
 for _,record in self.records do
  record.health=record.initialHealth; record.destroyed=record.destructible and record.health<=0; self:sync(record)
 end
 self:stepMotion(0)
 if self.sounds then self.sounds:reset() end
 -- Keep weak projectile receipts: a completed projectile must not damage twice
 -- across reset. Entries vanish when the server releases the projectile record.
end
return Objects
