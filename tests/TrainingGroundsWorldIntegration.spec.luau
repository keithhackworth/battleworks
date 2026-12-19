local arena=workspace:FindFirstChild("Arena")
local worlds=network:FindFirstChild("PlayerWorlds")
local original=arena:FindFirstChild("WorldScenery")
local originalId=arena:GetAttribute("WorldId")
local originalWidth=arena:GetAttribute("MapWidth")
local Simulation=require("TankSimulation")
local step=Simulation.step
local steps=0
Simulation.step=function(...)
 steps+=1
 return step(...)
end
do
 local Hardware=require("BWChassis")
 local garage=network:FindFirstChild("GarageConfiguration")
 local response=garage.OnServerInvoke(first,"Read")
 check(response.ok and #response.choices==20,"Garage exposes each class, mobility and weapon configuration")
 for _,choice in response.choices do
  local threads=Hardware.Tiers[choice.tier].threads
  if threads==1 then continue end
  local draft=choice.draft
  draft.wiring.drivetrain={bus=threads,allocation=31}
  local invalid=require("VehicleComponents").copy(draft)
  invalid.wiring.drivetrain={bus=threads,allocation=75}
  invalid.wiring.turret={bus=threads,allocation=75}
  check(not garage.OnServerInvoke(first,"Save",choice.id,invalid).ok,"Garage rejects overloading one bus even with spare capacity elsewhere")
  local saved=garage.OnServerInvoke(first,"Save",choice.id,draft)
  check(saved.ok and saved.draft.wiring.drivetrain.bus==threads,"the normal Garage saves explicit device assignments")
 end
 local reopened=garage.OnServerInvoke(first,"Read")
 for _,choice in reopened.choices do
  if Hardware.Tiers[choice.tier].threads>1 then
   check(choice.draft.wiring.drivetrain.allocation==31,"opening Garage restores the class-specific allocation")
  end
 end
end
advance(4)
check(steps==0,"the empty Training Grounds starts suspended even with menu players connected")
local testWorld=require("WorldEditorDocument").fresh()
testWorld.id="training_test"
testWorld.spawns={
 {id="start_1",slot=1,position={-45,0,34.5},heading=90},
 {id="start_2",slot=2,position={45,0,34.5},heading=270},
 {id="start_3",slot=3,position={-70,0,-70},heading=0},
 {id="start_4",slot=4,position={70,0,-70},heading=0},
 {id="start_5",slot=5,position={0,0,80},heading=0},
}
local saved=worlds.OnServerInvoke(first,"Save",{document=testWorld,revision=0})
check(saved.ok,"editor saves the test world: "..tostring(saved.message))
local play=worlds.OnServerInvoke(first,"Play",{id=testWorld.id,revision=saved.revision})
check(play.ok and play.launch,"editor can still install its test world: "..tostring(play.message))
local testScenery=arena:FindFirstChild("WorldScenery")
remote.OnServerEvent:Fire(first,"Join",1)
check(controls[101].mode=="OnFoot" and arena:GetAttribute("WorldId")==testWorld.id,"the editor's test join keeps the test world")
local clock=os.clock
local time=clock()
os.clock=function() return time end
remote.OnServerEvent:Fire(second,"Join",1,nil,"TrainingGrounds")
check(controls[102].mode=="Menu" and arena:GetAttribute("WorldId")==testWorld.id,"Training Grounds never replaces another player's active test")
remote.OnServerEvent:Fire(first,"Menu",2)
time+=1
remote.OnServerEvent:Fire(first,"Join",3,nil,"TrainingGrounds")
os.clock=clock
check(controls[101].mode=="OnFoot" and arena:GetAttribute("WorldId")==originalId
 and arena:GetAttribute("MapWidth")==originalWidth,"Training Grounds restores the original world after the test")
check(testScenery.destroyed and original.Parent==arena,"temporary scenery is removed and original scenery is remounted")
advance(10)
do
 local Components=require("VehicleComponents")
 local published=0
 local classes={}
 for _,slot in royale.slots do
  local tank=slot.tank
  if not tank then continue end
  local state=assert(snapshots[tank.id],"public tank is published after the original world returns")
  local installed=Components.get(tank.state)
  local assembly=Components.resolve(Components.decodeAssembly(assert(state.assembly,"public snapshot carries its installed assembly")))
  check(assembly.Installed.Chassis==installed.Installed.Chassis and assembly.Installed.Weapon==installed.Installed.Weapon,
   "public tank art and projectile mounts are based on the server-installed assembly")
  check(tank.hitbox.Size.Y==installed.Chassis.Hitbox.Y and state.tankType==tank.kind,
   "public training hitbox uses the live chassis height")
  local class=installed.Chassis.VisualClass
  classes[class]=true
  check(tank.hardware.tier==installed.Computer.Tier,"training personalities keep the installed computer tier")
  published+=1
 end
 check(published>0,"Training Grounds restores the public fleet")
 for _,class in require("TankClasses").Order do
  check(classes[class],"randomized training fleet includes "..class)
 end
end

do
 local now=os.clock()
 local originalClock=os.clock
 os.clock=function() return now end
 local function tick()
  local before=steps
  heartbeat:Fire(1/60)
  return steps>before
 end
 check(tick(),"first admitted Training Grounds participant wakes the fixed step")
 now+=1
 remote.OnServerEvent:Fire(second,"Join",2,nil,"TrainingGrounds")
 check(controls[102].mode=="OnFoot","second player joins Training Grounds")
 remote.OnServerEvent:Fire(first,"Menu",4)
 now+=31
 check(tick(),"another player on foot keeps the simulation active after 30 seconds")
 remote.OnServerEvent:Fire(second,"Menu",3)
 now+=29.9
 check(tick(),"after the last player leaves, the simulation runs for the grace period")
 now+=.2
 check(not tick(),"the simulation stops after the grace period")
 remote.OnServerEvent:Fire(first,"Join",5,nil,"TrainingGrounds")
 check(tick(),"rejoining after suspension resumes the fixed step")
 remote.OnServerEvent:Fire(first,"Menu",6)
 now+=25
 remote.OnServerEvent:Fire(first,"Join",7,nil,"TrainingGrounds")
 now+=10
 check(tick(),"rejoining during grace cancels the previous idle deadline")
 players.PlayerRemoving:Fire(first)
 now+=29.9
 check(tick(),"disconnect starts the same grace period")
 now+=.2
 check(not tick(),"disconnecting the last participant also suspends the simulation")
 os.clock=originalClock
end
do
 -- Keep the synthetic round fixture alongside the real production registry.
 local ArenaService=require("ArenaService")
 local ArenaCatalog=require("ArenaCatalog")
 local original=ArenaService.roblox
 local baseClock=os.clock
 os.clock=function()return baseClock()+200 end
 local function addFixture(registry)
 registry:register("practice_fixture",1,{rules={},formats={duel={teams={alpha=1,bravo=1}}},
  requirements={markers={{kind="TeamSpawn",perTeam="teamCapacity"}}},validateTeamSpawns=true})
 registry:registerRuntime("practice_fixture",1,{
  countdown=function()return .05 end,
  evaluate=function(ctx)
   local state=ctx.view()
   if state.roundTime>=.05 then return {kind="Round",final=state.round==2,result={draw=true}} end
  end,
 })
 end
 ArenaService.roblox=function(_,options)
  addFixture(options.registry)
  local service=ArenaService.new({catalog=ArenaCatalog.new(ArenaCatalog.memory(),function()return "fixture-version" end),
   registry=options.registry,authorize=options.authorize,loadWorld=options.loadWorld})
  service:saveModeDraft(102,{id="practice_fixture",name="Test Fixture",description="",instructions="",schemaVersion=1,
   enabled=true,implementation="practice_fixture",implementationVersion=1,formats={"duel"},selection={policy="AnyCompatibleWorld"}},0)
  return service
 end
 local ids=Instance.new("StringValue");ids.Name="ArenaDeveloperUserIds";ids.Value="102";ids.Parent=config
 local doc=require("WorldEditorState").copy(testWorld)
 local Markers=require("GameplayMarkers")
 doc.gameplay.markers={Markers.new("TeamSpawn","alpha_spawn",-30,0),Markers.new("TeamSpawn","bravo_spawn",30,0)}
 doc.gameplay.markers[2].team="bravo"
 local function testRequest(action,payload)
  local response=worlds.OnServerInvoke(second,action,payload)
  check(response.ok,tostring(response.message))
  return response
 end
 local choices=testRequest("ArenaTestOptions",{document=doc})
 local optionsById={}
 for _,choice in choices.modes do optionsById[choice.id]=choice end
 check(optionsById.practice_fixture.formats.duel.eligible and optionsById.team_deathmatch.builtin
  and optionsById.team_deathmatch.formats.one_vs_one.eligible and #choices.participants>0,"standard registry exposes playable Deathmatch alongside the synthetic fixture")
 local match=testRequest("ArenaTestStart",{document=doc,mode={id="practice_fixture",draftRevision=1},format="duel",rules={},
  participants={{id="owner",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"},
  {id="dummy",kind="Stationary",team="bravo",tankId="stock:Rattler"}}}).match
 check(match.state=="Countdown" and arena:GetAttribute("WorldId")==doc.id,"native test stages the authorized unpublished editor draft")
 remote.OnServerEvent:Fire(second,"Join",4,nil,"ArenaEditorTest")
 check(controls[102].mode=="Tank" and controls[102].selected==match.id..":1:1:owner","native test seats the participant directly in its temporary tank: "..tostring(controls[102].message))
 advance(8)
 check(controls[102].selected==match.id..":1:2:owner","round reset replaces the temporary deployed tank and restores the match snapshot")
 advance(12)
 local result=testRequest("ArenaTestState",{matchId=match.id}).match
 check(result.state=="Results" and result.results.draw and #result.results.rounds==2 and not result.results.rewardEligible,"native test reaches a reward-ineligible result")
 check(arena:GetAttribute("WorldId")==originalId and controls[102].mode=="Menu","cleanup restores Training Grounds and releases the participant")
 local restart=testRequest("ArenaTestRestart",{matchId=match.id}).match
 check(restart.run==2 and restart.state=="Countdown","restart stages the immutable test snapshot again")
 advance(40)
 remote.OnServerEvent:Fire(second,"Join",5,nil,"ArenaEditorTest")
 check(controls[102].selected==match.id..":2:1:owner","restart admits the same participant with a fresh tank lease")
 remote.OnServerEvent:Fire(second,"Menu",6)
 check(arena:GetAttribute("WorldId")==originalId and controls[102].mode=="Menu","leaving an active test restores Training Grounds")
 local originalGuid=http.GenerateGUID
 http.GenerateGUID=function() return "imported-world-match-guid" end
 local imported=require("WorldEditorState").copy(doc)
 imported.id="imported_test_world"
 local nextTest=testRequest("ArenaTestStart",{document=imported,mode={id="practice_fixture",draftRevision=1},format="duel",
  participants={{id="owner",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"},
   {id="dummy",kind="Stationary",team="bravo",tankId="stock:Rattler"}}}).match
 check(arena:GetAttribute("WorldId")==imported.id and nextTest.id~=match.id,"testing an imported world replaces the abandoned test")
 local lateReturn=worlds.OnServerInvoke(second,"ArenaTestReturn",{matchId=match.id})
 check(not lateReturn.ok and testRequest("ArenaTestState",{matchId=nextTest.id}).match.id==nextTest.id,
  "a delayed return from the previous test cannot close the new test")
 testRequest("ArenaTestReturn",{matchId=nextTest.id})
 http.GenerateGUID=originalGuid
 local saves=worlds.OnServerInvoke(second,"List")
 check(saves.ok and #saves.worlds==0,"the owner's unpublished Arena test never creates a saved world")
 do
  local deathmatchMode=optionsById.team_deathmatch
  local payload={document=doc,mode={id=deathmatchMode.id,version=deathmatchMode.version},format="one_vs_one",
   rules={scoreLimit=2,respawnDelay=.2},participants={
    {id="pilot",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"},
    {id="dummy",kind="Stationary",team="bravo",tankId="stock:Rattler"},
   }}
  advance(40)
  local started=testRequest("ArenaTestStart",payload).match
  remote.OnServerEvent:Fire(second,"Join",7,nil,"ArenaEditorTest")
  local pilot=royale.members[102].tank
  local dummy=royale.options.tanks[started.id..":1:1:dummy"]
  check(pilot and dummy and pilot.arenaTeam=="alpha" and dummy.arenaTeam=="bravo","native Deathmatch deploys into both authored team positions")
  check(started.viewerTeam=="alpha","initial match view identifies the human team")
  check(pilot.state.arenaTeam=="alpha" and dummy.state.arenaTeam=="bravo","human and autonomous tank render states carry authoritative teams")
  local reading=royale:reading(royale.members[102])
  check(reading.arenaTeam=="alpha" and reading.arenaTeamName==pilot.state.arenaTeamName,"initial control message includes the deployed team")
  advance(10)
  check(pilot.state.arenaTeam=="alpha" and dummy.state.arenaTeam=="bravo","snapshot refresh preserves both assignments")
  local before=pilot.state.position
  bwRun.OnServerEvent:Fire(second,"while true:\n    fire()",1,pilot.id,pilot.state.controlEpoch)
  advance(30)
  check(pilot.state.position==before and (pilot.state.weaponShotSerial or 0)==0,"the production countdown freezes movement and fire")
  local previousCast=workspace.Spherecast
  workspace.Spherecast=function(_,origin,_,delta,params)
   if params.FilterDescendantsInstances[1]==pilot.hitbox and dummy.state.health>0 then
    return {Instance=dummy.hitbox,Position=origin+delta.Unit*.01,Distance=.01}
   end
  end
  advance(285)
  check(dummy.state.health==100 and (pilot.state.weaponShotSerial or 0)>0,"native projectile impacts respect spawn protection: health "..dummy.state.health.." shots "..tostring(pilot.state.weaponShotSerial).." BW "..tostring(pilot.state.bwMessage).." zone "..tostring(pilot.state.configurationZone))
  local attempts=0
  while dummy.state.health>0 and attempts<1500 do advance(1);attempts+=1 end
  check(dummy.state.health==0,"existing projectile combat destroys the enemy tank in the production runtime")
  local stop=network:FindFirstChild("BWStop")
  stop.OnServerEvent:Fire(second,2,pilot.id,pilot.state.controlEpoch)
  pilot.state.position=Vector3.new(30,0,0)
  advance(36)
  check(not royale.options.tanks[dummy.id..":2"],"occupied spawn retries without creating a replacement")
  pilot.state.position=before
  advance(40)
  dummy=royale.options.tanks[dummy.id..":2"]
  check(dummy and dummy.state.health==100 and dummy.kind=="Rattler" and dummy.state.weaponId=="weapon.gatling","native respawn restores the pinned tank and full health")
  check(dummy.state.arenaTeam=="bravo" and dummy.state.arenaTeamName~=nil,"respawn restores the autonomous tank team identity")
  bwRun.OnServerEvent:Fire(second,"while true:\n    fire()",3,pilot.id,pilot.state.controlEpoch)
  attempts=0
  while controls[102].mode=="Tank" and attempts<1800 do advance(1);attempts+=1 end
  workspace.Spherecast=previousCast
  local finished=testRequest("ArenaTestState",{matchId=started.id}).match
  check(finished.state=="Results" and finished.scores.alpha==2 and finished.results.winnerTeam=="alpha" and not finished.results.rewardEligible,
   "native Deathmatch scores the respawned opponent and finishes at the score limit")
  check(arena:GetAttribute("WorldId")==originalId and not royale.options.tanks[dummy.id],"results clean temporary combat state and restore Training Grounds")
  testRequest("ArenaTestReturn",{matchId=started.id})
  for index,team in {"alpha","bravo"} do
   doc.gameplay.markers[index]=Markers.new("TeamSpawnGroup",team.."_group",if index==1 then -50 else 50,0)
   doc.gameplay.markers[index].team=team
   doc.gameplay.markers[index].capacity=3
  end
  local expanded=testRequest("ArenaTestOptions",{document=doc})
  local builtin
  for _,choice in expanded.modes do if choice.builtin then builtin=choice;break end end
  check(builtin.formats.two_vs_two.eligible and builtin.formats.three_vs_three.eligible,"Deathmatch validates authored 2v2 and 3v3 groups")
  for count,format in {[2]="two_vs_two",[3]="three_vs_three"} do
   payload.format=format
   payload.participants={{id="pilot",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"}}
   for i=1,count-1 do table.insert(payload.participants,{id="alpha_"..i,kind="Stationary",team="alpha",tankId="stock:Boomer"}) end
   for i=1,count do
    table.insert(payload.participants,{id="bravo_"..i,kind=if i==1 then "Bunny" else "Stationary",team="bravo",tankId="stock:Rattler"})
   end
   local sized=testRequest("ArenaTestStart",payload).match
   local deployed=0
   for _,tank in royale.options.tanks do if tank.arenaMatchId==sized.id then deployed+=1 end end
   local bot=royale.options.tanks[sized.id..":1:1:bravo_1"]
   check(sized.state=="Countdown" and deployed==count*2 and bot and bot.state.bwRunning,
    "standard "..format.." deploys all slots with one human and a validated Bunny tank")
   testRequest("ArenaTestReturn",{matchId=sized.id})
  end
  local draft=testRequest("ArenaSaveMode",{revision=0,mode={
   schemaVersion=1,name="Asymmetric Exercise",description="",instructions="",enabled=true,
   implementation="team_deathmatch",implementationVersion=1,formats={{teamSizes={1,3}}},
   selection={policy="AnyCompatibleWorld"},
  }}).draft
  check(draft.value.id:match("^m_")~=nil,"the production editor assigns the new game mode identity")
  payload.mode={id=draft.value.id,draftRevision=draft.revision}
  payload.format="teams_1_3"
  payload.rules={}
  payload.participants={{id="pilot",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"}}
  for index=1,3 do
   table.insert(payload.participants,{id="opponent_"..index,kind="Stationary",team="bravo",tankId="stock:Rattler"})
  end
  local asymmetric=testRequest("ArenaTestStart",payload).match
  local capacities={alpha=0,bravo=0}
  for _,tank in royale.options.tanks do
   if tank.arenaMatchId==asymmetric.id then capacities[tank.arenaTeam]+=1 end
  end
  check(asymmetric.state=="Countdown" and capacities.alpha==1 and capacities.bravo==3,
   "the production Arena editor host deploys the ordered 1v3 slots")
  testRequest("ArenaTestReturn",{matchId=asymmetric.id})
  local combined=require("WorldEditorState").copy(doc)
  combined.id="terrain_zone_runtime"
  local heightfield=require("WorldHeightfield")
  combined.settings.terrain=heightfield.new(combined.settings.width,combined.settings.depth)
  heightfield.brush(combined.settings.terrain,combined.settings.width,combined.settings.depth,Vector3.zero,"Raise",20,5,1,0,1)
  local marker=Markers.new("ScoringZone","combined_zone",0,0)
  marker.properties.verticalMode="TerrainRelative"
  marker.properties.width=20;marker.properties.depth=20;marker.properties.height=4;marker.properties.bottomOffset=-1
  marker.contactEffects={damage="Destroy",force="None"}
  table.insert(combined.gameplay.markers,marker)
  local game={id="combined_game",name="Combined zone",definition={formats={"one_vs_one"},
   rules={scoreLimit=0,respawnDelay=3},
   objectiveRequirements={{id="zone",name="Zone",capability="ScoringZone",cardinality="Many"}},
   goals={{id="score_zone",name="Score zone",description="",kind="ZoneEntryScoring",scope="Everyone",endsMatch=false,
    objectives={"zone"},parameters={recipient="OpposingTeam",points=1,repeatPolicy="OnceDeployment"}}}},bindings={zone={marker.id}}}
  local started=testRequest("ArenaTestStart",{authoring={authoringVersion=1,global=combined,games={game}},gameId=game.id,
   format="one_vs_one",participants={{id="pilot",userId=102,kind="Player",team="alpha",tankId="stock:Boomer"},
   {id="dummy",kind="Stationary",team="bravo",tankId="stock:Rattler"}}}).match
  remote.OnServerEvent:Fire(second,"Join",8,nil,"ArenaEditorTest")
  advance(185)
  local falling=royale.members[102].tank
  check(falling and falling.state.health==100,"combined scoring zone test deploys a living tank")
  falling.state.position=Vector3.new(0,30,0)
  falling.state.lift=30
  require("VehicleMotion").setVelocity(falling.state,Vector3.new(0,-100,0))
  local attempts=0
  while falling.state.health>0 and attempts<180 do advance(1);attempts+=1 end
  check(falling.state.health==0,"the production physics loop destroys a tank falling into a terrain-relative scoring zone")
  local scored=testRequest("ArenaTestState",{matchId=started.id}).match
  check(scored.scores.alpha==0 and scored.scores.bravo==1,"the production scoring-zone effect awards exactly one point before destruction")
  local history=testRequest("ArenaTestDiagnostics",{matchId=started.id}).diagnostics.events
  local scoreIndex,deathIndex
  for index,event in history do
   if event.kind=="ZoneEntryCredited" and event.detail.participant=="pilot" then scoreIndex=index end
   if event.kind=="TankDestroyed" and event.detail.participant=="pilot" then deathIndex=index end
  end
  check(scoreIndex and deathIndex and scoreIndex<deathIndex,"authoritative score precedes the normal tank destruction event")
  testRequest("ArenaTestReturn",{matchId=started.id})
 end
 ArenaService.roblox=original
 os.clock=baseClock
end
do
 local now=os.clock()
 local clock=os.clock
 os.clock=function() return now+400 end
 local sandbox=require("WorldEditorDocument").editorFresh()
 sandbox.id="no_start_sandbox"
 local saved=worlds.OnServerInvoke(second,"Save",{document=sandbox,revision=0})
 check(saved.ok,"Playground saves a blank sandbox")
 local launched=worlds.OnServerInvoke(second,"SandboxPlay",{id=sandbox.id,revision=saved.revision})
 check(launched.ok and launched.launch,"Playground installs the sandbox without an Arena match: "..tostring(launched.message))
 remote.OnServerEvent:Fire(second,"Join",900,nil,"WorldSandbox")
 local sandboxTank
 for _,part in arena:GetChildren() do
  if part:GetAttribute("TankId")=="sandbox:"..second.UserId then sandboxTank=part;break end
 end
 check(controls[102].mode=="Tank" and controls[102].selected=="sandbox:102" and sandboxTank,
  "Playground seats the owner directly in a temporary stock tank without loading Motor Pool")
 remote.OnServerEvent:Fire(second,"Menu",901)
 check(controls[102].mode=="Menu" and sandboxTank.destroyed and arena:GetAttribute("WorldId")==originalId,
  "leaving a Playground sandbox removes the temporary tank and restores Training Grounds")
 os.clock=clock
end
do
 local grant=config:FindFirstChild("ArenaDeveloperUserIds")
 if not grant then grant=Instance.new("StringValue");grant.Name="ArenaDeveloperUserIds";grant.Parent=config end
 grant.Value=tostring(second.UserId)
 local clock=os.clock
 local now=clock()+800
 os.clock=function()return now end
 local opened=worlds.OnServerInvoke(second,"Playground",{training=true,authoring=true})
 check(opened.ok and opened.trainingDraft and opened.document.id=="playground","training editor uses the startup world source: "..tostring(opened.message))
 opened.document.name="Training Grounds preview fixture"
 local saved=worlds.OnServerInvoke(second,"Save",{document=opened.document,revision=opened.revision})
 check(saved.ok and arena:GetAttribute("WorldName")~="Training Grounds preview fixture","saving the system draft leaves the live terrain installed")
 local played=worlds.OnServerInvoke(second,"SandboxPlay",{id="playground",revision=saved.revision,trainingPreview=true})
 check(played.ok and arena:GetAttribute("WorldName")=="Training Grounds preview fixture","training preview installs its acknowledged draft: "..tostring(played.message))
 local terrain=arena:FindFirstChild("PlaygroundTerrain")
 check(terrain and terrain:FindFirstChild("ConfigurationZone"),"training preview retains the course and configuration zones")
 remote.OnServerEvent:Fire(second,"Join",902,nil,"WorldSandbox")
 check(controls[102].mode=="Tank","the preview admits the owner to a temporary tank")
 remote.OnServerEvent:Fire(second,"Menu",903)
 check(arena:GetAttribute("WorldId")==originalId and original.Parent==arena,"the preview restores the original Training Grounds")
 os.clock=clock
end
Simulation.step=step
print("Training Grounds world isolation passed")
end
