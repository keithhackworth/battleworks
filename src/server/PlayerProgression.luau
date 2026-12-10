local Shared=game.ReplicatedStorage.Shared
local Classes=require(Shared.TankClasses)
local Catalog=require(Shared.ComponentCatalog)
local Data=require(Shared.ArenaData)
local Progression={}
local Max=9007199254740990
local function amount(value)
 return type(value)=="number" and value>=0 and value<=Max and value%1==0
end
Progression.amount=amount
local function add(a,b)
 assert(amount(a) and amount(b) and a<=Max-b,"Progression total is out of bounds")
 return a+b
end

function Progression.initial(record)
 local highest=1
 -- Preserve previously installed hulls during the profile-v1 migration.
 for _,tank in record.tanks or {} do
  local slots=tank.hardware and tank.hardware.equipmentBySlot
  local item=slots and record.equipmentInventory and record.equipmentInventory[slots.Chassis]
  local component=item and Catalog[item.catalogId]
  local index=component and table.find(Classes.Order,component.Properties.VisualClass)
  if index then highest=math.max(highest,index) end
 end
 return {xp=0,credits=0,creditsEarned=0,creditsSpent=0,highestClass=Classes.Order[highest],rank="Recruit",rankLevel=1,
  lifetime={},achievements={},receipts={},recent={}}
end

function Progression.allowed(record,class)
 if not class or class=="Bunny" then return true end
 local progress=record.progression or Progression.initial(record)
 local required,available=table.find(Classes.Order,class),table.find(Classes.Order,progress.highestClass)
 return required~=nil and available~=nil and required<=available
end

local function qualifies(progress,rule)
 if progress.xp<(rule.xp or 0) then return false end
 for key,value in rule.stats or {} do if (progress.lifetime[key] or 0)<value then return false end end
 for _,key in rule.achievements or {} do if not progress.achievements[key] then return false end end
 return true
end
function Progression.apply(progress,award,policy)
 progress.xp=add(progress.xp,award.xp)
 progress.credits=add(progress.credits,award.credits)
 progress.creditsEarned=add(progress.creditsEarned,award.credits)
 for key,value in award.stats do progress.lifetime[key]=add(progress.lifetime[key] or 0,value) end
 for _,key in award.achievements or {} do progress.achievements[key]=true end
 for index,rule in policy.ranks do
  if index>(progress.rankLevel or 1) and qualifies(progress,rule) then
   progress.rank=rule.name;progress.rankLevel=index
  end
 end
 local index=table.find(Classes.Order,progress.highestClass) or 1
 local unlocked={}
 for nextIndex=index+1,#Classes.Order do
  local name=Classes.Order[nextIndex]
  local rule=policy.classes[name]
  if not rule or not qualifies(progress,rule) then break end
  progress.highestClass=name
  table.insert(unlocked,name)
 end
 return unlocked
end

-- Intended for a trusted purchase transaction that also grants its item.
function Progression.debit(progress,cost)
 if not amount(cost) or cost>progress.credits then return false end
 local spent=add(progress.creditsSpent,cost)
 progress.credits-=cost
 progress.creditsSpent=spent
 return true
end

function Progression.describe(progress,policy)
 local result=Data.copy(progress)
 result.receipts=nil
 local index=table.find(Classes.Order,progress.highestClass) or 1
 local nextClass=Classes.Order[index+1]
 result.nextClass=nextClass
 if nextClass then result.classRequirements=Data.copy(policy.classes[nextClass]) end
 for i,rank in policy.ranks do
  if rank.name==progress.rank and policy.ranks[i+1] then result.nextRank=Data.copy(policy.ranks[i+1]);break end
 end
 return result
end

return Progression
