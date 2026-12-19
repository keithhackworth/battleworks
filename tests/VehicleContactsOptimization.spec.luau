local Contacts=require("VehicleContacts")
local Original=require("ContactsBaseline")
local Reference=require("ContactsBaselineStats")
local Motion=require("VehicleMotion")
local Diagnostics=require("PlaygroundDiagnostics")
local DT=1/60
local EPSILON=1e-7
local checks=0
local function check(ok,message) assert(ok,message);checks+=1 end
local function tank(id,x,z,vx,vz,yaw,omega,y)
 local state={position=Vector3.new(x,y or 0,z),yaw=yaw or 0}
 Motion.configure(state,10+id%3,20+id%5)
 Motion.setVelocity(state,Vector3.new(vx or 0,0,vz or 0))
 Motion.setYawVelocity(state,omega or 0)
 return Contacts.body(string.format("tank:%02d",id),state,{CollisionWidth=4,CollisionLength=6,HitboxHeight=1,Hitbox=Vector3.new(4,2,6)})
end
local function box(id,x,z,hx,hz,yaw,y)
 return Contacts.box(id,Vector3.new(x,y or 0,z),hx,hz,-2,3,yaw)
end
local function plane(id,x,nx,nz)
 local p=box(id,0,0,1,1)
 p.plane={nx=nx,nz=nz,offset=x}
 return p
end
local function obstacleField()
 local statics={}
 for i=1,63 do
  statics[i]=box(string.format("static:%02d",i),(i%9)*27-110,math.floor((i-1)/9)*30-90,2+i%4,2+i%3,i*.07)
 end
 return statics
end
local scenarios={
 {"15 separated + 63",function()
  local bodies={}
  for i=1,15 do bodies[i]=tank(i,(i%5)*35-70,math.floor((i-1)/5)*35+135,8,-4,i*.1) end
  return bodies,obstacleField()
 end},
 {"15 clustered + 63",function()
  local bodies={}
  for i=1,15 do bodies[i]=tank(i,(i%5)*3.8,math.floor((i-1)/5)*5.5,3-i%6,i%7-3,i*.03) end
  return bodies,obstacleField()
 end},
 {"rapid near obstacles",function()
  local bodies,statics={},obstacleField()
  for i=1,15 do
   local obstacle=statics[i+10].state.position
   bodies[i]=tank(i,obstacle.X-13,obstacle.Z+3,600,25,i*.04,i%4)
  end
  return bodies,statics
 end},
 {"rotating corners",function()
  local bodies,statics={},obstacleField()
  for i=1,6 do
   bodies[i]=tank(i,i*13,3.2,25,-16,.55+i*.04,17+i)
   table.insert(statics,box("corner:"..i,i*13+3,-1,1.1,1.5,.3))
  end
  table.insert(statics,plane("wall:north",-1,0,1))
  return bodies,statics
 end},
 {"simultaneous contacts",function()
  return {tank(1,-5,0,100,0),tank(2,-.7,0,0,0),tank(3,3.5,0,-110,0),tank(4,0,5,4,-40)},
   {box("wall:right",5,1,1,8),box("wall:left",-8,-2,.5,8,.15),plane("wall:north",-3,0,1)}
 end},
 {"high-speed CCD chain",function()
  return {tank(1,-18,0,3000,0),tank(2,0,0,0,0)},
   {box("thin wall",15,0,.2,15),box("grazing corner",8,6,.3,.4,.27)}
 end},
 {"correction crosses bounds",function()
  return {tank(1,0,0,0,0)}, {plane("a:boundary",12,1,0),box("z:cover",16.5,0,2,3)}
 end},
 {"oblique polygon and grazing",function()
  return {tank(1,-11,4.9,700,0,.12,4),tank(2,-8,0,90,0,-.55),tank(3,0,0,0,0,0,0,8)},
   {assert(Contacts.polygon("oblique", {Vector3.new(-1,0,-4),Vector3.new(2,0,0),Vector3.new(-.5,0,4)},-1,3)),
    box("grazing",3,5,1,1,.15)}
 end},
}
local function near(a,b) return math.abs(a-b)<=EPSILON end
do
 local function nearNorthBoundary()
  local wall=plane("boundary:n",0,0,1)
  local rotating=tank(1,0,3.0005,0,2.01,0,1)
  local distant=tank(2,40,30,15,0)
  distant.trackContacts=true
  return {rotating,distant},{wall}
 end
 local old,walls=nearNorthBoundary()
 Original.solve(old,walls,DT)
 check(old[2].state.motionContactLimited==1,"legacy north boundary sweep reproduces shared CCD time cut")
 local current,currentWalls=nearNorthBoundary()
 Contacts.solve(current,currentWalls,DT)
 check(current[2].state.motionDebugLostTime==0 and near(current[2].state.position.X,40+15*DT),"a rotating tank moving clear of a wall does not cut a distant tank's step")
 check(near(current[1].state.yaw,DT),"near miss keeps the full rotation")
 local corner=tank(1,0,3.015,0,0,0,1)
 corner.trackContacts=true
 Contacts.solve({corner},currentWalls,DT)
 check(corner.state.motionDebugContact=="boundary:n","rotation alone still produces a boundary collision")
 check(corner.state.motionDebugLostTime==0 and Reference.penetration(corner,currentWalls[1])<=Contacts.Skin,"rotating corner resolves without cutting the step")
