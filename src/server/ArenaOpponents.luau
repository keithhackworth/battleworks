local Shared=game.ReplicatedStorage.Shared
local Classes=require(Shared.TankClasses)
local Components=require(Shared.VehicleComponents)
local Assembly=require(Shared.OwnedAssembly)
local Hardware=require(Shared.BWChassis)
local Paint=require(Shared.TankPaint)
local Data=require(Shared.ArenaData)
local Draft=require(Shared.WorldGameOpponents)
local Compatibility=require(script.Parent.BWProgramCompatibility)

local Loadout=require(script.Parent.OwnedLoadout)
local Assemblies=require(Shared.VehicleAssemblies)
local BusLimits=require(Shared.ArenaBusLimits)

local Opponents={}

local function resolvePackage(record,package)
 local ok,assembly,vehicle=pcall(function()
  for slot,item in package.equipment do
   assert(record.equipmentInventory[item] and record.equipmentInventory[item].catalogId==package.catalog[slot])
  end
  return Assembly.resolve(package.model,package.equipment,record.equipmentInventory)
 end)
 if not ok then return nil,nil,nil,"Repair missing or invalid equipment in tank package "..package.name.."." end
 local hardware=Hardware.fromCategories(package.bus,vehicle,vehicle.Computer.Tier)
 if not hardware then return nil,nil,nil,"Repair the bus configuration in tank package "..package.name.."." end
 return assembly,vehicle,hardware
end

local function packageTanks(record,package)
 local tanks={}
 if package.kind=="Collection" then
  for _,id in package.members.tanks do
   local resolved=Loadout.resolve(record,id,nil,true)
   if resolved then
    local tank=Loadout.snapshot(resolved,{})
    tank.source=nil
    table.insert(tanks,{tank=tank,vehicle=resolved.vehicle,hardware=resolved.hardware,revision=resolved.saved.revision,collectionRevision=package.revision})
   end
  end
 else
  local assembly,vehicle,hardware,issue=resolvePackage(record,package)
  if not assembly then return tanks,issue end
  if (vehicle.Chassis.VisualClass or Classes.Order[1])~=package.class then return tanks,"Refresh the saved class for tank package "..package.name.."." end
  local paint=Paint.effective({colorOverrides=package.paint or nil,inheritFleet=package.inheritFleet},record.appearanceDefaults)
  table.insert(tanks,{tank={model=package.model,name=package.name,assembly=Components.encodeAssembly(assembly),hardware=hardware,paint=Data.copy(paint)},
   vehicle=vehicle,hardware=hardware,revision=package.revision})
 end
 return tanks
end

local function stockTanks(rules,classes)
 local tanks={}
 for _,class in classes or {"Bunny"} do
  for _,model in {"Boomer","Rattler"} do
   local base=Assemblies[model]
   local weapon=if rules.equipment=="CannonOnly" then "weapon.cannon" elseif rules.equipment=="GatlingOnly" then "weapon.gatling" else base.Weapon
   local assembly=if class=="Bunny" then table.clone(base) else Components.classAssembly(class,base.Mobility,weapon)
   assembly.Weapon=weapon
   local vehicle=Components.resolve(assembly)
   local hardware=BusLimits.fitStock(Hardware.default(vehicle.Computer.Tier,vehicle),rules)
   table.insert(tanks,{tank={model=model,name=if class=="Bunny" then model else class.." / "..model,
    assembly=Components.encodeAssembly(assembly),hardware=hardware},vehicle=vehicle,hardware=hardware})
  end
 end
 return tanks
end

