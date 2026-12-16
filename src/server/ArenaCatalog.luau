local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Catalog={}
Catalog.__index=Catalog

local function identity(kind,id)
 assert((kind=="world" or kind=="mode" or kind=="game") and Data.id(id),"Invalid catalog identity")
end

local function checked(value)
 assert(value==nil or (type(value)=="table" and value.schemaVersion==1),"Unsupported Arena storage schema")
 return value
end

local function read(store,key)
 return checked(store:read(key))
end

local function update(store,key,callback)
 local result=store:update(key,function(current)
  return callback(Data.copy(checked(current)))
 end)
 assert(result,"Catalog update was not confirmed")
 return Data.copy(result)
end

function Catalog.memory()
 local records={}
 return {
  read=function(_,key)return Data.copy(records[key]) end,
  update=function(_,key,transform)
   local value=transform(Data.copy(records[key]))
   if value==nil then return nil end
   records[key]=Data.copy(value)
   return Data.copy(value)
  end,
 }
end

function Catalog.new(store,newVersion)
 assert(type(newVersion)=="function","A unique version generator is required")
 return setmetatable({store=store,newVersion=newVersion},Catalog)
end

function Catalog:gameTypes()
 local registry=read(self.store,"gameTypes")
 return registry and registry.entries or {}
end

function Catalog:updateGameTypes(change)
 return update(self.store,"gameTypes",function(registry)
  registry=registry or {schemaVersion=1,entries={}}
  change(registry.entries)
  return registry
 end).entries
end

function Catalog:getDraft(kind,id)
 identity(kind,id)
 return Data.copy(read(self.store,"d:"..kind:sub(1,1)..":"..id))
end

local function sourceKey(owner,id,identity)
 return tostring(owner)..":"..(if identity then "identity:"..identity else id)
end

function Catalog:listDraftIdentities(kind)
 assert(kind=="world" or kind=="mode","Invalid catalog type")
 local directory=read(self.store,"draftIndex:"..kind)
 local result={}
 for _,entry in (directory and directory.entries or {}) do table.insert(result,Data.copy(entry)) end
 table.sort(result,function(a,b)return a.id<b.id end)
 return result
end

function Catalog:findWorldSource(owner,sourceId,identity)
 local directory=read(self.store,"draftIndex:world")
 return directory and directory.sources[sourceKey(owner,sourceId,identity)]
end

function Catalog:saveDraft(kind,id,expected,value)
 identity(kind,id)
 local current=self:getDraft(kind,id)
 assert((current and current.revision or 0)==expected,"Arena draft revision conflict")
 if not current then
  update(self.store,"draftIndex:"..kind,function(directory)
   directory=directory or {schemaVersion=1,entries={},sources={}}
   local entry=directory.entries[id]
   if value.source then
    local key=sourceKey(value.source.owner,value.source.id,value.source.identity)
    assert(not entry or (entry.source.owner==value.source.owner and entry.source.id==value.source.id and entry.source.identity==value.source.identity),"Arena ID belongs to a different private world")
    assert(not directory.sources[key] or directory.sources[key]==id,"Private world already has an Arena ID")
    directory.sources[key]=id
   end
   directory.entries[id]={id=id,source=value.source and {owner=value.source.owner,id=value.source.id,identity=value.source.identity}}
   return directory
  end)
 elseif current.value.source then
  local linked,source=current.value.source,value.source
  assert(source and linked.owner==source.owner and linked.id==source.id and linked.identity==source.identity,"Arena ID belongs to a different private world")
 end
 return update(self.store,"d:"..kind:sub(1,1)..":"..id,function(existing)
  assert((existing and existing.revision or 0)==expected,"Arena draft revision conflict")
  return {schemaVersion=1,revision=expected+1,value=Data.copy(value)}
 end)
end

function Catalog:gameIdentity(owner,sourceIdentity,gameId,allocate)
 assert(Data.id(sourceIdentity) and Data.id(gameId),"Invalid authored game identity")
 local key="g:"..sourceIdentity
 local entryKey=tostring(owner)..":"..gameId
 local directory=read(self.store,key)
 local existing=directory and directory.entries[entryKey]
 if existing or not allocate then return existing end
 local id="g_"..self.newVersion()
 identity("game",id)
 directory=update(self.store,key,function(current)
  current=current or {schemaVersion=1,entries={}}
  current.entries[entryKey]=current.entries[entryKey] or id
  return current
 end)
 return directory.entries[entryKey]
end

function Catalog:list(kind)
 assert(kind=="world" or kind=="mode" or kind=="game","Invalid catalog type")
 local index=read(self.store,"index:"..kind)
 local result={}
 for id,entry in (index and index.entries or {}) do
  table.insert(result,Data.copy(entry))
 end
 table.sort(result,function(a,b)return a.id<b.id end)
 return result