end
local function compare(a,b,name)
 for i,body in a do
  local s,t=body.state,b[i].state
  check((s.position-t.position).Magnitude<=EPSILON,name.." position")
  check((s.linearVelocity-t.linearVelocity).Magnitude<=EPSILON,name.." linear velocity")
  check((s.angularVelocity-t.angularVelocity).Magnitude<=EPSILON,name.." angular velocity")
  check(near(s.yaw,t.yaw) and near(s.motionYawTravel or 0,t.motionYawTravel or 0),name.." yaw and travel")
  check(near(s.motionForwardTravel or 0,t.motionForwardTravel or 0),name.." forward travel")
  check(((s.motionCorrection or Vector3.zero)-(t.motionCorrection or Vector3.zero)).Magnitude<=EPSILON,name.." positional correction")
  check(s.motionContactLimited==t.motionContactLimited,name.." event cap")
 end
end
local function penetration(bodies,statics)
 local depth=0
 for i,a in bodies do
  for j=i+1,#bodies do depth=math.max(depth,Reference.penetration(a,bodies[j])) end
  for _,b in statics do depth=math.max(depth,Reference.penetration(a,b)) end
 end
 return depth
end
local function measure(make,solver)
 local samples={}
 for i=1,85 do
  local bodies,statics=make()
  local start=os.clock()
  solver.solve(bodies,statics,DT)
  local elapsed=os.clock()-start
  if i>5 then table.insert(samples,elapsed*1000) end
 end
 table.sort(samples)
 local sum=0; for _,sample in samples do sum+=sample end
 return sum/#samples,samples[math.ceil(#samples*.95)],samples[#samples]
