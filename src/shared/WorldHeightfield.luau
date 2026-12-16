-- Optional authoring-v2 terrain. Integer samples are eighth-studs; the surface
-- between samples is the same two triangles in the renderer and simulation.
local H={MinHeight=-96,MaxHeight=500,Unit=8,Chunk=6}
local Materials=require(script.Parent.TerrainMaterials)
H.Paint={"Grass","Mud","Ice","Snow","Pavement"}
H.WaterOffset=1024
H.MarkingSize=2
H.MaxMarkings=10000
H.MaxPaintRadius=100
H.MaxSpeedPercent=200
local function dimensions(width,depth)
 return math.clamp(math.ceil(width/6),4,36),math.clamp(math.ceil(depth/6),4,36)
end
function H.new(width,depth)
 local columns,rows=dimensions(width,depth)
 return {version=1,columns=columns,rows=rows,heights=table.create((columns+1)*(rows+1),0)}
end
function H.markingCell(key,width,depth)
 if type(key)~="string" then return end
 local x,z=key:match("^(-?%d+):(-?%d+)$")
 x,z=tonumber(x),tonumber(z)
 if not x or not z or key~=x..":"..z then return end
 local size=H.MarkingSize
 if x*size>=width/2 or (x+1)*size<=-width/2 or z*size>=depth/2 or (z+1)*size<=-depth/2 then return end
 return x,z
end

function H.markLine(field,width,depth,start,finish,radius,color)
 local markings=field.markings or {}
 local count=0
 for _ in markings do count+=1 end
 local size=H.MarkingSize
 local dirty,limited={},false
 local dx,dz=finish.X-start.X,finish.Z-start.Z
 local lengthSquared=dx*dx+dz*dz
 local radiusSquared=radius*radius
 local worldLeft,worldRight=math.floor(-width/2/size),math.ceil(width/2/size)-1
 local top=math.max(math.floor((math.min(start.Z,finish.Z)-radius)/size),math.floor(-depth/2/size))
 local bottom=math.min(math.floor((math.max(start.Z,finish.Z)+radius)/size),math.ceil(depth/2/size)-1)
 local centerCells={}
 if radius<size/math.sqrt(2) then
  local steps=math.max(1,math.ceil(math.sqrt(lengthSquared)/(size/2)))
  for step=0,steps do
   local t=step/steps
   centerCells[math.floor((start.X+dx*t)/size)..":"..math.floor((start.Z+dz*t)/size)]=true
  end
 end
 for z=top,bottom do
  local pz=(z+.5)*size-start.Z
  local t0,t1=0,1
  if math.abs(dz)>1e-6 then
   local a,b=(pz-radius)/dz,(pz+radius)/dz
   t0,t1=math.clamp(math.min(a,b),0,1),math.clamp(math.max(a,b),0,1)
  end
  local a,b=start.X+dx*t0,start.X+dx*t1
  local left=math.max(worldLeft,math.floor((math.min(a,b)-radius)/size))
  local right=math.min(worldRight,math.floor((math.max(a,b)+radius)/size))
  for x=left,right do
   local key=x..":"..z
   local old=markings[key]
   if old==color then continue end
   local px=(x+.5)*size-start.X
   local t=if lengthSquared>0 then math.clamp((px*dx+pz*dz)/lengthSquared,0,1) else 0
   if not centerCells[key] and (px-dx*t)^2+(pz-dz*t)^2>radiusSquared then continue end
   if color~=nil and old==nil and count>=H.MaxMarkings then limited=true;continue end
   count+=if color==nil then -1 elseif old==nil then 1 else 0
   markings[key]=color
   local x0,z0=H.cell(field,width,depth,x*size,z*size)
   local x1,z1=H.cell(field,width,depth,(x+1)*size-1e-6,(z+1)*size-1e-6)
   for iz=math.floor(z0/H.Chunk),math.floor(z1/H.Chunk) do
    for ix=math.floor(x0/H.Chunk),math.floor(x1/H.Chunk) do dirty[iz*field.columns+ix]={ix,iz} end
   end
  end
 end
 field.markings=if next(markings) then markings else nil
 return dirty,limited
