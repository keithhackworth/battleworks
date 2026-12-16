-- Viewport picking independent of Workspace/current camera and native gizmos.
local Math={}
local Geometry=require(script.Parent.WorldObjectGeometry)
local resizeAxes={ResizeX=1,ResizeY=2,ResizeZ=3,ScaleX=1,ScaleY=2,ScaleZ=3}
local moveAxes={MoveX=1,MoveY=2,MoveZ=3}
function Math.resizeAxis(kind)return resizeAxes[kind]end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
function Math.rotationBasis(base,kind,world)
 -- Handles use the complete object frame, not Euler component axes (which
 -- coincide at yaw=90). Numeric fields retain the existing XYZ Euler format.
 local right,up,back=Geometry.axes(if world then {0,0,0} else base.rotation)
 if kind=="RotatePitch" then return up,back,right end
 if kind=="RotateRoll" then return right,up,back end
 return right,back,up
end
local function rotate(rotation,axis,angle,world)
 local right,up,back=Geometry.axes(rotation)
 local c,s=math.cos(angle),math.sin(angle)
 if world then
  local degrees={0,0,0};degrees[axis]=math.deg(angle)
  local x,y,z=Geometry.axes(degrees)
  local function apply(v) return x*v.X+y*v.Y+z*v.Z end
  right,up,back=apply(right),apply(up),apply(back)
 elseif axis==1 then up,back=up*c+back*s,back*c-up*s
 elseif axis==2 then right,back=right*c-back*s,right*s+back*c
 else right,up=right*c+up*s,up*c-right*s end
 -- Convert the composed frame back to the existing Rx * Ry * Rz schema.
 -- atan2 avoids asin precision loss close to +/-90deg; singular frames have
 -- multiple equivalent Euler triples, so use roll=0 at that boundary.
 return Geometry.rotation(right,up,back)
end
-- AbsolutePosition uses core-safe GUI coordinates; GetMouseLocation does not.
-- GetInsetArea(None).Min is the fullscreen origin in that GUI coordinate space.
function Math.guiPoint(screenPoint,screenOrigin) return screenPoint+screenOrigin end
function Math.cameraPitch(pitch,focusY,distance)
 -- Reach eye level without putting the private camera beneath the base floor.
 local minimum=math.asin(math.clamp((1.5-focusY)/distance,-.999,.999))
 return math.clamp(pitch,minimum,1.5)
end
function Math.cameraPan(frame,size,delta,distance,fov)
 -- Keep distant views and short windows from magnifying small drags.
 local scale=math.min(distance,500)*math.tan(math.rad(fov)/2)/math.max(size.Y,240)
 return (frame.RightVector*(-delta.X)+frame.UpVector*delta.Y)*scale
end
function Math.project(frame,size,point,fov)
 if size.X<1 or size.Y<1 then return nil end
 local p=frame:PointToObjectSpace(point)
 local depth=-p.Z
 if depth<=.0001 then return nil end
 local t=math.tan(math.rad(fov)/2)
 return Vector2.new((1+p.X/(depth*t*size.X/size.Y))*size.X/2,(1-p.Y/(depth*t))*size.Y/2),depth
end
function Math.ray(frame,size,pixel,fov)
 if size.X<1 or size.Y<1 then return nil end
 local t=math.tan(math.rad(fov)/2)
 local v=Vector3.new((pixel.X/size.X*2-1)*size.X/size.Y*t,(1-pixel.Y/size.Y*2)*t,-1)
 return frame.Position,frame:VectorToWorldSpace(v).Unit
end
function Math.blockHit(frame,size,origin,direction)
 local o=frame:PointToObjectSpace(origin)
 local d=frame:VectorToObjectSpace(direction)
 local near,far=0,5000
 for _,axis in {"X","Y","Z"} do
  local half=size[axis]/2
  if math.abs(d[axis])<1e-8 then
   if math.abs(o[axis])>half then return nil end
  else
   local a,b=(-half-o[axis])/d[axis],(half-o[axis])/d[axis]
   near=math.max(near,math.min(a,b))
   far=math.min(far,math.max(a,b))
   if near>far then return nil end
  end
 end
 return near
