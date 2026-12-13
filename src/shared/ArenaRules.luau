local Data=require(script.Parent.ArenaData)
local Rules={}
local numeric={integer=true,decimal=true}

local function valid(rule,value,resolveReference)
 if rule.kind=="id" then return value=="" or Data.id(value) end
 if rule.kind=="boolean" then return type(value)=="boolean" end
 if numeric[rule.kind] then
  return Data.finite(value) and (rule.kind~="integer" or value%1==0) and value>=rule.min and value<=rule.max
 end
 if rule.kind=="enum" then return type(value)=="string" and table.find(rule.values,value)~=nil end
 return Data.reference(value) and resolveReference~=nil and resolveReference(rule.reference,value)==true
end

Rules.valueAllowed=valid

function Rules.checkSchema(schema,resolveReference)
 assert(type(schema)=="table","Missing rule schema")
 for id,rule in schema do
  assert(Data.id(id),"Invalid rule ID")
  Data.keys(rule,{kind=true,default=true,min=true,max=true,values=true,reference=true,worldOverride=true,privateOverride=true,label=true,description=true})
  assert(rule.kind=="boolean" or numeric[rule.kind] or rule.kind=="enum" or rule.kind=="reference" or rule.kind=="id","Unknown rule type")
  if numeric[rule.kind] then
   assert(Data.finite(rule.min) and Data.finite(rule.max) and rule.min<=rule.max,"Invalid rule bounds")
  elseif rule.kind=="enum" then
   Data.ids(rule.values,64)
  elseif rule.kind=="reference" then
   assert(Data.id(rule.reference),"Invalid rule reference type")
  end
  assert((rule.worldOverride==nil or type(rule.worldOverride)=="boolean") and (rule.privateOverride==nil or type(rule.privateOverride)=="boolean"),"Invalid override permission")
  if rule.label then Data.text(rule.label,100,true) end
  if rule.description then Data.text(rule.description,1000,false) end
  assert(valid(rule,rule.default,resolveReference),"Invalid default for "..id)
 end
end

function Rules.resolve(schema,defaults,overrides,resolveReference,options)
 options=options or {}
 local result={}
 for id,rule in schema do
  assert(valid(rule,rule.default,resolveReference),"Unavailable default for "..id)
  result[id]=rule.default
 end
 for index,values in {
  if defaults==nil then {} else defaults,
  if overrides==nil then {} else overrides,
  if options.privateRules==nil then {} else options.privateRules,
 } do
  assert(type(values)=="table","Rules must be a record")
  for id,value in values do
   local rule=schema[id]
   assert(rule,"Unknown rule: "..tostring(id))
   if index==2 then
    assert(rule.worldOverride and (not options.worldPermissions or table.find(options.worldPermissions,id)),
     "World override is not allowed for "..id)
   elseif index==3 then
    assert(rule.privateOverride and options.privatePermissions and table.find(options.privatePermissions,id),
     "Private match override is not allowed for "..id)
   end
   assert(valid(rule,value,resolveReference),"Invalid value for "..id)
   result[id]=value
  end
 end
 return result
end

function Rules.raceTargetIssues(rules,requirements)
 local byId,issues={},{}
 for _,item in requirements or {} do byId[item.id]=item end
 local route,finish,failure=byId[rules.raceRoute],byId[rules.raceFinish],byId[rules.raceFailureZone]
 local function add(key,kind,message)
  table.insert(issues,{code="raceRules",key=key,kind=kind,message=message})
 end
 if not route or route.capability~="Checkpoint" or (route.cardinality~="Ordered" and route.cardinality~="Route") then
  add("raceRoute","RaceCheckpoint","In Race course, set up Ordered checkpoint course and use Choose markers to bind the checkpoints in driving order.")
 end
 if not finish or finish.capability~="Finish" or finish.cardinality~="One" then
  add("raceFinish","RaceFinish","In Race course, set up Finish line and use Choose markers to bind exactly one Race finish.")
 end
 if rules.raceFailureZone and rules.raceFailureZone~="" and (not failure or failure.capability~="ScoringZone") then
  add("raceFailureZone","ScoringZone","In Race course, set Failure zone to No failure zone or choose a group bound to a Scoring zone.")
 end
 return issues
end

function Rules.raceIssues(rules,formats)
 local issues={}
 local function add(key,message,current)
  table.insert(issues,{code="raceRules",key=key,message=message,current=current})
 end
 if (rules.raceOutcome=="First" or rules.raceOutcome=="FirstTeam") and (rules.raceAttempts~=1 or rules.raceStagger~=0) then
  add("raceOutcome","First to finish and First team to finish require Attempts per racer = 1 and Spacing between starts = 0 seconds. Set those values or choose a timed result.",
   tostring(rules.raceAttempts).." attempts, "..tostring(rules.raceStagger).." seconds")
 end
 if rules.raceDuration<rules.raceAttemptDuration and rules.raceAttempts~=1 then
  add("raceAttemptDuration","Set the race time limit to at least the Attempt time limit, or choose one attempt.",tostring(rules.raceDuration).." seconds; attempt time "..rules.raceAttemptDuration.." seconds")
 end
 if rules.raceResetWorld then
  if rules.raceAttempts<=1 then
   add("raceResetWorld","Restore world between attempts requires at least 2 attempts. Increase Attempts per racer or turn world restoration off.",rules.raceAttempts)
  end
  for _,format in formats do
   if type(format)~="table" or #format.teamSizes~=0 or format.maxPlayers~=1 then
    add("raceResetWorld","Restore world between attempts requires only solo No Teams formats. Set maximum racers to 1 and disable other formats, or turn world restoration off.")
    break
   end
  end
 end
 if rules.raceOutcome=="FirstTeam" or rules.raceOutcome=="TeamTime" then
  for _,format in formats do
   if type(format)=="table" and #format.teamSizes==0 then
    add("raceOutcome","No Teams requires an individual result. Change Determine the winner to an individual result or disable the No Teams format.")
    break
   end
  end
 end
 return issues
end

return Rules
