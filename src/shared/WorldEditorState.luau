local Markers=require(script.Parent.GameplayMarkers)
-- Pure authoring state. No services, gameplay physics, filesystem or UI side effects.
local Audio=require(script.Parent.WorldSound)
local State={}; State.__index=State
local function copy(v)
 if type(v)~="table" then return v end
 local out={}; for k,n in v do out[k]=copy(n) end; return out
end
local function equal(a,b)
 if type(a)~=type(b) then return false end
 if type(a)~="table" then return a==b end
 for k,v in a do if not equal(v,b[k]) then return false end end
 for k in b do if a[k]==nil then return false end end
 return true
end
State.copy=copy
function State.new(document)
 return setmetatable({document=copy(document),saved=copy(document),selection={},pins={},past={},future={},grid=1,snap=true,limit=100},State)
end
State.equal=equal
function State:dirty() return not equal(self.document,self.saved) end
function State:markSaved(document) self.document=copy(document or self.document); self.saved=copy(self.document) end
function State:snapshot()
 return {document=copy(self.document),selection=copy(self.selection),pins=copy(self.pins),
  scoped=self.historyCodec and self.historyCodec.encode(self.document)}
end
function State:restore(snapshot) self.document=copy(snapshot.document); self.selection=copy(snapshot.selection);self.pins=copy(snapshot.pins or {}) end
function State:record(before, deferNotify)
 local current=self.historyCodec and self.historyCodec.encode(self.document)
 if if current then equal(before.scoped,current) else equal(before.document,self.document) then return false end
 table.insert(self.past,{document=if self.historyCodec then nil else copy(before.document),scoped=copy(before.scoped),pins=copy(before.pins or {})}); if #self.past>self.limit then table.remove(self.past,1) end
 self.historyVersion=(self.historyVersion or 0)+1
 table.clear(self.future); if self.onChange and not deferNotify then self.onChange() end; return true
end
function State:change(fn)
 local before=self:snapshot(); local ok,err=pcall(fn)
 if not ok then self:restore(before); error(err,0) end
 self:record(before)
end
function State:restoreHistory(snapshot)
 self.document=if self.historyCodec then self.historyCodec.decode(snapshot.scoped) else copy(snapshot.document)
 self.pins=copy(snapshot.pins or {})
 local savedSequence=self.saved.gameplay and self.saved.gameplay.nextInstance
 local sequence=self.document.gameplay and self.document.gameplay.nextInstance
 if savedSequence and savedSequence>(sequence or 0) then
  self.document.gameplay=self.document.gameplay or {}
  self.document.gameplay.nextInstance=savedSequence
 end
 -- Keep the user's present selection; history never selects an old object.
 for id in self.selection do if not self:find(id) then self.selection[id]=nil end end
end
local function historySnapshot(state)
 return {document=if state.historyCodec then nil else copy(state.document),pins=copy(state.pins),
  scoped=state.historyCodec and state.historyCodec.encode(state.document)}
end
function State:undo()
 local snapshot=table.remove(self.past); if not snapshot then return false end
 table.insert(self.future,historySnapshot(self)); self:restoreHistory(snapshot);self.historyVersion=(self.historyVersion or 0)+1; if self.onChange then self.onChange() end; return true
end
function State:redo()
 local snapshot=table.remove(self.future); if not snapshot then return false end
 table.insert(self.past,historySnapshot(self)); self:restoreHistory(snapshot);self.historyVersion=(self.historyVersion or 0)+1; if self.onChange then self.onChange() end; return true
end
function State:find(id)
 for _,entry in self.document.objects do if entry.id==id then return entry,false end end
 for _,entry in self.document.spawns do if entry.id==id then return entry,true end end
 for _,entry in Markers.list(self.document) do if entry.id==id then return entry,true end end
end
function State:select(id,extend)
 if not extend then self.selection={} end
 if id and self:find(id) then self.selection[id]=not (extend and self.selection[id]) or nil end
end
function State:snapValue(value) return if self.snap then math.round(value/self.grid)*self.grid else value end
function State:nextId()
 if self.allocateId then return self.allocateId() end
 local n=math.max(self.nextInstance or 1,self.document.gameplay and self.document.gameplay.nextInstance or 1)
 for _,entry in self.document.objects do
  local number=tonumber(entry.id:match("^object_(%d+)$"))
  if number then n=math.max(n,number+1) end
 end
 for _,entry in Markers.list(self.document) do
  local number=tonumber(entry.id:match("^object_(%d+)$"))
  if number then n=math.max(n,number+1) end
 end
 while self:find("object_"..n) do n+=1 end
 self.nextInstance=n+1
 return "object_"..n
end
function State:sealInstanceSequence()
 self.document.gameplay=self.document.gameplay or {}
 self.document.gameplay.nextInstance=self.nextInstance
end
function State.defaultSolid(item)
 return not item.zone and not Audio.isAsset(item.model) and type(item.collider)=="table"
