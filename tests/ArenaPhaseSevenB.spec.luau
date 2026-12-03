local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Examples=require("ArenaExamples")
local Compatibility=require("ArenaCompatibility")
local Metadata=require("ArenaWorldMetadata")
local Document=require("WorldEditorDocument")
local Durability=require("AssetDurability")
local Setup=require("ArenaMatchSetup")
local Match=require("ArenaMatch")
local Sessions=require("ArenaTestSessions")
local Damage=require("ArenaDamagePolicy")
local registry=Definitions.new()
local runtime=registry:runtime("team_deathmatch",1)
local catalog=Document.catalog({{id="builtin.block",model="Builtin/BW_block",
 collider={widthFraction=1,heightFraction=1,depthFraction=1},stretchable=true}})
local function scenario(index,editMode)
 local original=examples[index]
 local document=Document.export(Data.copy(original),catalog)
 local mode=Data.copy(Examples.modes[index])
 if editMode then editMode(mode) end
 mode=registry:normalize(mode)
 local world=Setup.world({}, {validateWorld=function()return document end},1,{document=document})
 if index==1 and editMode then
  world.metadata.objectiveBindings={[mode.id]={bridge_sections={"north_center"}}}
 elseif index==1 then
  assert(not (world.metadata.objectiveBindings or {})[mode.id] and #mode.objectiveRequirements==0,
   "Falling Bridges must work without a world binding or a bridge count")
 else
  assert(world.metadata.objectiveBindings[mode.id])
 end
 local checked=Compatibility.evaluate(registry,mode,document.id,world,"two_vs_two",{editorTest=true})
 assert(checked.eligible,table.concat(checked.issues,"; "))
 local cleanups=0
 local match=Match.new({id=mode.id,classification="EditorTest",world={version="pinned",document=document},
  mode=mode,rules=checked.rules,objectives=checked.objectives,teams={alpha=1,bravo=1},participants={
   {id="crossing",team="alpha",kind="Player",userId=1,tank={}},
   {id="defending",team="bravo",kind="Player",userId=2,tank={}},
  }},runtime,{cleanup=function()cleanups+=1 end})
 assert(match:start() and match:step(3))
 local sessions=Sessions.new({})
 sessions.matches[match.config.id]=match
 return match,sessions,function()return cleanups end,document
end

do
 local match,sessions,cleanups,document=scenario(1)
 local source={matchId=match.config.id,participant="defending",team="bravo"}
 assert(sessions:canDamageAsset(source,"north_center"))
 local crossing={arenaMatchId=match.config.id,arenaParticipant="crossing",arenaTeam="alpha",arenaLife=1,
  state={health=100,position=Vector3.new(0,20,-30),supportAsset="north_center",lift=10}}
 sessions:supportDestroyed({crossing},"north_center",source,1)
 local collapse=sessions:supportCause(crossing,1.5,false)
 assert(collapse.attacker=="defending")
 sessions:queueEvent(match.config.id,"AssetDestroyed","defending",{assetId="north_center"})
 sessions:queueEvent(match.config.id,"TankDestroyed","crossing",{life=1,cause="Environment",collapse=collapse})
 sessions:flushEvents()
 assert(match.scores.bravo==1,"only attributed tank destruction scores")
 document.objects[3].hp=1
 assert(match.config.world.document.objects[3].hp==75)
 assert(match:cancel("restart fixture") and cleanups()==1)
 assert(match:restart() and match:step(3) and match.scores.bravo==0)
end

do
 local match,sessions=scenario(2)
 local id=match.config.id
 local defender={matchId=id,participant="defending",team="bravo"}
 local crosser={matchId=id,participant="crossing",team="alpha"}
 local tank={arenaMatchId=id,arenaParticipant="crossing",arenaTeam="alpha",arenaLife=1,occupant=1,
  state={health=100,position=Vector3.new(-70,20,-30)}}
 assert(not sessions:combat(defender,tank))
 assert(sessions:canDamageAsset(defender,"north_center") and not sessions:canDamageAsset(crosser,"north_center"))
 assert(not sessions:canDamageAsset(defender,"west_bank"))
 assert(Damage.turret(match.config,"bravo").turretMaximumElevation==90)
 assert(not Damage.turret(match.config,"alpha").turretOverrideMaximum)
 local function move(x,y,z,x2,y2,z2)
  sessions:checkpoints(tank,Vector3.new(x,y,z),Vector3.new(x2,y2,z2))
  sessions:flushEvents()
 end
 move(-70,20,-30,-60,20,-30)
 move(-60,20,-30,70,20,-30)
 assert(match.scores.alpha==1)
 move(70,20,-30,60,20,-30)
 local fallFrom,fallTo=Vector3.new(0,20,-30),Vector3.new(0,6,-30)
 sessions:scoringZones(tank,fallFrom,fallTo,2)
 sessions:flushEvents()
 assert(match.scores.bravo==1 and tank.state.health==100)
 assert(not match.contextValue.checkpointAttempt("crossing") and match.contextValue.environmentalCreditSuppressed("crossing",1))
 sessions:queueEvent(id,"ZoneEntered","crossing",{goal="ravine_falls",contact=100,deployment=1})
 sessions:queueEvent(id,"TankDestroyed","crossing",{life=1,cause="Environment"})
 sessions:flushEvents()
 assert(match.scores.bravo==1)
 local record={id="north_center",name="Deck",health=30,maxHealth=75,destructible=true,
  durability={visibility="TeamA",bunnyHealth=true}}
 sessions:observeAssets({tank},{matchId=id,records={north_center=record}},5)
 assert(match:view(1).assets[1].health==30 and not match:view(2).assets)
 assert(sessions:scanAsset(tank,record,5)==30)
 assert(not sessions:scanAsset({arenaMatchId=id,arenaTeam="bravo"},record,5))
 record.durability.visibility="Detected"
 assert(not sessions:assetVisible(tank,record,"TeamA",5))
 assert(sessions:scanAsset(tank,record,5)==30 and sessions:assetVisible(tank,record,"TeamA",6))
 assert(not sessions:assetVisible(tank,record,"TeamA",9))
 record.durability.visibility="Hidden"
 assert(not sessions:scanAsset(tank,record,5))
end

do
 local match,sessions=scenario(1,function(mode)
  mode.objectiveRequirements={{id="bridge_sections",name="Bridge sections",capability="Destructible",cardinality="Many",minimum=1}}
  mode.goals={{id="damage_deck",kind="DestroyTargets",scope="TeamB",name="Damage a deck",description="",
   parameters={condition="Health",healthPercent=25,completionPoints=2},objectives={"bridge_sections"},endsMatch=true}}
 end)
 local id=match.config.id
 sessions:queueEvent(id,"AssetDamaged","defending",{assetId="north_center",health=30,maxHealth=75})
 sessions:flushEvents()
 assert(match.state=="Active")
 sessions:queueEvent(id,"AssetDamaged","defending",{assetId="north_center",health=18,maxHealth=75})
 sessions:queueEvent(id,"AssetDamaged","defending",{assetId="north_center",health=17,maxHealth=75})
 sessions:flushEvents()
 assert(match.results.winnerTeam=="bravo" and match.results.scores.bravo==2 and match.results.goals[1].progress==1)
end

do
 local invalid=Data.copy(examples[1].objects)
 invalid[3].durability.linked={invalid[4].id}
 invalid[4].durability.linked={invalid[3].id}
 assert(not pcall(Durability.validateLinks,invalid))
end
print("Phase 7B authored Falling Bridges and Ravine Top/Bottom scenarios passed")