end
function Math.ground(origin,direction,height)
 if not origin or math.abs(direction.Y)<.00001 then return nil end
 local distance=((height or 0)-origin.Y)/direction.Y
 if distance<=0 then return nil end
 return origin+direction*distance
end
function Math.dragPoint(kind,base,origin,direction,camera,pivot,world,localMove)
 local center=pivot or Vector3.new(table.unpack(base.position))
 local index=Math.resizeAxis(kind) or (localMove and moveAxes[kind])
 if not index and kind~="MoveY" and kind:sub(1,6)~="Rotate" then return Math.ground(origin,direction,center.Y) end
 local n
 if index then
  local axes={Geometry.axes(base.rotation)}
  local axis=axes[index]
  n=camera.LookVector-axis*dot(camera.LookVector,axis)
 elseif kind=="MoveY" then n=Vector3.new(camera.LookVector.X,0,camera.LookVector.Z) else local _,_,normal=Math.rotationBasis(base,kind,world);n=normal end
 local den=dot(direction,n)
 if math.abs(den)<.00001 then return nil end
 local distance=dot(center-origin,n)/den
 return if distance>0 then origin+direction*distance else nil
end
function Math.transform(base,kind,startPoint,point,snap,grid,pivot,world,localMove,anchorOpposite)
 local copy={position=table.clone(base.position),rotation=table.clone(base.rotation),scale=base.scale}
 if base.stretch then copy.stretch=table.clone(base.stretch) end
 local function quantize(n) return if snap then math.round(n/grid)*grid else n end
 local index=Math.resizeAxis(kind)
 if index then
  local axes={Geometry.axes(base.rotation)}
  local unit=base.bounds[index]*base.scale
  copy.stretch=copy.stretch or {1,1,1}
  local old=unit*copy.stretch[index]
  local change=dot(point-startPoint,axes[index])
  copy.stretch[index]=math.clamp(quantize(old+change*(if anchorOpposite then 1 else 2))/unit,.001,1000)
  if anchorOpposite then
   local shift=(unit*copy.stretch[index]-old)/2
   local axis=axes[index]
   copy.position[1]+=axis.X*shift
   copy.position[2]+=(axis.Y-math.abs(axis.Y))*shift
   copy.position[3]+=axis.Z*shift
  end
 elseif localMove and moveAxes[kind] then
  local axis=({Geometry.axes(base.rotation)})[moveAxes[kind]]
  local shift=axis*quantize(dot(point-startPoint,axis))
  copy.position={base.position[1]+shift.X,base.position[2]+shift.Y,base.position[3]+shift.Z}
 elseif kind=="MoveY" then copy.position[2]=quantize(base.position[2]+point.Y-startPoint.Y)
 elseif kind=="Move" or kind=="MoveX" or kind=="MoveZ" then
  if kind~="MoveZ" then copy.position[1]=quantize(base.position[1]+point.X-startPoint.X) end
  if kind~="MoveX" then copy.position[3]=quantize(base.position[3]+point.Z-startPoint.Z) end
 elseif kind:sub(1,6)=="Rotate" then
  local u,v=Math.rotationBasis(base,kind,world)
  local center=pivot or Vector3.new(table.unpack(base.position))
  local a,b=startPoint-center,point-center
  local delta=math.deg(math.atan2(dot(b,v),dot(b,u))-math.atan2(dot(a,v),dot(a,u)))
  local axis=if kind=="RotatePitch" then 1 elseif kind=="RotateRoll" then 3 else 2
  if axis==2 then delta=-delta end
  delta=if snap then math.round(delta/15)*15 else delta
  if math.abs(delta)>1e-8 then copy.rotation=rotate(base.rotation,axis,math.rad(delta),world) end
 elseif kind=="Scale" then
  local center=pivot or Vector3.new(table.unpack(base.position))
  local old=math.max(.01,(startPoint-center).Magnitude)
  copy.scale=math.clamp(base.scale*(point-center).Magnitude/old,.001,1000)
 end
 return copy
end
return Math