end
for _,scenario in scenarios do
 local name,make=scenario[1],scenario[2]
 local a,x=make();local b,y=make()
 local old,new={},{}
 Reference.solve(a,x,DT,old);Contacts.solve(b,y,DT,new)
 compare(a,b,name)
 check(near(penetration(a,x),penetration(b,y)),name.." residual penetration")
 check(old.contacts==new.contacts,name.." contact counts")
 check(new.correctionPasses<=old.correctionPasses,name.." bounded correction passes")
 if name=="15 separated + 63" then
  check(new.candidateChecks+new.pairVisits<old.pairVisits/2,"separated field avoids most pair checks")
 elseif name=="correction crosses bounds" then
  check(new.correctionRebuilds>0,"a correction beyond the reserved bound rebuilds the static list within its pass")
 elseif name=="high-speed CCD chain" then
  check(new.rebuilds>#b,"impact transfer expands a subsequent sweep")
  check(b[2].state.position.X<13,"transferred high-speed motion cannot tunnel through the wall")
 end
 if benchmarkContacts then
  local oldMean,oldP95,oldMax=measure(make,Original)
  local newMean,newP95,newMax=measure(make,Contacts)
  print(string.format("CONTACT BENCH | %s | ms mean/p95/max %.3f/%.3f/%.3f -> %.3f/%.3f/%.3f | pairs %d -> %d (%d build + %d visit) | narrow %d -> %d | points %d -> %d | correction passes %d -> %d | SAT axis tables %d -> 0",
   name,oldMean,oldP95,oldMax,newMean,newP95,newMax,old.pairVisits,new.candidateChecks+new.pairVisits,new.candidateChecks,new.pairVisits,
   old.narrowTests,new.narrowTests,old.contacts,new.contacts,old.correctionPasses,new.correctionPasses,old.boxSatTests*5))
 end
 for _=1,4 do
  Original.solve(a,x,DT);Contacts.solve(b,y,DT)
  if name=="simultaneous contacts" then
   -- Later steps rotate against the north plane. The old estimate and
   -- the corrected time of impact can order those contacts differently.
   for _,body in b do
    check(Reference.penetration(body,y[2])<=Contacts.Skin,name.." repeated step stays inside north boundary")
   end
  else
   compare(a,b,name.." repeated step")
  end
 end
end
-- Local deterministic LCG. The fixtures interleave the IDs to exercise the
-- original tank/static ordering and vary starting penetration, yaw, and speed.
local seed=437
local function random()
 seed=(seed*48271)%2147483647
 return seed/2147483647
end
for _=1,28 do
 local a,b,x,y={},{},{},{}
 for i=1,5 do
  local px,pz,vx,vz,yaw,w=random()*24-12,random()*24-12,random()*1800-900,random()*1800-900,random()*7,random()*24-12
  a[i]=tank(i,px,pz,vx,vz,yaw,w);b[i]=tank(i,px,pz,vx,vz,yaw,w)
 end
 for i=1,10 do
  local px,pz,hx,hz,yaw=random()*36-18,random()*36-18,random()*4+.25,random()*4+.25,random()*7
  x[i]=box("fixture:"..i,px,pz,hx,hz,yaw);y[i]=box("fixture:"..i,px,pz,hx,hz,yaw)
 end
 Original.solve(a,x,DT);Contacts.solve(b,y,DT)
 compare(a,b,"seeded contact scene")
 check(near(penetration(a,x),penetration(b,y)),"seeded residual penetration")
end
do
 local stats={}
 local bodies={tank(1,0,0,0,0),tank(2,2,0,0,0)}
 local statics={box("nearby",0,0,2,2)}
 Contacts.solve(bodies,statics,DT,stats)
 check(stats.spatialQueries==stats.rebuilds and stats.spatialQueries>0,"broadphase query rebuilds are counted")
 check(stats.candidateCandidates>0 and stats.faceEvaluations>0,"returned candidates and SAT axes are counted")
 check(stats.vehiclePairVisits>0,"vehicle-to-vehicle pair evaluations are counted")
end
do
 local stats={accumulate=true}
 local statics=Contacts.obstacles(nil,Vector2.new(100,100),nil,stats)
 local bodies={tank(1,0,0,0,0),tank(2,2,0,0,0)}
 Contacts.solve(bodies,statics,DT,stats)
 local diagnostics=Diagnostics.new(5,0)
 local details=diagnostics:newDetails()
 diagnostics:addContactStats(details,stats)
 check(stats.rebuilds>0,"contact instrumentation exercises candidate-list rebuilds")
 check(details.candidateListRebuilds==stats.rebuilds,"candidate-list rebuilds merge into the initialized detail counter")
 check(details.obstacleCacheBuilds==stats.obstacleCacheBuilds,"obstacle-cache metrics merge from the initialized contact counters")
 diagnostics.enabled=false
 local disabledDetails=diagnostics:newDetails()
 diagnostics:addContactStats(disabledDetails,stats)
 check(disabledDetails.candidateListRebuilds==stats.rebuilds,"contact metrics remain safe when Studio diagnostics are disabled")
 diagnostics:addContactStats(nil,nil)
end
do
 local Objects=require("WorldObjects")
 local Geometry=require("WorldObjectGeometry")
 local function register(record,body)
  local p=body.state.position
  local geometry=Geometry.from({p.X,p.Y-2,p.Z},{0,math.deg(body.state.yaw),0},{body.halfX*2,4,body.halfZ*2},1)
  body.surface=geometry
  table.insert(record.geometries,geometry)
  table.insert(record.bodies,body)
 end
 local function fixture(statics)
  local world=Objects.new()
  local extras={}
  for i,body in statics do
   if body.plane then
    table.insert(extras,body)
   else
    local record={solid=true,proxy={Parent=true},geometries={},bodies={}}
    world.records[i]=record
    register(record,body)
   end
  end
  world:buildSpatialIndex()
  return world,extras
 end
 for _,scenario in scenarios do
  local name,make=scenario[1],scenario[2]
  local a,x=make();local b,y=make()
  fixture(x)
  local world,extras=fixture(y)
  local baseline,measured={},{}
  Contacts.solve(a,x,DT,baseline)
  Contacts.solve(b,extras,DT,measured,nil,nil,world)
  compare(a,b,"indexed "..name)
  check(baseline.contacts==measured.contacts,"indexed contact count "..name)
  if name=="correction crosses bounds" then
   check(measured.correctionRebuilds>0,"candidate refresh after correction also queries the authored index")
  end
 end

 do
  local dense={}
  for i=1,160 do dense[i]=box(string.format("dense:%04d",i),i%16-8,math.floor(i/16)-5,.45,.45) end
  local wide=box("wide",0,0,140,1)
  table.insert(dense,wide)
  local world=fixture(dense)
  local localCandidates={}
  world:queryContacts(-25,25,-25,25,localCandidates)
  check(#localCandidates==#dense,"dense local queries retain every overlapping primitive exactly once")
  for _,edge in {-140,140} do
   local candidates={}
   world:queryContacts(edge-1,edge+1,-2,2,candidates)
   check(#candidates==1 and candidates[1]==wide,"a spanning collider is discoverable once at either end")
  end
 end
 local previous
 for _,total in {0,100,10000,50000} do
  local world=Objects.new()
  local statics={}
  -- Local geometry stays fixed. Distant primitives belong to repeated
  -- 100-piece assets with independent authored identities.
  for i=1,total do
   local group=math.floor((i-1)/100)
   local record=world.records[group]
   if not record then
    record={solid=true,proxy={Parent=true},geometries={},bodies={}}
    world.records[group]=record
   end
   local near=i<=8
   local x=if near then i*2-8 else 200+group*32+(i%10)*2
   local z=if near then 5 else -40+math.floor((i%100)/10)*2
   local body=box(string.format("world:group_%04d:%05d",group,i),x,z,1,.6)
   register(record,body)
   table.insert(statics,body)
  end
  world:buildSpatialIndex()
  local before,after={},{}
  local a={tank(1,-6,0,700,90,.4,4)}
  local b={tank(1,-6,0,700,90,.4,4)}
  Contacts.solve(a,statics,DT,before)
  Contacts.solve(b,{},DT,after,nil,nil,world)
  compare(a,b,"spatial scaling "..total)
  local supportStats={}
  local ground=world:footprintSupport(Vector3.new(0,2,5),.41,{ContactWidth=4,ContactLength=6},supportStats)
  if total>0 then
   check(ground~=nil,"the fixed-density local support remains present")
   if previous then
    check(after.indexCandidatesReturned==previous.contact and supportStats.worldObjectGeometryChecks==previous.support,
     "distant geometry adds no returned contacts or exact support checks")
   else previous={contact=after.indexCandidatesReturned,support=supportStats.worldObjectGeometryChecks} end
   check(after.primitiveBoundsTested<110 and supportStats.primitiveBoundsTested<110,"bounded local primitive work")
   check(after.objectBoundsTested<8 and after.indexNodesVisited<80
    and supportStats.objectBoundsTested<8 and supportStats.indexNodesVisited<80,"distant placements add only bounded tree traversal")
  end
  local maintenance={}
  world:drainSpatialStats(maintenance)
  check(maintenance.staticIndexBuilds==1,"one static build for the staged world")
  world:drainSpatialStats(maintenance)
  check(maintenance.staticIndexBuilds==1,"queries do not rebuild the static tree")
  print(string.format("SPATIAL SCALING | bodies=%d broadphase scans=%d->%d nodes=%d objects=%d | support checks=%d->%d nodes=%d objects=%d",
   total,before.candidateChecks,after.candidateChecks,after.indexNodesVisited,after.objectBoundsTested,
   total,supportStats.worldObjectGeometryChecks,supportStats.indexNodesVisited,supportStats.objectBoundsTested))
 end
end
print("Vehicle contact solver parity passed: "..checks.." assertions")