function Opponents.library(record,packageIds,stockRules,allowedClasses)
 local packages,programs={},{}
 for id,package in record.tankPackages or {} do
  if package.kind=="Collection" then
   local classes={}
   for _,candidate in packageTanks(record,package) do
    local class=candidate.vehicle.Chassis.VisualClass
    if not table.find(classes,class) then table.insert(classes,class) end
   end
   table.insert(packages,{id=id,name=package.name,classes=classes,collection=true})
  else
   table.insert(packages,{id=id,name=package.name,class=package.class,classes={package.class}})
  end
 end
 local configurations=if stockRules then stockTanks(stockRules,allowedClasses) else {}
 if not stockRules then
  for _,id in packageIds or {} do
   local package=record.tankPackages and record.tankPackages[id]
   if not package then continue end
   for _,candidate in packageTanks(record,package) do
    if not allowedClasses or table.find(allowedClasses,candidate.vehicle.Chassis.VisualClass) then table.insert(configurations,candidate) end
   end
  end
 end
 for id,program in record.programLibrary or {} do
  local item={id=id,name=program.name}
  if packageIds or stockRules then
   local parsed=Compatibility.parse(program.source)
   item.compatible=false
   if parsed then
    for _,config in configurations do
     if Compatibility.validate(parsed,config.vehicle,config.hardware).ok then item.compatible=true;break end
    end
   end
   item.reason=if not parsed then "Fix the program syntax in the BW Program Library."
    elseif stockRules then "No stock tank supports this program."
    elseif #configurations==0 then "No compatible tank configuration is available."
    else "No selected tank package supports this program."
  end
  table.insert(programs,item)
 end
 local function byName(a,b) return a.name<b.name or a.name==b.name and a.id<b.id end
 table.sort(packages,byName);table.sort(programs,byName)
 return {packages=packages,programs=programs}
end

