-- A durable pending record is the work queue. A permanent, compact completion
-- marker fences replay after the transient profile receipts are removed.
local Policy=require(script.Parent.RewardPolicy)
local Configuration=require(script.Parent.RewardConfiguration)
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Settlement={}
Settlement.__index=Settlement

function Settlement.new(profiles,journal,settings)
 return setmetatable({profiles=profiles,journal=journal,settings=settings,queued={},staging={},nextSweep=0},Settlement)
end

function Settlement.roblox(profiles,studio)
 local store,uncached
 local function get()
  if not store then
   store=game:GetService("DataStoreService"):GetDataStore(if studio then "BattleWorksStudioSettlement_v1" else "BattleWorksSettlement_v1")
   uncached=Instance.new("DataStoreGetOptions")
   uncached.UseCache=false
  end
  return store
 end
 return Settlement.new(profiles,{
  read=function(_,key) local datastore=get();return datastore:GetAsync(key,uncached) end,
  update=function(_,key,transform) return get():UpdateAsync(key,transform) end,
  remove=function(_,key) get():RemoveAsync(key) end,
  scan=function(_,cursor)
   cursor=cursor or get():ListKeysAsync("p:",25,"",true)
   local keys={}
   for _,entry in cursor:GetCurrentPage() do table.insert(keys,entry.KeyName:sub(3)) end
   return keys,if cursor.IsFinished then nil else cursor
  end,
  advance=function(_,cursor) cursor:AdvanceToNextPageAsync() end,
 })
end

function Settlement:stage(plan)
 assert(plan.schemaVersion==1 and Data.id(plan.id),"Invalid trusted settlement plan")
 if not next(plan.awards) then return true end
 local journal,id=self.journal,plan.id
 local ok,pending=pcall(function()
  if journal:read("s:"..id) then return true end
  return journal:update("p:"..id,function(current)
   return current or {plan=Data.copy(plan),settled={},cleared={}}
  end)
 end)
 if ok and pending then self.queued[id]=true;return true end
 -- UpdateAsync may have committed; reread on retry with the same ID.
 return false
end

function Settlement:result(id)
 local final=self.journal:read("s:"..id)
 if final then return final.views end
 local pending=self.journal:read("p:"..id)
 if not pending then return nil end
 local views=Data.copy(pending.plan.views)
 for user,receipt in pending.settled do views[user]=receipt end
 return views
end

function Settlement:process(id)
 local journal=self.journal
 local completed=journal:read("s:"..id)
 local pending=journal:read("p:"..id)
 if completed then
  -- Completion is written only after every transient receipt was cleared.
  if pending then journal:remove("p:"..id) end
  return true
 end
 if not pending then return true end
 local processed=0
 local plan=pending.plan
 for user,award in plan.awards do
  if pending.cleared[user] then continue end
  local profile=self.profiles:load(tonumber(user))
  if not profile then return false end
  -- Deliberate order. A revision newer than a pruned receipt requires us to
  -- observe the corresponding durable acknowledgement before trying to pay.
  local current=journal:read("p:"..id)
  if not current or journal:read("s:"..id) then return false end
  if not current.settled[user] then
   local receipt=self.profiles:applySettlement(profile,id,award,Policy.version(plan.version,self.settings),plan.issuedAt)
   if not receipt then return false end
   local marked=journal:update("p:"..id,function(value)
    if not value then return nil end
    if value.settled[user] then return value end
    value=Data.copy(value);value.settled[user]=receipt
    return value
   end)
   if not marked then return false end
  end
  if not self.profiles:clearSettlement(tonumber(user),id) then return false end
  pending=journal:update("p:"..id,function(value)
   if not value then return nil end
   if value.cleared[user] then return value end
   value=Data.copy(value);value.cleared[user]=true
   return value
  end)
  if not pending then return false end
  processed+=1
  if processed>=4 then break end
 end
 for user in plan.awards do if not pending.cleared[user] then return false end end
 local views=Data.copy(plan.views)
 for user,receipt in pending.settled do views[user]=receipt end
 local final=journal:update("s:"..id,function(value)
  return value or {version=plan.version,views=views}
 end)
 if not final then return false end
 journal:remove("p:"..id)
 return true
end

function Settlement:offer(plan)
 if plan and next(plan.awards) then self.staging[plan.id]=plan end
end

function Settlement:ensure(match)
 local plan=match.rewardPlan
 if not plan or not next(plan.awards) then return true end
 if not match.rewardDurable then
  match.rewardDurable=self:stage(plan)
  if not match.rewardDurable then return false end
 end
 local now=os.clock()
 if now<(match.nextRewardRead or 0) then return true end
 if match.rewardDurable and match.results then
  local pending=false
  for _,status in match.results.rewards or {} do if status.status=="Pending" then pending=true;break end end
  if not pending then return true end
 end
 match.nextRewardRead=now+3
 local ok,views=pcall(self.result,self,plan.id)
 if ok and views then
  local results=table.clone(match.results)
  results.rewards=views
  match.results=table.freeze(results)
 end
 return true
end

function Settlement:tick(now)
 local settings=self.settings or Configuration
 local scan=settings.recoverPending or Policy.active(settings).enabled
 if (not scan and not next(self.queued) and not next(self.staging)) or self.running or now<self.nextSweep then return end
 self.nextSweep=now+8
 self.running=true
 task.spawn(function()
  local ok,why=pcall(function()
   local offered=next(self.staging)
   if offered and self:stage(self.staging[offered]) then self.staging[offered]=nil end
   if scan and self.journal.scan and not next(self.queued) then
    if self.cursor then self.journal:advance(self.cursor) end
    local ids,cursor=self.journal:scan(self.cursor)
    self.cursor=cursor
    for _,id in ids do self.queued[id]=true end
   end
   local id=next(self.queued)
   if id then
    -- A blocked job remains durable. Let other queue entries run first.
    self.queued[id]=nil
    self:process(id)
   end
  end)
  self.running=false
  if not ok then warn("[BattleWorks settlement] "..tostring(why)) end
 end)
end

return Settlement