end
function State:add(item,position,bounds,scale,deferHistory,placement)
 assert(#self.document.objects<512,"Object limit: 512")
 local id=self:nextId()
 local function insert()
  self:sealInstanceSequence()
  local entry=if placement then copy(placement) else {type=item.id,asset=item.model,
   position={self:snapValue(position[1]),0,self:snapValue(position[3])},rotation={0,0,0},
   scale=scale or item.defaultScale or 1,solid=State.defaultSolid(item),destructible=item.destructible or false,
   hp=item.hp or 100,bounds=copy(bounds or item.size)}
  entry.id=id
  if not placement and Audio.isAsset(item.model) then entry.sound=copy(Audio.Default) end
  table.insert(self.document.objects,entry)
  self.selection={[id]=true}
 end
 if deferHistory then insert() else self:change(insert) end
 return id
end
function State:addStart(position,elevation)
 local used={};for _,p in self.document.spawns do used[p.slot]=true end
 local slot=1;while used[slot] do slot+=1 end
 assert(slot<=5,"All five starting positions are placed; move or delete an existing area")
 local id=if self.allocateId then self.allocateId() else "start_"..slot;local suffix=1
 while self:find(id) do suffix+=1;id="start_"..slot.."_"..suffix end
 self:change(function()
  table.insert(self.document.spawns,{id=id,slot=slot,position={self:snapValue(position.X),0,self:snapValue(position.Z)},heading=0,elevation=elevation})
  self.selection={[id]=true}
 end)
 return id
end
function State:addMarker(kind,position,elevation)
 local id=self:nextId()
 self:change(function()
  self:sealInstanceSequence()
  local gameplay=self.document.gameplay
  gameplay.markers=gameplay.markers or {}
  local marker=Markers.new(kind,id,self:snapValue(position.X),self:snapValue(position.Z))
  if elevation and Markers.types[kind].fields.elevation then marker.properties.elevation=elevation end
  table.insert(gameplay.markers,marker)
  self.selection={[id]=true}
 end)
 return id
end

function State:preserveInstanceSequence()
 if self.allocateId then return end
 local id=self:nextId()
 self.nextInstance=tonumber(id:match("%d+"))
 self:sealInstanceSequence()
end

function State:delete()
 self:change(function()
  self:preserveInstanceSequence()
  for id in self.selection do local p,spawn=self:find(id);assert(not spawn or p.slot or p.kind,"Legacy tank spawns cannot be deleted") end
  local markers=Markers.list(self.document)
  for i=#markers,1,-1 do if self.selection[markers[i].id] then table.remove(markers,i) end end
  local objectives=self.document.gameplay and self.document.gameplay.objectives or {}
  for i=#objectives,1,-1 do if self.selection[objectives[i].objectId] then table.remove(objectives,i) end end
  for i=#self.document.spawns,1,-1 do if self.selection[self.document.spawns[i].id] then table.remove(self.document.spawns,i) end end
  for i=#self.document.objects,1,-1 do if self.selection[self.document.objects[i].id] then self.pins[self.document.objects[i].id]=nil;table.remove(self.document.objects,i) end end
  for _,object in self.document.objects do
   if object.attachment and self.selection[object.attachment.parent] then object.attachment=nil end
   if object.sound and object.sound.targets then
    for i=#object.sound.targets,1,-1 do if self.selection[object.sound.targets[i]] then table.remove(object.sound.targets,i) end end
   end
  end
  self.selection={}
 end)
end
function State:duplicate(inPlace)
 self:change(function()
  for id in self.selection do local p,spawn=self:find(id);assert(not spawn or p.kind,"Use Place tank start to add the next numbered area") end
  local originals={}; for _,o in self.document.objects do if self.selection[o.id] then table.insert(originals,copy(o)) end end
  assert(#self.document.objects+#originals<=512,"Object limit: 512")
  local markers=Markers.list(self.document)
  local duplicates={}
  for _,marker in markers do if self.selection[marker.id] then table.insert(duplicates,copy(marker)) end end
  self.selection={}
  for _,marker in duplicates do
   marker.id=self:nextId()
   if not inPlace then marker.position[1]+=self.grid end
   table.insert(markers,marker);self.selection[marker.id]=true
  end
  local ids={}
  for _,o in originals do
   local original=o.id;o.id=self:nextId();ids[original]=o.id
   if not inPlace then o.position[1]+=self.grid end
   table.insert(self.document.objects,o);self.selection[o.id]=true
  end
  if #originals+#duplicates>0 then self:sealInstanceSequence() end
  for _,o in originals do
   if o.attachment then o.attachment.parent=ids[o.attachment.parent] or o.attachment.parent end
   if o.sound and o.sound.targets then for i,id in o.sound.targets do o.sound.targets[i]=ids[id] or id end end
  end
 end)
end
function State:move(dx,dz)
 self:change(function() for id in self.selection do local o=self:find(id); if o then o.position[1]=self:snapValue(o.position[1]+dx); o.position[3]=self:snapValue(o.position[3]+dz) end end end)
end
function State:rotate(degrees)
 self:change(function() for id in self.selection do local o,spawn=self:find(id); if o then if spawn then o.heading=(o.heading+degrees)%360 else o.rotation[2]=(o.rotation[2]+degrees)%360 end end end end)
end
function State:scale(factor)
 assert(type(factor)=="number" and factor>0 and factor<1000,"Invalid scale factor")
 self:change(function() for id in self.selection do local o,spawn=self:find(id); if o and not spawn then o.scale=math.clamp(o.scale*factor,.001,1000) end end end)
end
return State