function Opponents.compile(draft,record,mode,runtime,formats)
 if not draft then return nil end
 Draft.validate(draft)
 local issues=Draft.issues(draft,nil,mode.rules.bunny)
 for _,format in formats do
  local size=format.maxPlayers or 0
  for _,count in format.teams do size+=count end
  if draft.enabled and draft.minHumans>size then table.insert(issues,"Lower Minimum human players to "..size.." or fewer for the selected formats.") end
 end
 assert(#issues==0,table.concat(issues," "))
 if not draft.enabled or not draft.fill then return {enabled=draft.enabled,fill=false,minHumans=draft.minHumans} end
 assert(record,"Open Motor Pool and load the account’s tank packages and BW Program Library.")
 local result={enabled=true,fill=true,minHumans=draft.minHumans,policy=draft.policy,class=draft.class,fallback=draft.fallback,
  classes=Data.copy(Draft.classes(draft)),tanks={},programs={}}
 local parsed={}
 local sourceBytes=0
 for _,id in draft.programs do
  local program=record.programLibrary and record.programLibrary[id]
  assert(program,"A selected BW program is unavailable. Remove it or choose another program.")
  parsed[id]=Compatibility.parse(program.source)
  assert(parsed[id],"Fix the BW syntax in "..program.name.." or remove it from the pool.")
  sourceBytes+=#program.source
  assert(sourceBytes<=262144,"Choose a smaller pool of BW programs for this game (256 KiB total).")
  result.programs[id]={name=program.name,source=program.source,revision=program.revision}
 end
 local seen={}
 local candidates={}
 local usesStock=Draft.usesStock(draft)
 if usesStock then
  if draft.policy=="Stock" then result.policy="Random" end
  if draft.policy=="Fixed" then result.class=result.classes[1] end
  candidates=stockTanks(mode.rules,result.classes)
 else
  for _,id in draft.packages do
   local package=record.tankPackages and record.tankPackages[id]
   assert(package,"A selected tank package is unavailable. Remove it or choose another package.")
   local entries,issue=packageTanks(record,package)
   local count=0
   for _,candidate in entries do
    local class=candidate.vehicle.Chassis.VisualClass or Classes.Order[1]
    if table.find(result.classes,class) then
     table.insert(candidates,candidate);count+=1
    end
   end
   assert(count>0,issue or "Remove "..package.name.." or choose a tank class policy that includes its available tanks.")
  end
 end
 for _,candidate in candidates do
  local tank,vehicle,hardware=candidate.tank,candidate.vehicle,candidate.hardware
  local class=vehicle.Chassis.VisualClass or Classes.Order[1]
  local allowed,reason=true,nil
  if runtime and runtime.validateTank then allowed,reason=runtime.validateTank(tank,mode,mode.rules,{kind="Bunny"}) end
  if not allowed and usesStock then continue end
  assert(allowed,tank.name..": "..(reason or "Choose equipment compatible with this game."))
  local programs={}
  for _,programId in draft.programs do
   if Compatibility.validate(parsed[programId],vehicle,hardware).ok then
    table.insert(programs,programId)
    seen[programId]=true
   end
  end
  if #programs==0 and usesStock then continue end
  assert(#programs>0,"Choose a BW program compatible with "..tank.name.."’s processor, devices and bus settings.")
  result.tanks[class]=result.tanks[class] or {}
  table.insert(result.tanks[class],{tank=tank,programs=programs,revision=candidate.revision,collectionRevision=candidate.collectionRevision})
 end
 for _,class in result.classes do assert(result.tanks[class],if usesStock then "Choose a BW program compatible with a stock "..class.." tank." else "Select a compatible tank package for "..class..".") end
 if draft.fallback and (draft.policy=="Minimum" or draft.policy=="Maximum") then
  assert(result.tanks[draft.fallback],"Select a tank package for fallback class "..draft.fallback..".")
 end
 for id,program in result.programs do assert(seen[id],"The BW program "..program.name..(if usesStock then " is incompatible with the stock tanks." else " is incompatible with all selected tank packages.")) end
 return result
end

function Opponents.vehicles(pool)
 if not pool or not pool.fill then return nil end
 local vehicles={Components.default("Boomer"),Components.default("Rattler")}
 for _,packages in pool.tanks do
  for _,package in packages do
   table.insert(vehicles,Components.resolve(Components.decodeAssembly(package.tank.assembly)))
  end
 end
 return vehicles
end

function Opponents.select(pool,humans,random)
 random=random or math.random
 local function pick(items)
  return items[math.min(#items,1+math.floor(random()*#items))]
 end
 local class=pool.class
 if pool.policy=="Random" then class=pick(pool.classes)
 elseif pool.policy=="Minimum" or pool.policy=="Maximum" then
  local rank
  for _,slot in humans do
   local ok,vehicle=pcall(function() return Components.resolve(Components.decodeAssembly(slot.tank.assembly)) end)
   local current=ok and table.find(Classes.Order,vehicle.Chassis.VisualClass)
   if current and (not rank or (pool.policy=="Minimum" and current<rank) or (pool.policy=="Maximum" and current>rank)) then rank=current end
  end
  class=if rank then Classes.Order[rank] else pool.fallback
 end
 local choice=pick(assert(pool.tanks[class],"No published autonomous tank is available for "..tostring(class)))
 local tank=Data.copy(choice.tank)
 tank.source=pool.programs[pick(choice.programs)].source
 return tank
end

function Opponents.fill(pool,participants,teams,individualTarget,random)
 if not pool then return end
 local humans,counts,used={},{},{}
 local nextId=0
 for _,slot in participants do
  used[slot.id]=true
  if slot.kind=="Player" then table.insert(humans,slot) end
  local team=slot.team or false
  counts[team]=(counts[team] or 0)+1
 end
 if pool.enabled then assert(#humans>=pool.minHumans,"Waiting for at least "..pool.minHumans.." human players for this game.") end
 if not pool.enabled or not pool.fill then return end
 local function fill(team,target)
  local count=counts[team or false] or 0
  assert(count<=target,"The selected roster exceeds the game’s capacity.")
  for _=count+1,target do
   local id
   repeat
    nextId+=1
    id="autonomous_"..nextId
   until not used[id]
   table.insert(participants,{id=id,kind="Bunny",team=team,tank=Opponents.select(pool,humans,random)})
  end
 end
 if individualTarget then fill(nil,individualTarget) end
 for team,target in teams do fill(team,target) end
end

return Opponents
