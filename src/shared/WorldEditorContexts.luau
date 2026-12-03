-- Converts an editor's resolved working document into sparse authoring edits.
local Authoring=require(script.Parent.WorldAuthoring)
local State=require(script.Parent.WorldEditorState)
local Copy,Equal=State.copy,State.equal
local Contexts={}
local kinds={"objects","spawns","markers","objectives"}

local function lists(doc)
 return {objects=doc.objects,spawns=doc.spawns,markers=doc.gameplay.markers or {},objectives=doc.gameplay.objectives or {}}
end

local function index(doc)
 local result={}
 for _,kind in kinds do for _,entry in lists(doc)[kind] do result[entry.id]={kind=kind,entry=entry} end end
 return result
end

local function sorted(map)
 local keys={}
 for key in map do table.insert(keys,key) end
 table.sort(keys)
 return keys
end

local function patch(target,path,value,inherited)
 target[path]=if Equal(value,inherited) then nil else {path=path,op=if value==nil then "clear" else "set",value=Copy(value)}
end

local function changes(target,kind,base,old,new)
 local roots,groups=Authoring.fields(kind,base)
 for root in groups do roots[root]=true end
 for root in roots do
  local value,prior,inherited=new[root],old[root],base[root]
  if Equal(value,prior) then continue end
  local children=groups[root]
  if type(value)=="table" and not next(value) and prior==nil then
   patch(target,root,value,inherited)
   continue
  end
  local axes=Authoring.axes(root)
  if axes and not target[root] then
   for key,axis in axes do
    local current=value and value[axis] or 1
    local former=prior and prior[axis] or 1
    if current~=former then patch(target,root.."."..key,current,inherited and inherited[axis] or 1) end
   end
   continue
  end
  local asRecord=children and not target[root] and type(value)=="table" and (prior==nil or type(prior)=="table")
  if asRecord then
   for key in value do if not children[key] then asRecord=false;break end end
   for key in prior or {} do if not children[key] then asRecord=false;break end end
  end
  if asRecord then
   for leaf in children do
    local item=value[leaf]
    if not Equal(item,prior and prior[leaf]) then patch(target,root.."."..leaf,item,inherited and inherited[leaf]) end
   end
  else
   for path in target do if path:sub(1,#root+1)==root.."." then target[path]=nil end end
   patch(target,root,value,inherited)
  end
 end
end

function Contexts.find(envelope,id)
 for index,game in envelope.games do if game.id==id then return game,index end end
end

function Contexts.resolve(global,game)
 if not game then return Copy(global) end
 return (Authoring.resolve({authoringVersion=1,global=global,games={game}},game.id))
end

function Contexts.capture(global,game,edited)
 local baseline=Contexts.resolve(global,game)
 local base,old,current=index(global),index(baseline),index(edited)
 local result=Copy(game)
 local excluded,overrides={},{}
 for _,id in game.exclusions or {} do excluded[id]=true end
 for _,row in game.overrides or {} do
  local properties={}
  for _,operation in row.properties do properties[operation.path]=Copy(operation) end
  overrides[row.id]=properties
 end
 for id,source in base do
  local item,previous=current[id],old[id]
  if not item then excluded[id]=true;continue end
  assert(previous and item.kind==source.kind,"Restore excluded objects before editing them.")
  local properties=overrides[id] or {}
  changes(properties,source.kind,source.entry,previous.entry,item.entry)
  if next(properties) then overrides[id]=properties else overrides[id]=nil end
 end
 result.exclusions=sorted(excluded)
 result.overrides={}
 for _,id in sorted(overrides) do
  local properties={}
  for _,path in sorted(overrides[id]) do table.insert(properties,overrides[id][path]) end
  table.insert(result.overrides,{id=id,properties=properties})
 end
 result.additions={}
 local draftLists=lists(edited)
 for _,kind in kinds do
  local additions={}
  for _,entry in draftLists[kind] do if not base[entry.id] then table.insert(additions,Copy(entry)) end end
  if #additions>0 then result.additions[kind]=additions end
 end
 return result
end

function Contexts.restoreProperty(game,id,path)
 for i,row in game.overrides or {} do
  if row.id~=id then continue end
  for j=#row.properties,1,-1 do
   if not path or row.properties[j].path==path then table.remove(row.properties,j) end
  end
  if #row.properties==0 then table.remove(game.overrides,i) end
  return
 end
end

-- Duplicating a game allocates fresh local identities and remaps local references.
function Contexts.duplicate(game,id,name,nextId)
 local result=Copy(game)
 result.id,result.name=id,name
 local remap={}
 for _,kind in kinds do
  for _,entry in (result.additions or {})[kind] or {} do
   local old=entry.id
   entry.id=nextId()
   remap[old]=entry.id
  end
 end
 local function rewrite(value)
  for key,child in value do
   if type(child)=="table" then rewrite(child)
   elseif type(child)=="string" and remap[child] and (type(key)=="number" or key=="parent" or key=="checkpointId" or key=="objectId") then
    value[key]=remap[child]
   end
  end
 end
 for _,kind in kinds do
  for _,entry in (result.additions or {})[kind] or {} do
   if entry.modeId==game.id then entry.modeId=id end
   if entry.attachment then rewrite(entry.attachment) end
   if entry.durability and entry.durability.linked then rewrite(entry.durability.linked) end
   if entry.sound and entry.sound.targets then rewrite(entry.sound.targets) end
   if entry.properties and entry.properties.checkpointId then rewrite(entry.properties) end
   if entry.objectId then rewrite(entry) end
  end
 end
 for _,targets in result.bindings or {} do rewrite(targets) end
 for _,row in result.overrides or {} do
  for _,operation in row.properties do
   local path,value=operation.path,operation.value
   if path=="modeId" and value==game.id then operation.value=id
   elseif path=="objectId" or path=="attachment.parent" or path=="properties.checkpointId" then
    operation.value=remap[value] or value
   elseif type(value)=="table" then
    if path=="attachment" or path=="properties" or path=="durability.linked" or path=="sound.targets" then rewrite(value)
    elseif path=="durability" and value.linked then rewrite(value.linked)
    elseif path=="sound" and value.targets then rewrite(value.targets) end
   end
  end
 end
 return result
end

return Contexts
