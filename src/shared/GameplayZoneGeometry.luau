-- A terrain-relative zone is an oriented volume in terrain-relative coordinates.
-- The authored heightfield is piecewise planar, so its warped boundaries can be
-- intersected exactly along a swept segment without physics geometry.
local H=require(script.Parent.WorldHeightfield)
local Markers=require(script.Parent.GameplayMarkers)
local Geometry=require(script.Parent.WorldObjectGeometry)
local Zone={}

function Zone.volume(marker,settings)
 local relative=Markers.terrainRelative(marker)
 local height=if relative then 0 else marker.properties.elevation or H.sample(settings.terrain,settings.width,settings.depth,marker.position[1],marker.position[3])
 local right,up,back=Geometry.axes(Markers.zoneRotation(marker))
 return {id=marker.id,center=Markers.scoringZoneCenter(marker,height),half=Markers.scoringZoneSize(marker)/2,
  right=right,up=up,back=back,terrainRelative=relative,settings=if relative then settings else nil}
end

function Zone.height(settings,point)
 return H.sample(settings.terrain,settings.width,settings.depth,point.X,point.Z)
end

function Zone.flatten(volume,point)
 if not volume.terrainRelative then return point end
 return point-Vector3.new(0,Zone.height(volume.settings,point),0)
end

function Zone.warp(volume,point)
 if not volume.terrainRelative then return point end
 return point+Vector3.new(0,Zone.height(volume.settings,point),0)
end

-- Split at grid boundaries and the diagonal of each intersected heightfield cell.
-- Within each resulting span, terrain elevation is affine in the segment parameter.
function Zone.breakpoints(settings,from,to)
 local field=settings.terrain
 if not field or (from.X==to.X and from.Z==to.Z) then return {0,1} end
 local delta=to-from
 local cuts={0,1}
 local function addGrid(start,change,size,count)
  if math.abs(change)<1e-9 then return end
  local low,high=math.min(start,start+change),math.max(start,start+change)
  local first=math.max(0,math.ceil((low/size+.5)*count))
  local last=math.min(count,math.floor((high/size+.5)*count))
  for i=first,last do
   local t=((i/count-.5)*size-start)/change
   if t>0 and t<1 then table.insert(cuts,t) end
  end
 end
 addGrid(from.X,delta.X,settings.width,field.columns)
 addGrid(from.Z,delta.Z,settings.depth,field.rows)
 table.sort(cuts)
 local result={0}
 local function coordinates(t)
  local p=from+delta*t
  return math.clamp((p.X/settings.width+.5)*field.columns,0,field.columns),
   math.clamp((p.Z/settings.depth+.5)*field.rows,0,field.rows)
 end
 for i=2,#cuts do
  local a,b=cuts[i-1],cuts[i]
  if b-a<1e-10 then continue end
  local u,v=coordinates((a+b)/2)
  local diagonal=math.min(math.floor(u),field.columns-1)+math.min(math.floor(v),field.rows-1)+1
  local au,av=coordinates(a)
  local bu,bv=coordinates(b)
  local start,finish=au+av-diagonal,bu+bv-diagonal
  if start*finish<0 then table.insert(result,a+(b-a)*(-start)/(finish-start)) end
  table.insert(result,b)
 end
 return result
end

function Zone.boxInterval(volume,from,to,padding)
 local function localPoint(point)
  local p=point-volume.center
  if volume.right then return Vector3.new(p:Dot(volume.right),p:Dot(volume.up),p:Dot(volume.back)) end
  local c,s=volume.cosine,volume.sine
  return Vector3.new(c*p.X+s*p.Z,p.Y,c*p.Z-s*p.X)
 end
 local start=localPoint(from)
 local delta=localPoint(to)-start
 local first,last=0,1
 local inside=true
 for _,axis in {"X","Y","Z"} do
  local value,direction,edge=start[axis],delta[axis],volume.half[axis]+(padding or 0)
  if math.abs(value)>edge then inside=false end
  if math.abs(direction)<1e-8 then
   if math.abs(value)>edge then return nil end
  else
   local a,b=(-edge-value)/direction,(edge-value)/direction
   first=math.max(first,math.min(a,b))
   last=math.min(last,math.max(a,b))
   if first>last then return nil end
  end
 end
 return first,last,inside
end

