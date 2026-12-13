local Data=require(script.Parent.ArenaData)
local Objectives={}
Objectives.capabilities={Destructible="Destroy Asset",Destination="Destination zone",Checkpoint="Race checkpoint",Finish="Race finish",ScoringZone="Scoring zone",OccupancyZone="Occupancy zone"}
Objectives.cardinalities={One="Single target",Many="Multiple targets",Ordered="Ordered targets",Route="In This Order",Group="Target group"}

function Objectives.checkpointKey(id,group)
 return if group then "group:"..group else id
end

function Objectives.checkpointRepetition(parameters)
 if parameters.repetition then return parameters.repetition end
 if not parameters.repeatable then return "Single" end
 return if parameters.direction=="Both" then "Alternating" else "Restartable"
end

function Objectives.targetKind(objective)
 if objective.capability=="Destructible" and objective.cardinality=="One" then return "Many" end
 return objective.cardinality
end

function Objectives.targetLabel(objective)
 local kind=Objectives.targetKind(objective)
 if objective.capability=="Destructible" and kind=="Many" then return "These Targets" end
 return Objectives.cardinalities[kind]
end

function Objectives.requirements(list)
 Data.array(list,32)
 local ids={}
 for _,item in list do
  Data.keys(item,{id=true,name=true,capability=true,cardinality=true,minimum=true})
  assert(Data.id(item.id) and not ids[item.id],"Invalid or duplicate objective identity")
  ids[item.id]=true
  Data.text(item.name,100,true)
  assert(Objectives.capabilities[item.capability] and Objectives.cardinalities[item.cardinality],"Unsupported objective capability or cardinality: "..item.name)
  assert((item.cardinality~="Ordered" and item.cardinality~="Route") or item.capability=="Checkpoint","Ordered objectives require checkpoints")
  assert(item.minimum==nil or (item.cardinality~="One" and Data.finite(item.minimum) and item.minimum%1==0
   and item.minimum>=1 and item.minimum<=64),"Invalid minimum target count: "..item.name)
 end
end

function Objectives.bindings(value)
 assert(type(value)=="table","Invalid objective bindings")
 local modes=0
 for mode,bindings in value do
  modes+=1
  assert(modes<=64 and Data.id(mode) and type(bindings)=="table","Invalid objective binding mode")
  local count=0
  for id,targets in bindings do
   count+=1
   assert(count<=32 and Data.id(id),"Invalid objective binding")
   Data.array(targets,512)
   local seen={}
   for _,target in targets do
    assert(type(target)=="string" and #target<=64 and target:match("^[A-Za-z][A-Za-z0-9_-]*$") and not seen[target],"Invalid or repeated objective target")
    seen[target]=true
   end
  end
 end
end

function Objectives.destructibleIssue(object)
 local eligibility=(object.durability or {}).objective
 if not object.destructible then return "Enable Destructible in Physics." end
 if eligibility==false then return "Set Available to objectives to true in Destruction settings." end
 if not object.solid and eligibility~=true then return "Enable Collision in Physics, or set Available to objectives to true." end
end

function Objectives.candidates(document,mode)
 local candidates={}
 local groups={}
 for _,objective in document.gameplay and document.gameplay.objectives or {} do
  if not objective.modeId or objective.modeId==mode then
   local group=objective.properties and objective.properties.group
   if Data.id(group) then
    local prior=groups[objective.objectId]
    groups[objective.objectId]=if prior==nil or prior==group then group else false
   end
  end
 end
 for _,object in document.objects do
  if not Objectives.destructibleIssue(object) then
   candidates[object.id]={id=object.id,name=object.name or object.asset or object.type,capability="Destructible",group=groups[object.id] or nil}
  end
 end
 for _,marker in document.gameplay and document.gameplay.markers or {} do
  if marker.modeId and marker.modeId~=mode then continue end
  local capability=({ObjectiveZone="Destination",RaceCheckpoint="Checkpoint",RaceFinish="Finish",ScoringZone="ScoringZone",OccupancyZone="OccupancyZone"})[marker.kind]
  if capability then
   candidates[marker.id]={id=marker.id,name=marker.name or (marker.group or "Marker").." • "..marker.id,capability=capability,
    group=marker.group,sequence=marker.properties and marker.properties.sequence,
    checkpointGroup=marker.properties and marker.properties.checkpointGroup}
  end
 end
 return candidates
end

function Objectives.validate(requirements,bindings,candidates,issues,report)
 local function issue(text,code,item,target,current,required)
  table.insert(issues,text)
  if report then report({code=code,requirement=item,entity=target,current=current,required=required}) end
 end
 local resolved={}
 for _,item in requirements do
  local targets=bindings[item.id] or {}
  local count=#targets
  local kind=Objectives.targetKind(item)
  if count<(item.minimum or 1) or (kind=="One" and count~=1) then
   issue(item.name..": bind "..(if kind=="One" then "one target" else "at least "..(item.minimum or 1).." targets"),"bindingCount",item,nil,count,if kind=="One" then 1 else item.minimum or 1)
   continue
  end
  local group,previous
  local stages={}
  for _,id in targets do
   local target=candidates[id]
   if not target or target.capability~=item.capability then
    issue(item.name..": replace missing or incompatible target ("..id..")","wrongTarget",item,id)
   else
    if item.capability=="Checkpoint" then
     local stage=Objectives.checkpointKey(id,target.checkpointGroup)
     if stages[stage] then issue(item.name..": select each checkpoint group only once","duplicateStage",item,id,target.checkpointGroup) end
     stages[stage]=true
    end
    if item.cardinality~="Group" and item.cardinality~="Ordered" then continue end
    if not target.group or (group and target.group~=group) then
     issue(item.name..": all targets must share a group ("..id..")","group",item,id,target.group,group)
    end
    if item.cardinality=="Ordered" and (not target.sequence or (previous and target.sequence~=previous+1)
      or (previous==nil and target.sequence~=1)) then
     issue(item.name..": bind sequential checkpoints starting at 1 ("..id..")","sequence",item,id,target.sequence,(previous or 0)+1)
    end
    group=target.group or group
    previous=target.sequence or previous
   end
  end
  resolved[item.id]=Data.copy(targets)
 end
 return resolved
end
return Objectives
