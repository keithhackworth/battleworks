-- World-authored games compile to the same trusted definition as legacy modes.
local Data=require(script.Parent.ArenaData)
local Formats=require(script.Parent.ArenaFormats)
local Objectives=require(script.Parent.ArenaObjectives)
local Markers=require(script.Parent.GameplayMarkers)
local Rules=require(script.Parent.ArenaRules)
local Config={}
Config.runtime="team_deathmatch"
Config.markerCapabilities={RaceCheckpoint="Checkpoint",RaceFinish="Finish",ScoringZone="ScoringZone",OccupancyZone="OccupancyZone",ObjectiveZone="Destination"}
Config.commonRules={
 Match={"duration","scoreLimit","respawn","respawnDelay","overtime"},
 Combat={"weapons","weaponDamage","contactDamage","collisionDamage","friendlyFire","environmentKills","environmentPoints","enemyScore"},
 Racing={"raceLaps","raceAttempts","raceDuration","raceAttemptDuration","raceOutcome","raceFinishPolicy","raceGrace","raceStagger"},
}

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

function Config.requirement(game,id,name,capability,cardinality)
 local definition=Config.editDefinition(game)
 definition.objectiveRequirements=definition.objectiveRequirements or {}
 for _,item in definition.objectiveRequirements do if item.id==id then return item end end
 local item={id=id,name=name,capability=capability,cardinality=cardinality}
 table.insert(definition.objectiveRequirements,item)
 return item
end

function Config.enableRace(game,enabled)
 local definition=Config.editDefinition(game)
 local rules=definition.rules
 rules.raceEnabled=enabled
 if not enabled then
  -- Dormant course bindings remain authored and are ignored in the compiled mode.
  return
 end
 rules.raceRoute=rules.raceRoute or "race_course"
 rules.raceFinish=rules.raceFinish or "race_finish"
 Config.requirement(game,rules.raceRoute,"Course checkpoints","Checkpoint","Route")
 Config.requirement(game,rules.raceFinish,"Finish line","Finish","One")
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

function Config.prepare(game,defaults)
 local mode=Config.makeMode(game,defaults)
 mode.objectiveRequirements=Config.activeRequirements(mode)
 local format=mode.formats[1]
 local individual=type(format)=="table" and type(format.teamSizes)=="table" and #format.teamSizes==0
 for _,goal in mode.goals or {} do
  if goal.kind=="DestructionPoints" then
   goal.scope=individual and "EachParticipant" or "EachTeam"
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
 local missing,invalid={},{}
 if schema and schema.rules then
  local ok,problem=pcall(Config.validateValues,game,schema)
  if not ok then
   local key=tostring(problem):match("Invalid value for ([%w_-]+)")
   local field=key and schema.rules[key]
   table.insert(invalid,field and ("Review "..field.label..".") or "Review the rules or objective values.")
  end
 end
 local issues={}
 Objectives.validate(mode.objectiveRequirements,game.bindings or {},Objectives.candidates(document,game.id),issues)
 for _,issue in issues do
  if issue:find(": bind ",1,true) then table.insert(missing,issue)
  else table.insert(missing,"Review "..(issue:match("^[^:]+") or "an objective").." target bindings.") end
 end
 local goalIds,requirementIds={},{}
 for _,goal in mode.goals or {} do goalIds[goal.id]=true end
 for _,item in mode.objectiveRequirements do requirementIds[item.id]=true end
 for _,goal in mode.goals or {} do
  local spec=schema and schema.goalHandlers and schema.goalHandlers[goal.kind]
  if spec and spec.objectives and #(goal.objectives or {})<spec.objectives.min then table.insert(missing,goal.name..": choose a target requirement.") end
  for _,id in goal.objectives or {} do if not requirementIds[id] then table.insert(missing,goal.name..": choose a target requirement.") end end
  for _,id in goal.dependsOn or {} do if not goalIds[id] then table.insert(missing,goal.name..": choose a prerequisite.") end end
 end
 if rules.raceEnabled and (not rules.raceRoute or not rules.raceFinish) then table.insert(missing,"Choose race checkpoints and a finish line.") end
 if not rules.raceEnabled then
  for _,goal in mode.goals or {} do if goal.kind=="FinishRace" then table.insert(missing,goal.name..": enable racing.") end end
 end
 if rules.raceEnabled and (rules.raceOutcome=="First" or rules.raceOutcome=="FirstTeam")
  and ((rules.raceAttempts or 1)>1 or (rules.raceStagger or 0)>0) then
  table.insert(invalid,"First finish needs simultaneous starts and a single attempt.")
 end
 local tabs=schema or {formats={one_vs_one={teams={alpha=1,bravo=1}},two_vs_two={teams={alpha=2,bravo=2}},
  three_vs_three={teams={alpha=3,bravo=3}}},formatLimits={perTeam=6,total=12,individual=12}}
 for _,entry in mode.formats do
  local ok,shape=pcall(Formats.resolve,entry,tabs)
  if not ok then table.insert(invalid,"Choose a valid player format.");continue end
  if shape.maxPlayers and not rules.raceEnabled then table.insert(missing,"Enable racing or choose teams.");continue end
  local counts={}
  for _,marker in Markers.list(document) do
   if marker.modeId and marker.modeId~=game.id then continue end
   if rules.raceEnabled and marker.kind=="RaceStart" then
    local team=marker.team or "individual"
    counts[team]=(counts[team] or 0)+1
   elseif not rules.raceEnabled and (marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup") and marker.team then
    counts[marker.team]=(counts[marker.team] or 0)+(marker.capacity or 1)
   end
  end
  local prefix=if #mode.formats>1 then Formats.label(Formats.id(entry)).." · " else ""
  if shape.maxPlayers and (counts.individual or 0)<shape.maxPlayers then
   table.insert(missing,prefix.."Add "..shape.maxPlayers.." race starts without a team.")
  end
  for _,team in {"alpha","bravo"} do
   local count=shape.teams[team]
   if count and (counts[team] or 0)<count then
    table.insert(missing,prefix..Config.teamName(game,team)..": add "..count..(if rules.raceEnabled then " race starts." else " tank starting positions."))
   end
  end
 end
 return {missing=missing,invalid=invalid,ready=#missing==0 and #invalid==0}
end

return Config
