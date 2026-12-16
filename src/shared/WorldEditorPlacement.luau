local Geometry=require(script.Parent.WorldObjectGeometry)
local Heightfield=require(script.Parent.WorldHeightfield)
local Snap=require(script.Parent.WorldEditorSnap)

local Placement={modes={"Single","Repeat","Auto-Snap Repeat","Continuous Line"}}

local function dot(a,b)
 return a.X*b.X+a.Y*b.Y+a.Z*b.Z
end

local function flat(v)
 return Vector3.new(v.X,0,v.Z)
end

local function heading(v)
 return math.atan2(v.X,v.Z)
end

local function position(v)
 return {v.X,v.Y,v.Z}
end

local function basisVector(right,up,back,v)
 return right*v.X+up*v.Y+back*v.Z
end

function Placement.terrainPose(entry,point,world,alignment)
 entry.position=position(point)
 if alignment=="Level" then return entry end
 local height,dx,dz=Heightfield.sample(world.terrain,world.width,world.depth,point.X,point.Z,true)
 entry.position[2]=height
 if alignment=="Slope" and dx then
  local normal=Vector3.new(-dx,1,-dz).Unit
  local back=Vector3.new(0,dz,1).Unit
  local right=normal:Cross(back)
  local r,u,b=Geometry.axes(entry.rotation)
  entry.rotation=Geometry.rotation(basisVector(right,normal,back,r),basisVector(right,normal,back,u),basisVector(right,normal,back,b))
  -- The saved Y is the lowest corner. Place the center of the support face
  -- on the surface when orientation follows the slope.
  local box=Snap.box(entry)
  entry.position[2]+=box.up.Y*box.size.Y/2-box.extents.Y
 end
 return entry
end

function Placement.connections(box)
 local result={}
 local half=box.size/2
 for _,x in {0,-1,1} do
  for _,y in {0,-1,1} do
   for _,z in {0,-1,1} do
    if x==0 and y==0 and z==0 then continue end
    local offset=Vector3.new(x*half.X,y*half.Y,z*half.Z)
    table.insert(result,{point=box.position+basisVector(box.right,box.up,box.back,offset),
     localPoint=Vector3.new(x,y,z)})
   end
  end
 end
 return result
end

function Placement.nearestTarget(boxes,point,tolerance)
 local best,distance=nil,tolerance
 for _,box in boxes do
  for _,connection in Placement.connections(box) do
   local gap=(connection.point-point).Magnitude
   if gap<distance then
    best,distance={point=connection.point,outward=connection.point-box.position},gap
   end
  end
 end
 return best
end

function Placement.lock(entry,target,point)
 local box=Snap.box(entry)
 local outward=flat(target.outward)
 if outward.Magnitude<.001 then outward=flat(point-target.point) end
 if outward.Magnitude<.001 then outward=flat(box.back) end
 if outward.Magnitude<.001 then outward=Vector3.new(0,0,1) end
 outward=outward.Unit
 local best,score=nil,math.huge
 for _,choice in Placement.connections(box) do
  local offset=choice.point-box.position
  local reach=dot(offset,outward)
  local vertical=math.abs(choice.point.Y-target.point.Y)
  local perpendicular=(flat(offset)-outward*reach).Magnitude
  local cost=reach+vertical*.25+perpendicular*.5
  if reach<-.001 and cost<score then best,score=choice,cost end
 end
 if not best then return nil end
 return {point=target.point,source=best.localPoint,direction=outward}
end

function Placement.pivot(entry,lock,point)
 local box=Snap.box(entry)
 local half=box.size/2
 local source=Vector3.new(lock.source.X*half.X,lock.source.Y*half.Y,lock.source.Z*half.Z)
 local localOffset=basisVector(box.right,box.up,box.back,source)
 local from=flat(localOffset*-1)
 local to=flat(point-lock.point)
 if to.Magnitude<.001 then to=lock.direction end
 if from.Magnitude>.001 then
  local right,up,back=Geometry.axes({0,math.deg(heading(to)-heading(from)),0})
  entry.rotation=Geometry.rotation(basisVector(right,up,back,box.right),basisVector(right,up,back,box.up),basisVector(right,up,back,box.back))
  box=Snap.box(entry)
 end
 local offset=basisVector(box.right,box.up,box.back,source)
 entry.position=position(lock.point-offset-Vector3.new(0,box.extents.Y,0))
 return entry
end

-- The document position is the visual center in X/Z and the lowest Y.
-- Snap.box uses that same placement convention after scale and stretch.
local function projectedRadius(entry,direction)
 local box=Snap.box(entry)
 return (math.abs(dot(box.right,direction))*box.size.X
  +math.abs(dot(box.up,direction))*box.size.Y+math.abs(dot(box.back,direction))*box.size.Z)/2
end

-- The picked start and end bound the line's footprint along its heading.
-- Each piece keeps its authored dimensions and an unused tail is left empty.
function Placement.line(base,start,finish,world,settings,limit,snapped)
 local delta=flat(finish-start)
 local distance=delta.Magnitude
 if distance<.001 then return {} end
 local direction=delta/distance
 local yaw=math.deg(heading(direction))
 local bounds=Snap.bounds(base)
 if bounds[1]>bounds[3] then yaw-=90 end
 local function at(offset)
  local entry=table.clone(base)
  entry.rotation={base.rotation[1],yaw+base.rotation[2],base.rotation[3]}
  local point=start+direction*offset
  return Placement.terrainPose(entry,point,world,settings.alignment)
 end

 local entries={}
 local edge=0
 while edge<distance do
  local radius=projectedRadius(at(edge),direction)
  local center=edge+radius
  local entry=at(center)
  local fitted=projectedRadius(entry,direction)
  if math.abs(fitted-radius)>.001 then
   -- Fit the leading projected edge even where a terrain triangle changes
   -- the orientation. The box diagonal bounds the required search.
   local low,high=edge,edge+Vector3.new(table.unpack(bounds)).Magnitude*base.scale/2
   for _=1,14 do
    local middle=(low+high)/2
    if middle-projectedRadius(at(middle),direction)<edge then low=middle else high=middle end
   end
   center=high
   entry=at(center)
   fitted=projectedRadius(entry,direction)
  end
  local far=center+fitted
  if far>distance+.001 then break end
  if #entries>=limit then return entries,"The line would exceed the world’s 512-object limit." end
  if snapped and #entries==0 then entry.position[2]+=start.Y-at(0).position[2] end
  table.insert(entries,entry)
  edge=far+settings.spacing
 end
 return entries
end

return Placement
