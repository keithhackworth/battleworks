local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Config=require("WorldGameConfig")
local Authoring=require("WorldAuthoring")
local Examples=require("ArenaExamples")
local Setup=require("ArenaMatchSetup")
local Compatibility=require("ArenaCompatibility")
local Match=require("ArenaMatch")
local Markers=require("GameplayMarkers")
local Formats=require("ArenaFormats")
local registry=Definitions.new()
local schema=registry:describe()[1]
local service={registry=registry}
function service:evaluate(...) return Compatibility.evaluate(registry,...) end
local options={validateWorld=function(doc)return doc end,authorizeParticipant=function(actor,id)return actor==id end,
 resolveTank=function()return {assembly={Weapon="weapon.cannon"},hardware={}} end,newId=function() return "world_game_fixture" end}

local function fixture(index,category)
 local mode=Examples.modes[index]
 local game={id=mode.id,name=mode.name,category=category,definition={formats=Data.copy(mode.formats),
  rules=Data.copy(mode.rules),objectiveRequirements=Data.copy(mode.objectiveRequirements),goals=Data.copy(mode.goals)},
  bindings=Data.copy(Examples.bindings[mode.id])}
 return {authoring={authoringVersion=1,global=Data.copy(examples[index]),games={game}},gameId=game.id},game
end

