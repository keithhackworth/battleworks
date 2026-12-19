local Data=require(script.Parent.ArenaData)
local Classes=require(script.Parent.TankClasses)

local Opponents={}
Opponents.policies={"Fixed","Minimum","Maximum","Random","Stock"}
Opponents.labels={Fixed="Fixed Class",Minimum="Minimum Player Class",Maximum="Maximum Player Class",Random="Random Eligible Class",Stock="Random tanks"}

function Opponents.validate(draft)
 Data.keys(draft,{enabled=true,fill=true,minHumans=true,policy=true,class=true,fallback=true,classes=true,packages=true,programs=true})
 assert(type(draft.enabled)=="boolean" and type(draft.fill)=="boolean","Invalid autonomous opponent switches")
 assert(Data.finite(draft.minHumans) and draft.minHumans%1==0 and draft.minHumans>=1 and draft.minHumans<=12,"Minimum human players must be 1–12")
 assert(table.find(Opponents.policies,draft.policy),"Choose an autonomous tank class policy")
 assert(draft.class==nil or Classes.Chassis[draft.class],"Choose an available fixed tank class")
 assert(draft.fallback==nil or Classes.Chassis[draft.fallback],"Choose an available fallback tank class")
 Data.ids(draft.classes, #Classes.Order)
 for _,class in draft.classes do assert(Classes.Chassis[class],"Unknown eligible tank class") end
 for _,references in {draft.packages,draft.programs} do
  Data.array(references,64)
  local seen={}
  for _,id in references do
   assert(Data.reference(id) and not seen[id],"Invalid or repeated library selection")
   seen[id]=true
  end
 end
end

function Opponents.usesStock(draft)
 return draft.policy=="Stock" or #draft.packages==0
end

function Opponents.classes(draft)
 if draft.policy=="Fixed" then return if draft.class then {draft.class} elseif Opponents.usesStock(draft) then {"Bunny"} else {} end
 if draft.policy=="Random" then return draft.classes end
 if draft.policy=="Stock" then return {"Bunny"} end
 return Classes.Order
end

function Opponents.issues(draft,capacity,bunny)
 local issues={}
 if not draft or not draft.enabled or not draft.fill then return issues end
 if bunny==false then table.insert(issues,"Enable Allow Bunny programs in Controls to fill seats autonomously.") end
 if capacity and draft.minHumans>capacity then
  table.insert(issues,"Minimum human players exceeds the format capacity of "..capacity..". Lower it or increase the format capacity.")
 end
 if #draft.programs==0 then table.insert(issues,"Select at least one BW program in Autonomous Opponents.") end
 if #Opponents.classes(draft)==0 then table.insert(issues,"Select the tank classes for this policy.") end
 if (draft.policy=="Minimum" or draft.policy=="Maximum") and not draft.fallback then
  table.insert(issues,"Select a fallback class for human tanks with no recognized class.")
 end
 return issues
end

return Opponents
