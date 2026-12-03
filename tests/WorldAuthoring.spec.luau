local Authoring=require("WorldAuthoring")
local Contexts=require("WorldEditorContexts")
local Store=require("WorldAuthoringStore")
local Catalog=require("ArenaCatalog")
local Document=require("WorldEditorDocument")
local Data=require("ArenaData")
local Markers=require("GameplayMarkers")

local function block(id,x)
 return {id=id,type="builtin.block",asset="Builtin/BW_block",position={x,4,15},rotation={0,0,0},
  bounds={8,5,8},scale=1,solid=true,destructible=true,hp=50,durability={initialHealth=40,resistance=5}}
end

local function same(left,right)
 if type(left)~="table" or type(right)~="table" then return left==right end
 for key,value in left do if not same(value,right[key]) then return false end end
 for key in right do if left[key]==nil then return false end end
 return true
end

for _,example in examples do
 local loaded=Authoring.load(example)
 assert(#loaded.games==0 and same(Authoring.resolve(loaded),example),"Legacy example changed: "..example.id)
end

local legacy=Document.fresh()
legacy.gameplay.sourceIdentity="example_source"
legacy.objects={block("bridge",0),block("platform",20)}
local checkpoint=Markers.new("RaceCheckpoint","gate",0,20)
local recovery=Markers.new("RaceRecovery","recover",0,10)
Markers.set(recovery,"checkpointId","gate")
legacy.gameplay.markers={checkpoint,recovery}
local envelope=Authoring.load(legacy)
assert(envelope.authoringVersion==1 and #envelope.games==0 and envelope.global~=legacy)
assert(Authoring.resolve(envelope).objects[1].hp==50 and legacy.schemaVersion==2)
envelope.defaults={rules={duration=180,environmentKills=true}}
envelope.games={
 {id="crossing",name="Crossing",category="Bridges",definition={rules={duration=60},
   objectiveRequirements={{id="targets",name="Targets",capability="Destructible",cardinality="Many"}}},
  bindings={targets={"bridge"}},overrides={{id="bridge",properties={
   {path="hp",op="set",value=80},{path="durability.initialHealth",op="clear"},
  }}},additions={objects={block("extra",40)}},exclusions={"platform"}},
 {id="race",name="Race",category="Racing",overrides={{id="gate",properties={{path="properties.width",op="set",value=22}}}}},
}
local world,game,issues=Authoring.resolve(envelope,"crossing")
assert(#issues==0 and #world.objects==2 and world.objects[2].id=="extra")
assert(world.objects[1].hp==80 and world.objects[1].durability.initialHealth==nil and world.objects[1].durability.resistance==5)
assert(game.definition.rules.duration==60 and game.definition.rules.environmentKills==true)
world.objects[1].durability.resistance=99
game.bindings.targets[1]="extra"
local race,resolvedRace=Authoring.resolve(envelope,"race")
assert(#race.objects==2 and race.objects[1].hp==50 and race.gameplay.markers[1].properties.width==22)
assert(resolvedRace.definition.rules.duration==180)
assert(envelope.global.objects[1].durability.resistance==5 and envelope.games[1].bindings.targets[1]=="bridge")
envelope.global.objects[1].durability.resistance=9
envelope.games[1].category="Combat"
assert(Authoring.resolve(envelope,"crossing").objects[1].durability.resistance==9)
do
 local global=Data.copy(envelope.global)
 global.objects[1].stretch={1,1,1}
 local dimensions={id="dimensions",name="Dimensions"}
 local localEdit=Contexts.resolve(global,dimensions)
 localEdit.objects[1].stretch[1]=2
 dimensions=Contexts.capture(global,dimensions,localEdit)
 local patches=dimensions.overrides[1].properties
 assert(#patches==1 and patches[1].path=="stretch.x")
 global.objects[1].stretch={1.25,1.5,3}
 local updated=Contexts.resolve(global,dimensions).objects[1].stretch
 assert(updated[1]==2 and updated[2]==1.5 and updated[3]==3)
 Contexts.restoreProperty(dimensions,"bridge","stretch.x")
 assert(Contexts.resolve(global,dimensions).objects[1].stretch[1]==1.25)
 local contacts=Contexts.resolve(global,dimensions)
 contacts.objects[1].contactEffects={}
 dimensions=Contexts.capture(global,dimensions,contacts)
 assert(type(Contexts.resolve(global,dimensions).objects[1].contactEffects)=="table",
  "enabling default contact effects persists the empty authored record")
end
local restored=Data.copy(envelope)
restored.games[1].exclusions={}
table.remove(restored.games[1].overrides[1].properties,2)
local inherited=Authoring.resolve(restored,"crossing")
assert(#inherited.objects==3 and inherited.objects[1].durability.initialHealth==40)
local invalid=Data.copy(envelope)
invalid.games[1].exclusions={"bridge","gate"}
local _,_,broken=Authoring.resolve(invalid,"crossing")
assert(#broken==2 and broken[1].code=="MissingBindingTarget" and broken[2].code=="MissingRecoveryCheckpoint")
assert(not pcall(Authoring.playable,invalid,"crossing",function() error("must not validate broken candidate") end))
local annotated=Data.copy(invalid)
annotated.global.gameplay.objectives={{id="bridge_role",objectId="bridge",properties={group="bridge_deck"}}}
local _,_,annotatedIssues=Authoring.resolve(annotated,"crossing")
assert(#annotatedIssues==3)
table.insert(annotated.games[1].exclusions,"bridge_role")
local _,_,excludedIssues=Authoring.resolve(annotated,"crossing")
assert(#excludedIssues==2 and #annotated.global.gameplay.objectives==1)
local edited=Data.copy(envelope)
table.remove(edited.global.objects,1)
local _,_,dangling=Authoring.resolve(edited,"crossing")
assert(#dangling==2 and dangling[2].code=="MissingOverrideTarget")
invalid=Data.copy(envelope)
invalid.games[2].additions={objects={block("extra",40)}}
assert(not pcall(Authoring.load,invalid))
invalid=Data.copy(envelope)
invalid.games[1].overrides[1].properties[1].path="id"
assert(not pcall(Authoring.load,invalid))
invalid=Data.copy(envelope)
invalid.games[1].overrides[1].properties[1].value="80"
assert(not pcall(Authoring.load,invalid))
invalid=Data.copy(envelope)
invalid.games[1].overrides[1].properties[1]={path="durability",op="set",value={}}
assert(not pcall(Authoring.load,invalid))
invalid=Data.copy(envelope)
invalid.authoringVersion=99
assert(not pcall(Authoring.load,invalid))
local catalog=Document.catalog({{id="builtin.block",model="Builtin/BW_block",collider={widthFraction=1,heightFraction=1,depthFraction=1}}})
local function validate(document) return Document.export(document,catalog) end
assert(Authoring.playable(envelope,"crossing",validate).objects[1].hp==80)

local backend=Catalog.memory()
local failAfterWrite=false
local update=backend.update
backend.update=function(self,key,transform)
 local result=update(self,key,transform)
 if failAfterWrite then failAfterWrite=false;error("simulated lost acknowledgement") end
 return result
end
local function loadLegacy(owner,id)
 if owner==10 and id==legacy.id then return {revision=4,document=legacy} end
end
local store=Store.new(backend,loadLegacy,validate,function()return "{}" end)
local second=Store.new(backend,loadLegacy,validate,function()return "{}" end)
assert(store:load(10,legacy.id).legacyRevision==4 and store:load(10,legacy.id).revision==0)
assert(store:load(11,legacy.id)==nil and not backend:read("player:10"))
assert(not pcall(store.save,store,10,envelope,0,"stale",3))
failAfterWrite=true
assert(not pcall(store.save,store,10,envelope,0,"write1",4))
local recovered=second:save(10,envelope,0,"write1",4)
assert(recovered.revision==1 and store:load(10,legacy.id).revision==1 and legacy.objects[1].hp==50)
assert(store:load(11,legacy.id)==nil)
assert(not pcall(second.save,second,10,envelope,0,"other",4))
assert(not pcall(second.save,second,10,restored,0,"write1",4))
assert(second:save(10,restored,1,"write2",4).revision==2)
local deleted=Data.copy(restored)
table.remove(deleted.games,2)
table.remove(deleted.global.objects,2)
assert(second:save(10,deleted,2,"write3",4).revision==3)
assert(not pcall(second.save,second,10,restored,3,"reuse",4))
assert(store:load(10,legacy.id).revision==3 and #store:load(10,legacy.id).document.games==1)
local repurposed=Data.copy(deleted)
repurposed.global.gameplay.markers[1]=Markers.new("RaceFinish","gate",0,20)
assert(not pcall(second.save,second,10,repurposed,3,"repurposed",4))
local incomplete=Data.copy(deleted)
table.insert(incomplete.games[1].exclusions,"gate")
assert(second:save(10,incomplete,3,"incomplete",4).revision==4)
local _,_,persistedIssues=Authoring.resolve(store:load(10,legacy.id).document,"crossing")
assert(#persistedIssues==1 and persistedIssues[1].code=="MissingRecoveryCheckpoint")
local invalidGlobal=Data.copy(incomplete)
invalidGlobal.global.settings.width=0
assert(not pcall(second.save,second,10,invalidGlobal,4,"invalid_global",4))
assert(store:load(10,legacy.id).revision==4)
local tiny=Store.new(Catalog.memory(),loadLegacy,validate,function()return string.rep("x",3000001) end)
assert(not pcall(tiny.save,tiny,10,envelope,0,"oversize",4))
assert(tiny:load(10,legacy.id).revision==0)
print("World authoring inheritance, legacy loading, and revisioned persistence passed")
