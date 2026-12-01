local Data=require("ArenaData")
local Registry=require("ArenaRegistry")
local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Metadata=require("ArenaWorldMetadata")
local WorldStore=require("PlayerWorldStore")
local function rejects(callback,fragment)
 local ok,message=pcall(callback)
 assert(not ok and tostring(message):find(fragment,1,true),tostring(message))
end

local registry=Registry.new(function(kind,id)return kind=="equipment" and id=="weapon.cannon" end)
registry:register("fixture",1,{
 rules={
  weapons={kind="boolean",default=true},
  duration={kind="integer",min=30,max=900,default=120,worldOverride=true,privateOverride=true},
  measure={kind="decimal",min=0,max=2,default=.5},
  tieBreak={kind="enum",values={"Draw","Overtime"},default="Draw"},
  loadout={kind="reference",reference="equipment",default="weapon.cannon"},
 },
 formats={
  pairs={teams={amber=2,olive=2}},
  four_teams={teams={north=5,south=1,east=4,west=2},requirements={markers={{kind="Objective",count=1}}}},
 },
 requirements={capabilities={"ArenaSurface"},markers={{kind="TeamSpawn",perTeam="teamCapacity",group="deployment"}},
  assets={{type="builtin.bridge",count=1,destructible=true}}},
 validateWorld=function(document)
  return document.settings.width>=100,"World is too narrow for this format"
 end,
})
assert(registry:describe()[1].rules.duration.default==120 and registry:describe()[1].validateWorld==nil)
rejects(function()registry:register("fixture",1,{})end,"already registered")
rejects(function()
 registry:register("bad",1,{rules={},formats={duel={teams={team=1}}},requirements={markers={{kind="Start",perTeam=-1}}}})
end,"Invalid marker requirement capacity")

rejects(function()
 registry:register("conflict",1,{rules={},formats={pairs={teams={amber=4,olive=4}}}})
end,"different team shape")

registry:registerRuntime("fixture",1,{evaluate=function() end})

local private=WorldStore.new(nil,true,function()return "{}" end)
local original={schemaVersion=2,id="course",name="Original",settings={width=240,depth=240},
 objects={{id="bridge1",type="builtin.bridge",destructible=true}},
 spawns={{id="start_1",slot=1,position={0,0,0},heading=0}}}
private:save(41,original,0)
private:save(42,Data.copy(original),0)
local versions=0
local store=Catalog.memory()
local catalog=Catalog.new(store,function()versions+=1;return "test-"..versions end)
local service=Service.new({catalog=catalog,registry=registry,authorize=Service.developerPolicy({[41]=true,[42]=true}),
 loadWorld=function(owner,id,revision)
  local source=private:load(owner,id)
  assert(source.revision==revision,"Private revision changed")
  return source.document
 end})
