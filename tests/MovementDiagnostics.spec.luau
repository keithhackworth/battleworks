local Diagnostics=require("MovementDiagnostics")
local Contacts=require("VehicleContacts")
local Motion=require("VehicleMotion")
local WorldGeometry=require("WorldObjectGeometry")
local checks=0
local function check(value,message)
 assert(value,message)
 checks+=1
end
check(not Diagnostics.enabled(false,true),"diagnostics remain disabled outside Studio")
check(not Diagnostics.enabled(true,false),"diagnostics require explicit opt-in")
check(Diagnostics.enabled(true,true),"Studio diagnostics enable only with the opt-in attribute")

local state={position=Vector3.new(0,8,0),linearVelocity=Vector3.new(0,0,-12)}
Diagnostics.begin(state,"tank-1",true)
local diagnostic=state.movementDiagnostic
diagnostic.requestedMovement=Vector3.new(0,0,-2)
diagnostic.currentSupport={height=8,normal=Vector3.new(0,math.cos(math.rad(30)),-math.sin(math.rad(30))),slope=30,kind="Structure",asset="flume"}
diagnostic.proposedSupport={height=6,normal=Vector3.new(0,.5,-math.sqrt(.75)),slope=60,kind="Structure",asset="flume"}
Diagnostics.recordObstacle(state,{
 id="world:flume-section:14",assetPath="Coaster/Flume/straight-hill-end-fixed",
 placementId="flume-section",primitiveId=14,
},0,1,2,{stepClearanceFailed=true,pointY=9,clearance=7.5,maxStep=1.5})
local report=Diagnostics.finish(state,Vector3.new(0,8,0))
check(report~=nil and report.direction=="downhill","rejected travel is classified downhill relative to the current normal")
check(report.poweredRiseGuardRejected==false and report.stepClearanceFailed and report.obstacleContactBlocked,
 "the report retains each independent rejection cause")
check(state.movementDiagnostic==nil,"finishing clears transient diagnostic state")
local message=Diagnostics.format(report)
for _,field in {"requested=","velocity=","current-support height=8.000","proposed-support height=6.000",
 "powered-rise=false","step-clearance-1.5=failed","obstacle-contact=true","Coaster/Flume/straight-hill-end-fixed",
 "placement=flume-section","primitive=14","direction=downhill"} do
 check(string.find(message,field,1,true)~=nil,"formatted diagnostic includes "..field)
end
check(Diagnostics.shouldReport(state,report,1,1),"first diagnostic is emitted")
check(not Diagnostics.shouldReport(state,report,1.5,1),"identical diagnostics are throttled")
check(Diagnostics.shouldReport(state,report,2.1,1),"identical diagnostic emits after the throttle interval")

local disabled={position=Vector3.zero}
Diagnostics.begin(disabled,"tank-2",false)
check(disabled.movementDiagnostic==nil,"disabled diagnostics do not allocate per-step state")

local function contactFixture(enableDiagnostics)
 local state={position=Vector3.new(-5,0,0),yaw=0}
 Motion.configure(state,10,20)
 Motion.setVelocity(state,Vector3.new(600,0,0))
 local body=Contacts.body("tank:diagnostic",state,{
  CollisionWidth=4,CollisionLength=6,HitboxHeight=1,Hitbox=Vector3.new(4,2,6),
 })
 state.motionStepStart=state.position
 state.motionYawStart=state.yaw
 if enableDiagnostics then
  Diagnostics.begin(state,"tank-diagnostic",true)
  state.movementDiagnostic.requestedMovement=Vector3.new(10,0,0)
  state.movementDiagnostic.currentSupport={normal=Vector3.new(0,1,0)}
 end
 local wall=Contacts.box("world:flume-section:14",Vector3.zero,.5,10,-2,3)
 wall.surface=WorldGeometry.from({0,0,0},{0,0,0},{1,3,20},1)
 wall.assetPath="Coaster/Flume/straight-hill-end-fixed"
 wall.placementId="flume-section"
 wall.primitiveId=14
 return body,wall
end
local observed,observedWall=contactFixture(true)
local ordinary,ordinaryWall=contactFixture(false)
Contacts.solve({observed},{observedWall},1/60)
Contacts.solve({ordinary},{ordinaryWall},1/60)
check(observed.state.movementDiagnostic.obstacleContactBlocked,
 "a blocking obstacle impulse is attributed to the requested movement")
check(observed.state.movementDiagnostic.stepClearanceChecks[observedWall.id]~=nil,
 "the 1.5-stud clearance failure is captured for the contacted primitive")
check((observed.state.position-ordinary.state.position).Magnitude<=1e-7
 and (observed.state.linearVelocity-ordinary.state.linearVelocity).Magnitude<=1e-7,
 "diagnostic contact collection preserves solver position and velocity")
local contactReport=Diagnostics.finish(observed.state,observed.state.position)
check(contactReport and contactReport.stepClearanceFailed and contactReport.obstacleContactBlocked,
 "the final report identifies the step-clearance obstacle rejection")
print(string.format("Movement diagnostics regressions passed: %d assertions",checks))
