local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Host=require("ArenaEditorHost")
local Sessions=require("ArenaTestSessions")
local Setup=require("ArenaMatchSetup")
local Royale=require("BattleRoyale")
local Match=require("ArenaMatch")
local Config=require("BattleRoyaleConfig")
local BW=require("BWController")
local Markers=require("GameplayMarkers")

local registry=Definitions.new()
local mode=registry:editorModes()[1].mode
local service={registry=registry}
function service:listPublished() return {} end
function service:listDrafts() return {} end
function service:evaluate(definition,_,world)
 local rules=Data.copy(definition.rules)
 rules.respawn=true;rules.respawnDelay=0;rules.scoreLimit=100;rules.spawnProtection=0
 rules.environmentKills=true;rules.environmentPoints=2
 return {eligible=true,rules=rules,objectives=world.metadata.objectiveBindings and world.metadata.objectiveBindings[definition.id] or {},issues={}}
end

local now,created,removed=0,0,0
local loadedCollisionDiagnostics
local player={UserId=41}
local member={player=player,inBattle=true,revision=1}
local characters={seat=function() end,alive=function()return true end,restore=function()end}
local royale=Royale.new({count=0,clock=function()return now end,characters=characters,
 select=function()end,notify=function()end})
royale.members[41]=member
local host=Host.new({clock=function()return now end,checkAvailable=function()end,
 load=function(_,_,_,diagnostics)loadedCollisionDiagnostics=diagnostics end,
 restore=function()end,leave=function() member.tank=nil end,remove=function()removed+=1 end,
 unseat=function() member.tank=nil end,
 possess=function(_,tank,manual)
  if tank then royale:possessTestTank(member,tank,manual) else member.tank=nil end
 end,
 spawn=function(matchId,_,_,slot,_,pose,life)
  created+=1
  local id=slot.id.."_"..life
  return {id=id,arenaMatchId=matchId,arenaParticipant=slot.id,arenaTeam=slot.team,arenaLife=life,slot={epoch=0},
   hitbox={SetAttribute=function()end},state={generation=0,health=100,tankName="Test Boomer",position=Vector3.new(pose.x,pose.y,pose.z)}}
 end,
 startBunny=function(tank)
  tank.bw={status="running",instructions={},index=1,marker=created,stop=function(self) self.status="stopped" end}
  tank.state.bwRunning=true
  return true
 end})
local sessions=Sessions.new({possessionHost=host,createHost=function(config)return host:create(config)end,
 validateWorld=function(document)return document end,
 authorizeParticipant=function(actor,user)return actor==user end,
 resolveTank=function(_,_,_,_,behavior)
  return {name="Test Boomer",assembly={Weapon="weapon.cannon"},hardware={},source=behavior=="Bunny" and "stop()" or nil}
 end,
 newId=function()return "possession_match" end})
local markers={}
for index=1,6 do
 local marker=Markers.new("TeamSpawn","start_"..index,index*8,0)
 marker.team=if index<=3 then "alpha" else "bravo"
 table.insert(markers,marker)
end
local input={document={id="test_world",objects={},settings={width=320,depth=320},gameplay={markers=markers}},
 mode={id=mode.id,version=registry:editorModes()[1].version},format="three_vs_three",testRoster={tankId="stock:Boomer",behavior="Bunny"}}
assert(not pcall(sessions.start,sessions,service,41,false,input),"nondevelopers cannot request the auto roster")
local started=sessions:start(service,41,true,input)
local match=assert(sessions.matches[started.id])
assert(created==6 and started.possession.total==6 and not started.possession.ready)
assert(not pcall(sessions.request,sessions,nil,41,true,"ArenaTestPossess",{matchId=started.id,direction=1}),"no cycling before admission")
local first=assert(host:takeTank(41))
royale:seatReplacement(member,first)
assert(first.arenaManualOverride and not first.state.bwRunning)
sessions:step(3)
assert(match.state=="Active")
local function cycle(direction)
 return sessions:request(nil,41,true,"ArenaTestPossess",{matchId=started.id,direction=direction}).match
end
local inputEpoch=first.state.controlEpoch
first.command={fire=true,throttle=1}
first.state.health=71
first.state.weaponCooldown=2
first.state.ammunition=7
local vm,position=first.bw,first.state.position
for index=2,6 do
 local view=cycle(1)
 assert(view.possession.index==index and view.raceViewer=="test_"..index)
 assert(view.possession.team==(if index<=3 then "alpha" else "bravo"))
 assert(view.viewerTeam==view.possession.team,"scoreboard follows the currently possessed team")
