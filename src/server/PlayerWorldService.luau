-- Owns persistence and launch orchestration, never gameplay simulation.
local Adapter=require(script.Parent.PlayerWorldDocument)
local Store=require(script.Parent.PlayerWorldStore)
local Service={};Service.__index=Service
function Service.new(options)
 local self=setmetatable(options,Service)
 self.store=options.store or Store.new(options.dataStore,options.studio,function(v) return options.http:JSONEncode(v) end)
 self.requests={};self.pending={};self.ready={}
 return self
end
function Service:register(player)
 if self.studio or not self.reserved then return end
 local ok,join=pcall(function() return player:GetJoinData() end)
 local data=ok and join and join.TeleportData
 if join and join.SourcePlaceId==self.placeId and type(data)=="table" and data.battleWorksWorld==true and data.owner==player.UserId
  and type(data.id)=="string" and type(data.revision)=="number" then
  self.pending[player.UserId]=data
 end
end
function Service:canEnter(player)
 if self.testHost then return self.testReady==true end
 return not self.reserved or self.ready[player.UserId]==true
end
function Service:entryMessage()
 if self.testHost then return "The test host must load a world using World Editor → My Worlds → Save & Play first. Then everyone can use Play BattleWorks." end
 return "Your saved world is not ready. Return to World Editor and try Play again."
