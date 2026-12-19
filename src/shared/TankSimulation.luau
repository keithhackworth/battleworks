local DamageEffects=require(script.Parent.DamageEffects)
-- Pure state math: no Instances, input devices, rendering, or physics ownership.
local Components = require(script.Parent.VehicleComponents)
local Drive = require(script.Parent.RattlerDrive)
local Motion = require(script.Parent.VehicleMotion)
local Surface = require(script.Parent.SurfacePhysics)
local Materials = require(script.Parent.TerrainMaterials)
local Tunnel=require(script.Parent.WorldTunnel)
local Heightfield = require(script.Parent.WorldHeightfield)
local Traversal = require(script.Parent.TerrainTraversal)
local WorldSettings = require(script.Parent.WorldSettings)
local Geometry = require(script.Parent.WorldObjectGeometry)
local Contacts = require(script.Parent.VehicleContacts)
local Config = require(script.Parent.TankConfig)
local Environment = require(script.Parent.Environment)
local TurretRecoil = require(script.Parent.TurretRecoil)
local Recoil = require(script.Parent.RattlerRecoil)
local Aim=require(script.Parent.TurretAim)
local Timing=require(script.Parent.WeaponTiming)
local Simulation = {}
function Simulation.new(position, tankType, seed, assembly)
    local c=if assembly then (if assembly.Resolved then assembly else Components.resolve(assembly)) else Components.get(tankType)
    local state=Components.bind({ recoilSeed = seed or c.Recoil.DefaultSeed, tankType = tankType or "Boomer", weaponId=c.Installed.Weapon, generation = 0, position = position, yaw = 0, turretYaw = 0, turretPitch = 0, speed = 0, health = c.Chassis.Health, maxHealth=c.Chassis.Health, cooldown = 0, bounce = 0, bounceVelocity = 0, movement = 0, bounceClock = 0, bodyPitch = 0, bodyRoll = 0 },c)
    Motion.configure(state,c.Chassis.Mass,c.Chassis.YawInertia)
    return state
