-- One authored surface can be rendered as a cached Roblox mesh or as right
-- triangles. The fallback shares the exact vertices and needs no asset IDs.
local Surface={}
local pending={}
local templates={}
local editableSources={}
local v=Vector3.new

local prepared=false
local function bounds(points)
 local low,high=points[1],points[1]
 for _,p in points do
  low=v(math.min(low.X,p.X),math.min(low.Y,p.Y),math.min(low.Z,p.Z))
  high=v(math.max(high.X,p.X),math.max(high.Y,p.Y),math.max(high.Z,p.Z))
 end
 return (low+high)/2,high-low
end

local function triangle(detail,name,a,b,c,color,anchor)
 local ab,ac,bc=b-a,c-a,c-b
 if ab:Dot(ab)>ac:Dot(ac) and ab:Dot(ab)>bc:Dot(bc) then c,a=a,c
 elseif ac:Dot(ac)>bc:Dot(bc) then a,b=b,a end
 ab,ac,bc=b-a,c-a,c-b
 local normal=ac:Cross(ab)
 if normal.Magnitude<.001 then return end
 local right,back=normal.Unit,bc.Unit
 local up=back:Cross(right)
 local h=math.abs(ab:Dot(up))
 local function half(center,x,z,length)
  if length<.005 then return end
  local face=detail(name,v(.006,h,length),color,anchor,CFrame.fromMatrix(center+x*.003,x,up,z),"WedgePart")
  face.CastShadow=false
 end
 half((a+b)/2,right,back,math.abs(ab:Dot(back)))
 half((a+c)/2,right*-1,back*-1,math.abs(ac:Dot(back)))
end

function Surface.build(detail,name,points,faces,color,anchor)
 local center,size=bounds(points)
 local host=detail(name,size,color,anchor,CFrame.new(center),templates[name])
 if templates[name] then return host end
 host.LocalTransparencyModifier=1
 host.CastShadow=false
 if not prepared then pending[name]={points=points,faces=faces,center=center} end
 for _,face in faces do
  for i=2,#face-1 do triangle(detail,name.."Facet",points[face[1]],points[face[i]],points[face[i+1]],color,anchor) end
 end
 return host
end

-- Studio gallery can request native meshes after the fallback has registered
-- its surfaces. Mesh generation yields here, never in ordinary tank assembly.
function Surface.prepareStudio()
 if prepared then return end
 prepared=true
 local assets=game:GetService("AssetService")
 for name,data in pending do
  local mesh
  local ok,template=pcall(function()
   mesh=assets:CreateEditableMesh()
   if not mesh then return nil end
   local ids={}
   for i,p in data.points do ids[i]=mesh:AddVertex(p-data.center) end
   for _,face in data.faces do
    for i=2,#face-1 do
     local a,b,c=data.points[face[1]],data.points[face[i]],data.points[face[i+1]]
     local vector=(b-a):Cross(c-a)
     if vector.Magnitude>.001 then
      local normal=mesh:AddNormal(vector.Unit)
      local t=mesh:AddTriangle(ids[face[1]],ids[face[i]],ids[face[i+1]])
      mesh:SetFaceNormals(t,{normal,normal,normal})
     end
    end
   end
   local part=assets:CreateMeshPartAsync(Content.fromObject(mesh),{CollisionFidelity=Enum.CollisionFidelity.Box})
   part.DoubleSided=true
   return part
  end)
  if ok and template then
   templates[name]=template
   editableSources[name]=mesh
  elseif mesh then mesh:Destroy() end
 end
 table.clear(pending)
end
return Surface
