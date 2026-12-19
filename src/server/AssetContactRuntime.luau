local Shared=game.ReplicatedStorage.Shared
local Effects=require(Shared.AssetContactEffects)
local Overlap=require(Shared.WorldSound)
local Motion=require(Shared.VehicleMotion)
local SoundBlocks=require(script.Parent.WorldSoundBlocks)
local ZoneGeometry=require(Shared.GameplayZoneGeometry)
local Runtime={}
Runtime.__index=Runtime

function Runtime.new()
 return setmetatable({assets={},occupants=setmetatable({},{__mode="k"}),feedbackParts=setmetatable({},{__mode="k"})},Runtime)
end

function Runtime:add(id,model,frame,size,config,record)
 self.assets[id]={id=id,model=model,relative=model:GetPivot():ToObjectSpace(frame),half=size*.5,
  config=Effects.validate(config),record=record}
end

function Runtime:addZone(volume,config,parent)
 self.assets[volume.id]={id=volume.id,volume=volume,model=parent,config=Effects.validate(config)}
end

function Runtime:feedback(asset,position,debris)
 local config=asset.config
 if config.sound=="" and config.visual=="None" then return end
 if config.sound~="" and not self.soundIds then self.soundIds=SoundBlocks.soundIds() end
 local soundId=self.soundIds and self.soundIds[config.sound]
 if not soundId and config.visual=="None" then return end
 local part=Instance.new("Part")
 part.Name="AssetContactEffect";part.Size=Vector3.new(1.2,1.2,1.2);part.Position=position
 part.Shape=Enum.PartType.Ball;part.Material=Enum.Material.Neon;part.Color=Color3.fromRGB(255,162,64)
 part.Anchored=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false
 part.Transparency=if config.visual=="Flash" then .35 else 1
 self.feedbackParts[part]=true
 part.Parent=asset.model
 if soundId then
  local sound=Instance.new("Sound");sound.SoundId="rbxassetid://"..soundId
  sound.Volume=.6;sound.RollOffMaxDistance=100;sound.Parent=part;sound:Play()
  debris:AddItem(part,5)
  if config.visual=="Flash" then task.delay(.15,function() if part.Parent then part.Transparency=1 end end) end
 else debris:AddItem(part,.15) end
end

function Runtime:reset()
 for part in self.feedbackParts do if part.Parent then part:Destroy() end end
 table.clear(self.feedbackParts)
 table.clear(self.occupants)
end

function Runtime:begin()
 for id,asset in self.assets do
  if asset.volume then continue end
  if asset.model.Parent then asset.before=asset.model:GetPivot()*asset.relative
  else self.assets[id]=nil end
 end
end

function Runtime.observe(body,other,point,normal,speed)
 if other.contactAsset then
  local hit=body.effectHits and body.effectHits[other.contactAsset]
  if not hit or speed>hit.speed then
   body.effectHits=body.effectHits or {}
   body.effectHits[other.contactAsset]={point=point,normal=normal,speed=speed}
  end
 elseif body.vehicleDamage and not other.fixed and other.vehicleDamage and speed>(body.collisionSpeed or 0) then
  body.collisionSpeed=speed;body.collisionTarget=other.id
 end
end