function Zone.contains(volume,point,padding)
 local flat=Zone.flatten(volume,point)
 return Zone.boxInterval(volume,flat,flat,padding)~=nil
end

function Zone.entry(volume,from,to)
 if not volume.terrainRelative then
  local first,_,inside=Zone.boxInterval(volume,from,to)
  return if inside then nil else first
 end
 if Zone.contains(volume,from) then return nil end
 -- Reject a segment outside the projected box before examining terrain cells.
 local radius=volume.half.Magnitude
 if math.min(from.X,to.X)>volume.center.X+radius or math.max(from.X,to.X)<volume.center.X-radius
  or math.min(from.Z,to.Z)>volume.center.Z+radius or math.max(from.Z,to.Z)<volume.center.Z-radius then return nil end
 local cuts=Zone.breakpoints(volume.settings,from,to)
 local delta=to-from
 for i=2,#cuts do
  local a,b=cuts[i-1],cuts[i]
  local start=Zone.flatten(volume,from+delta*a)
  local finish=Zone.flatten(volume,from+delta*b)
  local first=Zone.boxInterval(volume,start,finish)
  if first then return a+(b-a)*first end
 end
 return nil
end

-- Contact normal in world coordinates, including the slope of the warped face.
function Zone.normal(volume,point)
 local flat=Zone.flatten(volume,point)-volume.center
 local normal,distance
 for i,axis in {volume.right,volume.up,volume.back} do
  local p=flat:Dot(axis)
  local half=({volume.half.X,volume.half.Y,volume.half.Z})[i]
  local d=math.abs(math.abs(p)-half)
  if not distance or d<distance then distance=d;normal=axis*(if p<0 then -1 else 1) end
 end
 if volume.terrainRelative and volume.settings.terrain then
  local s=volume.settings
  local _,dx,dz=H.sample(s.terrain,s.width,s.depth,point.X,point.Z,true)
  normal=Vector3.new(normal.X-normal.Y*dx,normal.Y,normal.Z-normal.Y*dz)
 end
 return normal.Unit
end

-- Mixed absolute/terrain-relative occupancy volumes need a common world-space
-- intersection test. In each terrain triangle the warp is affine, so both
-- boxes and the triangle prism are represented by linear half-spaces.
function Zone.mixedOverlap(relative,absolute)
 local settings=relative.settings
 local field=settings.terrain
 if not field then return nil end -- flat terrain can use the normal box SAT
 local function projectedRadius(volume,axis)
  return math.abs(volume.right[axis])*volume.half.X+math.abs(volume.up[axis])*volume.half.Y+math.abs(volume.back[axis])*volume.half.Z
 end
 local rx,rz=projectedRadius(relative,"X"),projectedRadius(relative,"Z")
 local ax,az=projectedRadius(absolute,"X"),projectedRadius(absolute,"Z")
 local minX,maxX=math.max(relative.center.X-rx,absolute.center.X-ax),math.min(relative.center.X+rx,absolute.center.X+ax)
 local minZ,maxZ=math.max(relative.center.Z-rz,absolute.center.Z-az),math.min(relative.center.Z+rz,absolute.center.Z+az)
 if minX>=maxX or minZ>=maxZ then return false end
 local x0,z0=H.cell(field,settings.width,settings.depth,minX,minZ)
 local x1,z1=H.cell(field,settings.width,settings.depth,maxX,maxZ)
 local function addBox(planes,volume,dx,dz,intercept)
  for i,axis in {volume.right,volume.up,volume.back} do
   local extent=({volume.half.X,volume.half.Y,volume.half.Z})[i]-1e-5
   for _,sign in {-1,1} do
    local n=axis*sign
    table.insert(planes,{n=Vector3.new(n.X-n.Y*dx,n.Y,n.Z-n.Y*dz),limit=n:Dot(volume.center)+extent+n.Y*intercept})
   end
  end
 end
 local absolutePlanes={}
 addBox(absolutePlanes,absolute,0,0,0)
 local function feasible(planes)
  for i=1,#planes-2 do for j=i+1,#planes-1 do for k=j+1,#planes do
   local a,b,c=planes[i],planes[j],planes[k]
   local cross=b.n:Cross(c.n)
   local det=a.n:Dot(cross)
   if math.abs(det)<1e-9 then continue end
   local point=(cross*a.limit+c.n:Cross(a.n)*b.limit+a.n:Cross(b.n)*c.limit)/det
   local inside=true
   for _,plane in planes do
    if plane.n:Dot(point)>plane.limit+1e-7 then inside=false;break end
   end
   if inside then return true end
  end end end
  return false
 end
 local ry,ay=projectedRadius(relative,"Y"),projectedRadius(absolute,"Y")
 local cellX,cellZ=settings.width/field.columns,settings.depth/field.rows
 for z=z0,z1 do for x=x0,x1 do
  local left,top=(x/field.columns-.5)*settings.width,(z/field.rows-.5)*settings.depth
  local a,b,c,d=H.height(field,x,z),H.height(field,x+1,z),H.height(field,x,z+1),H.height(field,x+1,z+1)
  if relative.center.Y+ry+math.max(a,b,c,d)<=absolute.center.Y-ay or relative.center.Y-ry+math.min(a,b,c,d)>=absolute.center.Y+ay then continue end
  for _,first in {true,false} do
   local planes=table.clone(absolutePlanes)
   local dx=(if first then b-a else d-c)/cellX
   local dz=(if first then c-a else d-b)/cellZ
   local intercept=if first then a-dx*left-dz*top else d-dx*(left+cellX)-dz*(top+cellZ)
   addBox(planes,relative,dx,dz,intercept)
   local sign=if first then 1 else -1
   table.insert(planes,{n=Vector3.new(-sign,0,0),limit=if first then -left else left+cellX})
   table.insert(planes,{n=Vector3.new(0,0,-sign),limit=if first then -top else top+cellZ})
   table.insert(planes,{n=Vector3.new(sign/cellX,0,sign/cellZ),limit=sign*(left/cellX+top/cellZ+1)})
   if feasible(planes) then return true end
  end
 end end
 return false