local function setup(input,participants)
 local modes=Setup.options(service,options,1,false,input)
 assert(#modes==1)
 local format=Formats.ids(input.authoring.games[1].definition.formats)[1]
 local status=modes[1].formats[format]
 assert(status.eligible,table.concat(status.issues,"; "))
 local launch=Data.copy(input)
 launch.format=format;launch.participants=participants
 local pinned,runtime=Setup.editor(service,options,1,false,launch)
 local match=Match.new(pinned,runtime,{cleanup=function() end})
 assert(match:start() and match:step(3))
 return match
end

local bridge,pieces=fixture(1,"Bridges")
bridge.worldRevision=5;bridge.gameRevision=3
pieces.teamNames={alpha="Crossers",bravo="Defenders"}
local teams={{id="pilot",kind="Player",team="alpha",userId=1,tankId="stock:Boomer"},
 {id="guard",kind="Stationary",team="bravo",tankId="stock:Boomer"}}
local match=setup(bridge,teams)
local collisionReport=match.config.world.collisionDiagnostics
assert(collisionReport.worldId==bridge.authoring.global.id and collisionReport.gameId==pieces.id
 and collisionReport.worldRevision==5 and collisionReport.gameRevision==3
 and collisionReport.globalObjectCount==#bridge.authoring.global.objects
 and collisionReport.resolvedObjectCount==#bridge.authoring.global.objects,
 "named-game collision diagnostics retain resolved identity and source revisions")
assert(match.config.rules.environmentKills and #match.config.mode.objectiveRequirements==0)
assert(match:view(1).teamNames.alpha=="Crossers" and match.config.rewardEligible==false)
pieces.category="Racing"
local renamed=setup(bridge,teams)
assert(renamed.config.rules.environmentKills and not renamed.config.rules.raceEnabled,
 "category does not select rules or runtime")
assert(Config.readiness(bridge.authoring.global,pieces,schema).ready)

local race,course=fixture(3,"Combat")
local individuals={{id="pilot",kind="Player",userId=1,tankId="stock:Boomer"}}
local circuit=setup(race,individuals)
assert(circuit.race and circuit.config.rules.raceLaps==2 and not circuit.config.rules.weapons)
assert(Config.readiness(race.authoring.global,course,schema).ready)

do
 local solo=fixture(3)
 local document=solo.authoring.global
 table.remove(document.gameplay.markers,2)
 local game=solo.authoring.games[1]
 local Host=require("ArenaEditorHost")
 local setupOptions=table.clone(options)
 setupOptions.checkDeployment=Host.checkDeployment
 setupOptions.validateTanks=function(world,mode,teams,participants,count,rules)
  assert(count==#participants,"deployment checks the selected roster")
  return Host.checkDeployment(world,mode.id,teams,nil,count,rules)
 end
 assert(Config.readiness(document,game,schema).ready,"one start meets a minimum of one")
 local choice=Setup.options(service,setupOptions,1,false,solo)[1].formats.individual_1_2
 assert(choice.eligible and choice.minPlayers==1 and choice.maxPlayers==2)
 solo.format="individual_1_2"
 solo.participants={{id="pilot",kind="Player",userId=1,tankId="stock:Boomer"}}
 local config,runtime=Setup.editor(service,setupOptions,1,false,solo)
 local test=Match.new(config,runtime,{cleanup=function() end})
 assert(test:start() and test:step(3) and test.race.entries[1].startPosition)
 solo.participants[2]={id="second",kind="Stationary",tankId="stock:Boomer"}
 local full=Setup.editor(service,setupOptions,1,false,solo)
 assert(#full.participants==2,"a single line supports two racers")
 local battlefield=Data.copy(config.world)
 battlefield.metadata.formats={solo.format}
 battlefield.metadata.enabled=true
 battlefield.metadata.usages={"Arena"}
 local published=Compatibility.evaluate(registry,config.mode,document.id,battlefield,solo.format,{authored=true})
 assert(published.eligible,"published race compatibility offers only the available starting position: "..table.concat(published.issues,"; "))
 local format=game.definition.formats[1]
 format.minPlayers=2
 local missing=Setup.options(service,setupOptions,1,false,solo)[1].formats.individual_2_2
 assert(missing.eligible,"one line supports a format requiring two racers")
 solo.format="individual_2_2"
 assert(#(Setup.editor(service,setupOptions,1,false,solo)).participants==2)
end

-- A single configuration can use the race state and zone scoring runtime.
local zone=Markers.new("ScoringZone","bonus_zone",0,0)
zone.name="Bonus zone"
course.definition.goals={{id="bonus",name="Course bonus",description="",kind="ZoneEntryScoring",scope="Everyone",
 endsMatch=false,parameters={recipient="Individual",enteringTeam="AnyTeam",points=3},objectives={"bonuses"}},{id="destruction_points",name="Tank destruction scoring",description="",kind="DestructionPoints",scope="EachTeam",endsMatch=false,parameters={}}}
Config.requirement(course,"bonuses","Bonus zones","ScoringZone","Many")
local missing=Config.readiness(race.authoring.global,course,schema)
assert(not missing.ready and #missing.missing>0 and #missing.invalid==0,"missing targets are normal incomplete authoring")
local unplaced
for _,detail in missing.details do
 if detail.code=="bindingCount" and detail.requirement.id=="bonuses" then unplaced=detail end
end
assert(unplaced and unplaced.available==0 and unplaced.current==0 and unplaced.required==1,
 "unplaced scoring zone has a distinct required-versus-available count")
assert(Authoring.load(race.authoring).games[1].definition.goals[1].id=="bonus","unbound goal is saveable")
local unavailable=Setup.options(service,options,1,false,race)[1]
assert(not unavailable.formats.individual_1_2.eligible,"competitive test rejects missing bindings")
course.additions={markers={zone}}
course.bindings.bonuses={"bonus_zone"}
local effective,resolved=Authoring.resolve(race.authoring,course.id)
assert(Config.readiness(effective,resolved,schema).ready)
local mixed=setup(race,individuals)
assert(mixed.race and mixed.config.mode.goals[2].scope=="EachParticipant")
mixed:emit({matchId=mixed.config.id,run=mixed.run,round=mixed.round,kind="ZoneEntered",participant="pilot",details={goal="bonus",contact=1,deployment=1}})
assert(mixed.scores.pilot==3 or mixed.individualScores.pilot==3,"existing scoring runtime combines with circuit race")
course.definition.rules.raceLaps=-1
assert(#Config.readiness(effective,course,schema).invalid>0,"invalid values are distinct from incomplete bindings")
assert(not pcall(Config.validateValues,course,schema))
do
 local game=Data.copy(course)
 game.definition.rules.raceLaps=1
 local requirements=game.definition.objectiveRequirements
 local route
 for _,requirement in requirements do if requirement.id==game.definition.rules.raceRoute then route=requirement;break end end
 route.cardinality="Ordered"
 local document=Data.copy(effective)
 local firstId=game.bindings[route.id][1]
 local first
 for _,marker in Markers.list(document) do if marker.id==firstId then first=marker;break end end
 first.properties.sequence=8
 local report=Config.readiness(document,game,schema)
 local wrong
 for _,detail in report.details do
  if detail.code=="sequence" and detail.entity==firstId then wrong=detail;break end
 end
 assert(wrong and wrong.current==8 and wrong.required==1)
 Markers.set(first,"sequence",wrong.required)
 assert(Config.readiness(document,game,schema).ready,"using the reported checkpoint number clears the ordered-route issue")
end

print("World game authoring bridge, circuit, mixed gameplay, categories, and incomplete drafts passed")

local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Selection=require("ArenaSelection")
local Public=require("ArenaPublicMatchmaking")
local Private=require("ArenaPrivateLobby")
local Host=require("ArenaEditorHost")
local serial=0
local function id()
 serial+=1
 return "fixture_"..serial
end

-- Give the race its own marker layer in the same Global world.
bridge,pieces=fixture(1,"Bridges")
race,course=fixture(3,"Racing")
pieces.definition.rules.equipment="CannonOnly"
local drafts=bridge.authoring
drafts.defaults={rules={spawnProtection=8},world={thumbnail="123456789",privateCompetition=true}}
for key,spec in schema.rules do
 if pieces.definition.rules[key]==nil and key~="spawnProtection" then pieces.definition.rules[key]=spec.default end
end
course.definition.rules.spawnProtection=0
drafts.global.gameplay.sourceIdentity="fixture_world"
drafts.global.name="Shared arena"
course.additions={markers=race.authoring.global.gameplay.markers}
course.definition.goals={{id="tank_points",name="Destruction points",description="",kind="DestructionPoints",
 scope="EachTeam",endsMatch=false,parameters={}}}
table.insert(drafts.games,course)
local deck
for _,object in drafts.global.objects do
 if object.destructible then deck=object;break end
end
assert(deck)
pieces.overrides={{id=deck.id,properties={{path="name",op="set",value="Published bridge deck"}}}}
course.exclusions={}
for _,object in drafts.global.objects do table.insert(course.exclusions,object.id) end
local worldRevision,gameRevision=1,1
local official=Service.new({
 catalog=Catalog.new(Catalog.memory(),id),registry=registry,authorize=Service.developerPolicy({[1]=true}),
 loadWorld=function() return Data.copy(drafts.global),{} end,
 loadGameSource=function(owner,world,globalRev,gameRev)
  assert(owner==1 and world==drafts.global.id and globalRev==worldRevision and gameRev==gameRevision,"stale revisions")
  return Data.copy(drafts),drafts.global.gameplay.sourceIdentity
 end,
 validateWorld=function(document) return document end,checkDeployment=Host.checkDeployment,
})
local function publish(game,previous)
 return official:gamePublication(1,{worldId=drafts.global.id,worldRevision=worldRevision,gameRevision=gameRevision,
  gameId=game.id,publicationRevision=previous or 0},true)
end
local bridges=publish(pieces)
local firstRace=publish(course)
assert(bridges.id~=firstRace.id and bridges.version~=firstRace.version)
local function read(pointer)
 return assert(official:getPublished("game",pointer.id,pointer.version)).value
end
local function contains(document,target)
 for _,object in document.objects do if object.id==target then return true end end
 return false
end
assert(contains(read(bridges).document,deck.id) and not contains(read(firstRace).document,deck.id))
local authoredDeck
for _,object in read(bridges).document.objects do if object.id==deck.id then authoredDeck=object end end
assert(authoredDeck.name=="Published bridge deck" and authoredDeck.name~=deck.name)
assert(read(firstRace).mode.rules.raceEnabled and not read(firstRace).mode.rules.weapons)
assert(read(firstRace).metadata.objectiveBindings[course.id][course.definition.rules.raceRoute])
assert(read(bridges).mode.rules.environmentKills and not read(bridges).mode.rules.raceEnabled)
assert(bridges.summary.thumbnail=="123456789" and read(bridges).worldPolicy.privateCompetition)
assert(read(bridges).mode.rules.spawnProtection==8 and read(firstRace).mode.rules.spawnProtection==0)
for key in schema.rules do
 assert(read(bridges).mode.rules[key]~=nil,"Published rule omitted: "..key)
end
local forged=read(bridges)
forged.metadata.modeRules[pieces.id]={spawnProtection=1}
local checked=Compatibility.evaluate(registry,forged.mode,forged.document.id,forged,"one_vs_one",{authored=true})
assert(checked.eligible and checked.rules.spawnProtection==8,"authored games ignore legacy world overrides")
checked=Compatibility.evaluate(registry,forged.mode,forged.document.id,forged,"one_vs_one",{authored=true,privateRules={spawnProtection=1}})
assert(not checked.eligible,"authored games reject a competing match override")
drafts.defaults.world.officialCatalog=false
assert(not pcall(publish,pieces,bridges.revision),"Global policy gates future official publication")
drafts.defaults.world.officialCatalog=nil
drafts.global.name="Updated shared arena"
worldRevision+=1
assert(read(bridges).document.name=="Shared arena" and read(firstRace).document.name=="Shared arena")
local newRace=publish(course,firstRace.revision)
assert(newRace.id==firstRace.id and newRace.version~=firstRace.version and read(newRace).document.name==drafts.global.name)
assert(official.catalog:getPointer("game",bridges.id).version==bridges.version)
assert(not pcall(publish,course,firstRace.revision),"stale pointer cannot replace newer publication")
local finish=course.definition.rules.raceFinish
course.bindings[finish]=nil
gameRevision+=1
assert(not pcall(publish,course,newRace.revision),"incomplete competitive game cannot be published")
assert(not pcall(official.gamePublication,official,1,{worldId=drafts.global.id,worldRevision=1,gameRevision=1,
 gameId=course.id,publicationRevision=newRace.revision},true),"stale source cannot be published")
assert(official.catalog:getPointer("game",newRace.id).version==newRace.version)

-- The private workflow resolves the same immutable pair, including historical
-- versions chosen before republishing.
local setupOptions={validateWorld=function(document) return document end,checkDeployment=Host.checkDeployment}
local private=Private.new({name=tostring,setup=setupOptions,worlds={store={list=function() return {} end}}})
local room={host=1,world={kind="Game",id=firstRace.id,version=firstRace.version},
 mode={id=course.id,version=firstRace.version},format="individual_1_2"}
local privateConfig=private:selection(official,room,{})
assert(privateConfig.version==firstRace.version and privateConfig.world.document.name=="Shared arena")
assert(privateConfig.checked.rules.raceLaps==2 and not privateConfig.checked.rules.weapons)
assert(#private:choices(official,room).modes==1)
local catalog=private:catalog(official,2,false)
local offered={}
for _,game in catalog.games do
 assert(game.kind=="Game" and not offered[game.id] and #game.formats>0)
 if game.id==newRace.id then assert(game.individualFormat and game.individualFormat.format=="individual_1_2") end
 offered[game.id]=game.version
end
assert(not catalog.developer and offered[newRace.id]==newRace.version and offered[bridges.id]==bridges.version)
local created=private:request(official,2,"Create",{world={kind="Game",id=newRace.id,version=newRace.version}},false)
assert(created.lobby.world.id==newRace.id)
private:request(official,2,"Leave",{},false)
assert(not pcall(private.request,private,official,2,"Create",{world={kind="Game",id=newRace.id,version=firstRace.version}},false))


-- A legacy mode/world pairing stays eligible beside a world-game publication.
local legacyMode=Data.copy(read(bridges).mode)
legacyMode.id="legacy_bridges"
official.catalog:publish("mode",legacyMode.id,0,1,1,legacyMode,{formats={"one_vs_one"}})
local legacyWorld=read(bridges)
official.catalog:publish("world","legacy_field",0,1,1,{document=legacyWorld.document,metadata=legacyWorld.metadata},{formats={"one_vs_one"}})
local selection=Selection.new({service=function()return official end,setup=setupOptions})
local candidates=selection:eligible("one_vs_one")
assert(#candidates==2)
local paired
for _,candidate in candidates do if candidate.game then paired=candidate end end
assert(paired and paired.display.worldName=="Shared arena" and paired.display.category=="Bridges")
local reference=paired.worlds[1].reference
local public=setmetatable({selection=selection,options={service=function()return official end}},Public)
local output=public:resolvePinned({selection=reference,format="one_vs_one"})
assert(output.mode.id==pieces.id and contains(output.world.document,deck.id) and output.checked.rules.environmentKills)
official.authoredRotation=false
assert(#selection:eligible("one_vs_one")==1 and selection:eligible("one_vs_one")[1].id==legacyMode.id)
assert(not pcall(private.selection,private,official,room,{}),"rollback withholds new private selections")
assert(public:resolvePinned({selection=reference,format="one_vs_one"}).mode.id==pieces.id,"rollback preserves already pinned matches")
official.authoredRotation=true
assert(#selection:eligible("one_vs_one")==2 and private:selection(official,room,{}).version==firstRace.version)
print("Independent game publication, republishing, pinned public/private selection, and rollback passed")

-- Run the shared queue and ballot through both accepted participants, shared
-- equipment readiness, and the exact envelope passed to reserved provisioning.
local queueState,provisioned
local blobs={}
local transport={options={snapshots={
 put=function(_,key,value) blobs[key]=Data.copy(value) end,
 get=function(_,key) return Data.copy(blobs[key]) end,
}}}
function transport:change(_,_,update)
 queueState=update(Data.copy(queueState),0)
 return Data.copy(queueState)
end
function transport:read(key) return if key=="public_queue_v2" then Data.copy(queueState) else nil end
function transport:assigned() return nil end
function transport:provision(config,keys)
 provisioned={config=config,keys=keys}
 return {token="provisioned"}
end
local publicSetup=table.clone(setupOptions)
publicSetup.resolveTank=function(_,_,_,rules)
 assert(rules.environmentKills and rules.equipment=="CannonOnly")
 return {assembly={Weapon="weapon.cannon"}},nil,{"cannon"}
end
local function server(job)
 return Public.new({transport=transport,service=function() return official end,setup=publicSetup,id=id,
  clock=function() return 0 end,job=job,place=1,revision=function()return 1 end,
  presence=40,acceptance=20,preparation=60,allocation=60,timeout=30,reconnect=60})
end
local west,east=server("west"),server("east")
local queue=west.queue
queue:join("1","west","one_vs_one","owned","West")
queue:join("2","east","one_vs_one","owned","East")
queue:form("one_vs_one","authored_lobby",paired.slots)
queue:accept("1","west","authored_lobby")
local state=east:advance(east.queue:accept("2","east","authored_lobby"),"authored_lobby")
local ballot=state.lobbies.authored_lobby.ballot
assert(state.lobbies.authored_lobby.phase=="VoteMode" and ballot.count==2)
local voteIndex
for index,candidate in west:display(ballot.id) do if candidate.game then voteIndex=index end end
assert(voteIndex)
queue:vote("1","west","authored_lobby","VoteMode",ballot.id,voteIndex,0)
state=east:advance(east.queue:vote("2","east","authored_lobby","VoteMode",ballot.id,voteIndex,0),"authored_lobby")
local lobby=state.lobbies.authored_lobby
assert(lobby.phase=="Prepare" and lobby.selection.game==bridges.id and lobby.worldSkipped:find("includes"))
for user,entry in state.entries do
 local readiness=west:configuration(tonumber(user),entry.tank,west:resolvePinned(lobby))
 queue:ready(user,entry.job,"authored_lobby",entry.tank,west:storeDisplay(readiness,100),readiness.revision)
end
state=east.queue:claim("authored_lobby","allocator")
east:deploy(state,"authored_lobby",state.lobbies.authored_lobby)
assert(queue:read().lobbies.authored_lobby.phase=="Travel")
assert(provisioned.config.world.version==bridges.version and provisioned.config.modeVersion==bridges.version)
assert(provisioned.config.world.document.name=="Shared arena" and #provisioned.keys==4)
print("Paired game voting and pinned equipment readiness through public provisioning passed")

local tank={assembly={Weapon="weapon.cannon"}}
private.options.setup.resolveTank=function(_,_,_,rules)
 assert(not rules.weapons,"private preparation uses the published restrictions")
 return tank,nil,{"cannon"}
end
private.options.setup.validateTanks=function() return true end
private.options.present=function() return true end
private.options.id=id
private.options.launch=function(config,runtime,_,keys)
 assert(config.world.version==firstRace.version and config.modeVersion==firstRace.version)
 assert(keys["1:tank:owned"] and keys["1:cannon"])
 return Match.new(config,runtime,{cleanup=function() end})
end
room.rules={}
room.bots={}
room.privateStartDelay=10
room.members={[1]={tankId="owned",ready=private:readiness(1,tank,{"cannon"},privateConfig)}}
private:start(official,room)
assert(room.match.config.world.document.name=="Shared arena" and room.match.config.rules.raceLaps==2)
assert(not room.match.config.rules.weapons and room.match.config.privateStartDelay==10)
print("Published private launch pins the chosen version and reserves equipment passed")

-- The reserved host consumes the transported configuration without consulting
-- the draft or catalog. Authored-only goal scopes remain legal there.
local Coordinator=require("ArenaDistributedHost")
local privateTransport={options={snapshots={get=function() return room.match.config end}}}
local record={id=room.match.config.id,phase="Waiting",admissionUntil=30,users={["1"]={connected=true}}}
function privateTransport:read() return record end
function privateTransport:renew() return true end
function privateTransport:markDeploying() return {id=record.id,phase="Deploying",deploymentUntil=30,users=record.users} end
local reserved=Coordinator.new({transport=privateTransport,job="reserved",reservedId="fixture_reserved",clock=function() return 0 end,
 player=function() return {} end,register=function() end,
 host={create=function() return {cleanup=function() end} end}})
reserved.record=record
reserved.admitted[1]=true
reserved:poll()
assert(reserved.match and reserved.match.config.publicationId==firstRace.id and reserved.match.config.modeVersion==firstRace.version)
assert(reserved.match.config.mode.goals[1].scope=="EachParticipant" and reserved.match.config.privateStartDelay==10)
print("Reserved host restored the pinned authored race and goal scope passed")

-- Materialize explicit legacy pairings without editing existing snapshots or
-- inventing assignments for modes that used automatic rotation.
local migrationMode=Data.copy(read(bridges).mode)
migrationMode.id="migration_mode"
migrationMode.name="Legacy explicit pairing"
migrationMode.selection={policy="AssignedWorldsOnly",worldIds={"migration_world"}}
official:saveWorldDraft(1,"migration_world",{owner=1,id=drafts.global.id,revision=worldRevision,identity=drafts.global.gameplay.sourceIdentity},
 {schemaVersion=1,enabled=true,formats={"one_vs_one"},usages={"Arena"},capabilities={},markers={},thumbnail="789654",
  description="Legacy description",modeRules={migration_mode={duration=143}},objectiveBindings={}},0)
official:saveModeDraft(1,migrationMode,0)
local migration=official:legacyGameMigration(1,{worldId=drafts.global.id,worldRevision=worldRevision,sourceIdentity=drafts.global.gameplay.sourceIdentity})
assert(migration.description=="Legacy description" and migration.world.thumbnail=="789654")
assert(#migration.games==1 and migration.games[1].definition.rules.duration==143 and migration.games[1].id==migrationMode.id)
assert(#migration.needsReview>=1 and read(bridges).mode.rules.duration~=143)
local imported=Authoring.load({authoringVersion=1,global=drafts.global,games=migration.games})
local _,migrated=Authoring.playable(imported,migrationMode.id,function(world) return world end)
assert(registry:normalize(Config.prepare(migrated),true).rules.duration==143)
print("Explicit legacy pair migration and authored rules isolation passed")

do
 local starts=require("SpecificTankStart")
 drafts.global.settings.terrain=require("WorldEditorDocument").editorFresh().settings.terrain
 local game=Data.copy(pieces)
 game.id="authored_tanks"
 game.name="Authored tanks"
 game.definition.formats={"one_vs_one"}
 game.overrides={}
 game.exclusions={}
 local markers={}
 for _,marker in drafts.global.gameplay.markers do
  if marker.kind=="TeamSpawn" or marker.kind=="TeamSpawnGroup" then
   if marker.team and not markers[marker.team] then
    local authored=Markers.new("SpecificTankStart","authored_"..marker.team,if marker.team=="alpha" then -40 else 40,0)
    authored.team=marker.team;authored.heading=marker.heading
    if marker.team~="alpha" then
     authored.properties.tank=starts.default("Raptor","mobility.wheels","weapon.cannon")
     authored.properties.tank.affiliation="Enemy"
     authored.properties.tank.controller="BW"
     authored.properties.tank.source="forward(1)"
     authored.properties.tank.autoStart=true
    end
    markers[marker.team]=authored
   end
   table.insert(game.exclusions,marker.id)
  end
 end
 assert(markers.alpha and markers.bravo)
 table.insert(drafts.global.gameplay.markers,markers.alpha)
 table.insert(pieces.exclusions or (function()pieces.exclusions={};return pieces.exclusions end)(),markers.alpha.id)
 table.insert(course.exclusions,markers.alpha.id)
 game.additions={markers={markers.bravo}}
 local updated=Data.copy(markers.alpha.properties.tank)
 updated.source="print(42)"
 game.overrides={{id=markers.alpha.id,properties={{path="properties.tank",op="set",value=updated}}}}
 table.insert(drafts.games,game)
 local created=publish(game)
 assert(created.summary.specificTankStarts)
 local old=read(created)
 local ownStart,enemyStart
 for _,marker in old.document.gameplay.markers do
  if marker.id==markers.alpha.id then ownStart=marker elseif marker.id==markers.bravo.id then enemyStart=marker end
 end
 assert(ownStart.properties.tank.source=="print(42)" and markers.alpha.properties.tank.source=="")
 assert(enemyStart.properties.tank.autoStart and enemyStart.properties.tank.source=="forward(1)")
 for _,choice in selection:eligible("one_vs_one") do assert(choice.id~=created.id,"Public rotation excludes authored tank rosters") end

 local authoredRoom={host=1,rules={},bots={},format="one_vs_one",members={[1]={team="alpha"}},grants={},
  world={kind="Game",id=created.id,version=created.version},mode={id=game.id,version=created.version}}
 local selected=private:selection(official,authoredRoom,{})
 local deployment=require("SpecificTankDeployment")
 local plan=deployment.compile(selected.world.document,selected.mode.id)
 local slots=deployment.slots(plan,{{userId=1,team="alpha"}},selected.format.teams,selected.checked.rules)
 for _,slot in slots do
  if slot.userId then authoredRoom.members[1].ready=private:readiness(1,slot.tank,nil,selected) end
 end
 private.options.launch=function(config,runtime,_,keys)
  assert(not next(keys),"authored equipment does not reserve account inventory")
  return Match.new(config,runtime,{cleanup=function() end})
 end
 private:start(official,authoredRoom)
 assert(authoredRoom.match.config.world.version==created.version)
 assert(authoredRoom.match.config.participants[2].tank.hardware.tier=="Dual")
 markers.bravo.properties.tank.source="back(1)"
 local republished=publish(game,created.revision)
 assert(republished.version~=created.version)
 assert(authoredRoom.match.config.participants[2].tank.source=="forward(1)")
 local pinned=authoredRoom.match.config
 local transported={id=pinned.id,phase="Waiting",admissionUntil=30,users={["1"]={connected=true}}}
 local adapter={options={snapshots={get=function()return pinned end}}}
 function adapter:read() return transported end
 function adapter:renew() return true end
 function adapter:markDeploying()
  return {id=pinned.id,phase="Deploying",deploymentUntil=30,users=transported.users}
 end
 local deployed={}
 local host=Coordinator.new({transport=adapter,job="specific_reserved",reservedId="specific_fixture",
  clock=function()return 0 end,player=function()return {} end,register=function()end,
  host={create=function()
   return {deploy=function(_,slot)deployed[slot.id]=slot.spawnPose end,cleanup=function()end}
  end}})
 host.record=transported;host.admitted[1]=true;host:poll()
 assert(host.match.config.world.version==created.version)
 assert(host.match.config.participants[2].tank.source=="forward(1)" and deployed[markers.bravo.id].x==40)

 print("Specific Tank Start inheritance, exclusion, private deployment, and immutable published revisions passed")
end

do
 local Adapter=require("PlayerWorldDocument")
 local review=require("ArenaStudioRace").newService({
  registry=registry,authorize=function()return false end,loadWorld=function()error("No saved world needed")end,
  validateWorld=function(world)return Adapter.validate(world,{},{})end,
  checkDeployment=Host.checkDeployment,
 },id)
 local catalog=private:catalog(review,2,false)
 assert(#catalog.games==2 and catalog.games[1].name=="Iron Yard Team Battle")
 local available=Selection.new({service=function()return review end,setup={
  validateWorld=function(world)return Adapter.validate(world,{},{})end,checkDeployment=Host.checkDeployment,
 }}):eligible("two_vs_two")
 assert(#available==1 and available[1].display.worldName=="Iron Yard" and #available[1].slots==4,
  "Start Battle finds four compatible deployment positions in Iron Yard")
 local published=review:getPublished("game",available[1].id,available[1].version)
 assert(#published.value.document.objects==7,"Iron Yard cover survives validation and publication")
 local game=catalog.games[2]
 assert(#game.formats==1 and game.formats[1]=="individual_1_2")
 local room=private:request(review,2,"Create",{world={kind="Game",id=game.id,version=game.version},format=game.format},false)
 assert(room.lobby.world.worldName=="Test Track" and room.lobby.format=="individual_1_2")
 local selected=private:selection(review,private.members[2],{})
 assert(selected.checked.rules.raceEnabled and selected.checked.rules.raceLaps==1 and not selected.checked.rules.weapons)
 private:request(review,2,"Leave",{},false)
 print("Studio review sprint published, appeared in the ordinary private catalog and resolved its race format")
end

do
 local _,game=fixture(3)
 game.additions={markers=Data.copy(examples[3].gameplay.markers)}
 game.exclusions=Data.copy(course.exclusions)
 for index=#game.additions.markers,1,-1 do
  local marker=game.additions.markers[index]
  if marker.kind=="RaceStart" and marker.id~="start_1" then table.remove(game.additions.markers,index) end
 end
 for index,existing in drafts.games do if existing.id==game.id then drafts.games[index]=game;break end end
 local pointer=publish(game,official.catalog:getPointer("game",newRace.id).revision)
 local world={kind="Game",id=pointer.id,version=pointer.version}
 local lobby={host=1,world=world,mode={id=game.id,version=pointer.version},format="individual_1_2"}
 local format=private:modeChoices(official,lobby)[1].formats[lobby.format]
 assert(format.eligible and format.maxPlayers==2,"private lobby advertises the configured race roster")
 assert(private:selection(official,lobby,{}).format.maxPlayers==2,"private launch uses the configured roster size")
 local individual=Selection.new({service=function() return official end,setup=setupOptions,
  playlistAllows=function(_,reference) return reference.game==pointer.id end})
 local listPublished=official.listPublished
 function official:listPublished(kind)
  local list=listPublished(self,kind)
  for _,entry in list do
   if entry.id==pointer.id then entry.summary.formats={} end
  end
  return list
 end
 local choices=individual:eligible("no_teams")
 assert(#choices==1 and choices[1].id==pointer.id and choices[1].minPlayers==1 and choices[1].maxPlayers==2,
  "No Teams discovers the pinned format even if its publication summary omitted it")
 official.listPublished=listPublished
 assert(#individual:eligible("no_teams",nil,false,3)==0,"a larger roster cannot be offered the race")
 queueState=nil
 local search=server("west")
 search.selection=individual
 search.options.fillAfter=30
 search.options.clock=function() return 31 end
 search.options.setup=table.clone(publicSetup)
 search.options.setup.resolveTank=function() return {assembly={Weapon="weapon.cannon"}} end
 search.options.coordinator={}
 search.options.present=function() return true end
 search.options.ownsTank=function() return true end
 search.options.busy=function() return false end
 search.options.name=function() return "Solo racer" end
 official.authoredRotation=false
 assert(not search:availability("no_teams"),"the server initially caches an empty result")
 official.authoredRotation=true
 local joined=search:request(1,"Join",{format="no_teams",tankId="owned"})
 assert(joined.entry and joined.entry.format=="no_teams","retrying Join refreshes the negative availability cache")
 local slots,sizes=search:availability("no_teams")
 local state=search.queue:form("no_teams","individual_lobby",slots,sizes)
 assert(not state.lobbies.individual_lobby,"the queue waits before forming an undersized roster")
 local expired=search.queue.options
 expired.fillAfter=0
 state=search.queue:form("no_teams","individual_lobby",slots,sizes)
 state=search:advance(state,"individual_lobby")
 local offered=state.lobbies.individual_lobby
 assert(offered.phase=="Prepare" and offered.humans==1 and state.entries["1"].team==nil)
 local readiness=search:configuration(1,"owned",search:resolvePinned(offered))
 search.queue:ready("1","west","individual_lobby","owned",search:storeDisplay(readiness,100),readiness.revision)
 state=search.queue:claim("individual_lobby","individual_allocator")
 search:deploy(state,"individual_lobby",state.lobbies.individual_lobby)
 local config=provisioned.config
 assert(config.format=="individual_1_2" and next(config.teams)==nil and config.minPlayers==1 and config.maxPlayers==2)
 assert(#config.participants==1 and config.participants[1].team==nil,"a public solo race stays individual and receives no stock fill")
 local runtime=registry:runtime(config.mode.implementation,config.mode.implementationVersion)
 local match=Match.new(config,runtime,{cleanup=function() end})
 assert(match:start() and match:step(3) and match.race.byId[config.participants[1].id],
  "the provisioned individual match starts in the race runtime")

end

do
 local program=require("ArenaRaceBot")
 local BW=require("BWProgramCompatibility")
 local Components=require("VehicleComponents")
 local Hardware=require("BWChassis")
 local tank=Components.default("Boomer")
 assert(BW.validate(assert(BW.parse(program.source)),tank,Hardware.default(tank.Computer.Tier,tank)).ok,
  "the stock racer can read the next checkpoint and drive the tracked tank")
 local _,game=fixture(3)
 game.definition.formats={{teamSizes={},minPlayers=2,maxPlayers=3}}
 game.additions={markers=Data.copy(examples[3].gameplay.markers)}
 game.exclusions=Data.copy(course.exclusions)
 for _,marker in game.additions.markers do
  if marker.kind=="RaceStart" then marker.properties.width=36 end
 end
 for index,existing in drafts.games do if existing.id==game.id then drafts.games[index]=game;break end end
 local pointer=publish(game,official.catalog:getPointer("game",newRace.id).revision)
 queueState=nil
 local now=0
 function transport:change(_,_,update)
  queueState=update(Data.copy(queueState),now)
  return Data.copy(queueState)
 end
 local search=server("west")
 search.options.clock=function() return now end
 search.options.fillAfter=30
 search.options.setup=table.clone(publicSetup)
 search.options.setup.resolveTank=function() return {assembly={Weapon="weapon.cannon"}} end
 search.options.bot=function(resolved,team)
  assert(resolved.mode.id==game.id and team==nil)
  return {assembly={Weapon="weapon.cannon"},source=program.source}
 end
 search.selection=Selection.new({service=function()return official end,setup=setupOptions,
  playlistAllows=function(_,reference) return reference.game==pointer.id end})
 search.queue:join("1","west","no_teams","owned","Solo racer")
 local slots,sizes,_,filled=search:availability("no_teams")
 assert(not sizes["1"] and filled["1"],"a solo human can use the two-player race only with timed fill")
 local pending=search.queue:form("no_teams","before_timeout",slots,sizes,filled)
 assert(not pending.lobbies.before_timeout)
 now=30
 local state=search.queue:form("no_teams","timed_race",slots,sizes,filled)
 assert(state.lobbies.timed_race.fillIndividuals and state.lobbies.timed_race.humans==1)
 state=search:advance(state,"timed_race")
 local lobby=state.lobbies.timed_race
 assert(lobby.phase=="Prepare")
 local readiness=search:configuration(1,"owned",search:resolvePinned(lobby))
 search.queue:ready("1","west","timed_race","owned",search:storeDisplay(readiness,100),readiness.revision)
 state=search.queue:claim("timed_race","timed_allocator")
 search:deploy(state,"timed_race",state.lobbies.timed_race)
 local config=provisioned.config
 assert(config.id=="timed_race" and config.minPlayers==2 and config.maxPlayers==3 and #config.participants==2)
 assert(config.participants[1].kind=="Bunny" and config.participants[1].team==nil and config.participants[1].userId==nil)
 assert(#provisioned.keys==1,"only the human racer reserves owned equipment")
end

-- BW-046 resolves owned configurations into immutable, game-specific rosters.
do
 local Opponents=require("ArenaOpponents")
 local Components=require("VehicleComponents")
 local Hardware=require("BWChassis")
 local Classes=require("TankClasses")
 local Assembly=require("OwnedAssembly")
 local record={tankPackages={},equipmentInventory={},programLibrary={
  ahead={name="Drive forward",source="forward(2)",revision=1},
  reverse={name="Drive backward",source="back(2)",revision=3},
 }}
 local humans={}
 for _,class in Classes.Order do
  local assembly=Components.classAssembly(class,"mobility.tracks","weapon.cannon")
  local equipment,catalog={},{}
  for _,slot in Assembly.required do
   local id=class.."_"..slot
   catalog[slot]=assembly[slot]
   equipment[slot]=id
   record.equipmentInventory[id]={catalogId=catalog[slot]}
  end
  local _,vehicle=Assembly.resolve("Boomer",equipment,record.equipmentInventory)
  local bus=Hardware.default(vehicle.Computer.Tier,vehicle)
  record.tankPackages[class]={name=class,class=class,revision=2,model="Boomer",equipment=equipment,catalog=catalog,bus=Hardware.categoryDraft(bus)}
  humans[class]={id=class,kind="Player",tank={assembly=Components.encodeAssembly(assembly)}}
 end
 local draft={enabled=true,fill=true,minHumans=1,policy="Minimum",fallback="Bunny",
  classes={},packages=table.clone(Classes.Order),programs={"ahead","reverse"}}
 local formats={{teams={},minPlayers=2,maxPlayers=3}}
 local mode={rules={bunny=true}}
 local pool=Opponents.compile(draft,record,mode,nil,formats)
 local function zero() return 0 end
 local function high() return .99 end
 local function selected(humanPlayers,rng)
  local tank=Opponents.select(pool,humanPlayers,rng or zero)
  return Components.resolve(Components.decodeAssembly(tank.assembly)).Chassis.VisualClass
 end
 assert(selected({humans.Raptor,humans.Raptor})=="Raptor")
 assert(selected({humans.Raptor,humans.Bunny})=="Bunny")
 assert(selected({})=="Bunny")
 draft.policy="Maximum"
 pool=Opponents.compile(draft,record,mode,nil,formats)
 assert(selected({humans.Raptor,humans.Raptor})=="Raptor")
 assert(selected({humans.Raptor,humans.Bunny})=="Raptor")
 assert(selected({humans.Raptor,humans.Rhino})=="Rhino")
 draft.policy="Random";draft.classes={"Raptor","Rhino"};draft.packages={"Raptor","Rhino"}
 pool=Opponents.compile(draft,record,mode,nil,formats)
 assert(selected({},zero)=="Raptor" and selected({},high)=="Rhino")
 -- A collection created in Motor Pool uses the saved configurations of its tank members.
 record.tanks={}
 for _,class in {"Raptor","Rhino"} do
  local package=record.tankPackages[class]
  record.tanks[class]={name=class.." owned",model=package.model,revision=4,
   hardware={equipmentBySlot=package.equipment},configuration={bus=package.bus}}
 end
 record.tankPackages.collection={kind="Collection",name="My tanks",revision=7,members={tanks={"Raptor","Rhino"},equipment={},programs={}}}
 local collection=Data.copy(draft);collection.packages={"collection"}
 local collectionPool=Opponents.compile(collection,record,mode,nil,formats)
 assert(Opponents.select(collectionPool,{},zero).name=="Raptor owned" and Opponents.select(collectionPool,{},high).name=="Rhino owned")
 local listed=Opponents.library(record,collection.packages,nil,collection.classes)
 local found
 for _,entry in listed.packages do if entry.id=="collection" then found=entry end end
 assert(found and found.collection and #found.classes==2)
 local stock=Data.copy(draft);stock.policy="Stock";stock.packages={}
 local stockMode={rules={bunny=true,equipment="GatlingOnly"}}
 local stockPool=Opponents.compile(stock,record,stockMode,registry:runtime("team_deathmatch",1),formats)
 assert(Opponents.select(stockPool,{},zero).model=="Boomer" and Opponents.select(stockPool,{},high).model=="Rattler")
 assert(Opponents.select(stockPool,{},zero).assembly.Weapon=="weapon.gatling")
 for _,entry in Opponents.library(record,nil,stockMode.rules).programs do assert(entry.compatible) end
 stock.policy="Fixed";stock.class=nil
 local fallback=Opponents.compile(stock,record,stockMode,registry:runtime("team_deathmatch",1),formats)
 assert(fallback.class=="Bunny" and Opponents.select(fallback,{},zero).model=="Boomer","older fixed drafts with no package use stock Bunny tanks")
 stock.class="Raptor"
 local fixed=Opponents.compile(stock,record,stockMode,registry:runtime("team_deathmatch",1),formats)
 assert(fixed.class=="Raptor" and Components.resolve(Components.decodeAssembly(Opponents.select(fixed,{},zero).assembly)).Chassis.VisualClass=="Raptor")
 for _,entry in Opponents.library(record,nil,stockMode.rules,{"Raptor"}).programs do assert(entry.compatible) end

 record.tankPackages.collection=nil
 record.tanks=nil
 local hunt=Data.copy(draft)
 hunt.policy="Fixed";hunt.class="Rhino";hunt.packages={"Rhino"};hunt.programs={"reverse"}
 local huntingPool=Opponents.compile(hunt,record,mode,nil,formats)
 draft.policy="Fixed";draft.class="Raptor";draft.packages={"Raptor"}
 pool=Opponents.compile(draft,record,mode,nil,formats)
 assert(selected({humans.Rhino})=="Raptor")
 record.tankPackages.altRaptor=Data.copy(record.tankPackages.Raptor)
 record.tankPackages.altRaptor.name="Second Raptor"
 table.insert(draft.packages,"altRaptor")
 local multiple=Opponents.compile(draft,record,mode,nil,formats)
 assert(Opponents.select(multiple,{},zero).name=="Raptor" and Opponents.select(multiple,{},high).name=="Second Raptor")
 table.remove(draft.packages)
 local roster={{id="autonomous_1",kind="Player",tank=humans.Raptor.tank}}
 local draws={0,0,0,.99}
 Opponents.fill(pool,roster,{},3,function() return table.remove(draws,1) end)
 assert(#roster==3 and roster[2].id~="autonomous_1" and roster[2].kind=="Bunny")
 assert(roster[2].tank.source=="forward(2)" and roster[3].tank.source=="back(2)")
 Opponents.fill(pool,roster,{},3,function() error("Full roster drew another opponent") end)
 local teams={{id="pilot",kind="Player",team="alpha",tank=humans.Raptor.tank}}
 Opponents.fill(huntingPool,teams,{alpha=1,bravo=1},nil,zero)
 assert(#teams==2 and teams[2].team=="bravo" and teams[2].tank.source=="back(2)")
 record.programLibrary.reverse.source="forward(99)"
 record.tankPackages.Rhino.name="Updated Rhino"
 assert(Opponents.select(huntingPool,{},zero).source=="back(2)")
 assert(Opponents.select(huntingPool,{},zero).name=="Rhino")
 assert(not pcall(Opponents.fill,pool,{}, {},2))
 local function reject(config,reason)
  local ok,message=pcall(Opponents.compile,config,record,mode,nil,formats)
  assert(not ok and tostring(message):find(reason,1,true),tostring(message))
 end
 local invalid=Data.copy(draft);invalid.programs={};reject(invalid,"Select at least one BW program")
 invalid=Data.copy(draft);invalid.packages={"deleted"};reject(invalid,"tank package is unavailable")
 invalid=Data.copy(draft);invalid.policy="Maximum";invalid.fallback=nil;reject(invalid,"Select a fallback class")
 invalid.fallback="Bunny";reject(invalid,"compatible tank package")
 invalid=Data.copy(draft);invalid.fill=false;invalid.minHumans=4;reject(invalid,"Lower Minimum human players")
 record.programLibrary.scanner={source="Scanner(90)",name="Side Scanner",revision=1}
 invalid=Data.copy(draft);invalid.programs={"scanner"};reject(invalid,"processor, devices and bus settings")
 local library=Opponents.library(record,{"Raptor"})
 assert(#library.programs==3 and not library.programs[3].compatible)

 -- Run the normal named-game test setup with one human, one configured BW tank and one start line.
 local trial,game=fixture(3,"Circuit race")
 local Terrain=require("WorldHeightfield")
 local Environment=require("Environment")
 local Simulation=require("TankSimulation")
 local settings=trial.authoring.global.settings
 settings.terrain=settings.terrain or Terrain.new(settings.width,settings.depth)
 settings.terrain.speed={Grass=25}
 settings.ground.material="Grass"
 local function speedReading(document)
  local settings=document.settings
  local environment=Environment.create(Vector2.new(settings.width,settings.depth))
  environment.rocks={};environment.logs={};environment.trees={};environment.zones={}
  environment.terrainSettings=settings
  local ground=Vector3.new(0,Terrain.sample(settings.terrain,settings.width,settings.depth,0,0),0)
  local _,_,_,percentage=Simulation.observeGround(Simulation.new(ground),ground,0,environment,1)
  return percentage
 end
 game.autonomous=Data.copy(draft)
 game.autonomous.programs={"ahead"}
 game.definition.formats={{teamSizes={},minPlayers=2,maxPlayers=2}}
 table.remove(trial.authoring.global.gameplay.markers,2)
 local authored=Authoring.load(trial.authoring)
 assert(authored.games[1].autonomous.packages[1]=="Raptor")
 local configured=table.clone(service)
 configured.opponentProfile=function() return record end
 local setupOptions=table.clone(options)
 setupOptions.checkDeployment=require("ArenaEditorHost").checkDeployment
 setupOptions.validateTanks=function(world,mode,teams,slots,count,rules)
  return setupOptions.checkDeployment(world,mode.id,teams,Opponents.vehicles(pool),count,rules)
 end
 setupOptions.resolveTank=function() return {model="Boomer",assembly=humans.Raptor.tank.assembly,hardware=pool.tanks.Raptor[1].tank.hardware} end
 local choice=Setup.options(configured,setupOptions,1,false,trial)[1]
 assert(choice.autonomous and choice.formats.individual_2_2.eligible)
 trial.format="individual_2_2"
 trial.participants={{id="pilot",kind="Player",userId=1,tankId="owned_tank"}}
 local noPackage=Data.copy(trial)
 noPackage.authoring.games[1].autonomous.packages={}
 assert(Setup.options(configured,setupOptions,1,false,noPackage)[1].formats.individual_2_2.eligible,"test options accept a BW program with no packages")
 local stockLaunch=Setup.editor(configured,setupOptions,1,false,noPackage)
 assert(#stockLaunch.participants==2 and stockLaunch.participants[2].tank.source=="forward(2)"
  and Components.resolve(Components.decodeAssembly(stockLaunch.participants[2].tank.assembly)).Chassis.VisualClass=="Raptor",
  "test launch fills seats with a stock tank running the selected BW program")
 local launch,runtime=Setup.editor(configured,setupOptions,1,false,trial)
 assert(speedReading(launch.world.document)==25,"Save & Play terrain feeds movement ratings")
 assert(#launch.participants==2 and launch.participants[2].tank.source=="forward(2)")
 local running=Match.new(launch,runtime,{cleanup=function() end})
 assert(running:start() and running:step(3) and #running.race.entries==2)
 local opponent=launch.participants[2].id
 local bot=running.race.byId[opponent]
 for _,participant in launch.participants do
  local tally=0
  for _=1,launch.rules.raceLaps do
   for _,gate in running.race.route do
    tally+=1
    running:emit({matchId=running.config.id,run=running.run,round=running.round,kind="CheckpointCrossed",participant=participant.id,
     details={raceCheckpoints={gate},contact=tally}})
   end
  end
 end
 assert(#bot.laps==launch.rules.raceLaps and bot.finishOrder and running.state=="Results","BW slot uses race scoring and completion")

 -- Publish two games sharing Global, with separately pinned autonomous pools.
 local global=Data.copy(trial.authoring.global)
 global.gameplay.sourceIdentity="opponents_world"
 local _,huntGame=fixture(1,"Hunt")
 huntGame.id="woodland_hunt"
 huntGame.name="Woodland hunt"
 huntGame.definition.formats={"one_vs_one"}
 huntGame.autonomous=hunt
 local alpha=Markers.new("TeamSpawn","hunt_alpha",-20,0)
 alpha.team="alpha"
 local bravo=Markers.new("TeamSpawn","hunt_bravo",20,0)
 bravo.team="bravo"
 huntGame.additions={markers={alpha,bravo}}
 local draftWorld={authoringVersion=1,global=global,games={game,huntGame}}
 local arena=Service.new({catalog=Catalog.new(Catalog.memory(),id),registry=registry,
  authorize=Service.developerPolicy({[1]=true}),opponentProfile=function() return record end,
  loadWorld=function() return Data.copy(global) end,loadGameSource=function() return Data.copy(draftWorld),"opponents_world" end,
  validateWorld=function(document) return document end,checkDeployment=Host.checkDeployment})
 local function publishAutonomous(gameId)
  return arena:gamePublication(1,{worldId=global.id,worldRevision=1,gameRevision=1,gameId=gameId,publicationRevision=0},true)
 end
 game.autonomous.programs={}
 local ok,message=pcall(publishAutonomous,game.id)
 assert(not ok and tostring(message):find("Select at least one BW program",1,true))
 game.autonomous.programs={"ahead"}
 local paint=require("WorldHeightfield")
 paint.mark(global.settings.terrain,global.settings.width,global.settings.depth,Vector3.zero,30,0xABC123)
 local shapes=require("WorldShapes")
 local cylinder=shapes.draft("Circle",{{-5,-5},{5,5}},{171,193,35},1)
 table.insert(global.objects,{id="published_cylinder",type=shapes.id,asset=shapes.asset,shape=cylinder,
  bounds={10,1,10},position={20,0,20},rotation={15,25,40},scale=2,stretch={2,3,.5},solid=false,destructible=false,hp=100})
 local publication=publishAutonomous(game.id)
 global.settings.terrain.speed.Grass=100
 global.settings.terrain.markings=nil
 local pinnedDocument=arena:getPublished("game",publication.id,publication.version).value.document
 local pinnedCylinder=pinnedDocument.objects[#pinnedDocument.objects]
 assert(pinnedCylinder.id=="published_cylinder" and pinnedCylinder.scale==2 and pinnedCylinder.stretch[3]==.5 and pinnedCylinder.rotation[3]==40,
  "published revision carries the transformed authored primitive")
 assert(pinnedDocument.settings.terrain.markings["14:0"]==0xABC123,
  "published terrain paint stays pinned after editing the Global draft")
 assert(speedReading(arena:getPublished("game",publication.id,publication.version).value.document)==25,
  "published terrain readings use the pinned Global terrain revision")
 local huntPublication=publishAutonomous(huntGame.id)
 assert(publication.id~=huntPublication.id)
 assert(arena:getPublished("game",huntPublication.id,huntPublication.version).value.autonomous.policy=="Fixed")
 assert(arena:getPublished("game",huntPublication.id,huntPublication.version).value.autonomous.class=="Rhino")
 assert(arena:getPublished("game",huntPublication.id,huntPublication.version).value.mode.rules.raceEnabled==false)
 record.programLibrary.ahead=nil
 record.tankPackages.Raptor=nil

 local now=0
 queueState=nil
 function transport:change(_,_,update)
  queueState=update(Data.copy(queueState),now)
  return Data.copy(queueState)
 end
 local public=Public.new({transport=transport,service=function() return arena end,setup=setupOptions,id=id,
  clock=function() return now end,job="west",place=1,revision=function()return 1 end,
  playlistAllows=function(_,reference) return reference.game==publication.id end,fillAfter=30,preMatch=true,
  presence=40,acceptance=20,preparation=60,allocation=60,timeout=30,reconnect=60})
 public.queue:join("1","west","no_teams","owned","Solo racer")
 local slots,sizes,_,filled=public:availability("no_teams")
 assert(slots and not sizes["1"] and filled["1"])
 now=30
 local state=public.queue:form("no_teams","configured_race",slots,sizes,filled)
 state=public:advance(state,"configured_race")
 local lobby=state.lobbies.configured_race
 assert(lobby.phase=="VoteWorld" and lobby.ballot.count==1 and lobby.deadline==now+8)
 state=public.queue:vote("1","west","configured_race","VoteWorld",lobby.ballot.id,0,0)
 state=public:advance(state,"configured_race")
 lobby=state.lobbies.configured_race
 assert(lobby.phase=="Prepare" and lobby.deadline==now+30 and lobby.selection.game==publication.id)
 local readiness=public:configuration(1,"owned",public:resolvePinned(lobby))
 public.queue:ready("1","west","configured_race","owned",public:storeDisplay(readiness,100),readiness.revision)
 state=public.queue:claim("configured_race","allocator")
 public:deploy(state,"configured_race",state.lobbies.configured_race)
 local deployed=provisioned.config
 assert(deployed.id=="configured_race" and #deployed.participants==2 and #provisioned.keys==1)
 assert(deployed.participants[1].kind=="Bunny" and deployed.participants[1].tank.source=="forward(2)")

 local private=Private.new({name=tostring,setup=setupOptions,present=function()return true end,id=id,
  launch=function(config,runtime) return Match.new(config,runtime,{cleanup=function()end}) end})
 local room={host=1,world={kind="Game",id=publication.id,version=publication.version},
  mode={id=game.id,version=publication.version},format="individual_2_2",rules={},bots={},members={}}
 local selection=private:selection(arena,room,{})
 local tank=setupOptions.resolveTank()
 room.members[1]={tankId="owned",ready=private:readiness(1,tank,nil,selection)}
 private:start(arena,room)
 assert(#room.match.config.participants==2 and room.match.config.participants[1].tank.source=="forward(2)")
 local teamRoom={host=1,world={kind="Game",id=huntPublication.id,version=huntPublication.version},
  mode={id=huntGame.id,version=huntPublication.version},format="one_vs_one",rules={},bots={},members={}}
 local teamSelection=private:selection(arena,teamRoom,{})
 teamRoom.members[1]={tankId="other_owned",team="alpha",ready=private:readiness(1,tank,nil,teamSelection)}
 private:start(arena,teamRoom)
 assert(#teamRoom.match.config.participants==2)
 local rival=teamRoom.match.config.participants[1]
 assert(rival.team=="bravo" and rival.tank.source=="forward(99)" and rival.tank.name=="Updated Rhino")
 print("BW-046 class policies, compatibility, named-game test, race scoring, publication pins, and public/private fill passed")
end


do
 local game={definition={goals={{id="first"},{id="second",dependsOn={"first"},objectives={"pad"}}},
  objectiveRequirements={{id="pad"}}},bindings={pad={"zone"}}}
 local sibling=Data.copy(game)
 assert(Config.deleteGoal(game,"first") and not Config.deleteGoal(game,"first"))
 assert(#game.definition.goals==1 and #game.definition.goals[1].dependsOn==0)
 assert(game.definition.goals[1].objectives[1]=="pad" and game.bindings.pad[1]=="zone")
 assert(#sibling.definition.goals==2 and sibling.definition.goals[2].dependsOn[1]=="first")
end

do
 local typeCatalog=Catalog.new(Catalog.memory(),id)
 local envelope=fixture(3).authoring
 local draft=envelope.games[1]
 local function instance()
  return Service.new({catalog=typeCatalog,registry=registry,authorize=Service.developerPolicy({[1]=true}),
   canCreateType=function(actor) return actor==2 end,friend=function(actor,creator) return actor==3 and creator==2 end,
   loadWorld=function() return envelope.global end,validateWorld=function(doc) return doc end,
   loadGameSource=function() return Data.copy(envelope),"type_fixture" end})
 end
 local arena=instance()
 local approved=arena:manageGameTypes(1,"Create",{name="Trials",defaults={weapons=false}}).gameType
 local proposal=arena:manageGameTypes(2,"Create",{name="Bridge Circuit"}).gameType
 assert(approved.approved and proposal.creator==2 and not proposal.approved)
 assert(not pcall(arena.manageGameTypes,arena,1,"Create",{name=" trials "}))
 assert(not pcall(arena.manageGameTypes,arena,4,"List",{}))
 assert(not pcall(arena.manageGameTypes,arena,2,"Approve",{id=proposal.id}))
 assert(not pcall(arena.manageGameTypes,arena,1,"Create",{name="Invalid",defaults={weapons=2}}))
 assert(arena:gameType(1,proposal) and arena:gameType(2,proposal) and arena:gameType(3,proposal))
 assert(not arena:gameType(4,proposal) and not arena:gameType(nil,proposal))
 assert(instance():gameTypes()[approved.id].defaults.weapons==false)
 assert(next(Config.typeDefaults({raceRoute="course"},schema.rules))==nil)
 draft.gameTypeId=proposal.id
 local req={worldId=envelope.global.id,worldRevision=1,gameRevision=1,gameId=draft.id,publicationRevision=0}
 local original=arena:gamePublication(2,req,true)
 local selector=Selection.new({service=function()return arena end,setup=options})
 assert(#selector:eligible("no_teams")==0,"pending games must not enter a public ballot")
 arena:manageGameTypes(1,"Reclassify",{id=original.id,revision=original.revision,gameTypeId=approved.id})
 local result=selector:eligible("no_teams",nil,false,nil,nil,nil,approved.id)
 assert(#result==1 and result[1].worlds[1].presentation.gameType=="Trials")
 assert(arena:getPublished("game",original.id,original.version).value.gameTypeId==proposal.id)
 assert(#selector:eligible("no_teams",nil,false,nil,nil,nil,"Race")==0)
 arena:manageGameTypes(1,"Approve",{id=proposal.id})
 assert(instance():gameTypes()[proposal.id].approved)
end

do
 local input=fixture(1)
 input.format="one_vs_one"
 input.quickTest=true
 local quick=table.clone(options)
 quick.quickTank=function(actor,slot)
  assert(actor==1 and (slot.kind=="Player" or slot.kind=="Bunny" or slot.kind=="Stationary"))
  return {assembly={Weapon="weapon.cannon"},hardware={}}
 end
 local config=Setup.editor(service,quick,1,true,input)
 assert(#config.participants==2 and config.participants[1].kind=="Player")
 assert(config.participants[1].team~=config.participants[2].team and not config.rewardEligible)
 assert(not pcall(Setup.editor,service,quick,1,false,input),"quick launch still requires an authorized developer")
end