local function swept(asset,body,dt)
 local before=asset.before
 local after=asset.model:GetPivot()*asset.relative
 local radius=asset.half.Magnitude+body.halfX+body.halfZ+(body.top-body.bottom)*.5
 local start=body.state.motionStepStart or body.state.position
 if (body.state.position-after.Position).Magnitude>radius+(start-body.state.position).Magnitude+(after.Position-before.Position).Magnitude then return end
 local inside,crossed=Overlap.overlap(before,after,asset.half,body)
 if not crossed then return end
 local center=body.state.position+Vector3.new(0,(body.bottom+body.top)*.5,0)
 local delta=center-after.Position
 local offset=Vector3.new(delta:Dot(after.RightVector),delta:Dot(after.UpVector),-delta:Dot(after.LookVector))
 local clamped=Vector3.new(math.clamp(offset.X,-asset.half.X,asset.half.X),math.clamp(offset.Y,-asset.half.Y,asset.half.Y),math.clamp(offset.Z,-asset.half.Z,asset.half.Z))
 local point=after:PointToWorldSpace(clamped)
 local velocity=(point-before:PointToWorldSpace(clamped))/dt
 local relative=velocity-(body.effectStartVelocity or body.state.linearVelocity or Vector3.zero)
 local direction=center-point
 if direction.Magnitude<1e-6 then direction=delta end
 local normal=if direction.Magnitude>1e-6 then direction.Unit elseif relative.Magnitude>1e-6 then relative.Unit else Vector3.new(0,1,0)
 return {point=point,normal=normal,speed=if inside then math.max(0,relative:Dot(normal)) else relative.Magnitude}
end

local function zoneHit(asset,body,dt)
 local state=body.state
 local from=body.zoneFrom or state.motionStepStart or state.position
 local to=state.position
 local fraction=ZoneGeometry.entry(asset.volume,from,to)
 local inside=ZoneGeometry.contains(asset.volume,to)
 if not fraction and not inside and not ZoneGeometry.contains(asset.volume,from) then return nil end
 local point=if fraction then from+(to-from)*fraction else to
 local normal=ZoneGeometry.normal(asset.volume,point)
 local velocity=body.effectStartVelocity or state.linearVelocity or Vector3.zero
 local speed=if fraction then math.max(velocity.Magnitude,(to-from).Magnitude/dt) else math.max(0,-velocity:Dot(normal))
 return {point=point,normal=normal,speed=speed},inside
end

function Runtime:step(body,team,now,dt,apply,damageEnabled)
 local state=body.state
 local active=self.occupants[state] or {}
 self.occupants[state]=active
 for id,asset in self.assets do
  if (not asset.volume and not asset.before) or (asset.record and asset.record.destroyed) or not Effects.accepts(asset.config,team) then
   active[id]=nil
   continue
  end
  local hit,zoneInside
  if asset.volume then hit,zoneInside=zoneHit(asset,body,dt)
  else hit=body.effectHits and body.effectHits[id] end
  if not hit and not asset.volume then
   if asset.record and asset.record.solid then
    if state.supportAsset==id then
     local point=state.position
     local after=asset.model:GetPivot()*asset.relative
     local d=point-after.Position
     local localPoint=Vector3.new(d:Dot(after.RightVector),d:Dot(after.UpVector),-d:Dot(after.LookVector))
     local speed=(point.Y-asset.before:PointToWorldSpace(localPoint).Y)/dt-(body.effectStartVelocity or Vector3.zero).Y
     hit={point=point,normal=Vector3.new(0,1,0),speed=math.max(0,speed)}
    end
   else hit=swept(asset,body,dt) end
  end
  if not hit then active[id]=nil;continue end
  local began=active[id]==nil
  local tracker=active[id] or {}
  active[id]=tracker
  local config=asset.config
  if began and config.force=="Amplified" then
   local horizontal=Vector3.new(hit.normal.X,0,hit.normal.Z)
   if horizontal.Magnitude>1e-6 then
    Motion.setVelocity(state,Motion.ensure(state)+horizontal.Unit*config.knockback)
    Motion.sync(state)
   else
    local velocity=Motion.ensure(state)
    Motion.setVelocity(state,Vector3.new(velocity.X,math.max(velocity.Y,0)+config.knockback,velocity.Z))
   end
  end
  local damage=if damageEnabled==false then 0 else Effects.damage(config,tracker,began,now,dt,hit.speed,state.maxHealth or state.health)
  if config.damage=="Destroy" and damage>0 then damage=state.health end
  apply(asset,hit,began,damage)
  if asset.volume and not zoneInside then active[id]=nil end
  if state.health<=0 then break end
 end
end

return Runtime
