local H=require(script.Parent.WorldHeightfield)
local Tunnel=require(script.Parent.WorldTunnel)
local Traversal=require(script.Parent.TerrainTraversal)
local Materials=require(script.Parent.TerrainMaterials)
local chassis=require(script.Parent.ComponentCatalog)["chassis.standard"].Properties
local Surface={};Surface.__index=Surface
function Surface.new(parent,settings,physical,overlay)
 local folder=Instance.new("Folder")
 folder.Name=if overlay then "TerrainTraversability" else "AuthoredTerrain";folder.Parent=parent
 local tunnels=Tunnel.compile(settings)
 if not overlay then
  for _,t in tunnels do for _,section in Tunnel.sections(t) do
   local part=Instance.new("Part")
   part.Name="Tunnel"..section.kind;part.Anchored=true;part.CanTouch=false
   part.CanCollide=physical;part.CanQuery=true
   part.Size=section.size;part.CFrame=section.frame;part.Material=Enum.Material.Concrete
   part.Color=if section.kind=="Floor" then Color3.fromRGB(100,107,110) else Color3.fromRGB(82,90,97)
   if section.kind=="Floor" then
    part:SetAttribute("ScannerTerrainOnly",true);part:SetAttribute("ScannerGroundSupport",true)
    Materials.annotate(part,Materials.withTraction(Materials.fromMaterial("Grass"),{Grass=t.traction}))
   end
   part.Parent=folder
  end end
 end
 return setmetatable({folder=folder,settings=settings,physical=physical,chunks={},overlay=overlay,tunnels=tunnels},Surface)
end
local colors={Treads=Color3.fromRGB(246,196,48),Impossible=Color3.fromRGB(239,64,70)}
function Surface.waterAppearance(depth)
 local limit=chassis.Hitbox.Y*.5
 local mix=math.clamp((depth-limit+1)/2,0,1)
 mix=mix*mix*(3-2*mix)
 return Color3.fromRGB(93-73*mix,197-136*mix,232-109*mix),.35-.13*mix