end

function Catalog:getPointer(kind,id)
 identity(kind,id)
 local index=read(self.store,"index:"..kind)
 return Data.copy(index and index.entries[id])
end

local function snapshotKey(version)
 assert(type(version)=="string" and #version<=42 and version:match("^[%w_-]+$"),"Invalid publication version")
 return "s:"..version
end

function Catalog:publish(kind,id,expected,draftRevision,publisher,value,summary)
 identity(kind,id)
 local prior=self:getPointer(kind,id)
 assert((prior and prior.revision or 0)==expected,"Arena publication revision conflict")
 local version=self.newVersion()
 local key=snapshotKey(version)
 update(self.store,key,function(existing)
  assert(not existing,"Duplicate publication version")
  return {schemaVersion=1,kind=kind,id=id,version=version,previous=prior and prior.version,
   draftRevision=draftRevision,publisher=publisher,value=Data.copy(value)}
 end)
 local source=value.source
 local keyForSource=source and sourceKey(source.owner,source.id,source.identity)
 local entry={sourceKey=keyForSource,id=id,version=version,revision=expected+1,draftRevision=draftRevision,active=true,summary=Data.copy(summary)}
 local confirmed,reason=pcall(update,self.store,"index:"..kind,function(index)
  index=index or {schemaVersion=1,entries={}}
  assert(not (index.retiredSources and index.retiredSources[keyForSource]),"World source was deleted")
  local current=index.entries[id]
  assert((current and current.revision or 0)==expected,"Arena publication revision conflict")
  index.entries[id]=entry
  return index
 end)
 if not confirmed then
  -- The index transaction can commit even if the response is lost.
  local readOk,snapshot=pcall(self.getVersion,self,kind,id,version)
  if not readOk or not snapshot then error(reason,0) end
 end
 return Data.copy(entry)
end

-- Mark the source and withdraw all of its pointers in the same catalog
-- transaction. Immutable snapshots remain available by their exact version.
function Catalog:retireSource(kind,owner,id,sourceIdentity)
 local key=sourceKey(owner,id,sourceIdentity)
 local legacy={}
 for _,entry in self:list(kind) do
  if not entry.sourceKey then
   local snapshot=self:getVersion(kind,entry.id,entry.version)
   local source=snapshot and snapshot.value.source
   if source and sourceKey(source.owner,source.id,source.identity)==key then legacy[entry.id]=true end
  end
 end
 update(self.store,"index:"..kind,function(index)
  index=index or {schemaVersion=1,entries={}}
  index.retiredSources=index.retiredSources or {}
  index.retiredSources[key]=true
  for entryId,entry in index.entries do
   if entry.sourceKey==key or (not entry.sourceKey and legacy[entryId]) then
    entry.sourceKey=key
    if entry.active then entry.active=false;entry.revision+=1 end
   end
  end
  return index
 end)
end

function Catalog:setActive(kind,id,expected,active)
 identity(kind,id)
 assert(type(active)=="boolean","Invalid rotation status")
 local index=update(self.store,"index:"..kind,function(current)
  local entry=current and current.entries[id]
  assert(entry and entry.revision==expected,"Arena publication revision conflict")
  assert(not (active and current.retiredSources and current.retiredSources[entry.sourceKey]),"World source was deleted")
  entry.revision+=1
  entry.active=active
  return current
 end)
 return Data.copy(index.entries[id])
end

function Catalog:getVersion(kind,id,version)
 identity(kind,id)
 local entry=self:getPointer(kind,id)
 local cursor=entry and entry.version
 while cursor do
  local snapshot=assert(read(self.store,snapshotKey(cursor)),"Missing published snapshot")
  assert(snapshot.kind==kind and snapshot.id==id and snapshot.version==cursor,"Invalid snapshot identity")
  if version==nil or version==cursor then return Data.copy(snapshot) end
  cursor=snapshot.previous
 end
 return nil
end

-- Private snapshots are write-once match records. They have no draft directory,
-- published catalog entry or historical publication chain.
function Catalog:savePrivateWorld(matchId,value)
 assert(Data.id(matchId),"Invalid private match ID")
 local version=self.newVersion()
 snapshotKey(version)
 return update(self.store,"p:"..matchId,function(existing)
  assert(not existing,"Private match already has a world snapshot")
  return {schemaVersion=1,matchId=matchId,version=version,value=Data.copy(value)}
 end)
end

function Catalog:getPrivateWorld(matchId,version)
 assert(Data.id(matchId),"Invalid private match ID")
 local snapshot=read(self.store,"p:"..matchId)
 if not snapshot or snapshot.matchId~=matchId or snapshot.version~=version then return nil end
 return Data.copy(snapshot)
end

return Catalog