end
assert(cycle(1).possession.index==1 and cycle(-1).possession.index==6 and cycle(1).possession.index==1)
assert(royale:controlled(player,first.id,inputEpoch)==nil,"old input packet rejected after handoff")
assert(first.state.health==71 and first.state.position==position and first.bw==vm)
assert(first.state.weaponCooldown==2 and first.state.ammunition==7 and not first.command.fire)
assert(created==6 and removed==0,"cycling does not spawn or remove a tank")
assert(not pcall(sessions.request,sessions,nil,41,false,"ArenaTestPossess",{matchId=started.id,direction=1}))
assert(not pcall(sessions.request,sessions,nil,99,true,"ArenaTestPossess",{matchId=started.id,direction=1}))
assert(not pcall(sessions.request,sessions,nil,41,true,"ArenaTestPossess",{matchId="stale_match",direction=1}))
assert(not pcall(sessions.request,sessions,nil,41,true,"ArenaTestPossess",{matchId=started.id,direction=0}))
local invalid=Data.copy(match.config);invalid.classification="Private"
assert(not pcall(Match.configuration,invalid))

local dying=host.active.tanks.test_4
local priorBunny=assert(dying.bw)
dying.state.supportAsset="bridge"
dying.state.lift=10
sessions:supportDestroyed({dying},"bridge",{matchId=match.config.id,participant="test_1",team="alpha"},now)
local collapse=assert(sessions:supportCause(dying,now,false))
dying.state.health=0
BW.stop(dying,"Test death")
royale:destroyed(dying,nil,false,"Environment")
match:emit({matchId=match.config.id,run=match.run,round=match.round,kind="TankDestroyed",participant="test_4",
 details={life=1,targetTeam="bravo",attacker="test_1",attackerTeam="alpha",source="Environment",cause="Environment",collapse=collapse}})
assert(match.scores.alpha==2,"environmental credit follows the participant, not the developer's seat")
cycle(1);cycle(1)
local deathView=cycle(1)
assert(deathView.possession.index==4 and deathView.possession.dying and member.tank==dying)
assert(not royale:controlled(player,dying.id,dying.state.controlEpoch),"dying tanks can be followed but cannot accept controls")
sessions:step(.1)
assert(created==6,"zero respawn delay cannot truncate death presentation")
now=Config.TestDeathSequence
assert(cycle(1).possession.index==5 and cycle(-1).possession.index==3,"finished wreck is skipped")
sessions:step(.5)
assert(member.tank~=dying and host.active.tanks.test_4.arenaLife==2)
local replacedBunny=host.active.tanks.test_4.bw
assert(priorBunny.status=="stopped" and replacedBunny~=priorBunny and replacedBunny.status=="running",
 "Arena Bunny respawn starts a fresh invocation")
sessions:step(.1)
assert(host.active.tanks.test_4.bw==replacedBunny,"the next Arena tick does not start a second invocation")
assert(cycle(1).possession.index==4 and not host:possession(41).dying,"respawned slot becomes selectable")
assert(match.scores.alpha==2 and match.config.participants[1].userId==41 and not match.config.participants[4].userId)
print("Developer roster, team-independent possession, preserved control state, death sequence, and authorization passed")

sessions:request(nil,41,true,"ArenaTestReturn",{matchId=started.id})
local world=Data.copy(input.document)
world.schemaVersion=2;world.spawns={}
world.objects={{id="global_cover",name="Global cover",type="fixture_asset",asset="Builtin/fixture",
 position={0,0,0},rotation={0,0,0},scale=1,solid=true,destructible=false,hp=100}}
table.remove(world.gameplay.markers);table.remove(world.gameplay.markers)
local pads={}
for index=1,3 do
 local id="pad_"..index
 table.insert(world.gameplay.markers,Markers.new("OccupancyZone",id,index*8,0))
 table.insert(pads,id)
end
local authors={authoring={authoringVersion=1,global=world,games={{id="cooperative",name="Cooperative pads",
 definition={formats={{teamSizes={3,1}}},goalOutcome="SharedMission",
  objectiveRequirements={{id="pads",name="Pads",capability="OccupancyZone",cardinality="Many",minimum=3}},
  goals={{id="hold",name="Hold pads",description="",kind="ZoneOccupancy",scope="TeamA",
   objectives={"pads"},parameters={duration=1,condition="DistinctZones"},endsMatch=true}}},
 bindings={pads=pads}}}},gameId="cooperative",worldRevision=9,gameRevision=4,
 format="teams_3_1",testRoster={tankId="stock:Boomer",behavior="Idle"}}
authors.authoring.games[1].exclusions={"global_cover"}
authors.authoring.games[1].additions={objects={{id="local_cover",name="Game cover",type="fixture_asset",
 asset="Builtin/fixture",position={4,0,0},rotation={0,0,0},scale=1,solid=true,destructible=false,hp=100}}}