end

-- Only the samples capable of influencing this footprint enter the preview key.
function Zone.terrainSignature(volume)
 local s=volume.settings
 local field=s.terrain
 if not field then return "flat" end
 local radius=volume.half.Magnitude
 local x0,z0=H.cell(field,s.width,s.depth,volume.center.X-radius,volume.center.Z-radius)
 local x1,z1=H.cell(field,s.width,s.depth,volume.center.X+radius,volume.center.Z+radius)
 local values={s.width,s.depth,x0,z0,x1,z1}
 for z=z0,z1+1 do for x=x0,x1+1 do
  table.insert(values,field.heights[H.index(field,x,z)])
 end end
 return table.concat(values,":")
end

-- The wire grid samples the same exact linear terrain spans as the trigger.
-- Collinear spans collapse into a single segment, including on flat terrain.
function Zone.wire(volume,draw)
 local center,half=volume.center,volume.half
 local function point(x,y,z)
  return center+volume.right*x+volume.up*y+volume.back*z
 end
 local function line(a,b)
  local cuts=Zone.breakpoints(volume.settings,a,b)
  local delta=b-a
  local start,previous=Zone.warp(volume,a),Zone.warp(volume,a)
  for i=2,#cuts do
   local nextPoint=Zone.warp(volume,a+delta*cuts[i])
   local first,second=previous-start,nextPoint-previous
   if first.Magnitude>1e-6 and second.Magnitude>1e-6 and first:Cross(second).Magnitude>1e-6*math.max(first.Magnitude,second.Magnitude) then
    draw(start,previous);start=previous
   end
   previous=nextPoint
  end
  if (previous-start).Magnitude>1e-6 then draw(start,previous) end
 end
 local s=volume.settings
 local nx=if s.terrain then math.clamp(math.ceil(2*half.X*s.terrain.columns/s.width),1,6) else 1
 local nz=if s.terrain then math.clamp(math.ceil(2*half.Z*s.terrain.rows/s.depth),1,6) else 1
 for _,y in {-half.Y,half.Y} do
  for i=0,nx do
   local x=-half.X+2*half.X*i/nx
   line(point(x,y,-half.Z),point(x,y,half.Z))
  end
  for i=0,nz do
   local z=-half.Z+2*half.Z*i/nz
   line(point(-half.X,y,z),point(half.X,y,z))
  end
 end
 for _,x in {-half.X,half.X} do for _,z in {-half.Z,half.Z} do
  line(point(x,-half.Y,z),point(x,half.Y,z))
 end end
end

return Zone
