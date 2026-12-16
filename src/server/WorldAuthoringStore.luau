-- Server-only, opt-in persistence. Does not rewrite legacy world or Arena records.
local Shared=game.ReplicatedStorage.Shared
local Authoring=require(Shared.WorldAuthoring)
local Data=require(Shared.ArenaData)
local Store={}
Store.__index=Store

local function ownerKey(owner)
 assert(Data.finite(owner) and owner%1==0 and owner>0 and owner<=9007199254740991,"Invalid authoring owner")
 return "player:"..string.format("%.0f",owner)
end

local function revision(value)
 return Data.finite(value) and value%1==0 and value>=0 and value<9007199254740991
end

local function equal(a,b)
 if type(a)~="table" or type(b)~="table" then return a==b end
 for key,value in a do if not equal(value,b[key]) then return false end end
 for key in b do if a[key]==nil then return false end end
 return true
end

local function profile(value)
 if value==nil then return {schemaVersion=1,worlds={}} end
 assert(value.schemaVersion==1 and type(value.worlds)=="table","Unsupported authoring storage version")
 return value
end

function Store.new(backend,loadLegacy,validateWorld,encode)
 assert(type(backend.read)=="function" and type(backend.update)=="function","Atomic authoring backend required")
 assert(type(loadLegacy)=="function" and type(validateWorld)=="function" and type(encode)=="function","Authoring adapters required")
 return setmetatable({backend=backend,loadLegacy=loadLegacy,validateWorld=validateWorld,encode=encode},Store)
end

function Store.roblox(namespace,loadLegacy,validateWorld)
 assert(namespace=="Studio" or namespace=="Live","Invalid authoring storage namespace")
 local dataStore=game:GetService("DataStoreService"):GetDataStore("BattleWorks"..namespace.."WorldAuthoring_v1")
 local uncached=Instance.new("DataStoreGetOptions")
 uncached.UseCache=false
 local http=game:GetService("HttpService")
 return Store.new({
  read=function(_,key) return dataStore:GetAsync(key,uncached) end,
  update=function(_,key,transform) return dataStore:UpdateAsync(key,transform) end,
 },loadLegacy,validateWorld,function(value) return http:JSONEncode(value) end)
end

function Store:list(owner)
 return profile(self.backend:read(ownerKey(owner))).worlds
end

function Store:load(owner,id)
 local key=ownerKey(owner)
 assert(Authoring.validWorldId(id),"Invalid authoring world ID")
 local entry=profile(self.backend:read(key)).worlds[id]
 if entry then
  return {revision=entry.revision,document=Authoring.load(entry.document),legacyRevision=entry.legacyRevision}
 end
 local legacy=self.loadLegacy(owner,id)
 if not legacy then return nil end
 assert(revision(legacy.revision) and legacy.revision>0 and legacy.document.id==id,"Invalid legacy world record")
 return {revision=0,document=Authoring.load(legacy.document),legacyRevision=legacy.revision}
end

function Store:pendingDeletions(owner)
 return profile(self.backend:read(ownerKey(owner))).deletions or {}
end

function Store:deletion(owner,id)
 local state=profile(self.backend:read(ownerKey(owner)))
 return state.deletions and state.deletions[id],state.lastDeletion
end

function Store:beginDeletion(owner,id,sourceIdentity,worldRevision,gameRevision,name)
 local saved=self.backend:update(ownerKey(owner),function(previous)
  local state=profile(previous)
  local intent=state.deletions and state.deletions[id]
  local entry=state.worlds[id]
  assert(not intent or intent.sourceIdentity==sourceIdentity,"A different saved world has an unfinished deletion")
  assert((entry and entry.revision or 0)==gameRevision,"Game configurations changed. Reopen the world first.")
  state.deletions=state.deletions or {}
  state.deletions[id]={sourceIdentity=sourceIdentity,worldRevision=worldRevision,gameRevision=gameRevision,name=name}
  return state
 end)
 return saved.deletions[id]
end

