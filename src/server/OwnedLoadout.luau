local Shared=game.ReplicatedStorage.Shared
local Assembly=require(Shared.OwnedAssembly)
local Hardware=require(Shared.BWChassis)
local Paint=require(Shared.TankPaint)
local Components=require(Shared.VehicleComponents)
local Data=require(Shared.ArenaData)
local Compatibility=require(script.Parent.BWProgramCompatibility)
local Progression=require(script.Parent.PlayerProgression)
local Loadout={}

function Loadout.assignments(tanks)
 local assigned={}
 for id,tank in tanks do
  for slot,instance in tank.hardware.equipmentBySlot do
   assert(not assigned[instance],"An equipment instance is assigned more than once")
   assigned[instance]={id=id,slot=slot,name=tank.name}
  end
 end
 return assigned
end

function Loadout.programIssue(program,vehicle,bus)
 if not program then return "The assigned Bunny program is missing." end
 local parsed,syntax=Compatibility.parse(program.source)
 if not parsed then return type(syntax)=="string" and syntax or "The assigned Bunny program contains invalid syntax." end
 local result=Compatibility.validate(parsed,vehicle,bus)
 if result.ok then return nil,parsed end
 local issues={}
 for _,issue in result.issues do
  table.insert(issues,issue.requirement.." ("..issue.code:gsub("_"," ")..")")
 end
 return "Assigned Bunny program: "..table.concat(issues,", ")
end

function Loadout.resolve(record,id,busDraft,snapshotOnly,knownAssignments)
 local saved=record.tanks and record.tanks[id]
 if not saved then return nil,"That tank is not in your Motor Pool." end
 local ok,result=pcall(function()
  if not knownAssignments then Loadout.assignments(record.tanks) end
  local installed=saved.hardware.equipmentBySlot
  local assembly,vehicle=Assembly.resolve(saved.model,installed,record.equipmentInventory or {})
  local class=vehicle.Chassis.VisualClass
  assert(Progression.allowed(record,class),"Unlock "..tostring(class).." through gameplay before using this hull.")
  local draft=busDraft or saved.configuration.bus
  assert(type(draft)=="table" and type(draft.allocations)=="table","Invalid bus configuration")
  assert((draft.allocations.retaliatorMesh~=nil)==(installed.retaliatorMesh~=nil),"Mesh power requires an installed Retaliator Mesh")
  local hardware,reason=Hardware.fromCategories(draft,vehicle,vehicle.Computer.Tier)
  assert(hardware,"Invalid bus configuration ("..tostring(reason)..")")
  local programId=saved.software and saved.software.programId
  local program=programId and record.programLibrary and record.programLibrary[programId]
  local issue,parsed
  if programId and not snapshotOnly then issue,parsed=Loadout.programIssue(program,vehicle,hardware) end
  return {paint=Paint.effective(saved.appearance,record.appearanceDefaults),saved=saved,assembly=assembly,vehicle=vehicle,hardware=hardware,program=program,parsed=parsed,programError=issue}
 end)
 if not ok then return nil,tostring(result):gsub("^.-:%d+:%s*","") end
 return result
end

function Loadout.snapshot(resolved,rules)
 local saved=resolved.saved
 return {model=saved.model,name=saved.name,autoOnly=rules.manual==false,
  assembly=Components.encodeAssembly(resolved.assembly),hardware=resolved.hardware,
  source=resolved.program and resolved.program.source,paint=resolved.paint}
end

