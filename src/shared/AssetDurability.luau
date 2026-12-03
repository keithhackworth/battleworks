local Data=require(script.Parent.ArenaData)
local Durability={}
Durability.behaviors={"Remove","DisableSupport","Replace","ReleaseSections"}
Durability.visibility={"Hidden","All","TeamA","TeamB","Nearby","Detected"}
Durability.sources={"Projectile","Collision","Environment","Explosion"}

function Durability.validate(settings,maximum)
 Data.keys(settings,{initialHealth=true,resistance=true,sources=true,behavior=true,replacement=true,linked=true,
  visibility=true,visibilityRange=true,bunnyHealth=true,objective=true,restoreHealth=true})
 for _,key in {"initialHealth","restoreHealth"} do
  local value=settings[key]
  assert(value==nil or (Data.finite(value) and value>0 and value<=maximum),key.." must be positive and at most maximum health")
 end
 assert(settings.resistance==nil or (Data.finite(settings.resistance) and settings.resistance>=0 and settings.resistance<=100),"Resistance must be 0–100%")
 assert(settings.behavior==nil or table.find(Durability.behaviors,settings.behavior),"Invalid destruction behavior")
 assert((settings.behavior=="Replace")== (type(settings.replacement)=="string"),"Replacement requires an asset catalog path")
 assert(settings.visibility==nil or table.find(Durability.visibility,settings.visibility),"Invalid health visibility")
 assert(settings.visibilityRange==nil or (Data.finite(settings.visibilityRange) and settings.visibilityRange>=1 and settings.visibilityRange<=1000),"Visibility range must be 1–1000 studs")
 for _,id in {"bunnyHealth","objective"} do
  assert(settings[id]==nil or type(settings[id])=="boolean","Invalid "..id.." setting")
 end
 if settings.sources then
  Data.ids(settings.sources,4)
  for _,source in settings.sources do assert(table.find(Durability.sources,source),"Invalid asset damage source") end
 end
 if settings.linked then
  Data.array(settings.linked,32)
  local seen={}
  for _,id in settings.linked do
   assert(type(id)=="string" and #id<=64 and id:match("^[A-Za-z][A-Za-z0-9_-]*$") and not seen[id],"Invalid or repeated linked section ID")
   seen[id]=true
  end
 end
end

function Durability.validateLinks(objects)
 local entries,visiting,visited={},{},{}
 for _,entry in objects do entries[entry.id]=entry end
 local function visit(entry)
  assert(not visiting[entry.id],"Circular destruction link at "..entry.id)
  if visited[entry.id] then return end
  visiting[entry.id]=true
  for _,id in (entry.durability or {}).linked or {} do
   local target=entries[id]
   assert(target and target.destructible,"Missing or indestructible linked section "..id)
   visit(target)
  end
  visiting[entry.id]=nil;visited[entry.id]=true
 end
 for _,entry in objects do if entry.destructible then visit(entry) end end
end

return Durability