function Store:finishDeletion(owner,id,intent)
 self.backend:update(ownerKey(owner),function(previous)
  local state=profile(previous)
  local current=state.deletions and state.deletions[id]
  if not current then return state end
  assert(equal(current,intent),"World deletion changed")
  assert((state.worlds[id] and state.worlds[id].revision or 0)==intent.gameRevision,"Game configurations changed during deletion")
  state.worlds[id]=nil
  state.lastDeletion={id=id,sourceIdentity=intent.sourceIdentity,worldRevision=intent.worldRevision,gameRevision=intent.gameRevision}
  state.deletions[id]=nil
  return state
 end)
end

-- Sidecars follow a saved world's stable source identity, not a reusable name.
function Store:discard(owner,id,expected,identity)
 local key=ownerKey(owner)
 assert(Authoring.validWorldId(id) and revision(expected) and expected>0,"Invalid authoring deletion")
 self.backend:update(key,function(previous)
  local current=profile(previous)
  local old=current.worlds[id]
  if not old then return current end
  assert(old.revision==expected and old.document.global.gameplay.sourceIdentity==identity,"World authoring revision conflict")
  local worlds=table.clone(current.worlds)
  worlds[id]=nil
  current.worlds=worlds
  return current
 end)
end

-- requestId belongs to a particular write intent. Retry it with the same
-- document and revisions to recover an ambiguous acknowledgement.
function Store:save(owner,raw,expected,requestId,legacyRevision)
 local key=ownerKey(owner)
 assert(revision(expected) and type(requestId)=="string" and #requestId<=80 and requestId:match("^[%w_-]+$"),"Invalid authoring write identity")
 assert(legacyRevision==nil or (revision(legacyRevision) and legacyRevision>0),"Invalid legacy revision")
 local document=Authoring.load(raw)
 local id=document.global.id
 assert(type(raw)=="table" and raw.authoringVersion==1,"Save an authoring envelope")
 local legacyIds={}
 if expected==0 and not profile(self.backend:read(key)).worlds[id] then
  local source=self.loadLegacy(owner,id)
  assert((source and source.revision)==legacyRevision,"Legacy world changed. Reopen it before creating an authoring draft.")
  if source then
   assert(source.document.id==id and source.document.gameplay.sourceIdentity==document.global.gameplay.sourceIdentity,
    "Legacy world identity changed")
   legacyIds=Authoring.identities(Authoring.load(source.document))
  end
 end
 -- Keep runtime geometry validation separate from incomplete game readiness.
 -- Validation can normalize or mutate its input. Persist the author's draft.
 self.validateWorld(Data.copy(document.global))
 local nextIds=Authoring.identities(document)
 local saved=self.backend:update(key,function(previous)
  local current=profile(previous)
  assert(not (current.deletions and current.deletions[id]),"World deletion is pending")
  local old=current.worlds[id]
  if old and old.requestId==requestId then
   assert(old.revision==expected+1 and old.legacyRevision==legacyRevision and equal(old.document,document),
    "Authoring write identity was reused with different content")
   return current
  end
  assert((old and old.revision or 0)==expected,"World authoring revision conflict")
  assert(not old or old.legacyRevision==legacyRevision,"Legacy source revision cannot change")
  assert(not old or old.document.global.gameplay.sourceIdentity==document.global.gameplay.sourceIdentity,"World identity cannot change")
  local retired=table.clone(old and old.retired or {})
  local priorIds=old and Authoring.identities(old.document) or legacyIds
  for identity,scope in nextIds do
   assert(not retired[identity] and (not priorIds[identity] or priorIds[identity]==scope),"Authoring identifier was reused: "..identity)
  end
  for identity in priorIds do if not nextIds[identity] then retired[identity]=true end end
  local worlds=table.clone(current.worlds)
  local count=0
  for _ in worlds do count+=1 end
  assert(old or count<99,"Authoring world limit reached")
  worlds[id]={revision=expected+1,document=document,retired=retired,requestId=requestId,legacyRevision=legacyRevision}
  current.worlds=worlds
  local result=current
  assert(#self.encode(result)<=3000000,"World authoring storage limit reached")
  return result
 end)
 local entry=saved and saved.worlds[id]
 assert(entry and entry.requestId==requestId,"World authoring write was not acknowledged")
 return {revision=entry.revision,document=Data.copy(entry.document),legacyRevision=entry.legacyRevision}
end

return Store