local coop=sessions:start(service,41,true,authors)
local mission=sessions.matches[coop.id]
assert(loadedCollisionDiagnostics and loadedCollisionDiagnostics.worldId==world.id
 and loadedCollisionDiagnostics.gameId=="cooperative"
 and loadedCollisionDiagnostics.worldRevision==9 and loadedCollisionDiagnostics.gameRevision==4
 and loadedCollisionDiagnostics.globalObjectCount==1
 and loadedCollisionDiagnostics.gameObjectAdditionIds.local_cover
 and loadedCollisionDiagnostics.gameObjectExclusionIds[1]=="global_cover"
 and loadedCollisionDiagnostics.resolvedObjectCount==1,
 "authored source identity reaches the Studio collision-registration hook")
assert(#mission.config.participants==4 and mission.config.teams.alpha==3 and mission.config.teams.bravo==1,"cooperative slot sizes")
royale:seatReplacement(member,assert(host:takeTank(41),tostring(coop.state).." "..tostring(mission.results and mission.results.reason)))
sessions:step(3)
assert(cycle(-1).possession.team=="bravo","cooperative reverse cycles to bravo")
assert(#sessions:view(mission,41,true).goals==0,"opposing team goals remain hidden")
assert(cycle(1).possession.team=="alpha","cooperative forward cycles to alpha")
assert(#sessions:view(mission,41,true).goals==1,"cooperative alpha sees goal")
cycle(-1)
assert(not host.active.tanks.test_1.occupant and not host.active.tanks.test_1.bw,"idle tank has no control lease or interpreter")
local fourth=host.active.tanks.test_4
fourth.state.health=0
royale:destroyed(fourth,nil,false,"Environment")
sessions:occupancy(host.active.tanks,.6,10);sessions:flushEvents()
sessions:occupancy(host.active.tanks,.5,10.5);sessions:flushEvents()
assert(mission.pendingTestOutcome and not mission.results,"final objective waits for the dying tank")
assert(cycle(1).possession.index==1 and cycle(-1).possession.dying)
now+=Config.TestDeathSequence
sessions:step(.1)
assert(mission.results and mission.results.success,"simultaneous occupancy counts all parked test participants")

local individual=Data.copy(authors)
local game=individual.authoring.games[1]
game.definition={formats={{teamSizes={},minPlayers=1,maxPlayers=3}},rules={raceEnabled=true}}
require("WorldGameConfig").enableRace(game,true)
game.bindings={}
individual.format="individual_1_3"
table.insert(individual.authoring.global.gameplay.markers,Markers.new("RaceStart","race_start_1",12,24))
local solo=Setup.editor(service,sessions.options,41,true,individual)
assert(next(solo.teams)==nil and #solo.participants==3 and solo.participants[1].userId==41)
print("Asymmetric cooperative occupancy, team visibility, and individual test rosters passed")


local expanded=Data.copy(input)
local group=Markers.new("TeamSpawnGroup","extra_starts",64,0)
group.team="bravo";group.capacity=2
table.insert(expanded.document.gameplay.markers,group)
local full=Setup.editor(service,sessions.options,41,true,expanded)
assert(full.teams.alpha==3 and full.teams.bravo==5 and #full.participants==8)
assert(full.participants[8].team=="bravo" and full.participants[8].id=="test_8")
for index=2,4 do
 local start=Markers.new("RaceStart","race_start_"..index,index*12,24)
 table.insert(individual.authoring.global.gameplay.markers,start)
end
local fullRace=Setup.editor(service,sessions.options,41,true,individual)
assert(fullRace.maxPlayers==3 and #fullRace.participants==3,"the grid uses the configured race roster")
sessions:request(nil,41,true,"ArenaTestReturn",{matchId=coop.id})
local Geometry=require("WorldObjectGeometry")
local deck=Geometry.from({64,8,0},{0,0,5},{32,2,12},1)
group.properties.elevation=Geometry.support(deck,64,0,math.huge)
local sloped=require("SpecificTankDeployment").geometry({{id="start_deck",heading=0,box=deck}})
local Safety=require("ArenaSpawnSafety")
local originalClear=host.adapter.spawnClear
host.adapter.spawnClear=function(_,pose)
 if not pose.elevated then return true end
 return Safety.clear({tank={assembly=require("VehicleAssemblies").Boomer}},pose,expanded.document.settings,sloped,{})
end
local filled=sessions:start(service,41,true,expanded)
assert(filled.possession.total==8 and host.active.tanks.test_7 and host.active.tanks.test_8)
assert(host.active.tanks.test_7.state.position.X~=host.active.tanks.test_8.state.position.X)
for _,id in {"test_7","test_8"} do
 local position=host.active.tanks[id].state.position
 assert(math.abs(position.Y-Geometry.support(deck,position.X,position.Z,math.huge))<.001,"deployed tank is placed on its own fitted surface height")
end
assert(math.abs(host.active.tanks.test_7.state.position.Y-host.active.tanks.test_8.state.position.Y)>1)
assert(host:takeTank(41))
sessions:step(3)
local slopedMatch=sessions:matchFor(41)
local dead=host.active.tanks.test_8
dead.state.health=0
slopedMatch:emit({matchId=slopedMatch.config.id,run=slopedMatch.run,round=slopedMatch.round,kind="TankDestroyed",participant="test_8",
 details={life=1,cause="Environment",source="Environment"}})
sessions:step(.5)
local replacement=host.active.tanks.test_8
assert(replacement~=dead,"a destroyed tank can respawn onto the sloped group")
local respawned=replacement.state.position
assert(math.abs(respawned.Y-Geometry.support(deck,respawned.X,respawned.Z,math.huge))<.001,"respawn uses the resolved support height too")
host.adapter.spawnClear=originalClear
print("Developer tests fill extra spawn group positions and individual starts")

assert(sessions:leaveForQueue(41) and not sessions:matchFor(41) and not host.active,
 "switching to matchmaking cancels and releases a forgotten editor test")

-- The same human-only goal that worked with the configured developer roster
-- must also work when a quick launch supplies a temporary tank for each team.
local mountain=Data.copy(authors)
mountain.testRoster=nil
mountain.quickTest=true
mountain.format="one_vs_one"
local definition=mountain.authoring.games[1].definition
definition.formats={{teamSizes={1,1}}}
definition.goalOutcome=nil
definition.goals[1].scope="EachTeam"
definition.goals[1].parameters={duration=1,condition="Any",allowBots=false}
sessions.options.quickTank=function(_,slot)
 return {name="Quick tank",assembly={Weapon="weapon.cannon"},hardware={},
  source=if slot.kind=="Bunny" then "stop()" else nil}
end
local quickMount=sessions:start(service,41,true,mountain)
local mountainMatch=sessions:matchFor(41)
assert(quickMount.state=="Countdown",quickMount.results and quickMount.results.reason)
local roster=mountainMatch.config.participants
assert(#roster==2 and roster[1].userId==41 and roster[1].team=="alpha"
 and roster[2].kind=="Bunny" and roster[2].team=="bravo","quick test has one real player and one temporary opponent")
local goals=mountainMatch.goals.entries
assert(#goals==2 and goals[1].state.eligible[roster[1].id] and not goals[1].state.eligible[roster[2].id]
 and goals[2].state.eligible[roster[2].id] and not goals[2].state.eligible[roster[1].id],
 "each team objective gets exactly its own eligible tank")
local ordinary=table.clone(mountainMatch.config)
ordinary.testPossession=false
local valid,reason=require("ArenaGoals").checkOccupancy(ordinary)
assert(not valid and reason:find("has 0",1,true),"the same roster without possession still fails the human-only occupancy check")
local teamA=assert(host:takeTank(41))
royale:seatReplacement(member,teamA)
local switched=sessions:request(nil,41,true,"ArenaTestPossess",{matchId=quickMount.id,direction=1}).match
assert(switched.possession.team=="bravo" and member.tank.arenaTestBunny,
 "the editor can actually control the eligible opponent tank and its Bunny behavior is preserved")
sessions:request(nil,41,true,"ArenaTestReturn",{matchId=quickMount.id})

-- A host exception must identify the failed stage and preserve the cause for the author.
local createHost=sessions.options.createHost
sessions.options.createHost=function(config)
 local callbacks=createHost(config)
 callbacks.deploy=function() error("Deployment position is obstructed by East Gate") end
 return callbacks
end
local failed=sessions:start(service,41,true,input)
assert(failed.state=="Results" and failed.results.reason=="Test failed while deploying the tanks. Deployment position is obstructed by East Gate")
local failedMatch=sessions:matchFor(41)
assert(failedMatch:view(41).results.reason=="Match execution failed","shared match results do not expose private diagnostics")
assert(sessions:view(failedMatch,41,false).results.reason=="Match execution failed","non-developer views do not expose private diagnostics")
assert(sessions:view(failedMatch,42,true).results.reason=="Match execution failed","another developer cannot read the host's private failure")
sessions:request(nil,41,true,"ArenaTestReturn",{matchId=failed.id})
assert(not host.active and not sessions:matchFor(41),"failed launch can be cleared and retried")