end

function H.mark(field,width,depth,point,radius,color)
 return H.markLine(field,width,depth,point,point,radius,color)
end

function H.validate(field,width,depth)
 local columns,rows=dimensions(width,depth)
 assert(type(field)=="table" and field.version==1 and field.columns==columns and field.rows==rows,"Terrain grid does not match the map dimensions")
 for k in field do assert(k=="version" or k=="columns" or k=="rows" or k=="heights" or k=="paint" or k=="water" or k=="traction" or k=="tractionCells" or k=="markings" or k=="speed" or k=="speedCells","Unknown terrain property") end
 local function validSpeed(value)
  return type(value)=="number" and value>=0 and value<=H.MaxSpeedPercent
 end
 if field.speed~=nil then
  assert(type(field.speed)=="table","Invalid terrain speed defaults")
  for material,value in field.speed do
   assert((Materials.Definitions[material] or material=="Water") and validSpeed(value),"Invalid terrain speed percentage")
  end
 end
 if field.speedCells~=nil then
  local cells,values=columns*rows,field.speedCells
  assert(type(values)=="table" and #values==cells,"Invalid terrain speed cell count")
  local count=0
  for index,value in values do
   count+=1
   assert(type(index)=="number" and index%1==0 and index>=1 and index<=cells
    and (value==-1 or (validSpeed(value) and field.paint and H.Paint[field.paint[index]])),"Invalid terrain speed cell")
  end
  assert(count==cells,"Missing terrain speed cell")
 end
 if field.markings~=nil then
  assert(type(field.markings)=="table","Invalid world paint layer")
  local count=0
  for key,color in field.markings do
   count+=1
   assert(count<=H.MaxMarkings and H.markingCell(key,width,depth),"Invalid world paint location or cell limit")
   assert(type(color)=="number" and color>=0 and color<=0xFFFFFF and color%1==0,"Invalid world paint color")
  end
 end
 if field.traction~=nil then
  assert(type(field.traction)=="table","Invalid terrain traction settings")
  for kind,value in field.traction do
   assert(Materials.TunableTraction[kind] and type(value)=="number" and value>=0 and value<=100,"Invalid terrain traction percentage")
  end
 end
 local n=(columns+1)*(rows+1)
 assert(type(field.heights)=="table" and #field.heights==n,"Incorrect terrain sample count")
 local count=0
 for k,value in field.heights do
  assert(type(k)=="number" and k%1==0 and k>=1 and k<=n,"Invalid terrain sample index")
  assert(type(value)=="number" and value%1==0 and value>=H.MinHeight*H.Unit and value<=H.MaxHeight*H.Unit,"Invalid terrain height")
  count+=1
 end
 assert(count==n,"Missing terrain sample")
 for _,layer in {"paint","water"} do
  local values=field[layer]
  if values~=nil then
   local cells=columns*rows
   assert(type(values)=="table" and #values==cells,"Incorrect terrain layer size")
   local total=0
   for key,value in values do
    assert(type(key)=="number" and key%1==0 and key>=1 and key<=cells,"Invalid terrain layer index")
    assert(type(value)=="number" and value%1==0 and (value==0 or
     (if layer=="paint" then value>=1 and value<=#H.Paint else value>=H.WaterOffset+H.MinHeight*H.Unit and value<=H.WaterOffset+H.MaxHeight*H.Unit)),"Invalid terrain layer value")
    total+=1
   end
   assert(total==cells,"Missing terrain layer value")
  end
 end
 if field.tractionCells~=nil then
  local values,cells=field.tractionCells,columns*rows
  assert(type(values)=="table" and #values==cells,"Incorrect terrain traction cell count")
  local total=0
  for index,percent in values do
   assert(type(index)=="number" and index%1==0 and index>=1 and index<=cells,"Invalid terrain traction cell index")
   local kind=field.paint and H.Paint[field.paint[index]]
   assert(type(percent)=="number" and (percent==-1 or (percent>=0 and percent<=100 and Materials.TunableTraction[kind])),
    "Invalid painted terrain traction percentage")
   total+=1
  end
  assert(total==cells,"Missing terrain traction cell")
 end
end
function H.cell(field,width,depth,x,z)
 return math.clamp(math.floor((x/width+.5)*field.columns),0,field.columns-1),
  math.clamp(math.floor((z/depth+.5)*field.rows),0,field.rows-1)
end
function H.surface(field,width,depth,x,z)
 if not (field.paint or field.water) then return nil end
 local i,j=H.cell(field,width,depth,x,z)
 local index=j*field.columns+i+1
 local water=field.water and field.water[index]
 local level=if water and water~=0 then (water-H.WaterOffset)/H.Unit else nil
 return field.paint and H.Paint[field.paint[index]],level,H.cellTraction(field,index),H.cellSpeed(field,index)
end
-- A dense layer uses -1 for inherited traction, so zero remains a valid override.
function H.cellTraction(field,index)
 local value=field.tractionCells and field.tractionCells[index]
 return if value and value>=0 then value else nil
end
function H.cellSpeed(field,index)
 local value=field.speedCells and field.speedCells[index]
 return if value and value>=0 then value else nil
end
local function mark(field,dirty,x,z)
 local cx,cz=math.floor(x/H.Chunk),math.floor(z/H.Chunk)
 local key=cz*field.columns+cx
 if not dirty[key] then dirty[key]={cx,cz} end
end
function H.paint(field,width,depth,point,radius,code,traction,speed)
 local dirty={}
 if code~=0 and not field.paint then field.paint=table.create(field.columns*field.rows,0) end
 if not Materials.TunableTraction[H.Paint[code]] then traction=nil end
 if traction~=nil and not field.tractionCells then field.tractionCells=table.create(field.columns*field.rows,-1) end
 if code==0 then speed=nil end
 if speed~=nil and not field.speedCells then field.speedCells=table.create(field.columns*field.rows,-1) end
 local dx,dz=width/field.columns,depth/field.rows
 local x0,z0=H.cell(field,width,depth,point.X-radius,point.Z-radius)
 local x1,z1=H.cell(field,width,depth,point.X+radius,point.Z+radius)
 local px,pz=H.cell(field,width,depth,point.X,point.Z)
 for z=z0,z1 do for x=x0,x1 do
  if (x==px and z==pz) or ((x+.5)*dx-width/2-point.X)^2+((z+.5)*dz-depth/2-point.Z)^2<=radius^2 then
   local index=z*field.columns+x+1
   if (field.paint and field.paint[index] or 0)~=code or H.cellTraction(field,index)~=traction or H.cellSpeed(field,index)~=speed or (field.water and field.water[index]~=0) then
    if field.paint then field.paint[index]=code end
    if field.tractionCells then field.tractionCells[index]=traction or -1 end
    if field.speedCells then field.speedCells[index]=speed or -1 end
    if field.water then field.water[index]=0 end
    mark(field,dirty,x,z)
   end
  end
 end end
 return dirty
end
-- Route water down neighboring cells, then flood connected cells below a
-- chosen basin level. Cells store a surface elevation, rather than depth.
function H.fillWater(field,width,depth,point,depthStuds)
 local dirty={}
 local columns,rows=field.columns,field.rows
 local x,z=H.cell(field,width,depth,point.X,point.Z)
 local function bed(i,j)
  return (H.height(field,i+1,j)+H.height(field,i,j+1))*.5
 end
 local offsets={{-1,0},{1,0},{0,-1},{0,1}}
 local function inside(i,j) return i>=0 and i<columns and j>=0 and j<rows end
 local function set(i,j,level)
  local index=j*columns+i+1
  local value=math.clamp(math.round(level*H.Unit),H.MinHeight*H.Unit,H.MaxHeight*H.Unit)+H.WaterOffset
  if field.water[index]<value then field.water[index]=value;mark(field,dirty,i,j) end
 end
 field.water=field.water or table.create(columns*rows,0)
 while true do
  local current=bed(x,z)
  local nx,nz,lowest=x,z,current
  for _,offset in offsets do
   local i,j=x+offset[1],z+offset[2]
   if inside(i,j) then
    local h=bed(i,j)
    if h<lowest then nx,nz,lowest=i,j,h end
   end
  end
  if nx==x and nz==z then break end
  set(x,z,current+math.min(depthStuds,1.5));x,z=nx,nz
 end
 local level=bed(x,z)+depthStuds
 local queue={{x,z}};local seen={[z*columns+x]=true}
 local cursor=1
 while cursor<=#queue do
  local i,j=table.unpack(queue[cursor]);cursor+=1
  set(i,j,level)
  for _,offset in offsets do
   local a,b=i+offset[1],j+offset[2];local key=b*columns+a
   if inside(a,b) and not seen[key] and bed(a,b)<level then
    seen[key]=true;table.insert(queue,{a,b})
   end
  end
 end
 return dirty
end
function H.index(field,x,z) return z*(field.columns+1)+x+1 end
function H.height(field,x,z) return field.heights[H.index(field,x,z)]/H.Unit end
function H.sample(field,width,depth,x,z,withGradient)
 if not field then return 0 end
 local u=math.clamp((x/width+.5)*field.columns,0,field.columns)
 local v=math.clamp((z/depth+.5)*field.rows,0,field.rows)
 local i,j=math.min(math.floor(u),field.columns-1),math.min(math.floor(v),field.rows-1)
 local a,b,c,d=H.height(field,i,j),H.height(field,i+1,j),H.height(field,i,j+1),H.height(field,i+1,j+1)
 local s,t=u-i,v-j
 local first=s+t<=1
 local height=if first then a+(b-a)*s+(c-a)*t else d+(c-d)*(1-s)+(b-d)*(1-t)
 if withGradient then
  return height,(if first then b-a else d-c)*field.columns/width,(if first then c-a else d-b)*field.rows/depth
 end
 return height
end
-- Resize around the world center. Resample elevation at normalized grid
-- positions and use nearest cells for discrete materials and water levels.
function H.resize(field,width,depth,newWidth,newDepth)
 local resized=H.new(newWidth,newDepth)
 resized.traction=field.traction and table.clone(field.traction)
 resized.speed=field.speed and table.clone(field.speed)
 for key,color in field.markings or {} do
  if H.markingCell(key,newWidth,newDepth) then
   resized.markings=resized.markings or {}
   resized.markings[key]=color
  end
 end
 if resized.columns==field.columns and resized.rows==field.rows then
  resized.heights=table.clone(field.heights)
  resized.paint=field.paint and table.clone(field.paint)
  resized.water=field.water and table.clone(field.water)
  resized.tractionCells=field.tractionCells and table.clone(field.tractionCells)
  resized.speedCells=field.speedCells and table.clone(field.speedCells)
  return resized
 end
 for z=0,resized.rows do
  for x=0,resized.columns do
   local height=H.sample(field,width,depth,(x/resized.columns-.5)*width,(z/resized.rows-.5)*depth)
   resized.heights[H.index(resized,x,z)]=math.round(height*H.Unit)
  end
 end
 for _,layer in {"paint","water","tractionCells","speedCells"} do
  local values=field[layer]
  if values then
   local result=table.create(resized.columns*resized.rows)
   for z=0,resized.rows-1 do
    for x=0,resized.columns-1 do
     local oldX=math.floor((x+.5)*field.columns/resized.columns)
     local oldZ=math.floor((z+.5)*field.rows/resized.rows)
     result[z*resized.columns+x+1]=values[oldZ*field.columns+oldX+1]
    end
   end
   resized[layer]=result
  end
 end
 return resized
end
function H.brush(field,width,depth,point,mode,radius,strength,falloff,target,dt,remainder)
 local dx,dz=width/field.columns,depth/field.rows
 local dirty={}
 local nextValues={}
 local x0=math.max(0,math.ceil((point.X-radius+width/2)/dx))
 local x1=math.min(field.columns,math.floor((point.X+radius+width/2)/dx))
 local z0=math.max(0,math.ceil((point.Z-radius+depth/2)/dz))
 local z1=math.min(field.rows,math.floor((point.Z+radius+depth/2)/dz))
 for z=z0,z1 do for x=x0,x1 do
  local distance=math.sqrt((x*dx-width/2-point.X)^2+(z*dz-depth/2-point.Z)^2)
  if distance<=radius then
   local weight=if falloff==0 then 1 else math.clamp((1-distance/radius)/falloff,0,1)
   local index=H.index(field,x,z)
   local current=field.heights[index]
   local value
   if mode=="Raise" or mode=="Lower" then
    value=current+(if mode=="Raise" then 1 else -1)*strength*dt*weight*H.Unit
   else
    local desired=target*H.Unit
    if mode=="Carve" then desired=math.min(desired,current) end
    if mode=="Smooth" then
     desired=(field.heights[H.index(field,math.max(0,x-1),z)]
      +field.heights[H.index(field,math.min(field.columns,x+1),z)]
      +field.heights[H.index(field,x,math.max(0,z-1))]
      +field.heights[H.index(field,x,math.min(field.rows,z+1))])/4
    end
    value=current+(desired-current)*math.clamp(dt*strength*.3*weight,0,1)
   end
   local exact=math.clamp(value+(remainder and remainder[index] or 0),H.MinHeight*H.Unit,H.MaxHeight*H.Unit)
   value=math.round(exact)
   if remainder then remainder[index]=exact-value end
   if value~=current then
    nextValues[index]=value
    for j=math.max(0,z-1),math.min(z,field.rows-1) do
     for i=math.max(0,x-1),math.min(x,field.columns-1) do
      local cx,cz=math.floor(i/H.Chunk),math.floor(j/H.Chunk)
      dirty[cz*field.columns+cx]={cx,cz}
     end
    end
   end
  end
 end end
 for index,value in nextValues do field.heights[index]=value end
 return dirty
end
function H.pick(field,width,depth,origin,direction)
 if not origin then return nil end
 local start,finish=0,4000
 for _,axis in {{origin.X,direction.X,width/2},{origin.Z,direction.Z,depth/2},{origin.Y,direction.Y,H.MaxHeight+1}} do
  local p,v,half=table.unpack(axis)
  if math.abs(v)<1e-7 then if math.abs(p)>half then return nil end
  else
   local a,b=(-half-p)/v,(half-p)/v
   start=math.max(start,math.min(a,b));finish=math.min(finish,math.max(a,b))
  end
 end
 if finish<=start then return nil end
 local function difference(t)
  local p=origin+direction*t
  return p.Y-H.sample(field,width,depth,p.X,p.Z)
 end
 local size=if field then math.min(width/field.columns,depth/field.rows) else 6
 local stride=size*.35/math.max(math.abs(direction.X),math.abs(direction.Z),.01)
 local previous=start
 while previous<finish do
  local nextPoint=math.min(finish,previous+stride)
  if difference(previous)>=0 and difference(nextPoint)<=0 then
   for _=1,10 do
    local mid=(previous+nextPoint)/2
    if difference(mid)>0 then previous=mid else nextPoint=mid end
   end
   local p=origin+direction*nextPoint
   return Vector3.new(p.X,H.sample(field,width,depth,p.X,p.Z),p.Z)
  end
  previous=nextPoint
 end
 return nil
end
return H
