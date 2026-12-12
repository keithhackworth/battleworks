-- Packages store references to owned equipment and library records.
local Shared=game.ReplicatedStorage.Shared
local Hardware=require(Shared.BWChassis)
local Catalog=require(Shared.ComponentCatalog)
local Data=require(Shared.ArenaData)
local Loadout=require(script.Parent.OwnedLoadout)
local Compatibility=require(script.Parent.BWProgramCompatibility)
local Packages={Version=1}

function Packages.capture(record,tankId,draft,name)
 assert(type(draft)=="table" and not draft.programEdit,"Save the BW draft to the program library before packaging it.")
 -- Use the normal planning rules to resolve mounts, authorized inventory and the bus.
 local plan=Loadout.plan(record,tankId,draft)
 local resolved=plan.resolved
 local tank,vehicle=resolved.saved,resolved.vehicle
 local equipment=table.clone(tank.hardware.equipmentBySlot)
 local catalog={}
 for slot,instance in equipment do catalog[slot]=record.equipmentInventory[instance].catalogId end
 return {schemaVersion=Packages.Version,name=name,model=tank.model,class=vehicle.Chassis.VisualClass or "Bunny",
  variant=vehicle.Mobility.Kind,equipment=equipment,catalog=catalog,bus=Hardware.categoryDraft(resolved.hardware),
  devices=Hardware.captureWiring(resolved.hardware.devices),
  paint=tank.appearance and tank.appearance.colorOverrides or false,inheritFleet=tank.appearance and tank.appearance.inheritFleet,programId=tank.software and tank.software.programId}
end

function Packages.draft(record,package,tankId,lobby)
 assert(package.kind~="Collection" and package.schemaVersion==Packages.Version,"This package version is unavailable.")
 local target=assert(record.tanks and record.tanks[tankId],"Select an eligible owned tank.")
 assert(target.model==package.model,"Select a tank with the "..package.model.." base model.")
 local assigned=Loadout.assignments(record.tanks)
 for slot,instance in package.equipment do
  local item=record.equipmentInventory and record.equipmentInventory[instance]
  assert(item and item.catalogId==package.catalog[slot],"Required equipment unavailable for "..slot..".")
  local donor=assigned[instance]
  if donor and donor.id~=tankId then error("The "..slot.." equipment is installed on "..donor.name..". Move it in Equipment first.",0) end
 end
 if package.programId then
  assert(record.programLibrary and record.programLibrary[package.programId],"Associated BW program is missing. Choose another or remove the association.")
 end
 return {equipment=Data.copy(package.equipment),bus=Data.copy(package.bus),paint=Data.copy(package.paint),
  inheritFleet=package.inheritFleet,programId=package.programId or false,revision=target.revision,profileRevision=record.revision,arenaLobby=lobby}
end

local function programReport(record,package)
 local program=package.programId and record.programLibrary and record.programLibrary[package.programId]
 if not program then return end
 local _,vehicle=require(Shared.OwnedAssembly).resolve(package.model,package.equipment,record.equipmentInventory or {})
 local hardware=assert(Hardware.fromCategories(package.bus,vehicle,vehicle.Computer.Tier))
 return Compatibility.inspect(program.source,vehicle,hardware)
end

function Packages.inspect(record,package,tankId,lobby,check)
 local result=Data.copy(package)
 local program=package.programId and record.programLibrary and record.programLibrary[package.programId]
 result.programName=program and program.name
 result.programMissing=package.programId~=nil and not program
 result.componentNames={}
 for slot,id in package.catalog do result.componentNames[slot]=Catalog[id] and Catalog[id].DisplayName or id end
 local reported,report=pcall(programReport,record,package)
 if reported then result.compatibility=report end
 local ok,issue=pcall(function()
  local draft=Packages.draft(record,package,tankId,lobby)
  local plan=Loadout.plan(record,tankId,draft)
  assert(not plan.resolved.programError,plan.resolved.programError)
  if check then check(plan) end
 end)
 result.ready=ok
 if not ok then result.issue=tostring(issue):gsub("^.-:%d+:%s*","") end
 return result
end

