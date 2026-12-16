local Opponents=require(script.Parent.WorldGameOpponents)
-- World-authored games compile to the same trusted definition as legacy modes.
local Data=require(script.Parent.ArenaData)
local Formats=require(script.Parent.ArenaFormats)
local Objectives=require(script.Parent.ArenaObjectives)
local Markers=require(script.Parent.GameplayMarkers)
local Rules=require(script.Parent.ArenaRules)
local Config={}
Config.runtime="team_deathmatch"
Config.markerCapabilities={RaceCheckpoint="Checkpoint",RaceFinish="Finish",ScoringZone="ScoringZone",OccupancyZone="OccupancyZone",ObjectiveZone="Destination"}

function Config.teamName(game,team)
 local names=game.teamNames or {}
 return names[team] or (if team=="alpha" then "Team A" elseif team=="bravo" then "Team B" else team)
end

function Config.makeMode(game, defaults)
 local definition=Data.copy(game.definition or {})
 definition.id,definition.name,definition.schemaVersion=game.id,game.name,1
 definition.enabled=true
 definition.description=definition.description or ""
 definition.instructions=definition.instructions or ""
 definition.implementation,definition.implementationVersion=Config.runtime,1
 definition.formats=definition.formats or {"one_vs_one"}
 local rules=Data.copy(defaults and defaults.rules or {})
 for id,value in definition.rules or {} do rules[id]=value end
 definition.rules=rules
 definition.selection={policy="AnyCompatibleWorld"}
 return definition
end

function Config.editDefinition(game)
 local definition=game.definition or {}
 game.definition=definition
 definition.rules=definition.rules or {}
 return definition
end

function Config.deleteGoal(game,id)
 local goals=Config.editDefinition(game).goals or {}
 for index,goal in goals do
  if goal.id~=id then continue end
  table.remove(goals,index)
  for _,other in goals do
   local prerequisite=table.find(other.dependsOn or {},id)
   if prerequisite then table.remove(other.dependsOn,prerequisite) end
  end
  return true
 end
 return false
end

function Config.requirement(game,id,name,capability,cardinality)
 local definition=Config.editDefinition(game)
 definition.objectiveRequirements=definition.objectiveRequirements or {}
 for _,item in definition.objectiveRequirements do if item.id==id then return item end end
 local item={id=id,name=name,capability=capability,cardinality=cardinality}
 table.insert(definition.objectiveRequirements,item)
 return item
end

function Config.enableRace(game,enabled,defaults)
 local definition=Config.editDefinition(game)
 local rules=definition.rules
 rules.raceEnabled=enabled
 if not enabled then
  -- Dormant course bindings remain authored and are ignored in the compiled mode.
  return
 end
 local inherited=defaults and defaults.rules or {}
 for _,item in {
  {"raceRoute","race_course","Course checkpoints","Checkpoint","Route"},
  {"raceFinish","race_finish","Finish line","Finish","One"},
 } do
  local key,id,name,capability,cardinality=table.unpack(item)
  if rules[key]==nil and (inherited[key]==nil or inherited[key]=="") then rules[key]=id end
  local selected=rules[key] or inherited[key]
  if selected and selected~="" then Config.requirement(game,selected,name,capability,cardinality) end
 end
end

function Config.activeRequirements(mode)
 local active={}
 for _,goal in mode.goals or {} do
  for _,id in goal.objectives or {} do active[id]=true end
 end
 for id,value in mode.rules or {} do
  if id:find("ObjectiveGroup",1,true) and value~="" then active[value]=true end
 end
 if mode.rules.raceEnabled then
  for _,key in {"raceRoute","raceFinish","raceFailureZone"} do
   local id=mode.rules[key]
   if id and id~="" then active[id]=true end
  end
 end
 local result={}
 for _,item in mode.objectiveRequirements or {} do if active[item.id] then table.insert(result,item) end end
 return result
end

-- References belong to the source game and cannot be copied to another game.
function Config.typeDefaults(values,schema,strict)
 local defaults={}
 for id,value in values or {} do
  local rule=schema[id]
  if rule and rule.kind~="id" and rule.kind~="reference" and Rules.valueAllowed(rule,value) then
   defaults[id]=value
  elseif strict then
   error("Invalid game type default for "..tostring(id))
  end
 end
 return defaults
end

function Config.prepare(game,defaults)
 local mode=Config.makeMode(game,defaults)
 mode.objectiveRequirements=Config.activeRequirements(mode)
 local format=mode.formats[1]
 local individual=type(format)=="table" and type(format.teamSizes)=="table" and #format.teamSizes==0
 for _,goal in mode.goals or {} do
  if goal.kind=="DestructionPoints" and individual and goal.scope=="EachTeam" then
   goal.scope="EachParticipant"
  end
 end
 if not mode.rules.raceEnabled then
  if mode.rules.raceRoute then mode.rules.raceRoute="" end
  if mode.rules.raceFinish then mode.rules.raceFinish="" end
  if mode.rules.raceFailureZone then mode.rules.raceFailureZone="" end
 end
 return mode
end

