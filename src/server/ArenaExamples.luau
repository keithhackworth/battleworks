local Examples={}
local sections={"north_west","north_center","north_east","south_west","south_center","south_east"}
local function requirement(id,name,capability,cardinality,minimum)
 return {id=id,name=name,capability=capability,cardinality=cardinality,minimum=minimum}
end
local function goal(id,name,kind,scope,parameters,objectives)
 return {id=id,name=name,description="",kind=kind,scope=scope,parameters=parameters,objectives=objectives,endsMatch=false}
end
local function mode(id,name,instructions,rules,requirements,goals)
 return {schemaVersion=1,id=id,name=name,description=instructions,instructions=instructions,enabled=true,
  implementation="team_deathmatch",implementationVersion=1,formats={"one_vs_one","two_vs_two"},
  selection={policy="AssignedWorldsOnly",worldIds={id}},rules=rules,objectiveRequirements=requirements,goals=goals}
end

local bridge=requirement("bridge_sections","Bridge sections","Destructible","Many",6)
Examples.modes={
 mode("falling_bridges","Falling Bridges","Destroy enemy tanks directly or remove the bridge supporting them.",
  {duration=180,scoreLimit=8,environmentKills=true,environmentPoints=1,overtime=false},{}),
 mode("ravine_top_bottom","Ravine Top/Bottom","Crossers earn points at the far gate. Defenders earn points for ravine falls. Crossers can drive into the marked reset hazards to redeploy.",
  {duration=180,scoreLimit=8,overtime=false,projectileTanks="None",projectileAssets="None",projectileAssetsTeamB="Objective",
   turretTeamOverrideTeamB=true,turretLevelMinimumTeamB=true,turretOverrideMaximumTeamB=true,turretMaximumElevationTeamB=90},
  {bridge,requirement("north_route","North crossing","Checkpoint","Route",2),
   requirement("south_route","South crossing","Checkpoint","Route",2),requirement("ravine","Ravine floor","ScoringZone","Many")},
  {goal("crossings","Complete bridge crossings","ReachCheckpoints","TeamA",
   {repetition="Restartable",direction="Both",points=1,attribution="Team",completeGoal=false},{"north_route","south_route"}),
   goal("ravine_falls","Crossing tanks fall into the ravine","ZoneEntryScoring","TeamA",
    {enteringTeam="TeamA",recipient="OpposingTeam",points=1,repeatPolicy="OnceDeployment",resetCheckpoint=true,
     suppressEnvironmentalCredit=true},{"ravine"})}),
}
Examples.bindings={
 ravine_top_bottom={bridge_sections=sections,north_route={"north_gate_a","north_gate_b"},
  south_route={"south_gate_a","south_gate_b"},ravine={"ravine_floor"}},
}
local function raceExample(id,name,instructions,rules,route,failure)
 local requirements={requirement("course","Ordered course gates","Checkpoint","Route",1),
  requirement("finish","Finish line","Finish","One")}
 if failure then table.insert(requirements,requirement("failure","Failure zone","ScoringZone","Many")) end
 rules.raceEnabled=true;rules.raceRoute="course";rules.raceFinish="finish"
 rules.weapons=false;rules.weaponDamage=false
 local definition=mode(id,name,instructions,rules,requirements,{})
 definition.formats={{teamSizes={},minPlayers=1,maxPlayers=2}}
 table.insert(Examples.modes,definition)
 Examples.bindings[id]={course=route,finish={"finish_line"},failure=if failure then {"failure_area"} else nil}
end
raceExample("tank_circuit_race","Tank Circuit Race","Drive two laps in the marked direction. The first valid finish opens a finishing window.",
 {raceLaps=2,raceGrace=20,raceDuration=240,raceAttemptDuration=240},{"gate_1","gate_2","gate_3","gate_4"})
raceExample("downhill_time_trial","Downhill Time Trial","Follow the downhill gates. Each driver gets three attempts; the best adjusted time wins.",
 {raceAttempts=3,raceOutcome="Best",raceFinishPolicy="All",raceStagger=3,raceDuration=240,raceAttemptDuration=65,
  raceTankContact=false,raceFailureZone="failure",raceOnFailure="Penalty",raceCourseInfo="Static"},{"gate_1","gate_2","gate_3"},true)
return Examples
