-- Compare automatically copied GLB surfaces with the loaded Roblox mesh.
-- Authored colliders and explicit per-asset alignments are handled by the catalog.
local Visual=require(game.ReplicatedStorage.Shared.AssetGeometry)
local Alignment={version=3}
local minimumNormalDot=math.cos(math.rad(25))

local function point(p,axes)
 local x,z=axes[1],axes[3]
 return {math.sign(x)*p[math.abs(x)],p[2],math.sign(z)*p[math.abs(z)]}
end

function Alignment.apply(profile,axes)
 local reflected=(if math.abs(axes[1])==3 then -1 else 1)*math.sign(axes[1]*axes[3])<0
 local function faces(source)
  local result={}
  for i,f in source do
   result[i]={point(f[1],axes),point(f[if reflected then 3 else 2],axes),point(f[if reflected then 2 else 3],axes)}
  end
  return result
 end
 local result=table.clone(profile)
 result.sourceSize={profile.sourceSize[math.abs(axes[1])],profile.sourceSize[2],profile.sourceSize[math.abs(axes[3])]}
 result.faces=faces(profile.faces)
 if profile.walls then result.walls=faces(profile.walls) end
 if profile.snap then
  result.snap={faces=faces(profile.snap.faces or {}),segments={}}
  for i,segment in profile.snap.segments or {} do
   result.snap.segments[i]={point(segment[1],axes),point(segment[2],axes)}
  end
 end
 return result
end

-- Exact equality of the normalized collision primitives (including underside
-- heights), independent of triangle order and cyclic vertex order.
local function geometryKey(profile,axes)
 local aligned=Alignment.apply(profile,axes)
 local function vertex(p)
  return string.format("%.17g,%.17g,%.17g",p[1]+0,p[2]+0,p[3]+0)
 end
 local keys={}
 for kind,faces in {top=aligned.faces,wall=aligned.walls or {},snap=aligned.snap and aligned.snap.faces or {}} do
  for index,face in faces do
   local a,b,c=vertex(face[1]),vertex(face[2]),vertex(face[3])
   local first=1
   if b<a and b<c then first=2 elseif c<a and c<b then first=3 end
   local key=if first==2 then b..";"..c..";"..a elseif first==3 then c..";"..a..";"..b else a..";"..b..";"..c
   table.insert(keys,kind..":"..key..":"..tostring(kind=="top" and aligned.bases and aligned.bases[index]))
  end
 end
 for _,segment in (aligned.snap and aligned.snap.segments or {}) do
  local a,b=vertex(segment[1]),vertex(segment[2])
  table.insert(keys,if a<b then a..";"..b else b..";"..a)
 end
 table.sort(keys)
 return table.concat(aligned.sourceSize,",").."|"..table.concat(keys,"|")
end

function Alignment.choose(profile,size,hit)
 local samples={}
 local stride=math.max(1,math.ceil(#profile.faces/96))
 for i=1,#profile.faces,stride do
  local a,b,c=table.unpack(profile.faces[i])
  table.insert(samples,{center={(a[1]+b[1]+c[1])/3,(a[2]+b[2]+c[2])/3,(a[3]+b[3]+c[3])/3},a=a,b=b,c=c})
 end
 local current,best,winner=0,-1,nil
 local candidates={}
 for _,order in {{1,3},{3,1}} do
  local sourceSize={profile.sourceSize[order[1]],profile.sourceSize[2],profile.sourceSize[order[2]]}
  if not pcall(Visual.checkFaceProfile,size,{fit="faces",sourceSize=sourceSize}) then continue end
  for _,sx in {1,-1} do for _,sz in {1,-1} do
   local axes={sx*order[1],2,sz*order[2]}
   local score=0
   for _,sample in samples do
    local a,b,c=point(sample.a,axes),point(sample.b,axes),point(sample.c,axes)
    local ab=Vector3.new((b[1]-a[1])*size.X,(b[2]-a[2])*size.Y,(b[3]-a[3])*size.Z)
    local ac=Vector3.new((c[1]-a[1])*size.X,(c[2]-a[2])*size.Y,(c[3]-a[3])*size.Z)
    local normal=ab:Cross(ac).Unit
    if normal.Y<0 then normal=normal*-1 end
    if hit(point(sample.center,axes),normal) then score+=1 end
   end
   if axes[1]==1 and axes[3]==3 then current=score end
   table.insert(candidates,{axes=axes,score=score})
   if score>best then best,winner=score,axes end
  end end
 end
 local total=#samples
 local margin=math.max(3,total*.06)
 local runnerUp,distinct,equivalent=-1,-1,0
 local signature
 for _,candidate in candidates do
  if candidate.axes==winner then continue end
  runnerUp=math.max(runnerUp,candidate.score)
  if best-candidate.score<margin then
   signature=signature or geometryKey(profile,winner)
   if geometryKey(profile,candidate.axes)==signature then equivalent+=1;continue end
  end
  distinct=math.max(distinct,candidate.score)
 end
 local details=string.format("current %d/%d, best %d/%d, runner-up %d/%d, distinct runner-up %d/%d",
  current,total,math.max(best,0),total,math.max(runnerUp,0),total,math.max(distinct,0),total)
 if not winner then return nil,"Native bounds do not match the source dimensions ("..details..")","bounds-mismatch" end
 if best<math.max(4,total*.22) then return nil,"Insufficient native surface coverage ("..details..")","low-coverage" end
 if distinct>=0 and best-distinct<margin then
  return nil,"Native collision alignment is ambiguous: distinct transforms fit the samples equally well ("..details..")","ambiguous"
 end
 return winner,details,if equivalent>0 then "symmetric" elseif winner[1]==1 and winner[3]==3 then "verified" else "corrected"
end

function Alignment.inspect(model,profile)
 local world=Instance.new("WorldModel");world.Name="BattleWorksCollisionAlignment"
 local parent=model.Parent
 local parts=Visual.parts(model)
 local query={}
 local ok,axes,details,status=pcall(function()
  for i,p in parts do query[i]=p.CanQuery;p.CanQuery=true end
  model.Parent=world;world.Parent=workspace
  local frame,size=Visual.measure(model)
  local params=RaycastParams.new()
  params.FilterType=Enum.RaycastFilterType.Include;params.FilterDescendantsInstances=parts;params.RespectCanCollide=false
  local reach=math.max(.0001,size.Y*.025)
  local up=frame.UpVector*reach
  return Alignment.choose(profile,size,function(p,normal)
   local localPoint=Vector3.new(p[1]*size.X,p[2]*size.Y,p[3]*size.Z)
   local result=world:Raycast(frame:PointToWorldSpace(localPoint)+up,up*-2,params)
   return result~=nil and result.Normal:Dot(frame:VectorToWorldSpace(normal))>=minimumNormalDot
  end)
 end)
 model.Parent=parent
 for i,p in parts do p.CanQuery=query[i] end
 world:Destroy()
 if not ok then return nil,"Native collision alignment probe failed: "..tostring(axes),"probe-failed" end
 return axes,details,status
end

return Alignment
