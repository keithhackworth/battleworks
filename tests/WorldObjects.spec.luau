-- The runner supplies the established numeric CFrame fixture. Real contacts,
-- projectiles, runtime and object state execute; mesh alignment remains Studio-only.
local Objects=require("WorldObjects")
local CollisionDiagnostics=require("WorldCollisionDiagnostics")
local Contacts=require(Shared.VehicleContacts)
local Sim=require(Shared.TankSimulation)
local Components=require(Shared.VehicleComponents)
local Input=require(Shared.InputCommand)
local Projectiles=require("ProjectileSimulation")
local Parser=require(Shared.BWParser)
local Runtime=require(Shared.BWExecution)
local checks=0
local function check(v,m) checks+=1; assert(v,m) end
local function model()
 local mesh={Transparency=.2}; function mesh:IsA(class) return class=="BasePart" end
 local m={attributes={},mesh=mesh}
 function m:GetBoundingBox() return CFrame.new(0,10,0),Vector3.new(20,20,20) end
 function m:GetDescendants() return {mesh} end
 function m:SetAttribute(k,v) self.attributes[k]=v end
 return m
end
local function setup(options,traction,assetPath)
 local registry=Objects.new(); local m=model()
 local interaction={solid=true,destructible=true,hp=150,fractions=Vector3.new(.18,.45,.18)}
 for k,v in options or {} do interaction[k]=v end
 local spec={id="tree-large",asset=assetPath,position=Vector3.zero,rotation=Vector3.zero,interaction=interaction,traction=traction}
 local r=registry:add(m,spec); return registry,r,m
end
local registry,r,m=setup()
do
 local _,identified=setup(nil,nil,"Coaster/Flume/straight-hill-end-fixed")
 local body=identified.bodies[1]
 check(body.assetPath=="Coaster/Flume/straight-hill-end-fixed" and body.placementId=="tree-large"
  and body.primitiveId==1,"world collision bodies retain asset, placement, and primitive identifiers")
end
do
 local slick=setup(nil,20)
 local _,support=slick:support(0,0,50)
 local material=support.material
 check(material.assetTraction and material.authoredTraction==.2 and material.trackedTraction==.3,"solid support returns authored asset grip and the tracked bonus")
 local ice=setup(nil,0)
 local _,iceSupport=ice:support(0,0,50)
 check(iceSupport.material.staticFriction==0 and iceSupport.material.trackedTraction==.1,"explicit zero grip survives support lookup")