end
function Service:validate(document)
 assert(type(document)=="table" and #self.http:JSONEncode(document)<=260000,"World exceeds 260 KB")
 return Adapter.validate(document,self.items,self.assets)
end
-- Server-only adapter for Arena publication. The Arena service authorizes the
-- publisher before asking for this explicitly pinned private draft revision.
function Service:loadArenaSource(owner,id,revision,identity)
 local entry=self.store:load(owner,id)
 assert(entry.revision==revision,"Private world revision changed. Refresh the Arena draft.")
 assert(not identity or (entry.document.gameplay and entry.document.gameplay.sourceIdentity==identity),"The saved world was replaced")
 local shared=game.ReplicatedStorage.Shared
 local document,specs=self:validate(require(shared.ArenaData).copy(entry.document))
 return document,require(shared.ArenaMarkerValidation).collisionBoxes(document,specs)
end
function Service:request(player,action,payload)
 local owner=player.UserId
 local allowed={List=true,Load=true,Save=true,Delete=true,Playground=true,PlaygroundEnter=true,Play=true,Bootstrap=true}
 if type(action)~="string" or not allowed[action] then return {ok=false,message="Unknown world action"} end
 local state=self.requests[owner] or {last={}};self.requests[owner]=state
 if state.busy or os.clock()-(state.last[action] or -math.huge)<.8 then return {ok=false,message="Please wait a moment and try again."} end
 state.busy=true;state.last[action]=os.clock()
 local ok,result=pcall(function()
  assert(self.isPresent(player),"Player left the experience")
  assert(not self.testHost or owner==self.testHost or action=="Bootstrap","Only the Team Test host can access saved worlds in this session. Wait for the host to load the world, then choose Play BattleWorks.")
  if action=="List" then return {worlds=self.store:list(owner)} end
  if action=="Playground" then
   assert(self.playground,"Playground editing is unavailable in this mode")
   local launch=self.activePlayground
   local preferred=if launch and launch.owner==owner then launch.id else "playground"
   local entries=self.store:list(owner)
   for _,entry in entries do
    if entry.id==preferred then
     local saved=self.store:load(owner,entry.id)
     return {document=self:validate(saved.document),revision=saved.revision}
    end
   end
   return {document=self:validate(require(game.ReplicatedStorage.Shared.PlaygroundWorld).new()),revision=0}
  end
  if action=="Load" then
   local entry=self.store:load(owner,payload)
   local document=self:validate(entry.document)
   return {document=document,revision=entry.revision}
  end
  if action=="Save" then
   assert(type(payload)=="table","Missing world")
   local document=self:validate(payload.document)
   document.gameplay.sourceIdentity=nil
   if self.http.GenerateGUID then
    if payload.revision and payload.revision>0 then
     local old=self.store:load(owner,document.id)
     assert(old.revision==payload.revision,"World revision changed")
     document.gameplay.sourceIdentity=old.document.gameplay and old.document.gameplay.sourceIdentity
    end
    if not document.gameplay.sourceIdentity then
     self.sourceIdentities=self.sourceIdentities or {}
     local key=tostring(owner)..":"..document.id
     document.gameplay.sourceIdentity=self.sourceIdentities[key] or "w_"..self.http:GenerateGUID(false)
     self.sourceIdentities[key]=document.gameplay.sourceIdentity
    end
   end
   local result=self.store:save(owner,document,payload.revision)
   if self.sourceIdentities then self.sourceIdentities[tostring(owner)..":"..document.id]=nil end
   local active=self.activePlayground
   if active and active.owner==owner and active.id==document.id and active.revision~=result.revision then self.activePlayground=nil end
   return result
  end
  if action=="Delete" then
   assert(type(payload)=="table","Missing saved world")
   local result=self.store:delete(owner,payload.id,payload.revision)
   if self.sourceIdentities then self.sourceIdentities[tostring(owner)..":"..payload.id]=nil end
   if self.activePlayground and self.activePlayground.owner==owner and self.activePlayground.id==payload.id then self.activePlayground=nil end
   return result
  end
  if action=="Bootstrap" then
   local launch=self.pending[owner]
   if not launch then return {launch=false} end
   local entry=self.store:load(owner,launch.id)
   assert(entry.revision==launch.revision,"Saved world changed before launch. Open it and play again.")
   local document,specs,settings=self:validate(entry.document)
   require(game.ReplicatedStorage.Shared.WorldSettings).ready(settings)
   assert(self.isPresent(player),"Player left the experience")
   self.install(player,document,specs,settings)
   self.pending[owner]=nil;self.ready[owner]=true
   return {launch=true,document=document,revision=entry.revision}
  end
  assert(not self.inBattle(player),"Return to the menu before playing a saved world")
  local entry
  if action=="PlaygroundEnter" then
   assert(self.playground,"Saved Playground is unavailable in this mode")
   local active=self.activePlayground
   if active and active.owner==owner and active.id=="playground" then return {launch=true} end
   for _,saved in self.store:list(owner) do
    if saved.id=="playground" then entry=self.store:load(owner,saved.id);break end
   end
   assert(entry,"No saved Playground yet. Open Playground in World Editor and save it first.")
  else
   assert(type(payload)=="table","Missing saved world")
   entry=self.store:load(owner,payload.id)
   assert(entry.revision==payload.revision,"Open the latest saved revision before playing")
  end
  local document,specs,settings=self:validate(entry.document)
  require(game.ReplicatedStorage.Shared.WorldSettings).ready(settings)
  assert(self.isPresent(player),"Player left the experience")
  if self.studio then
   self.install(player,document,specs,settings,action)
   if self.testHost then self.testReady=true end
   if self.playground then
    self.activePlayground=if action=="PlaygroundEnter" then {owner=owner,id=document.id,revision=entry.revision} else nil
   end
   return {launch=true}
  end
  self.teleport(player,{battleWorksWorld=true,owner=owner,id=document.id,revision=entry.revision,playground=self.playground==true})
  return {teleporting=true}
 end)
 state.busy=false
 if not ok then
  local message=tostring(result)
  if not message:match("^%[[a-z_]+%]") then message=message:gsub("^.-:%d+:%s*","") end
  return {ok=false,message=message}
 end
 local response=table.clone(result);response.ok=true;response.temporary=self.store.temporary;response.storage=self.store.kind;response.teamTest=self.testHost~=nil
 return response
end
function Service:remove(player)
 local owner=player.UserId
 if self.sourceIdentities then
  local prefix=tostring(owner)..":"
  for id in self.sourceIdentities do if id:sub(1,#prefix)==prefix then self.sourceIdentities[id]=nil end end
 end
 self.requests[owner]=nil;self.pending[owner]=nil;self.ready[owner]=nil;self.store:forget(owner)
end
return Service
