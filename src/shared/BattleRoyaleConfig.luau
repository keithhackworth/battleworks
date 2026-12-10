-- Startup policy only; hardware is assembled from existing registered parts.
local C={TestDeathSequence=3,Revision="playground-15-auto-v4",Mode="BattleRoyale",TankCount=15,MaxTankCount=100,Personalities=true,ReplenishDelay=5,InteractionDistance=12,ActionInterval=.35,EjectClearance=4,EjectSpeed=25}
function C.mode(configuration,override)
 local setting=configuration and configuration:FindFirstChild("GameMode")
 local mode=override or (setting and setting.Value) or C.Mode
 if mode=="Playground" then return "BattleRoyale" end
 assert(mode=="Classic" or mode=="BattleRoyale" or mode=="InnovationLab","GameMode must be Classic, Playground (BattleRoyale), or InnovationLab")
 return mode
end
function C.bwEnabled(configuration)
 local flag=configuration and configuration:FindFirstChild("PlaygroundBWEnabled")
 return not (flag and flag:IsA("BoolValue") and flag.Value==false)
end
function C.settings(configuration)
 local function number(name,default,min,max)
  local item=configuration and configuration:FindFirstChild(name);local n=if item then item.Value else default
  assert(type(n)=="number" and n==n and n>=min and n<=max,"Invalid "..name);return n
 end
 local count=number("PublicTankCount",C.TankCount,2,C.MaxTankCount);assert(count%1==0,"PublicTankCount must be an integer")
 local flag=configuration and configuration:FindFirstChild("PlaygroundPersonalities")
 return {personalities=if flag then flag.Value==true else C.Personalities,count=count,delay=number("PublicTankReplenishDelay",C.ReplenishDelay,1,60)}
end
function C.loadout(index,random)
 local kinds={"Boomer","Rattler","Boomer","Rattler"}
 local weapons={"weapon.cannon","weapon.gatling","weapon.gatling","weapon.cannon"}
 local n=if random then random(1,4)else(index-1)%4+1
 local assembly=require(script.Parent.VehicleComponents).copy(require(script.Parent.VehicleAssemblies)[kinds[n]])
 assembly.Computer="computer.Bunny";assembly.Weapon=weapons[n]
 return kinds[n],assembly
end
-- Shuffle complete sets so a full fleet includes every registered class.
function C.trainingLoadouts(random)
 local Classes=require(script.Parent.TankClasses)
 local Components=require(script.Parent.VehicleComponents)
 local bag={}
 return function(index)
  if index==1 or #bag==0 then
   bag=table.clone(Classes.Order)
   for i=#bag,2,-1 do
    local j=random(1,i)
    bag[i],bag[j]=bag[j],bag[i]
   end
  end
  local kind,stock=C.loadout(index,random)
  return kind,Components.classAssembly(table.remove(bag),stock.Mobility,stock.Weapon)
 end
end

return C