end
function Simulation.forward(yaw, pitch)
	pitch = pitch or 0
	return Vector3.new(-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
end
-- Player aim is the target orientation; actual turret pose also includes recoil.
function Simulation.turretAngles(state)
 local minimum,maximum=Aim.pitchLimits(state)
	return state.turretYaw+(state.aimRecoilYaw or 0),
		math.clamp((state.turretPitch or 0)+(state.aimRecoilPitch or 0),minimum,maximum)
end
-- One authoritative flight decision shared by barrel pose and shell launch.
function Simulation.projectileFlight(state)
 return Recoil.airborne(state),state.groundHeight or state.groundPlaneY or 0
end
-- World-space barrel direction after chassis pitch/roll and actual turret aim.
function Simulation.shotPose(state)
 local yaw,pitch=Simulation.turretAngles(state)
 local relative=yaw-state.yaw
 return Aim.pivot(state),Aim.toWorld(state,Simulation.forward(relative,pitch)).Unit
end
function Simulation.hitboxFrame(state)
 local profile=Components.get(state)
 local height=profile.Chassis.HitboxHeight
 local pivot=if profile.Mobility.Motion=="Inertial" then profile.Turret.MuzzleHeight else height
 return CFrame.new(state.position+Vector3.new(0,pivot+(state.bounce or 0),0))
  *CFrame.Angles(0,state.yaw,0)*CFrame.Angles(state.bodyPitch or 0,0,state.bodyRoll or 0)
  *CFrame.new(0,height-pivot,0)
end
local function suspension(state, dt)
 local tuning=Components.get(state).Mobility.Suspension
	local remaining = math.max(dt,0)
	while remaining > 0 do
		local step = math.min(remaining,1/120)
		local moving = if state.health > 0 then math.min(math.abs(state.speed)/tuning.Speed,1) else 0
		state.movement = (state.movement or 0)+(moving-(state.movement or 0))*(1-math.exp(-tuning.Response*step))
		state.bounceClock = (state.bounceClock or 0)+step*tuning.Frequency
		local target = math.sin(state.bounceClock)*tuning.Bob*state.movement
		state.bounceVelocity = (state.bounceVelocity or 0)+((target-(state.bounce or 0))*tuning.Spring-(state.bounceVelocity or 0)*tuning.Damping)*step
		state.bounce = (state.bounce or 0)+state.bounceVelocity*step
		remaining -= step
	end
	state.bodyPitch = (math.sin(state.bounceClock or 0)*tuning.Pitch*(state.movement or 0))+(state.flightPitch or 0)
	state.bodyRoll = (math.cos((state.bounceClock or 0)*tuning.RollFrequency)*tuning.Roll*(state.movement or 0))+(state.flightRoll or 0)
end
function Simulation.groundRiseBlocked(rise,distance)
 return rise>math.min(Geometry.MaxStep,distance*Traversal.MaxGradient)+1e-6
end
function Simulation.terrainRiseBlocked(start,finish,terrain,environment,stats)
 if not terrain or not start then return false end
 local distance=math.sqrt((finish.X-start.X)^2+(finish.Z-start.Z)^2)
 if distance<=1e-6 then return end
 local a=Environment.tunnelFloor(environment,start.X,start.Z,start.Y+.01)
 local b=Environment.tunnelFloor(environment,finish.X,finish.Z,start.Y+.01)
 if not a then
  if stats then stats.terrainSampleQueries+=1 end
  a=Heightfield.sample(terrain.terrain,terrain.width,terrain.depth,start.X,start.Z)
 end
 if not b then
  if stats then stats.terrainSampleQueries+=1 end
  b=Heightfield.sample(terrain.terrain,terrain.width,terrain.depth,finish.X,finish.Z)
 end
 -- An airborne tank already above this ground may cross it. For a ground
 -- crossing, use a numerical tolerance only so slow motion cannot creep up a wall.
 return start.Y<=b+Geometry.MaxStep and Simulation.groundRiseBlocked(b-a,distance)
end
function Simulation.platformTerrainBlocked(state,body,environment,stats)
 local terrain=environment.terrainSettings
 local finish=state.position
 if body.carryVelocity then
  -- A deck at bank height can cross a steep submerged bank face. Check
  -- actual chassis clearance instead of applying the uphill drive limit.
  local start=state.motionStepStart or finish
  local middle=(start+finish)/2
  return finish.Y<Environment.sample(environment,finish.X,finish.Z,nil,stats)-.025
   or middle.Y<Environment.sample(environment,middle.X,middle.Z,nil,stats)-.025
 end
 return Simulation.terrainRiseBlocked(state.motionStepStart,finish,terrain,environment,stats)
end
local function limitTerrainRise(state,terrain,environment,stats)
 local start,finish=state.motionStepStart,state.position
 if not Simulation.terrainRiseBlocked(start,finish,terrain,environment,stats) then return end
 if state.movementDiagnostic then state.movementDiagnostic.poweredRiseGuardRejected=true end
 state.position=Vector3.new(start.X,finish.Y,start.Z)
 state.motionForwardTravel=state.motionForwardStart
 local velocity=Motion.ensure(state)
 Motion.setVelocity(state,Vector3.new(0,velocity.Y,0))
end
function Simulation.stepDeepWater(state,terrain,dt,environment)
 if state.health<=0 or Environment.tunnelFloor(environment,state.position.X,state.position.Z,state.position.Y+.01) or not terrain or not WorldSettings.deepWater(terrain,state.position,Components.get(state).Chassis) then
  state.deepWaterRemaining=nil
  return false
 end
 state.deepWaterRemaining=if state.deepWaterRemaining then math.max(0,state.deepWaterRemaining-dt) else Config.DeepWaterSeconds
 return state.deepWaterRemaining<=1e-6
end
local function groundContact(environment,position,yaw,c,surfaceKind,pitch,roll,material,stats)
 local speedScale,painted,speedLimit=1,nil,nil
 if environment then
  local _,_,scale,_,profile,limit=Environment.sample(environment,position.X,position.Z,position.Y+1.5,stats)
  speedScale=scale;painted=profile;speedLimit=limit
 end
 local base=(if material and material.assetTraction then material else painted) or (if material and material.authoredTraction~=nil then material
  elseif environment and environment.weather~="IceWind" and math.abs(pitch)+math.abs(roll)>.0001 then material else nil)
 local static,kinetic,resistance,passiveGrip,terrainScale=Surface.contact(if base then nil else environment and environment.physicsSurfaces,position,yaw,c.Chassis,c.Mobility.Kind,base)
 local normalScale=if environment and environment.materialTerrain and c.Mobility.Kind=="Tracked" then Materials.TrackedBaseSpeed else 1
 speedScale=if speedLimit~=nil and surfaceKind~="Structure" and surfaceKind~="Tunnel" then speedLimit/100*normalScale
  else speedScale*terrainScale*normalScale
 local traction=base and (if c.Mobility.Kind=="Tracked" then base.trackedTraction or base.authoredTraction else base.authoredTraction)
 return speedScale,static,kinetic,resistance,passiveGrip,traction,speedLimit
end

-- Conditional on a visible, locally supported surface. This is a forward
-- propulsion/contact rating at the sample, not a collision sweep to it.
function Simulation.observeGround(state,position,yaw,environment,drivePerformance,stats)
 local c=Components.get(state)
 local ground,pitch,roll,kind,_,material=Environment.pose(environment,position,yaw,c.Chassis,stats)
 if math.abs(ground-position.Y)>Geometry.MaxStep then return nil end
 local scale,static,kinetic,_,_,traction,limit=groundContact(environment,position,yaw,c,kind,pitch,roll,material,stats)
 local downhill,_,staticGrip,kineticGrip,climb=Traversal.contact(pitch,roll,c.Mobility.Kind=="Tracked",static,kinetic,traction)
 if downhill<0 then scale*=climb end
 local steep=math.abs(math.tan(pitch))>Traversal.MaxGradient
 local settings=environment.terrainSettings
 local water=settings and kind~="Tunnel" and WorldSettings.deepWater(settings,Vector3.new(position.X,ground,position.Z),c.Chassis)
 return scale,staticGrip,kineticGrip,limit,if water then "deep_water" elseif steep then "steep" elseif scale<=0 then "no_forward_speed" else nil,
  c.Drivetrain.Speed*scale*(drivePerformance or 1),c.Mobility.LongitudinalGrip,c.Mobility.LateralGrip
end

function Simulation.moveBody(state,command,dt,mapSize,environment,deferContacts,stats)
 local c=Components.get(state)
 local ground,pitch,roll,surfaceKind,_,material,platform,supportAsset=0,0,0,nil,nil,nil,nil,nil
 local diagnostic=state.movementDiagnostic
 if diagnostic then diagnostic.currentVelocity=Motion.ensure(state) end
 if environment then ground,pitch,roll,surfaceKind,_,material,platform,supportAsset=Environment.pose(environment,state.position,state.yaw,c.Chassis,stats) end
 if diagnostic then
  local normal=(CFrame.Angles(0,state.yaw,0)*CFrame.Angles(pitch,0,roll)).UpVector
  diagnostic.currentSupport={height=ground+(state.groundPlaneY or 0),normal=normal,
   slope=math.deg(math.acos(math.clamp(normal.Y,-1,1))),kind=surfaceKind,asset=supportAsset}
 end
 local support=ground+(state.groundPlaneY or 0)
 Environment.applyForces(environment,state)
 local supported=state.position.Y<=support+0.001 and Motion.ensure(state).Y<=0 and (state.lift or 0)<=0.001
 Motion.beginStep(state,dt)
 -- A supported body's normal reaction absorbs sub-weight vertical forces.
 -- An actual launch impulse (positive velocity before this step) is not held.
 if supported and (state.motionExternalY or 0)<=state.motionMass*c.Recoil.Gravity then
  local v=Motion.ensure(state); Motion.setVelocity(state,Vector3.new(v.X,0,v.Z))
 end
 if state.position.Y>support+0.001 then state.lift=math.max(state.lift or 0,state.position.Y-support) end
 local airborne=Recoil.airborne(state)
 local speedScale,static,kinetic,resistance,passiveGrip,traction=groundContact(environment,state.position,state.yaw,c,surfaceKind,pitch,roll,material,stats)
 state.terrainSpeedScale=speedScale
 if not airborne then
  state.terrainSpeedScale=Drive.ground(state,command,dt,speedScale,static,kinetic,resistance,passiveGrip,pitch,roll,traction)
 end
 -- No traction, steering, coasting or ground damping is applied in the air.
 state.motionStepStart=state.position; state.motionYawStart=state.yaw
 state.motionForwardStart=state.motionForwardTravel or 0; state.motionYawTravelStart=state.motionYawTravel or 0
 Motion.integrateHorizontal(state,dt)
 if diagnostic then
  diagnostic.requestedMovement=state.position-state.motionStepStart
  local proposedHeight,proposedPitch,proposedRoll,proposedKind,_,_,_,proposedAsset=0,0,0,nil,nil,nil,nil,nil
  if environment then
   proposedHeight,proposedPitch,proposedRoll,proposedKind,_,_,_,proposedAsset=
    Environment.pose(environment,state.position,state.yaw,c.Chassis,stats)
  end
  local normal=(CFrame.Angles(0,state.yaw,0)*CFrame.Angles(proposedPitch,0,proposedRoll)).UpVector
  diagnostic.proposedSupport={height=proposedHeight+(state.groundPlaneY or 0),normal=normal,
   slope=math.deg(math.acos(math.clamp(normal.Y,-1,1))),kind=proposedKind,asset=proposedAsset}
 end
 local terrain=environment and environment.terrainSettings
 limitTerrainRise(state,terrain,environment,stats)
 if not deferContacts then
  Contacts.solve({Contacts.body("vehicle",state,c.Chassis)},Contacts.obstacles(environment,mapSize or Vector2.new(Config.ArenaLimit*2,Config.ArenaLimit*2)),dt)
  limitTerrainRise(state,terrain,environment,stats)
 end
 local x,z=state.position.X,state.position.Z
 local ground,pitch,roll,kind=0,0,0,"Grass"
 if environment then ground,pitch,roll,kind=Environment.pose(environment,state.position,state.yaw,c.Chassis,stats) end
 ground+=(state.groundPlaneY or 0)
 state.position=Vector3.new(x,state.position.Y,z)
 state.groundPitch=pitch; state.groundRoll=roll; state.surface=kind
 if deferContacts then state.motionDeferredDt=dt else Recoil.step(state,dt,ground) end
 Motion.sync(state)
 return if supported then platform else nil
end
function Simulation.reconcileGround(state,environment,carried,stats)
 local terrain=environment and environment.terrainSettings
 if state.motionDeferredDt and not carried then limitTerrainRise(state,terrain,environment,stats) end
 local c=Components.get(state); local h,p,r,kind,supportAsset=0,0,0,"Grass",nil
 local _
 if environment then h,p,r,kind,_,_,_,supportAsset=Environment.pose(environment,state.position,state.yaw,c.Chassis,stats) end
 if terrain then
  if stats then stats.terrainSampleQueries+=1 end
  local _,gx,gz=Heightfield.sample(terrain.terrain,terrain.width,terrain.depth,state.position.X,state.position.Z,true)
  state.terrainFaceDegrees=math.deg(math.atan(math.sqrt(gx*gx+gz*gz)))
 end
 local _,tunnel=Environment.tunnelFloor(environment,state.position.X,state.position.Z,state.position.Y+.01)
 local dt=state.motionDeferredDt
 state.motionDeferredDt=nil
 if dt then
  state.groundPitch=p; state.groundRoll=r; state.surface=kind
  Recoil.step(state,dt,h+(state.groundPlaneY or 0))
  suspension(state,dt)
  state.bodyPitch+=p; state.bodyRoll+=r
 else
  state.bodyPitch=(state.bodyPitch or 0)+p-(state.groundPitch or 0)
  state.bodyRoll=(state.bodyRoll or 0)+r-(state.groundRoll or 0)
  state.groundPitch=p; state.groundRoll=r; state.surface=kind
  Recoil.step(state,0,h+(state.groundPlaneY or 0))
 end
 if tunnel then
  state.terrainFaceDegrees=math.deg(math.atan(math.abs(tunnel.slope)))
  local limit=h+Tunnel.clearance(tunnel,state.position.X,state.position.Z,c.Chassis.Hitbox.X/2)-c.Chassis.Hitbox.Y-.05
  if state.position.Y>limit then
   local p,v=state.position,Motion.ensure(state)
   state.position=Vector3.new(p.X,limit,p.Z)
   state.lift=math.max(0,limit-h)
   Motion.setVelocity(state,Vector3.new(v.X,math.min(0,v.Y),v.Z))
  end
 end
 state.supportAsset=if math.abs(state.position.Y-h-(state.groundPlaneY or 0))<=.001 then supportAsset else nil
 Motion.sync(state)
end
function Simulation.step(state, command, dt, mapSize, environment, deferContacts,stats)
 local c=Components.get(state); local turret=c.Turret
	command=DamageEffects.input(state,command)
    if state.drivePerformance==0 or state.turretPerformance==0 then
        command=table.clone(command)
        if state.drivePerformance==0 then command.throttle=0; command.steer=0 end
        if state.turretPerformance==0 then command.aimMode="Rate"; command.turretX=0; command.turretY=0 end
    end
	state.cooldown = math.max(0, state.cooldown - dt)
	TurretRecoil.step(state,dt)
	if state.health<=0 then state.firing=false end
    local platform=Simulation.moveBody(state,command,dt,mapSize,environment,deferContacts,stats)
    if not deferContacts then
     suspension(state,dt)
     state.bodyPitch+=state.groundPitch or 0; state.bodyRoll+=state.groundRoll or 0
    end
    if state.health>0 then Aim.step(state,command,dt) end
    return platform
end
function Simulation.tryFire(state, command)
	if state.health <= 0 or not command.fire or state.cooldown > 0 or (state.weaponPerformance or 1)<=0 then return nil end
	state.cooldown = Timing.interval(Components.get(state).Weapon,state.weaponPerformance or 1)
	return Simulation.shotPose(state)
end
return Simulation
