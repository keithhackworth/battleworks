local Data=require(script.Parent.ArenaData)
local Geometry=require(script.Parent.WorldObjectGeometry)
local Terrain=require(script.Parent.WorldTerrainSurface)
local Shapes={asset="Builtin/BW_authored_shape",id="builtin.authored_shape",maxVertices=32}
Shapes.item={id=Shapes.id,model=Shapes.asset,available=true,solid=true,
 collider={widthFraction=1,heightFraction=1,depthFraction=1,explicitCollision=true,fit="faces"}}

local function cross(a,b,c)
 return (b[1]-a[1])*(c[2]-a[2])-(b[2]-a[2])*(c[1]-a[1])
end

local function intersects(a,b,c,d)
 for axis=1,2 do
  if math.max(a[axis],b[axis])<math.min(c[axis],d[axis]) or math.max(c[axis],d[axis])<math.min(a[axis],b[axis]) then return false end
 end
 return cross(a,b,c)*cross(a,b,d)<=0 and cross(c,d,a)*cross(c,d,b)<=0
end

function Shapes.compile(shape)
 Data.keys(shape,{points=true,color=true,thickness=true,transparency=true,followTerrain=true})
 assert(shape.transparency==nil or (Data.finite(shape.transparency) and shape.transparency>=0 and shape.transparency<=1),"Transparency must be 0–100%")
 assert(shape.followTerrain==nil or type(shape.followTerrain)=="boolean","Invalid terrain marking")
 Data.array(shape.points,Shapes.maxVertices)
 Data.array(shape.color,3)
 assert(#shape.points>=3 and #shape.color==3,"Add at least three outline points and an RGB color")
 assert(Data.finite(shape.thickness) and shape.thickness>=.1 and shape.thickness<=40,"Thickness must be 0.1–40 studs")
 for _,value in shape.color do assert(Data.finite(value) and value>=0 and value<=255 and value%1==0,"Use three RGB values from 0 to 255") end
 local points={}
 local minX,minZ,maxX,maxZ=math.huge,math.huge,-math.huge,-math.huge
 for _,point in shape.points do
  Data.array(point,2)
  assert(#point==2 and Data.finite(point[1]) and Data.finite(point[2]) and math.abs(point[1])<=1000 and math.abs(point[2])<=1000,"Invalid outline point")
  minX,minZ=math.min(minX,point[1]),math.min(minZ,point[2])
  maxX,maxZ=math.max(maxX,point[1]),math.max(maxZ,point[2])
  table.insert(points,point)
 end
 local width,depth=maxX-minX,maxZ-minZ
 assert(width>=.1 and depth>=.1 and math.abs(minX+maxX)<.001 and math.abs(minZ+maxZ)<.001,"Invalid shape dimensions or center")
 local sum=0
 for index,a in points do
  local b=points[index%#points+1]
  assert(a[1]~=b[1] or a[2]~=b[2],"Outline contains duplicate points")
  sum+=a[1]*b[2]-a[2]*b[1]
  for j=index+2,#points do
   if index==1 and j==#points then continue end
   assert(not intersects(a,b,points[j],points[j%#points+1]),"Outline edges cannot cross")
  end
 end
 assert(math.abs(sum)>.001,"Outline must enclose an area")
 if sum<0 then
  for i=1,math.floor(#points/2) do points[i],points[#points-i+1]=points[#points-i+1],points[i] end
 end
 local faces={}
 while #points>=3 do
  local clipped=false
  for i,b in points do
   local a,c=points[(i-2)%#points+1],points[i%#points+1]
   if cross(a,b,c)<=1e-8 then continue end
   local clear=true
   for _,p in points do
    if p~=a and p~=b and p~=c and cross(a,b,p)>=-1e-8 and cross(b,c,p)>=-1e-8 and cross(c,a,p)>=-1e-8 then clear=false;break end
   end
   if not clear then continue end
   table.insert(faces,{{a[1]/width,.5,a[2]/depth},{c[1]/width,.5,c[2]/depth},{b[1]/width,.5,b[2]/depth}})
   table.remove(points,i);clipped=true;break
  end
  assert(clipped,"Simplify the outline or remove collinear corners")
 end
 local walls={}
 for _,face in faces do
  local a,b,c=table.unpack(face)
  table.insert(walls,{{a[1],-.5,a[3]},{c[1],-.5,c[3]},{b[1],-.5,b[3]}})
 end
 for index,a in shape.points do
  local b=shape.points[index%#shape.points+1]
  if sum<0 then a,b=b,a end
  local lowA,highA={a[1]/width,-.5,a[2]/depth},{a[1]/width,.5,a[2]/depth}
  local lowB,highB={b[1]/width,-.5,b[2]/depth},{b[1]/width,.5,b[2]/depth}
  table.insert(walls,{lowA,highA,lowB})
  table.insert(walls,{lowB,highA,highB})
 end
 return {width,shape.thickness,depth},faces,walls
end

function Shapes.draft(kind,points,color,thickness)
 local outline=points
 if kind~="Polygon" then
  local a,b=points[1],points[2]
  local x,z=(a[1]+b[1])/2,(a[2]+b[2])/2
  local w,d=math.abs(b[1]-a[1])/2,math.abs(b[2]-a[2])/2
  if kind=="Circle" then w=math.min(w,d);d=w end
  outline={}
  if kind=="Rectangle" then
   outline={{x-w,z-d},{x+w,z-d},{x+w,z+d},{x-w,z+d}}
  else
   for i=0,23 do local angle=i*math.pi/12;table.insert(outline,{x+w*math.cos(angle),z+d*math.sin(angle)}) end
  end
 end
 local x0,z0,x1,z1=math.huge,math.huge,-math.huge,-math.huge
 for _,p in outline do x0,z0,x1,z1=math.min(x0,p[1]),math.min(z0,p[2]),math.max(x1,p[1]),math.max(z1,p[2]) end
 local x,z=(x0+x1)/2,(z0+z1)/2
 local shape={points={},color=color,thickness=thickness}
 for _,p in outline do table.insert(shape.points,{p[1]-x,p[2]-z}) end
 return shape,x,z
end

-- Older shapes store the outline, with no drawing-tool identifier.
function Shapes.isRectangle(shape,bounds)
 if not shape or #shape.points~=4 then return false end
 local corners={}
 for _,point in shape.points do
  if math.abs(math.abs(point[1])-bounds[1]*.5)>.00001 or math.abs(math.abs(point[2])-bounds[3]*.5)>.00001 then return false end
  local corner=(if point[1]>0 then 2 else 0)+(if point[2]>0 then 1 else 0)
  if corners[corner] then return false end
  corners[corner]=true
 end
 return true
end

function Shapes.pose(model,spec)
 local b=spec.bounds
 local f=spec.stretch or {1,1,1}
 local box=Geometry.from({spec.position.X,spec.position.Y,spec.position.Z},{spec.rotation.X,spec.rotation.Y,spec.rotation.Z},{b[1]*f[1],b[2]*f[2],b[3]*f[3]},spec.scale)
 model:PivotTo(CFrame.fromMatrix(box.position,box.right,box.up,box.back))
end

local function faceParts(model,shape,a,b,c,height)
 local ab,ac,bc=b-a,c-a,c-b
 if ab.Magnitude>ac.Magnitude and ab.Magnitude>bc.Magnitude then a,b,c=c,a,b
 elseif ac.Magnitude>bc.Magnitude then a,b,c=b,a,c end
 local back=(c-b).Unit
 local right=(c-a):Cross(b-a).Unit
 local up=back:Cross(right)
 local size=(a-b):Dot(up)
 local split=b+back*(a-b):Dot(back)
 local function wedge(length,pose)
  if length<=.0001 then return end
  local p=Instance.new("Part");p.Shape=Enum.PartType.Wedge;p.Name="ShapeFace"
  p.Size=Vector3.new(height,size,length);p.CFrame=pose
  p.Color=Color3.fromRGB(table.unpack(shape.color));p.Transparency=shape.transparency or 0
  p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.Parent=model
 end
 wedge((split-b).Magnitude,CFrame.fromMatrix((a+b)*.5,right,up,back))
 wedge((c-split).Magnitude,CFrame.fromMatrix((a+c)*.5,right*-1,up,back*-1))
end

function Shapes.terrainModel(spec)
 local shape=spec.shape
 local model=Instance.new("Model")
 local stretch=spec.stretch or {1,1,1}
 local width,depth=spec.bounds[1]*stretch[1]*spec.scale,spec.bounds[3]*stretch[3]*spec.scale
 for _,face in Terrain.markingFaces(spec.terrainSettings,spec.position,math.rad(spec.rotation.Y),width,depth) do
  faceParts(model,shape,face[1],face[2],face[3],.025)
 end
 return model
end

function Shapes.model(shape,stretch,scale)
 local bounds,faces=Shapes.compile(shape)
 local model=Instance.new("Model")
 model.WorldPivot=CFrame.new()
 local f=stretch or {1,1,1}
 if Shapes.isRectangle(shape,bounds) then
  local part=Instance.new("Part")
  part.Name="ShapeFace"
  part.Size=Vector3.new(bounds[1]*f[1],bounds[2]*f[2],bounds[3]*f[3])*scale
  part.CFrame=CFrame.new()
  part.Color=Color3.fromRGB(table.unpack(shape.color));part.Transparency=shape.transparency or 0
  part.Anchored=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false
  part.Parent=model
  return model,bounds
 end
 local width,height,depth=bounds[1]*f[1]*scale,bounds[2]*f[2]*scale,bounds[3]*f[3]*scale
 for _,face in faces do
  local a,b,c=table.unpack(face)
  faceParts(model,shape,Vector3.new(a[1]*width,0,a[3]*depth),Vector3.new(b[1]*width,0,b[3]*depth),Vector3.new(c[1]*width,0,c[3]*depth),height)
 end
 return model,bounds
end
return Shapes