local function defaultRules(mode,schema)
 local rules={}
 for id,field in (schema and schema.rules) or {} do rules[id]=field.default end
 for id,value in mode.rules do rules[id]=value end
 return rules
end

function Config.validateValues(game,schema)
 local mode=Config.makeMode(game)
 Rules.resolve(schema.rules,mode.rules)
 for _,entry in mode.formats do Formats.resolve(entry,schema) end
 for _,goal in mode.goals or {} do
  local spec=assert(schema.goalHandlers[goal.kind],"Unknown objective type")
  Data.text(goal.name,100,true)
  assert(table.find({"TeamA","TeamB","EachParticipant","EachTeam","Everyone"},goal.scope),"Choose who the objective applies to")
  assert(type(goal.endsMatch)=="boolean" and (goal.finishOutcome==nil or (goal.endsMatch
   and table.find({"Victory","Defeat"},goal.finishOutcome))),"Invalid objective finish outcome")
  Rules.resolve(spec.parameters or {},goal.parameters)
 end
end

-- Lightweight synchronous authoring feedback. Server compatibility still owns
-- physical spawn clearance, route geometry and launch rules.
function Config.readiness(document,game,schema,defaults)
 local mode=Config.prepare(game,defaults)
 local rules=defaultRules(mode,schema)
 local missing,invalid,details={},{},{}
 local function report(list,message,detail)
  table.insert(list,message)
  detail.message=message
  table.insert(details,detail)
 end
 if schema and schema.rules then
  for key,value in rules do
   local field=schema.rules[key]
   if field and not Rules.valueAllowed(field,value) then
    report(invalid,"Review "..field.label..".",{code="rule",key=key,current=value,spec=field})
   end
  end
  for _,goal in mode.goals or {} do
   local handler=schema.goalHandlers[goal.kind]
   for key,value in goal.parameters or {} do
    local field=handler and handler.parameters and handler.parameters[key]
    if field and not Rules.valueAllowed(field,value) then
     report(invalid,"Review "..field.label..".",{code="goal",goal=goal.id,key=key,current=value,spec=field})
    end
   end
  end
  local ok=pcall(Config.validateValues,game,schema)
  if not ok and #invalid==0 then
   report(invalid,"Open Game Rules and review the match format and objective settings.",{code="rule"})
  end
 end
 local issues={}
 local candidates=Objectives.candidates(document,game.id)
 Objectives.validate(mode.objectiveRequirements,game.bindings or {},candidates,issues,function(detail)
  local requirement=detail.requirement
  detail.bound=game.bindings and game.bindings[requirement.id] or {}
  if detail.code=="bindingCount" or detail.code=="wrongTarget" then
   if detail.code=="bindingCount" and requirement.cardinality=="Ordered" then
    local group,consistent=nil,true
    for index,id in ipairs(detail.bound) do
     local candidate=candidates[id]
     if not candidate or candidate.capability~="Checkpoint" or not candidate.group
      or candidate.sequence~=index or (group and group~=candidate.group) then consistent=false;break end
     group=candidate.group
    end
    if consistent and detail.current<512 then detail.properties={sequence=detail.current+1,group=group} end
   end
   local available=0
   local stages={}
   for _,candidate in candidates do
    if candidate.capability~=requirement.capability then continue end
    local stage=Objectives.checkpointKey(candidate.id,candidate.checkpointGroup)
    if not stages[stage] then available+=1;stages[stage]=true end
   end
   detail.available=available
  end
  report(missing,issues[#issues],detail)
 end)
 local predecessors,requirements={},{}
 for _,item in mode.objectiveRequirements do requirements[item.id]=item end
 for _,goal in mode.goals or {} do
  local spec=schema and schema.goalHandlers and schema.goalHandlers[goal.kind]
  local targets=spec and spec.objectives
  local count=#(goal.objectives or {})
  local function goalIssue(message)
   report(missing,goal.name.." · "..message,{code="goal",goal=goal.id})
  end
  if targets and count<targets.min then
   goalIssue(string.format("Target groups: %d selected, at least %d required. Use Add target group.",count,targets.min))
  elseif spec and count>(targets and targets.max or 0) then
   goalIssue(string.format("Target groups: %d selected, at most %d allowed. Remove the extra target groups.",count,targets and targets.max or 0))
  end
  for _,id in goal.objectives or {} do
   local requirement=requirements[id]
   if not requirement then goalIssue("A target group is missing. Remove unavailable target group, then use Add target group and bind compatible targets.")
   elseif targets and (not table.find(targets.capabilities,requirement.capability)
    or (targets.cardinalities and not targets.cardinalities[requirement.cardinality])) then
    goalIssue("Remove target group "..requirement.name.." and use Add target group to choose a compatible replacement.")
   end
  end
  for _,id in goal.dependsOn or {} do
   if not predecessors[id] then
    goalIssue("The prerequisite must appear earlier. In Advanced objective settings, move the prerequisite earlier, or remove it and choose an earlier objective.")
   end
  end
  predecessors[goal.id]=true
  if goal.kind=="ReachCheckpoints" then
   local params=goal.parameters or {}
   if Objectives.checkpointRepetition(params)=="Alternating" and params.direction~="Both" then
    goalIssue("Route repetition is Alternating. Allow both directions or choose a different repetition setting.")
   end
   if goal.endsMatch and params.completeGoal==false then
    goalIssue("Can finish the match is On. Turn on goal completion or turn off Can finish the match.")
   end
  end
 end

 if rules.raceEnabled then
  for _,detail in Rules.raceTargetIssues(rules,mode.objectiveRequirements) do
   if detail.key~="raceFailureZone" then
    detail.add=true
    for _,marker in Markers.list(document) do
     if marker.kind==detail.kind and (not marker.modeId or marker.modeId==game.id) then detail.add=false;break end
    end
   end
   report(missing,detail.message,detail)
  end
 end
 if not rules.raceEnabled then
  for _,goal in mode.goals or {} do if goal.kind=="FinishRace" then report(missing,goal.name.." requires Enable racing. Turn it on in Race course.",{code="raceRules"}) end end
 end
 if rules.raceEnabled and #invalid==0 and schema and schema.rules then
  for _,detail in Rules.raceIssues(rules,mode.formats) do report(invalid,detail.message,detail) end
 end
 if not rules.raceEnabled then
  for _,marker in Markers.list(document) do
   if marker.modeId and marker.modeId~=game.id then continue end
   if (marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" or marker.kind=="SpecificTankStart")
    and marker.team~="alpha" and marker.team~="bravo" then
    report(invalid,"Assign the starting team.",{code="team",entity=marker.id,current=marker.team})
   end
  end
 end
 for _,message in Opponents.issues(game.autonomous,nil,rules.bunny) do
  report(missing,message,{code="autonomous"})
 end
 local tabs=schema or {formats={one_vs_one={teams={alpha=1,bravo=1}},two_vs_two={teams={alpha=2,bravo=2}},
  three_vs_three={teams={alpha=3,bravo=3}}},formatLimits={perTeam=6,total=12,individual=12}}
 for _,entry in mode.formats do
  local ok,shape=pcall(Formats.resolve,entry,tabs)
  if not ok then report(invalid,"In Match, choose a preset or enter supported capacities when adding a custom format.",{code="format"});continue end
  if game.autonomous and game.autonomous.enabled then
   local capacity=shape.maxPlayers or 0
   for _,size in shape.teams do capacity+=size end
   if game.autonomous.minHumans>capacity then
    report(invalid,"Lower Minimum human players to "..capacity.." for "..Formats.label(Formats.id(entry))..".",{code="autonomous"})
   end
  end
  if shape.maxPlayers and not rules.raceEnabled then report(missing,"A No Teams format requires racing. Turn on Enable racing or replace the format with a team format under Match.",{code="raceRules"});continue end
  if shape.maxPlayers then
   local format=Formats.label(Formats.id(entry))
   for _,goal in mode.goals or {} do
    local params=goal.parameters or {}
    local function formatIssue(message)
     report(invalid,goal.name.." · "..message,{code="goal",goal=goal.id,format=format})
    end
    if goal.scope~="Everyone" and goal.scope~="EachParticipant" then
     if goal.kind=="DestructionPoints" then
      formatIssue("Tank destruction scoring uses teams. Remove this scoring objective or disable the No Teams format.")
     else
      formatIssue("Applies to uses teams. Choose Each participant or Everyone where available, or disable the No Teams format.")
     end
    end
    if goal.kind=="ZoneEntryScoring" then
     if params.recipient~="Individual" then formatIssue("Award points to must be Individual for No Teams. Select Individual.") end
     if params.enteringTeam and params.enteringTeam~="AnyTeam" then formatIssue("Eligible entering team must be Any team for No Teams. Select Any team.") end
    elseif goal.kind=="ReachCheckpoints" and type(params.points)=="number" and params.points>0 and params.attribution=="Team" then
     formatIssue("Checkpoint points currently go to a team. Change points attribution to the participant, set points to 0, or disable the No Teams format.")
    end
   end
  end
  local counts={}
  for _,marker in Markers.list(document) do
   if marker.modeId and marker.modeId~=game.id then continue end
   if rules.raceEnabled and marker.kind=="RaceStart" then
    local team=marker.team or "individual"
    counts[team]=1
   elseif not rules.raceEnabled and (marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" or marker.kind=="SpecificTankStart") and marker.team then
    counts[marker.team]=(counts[marker.team] or 0)+(marker.capacity or 1)
   end
  end
  local function deployment(team,required)
   local current=counts[team or "individual"] or 0
   if current>=required then return end
   report(missing,"Add deployment positions.",{code="deployment",kind=if rules.raceEnabled then "RaceStart" else "TeamSpawn",
    team=team,format=Formats.label(Formats.id(entry)),current=current,required=required})
  end
  if shape.maxPlayers then deployment(nil,1) end
  for _,team in {"alpha","bravo"} do
   if shape.teams[team] then deployment(team,if rules.raceEnabled then 1 else shape.teams[team]) end
  end

 end
 return {missing=missing,invalid=invalid,details=details,ready=#missing==0 and #invalid==0}
end

return Config