assert(not Metadata.normalize(nil,original).enabled and #service:rotation("pairs")==0)
local source={owner=41,id="course",revision=1}
local world={schemaVersion=1,enabled=true,usages={"Arena","TrainingGrounds"},formats={"pairs","four_teams"},
 capabilities={"ArenaSurface"},modeRules={},
 markers={
  {id="a",kind="TeamSpawn",team="amber",group="deployment",capacity=2,position={0,0,0}},
  {id="b",kind="TeamSpawn",team="olive",group="deployment",capacity=2,position={20,0,0}},
  {id="n",kind="TeamSpawn",team="north",group="deployment",capacity=5,position={0,0,10}},
  {id="s",kind="TeamSpawn",team="south",group="deployment",position={0,0,20}},
  {id="e",kind="TeamSpawn",team="east",group="deployment",capacity=4,position={0,0,30}},
  {id="w",kind="TeamSpawn",team="west",group="deployment",capacity=2,position={0,0,40}},
  {id="goal",kind="Objective",objectId="bridge1",modeId="auto"},
 }}
local function definition(id,policy)
 return {schemaVersion=1,id=id,name=id,description="",instructions="",thumbnail="1234567",enabled=true,
  implementation="fixture",implementationVersion=1,formats={"pairs","four_teams"},selection=policy,rules={}}
end
local automatic=definition("auto",{policy="AnyCompatibleWorld"})
automatic.privateOverrides={"duration"}
automatic.rules={duration=180,weapons=false,measure=1.5,tieBreak="Overtime",loadout="weapon.cannon"}
local bad=Data.copy(automatic);bad.rules.duration=30.5
rejects(function()service:saveModeDraft(41,bad,0)end,"Invalid value for duration")
bad=Data.copy(automatic);bad.rules.loadout="missing"
rejects(function()service:saveModeDraft(41,bad,0)end,"Invalid value for loadout")
bad=Data.copy(automatic);bad.rules.extra=true
rejects(function()service:saveModeDraft(41,bad,0)end,"Unknown rule")
bad=Data.copy(automatic);bad.implementation="unregistered"
rejects(function()service:saveModeDraft(41,bad,0)end,"Unregistered")
rejects(function()service:saveModeDraft(999,automatic,0)end,"permission")
assert(service:saveModeDraft(41,automatic,0).value.rules.weapons==false)
world.modeRules.auto={duration=240}
local malformed=Data.copy(world);malformed.markers[1].position[3]=1000
rejects(function()service:saveWorldDraft(41,"course_main",source,malformed,0)end,"outside the world")
malformed=Data.copy(world);malformed.markers[7].objectId="missing"
rejects(function()service:saveWorldDraft(41,"course_main",source,malformed,0)end,"missing world object")
rejects(function()service:saveWorldDraft(42,"course_main",source,world,0)end,"permission")
local firstDraft=service:saveWorldDraft(41,"course_main",source,world,0)
rejects(function()service:saveWorldDraft(41,"other_id",source,world,0)end,"already has an Arena ID")
rejects(function()service:saveWorldDraft(42,"course_main",{owner=42,id="course",revision=1},world,1)end,"linked to a different")
local found,draft=service:findWorldDraft(41,41,"course")
assert(found=="course_main" and draft.revision==firstDraft.revision and #service:listDrafts(41,"world")==1)
assert(#service:listDrafts(42,"world")==0 and #service:rotation("pairs")==0)
rejects(function()service:publish(42,"world","course_main",1,0)end,"permission")
local arena=service:publish(41,"world","course_main",1,0)
service:publish(41,"mode","auto",1,0)
local rotation=service:rotation("pairs")
assert(#rotation==1 and rotation[1].worlds[1].version==arena.version and rotation[1].worlds[1].rules.duration==240)
assert(#service:rotation("four_teams")==1)
local optional=definition("assigned",{policy="AssignedWorldsOnly",worldIds={"course_main"}})
local pinned=definition("required",{policy="RequiredWorld",worldId="course_main"})
for _,mode in {optional,pinned} do
 service:saveModeDraft(41,mode,0)
 service:publish(41,"mode",mode.id,1,0)
end
assert(#service:rotation("pairs")==3)
assert(#service:rotation("four_teams")==1,"a marker restricted to one mode does not satisfy another")
local required=service:evaluate(pinned,"course_main",service:getPublished("world","course_main").value,"pairs")
assert(required.eligible and required.assigned and required.status=="assigned")
local eval=service:evaluate(pinned,"other",service:getPublished("world","course_main").value,"pairs")
assert(not eval.eligible and not eval.assigned and eval.status=="compatible")
local insufficient=Data.copy(service:getPublished("world","course_main").value)
insufficient.metadata.markers[1].capacity=1
eval=service:evaluate(pinned,"course_main",insufficient,"pairs")
assert(not eval.eligible and eval.assigned and eval.status=="missingConfiguration")
local forbidden=Data.copy(world);forbidden.modeRules.auto={weapons=false}
service:saveWorldDraft(41,"course_main",source,forbidden,1)
rejects(function()service:publish(41,"world","course_main",2,1)end,"World override is not allowed")
rejects(function()service:publish(41,"world","course_main",1,1)end,"draft revision conflict")
local nextWorld=Data.copy(original);nextWorld.name="Edited"
private:save(41,nextWorld,1)
rejects(function()service:publish(41,"world","course_main",2,1)end,"Private revision changed")
assert(service:getPublished("world","course_main").value.document.name=="Original")
source.revision=2
service:saveWorldDraft(41,"course_main",source,world,2)
local revised=service:publish(41,"world","course_main",3,1)
assert(revised.version~=arena.version)
local historic=service:getPublished("world","course_main",arena.version)
assert(historic.value.document.name=="Original" and historic.value.document.spawns[1].slot==1)
historic.value.document.name="tampered"
assert(service:getPublished("world","course_main",arena.version).value.document.name=="Original")
assert(private:load(41,"course").document.name=="Edited" and private:load(41,"course").document.arena==nil)
service:setActive(41,"world","course_main",2,false)
assert(#service:rotation("pairs")==0 and service:getPublished("world","course_main",arena.version))
rejects(function()service:setActive(41,"world","course_main",2,true)end,"publication revision conflict")

local rival=Data.copy(world)
rival.modeRules={}
service:saveWorldDraft(42,"rival",{owner=42,id="course",revision=1},rival,0)
service:publish(42,"world","rival",1,0)
service:setActive(41,"world","course_main",3,true)
rotation=service:rotation("pairs")
assert(#rotation==3 and #rotation[1].worlds==1 and #rotation[2].worlds==2 and #rotation[3].worlds==1,
 "one automatically compatible mode can rotate over two worlds while assigned and required modes pin the intended world")

-- Private authors use their own save without a developer grant or a catalog
-- world. Membership is checked independently of the lobby authorization hook.
local privateOwner=77
private:save(privateOwner,Data.copy(original),0)
local now=100
local privateService=Service.new({
 catalog=catalog,registry=registry,authorize=Service.developerPolicy({[41]=true}),
 loadWorld=service.loadWorld,clock=function()return now end,
 authorizePrivate=function(actor,action,subject)
  if action=="prepare" then return actor==privateOwner and subject.matchId:match("^friends")~=nil end
  return action=="read" and subject.matchId:match("^friends")~=nil
 end,
})
local privateMetadata=Data.copy(world)
privateMetadata.enabled=false;privateMetadata.usages={};privateMetadata.formats={}
local request={
 matchId="friends",worldId="course",worldRevision=1,modeId="auto",
 modeVersion=service:getPublished("mode","auto").version,format="pairs",
 participants={78},expiresAt=200,metadata=privateMetadata,rules={duration=300},
}
rejects(function()privateService:preparePrivateWorld(78,request)end,"authorization")
local unsafe=Data.copy(request);unsafe.metadata.markers[1].position[1]=2000
rejects(function()privateService:preparePrivateWorld(privateOwner,unsafe)end,"outside the world")
local badRules=Data.copy(request);badRules.rules.weapons=true
local ref,why=privateService:preparePrivateWorld(privateOwner,badRules)
assert(not ref and why.status=="missingConfiguration" and why.issues[1]:find("Private match override",1,true))
local wrongWorld=Data.copy(request)
wrongWorld.modeId="required";wrongWorld.modeVersion=service:getPublished("mode","required").version
ref,why=privateService:preparePrivateWorld(privateOwner,wrongWorld)
assert(not ref and why.status=="incompatible","private source cannot substitute for a required world")
ref=assert(privateService:preparePrivateWorld(privateOwner,request))
assert(privateService:resolveWorld(79,ref)==nil and privateService:findWorldDraft(41,41,"course")=="course_main")
local joined=assert(privateService:resolveWorld(78,ref))
assert(joined.rules.duration==300 and not joined.competitive and not joined.rewardsEligible and joined.source==nil)
assert(joined.document.name=="Original" and #privateService:listPublished("world")==2)
assert(privateService:resolveWorld(78,{kind="published",id="course_main",version=arena.version}).document.name=="Original")
local privateEdit=Data.copy(original);privateEdit.name="Friends updated draft"
private:save(privateOwner,privateEdit,1)
assert(privateService:resolveWorld(78,ref).document.name=="Original","a private match stays pinned across source edits")
now=200
assert(privateService:resolveWorld(78,ref)==nil,"guest access expires")
rejects(function()privateService:getDraft(78,"world","course_main")end,"permission")

local data=Catalog.memory()
local beforeCommit,loseAck
local unreliable=Catalog.new({
 read=function(_,key)return data:read(key) end,
 update=function(_,key,transform)
  if key=="index:mode" and beforeCommit then error("write failed") end
  local result=data:update(key,transform)
  if key=="index:mode" and loseAck then error("response lost") end
  return result
 end,
},function()versions+=1;return "test-"..versions end)
beforeCommit=true
rejects(function()unreliable:publish("mode","fenced",0,1,41,{},{})end,"write failed")
assert(#unreliable:list("mode")==0 and unreliable:getVersion("mode","fenced","test-"..versions)==nil)
beforeCommit=false;loseAck=true
assert(unreliable:publish("mode","fenced",0,1,41,{},{}).version==unreliable:getVersion("mode","fenced").version)
local services=game.GetService
local namespaces={}
game.GetService=function(self,name)
 if name=="HttpService" then
  return {JSONEncode=function()return "{}"end,GenerateGUID=function()versions+=1;return "test-"..versions end}
 elseif name=="DataStoreService" then
  return {GetDataStore=function(_,namespace)
   local data=namespaces[namespace] or Catalog.memory()
   namespaces[namespace]=data
   return {
    GetAsync=function(_,key,options)assert(options.UseCache==false);return data:read(key)end,
    UpdateAsync=function(_,key,transform)return data:update(key,transform)end,
   }
  end}
 end
 return services(self,name)
end
local options={registry=registry,authorize=Service.developerPolicy({[41]=true}),loadWorld=service.loadWorld}
local studio=Service.roblox("Studio",options)
local live=Service.roblox("Live",options)
studio:saveModeDraft(41,automatic,0)
studio:publish(41,"mode","auto",1,0)
assert(Service.roblox("Studio",options):getPublished("mode","auto").value.rules.measure==1.5)
assert(#live:listPublished("mode")==0 and namespaces.BattleWorksStudioArena_v1 and namespaces.BattleWorksLiveArena_v1)
game.GetService=services
print("Arena Phase 1 typed rules, team capacity, relationships, permissions, publication, private snapshots, and legacy saves passed")