function Packages.collections(store,profile,operation,payload,nameFilter)
 local record=profile.record
 local rows={}
 for id,entry in record.tankPackages or {} do
  if entry.kind=="Collection" then
   local row=Data.copy(entry);row.id=id;table.insert(rows,row)
  end
 end
 if operation=="List" then
  table.sort(rows,function(a,b)return a.name==b.name and a.id<b.id or a.name<b.name end)
  return {ok=true,collections=rows}
 end
 local ok,value=pcall(function()
  assert(type(payload)=="table","Missing package changes.")
  local old=payload.id and record.tankPackages and record.tankPackages[payload.id]
  if payload.id then
   assert(old and old.kind=="Collection" and old.revision==payload.revision,"Reload the package before editing.")
  end
  if operation=="Delete" then
   assert(old and payload.confirm==true,"Confirm package deletion.")
   return false
  end
  assert(operation=="Save","Unknown package action.")
  local name=assert(nameFilter(payload.name),"Enter a package name of up to 32 characters.")
  Data.keys(payload.members,{tanks=true,equipment=true,programs=true})
  for category,owned in {tanks=record.tanks,equipment=record.equipmentInventory,programs=record.programLibrary} do
   Data.array(payload.members[category],512)
   local seen={}
   for _,id in payload.members[category] do
    assert(type(id)=="string" and #id<=160 and not seen[id],"Invalid or repeated asset ID.")
    seen[id]=true
    assert((owned and owned[id]) or (old and table.find(old.members[category],id)),"Select an owned asset.")
   end
  end
  return {kind="Collection",schemaVersion=1,name=name,members=Data.copy(payload.members)}
 end)
 if not ok then return {ok=false,message=tostring(value):gsub("^.-:%d+:%s*","")} end
 local saved,reason,id=store:writePackage(profile,record.revision,payload.id,value)
 if not saved then return {ok=false,message=reason=="package_limit" and "The package library is full." or "Reload Motor Pool and retry."} end
 return {ok=true,id=id}
end

function Packages.request(store,profile,operation,payload,nameFilter,check)
 payload=if type(payload)=="table" then payload else {}
 local record=profile.record
 local packages=record.tankPackages or {}
 if operation=="List" then
  local rows,programs={},{}
  for id,package in packages do
   if package.kind=="Collection" then continue end
   table.insert(rows,{id=id,name=package.name,class=package.class,variant=package.variant,revision=package.revision})
  end
  for id,program in record.programLibrary or {} do table.insert(programs,{id=id,name=program.name}) end
  table.sort(rows,function(a,b) return if a.name==b.name then a.id<b.id else a.name<b.name end)
  table.sort(programs,function(a,b) return if a.name==b.name then a.id<b.id else a.name<b.name end)
  return {ok=true,packages=rows,programs=programs}
 end
 local id=if type(payload.id)=="string" then payload.id else nil
 local old=id and packages[id]
 if old and old.kind=="Collection" then old=nil end
 if payload.id~=nil and not old then return {ok=false,message="Package unavailable."} end
 if operation=="Inspect" and old then return {ok=true,package=Packages.inspect(record,old,payload.tankId,payload.arenaLobby,check)} end
 local ok,value=pcall(function()
  if operation~="Create" then assert(old and old.revision==payload.revision,"The package changed. Reopen it and try again.") end
  if operation=="Delete" then
   assert(payload.confirm==true,"Confirm package deletion.")
   return false
  end
  local package
  if operation=="Create" or operation=="Update" then
   local name=if operation=="Update" then old.name else assert(nameFilter(payload.name),"Enter a package name of up to 32 characters.")
   package=Packages.capture(record,payload.tankId,payload.draft,name)
  elseif operation=="Rename" or operation=="Duplicate" then
   package=Data.copy(old)
   package.name=assert(nameFilter(payload.name),"Enter a package name of up to 32 characters.")
  elseif operation=="Associate" then
   package=Data.copy(old)
   local programId=payload.programId
   assert(programId==false or (type(programId)=="string" and record.programLibrary and record.programLibrary[programId]),"Select an owned BW program.")
   package.programId=programId or nil
  else error("Choose a package action.",0) end
  return package
 end)
 if not ok then return {ok=false,message=tostring(value):gsub("^.-:%d+:%s*","")} end
 local target=if operation=="Duplicate" or operation=="Create" then nil else id
 local saved,reason,savedId=store:writePackage(profile,record.revision,target,value)
 if not saved then return {ok=false,message=if reason=="package_limit" then "The package library is full." else "Package save could not be confirmed. Reload Motor Pool and retry."} end
 return {ok=true,id=savedId,profileRevision=saved.revision}
end

return Packages