-- Build a complete replacement record before the DataStore transform. Transfers
-- move optional components and swap a required donor slot with the displaced item.
function Loadout.plan(record,id,draft,createId)
 Data.keys(draft,{revision=true,profileRevision=true,bus=true,paint=true,equipment=true,programId=true,programEdit=true,transfers=true,arenaLobby=true,inheritFleet=true})
 local original=assert(record.tanks[id],"Select an owned tank")
 assert(draft.revision==original.revision and draft.profileRevision==record.revision,"Your configuration changed. Reload Motor Pool.")
 local assigned=Loadout.assignments(record.tanks)
 local tanks=table.clone(record.tanks)
 local library=table.clone(record.programLibrary or {})
 local changed={}
 local function editable(key)
  if not changed[key] then
   tanks[key]=Data.copy(tanks[key])
   changed[key]=true
  end
  return tanks[key]
 end
 local tank=editable(id)
 local installed=original.hardware.equipmentBySlot
 assert(type(draft.equipment)=="table","Select installed equipment")
 Assembly.resolve(tank.model,draft.equipment,record.equipmentInventory or {})
 local desired=table.clone(draft.equipment)
 for slot,instance in desired do
  local from=assigned[instance]
  if not from or from.id==id then continue end
  assert(type(draft.transfers)=="table" and draft.transfers[instance]==from.id,"Confirm the equipment transfer from "..from.name)
  local donor=editable(from.id)
  if Assembly.slotType(from.slot)=="Sensor" or from.slot=="retaliatorMesh" then
   donor.hardware.equipmentBySlot[from.slot]=nil
   local allocations=donor.configuration.bus.allocations
   if donor.configuration.bus.wiring then donor.configuration.bus.wiring[from.slot]=nil end
   if from.slot=="retaliatorMesh" then allocations.retaliatorMesh=nil
   else
    local anySensor=false
    for donorSlot in donor.hardware.equipmentBySlot do if Assembly.slotType(donorSlot)=="Sensor" then anySensor=true;break end end
    if not anySensor then allocations.scanners=0 end
   end
  else
   local displaced=installed[slot]
   assert(displaced,"The donor requires a replacement in "..from.slot)
   donor.hardware.equipmentBySlot[from.slot]=displaced
  end
 end
 tank.hardware.equipmentBySlot=desired
 assert(type(draft.bus)=="table","Set the bus configuration")
 tank.configuration.bus=draft.bus
 if draft.paint~=nil then
  tank.appearance=tank.appearance or {}
  tank.appearance.colorOverrides=if draft.paint==false then nil else assert(Paint.normalize(draft.paint),"Enter three six-digit hex colors")
  tank.appearance.inheritFleet=nil
 end
 if draft.inheritFleet~=nil then
  assert(type(draft.inheritFleet)=="boolean","Invalid fleet appearance option.")
  tank.appearance=tank.appearance or {}
  tank.appearance.inheritFleet=draft.inheritFleet
 end
 local programId=draft.programId
 if programId==false then programId=nil end
 local edit=draft.programEdit
 if edit then
  Data.keys(edit,{id=true,name=true,source=true,revision=true})
  assert(type(edit.source)=="string" and #edit.source>0 and type(edit.name)=="string" and edit.name:find("%S") and #edit.name<=128,"Enter a program name and source")
  local parsed,reason=Compatibility.parse(edit.source)
  assert(parsed,reason)
  if edit.id then
   local old=assert(library[edit.id],"Select an owned program")
   assert(old.revision==edit.revision,"This program changed. Reload Motor Pool.")
   programId=edit.id
  else
   assert(edit.revision==nil,"New programs have no saved revision")
   programId=createId
   assert(programId and not library[programId],"Program identity conflict")
  end
  library[programId]={name=edit.name,source=edit.source,revision=(edit.revision or 0)+1}
  for key,other in tanks do
   if other.software and other.software.programId==programId then editable(key) end
  end
 end
 assert(not programId or type(programId)=="string" and library[programId],"Select an owned program")
 tank.software=tank.software or {};tank.software.programId=programId
 local candidate=table.clone(record)
 candidate.tanks=tanks;candidate.programLibrary=library
 Loadout.assignments(tanks)
 local resolved
 local keys={}
 for key in changed do
  local result,reason=Loadout.resolve(candidate,key,nil,false,true)
  assert(result,tanks[key].name..": "..tostring(reason))
  if key~=id then assert(not result.programError,tanks[key].name..": "..tostring(result.programError)) end
  tanks[key].configuration.bus=Hardware.categoryDraft(result.hardware)
  tanks[key].revision+=1
  keys["tank:"..key]=true
  for _,asset in record.tanks[key].hardware.equipmentBySlot do keys[asset]=true end
  for _,asset in tanks[key].hardware.equipmentBySlot do keys[asset]=true end
  if key==id then resolved=result end
 end
 return {record=candidate,resolved=resolved,keys=keys,changed=changed,programId=programId}
end

function Loadout.withReservations(transport,keys,apply)
 if not transport then return pcall(apply) end
 local token=transport.options.id()
 local ok,reason=transport:acquire(keys,token,false,120)
 if not ok then return false,"Affected equipment is reserved or temporarily unavailable. "..tostring(reason) end
 local success,result=pcall(apply)
 transport:release(keys,token)
 return success,result
end

function Loadout.programChoices(record,resolved)
 local programs={}
 for programId,program in record.programLibrary or {} do
  local issue
  if program==resolved.program then issue=resolved.programError
  else issue=Loadout.programIssue(program,resolved.vehicle,resolved.hardware) end
  table.insert(programs,{id=programId,name=program.name,revision=program.revision,issue=issue})
 end
 table.sort(programs,function(a,b) return a.name==b.name and a.id<b.id or a.name<b.name end)
 return programs
end

function Loadout.describe(record,resolved,reserved)
 local inventory={}
 local assigned=Loadout.assignments(record.tanks)
 for instance,item in record.equipmentInventory or {} do
  table.insert(inventory,{id=instance,catalogId=item.catalogId,assigned=assigned[instance],reserved=reserved and reserved[instance] or false})
 end
 table.sort(inventory,function(a,b)
  if a.catalogId~=b.catalogId then return a.catalogId<b.catalogId end
  return a.id<b.id
 end)
 local saved=resolved.saved
 local programId=saved.software and saved.software.programId
 local program=resolved.program
 return {name=saved.name,model=saved.model,revision=saved.revision,profileRevision=record.revision,
  assembly=Components.encodeAssembly(resolved.assembly),
  equipment=saved.hardware.equipmentBySlot,bus=Hardware.categoryDraft(resolved.hardware),
  paint=resolved.paint,individualPaint=saved.appearance and saved.appearance.colorOverrides,
  inheritsFleet=not saved.appearance or saved.appearance.inheritFleet==true or (saved.appearance.inheritFleet==nil and saved.appearance.colorOverrides==nil),
  fleetTheme=record.appearanceDefaults,inventory=inventory,programs=Loadout.programChoices(record,resolved),programError=resolved.programError,
  program=program and {id=programId,name=program.name,source=program.source,revision=program.revision}}
end

return Loadout
