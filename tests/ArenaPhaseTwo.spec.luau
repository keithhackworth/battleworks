local Authorization=require("ArenaAuthorization")
local ArenaEditor=require("ArenaEditorService")
local Catalog=require("ArenaCatalog")
local Registry=require("ArenaRegistry")
local Service=require("ArenaService")
local Definitions=require("ArenaDefinitions")
local Filter=require("ArenaWorldFilter")
local Store=require("PlayerWorldStore")
local Data=require("ArenaData")

local authorize=Authorization.new("41, 55\ninvalid, 3.5, 7e3")
assert(authorize(41,"admin",{}) and authorize(55,"admin",{}) and not authorize(7000,"admin",{}))
assert(Definitions.new():describe()[1].playable==true)
local worldStore=Store.new(nil,true,function()return "{}" end)
local original={id="course",name="Legacy",schemaVersion=2,objects={},settings={width=200,depth=150},spawns={{slot=1,position={0,0,0}}}}
worldStore:save(41,original,0);worldStore:save(42,original,0)
local function loadWorld(actor,id,revision)
 local source=worldStore:load(actor,id)
 assert(source.revision==revision,"World revision changed")
 return Data.copy(source.document)
end
local registry=Registry.new()
registry:register("test_mode",1,{rules={
 time={kind="integer",min=15,max=600,default=120,worldOverride=true},
 weapons={kind="boolean",default=true},
 },formats={one_vs_one={teams={north=1,south=1}}}})
registry:register("marker_mode",1,{rules={},formats={one_vs_one={teams={north=1,south=1}}},
 requirements={markers={{kind="TeamSpawn",perTeam="teamCapacity"}}}})
local version=0
local catalog=Catalog.new(Catalog.memory(),function()version+=1;return "test-"..version end)
local service=Service.new({authorize=authorize,registry=registry,catalog=catalog,loadWorld=loadWorld,
 filterText=function(actor,value)
  assert(actor==41,"Publication text uses the authenticated developer")
  if value=="Reject publication" then error("Text filtering unavailable") end
  if value=="Test course" then return "Approved course" end
  return value
 end,
})
local opened=0
local editor=ArenaEditor.new({authorize=authorize,registry=registry,isPresent=function(player)return player.UserId~=99 end,
 service=function()opened+=1;return service end,loadWorld=loadWorld,
 listWorlds=function(actor)return worldStore:list(actor) end,newWorldId=function(actor)return "world_"..actor end})
local function request(actor,action,payload)
 return editor:request({UserId=actor,Name="Developer"},action,payload)
end
local function ok(actor,action,payload)
 local result=request(actor,action,payload)
 assert(result.ok,result.message)
 return result
end
local function rejects(actor,action,payload,reason)
 local result=request(actor,action,payload)
 assert(not result.ok and result.message:find(reason,1,true),tostring(result.message))
end
assert(ok(41,"ArenaPermissions").developer and not ok(42,"ArenaPermissions").developer)
for _,action in {"ArenaGames","ArenaValidateMode","ArenaSaveMode","ArenaPublishMode","ArenaDisableMode","ArenaArchiveMode","ArenaPublishWorld","ArenaWithdrawWorld"} do
 rejects(42,action,{owner=41,actor=41},"developer permission")
end
assert(opened==0,"Unauthorized requests must not access DataStore")
rejects(99,"ArenaListWorlds",nil,"Player session")
assert(next(ok(42,"ArenaListWorlds").worlds)==nil)
assert(not ok(42,"ArenaWorld",{id="course"}).world.metadata.enabled)
local metadata={enabled=true,formats={"one_vs_one"},description="Test course",modeRules={}}
rejects(42,"ArenaSaveWorld",{id="course",revision=0,sourceRevision=1,metadata={markers={}}},"Unknown field")
local saved=ok(42,"ArenaSaveWorld",{id="course",revision=0,sourceRevision=1,metadata=metadata}).world
assert(not saved.publication and saved.revision==1 and saved.id=="world_42")
assert(worldStore:load(42,"course").document.spawns[1].slot==1)
local own=ok(41,"ArenaSaveWorld",{id="course",revision=0,sourceRevision=1,metadata=metadata}).world
assert(own.id~=saved.id)
local function mode(id,implementation,selection)
 return {schemaVersion=1,id=id,name=id,description="",instructions="",enabled=true,implementation=implementation,
  implementationVersion=1,rules={},formats={"one_vs_one"},selection=selection or {policy="AnyCompatibleWorld"}}