end
Surface.TraversalColors=colors
-- Clip terrain triangles in the rectangle's local X/Z coordinates. Interpolating
-- the complete vertices preserves the terrain's exact piecewise-linear height.
function Surface.markingFaces(settings,position,yaw,width,depth)
 local field=settings.terrain
 local columns,rows=if field then field.columns else 1,if field then field.rows else 1
 local dx,dz=settings.width/columns,settings.depth/rows
 local cos,sin=math.cos(yaw),math.sin(yaw)
 local function localX(p) return cos*(p.X-position.X)-sin*(p.Z-position.Z) end
 local function localZ(p) return sin*(p.X-position.X)+cos*(p.Z-position.Z) end
 local function clip(polygon,distance)
  local result={}
  local previous=polygon[#polygon]
  if not previous then return result end
  local a=distance(previous)
  for _,point in polygon do
   local b=distance(point)
   if (a>=0)~=(b>=0) then table.insert(result,previous+(point-previous)*(a/(a-b))) end
   if b>=0 then table.insert(result,point) end
   previous,a=point,b
  end
  return result
 end
 local halfX,halfZ=width/2,depth/2
 local rangeX,rangeZ=math.abs(cos)*halfX+math.abs(sin)*halfZ,math.abs(sin)*halfX+math.abs(cos)*halfZ
 local function bounds(center,range,size,cell,count)
  return math.max(0,math.floor((center-range+size/2)/cell)),math.min(count-1,math.floor((center+range+size/2)/cell))
 end
 local left,right=bounds(position.X,rangeX,settings.width,dx,columns)
 local front,back=bounds(position.Z,rangeZ,settings.depth,dz,rows)
 local function point(x,z)
  return Vector3.new(x*dx-settings.width/2,(if field then H.height(field,x,z) else 0)+.11,z*dz-settings.depth/2)
 end
 local result={}
 local tunnels=Tunnel.compile(settings)
 local function emit(a,b,c)
  local polygon=clip({a,b,c},function(p)return halfX+localX(p) end)
  polygon=clip(polygon,function(p)return halfX-localX(p) end)
  polygon=clip(polygon,function(p)return halfZ+localZ(p) end)
  polygon=clip(polygon,function(p)return halfZ-localZ(p) end)
  local fragments={polygon}
  for _,tunnel in tunnels do
   local remaining={}
   for _,fragment in fragments do
    if #fragment>=3 then Tunnel.cut(tunnel,fragment,remaining) end
   end
   fragments=remaining
  end
  for _,fragment in fragments do
   for index=2,#fragment-1 do
    local p,q,r=fragment[1],fragment[index],fragment[index+1]
    if (q-p):Cross(r-p).Magnitude>1e-6 then table.insert(result,{p,q,r}) end
   end
  end
 end
 for z=front,back do
  for x=left,right do
   local a,b,c,d=point(x,z),point(x+1,z),point(x,z+1),point(x+1,z+1)
   emit(a,b,c);emit(d,c,b)
  end
 end
 return result
end

function Surface:chunk(cx,cz)
 local settings=self.settings
 local field=settings.terrain
 local key=cz*field.columns+cx
 local parts=self.chunks[key]
 if not parts then parts={};self.chunks[key]=parts end
 local used=0
 local color=Color3.fromRGB(table.unpack(settings.ground.color))
 local material=Enum.Material[settings.ground.material]
 local cellMaterial,cellColor,waterLevel,markingColor
 local profile=if self.overlay then Materials.withTraction(Materials.fromMaterial(settings.ground.material),field.traction) else nil
 local function draw(shape,size,frame,tint)
  if self.overlay and not tint then return end
  used+=1
  local p=parts[used]
  if not p then
   p=Instance.new("Part");p.Name="TerrainSurface";p.Anchored=true;p.CanTouch=false
   p:SetAttribute("ScannerTerrainOnly",true);p:SetAttribute("ScannerGroundSupport",true)
   p.TopSurface=Enum.SurfaceType.Smooth;p.BottomSurface=Enum.SurfaceType.Smooth
   parts[used]=p
  end
  p.Shape=shape;p.Size=size;p.CFrame=frame
  if p.Name~="TerrainSurface" then p.Name="TerrainSurface" end
  p.Color=markingColor or tint or cellColor or color;p.Material=if markingColor then Enum.Material.SmoothPlastic elseif self.overlay then Enum.Material.Neon else cellMaterial or material
  p.Transparency=if self.overlay then .43 else 0
  p.CanCollide=self.physical and not markingColor;p.CanQuery=not self.overlay and not markingColor
  if markingColor then p.Name="WorldPaint" end
  if p.Parent~=self.folder then p.Parent=self.folder end
 end
 local function triangle(a,b,c)
  if (b-a):Cross(c-a).Magnitude<1e-6 then return end
  local ab,ac,bc=b-a,c-a,c-b
  if ab.Magnitude>ac.Magnitude and ab.Magnitude>bc.Magnitude then a,b,c=c,a,b
  elseif ac.Magnitude>bc.Magnitude then a,b,c=b,a,c end
  local back=(c-b).Unit
  local right=(c-a):Cross(b-a).Unit
  local up=back:Cross(right)
  local size=(a-b):Dot(up)
  local split=b+back*(a-b):Dot(back)
  local tint
  if profile then
   local center=(a+b+c)/3
   local localProfile=profile
   for _,zone in settings.traversalZones or {} do
    if ((center.X-zone.x)/zone.rx)^2+((center.Z-zone.z)/zone.rz)^2<=1 then localProfile=Materials.withTraction(zone.profile,field.traction) end
   end
   local depth=if waterLevel then waterLevel-math.min(a.Y,b.Y,c.Y)+.13 else 0
   tint=if Traversal.waterBlocked(depth,chassis) then colors.Impossible
    else colors[Traversal.classify(math.acos(math.clamp(math.abs(right.Y),0,1)),0,localProfile)]
  end
  draw(Enum.PartType.Wedge,Vector3.new(.025,size,(split-b).Magnitude),CFrame.fromMatrix((a+b)*.5,right,up,back),tint)
  draw(Enum.PartType.Wedge,Vector3.new(.025,size,(c-split).Magnitude),CFrame.fromMatrix((a+c)*.5,right*-1,up,back*-1),tint)
 end
 local x0,z0=cx*H.Chunk,cz*H.Chunk
 local x1,z1=math.min(x0+H.Chunk,field.columns),math.min(z0+H.Chunk,field.rows)
 local dx,dz=settings.width/field.columns,settings.depth/field.rows
 local function point(x,z)
  return Vector3.new(x*dx-settings.width/2,H.height(field,x,z)+(if self.overlay then .13 else 0),z*dz-settings.depth/2)
 end
 local function flat(a,b)
  local tint
  if self.overlay and waterLevel and Traversal.waterBlocked(waterLevel-a.Y+.13,chassis) then tint=colors.Impossible end
  draw(Enum.PartType.Block,Vector3.new(b.X-a.X,.18,b.Z-a.Z),CFrame.new((a+b)*.5-Vector3.new(0,.09,0)),tint)
 end
 local chunkA,chunkB=point(x0,z0),point(x1,z1)
 local cuts={}
 for _,t in self.tunnels do
  if Tunnel.overlaps(t,chunkA.X,chunkB.X,chunkA.Z,chunkB.Z) then table.insert(cuts,t) end
 end
 local function ground(a,b,c)
  local minX,maxX=math.min(a.X,b.X,c.X),math.max(a.X,b.X,c.X)
  local minZ,maxZ=math.min(a.Z,b.Z,c.Z),math.max(a.Z,b.Z,c.Z)
  local fragments
  for _,t in cuts do
   if Tunnel.overlaps(t,minX,maxX,minZ,maxZ) then
    local rest={}
    for _,polygon in fragments or {{a,b,c}} do Tunnel.cut(t,polygon,rest) end
    fragments=rest
   end
  end
  if not fragments then triangle(a,b,c);return end
  for _,polygon in fragments do
   for i=2,#polygon-1 do triangle(polygon[1],polygon[i],polygon[i+1]) end
  end
 end
 local elevation=H.height(field,x0,z0)
 local level=true
 for z=z0,z1 do for x=x0,x1 do if H.height(field,x,z)~=elevation then level=false;break end end;if not level then break end end
 local painted=false
 if level and (field.paint or field.water) then
  for z=z0,z1-1 do
   for x=x0,x1-1 do
    local i=z*field.columns+x+1
    if (field.paint and field.paint[i]~=0) or (field.water and field.water[i]~=0) then painted=true;break end
   end
   if painted then break end
  end
 end
 if level and not painted and #cuts==0 then flat(point(x0,z0),point(x1,z1))
 else
  for z=z0,z1-1 do for x=x0,x1-1 do
   local a,b,c,d=point(x,z),point(x+1,z),point(x,z+1),point(x+1,z+1)
   local index=z*field.columns+x+1
   local paint=field.paint and H.Paint[field.paint[index]]
   local water=field.water and field.water[index]
   waterLevel=if water and water~=0 then (water-H.WaterOffset)/H.Unit else nil
   local wet=waterLevel and waterLevel>math.min(a.Y,b.Y,c.Y,d.Y)-(if self.overlay then .13 else 0)
   if wet then paint="Mud" end
   cellMaterial=paint and Enum.Material[Materials.Materials[paint]]
   cellColor=paint and Color3.fromRGB(table.unpack(Materials.Colors[paint]))
   profile=if self.overlay then Materials.withPaintTraction(Materials.fromMaterial(paint or settings.ground.material),
    field,if wet then nil else H.cellTraction(field,index)) else nil
   if #cuts==0 and a.Y==b.Y and a.Y==c.Y and a.Y==d.Y then flat(a,d)
   else ground(a,b,c);ground(d,c,b) end
   if self.overlay and waterLevel and Traversal.waterBlocked(waterLevel-math.min(a.Y,b.Y,c.Y,d.Y)+.13,chassis) then
    draw(Enum.PartType.Block,Vector3.new(dx,.035,dz),CFrame.new((a.X+d.X)/2,waterLevel+.035,(a.Z+d.Z)/2),colors.Impossible)
   end
   if water and water~=0 and not self.overlay then
    local y=(water-H.WaterOffset)/H.Unit
    if y>math.min(a.Y,b.Y,c.Y,d.Y) then
     -- The cell center is on the shared diagonal of the two ground triangles.
     local waterColor,transparency=Surface.waterAppearance(y-(b.Y+c.Y)/2)
     local first=used+1
     if #cuts>0 then
      local wa,wb,wc,wd=Vector3.new(a.X,y,a.Z),Vector3.new(b.X,y,b.Z),Vector3.new(c.X,y,c.Z),Vector3.new(d.X,y,d.Z)
      ground(wa,wb,wc);ground(wd,wc,wb)
     else
      draw(Enum.PartType.Block,Vector3.new(dx,.04,dz),CFrame.new((a.X+d.X)/2,y-.02,(a.Z+d.Z)/2),waterColor)
     end
     for i=first,used do
      local p=parts[i];p.Name="WaterSurface";p.Material=Enum.Material.Glass;p.Transparency=transparency;p.Color=waterColor
      p.CanCollide=false;p.CanQuery=false
     end
    end
   end
  end end
 end
 if not self.overlay then
  local size=H.MarkingSize
  local rows={}
  local leftCell,rightCell=math.floor(chunkA.X/size),math.ceil(chunkB.X/size)-1
  local topCell,bottomCell=math.floor(chunkA.Z/size),math.ceil(chunkB.Z/size)-1
  for key,rgb in field.markings or {} do
   local x,z=H.markingCell(key,settings.width,settings.depth)
   if x>=leftCell and x<=rightCell and z>=topCell and z<=bottomCell then
    rows[z]=rows[z] or {}
    rows[z][x]=rgb
   end
  end
  -- Coalesce equal-color pixels before clipping to the heightfield triangles.
  local rectangles,previous={},{}
  for z=topCell,bottomCell do
   local nextRow={}
   local row=rows[z]
   local x=leftCell
   while row and x<=rightCell do
    local rgb=row[x]
    local first=x
    x+=1
    if rgb==nil then continue end
    while row[x]==rgb do x+=1 end
    local key=first..":"..x..":"..rgb
    local rectangle=previous[key]
    if rectangle then rectangle.bottom=z+1
    else
     rectangle={left=first,right=x,top=z,bottom=z+1,rgb=rgb}
     table.insert(rectangles,rectangle)
    end
    nextRow[key]=rectangle
   end
   previous=nextRow
  end
  for _,rectangle in rectangles do
   local rgb=rectangle.rgb
   local left,right=math.max(chunkA.X,rectangle.left*size),math.min(chunkB.X,rectangle.right*size)
   local top,bottom=math.max(chunkA.Z,rectangle.top*size),math.min(chunkB.Z,rectangle.bottom*size)
   if left>=right or top>=bottom then continue end
   markingColor=Color3.fromRGB(math.floor(rgb/65536),math.floor(rgb/256)%256,rgb%256)
   local firstX,firstZ=H.cell(field,settings.width,settings.depth,left,top)
   local function raised(px,pz)
    return Vector3.new(px,H.sample(field,settings.width,settings.depth,px,pz)+.06,pz)
   end
   for iz=firstZ,z1-1 do
    local cellZ=iz*dz-settings.depth/2
    if cellZ>=bottom then break end
    for ix=firstX,x1-1 do
     local cellX=ix*dx-settings.width/2
     if cellX>=right then break end
     local a,b=math.max(left,cellX),math.min(right,cellX+dx)
     local c,d=math.max(top,cellZ),math.min(bottom,cellZ+dz)
     if b-a<1e-6 or d-c<1e-6 then continue end
     local corners={Vector2.new(a,c),Vector2.new(b,c),Vector2.new(b,d),Vector2.new(a,d)}
     local p,q=raised(a,c),raised(b,d)
     if #cuts==0 and p.Y==q.Y and p.Y==raised(a,d).Y and p.Y==raised(b,c).Y then
      draw(Enum.PartType.Block,Vector3.new(b-a,.035,d-c),CFrame.new((p+q)/2))
     else
      -- Clip each paint pixel to both terrain triangles before sampling height.
      for _,sign in {-1,1} do
       local polygon={}
       local prior=corners[#corners]
       local priorSide=sign*((prior.X-cellX)/dx+(prior.Y-cellZ)/dz-1)
       for _,corner in corners do
        local side=sign*((corner.X-cellX)/dx+(corner.Y-cellZ)/dz-1)
        if (side>=0)~=(priorSide>=0) then
         local edge=prior+(corner-prior)*(priorSide/(priorSide-side))
         table.insert(polygon,raised(edge.X,edge.Y))
        end
        if side>=0 then table.insert(polygon,raised(corner.X,corner.Y)) end
        prior,priorSide=corner,side
       end
       for i=2,#polygon-1 do ground(polygon[1],polygon[i],polygon[i+1]) end
      end
     end
    end
   end
  end
 end
 for i=used+1,#parts do parts[i].Parent=nil end
end
function Surface:all()
 local field=self.settings.terrain
 for z=0,math.ceil(field.rows/H.Chunk)-1 do
  for x=0,math.ceil(field.columns/H.Chunk)-1 do self:chunk(x,z) end
 end
end
function Surface:destroy()
 for _,parts in self.chunks do for _,part in parts do part:Destroy() end end
 self.folder:Destroy()
end
return Surface