end
check(m.attributes.Health==150 and m.attributes.MaxHealth==150 and not m.attributes.Destroyed,"initial HP is replicated on the placed Model")
check(r.proxy.Size.X<4 and r.proxy.Size.Z<4 and r.proxy.Size.Y==9,"trunk dimensions exclude the large canopy")
check(r.proxy.CanQuery and not r.proxy.CanCollide and r.proxy.Transparency==1,"authoritative query proxy; native body physics disabled")
check(#registry:obstacles()==1 and registry:obstacles()[1].fixed,"solid tree enters the existing fixed-body solver")
local function drive(kind,fire,objects)
 local s=Sim.new(Vector3.new(0,0,25),kind)
 local cmd=Input.neutral(); cmd.throttle=1
 for _=1,180 do
  Sim.step(s,cmd,1/60,Vector2.new(230,230),nil,true)
  Contacts.solve({Contacts.body("tank",s,Components.get(s).Chassis)},objects:obstacles(),1/60)
  Sim.reconcileGround(s,nil)
 end
 return s
end
for _,kind in {"Boomer","Rattler"} do
 local s=drive(kind,false,registry)
 check(s.position.Z>=r.proxy.Size.Z/2+Components.get(s).Chassis.CollisionLength/2-.01,"manual tank cannot pass through trunk: "..kind)
 check(math.abs(s.speed)<.01,"blocked input does not leave forward velocity: "..kind)
end
-- High-speed recoil/momentum also uses continuous collision; no tunnelling.
do
 local s=Sim.new(Vector3.new(0,0,30),"Boomer")
 local Motion=require(Shared.VehicleMotion)
 Motion.setVelocity(s,Vector3.new(0,0,-2000)); s.motionStepStart=s.position; s.motionYawStart=s.yaw
 Contacts.solve({Contacts.body("fast",s,Components.get(s).Chassis)},registry:obstacles(),.05)
 check(s.position.Z>r.proxy.Size.Z/2,"high-speed swept body stops at trunk")
end
local token={}
local object,before,after,fatal=registry:impact({Instance=r.proxy},25,token)
check(object==r and before==150 and after==125 and not fatal,"normal cannon damage applied without rebalance")
check(registry:impact({Instance=r.proxy},25,token)==nil and r.health==125,"one projectile cannot damage twice")
for _=1,4 do registry:impact({Instance=r.proxy},25,{}) end
check(r.health==25 and #registry:obstacles()==1,"tree stays solid until its fatal hit")
registry:impact({Instance=r.proxy},25,{})
check(r.destroyed and r.health==0 and not r.proxy.CanQuery and #registry:obstacles()==0,"fatal hit immediately removes both queries and movement obstruction")
check(m.mesh.Transparency==1 and m.attributes.Destroyed and m.attributes.Health==0,"destroyed tree hidden and marked on all replicas")
check(registry:impact({Instance=r.proxy},25,{})==nil,"destroyed tree cannot take further damage")
for _,kind in {"Boomer","Rattler"} do check(drive(kind,false,registry).position.Z<0,"tank can pass after destruction: "..kind) end
local effect={Destroy=function(self) self.destroyed=true end}; registry:trackEffect(effect)
registry:reset()
check(r.health==150 and not r.destroyed and r.proxy.CanQuery and #registry:obstacles()==1,"reset restores health and trunk without duplicate parts")
check(m.mesh.Transparency==.2 and effect.destroyed,"reset restores original visual transparency and clears effects")
check(registry:impact({Instance=r.proxy},25,token)==nil,"reset does not permit replay of a consumed projectile")
for _=1,3 do registry:reset() end
check(#registry:obstacles()==1,"repeated reset cannot accumulate collision proxies")
local immune,ir,im=setup({destructible=false,hp=0})
check(not ir.destroyed and #immune:obstacles()==1 and ir.proxy.CanQuery,"HP zero never implies indestructible or destroyed without explicit flag")
check(immune:impact({Instance=ir.proxy},1000,{})==nil and not ir.destroyed,"indestructible tree remains cover")
local empty,er=setup({hp=0})
check(er.destroyed and #empty:obstacles()==0,"explicit destructible zero-HP tree starts destroyed")
local traversable,tr=setup({solid=false})
check(#traversable:obstacles()==0 and tr.proxy.CanQuery,"traversable destructible item can receive shots without blocking movement")
for _,bad in {0,-1,0/0,math.huge} do check(registry:impact({Instance=r.proxy},bad,{})==nil,"invalid damage rejected") end
check(registry:impact({Instance={}},10,{})==nil,"unknown/cosmetic parts cannot receive object damage")
do
 local objects,record,asset=setup()
 asset.Parent={}
 objects:impact({Instance=record.proxy},150,{})
 objects:stepRegeneration(4.9)
 check(record.destroyed and not record.proxy.CanQuery,"default regeneration waits five seconds")
 objects:stepRegeneration(.1,function()return true end)
 check(record.destroyed,"an occupied collider delays regeneration")
 objects:stepRegeneration(0,function()return false end)
 check(record.health==150 and record.proxy.CanQuery and not record.destroyed,"regeneration restores health and the original collider")
 local disabled,ruin,model=setup({regenerates=false,regenerationDelay=1})
 model.Parent={}
 disabled:impact({Instance=ruin.proxy},150,{})
 disabled:stepRegeneration(60)
 check(ruin.destroyed,"disabled assets stay destroyed")
 local custom,prop,native=setup({regenerationDelay=.5})
 native.Parent={}
 custom:impact({Instance=prop.proxy},150,{})
 custom:stepRegeneration(.5)
 check(not prop.destroyed,"custom regeneration delay is applied")
end
-- BW uses exactly the same blocked authoritative state as manual controls.
do
 local p,err=Parser.parse('forward(20, best_effort=false)'); assert(p,err and err.message)
 local s=Sim.new(Vector3.new(0,0,18),"Boomer")
 local runtime=Runtime.new(p,s,nil,require(Shared.BWChassis).default("Octa"))
 for _=1,600 do
  Sim.step(s,runtime:step(s,1/60),1/60,Vector2.new(230,230),nil,true)
  Contacts.solve({Contacts.body("bw",s,Components.get(s).Chassis)},registry:obstacles(),1/60); Sim.reconcileGround(s,nil)
 end
 check(s.position.Z>r.proxy.Size.Z/2 and runtime.devices.commands[1].state=="failed","BW obstruction uses normal stuck detection rather than bypassing collision")
end
-- Real server projectile sweep results feed the same object's damage path.
do
 local oldIndex=mt.__index
 mt.__index=function(f,key)
  if key=="PointToObjectSpace" then return function(self,p)
   local d=p-self.p; return Vector3.new(self.m[1]*d.X+self.m[4]*d.Y+self.m[7]*d.Z,self.m[2]*d.X+self.m[5]*d.Y+self.m[8]*d.Z,self.m[3]*d.X+self.m[6]*d.Y+self.m[9]*d.Z)
  end end
  return oldIndex(f,key)
 end
 local world={GetPartBoundsInRadius=function() return {r.proxy} end,Spherecast=function() error("initial overlap must already hit the trunk") end}
 local shell=Projectiles.new(r.proxy.CFrame.Position,Vector3.new(0,0,-1),{})
 local hit=Projectiles.step(world,shell,1/60)
 check(hit.Instance==r.proxy and shell.done,"actual projectile overlap recognizes the trunk primitive")
 registry:reset(); registry:impact(hit,6,shell)
 check(r.health==144 and Projectiles.step(world,shell,1/60)==nil,"existing rapid-fire damage applied once and spent projectile cannot hit again")
 mt.__index=oldIndex
end
registry:reset();registry.characterCollision=true;registry:sync(r)
check(r.proxy.CanCollide and m.mesh.CanCollide~=true,"Royale native character support uses authoritative collider parts, without enabling decorative mesh query cover")
registry:impact({Instance=r.proxy},r.health,{})
check(not r.proxy.CanCollide and not r.proxy.CanQuery,"destruction removes native character support and authoritative tank queries together")
registry:reset();check(r.proxy.CanCollide,"reset restores native character support without extra colliders")
do
 local objects=Objects.new()
 local moving=model();moving.Parent={}
 local pivot=CFrame.new()
 function moving:GetPivot() return pivot end
 function moving:PivotTo(nextPivot)
  for _,proxy in objects.records.moving.proxies do
   proxy.CFrame=CFrame.new(nextPivot.Position-pivot.Position)*proxy.CFrame
  end
  pivot=nextPivot
 end
 local spec={id="moving",position=Vector3.zero,rotation=Vector3.zero,
  motion={points={{0,0,0},{20,0,0}},speed=10,pause=0,face=false,enabled=true},
  interaction={solid=true,destructible=true,hp=20,fractions=Vector3.new(.2,.5,.2)}}
 local record=objects:add(moving,spec)
 objects:stepMotion(1)
 local body=objects:obstacles()[1]
 check(pivot.Position.X==10 and body.state.position.X==10 and record.proxy.CFrame.Position.X==10,"motion moves the visual and the existing tank/projectile collision in the same step")
 check(objects:support(0,0,100)==nil and objects:support(10,0,100)==10,"support samples follow the moved asset")
 check(objects:impact({Instance=record.proxy},5,{})==record and record.health==15,"moving collision proxy still routes actual impact damage")
 objects:impact({Instance=record.proxy},20,{})
 objects:stepMotion(.5)
 check(pivot.Position.X==10 and #objects:obstacles()==0,"destroyed motion does not leave live or drifting collision")
 objects:reset()
 check(pivot.Position.X==0 and #objects.moving==1 and objects:obstacles()[1]==body,"reset restores the starting pose and reuses collision state")
 moving.Parent=nil
 objects:stepMotion(1)
 check(pivot.Position.X==0 and #objects.moving==0 and not objects.records.moving,"removed model releases its motion and collision state")
end
do
 local Env=require(Shared.Environment)
 local Motion=require(Shared.VehicleMotion)
 local dt=1/60
 local size=Vector2.new(230,230)
 -- The moving obstacle layout was authored for the standard envelope.
 local function fixtureTank(position,kind)
  local assembly=Components.copy(require(Shared.VehicleAssemblies)[kind])
  assembly.Chassis="chassis.standard"
  return Sim.new(position,kind,nil,assembly)
 end
 local function world()
  local objects=Objects.new()
  local env=Env.create(size)
  env.rocks={};env.logs={};env.trees={};env.zones={};env.worldObjects=objects
  return objects,env
 end
 local function asset(objects,id,base,size,points,speed,pause,collider,face,spin)
  local native=model()
  native.Parent={}
  native.mesh.Parent=native
  function native.mesh:SetAttribute() end
  local pivot=CFrame.new(base)
  function native:GetBoundingBox() return CFrame.new(base+Vector3.new(0,size.Y/2,0)),size end
  function native:GetPivot() return pivot end
  function native:PivotTo(value) pivot=value end
  local interaction=collider or {solid=true,destructible=false,hp=100,fractions=Vector3.new(1,1,1)}
  local path=if points then {points=points,speed=speed,pause=pause or 0,enabled=true,face=face==true} else nil
  local record=objects:add(native,{id=id,position=base,rotation=Vector3.zero,interaction=interaction,motion=path,spin=spin})
  objects:stepMotion(0)
  return native,record
 end
 do
  local objects=Objects.new()
  local durability={initialHealth=50,resistance=50,visibility="TeamA",sources={"Projectile"},
   behavior="ReleaseSections",linked={"linked"},restoreHealth=75}
  local function section(id,x,settings,points)
   return asset(objects,id,Vector3.new(x,4,0),Vector3.new(12,2,12),points,5,0,{
    solid=true,destructible=true,hp=100,regenerates=true,regenerationDelay=.3,
    durability=settings,fractions=Vector3.one})
  end
  local native,bridge=section("moving",0,durability,{{0,0,0},{10,0,0}})
  local _,linked=section("linked",30)
  local _,independent=section("independent",55)
  objects:stepMotion(.2)
  local start=bridge.motion.clock
  check(native.attributes.Health==nil and bridge.health==50,"authored initial HP stays server scoped")
  check(objects:impact({Instance=bridge.proxy},100,{},"Environment")==nil,"per-asset source policy denies damage")
  check(objects:impact({Instance=bridge.proxy},100,{},"Projectile",function()return false end)==nil,
   "server policy denies damage without destroying a projectile target")
  objects:impact({Instance=bridge.proxy},20,{})
  check(bridge.health==40,"resistance reduces applied damage")
  local _,_,_,destroyed,collapsed=objects:impact({Instance=bridge.proxy},80,{})
  check(destroyed and #collapsed==1 and collapsed[1].record==linked,"linked destruction emits exactly one record per section")
  check(not bridge.proxy.CanQuery and not linked.proxy.CanQuery and independent.proxy.CanQuery
   and #objects:obstacles()==1,"only destroyed sections lose authoritative support")
  objects:stepMotion(.2);objects:stepRegeneration(.3,function()return true end)
  check(bridge.destroyed and bridge.motion.clock==start,"occupied moving section waits and preserves its phase")
  objects:stepRegeneration(.1,function()return false end);objects:stepMotion(.2)
  check(bridge.health==75 and bridge.proxy.CanQuery and bridge.motion.clock>start,"restored moving section resumes its motion")
  objects:reset()
  check(bridge.health==50 and bridge.motion.clock==0,"rematch restores initial HP and path phase")
 end
 local function simulate(objects,env,states,frames,commands,obstacle,indexed)
  local rejected=0
  for _=1,frames do
   local bodies={}
   for i,state in states do
    local platform=Sim.step(state,commands and commands[i] or Input.neutral(),dt,size,env,true)
    local body=Contacts.body("tank"..i,state,Components.get(state).Chassis)
    body.platform=platform
    table.insert(bodies,body)
   end
   local obstacles=if indexed then {} else objects:obstacles()
   if obstacle then table.insert(obstacles,obstacle) end
   local ok=objects:solveContacts(bodies,obstacles,dt,function(state,body) return Sim.platformTerrainBlocked(state,body,env) end,function(body)
    local state=body.state
    local height,_,_,_,_,_,platform=Env.pose(env,state.position,state.yaw,Components.get(state).Chassis)
    return if math.abs(state.position.Y-height)<.05 then platform else nil
   end,nil,indexed)
   if not ok then rejected+=1 end
   for _,body in bodies do Sim.reconcileGround(body.state,env,body.carryVelocity~=nil) end
  end
  return rejected
 end
 do
  local function scene()
   local objects,env=world()
   local mover,deck=asset(objects,"bridge",Vector3.new(0,4,0),Vector3.new(10,2,20),{{0,0,0},{24,0,0}},10)
   asset(objects,"repeat_bridge",Vector3.new(50,4,0),Vector3.new(10,2,20))
   local rider=fixtureTank(Vector3.new(0,6,0),"Boomer")
   return objects,env,mover,deck,rider
  end
  local old,oldEnv,oldMover,_,oldRider=scene()
  local indexed,env,mover,deck,rider=scene()
  indexed:buildSpatialIndex()
  local wall=Contacts.box("stop",Vector3.new(13,0,0),.4,24,0,18)
  local expected=simulate(old,oldEnv,{oldRider},100,nil,wall)
  local rejects=simulate(indexed,env,{rider},100,nil,wall,true)
  check(expected>0 and rejects==expected and (rider.position-oldRider.position).Magnitude<1e-7
   and (mover:GetPivot().Position-oldMover:GetPivot().Position).Magnitude<1e-7,
   "indexed transporter preserves carried motion and rejected sweeps")
  local position=deck.geometry.position
  local queried={}
  indexed:queryContacts(position.X-1,position.X+1,position.Z-1,position.Z+1,queried)
  check(#queried==1 and queried[1]==deck.body,"rejected movement retains the previous valid index member")
  local _,added=asset(indexed,"added_bridge",Vector3.new(80,4,0),Vector3.new(10,2,20),nil,nil,nil,
   {solid=true,destructible=true,hp=10,regenerates=true,regenerationDelay=0,fractions=Vector3.one})
  check(indexed:spatialBodyCount()==3 and indexed:support(80,0,20)==6,"a placement added after staging is indexed")
  indexed:impact({Instance=added.proxy},10,{})
  check(indexed:spatialBodyCount()==2 and indexed:support(80,0,20)==nil,"destruction withdraws contact and support immediately")
  indexed:stepRegeneration(dt)
  check(indexed:spatialBodyCount()==3 and indexed:support(80,0,20)==6,"regeneration restores the same indexed primitives")
  indexed:removeCollision(added)
  check(indexed:spatialBodyCount()==2 and indexed:support(80,0,20)==nil,"removal clears the dynamic membership")
  local repeated=indexed.records.repeat_bridge
  local parent=repeated.model.Parent
  repeated.model.Parent=nil
  indexed:sync(repeated)
  check(indexed:spatialBodyCount()==1 and indexed:support(50,0,20)==nil,"detached scenery cannot retain live static geometry")
  repeated.model.Parent=parent
  indexed:sync(repeated)
  check(indexed:spatialBodyCount()==2 and indexed:support(50,0,20)==6,"reattached scenery recovers its existing static membership")
  indexed:removeCollision(repeated)
  check(indexed:spatialBodyCount()==1 and indexed:support(50,0,20)==nil,"removal refits the static tree without rebuilding it")
  local metrics={}
  indexed:drainSpatialStats(metrics)
  check(metrics.staticIndexBuilds==1 and metrics.staticIndexInvalidations==3 and metrics.dynamicIndexUpdates>0,
   "motion and membership maintenance remain incremental")
 end
 do
  local bridge,valley=world()
  local collider={solid=true,destructible=true,hp=75,regenerates=false,fractions=Vector3.one}
  local _,damaged=asset(bridge,"target_deck",Vector3.new(0,18,-20),Vector3.new(30,2,28),nil,nil,nil,collider)
  local _,intact=asset(bridge,"adjacent_deck",Vector3.new(0,18,20),Vector3.new(30,2,28),nil,nil,nil,collider)
  local falling=fixtureTank(Vector3.new(0,20,-20),"Boomer")
  local supported=fixtureTank(Vector3.new(0,20,20),"Rattler")
  simulate(bridge,valley,{falling,supported},10)
  check(falling.supportAsset==damaged.id and supported.supportAsset==intact.id,"both independently fitted deck sections support tanks")
  bridge:impact({Instance=damaged.proxy},75,{})
  simulate(bridge,valley,{falling,supported},30)
  check(falling.position.Y<19 and math.abs(supported.position.Y-20)<.05,
   "destroyed support lets the tank fall through while its neighbor remains supported")
 end
 local ferry,water=world()
 local deck=asset(ferry,"ferry",Vector3.zero,Vector3.new(30,1,28),{{0,0,0},{20,0,0}},10,.5)
 local boomer=fixtureTank(Vector3.new(-6,1,0),"Boomer")
 local rattler=fixtureTank(Vector3.new(6,1,0),"Rattler")
 boomer.yaw=-math.pi/2
 check(simulate(ferry,water,{boomer,rattler},60)==0,"ferry advances while two tanks share its deck")
 check(math.abs(boomer.position.X-4)<.025 and math.abs(rattler.position.X-16)<.025,"both wheeled and tracked tanks move with the deck")
 check(math.abs(boomer.motionForwardTravel)<.025,"passive platform motion does not complete BW driving distance")
 boomer.yaw=0
 local driving=Input.neutral();driving.throttle=1
 simulate(ferry,water,{boomer,rattler},30,{driving,Input.neutral()})
 check(boomer.position.Z<-.3 and math.abs(rattler.position.X-21)<.025,"normal acceleration remains available while being carried")
 simulate(ferry,water,{rattler},60)
 check(math.abs(deck:GetPivot().Position.X-20)<.025 and math.abs(rattler.position.X-26)<.025,"endpoint pause preserves deck support")
 simulate(ferry,water,{rattler},30)
 check(rattler.position.X<22 and math.abs(rattler.position.X-deck:GetPivot().Position.X-6)<.025,"reversal carries in the new direction without an extra impulse")

 local river,crossing=world()
 local Heightfield=require(Shared.WorldHeightfield)
 local field=Heightfield.new(size.X,size.Y)
 crossing.terrainSettings={width=size.X,depth=size.Y,ground={material="Grass"},terrain=field}
 for z=0,field.rows do for x=0,field.columns do
  if math.abs((x/field.columns-.5)*size.X)<16 then field.heights[Heightfield.index(field,x,z)]=-12*Heightfield.Unit end
 end end
 Heightfield.fillWater(field,size.X,size.Y,Vector3.new(0,-12,0),8)
 local riverFerry=asset(river,"river_ferry",Vector3.new(-27,-1,0),Vector3.new(22,1,24),{{0,0,0},{54,0,0}},15,1)
 local riverRider=fixtureTank(Vector3.new(-27,0,0),"Boomer")
 local bankRejects=simulate(river,crossing,{riverRider},217)
 check(bankRejects==0 and riverRider.position.X>26.9 and riverFerry:GetPivot().Position.X>26.9,"ferry crosses steep submerged banks while its deck stays above terrain")

 local dock,harbor=world()
 local boardingDeck=asset(dock,"boarding",Vector3.zero,Vector3.new(28,1,24),{{0,0,0},{20,0,0}},3,1)
 local boarding=fixtureTank(Vector3.new(-20,0,0),"Boomer")
 boarding.yaw=-math.pi/2
 local boarded=false
 for _=1,100 do
  simulate(dock,harbor,{boarding},1,{driving})
  if boarding.grounded and math.abs(boarding.position.Y-1)<.025 then boarded=true;break end
 end
 check(boarded and boardingDeck:GetPivot().Position.X>0,"a tank can drive up onto a deck already following its path")

 local raft,bank=world()
 local edge=asset(raft,"edge",Vector3.zero,Vector3.new(22,8,18),{{0,0,0},{40,0,0}},8)
 local rider=fixtureTank(Vector3.new(0,8,-7),"Boomer")
 Motion.setVelocity(rider,Vector3.new(0,0,-20))
 local inherited=false
 local falling=false
 for _=1,24 do
  simulate(raft,bank,{rider},1,{driving})
  if rider.position.Z<-9 and Motion.ensure(rider).X>6 then inherited=true end
  if rider.position.Y<7.95 then falling=true end
 end
 check(inherited and falling,"departing the deck keeps its horizontal momentum and begins gravity")

 local lift,shaft=world()
 local elevator=asset(lift,"lift",Vector3.zero,Vector3.new(20,1,20),{{0,0,0},{0,10,0}},5,.25)
 local passenger=fixtureTank(Vector3.new(0,1,0),"Rattler")
 simulate(lift,shaft,{passenger},60)
 check(math.abs(passenger.position.Y-6)<.025 and passenger.grounded,"vertical elevator lifts a grounded passenger")
 simulate(lift,shaft,{passenger},140)
 check(math.abs(passenger.position.Y-elevator:GetPivot().Position.Y-1)<.025 and passenger.grounded,"elevator carries through the endpoint and downward run")

 local blockedLift,blockedShaft=world()
 local stoppedLift=asset(blockedLift,"stopped_lift",Vector3.zero,Vector3.new(20,1,20),{{0,0,0},{0,10,0}},8)
 asset(blockedLift,"ceiling",Vector3.new(0,9,0),Vector3.new(25,1,25))
 local trapped=fixtureTank(Vector3.new(0,1,0),"Boomer")
 local ceilingBlocks=simulate(blockedLift,blockedShaft,{trapped},100)
 check(ceilingBlocks>0 and trapped.position.Y<=4.03 and stoppedLift:GetPivot().Position.Y<=3.03,"elevator stops before carrying a tank through a ceiling")

 local turntable,corner=world()
 local rotating=asset(turntable,"turning",Vector3.zero,Vector3.new(30,1,30),{{0,0,0},{0,0,-4},{4,0,-4}},5,0,nil,true)
 local turning=fixtureTank(Vector3.new(6,1,0),"Boomer")
 simulate(turntable,corner,{turning},100)
 local center=rotating:GetPivot().Position
 check(math.abs((turning.position-center).Magnitude-math.sqrt(37))<.1 and turning.position.Z>center.Z+1,"facing changes rotate riders around the platform without throwing them off")

 local sweep,ground=world()
 local wall=asset(sweep,"wall",Vector3.new(-8,0,0),Vector3.new(.5,8,30),{{0,0,0},{35,0,0}},60)
 local tank=fixtureTank(Vector3.new(0,0,0),"Boomer")
 simulate(sweep,ground,{tank},10)
 check(tank.position.X>6 and tank.position.X>wall:GetPivot().Position.X+4,"thin fast wall sweeps a stationary tank without tunneling")
 local opposing=Input.neutral();opposing.throttle=1;tank.yaw=math.pi/2
 simulate(sweep,ground,{tank},5,{opposing})
 check(tank.position.X>=wall:GetPivot().Position.X+4,"a tank driving into the moving wall cannot pass through")

 local function pushOf(thickness)
  local weighted,field=world()
  asset(weighted,"weighted",Vector3.new(-6-thickness/2,0,0),Vector3.new(thickness,8,12),{{0,0,0},{30,0,0}},30)
  local state=fixtureTank(Vector3.zero,"Boomer")
  simulate(weighted,field,{state},8)
  return Motion.ensure(state).X
 end
 local light,heavy=pushOf(.3),pushOf(8)
 check(light>0 and heavy>light+.5 and heavy<90,"heavier collision geometry gives a stronger but bounded push")

 local escape,escapeGround=world()
 asset(escape,"open_rotor",Vector3.new(0,5.1,0),Vector3.new(6,1,18),nil,nil,nil,nil,nil,{axis={1,0,0},speed=180,pause=0})
 local free=fixtureTank(Vector3.new(0,0,13.5),"Boomer")
 simulate(escape,escapeGround,{free},70)
 check(free.position.Z>13.6 and Motion.ensure(free).Magnitude<90,"a tank near the rotating asset's edge is pushed clear when it has an escape route")

 local lane,field=world()
 local pusher=asset(lane,"pusher",Vector3.new(-8,0,0),Vector3.new(.5,8,30),{{0,0,0},{40,0,0}},20)
 local first=fixtureTank(Vector3.zero,"Boomer")
 local second=fixtureTank(Vector3.new(12,0,0),"Rattler")
 local stop=Contacts.box("stationary",Vector3.new(23,0,0),.5,20,0,10)
 local rejected=simulate(lane,field,{first,second},85,nil,stop)
 check(first.position.X>0 and first.position.X<second.position.X and second.position.X>12 and second.position.X<=18.55,string.format("pushing a tank chain transmits contacts and respects stationary cover: %.3f %.3f wall %.3f rejected %d",first.position.X,second.position.X,pusher:GetPivot().Position.X,rejected))
 check(rejected>0 and pusher:GetPivot().Position.X<first.position.X-3.9,"an unresolved squeeze blocks the motion path")

 local jam,jamGround=world()
 local rotor=asset(jam,"rotor",Vector3.new(0,5.1,0),Vector3.new(6,1,18),nil,nil,nil,nil,nil,{axis={1,0,0},speed=180,pause=0})
 local wedged=fixtureTank(Vector3.zero,"Boomer")
 local jamWall=Contacts.box("jam_wall",Vector3.new(-6,0,0),.5,20,0,10)
 local peak,rejections=0,0
 for _=1,120 do
  rejections+=simulate(jam,jamGround,{wedged},1,{opposing},jamWall)
  peak=math.max(peak,Motion.ensure(wedged).Magnitude)
 end
 check(rejections>0 and peak<120,"squeezing a tank under a rotating item blocks the rotor without a launch")

 -- Exercise the rollback even when the contact solver reports no overlap.
 local pose=rotor:GetPivot()
 local beforePosition=wedged.position
 local solve=Contacts.solve
 Contacts.solve=function(bodies,statics,step,stats,advance,objects)
  if advance then
   advance(objects,step)
   bodies[1].kinematicAffected=true
   Motion.setVelocity(bodies[1].state,Vector3.new(1900,0,0))
   return true
  end
 end
 local accepted=jam:solveContacts({Contacts.body("wedged",wedged,Components.get(wedged).Chassis)},jam:obstacles(),dt)
 Contacts.solve=solve
 check(accepted and (rotor:GetPivot().LookVector-pose.LookVector).Magnitude>.001
  and (wedged.position-beforePosition).Magnitude<.001 and math.abs(Motion.ensure(wedged).X-90)<.01,
  "a clear 1900 studs/sec release is limited without stopping the rotor")

 local bridge,ravine=world()
 asset(bridge,"bridge",Vector3.zero,Vector3.new(12,8,28))
 asset(bridge,"sweeper",Vector3.new(-11,8,0),Vector3.new(.5,7,20),{{0,0,0},{24,0,0}},12)
 local victim=fixtureTank(Vector3.new(0,8,0),"Rattler")
 simulate(bridge,ravine,{victim},80)
 check(victim.position.X>6 and victim.position.Y<7.5,"a side impact pushes a tank beyond the ledge and gravity takes over")

 local imported,arena=world()
 local faces={{{-.5,.5,-.5},{-.5,.5,.5},{.5,.5,-.5}},{{.5,.5,-.5},{-.5,.5,.5},{.5,.5,.5}}}
 local _,record=asset(imported,"explicit_deck",Vector3.zero,Vector3.new(24,2,24),{{0,0,0},{30,0,0}},9,0,
  {fit="faces",faces=faces,sourceSize={24,2,24},solid=true,destructible=false,hp=100,fractions=Vector3.new(1,1,1)})
 local glbRider=fixtureTank(Vector3.new(0,2,0),"Boomer")
 simulate(imported,arena,{glbRider},60)
 check(record.bodies[1].polygon and math.abs(glbRider.position.X-9)<.025,"imported collision triangles provide moving support")
 local customWall,customGround=world()
 local _,custom=asset(customWall,"explicit_wall",Vector3.new(-10,0,0),Vector3.new(3,8,24),{{0,0,0},{24,0,0}},20,0,
  {fit="faces",faces=faces,sourceSize={3,8,24},solid=true,destructible=false,hp=100,fractions=Vector3.new(1,1,1)})
 local customVictim=fixtureTank(Vector3.zero,"Rattler")
 simulate(customWall,customGround,{customVictim},40)
 check(custom.bodies[1].polygon and customVictim.position.X>5,"custom GLB face prisms push through swept polygon contact")
end
do
 local registry=Objects.new()
 local native=model();native.Parent={}
 local pivot=CFrame.new()
 function native:GetPivot() return pivot end
 function native:PivotTo(value) pivot=value end
 registry:add(native,{id="spinning",position=Vector3.zero,rotation=Vector3.zero,spin={axis={1,0,1},speed=180,pause=2}})
 registry:stepMotion(1)
 check(pivot.UpVector.Y<-.99,"an asset can rotate around a combined axis without a motion path")
 check(math.abs(pivot:PointToWorldSpace(Vector3.new(0,10,0)).Y-10)<.001,"rotation preserves the asset center")
 registry:stepMotion(1)
 check(pivot.UpVector.Y>.99,"the asset returns to its initial orientation after one full turn")
 registry:stepMotion(1)
 check(pivot.UpVector.Y>.99,"the asset holds during the configured pause")
 registry:stepMotion(1)
 registry:stepMotion(.5)
 check(math.abs(pivot.UpVector.Y)<.01,"the asset resumes rotation after the pause")
end
do
 local Motion=require(Shared.WorldMotion)
 local registry=Objects.new()
 local native=model();native.Parent={}
 local pivot=CFrame.new()
 function native:GetPivot() return pivot end
 function native:PivotTo(value) pivot=value end
 local spec={axis={1,0,0},speed=90,pause=1,swing=90}
 local swing=Motion.compileSpin(spec,CFrame.new())
 for time,angle in {[0.5]=45,[1.5]=90,[2.5]=45,[3.5]=0,[4.5]=45} do
  check(math.abs(Motion.spinAngle(swing,time)-math.rad(angle))<1e-6,"swing preview samples outbound, both pauses, return and repeat")
 end
 registry:add(native,{id="swinging",position=Vector3.zero,rotation=Vector3.zero,spin=spec})
 registry:stepMotion(1);registry:stepMotion(1)
 check(math.abs(pivot.UpVector.Y)<1e-6,"swing pauses at the configured angle")
 registry:stepMotion(.5)
 check(math.abs(pivot.UpVector.Y-math.sqrt(.5))<1e-6,"reverse-only swing updates the runtime pose")
 registry:stepMotion(.5);registry:stepMotion(1)
 check(pivot.UpVector.Y>.9999,"swing returns and pauses at the starting orientation")
 registry:stepMotion(1)
 check(math.abs(pivot.UpVector.Y)<1e-6,"swing repeats")
end
do
 local Motion=require(Shared.WorldMotion)
 local axle=Vector3.new(1,0,0)
 local authored=CFrame.Angles(0,math.pi/3,0)
 local localSpin=Motion.compileSpin({axis={1,0,0},speed=30,pause=0,space="local"},authored)
 local worldSpin=Motion.compileSpin({axis={1,0,0},speed=30,pause=0},authored)
 local turned=axle
 turned=authored:PointToWorldSpace(turned)
 local courseYaw=.4
 local expected=CFrame.Angles(0,courseYaw,0):PointToWorldSpace(turned)
 check((Motion.orientation(courseYaw,localSpin,.8):PointToWorldSpace(turned)-expected).Magnitude<1e-5,
  "local spin preserves the axle after authored rotation and path yaw")
 check((Motion.orientation(0,worldSpin,.8):PointToWorldSpace(axle)-axle).Magnitude<1e-5,
  "legacy spins retain world-axis rotation")
end
do
 local Audio=require(Shared.WorldSound)
 check(Audio.playbackAction("Occupied","Repeat",true,2.9,3,false)=="Idle" and
  Audio.playbackAction("Occupied","Repeat",true,3,3,false)=="Repeat" and
  Audio.playbackAction("Occupied","Repeat",false,4,3,false)=="Idle","repeat scheduling honors interval and active state")
 check(Audio.playbackAction("Always","Once",true,1,0,false)=="Once" and
  Audio.playbackAction("Always","Once",true,2,0,true)=="Idle","ambient once plays just once per listener")
 check(Audio.accepts({filter="Moving"},nil,"block","mover",true,true) and
  not Audio.accepts({filter="Moving"},nil,"block","mover",true,false) and
  not Audio.accepts({filter="Both"},"mover","block","mover",true,true),"moving-only excludes static objects and attachments exclude the parent")
 local Attachment=require(Shared.AssetAttachment)
 local Blocks=require("WorldSoundBlocks")
 local oldIndex=mt.__index
 mt.__index=function(frame,key)
  if key=="PointToObjectSpace" then return function(self,p)
   local delta=p-self.Position
   return Vector3.new(self.RightVector:Dot(delta),self.UpVector:Dot(delta),-self.LookVector:Dot(delta))
  end end
  if key=="Lerp" then return function(self,other,t)
   local p=self.Position+(other.Position-self.Position)*t
   return CFrame.fromMatrix(p,self.RightVector,self.UpVector,self.LookVector*-1)
  end end
  if key=="ToObjectSpace" then return function(self,other)
   local function localVector(p)
    return Vector3.new(self.RightVector:Dot(p),self.UpVector:Dot(p),-self.LookVector:Dot(p))
   end
   return CFrame.fromMatrix(localVector(other.Position-self.Position),localVector(other.RightVector),localVector(other.UpVector),localVector(other.LookVector)*-1)
  end end
  return oldIndex(frame,key)
 end
 do
  local collider=require(Shared.VehicleContacts)
  local runtime=require("AssetContactRuntime")
  local objects=Objects.new()
  local mover=model()
  local origin=Vector3.new(-8,0,0)
  local pivot=CFrame.new(origin)
  mover.Parent={};mover.mesh.Parent=mover
  function mover.mesh:SetAttribute() end
  function mover:GetBoundingBox() return CFrame.new(origin+Vector3.new(0,3,0)),Vector3.new(.5,6,8) end
  function mover:GetPivot() return pivot end
  function mover:PivotTo(value) pivot=value end
  objects:add(mover,{id="impactWall",position=origin,rotation=Vector3.zero,
   interaction={solid=true,destructible=false,hp=100,fractions=Vector3.new(1,1,1)},
   motion={points={{0,0,0},{20,0,0}},speed=30,pause=0,enabled=true,face=false},
   contactEffects={damage="Impact",impactSpeed=2,amount=10}})
  objects:stepMotion(0)
  local state={position=Vector3.zero,yaw=0,health=100,maxHealth=100}
  local chassis={Radius=1,HitboxHeight=.5,Hitbox=Vector3.new(2,1,2)}
  local maximum,entries=0,0
  local motionStats={accumulate=true,movingPoseUpdates=0,terrainSampleQueries=0}
  for i=1,32 do
   objects.contactRuntime:begin()
   local body=collider.body("stationary",state,chassis)
   body.observeContact=runtime.observe
   objects:solveContacts({body},objects:obstacles(),1/60,nil,function()end,motionStats)
   objects.contactRuntime:step(body,"alpha",i/60,1/60,function(_,hit,began,damage)
    maximum=math.max(maximum,hit.speed)
    if began and damage>0 then entries+=1 end
   end)
  end
  check(maximum>20 and entries==1,"authored moving collision reports relative speed once despite solver iterations")
  check(motionStats.movingPoseUpdates>0,"optional diagnostics count moving world-object pose updates")
  local swinging=Objects.new()
  local blade=model()
  local bladePivot=CFrame.new(Vector3.zero)
  blade.Parent={};blade.mesh.Parent=blade
  function blade:GetBoundingBox() return CFrame.new(Vector3.new(0,.5,0)),Vector3.new(20,1,.5) end
  function blade:GetPivot() return bladePivot end
  function blade:PivotTo(value) bladePivot=value end
  swinging:add(blade,{id="swingBlade",position=Vector3.zero,rotation=Vector3.zero,
   spin={axis={0,1,0},speed=90,pause=0,swing=45},
   contactEffects={damage="Impact",impactSpeed=1,amount=10,force="None"}})
  swinging:stepMotion(0)
  local location=Vector3.new(8,0,-2.5)
  local stationary={position=location,yaw=0,health=100,maxHealth=100}
  local strikes=0
  for i=1,90 do
   swinging.contactRuntime:begin()
   local body=collider.body("swingTarget",stationary,chassis)
   swinging:solveContacts({body},swinging:obstacles(),1/60)
   swinging.contactRuntime:step(body,"alpha",i/60,1/60,function(_,_,began,damage)
    if began and damage>0 then strikes+=1 end
   end)
  end
  check(strikes>=2 and (stationary.position-location).Magnitude<1e-6,
   "an oscillating trigger strikes on both legs without moving a stationary tank")

 end
 local function soundConfig(activation,filter)
  local config=table.clone(Audio.Default)
  config.effect="bell";config.activation=activation;config.filter=filter
  config.playback="Once";config.cooldown=.5
  return config
 end
 local function volume(registry,id,config,link,x,z)
  local pivot=CFrame.new(x or 0,0,z or 0)*CFrame.Angles(0,math.rad(20),0)
  local part=Instance.new("Part");part.CFrame=pivot;part.Size=Vector3.new(.15,6,8);part.Destroying=signal()
  function part:AddTag(tag) self.tag=tag end
  local trigger={Parent={}}
  function trigger:GetPivot() return pivot end
  function trigger:PivotTo(frame) pivot=frame;part.CFrame=frame end
  function trigger:FindFirstChildWhichIsA() return part end
  registry:add(trigger,{id=id,position=Vector3.zero,rotation=Vector3.zero,template=if config.trail then Audio.PaintAsset else Audio.Asset,sound=config,attachment=link})
  return part,trigger
 end
 local function setupSounds()
  local registry=Objects.new()
  registry.sounds=Blocks.new(registry.placements)
  registry.sounds.ids.bell="123"
  return registry
 end
 local function tank(id,from,to)
  return {id=id,halfX=1,halfZ=1,bottom=-1,top=1,state={health=100,position=Vector3.new(to,0,0),motionStepStart=Vector3.new(from,0,0),yaw=.2}}
 end
 local soundWorld=setupSounds()
 do
  local trailWorld=setupSounds()
  local cfg=soundConfig("Occupied","Tanks")
  cfg.cooldown=0;cfg.trail={{0,0,0},{1,0,0},{100,0,0}}
  for i=1,200 do table.insert(cfg.trail,{i+1000,0,i+1000}) end
  local getService=game.GetService
  game.GetService=function(self,name)
   if name=="HttpService" then return {JSONEncode=function(_,trail) assert(trail==cfg.trail);return "trail JSON" end} end
   return getService(self,name)
  end
  local painted=volume(trailWorld,"painted",cfg)
  game.GetService=getService
  check(painted:GetAttribute("Sfx_HasTrail")==true,"painted audio publishes its trail to clients")
  local start,far=Vector3.zero,Vector3.new(250,0,100)
  check(Audio.nearestTrailOffset({start,far},Vector3.new(248,4,100))==far,"audio near the far end uses the nearby stamp rather than the anchor")
  local pair={start,Vector3.new(8,0,0)}
  local left=Audio.nearestTrailOffset(pair,Vector3.new(3.9,0,0),12)
  local right=Audio.nearestTrailOffset(pair,Vector3.new(4.1,0,0),12)
  check(left.X<4 and right.X>4 and right.X-left.X<.5,"audio location blends between neighboring stamps instead of switching sides")
  local function at(x)
   local body=tank("paint-test",0,0)
   local p=painted.CFrame:PointToWorldSpace(Vector3.new(x,0,0))
   body.state.position=p;body.state.motionStepStart=p
   return body
  end
  trailWorld.sounds:step({at(0)},.1,{})
  check(painted:GetAttribute("Sfx_TankOccupants")=="\npaint-test\n","painted audio identifies the tank inside it for centered playback")
  trailWorld.sounds:step({at(.15)},.1,{})
  check(painted:GetAttribute("Sfx_Pulse")==1,"overlapping stamps share one trail activation")
  trailWorld.sounds:step({at(7)},.1,{})
  check(not painted:GetAttribute("Sfx_Active"),"an unpainted gap ends the occupancy")
  check(painted:GetAttribute("Sfx_TankOccupants")=="","leaving the painted section clears the tank listener")
  trailWorld.sounds:step({at(15)},.1,{})
  check(painted:GetAttribute("Sfx_Pulse")==2,"reentering a separated painted portion starts a new activation")
 end
 local entry=volume(soundWorld,"entry",soundConfig("Entry","Tanks"))
 local leave=volume(soundWorld,"exit",soundConfig("Exit","Tanks"))
 local occupied=volume(soundWorld,"occupied",soundConfig("Occupied","Tanks"))
 check(not entry.CanCollide and not entry.CanQuery and entry.Transparency==1 and #soundWorld:obstacles()==0,
  "runtime Sound Blocks are invisible and excluded from both collision and queries")
 soundWorld.sounds:step({tank("a",-20,20)},.05,{})
 check(entry:GetAttribute("Sfx_Pulse")==1 and leave:GetAttribute("Sfx_Pulse")==1 and occupied:GetAttribute("Sfx_Pulse")==1 and not occupied:GetAttribute("Sfx_Active"),
  "a high-speed crossing pulses every contact mode without claiming end-of-step occupancy")
 soundWorld.sounds:step({tank("a",-20,1),tank("b",-20,0)},.05,{})
 check(entry:GetAttribute("Sfx_Pulse")==1 and occupied:GetAttribute("Sfx_Active")~=true,
  "footprint overlap works outside the block center; entry cooldown is global and occupancy is shared")
 soundWorld.sounds:step({tank("a",1,20),tank("b",0,0)},.6,{})
 check(occupied:GetAttribute("Sfx_Active")~=true and occupied:GetAttribute("Sfx_Pulse")==1,"a cooldown-suppressed occupancy does not restart without a new entry")
 soundWorld.sounds:step({tank("b",0,20)},.1,{})
 check(occupied:GetAttribute("Sfx_Active")~=true,"last departure clears occupancy")
 soundWorld.sounds:step({tank("a",20,0)},.6,{})
 check(entry:GetAttribute("Sfx_Pulse")==2 and occupied:GetAttribute("Sfx_Pulse")==2,"the next activation after cooldown plays normally")
 soundWorld.sounds:step({tank("a",0,0),tank("b",20,0)},.1,{})
 soundWorld.sounds:step({tank("b",0,0)},.1,{})
 check(occupied:GetAttribute("Sfx_Active")==true and occupied:GetAttribute("Sfx_Pulse")==2,"one subject leaving preserves aggregate occupancy")
 entry.Destroying:Fire()
 soundWorld:reset()
 check(occupied:GetAttribute("Sfx_Pulse")==0 and not occupied:GetAttribute("Sfx_Active"),"removal and reset release playback state")
 local movingWorld=setupSounds()
 local ferry=model();local origin=CFrame.new();ferry.Parent={}
 function ferry:GetPivot()return origin end
 function ferry:PivotTo(frame)origin=frame end
 local route={points={{0,0,0},{15,0,0}},speed=15,pause=0,enabled=true}
 movingWorld:add(ferry,{id="ferry",position=Vector3.zero,rotation=Vector3.zero,motion=route,
  spin={axis={0,1,0},speed=45,pause=0,swing=30},interaction={solid=true,destructible=false,hp=10,fractions=Vector3.new(1,1,1)}})
 local link={parent="ferry",position={0,0,0},rotation={0,0,0}}
 local cfg=soundConfig("Entry","Both")
 local attached,sensor=volume(movingWorld,"attached",cfg,link)
 movingWorld:stepMotion(.1);movingWorld.sounds:step({},.1,movingWorld.moving)
 check(math.abs(sensor:GetPivot().Position.X-1.5)<.001 and math.abs(sensor:GetPivot().LookVector.X)>0,
  "an attached trigger inherits the model's accepted translation and swing")
 check(attached:GetAttribute("Sfx_Pulse")==0,"a trigger ignores its own moving parent")
 local accepted=sensor:GetPivot()
 movingWorld:prepareMotion(.1);movingWorld:advanceMotion(.1);movingWorld:finishMotion(false)
 movingWorld.sounds:step({},.1,movingWorld.moving)
 check((sensor:GetPivot().Position-accepted.Position).Magnitude<1e-7,"a blocked parent does not advance its attached trigger")
 ferry.Parent=nil
 movingWorld.sounds:step({},.1,movingWorld.moving)
 check((sensor:GetPivot().Position-accepted.Position).Magnitude<1e-7,"removing a parent preserves its child's last accepted pose")
 local direct=setupSounds()
 local filter=soundConfig("Entry","Specific");filter.targets={"moving"};filter.origin="Trigger"
 local targetOnly=volume(direct,"targetOnly",filter)
 local moving=model();local movePivot=CFrame.new(-30,0,0);moving.Parent={}
 function moving:GetPivot()return movePivot end
 function moving:PivotTo(frame)movePivot=frame end
 function moving:GetBoundingBox() return movePivot,Vector3.new(2,2,2) end
 direct:add(moving,{id="moving",position=Vector3.new(-30,0,0),rotation=Vector3.zero,motion={points={{0,0,0},{60,0,0}},speed=60,pause=0,enabled=true}})
 direct.sounds:step({tank("a",-20,20)},.1,direct.moving)
 check(targetOnly:GetAttribute("Sfx_Pulse")==0,"a persistent asset filter ignores tanks")
 direct:stepMotion(1);direct.sounds:step({},1,direct.moving)
 check(targetOnly:GetAttribute("Sfx_Pulse")==1,"relative sweep detects a selected moving asset crossing the entire trigger")
 for trigger in direct.sounds.entries do
  check(trigger.source.Value==moving.mesh,"trigger-owned playback uses the activating model's moving audio source")
 end
 local parent={id="mount",position={10,0,0},rotation={0,90,0}}
 local child={position={10,0,-2},rotation={0,90,0}}
 child.attachment=Attachment.relative(parent,child)
 parent.position={20,0,0}
 Attachment.apply(parent,child)
 check(math.abs(child.position[1]-20)<1e-6 and math.abs(child.position[3]+2)<1e-6,
  "local authored attachment round trips and follows translated parents")
 local State=require(Shared.WorldEditorState)
 parent.asset="Builtin/BW_crate";child.id="speaker";child.sound=soundConfig("Entry","Specific");child.sound.targets={parent.id}
 local draft=State.new({objects={parent,child},spawns={}})
 draft.selection[parent.id]=true;draft.selection[child.id]=true
 draft:duplicate()
 local newParent,newChild=draft.document.objects[3],draft.document.objects[4]
 check(newChild.attachment.parent==newParent.id and newChild.sound.targets[1]==newParent.id,"duplicate group remaps both link and trigger ID")
 draft.selection={[newParent.id]=true};draft:delete()
 check(newChild.attachment==nil and #newChild.sound.targets==0,"deleting the parent detaches the child and prunes trigger references")
 check(draft:undo() and draft:find(newChild.id).attachment.parent==newParent.id,"undo restores the attachment and trigger target")
 local populated=setupSounds()
 local close=volume(populated,"close",soundConfig("Entry","Tanks"))
 for n=1,260 do volume(populated,"distant_"..n,soundConfig("Entry","Tanks"),nil,(n%13)*48-288,96+math.floor(n/13)*40) end
 local tests=0;local overlap=Audio.overlap
 Audio.overlap=function(...) tests+=1;return overlap(...) end
 populated.sounds:step({tank("a",-20,20)},.05,{})
 Audio.overlap=overlap
 check(tests==1 and close:GetAttribute("Sfx_Pulse")==1,"spatial queries avoid narrow-phase checks on hundreds of distant triggers")
 local ground=setupSounds()
 local thump=volume(ground,"thump",soundConfig("Entry","Terrain"))
 local function height() return 0 end
 ground.sounds:step({tank("a",-20,20)},.1,{},nil)
 check(thump:GetAttribute("Sfx_Pulse")==0,"terrain-only filters ignore passing tanks")
 ground.sounds:step({},.1,{},height)
 ground.sounds:step({},.6,{},height)
 check(thump:GetAttribute("Sfx_Pulse")==1,"continuous ground contact plays only one thump")
 for block in ground.sounds.terrain do
  local resting=block.frame
  block.previous=resting;block.frame=CFrame.new(0,10,0)*resting
  ground.sounds:step({},.3,{},height)
  block.previous=block.frame;block.frame=resting
  ground.sounds:step({},.3,{},height)
 end
 check(thump:GetAttribute("Sfx_Pulse")==2,"lifting off and touching down re-arms the terrain trigger")
 local flat=CFrame.new(0,2,0)
 local half=Vector3.new(.5,.5,.5)
 local inside,passed=Audio.terrainOverlap(CFrame.new(-2,2,0),CFrame.new(2,2,0),half,function(point)
  return if math.abs(point.X)<.25 then 2 else 0
 end,false)
 check(not inside and passed,"sweeping over a narrow crest detects a momentary terrain hit")
 check(not Audio.terrainOverlap(flat,flat,half,height,false),"a trigger above the terrain stays off")
 local corner=CFrame.new(0,math.sqrt(2),0)*CFrame.Angles(0,0,math.pi/4)
 check(Audio.terrainOverlap(corner,corner,Vector3.one,height,false),"a rotated block triggers on corner-to-ground contact")
 do
  local globalBodies={{id="world:global:1"},{id="world:shared"}}
  local addedBodies={{id="world:shared"},{id="world:added:1"}}
  local visualBodies={{id="world:visual"}}
  local diagnostics=CollisionDiagnostics.collect({
   worldId="snowy_mountain",worldName="Snowy Mountain",worldRevision=7,
   gameId="koth",gameName="King of the Mountain",gameRevision=4,globalObjectCount=3,
   gameObjectAdditionIds={added=true},gameObjectOverrideIds={global=true},gameObjectExclusionIds={"removed"},
   resolvedObjectCount=4,markerCount=6,objectiveCount=2,
  },{
   {id="global",objectType="Building",assetId="asset.house",assetPath="Winter/house",assetSource="Winter"},
   {id="added",objectType="Platform",assetId="asset.platform",assetPath="Arena/platform",assetSource="Arena"},
   {id="visual",objectType="Prop",assetId="asset.visual",assetPath="Arena/visual",assetSource="Arena"},
   {id="terrain_shape",objectType="DrawnShape",shape={},terrainSettings={}},
  },{
   records={
    global={solid=true,destroyed=false,bodies=globalBodies},
    added={solid=true,destroyed=false,motion={},destructible=true,bodies=addedBodies},
    visual={solid=false,destroyed=false,bodies=visualBodies},
   },
   obstacles=function()
    return {globalBodies[1],globalBodies[2],addedBodies[1],addedBodies[2]}
   end,
  })
  check(diagnostics.liveCollisionBodies==4 and diagnostics.generatedBodies==5,
   "world collision report separates live solver bodies from non-solid generated geometry")
  check(diagnostics.uniqueBodyIds==4 and diagnostics.duplicateBodyIds==1
   and diagnostics.liveUniqueBodyIds==3 and diagnostics.liveDuplicateBodyIds==1,
   "world collision report identifies duplicate body IDs in generated and live records")
  check(diagnostics.solidBodies==4 and diagnostics.nonSolidBodies==1 and diagnostics.staticBodies==3
   and diagnostics.movingBodies==2 and diagnostics.destructibleBodies==2,
   "world collision report aggregates solid, motion, and destructibility body counts")
  check(diagnostics.terrainFollowingShapes==1 and diagnostics.terrainFollowingShapeBodies==0
   and diagnostics.generatedTerrainBodies==0 and diagnostics.paintGeometryBodies==0
   and diagnostics.objectiveVisualizationBodies==0 and diagnostics.gameplayMarkerBodies==0,
   "world collision report distinguishes terrain-following visuals from registered collision bodies")
  check(#diagnostics.topGroups>0 and diagnostics.topGroups[1].scope=="Global/game-override"
   and #diagnostics.topObjects==2 and diagnostics.topObjects[1].id=="added",
   "world collision report groups by source and ranks per-object body contributors")
  local lines=table.concat(CollisionDiagnostics.lines(diagnostics),"\n")
  check(string.find(lines,"world id=snowy_mountain",1,true)
   and string.find(lines,"game-additions=1",1,true)
   and string.find(lines,"gameplay-marker=0",1,true),
   "world collision report includes identity, composition, and visual-source counts")
  local manySpecs,manyRecords,manyBodies={},{},{}
  for index=1,14 do
   local id="fixture"..index
   local body={id="fixture-body"..index}
   table.insert(manySpecs,{id=id,objectType="Fixture"..index,assetId="fixture."..index,assetSource="Fixture"})
   manyRecords[id]={solid=true,bodies={body}}
   table.insert(manyBodies,body)
  end
  local printed={}
  local savedPrint=print
  print=function(line) table.insert(printed,line) end
  CollisionDiagnostics.report({},manySpecs,{records=manyRecords,obstacles=function() return manyBodies end})
  print=savedPrint
  local groupLines=0
  for _,line in printed do
   if string.find(line,"] group source=",1,true) then groupLines+=1 end
  end
  local reportLines=table.concat(printed,"\n")
  check(groupLines==12 and string.find(reportLines,"aggregate groups=14 showing=12 omitted=2",1,true),
   "world collision report bounds aggregate output and reports omitted groups")
 end
 mt.__index=oldIndex
end
CFrame.new=saveNew; CFrame.Angles=saveAngles; CFrame.lookAt=saveLookAt
print(string.format("Imported world object suite passed: %d assertions",checks))