end
local missing=mode("needs_starts","marker_mode")
ok(41,"ArenaSaveMode",{mode=missing,revision=0})
ok(41,"ArenaPublishMode",{id=missing.id,revision=1,publicationRevision=0})
local info=ok(41,"ArenaWorld",{id="course"}).world
assert(info.modes[1].formats.one_vs_one.status=="missingConfiguration" and #info.modes[1].formats.one_vs_one.issues==2)
rejects(41,"ArenaPublishWorld",{id="course",revision=1,publicationRevision=0},"compatible published")
local duel=mode("duel","test_mode",{policy="AssignedWorldsOnly",worldIds={own.id}})
duel.rules.time=0
rejects(41,"ArenaSaveMode",{mode=duel,revision=0},"Invalid value")
duel.rules.time=45
assert(ok(41,"ArenaValidateMode",{mode=duel}).worlds[1].status.assigned)
ok(41,"ArenaSaveMode",{mode=duel,revision=0})
local rejected=mode("bad_text","test_mode")
rejected.name="Reject publication"
ok(41,"ArenaSaveMode",{mode=rejected,revision=0})
rejects(41,"ArenaPublishMode",{id=rejected.id,revision=1,publicationRevision=0},"Text filtering unavailable")
assert(not catalog:getPointer("mode",rejected.id))
local publishedMode=ok(41,"ArenaPublishMode",{id=duel.id,revision=1,publicationRevision=0}).publication
assert(ok(41,"ArenaGames").implementations[1].formats.one_vs_one)
info=ok(41,"ArenaListWorlds").worlds.course
assert(info.publicReady and info.privateReady and not info.publication)
assert(Filter.matches(info,{format="one_vs_one",mode="duel",assignment="duel",private=true,arena=true,publication="unpublished"}))
assert(not Filter.matches(info,{mode="needs_starts"}) and not Filter.matches(info,{assignment="needs_starts"}))
assert(Filter.matches(nil,{publication="unpublished"}) and not Filter.matches(nil,{arena=true}))
local private=ok(42,"ArenaListWorlds").worlds.course
assert(private.privateReady and not private.publicReady and not private.publication)
local publication=ok(41,"ArenaPublishWorld",{id="course",revision=1,publicationRevision=0}).publication
assert(not ok(41,"ArenaListWorlds").worlds.course.changed)
assert(service:getPublished("world",own.id).value.metadata.description=="Approved course")
assert(ok(41,"ArenaWorld",{id="course"}).world.metadata.description=="Test course")
local edited=Data.copy(original)
edited.name="Revision two"
worldStore:save(41,edited,1)
info=ok(41,"ArenaListWorlds").worlds.course
assert(info.changed and Filter.matches(info,{publication="changed"}))
rejects(41,"ArenaPublishWorld",{id="course",revision=1,publicationRevision=1},"latest world revision")
metadata.modeRules={duel={weapons=false}}
rejects(41,"ArenaSaveWorld",{id="course",revision=1,sourceRevision=2,metadata=metadata},"not allowed")
metadata.modeRules={duel={time=75}}
ok(41,"ArenaSaveWorld",{id="course",revision=1,sourceRevision=2,metadata=metadata})
assert(service:getPublished("world",own.id).value.document.name=="Legacy")
local update=ok(41,"ArenaPublishWorld",{id="course",revision=2,publicationRevision=1}).publication
assert(update.version~=publication.version and service:getPublished("world",own.id,publication.version).value.document.name=="Legacy")
ok(41,"ArenaWithdrawWorld",{id="course",publicationRevision=2})
assert(Filter.matches(ok(41,"ArenaListWorlds").worlds.course,{publication="withdrawn"}))
ok(41,"ArenaArchiveMode",{id=duel.id,revision=1,publicationRevision=publishedMode.revision})
rejects(41,"ArenaPublishMode",{id=duel.id,revision=2,publicationRevision=2},"Archived")
assert(not catalog:getPointer("mode",duel.id).active)
do
 local Markers=require("GameplayMarkers")
 registry:register("zone_mode",1,{rules={},formats={one_vs_one={teams={north=1,south=1}}},
  goalHandlers={"ZoneEntryScoring"}})
 local definition=mode("ravine_rules","zone_mode")
 definition.objectiveRequirements={{id="ravine",name="Ravine",capability="ScoringZone",cardinality="Many"}}
 definition.goals={{id="falls",name="Ravine falls",description="",kind="ZoneEntryScoring",scope="Everyone",endsMatch=false,objectives={"ravine"}}}
 service:saveModeDraft(41,definition,0)
 service:publish(41,"mode",definition.id,1,0)
 local draft=Data.copy(original)
 draft.id="ravine_world"
 draft.gameplay={markers={Markers.new("ScoringZone","volume",20,0)}}
 worldStore:save(41,draft,0)
 local source={owner=41,id=draft.id,revision=1}
 local settings={schemaVersion=1,enabled=true,usages={"Arena"},formats={"one_vs_one"},capabilities={},markers={},modeRules={},
  objectiveBindings={[definition.id]={ravine={"removed_volume"}}}}
 service:saveWorldDraft(41,"arena_ravine",source,settings,0)
 local success,issue=pcall(service.publish,service,41,"world","arena_ravine",1,0)
 assert(not success and tostring(issue):find("replace missing or incompatible target",1,true))
 settings.objectiveBindings[definition.id].ravine={"volume"}
 service:saveWorldDraft(41,"arena_ravine",source,settings,1)
 local published=service:publish(41,"world","arena_ravine",2,0)
 local snapshot=service:getPublished("world","arena_ravine",published.version)
 assert(snapshot.value.document.gameplay.markers[1].kind=="ScoringZone"
  and snapshot.value.metadata.objectiveBindings[definition.id].ravine[1]=="volume")
end
print("Arena Phase 2 authorization, typed configuration, catalog filters, compatibility, publication and legacy drafts passed")
