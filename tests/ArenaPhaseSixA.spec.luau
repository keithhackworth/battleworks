local Lobby=require("ArenaPrivateLobby")
local Match=require("ArenaMatch")
local Host=require("ArenaEditorHost")
local Definitions=require("ArenaDefinitions")
local Catalog=require("ArenaCatalog")
local Service=require("ArenaService")
local Markers=require("GameplayMarkers")
local Data=require("ArenaData")
local clock,serial=0,0
local function id() serial+=1;return "fixture_"..serial end
local doc={id="course",name="Private course",objects={},settings={width=200,depth=200},spawns={},
 gameplay={sourceIdentity="stable_course",markers={Markers.new("TeamSpawn","left",-45,0),Markers.new("TeamSpawn","right",45,0)}}}
doc.gameplay.markers[2].team="bravo"
local records={[101]={name="Boomer",equipment="engine_1"},[102]={name="Rattler",equipment="engine_1"}}
local store={
 list=function(_,actor) return if actor==101 then {{id="course",revision=1,name=doc.name}} else {} end,
 load=function(_,actor,key) assert(actor==101 and key=="course","World unavailable");return {document=Data.copy(doc),revision=1} end,
}
local catalog=Catalog.new(Catalog.memory(),id)
local lobby
local service=Service.new({catalog=catalog,registry=Definitions.new(),authorize=function(actor,_,subject)
 return subject.source and subject.source.owner==actor
end,authorizePrivate=function(actor,action,reference)return lobby:authorizeSnapshot(actor,action,reference)end,
 loadWorld=function(actor,key,revision,identity)
  assert(revision==1 and identity=="stable_course")
  return store:load(actor,key).document
 end})
local seats,removed,restored=0,0,0
local host=Host.new({
 clock=function()return clock end,admissionTimeout=5,
 checkAvailable=function()end,load=function()end,restore=function()restored+=1 end,
 spawn=function() seats+=1;return {state={health=100},arenaTeam="team"} end,
 remove=function()removed+=1 end,
 leave=function()end,
})
lobby=Lobby.new({worlds={store=store},id=id,clock=function()return clock end,
 present=function()return true end,name=tostring,players=function()return {}end,
 setup={
  checkDeployment=Host.checkDeployment,validateTanks=function()return true end,
  participantChoices=function()return {}end,
  resolveTank=function(actor,slot)
   local owned=records[actor]
   if not owned or slot.tankId~="tank_"..actor then return nil,"Tank not owned" end
   return {name=owned.name,assembly={Weapon="weapon.cannon"}},nil,{owned.equipment}
  end,
 },
 launch=function(config,runtime)
  local match=Match.new(config,runtime,host:create(config))
  assert(match:start())
  return match
 end})
local function request(user,action,args)
 return lobby:request(service,user,action,args or {},user==101)
end
local function rejects(user,action,args)
 assert(not pcall(request,user,action,args),"Expected rejection: "..action)
end
rejects(102,"Create",{world={kind="Saved",id="course",revision=1}})
rejects(102,"Create",{editor=true})
rejects(102,"SavedCatalog")
local savedChoices=request(101,"SavedCatalog")
assert(savedChoices.saved)
local savedChoice
for _,choice in savedChoices.games do
 if choice.format.format=="one_vs_one" then savedChoice=choice;break end
end
assert(savedChoice and savedChoice.worldName==doc.name)
local configured=request(101,"Create",{world=savedChoice.world,format=savedChoice.format})
assert(configured.lobby.format=="one_vs_one")
request(101,"Leave")
assert(request(102,"State").developer==false and request(101,"State").developer==true)
request(102,"Create")
rejects(102,"World",{kind="Saved",id="course",revision=1})
assert(#request(102,"Choices").worlds==0)
request(102,"Leave")
assert(request(101,"Create",{world={kind="Saved",id="course",revision=1}}).lobby.host==101)
local choices=request(101,"Choices")
local mode=choices.modes[1]
assert(mode.formats.one_vs_one.eligible)
request(101,"Invite",{userId=102})
local code=request(102,"State").invited[1].code
rejects(103,"Join",{code=code})
clock+=121
rejects(102,"Join",{code=code})
request(101,"Invite",{userId=102})
code=request(102,"State").invited[1].code
assert(request(102,"Join",{code=code}).lobby.world.id==nil)
rejects(103,"Join",{code=code})
rejects(102,"Team",{userId=101,team="bravo"})
request(101,"Format",{id=mode.id,version=mode.version,format="one_vs_one"})
request(101,"Team",{userId=101,team="alpha"})
request(101,"Team",{userId=102,team="bravo"})
request(101,"Tank",{id="tank_101"});request(102,"Tank",{id="tank_101"})
rejects(102,"Ready")
request(102,"Tank",{id="tank_102"})
request(101,"Ready");request(102,"Ready")
request(101,"Rules",{rules={scoreLimit=1}})
rejects(101,"Start")
request(101,"Ready");request(102,"Ready")
records[102].equipment="engine_2"
rejects(101,"Start")
request(102,"Ready")
assert(request(101,"Start").lobby.match.state=="Countdown")
local match=lobby.members[101].match
assert(next(lobby.reservations) and match.config.classification=="Private" and not match.config.rewardEligible)
local reference={kind="private",matchId=match.config.id,version=match.config.world.version}
assert(service:resolveWorld(102,reference).document.name=="Private course")
assert(not pcall(service.resolveWorld,service,103,reference))
assert(not host:admission(103,"ArenaPrivate") and not host:admission(101,"ArenaEditorTest"))
assert(host:admission(101,"ArenaPrivate") and host:takeTank(101) and not host:admission(101,"ArenaPrivate"))
assert(not match:step(3) and match.state=="Countdown")
assert(host:admission(102,"ArenaPrivate") and host:takeTank(102) and match:step(3) and match.state=="Active")
local function destroy(active)
 return active:emit({matchId=active.config.id,run=active.run,round=active.round,kind="TankDestroyed",
  participant="player_102",details={attacker="player_101",cause="Weapon",life=1}})
end
assert(destroy(match) and match.results.winnerTeam=="alpha" and not match.results.rewardEligible)
lobby:step()
assert(not next(lobby.reservations) and restored==1 and seats==2 and removed==2)
local rematchView=request(101,"Start").lobby.match
assert(rematchView.id~=match.config.id and rematchView.scores.alpha==0)
local rematch=lobby.members[101].match
clock+=6
assert(not rematch:step(1) and rematch.results.cancelled)
lobby:step()
assert(not next(lobby.reservations) and restored==2)
request(101,"Start")
lobby:depart(102)
assert(lobby.members[101].match.results.cancelled)
lobby:depart(101)
assert(not next(lobby.members) and not next(lobby.reservations) and not next(lobby.grants))
print("Phase 6A private lobby invitations, admission, validation, leases, snapshots and common match lifecycle passed")
