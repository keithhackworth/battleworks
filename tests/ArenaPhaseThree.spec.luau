local Data=require("ArenaData")
local State=require("WorldEditorState")
local Document=require("WorldEditorDocument")
local Markers=require("GameplayMarkers")
local Validation=require("ArenaMarkerValidation")
local Height=require("WorldHeightfield")
local Authorization=require("ArenaAuthorization")
local Catalog=require("ArenaCatalog")
local Definitions=require("ArenaDefinitions")
local Service=require("ArenaService")
local Editor=require("ArenaEditorService")
local Store=require("PlayerWorldStore")

local state=State.new(Document.editorFresh())
state.document.gameplay.sourceIdentity="w_first"
state:addStart(Vector3.new(0,0,75))
local groupId=state:addMarker("TeamSpawnGroup",Vector3.new(-30,0,0))
local group=state:find(groupId)
Markers.set(group,"capacity","3")
local enemy=state:addMarker("TeamSpawnGroup",Vector3.new(30,0,0))
Markers.set(state:find(enemy),"team","bravo")
Markers.set(state:find(enemy),"capacity","3")
state:rotate(90)
assert(state:find(enemy).heading==90)
state:move(0,24)
assert(state:find(enemy).position[3]==24)
state:duplicate()
local duplicated=next(state.selection)
assert(duplicated~=enemy and state:find(duplicated))
state:delete()
assert(not state:find(duplicated) and state:undo() and state:find(duplicated))
assert(state:redo() and not state:find(duplicated))
local checkpoint=Markers.new("RaceCheckpoint","checkpoint",0,0)
local nextCheckpoint=Markers.new("RaceCheckpoint","checkpoint2",0,15)
assert(not Validation.course({checkpoint,nextCheckpoint},"main"))
Markers.set(nextCheckpoint,"sequence","3")
assert(not Validation.course({checkpoint,nextCheckpoint},"main"))
Markers.set(nextCheckpoint,"sequence","2")
assert(Validation.course({checkpoint,nextCheckpoint},"main"))
local original=Document.export(state.document,Document.catalog({}))
assert(original.spawns[1].slot==1 and #original.gameplay.markers==2)
assert(Validation.teamSpawns(original,original.gameplay.markers))
local invalid=Data.copy(original)
invalid.gameplay.markers[2].position[1]=113
assert(not Validation.teamSpawns(invalid,invalid.gameplay.markers))
invalid=Data.copy(original)
invalid.gameplay.markers[1].properties.spacing=1
assert(not Validation.teamSpawns(invalid,invalid.gameplay.markers))
invalid=Data.copy(original)
local height=Height.new(230,230)
height.water=table.create(height.columns*height.rows,Height.WaterOffset+20*Height.Unit)
invalid.settings.terrain=height
local clear,reason=Validation.teamSpawns(invalid,invalid.gameplay.markers)
assert(not clear and reason:find("water",1,true))
invalid=Data.copy(original)
invalid.objects={{id="barrier",solid=true,position={-30,2,0},rotation={0,0,0},bounds={12,4,12},scale=1}}
clear,reason=Validation.teamSpawns(invalid,invalid.gameplay.markers)
assert(not clear and reason:find("barrier",1,true))
invalid.objects[1].bounds={60,4,24}
invalid.gameplay.markers[1].properties.elevation=6
assert(Validation.teamSpawns(invalid,invalid.gameplay.markers),"an elevated mark can use a fitted support deck")
invalid.objects[1].bounds[3]=6
assert(Validation.teamSpawns(invalid,invalid.gameplay.markers),"a level bridge wide enough for aligned hulls supports the group")
invalid.gameplay.markers[1].heading=45
assert(not Validation.teamSpawns(invalid,invalid.gameplay.markers),"rotating a group off the bridge still fails support checks")
invalid.gameplay.markers[1].heading=0
invalid.objects[1].bounds[3]=4
assert(not Validation.teamSpawns(invalid,invalid.gameplay.markers),"a deck must support the sampled footprint")
local Geometry=require("WorldObjectGeometry")
invalid.objects[1].bounds={60,4,12}
for _,angle in {.5,2,12} do
 invalid.objects[1].rotation={0,0,angle}
 local deck=Geometry.from(invalid.objects[1].position,invalid.objects[1].rotation,invalid.objects[1].bounds,1)
 invalid.gameplay.markers[1].properties.elevation=Geometry.support(deck,-30,0,math.huge)
 assert(Validation.teamSpawns(invalid,invalid.gameplay.markers),"group validation follows the slope at each start and within each hull")
end
invalid.objects[1].bounds[1]=20
assert(not Validation.teamSpawns(invalid,invalid.gameplay.markers),"a slope cannot extend support beyond the actual deck")

do
 local Contacts=require("VehicleContacts")
 local Settings=require("WorldSettings")
 local wall=Contacts.polygon("rock",{Vector3.new(0,0,0),Vector3.new(20,0,0),Vector3.new(0,0,20)},0,8)
 local corner=Vector3.new(18,0,18)
 assert(Settings.blocked(corner,wall,5) and not Settings.spawnBlocked(corner,wall,5),
  "empty corners of a fitted collider's bounding box do not block a spawn")
 assert(Settings.spawnBlocked(Vector3.new(7,0,7),wall,5),"actual fitted collider still blocks a spawn")
 local floor=Contacts.polygon("rock top",{Vector3.new(0,0,0),Vector3.new(100,0,0),Vector3.new(0,0,20)},0,8)
 floor.surface={vertices={Vector3.zero},up=Vector3.new(-.08,1,0).Unit,position=Vector3.new(50,4,10),extents=Vector3.new(50,4,10)}
 assert(not Settings.spawnBlocked(Vector3.new(10,.8,5),floor,5,true),"distant high vertex does not block a supported start")
 assert(Settings.spawnBlocked(Vector3.new(10,0,5),floor,5,true),"rock surface protruding into the local footprint still blocks")
end

local owner=11941550154
local authorize=Authorization.new(tostring(owner))
local stores=Store.new(nil,true,function()return "{}" end)
stores:save(owner,original,0)
local function loadWorld(actor,id,revision,identity)
 local entry=stores:load(actor,id)
 assert(entry.revision==revision and (not identity or identity==entry.document.gameplay.sourceIdentity),"Source changed")
 return Data.copy(entry.document)
end
local version=0
local catalog=Catalog.new(Catalog.memory(),function()version+=1;return "version-"..version end)
local service=Service.new({authorize=authorize,catalog=catalog,registry=Definitions.new(),loadWorld=loadWorld,authorizePrivate=function(actor)return actor==owner end})
local arenaSerial=0
local editor=Editor.new({authorize=authorize,isPresent=function()return true end,requireIdentity=true,loadWorld=loadWorld,
 service=function()return service end,listWorlds=function(actor)return stores:list(actor)end,
 newWorldId=function()arenaSerial+=1;return "arena_"..arenaSerial end})
local function request(action,payload)
 return editor:request({UserId=owner},action,payload)
end
local function ok(action,payload)
 local response=request(action,payload);assert(response.ok,response.message);return response
end
local mode={schemaVersion=1,id="deathmatch",name="Team Deathmatch",description="",instructions="",enabled=true,
 implementation="team_deathmatch",implementationVersion=1,formats={"three_vs_three"},selection={policy="AnyCompatibleWorld"}}
ok("ArenaSaveMode",{mode=mode,revision=0})
ok("ArenaPublishMode",{id=mode.id,revision=1,publicationRevision=0})
local metadata={enabled=true,formats={"three_vs_three"},modeRules={}}
local source={id=original.id,revision=0,sourceRevision=1,sourceIdentity=original.gameplay.sourceIdentity,metadata=metadata}
local authored=ok("ArenaSaveWorld",source).world
assert(authored.publicReady and authored.privateReady,"valid 3v3 markers satisfy Team Deathmatch")
local publication=ok("ArenaPublishWorld",{id=source.id,revision=1,sourceIdentity=source.sourceIdentity,publicationRevision=0}).publication
assert(#service:getPublished("world",authored.id,publication.version).value.document.gameplay.markers==2)
local modePointer=catalog:getPointer("mode",mode.id)
local privateRequest={matchId="private_match",participants={},expiresAt=os.time()+60,worldId=source.id,worldRevision=1,
 worldIdentity=original.gameplay.sourceIdentity,metadata=authored.metadata,modeId=mode.id,modeVersion=modePointer.version,format="three_vs_three"}
local privateReference=assert(service:preparePrivateWorld(owner,privateRequest))
assert(#service:resolveWorld(owner,privateReference).document.gameplay.markers==2)

local revised=Data.copy(original)
revised.gameplay.markers[1].capacity=2
stores:save(owner,revised,1)
source.revision=1;source.sourceRevision=2
assert(not ok("ArenaSaveWorld",source).world.publicReady)
assert(not request("ArenaPublishWorld",{id=source.id,revision=2,sourceIdentity=source.sourceIdentity,publicationRevision=1}).ok)
assert(not pcall(service.publish,service,owner,"world",authored.id,2,1),"direct publication also validates modern sources")
privateRequest.matchId="invalid_match"
privateRequest.worldRevision=2
assert(not service:preparePrivateWorld(owner,privateRequest),"invalid capacity fails private match readiness")

stores:delete(owner,source.id,2)
local replacement=Data.copy(original)
replacement.gameplay.sourceIdentity="w_replacement"
stores:save(owner,replacement,0)
local fresh=ok("ArenaWorld",{id=source.id}).world
assert(fresh.id~=authored.id and fresh.revision==0 and not fresh.publication)
source.revision=0;source.sourceRevision=1
assert(not request("ArenaSaveWorld",source).ok,"a stale sidecar form cannot modify a replacement source")
assert(catalog:getPointer("world",authored.id).version==publication.version)
print("Arena Phase 3 marker editing, ordering, physical checks, Deathmatch publication and immutable source identity passed")
