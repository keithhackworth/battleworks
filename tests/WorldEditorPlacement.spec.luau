local Placement=require("WorldEditorPlacement")
local Snap=require("WorldEditorSnap")
local State=require("WorldEditorState")
local Heightfield=require("WorldHeightfield")

local function near(a,b,tolerance)
 assert(math.abs(a-b)<(tolerance or .001),tostring(a).." differs from "..tostring(b))
end

local function pivotPosition(entry,source)
 for _,connection in Placement.connections(Snap.box(entry)) do
  if (connection.localPoint-source).Magnitude<.001 then return connection.point end
 end
 error("Missing connection")
end

local base={position={0,0,0},rotation={0,0,0},bounds={4,2,10},scale=2,stretch={1,.5,1.5}}
local targetEntry=State.copy(base)
targetEntry.position={12,4,10}
targetEntry.rotation={15,35,5}
local box=Snap.box(targetEntry)
local face=box.position+box.back*(box.size.Z/2)
local target=assert(Placement.nearestTarget({box},face,.1))
near((target.point-face).Magnitude,0)
local lock=assert(Placement.lock(targetEntry,face+box.back*15))
near((lock.point-face).Magnitude,0)
local other=assert(Placement.lock(targetEntry,box.position-box.back*50))
near((other.point-(box.position-box.back*(box.size.Z/2))).Magnitude,0)
local first=Placement.pivot(State.copy(targetEntry),lock,face+Vector3.new(15,0,0))
local second=Placement.pivot(State.copy(targetEntry),lock,face+Vector3.new(0,0,15))
near((pivotPosition(first,lock.source)-face).Magnitude,0)
near((pivotPosition(second,lock.source)-face).Magnitude,0)
assert(first.rotation[2]~=second.rotation[2])
assert(not Placement.nearestTarget({box},Vector3.new(60,0,60),.1))

local world={width=200,depth=200}
local settings={alignment="Upright",spacing=0}
local start,finish=Vector3.new(-40,0,0),Vector3.new(59,0,0)
local line=Placement.line(base,start,finish,world,settings,512)
assert(#line==3)
near(line[1].position[1],-25)
near(line[2].position[1]-line[1].position[1],30)
near(line[3].position[1],35)
near(line[1].rotation[2],90)
assert(base.rotation[2]==0 and line[3].stretch[3]==1.5)
settings.spacing=4
line=Placement.line(base,start,finish,world,settings,512)
near(line[2].position[1]-line[1].position[1],34)
local capped,problem=Placement.line(base,start,finish,world,settings,1)
assert(#capped==1 and problem)

local terrain=Heightfield.new(world.width,world.depth)
world.terrain=terrain
for z=0,terrain.rows do
 for x=0,terrain.columns do terrain.heights[Heightfield.index(terrain,x,z)]=x*Heightfield.Unit end
end
settings.alignment="Slope"
line=Placement.line(base,start,finish,world,settings,512)
assert(#line>1 and line[2].position[2]>line[1].position[2])
local fitted=Snap.box(line[1])
local bottomCenter=fitted.position-fitted.up*(fitted.size.Y/2)
near(bottomCenter.Y,Heightfield.sample(terrain,world.width,world.depth,line[1].position[1],line[1].position[3]))
assert(fitted.up.X<0)
print("Asset placement geometry, scaled snap points, locked rotation, contiguous line and terrain alignment passed")
