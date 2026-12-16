local Public=require("ArenaPublicMatchmaking")
local Queue=require("ArenaQueue")
local Transport=require("ArenaTransport")
local Data=require("ArenaData")
local Definitions=require("ArenaDefinitions")
local Coordinator=require("ArenaDistributedHost")
local now,serial=100,0
local values,blobs={},{}
local function id() serial+=1;return "token_"..serial end
local directory={}
local interrupt
function directory:get(key) return Data.copy(values[key]) end
function directory:update(key,_,fn)
 local initial=Data.copy(values[key])
 local candidate=fn(initial)
 if interrupt then
  local callback=interrupt;interrupt=nil;callback()
  candidate=fn(Data.copy(values[key]))
 end
 if candidate then values[key]=Data.copy(candidate) end
 return Data.copy(candidate)
end
local snapshots={}
function snapshots:put(key,record) blobs[key]=Data.copy(record) end
function snapshots:get(key) return Data.copy(assert(blobs[key])) end
function snapshots:remove(key) blobs[key]=nil end
local clock=function() return now end
local reservedFailure=false
local returnHint
local transport=Transport.new({directory=directory,snapshots=snapshots,id=id,clock=clock,
 teleport=function(_,route)returnHint=route.hint end,
 allocate=function() assert(not reservedFailure,"Allocation failed");return id(),id() end})
local durations={presence=50,acceptance=20,preparation=90,allocation=60}
local q,other=Queue.new(transport,durations),Queue.new(transport,durations)

for format,capacity in Queue.formats do
 values.public_queue_v2=nil
 local order={}
 for index=1,capacity do
  q:join(tostring(index),if index%2==0 then "east" else "west",format,"tank","Pilot")
  order[index]=if index<=capacity/2 then "alpha" else "bravo"
 end
 assert(not pcall(other.join,other,"1","east","one_vs_one","tank","Pilot"),"cannot queue on two jobs or formats")
 local competing=id()
 interrupt=function()other:form(format,competing,order)end
 local losing=id()
 local formed=q:form(format,losing,order)
 assert(formed.lobbies[competing] and not formed.lobbies[losing],"an interleaving worker wins exactly one atomic claim")
 for index,team in order do
  local entry=formed.entries[tostring(index)]
  assert(entry.slot==index and entry.lobby==competing)
  q:accept(tostring(index),entry.job,competing)
  if index<capacity then assert(q:read().lobbies[competing].phase=="Accept") end
 end
 q:claimSelection(competing,"SelectMode","selection_worker")
 q:advance(competing,"SelectMode","selection_worker",{phase="Prepare",duration=90,teams=order})
 for user,entry in q:read().entries do q:ready(user,entry.job,competing,"tank",id(),1) end
 interrupt=function() other:claim(competing,"peer") end
 local claimed=q:claim(competing,"self")
 assert(claimed.lobbies[competing].worker=="peer","only one allocator can own the launch")
 other:finish(competing,"peer",false,"Equipment reservation failed")
 assert(q:read().entries["1"].joined==100 and not q:read().entries["1"].lobby)
end

values.public_queue_v2=nil
q:join("1","west","one_vs_one","tank","First")
now+=1
q:join("2","east","one_vs_one","tank","Second")
q:form("one_vs_one","declined",{"alpha","bravo"})
q:leave("2","east")
assert(q:read().entries["1"].joined==100 and not q:read().entries["2"],"decline preserves other players' priority")
q:join("2","east","one_vs_one","tank","Second")
q:form("one_vs_one","expired",{"alpha","bravo"})
q:accept("1","west","expired")
now+=21
q:heartbeat("west",{["1"]=true},{})
assert(q:read().entries["1"].joined==100 and not q:read().entries["2"],"acceptance timeout preserves responders")
now+=51
assert(not q:change().entries["1"],"crashed origins expire without explicit cleanup")

local registry=Definitions.new()
local mode=registry:editorModes()[1].mode
local enabled,publication=true,true
local document={name="Official world",settings={width=200,depth=200},objects={}}
local world={document=document,metadata={enabled=true}}
local service={registry=registry,catalog={getPointer=function()return {active=enabled} end}}
function service:listPublished(kind)
 if not publication then return {} end
 return {{id=kind,version="revision_1",active=enabled,summary={formats={"one_vs_one"}}}}
end
function service:getPublished(kind)
 return {value=if kind=="mode" then mode else world}
end
function service:evaluate()
 return {eligible=true,playable=true,rules=mode.rules,objectives={},issues={}}
end
local coordinator={dedicated=false}
local visited={}
function coordinator:travel(actor,record) visited[actor]=record.id;return true end
local setup={
 validateWorld=function(value)return value,{} end,
 resolveTank=function(actor,slot)
  if slot.tankId~="owned" then return nil,"Tank is not owned" end
  return {name="Owned "..actor,assembly={Weapon="weapon.cannon"}},nil,{"gun"}
 end,
}
local function origin(job)
 return Public.new(setmetatable({transport=transport,service=function()return service end,setup=setup,job=job,place=100,clock=clock,id=id,
  coordinator=coordinator,interval=4,heartbeat=12,timeout=30,reconnect=60,revision=function()return 7 end,
  ownsTank=function(_,tank)return tank=="owned" end,
  present=function()return true end,busy=function()return false end,name=function(actor)return "Player "..actor end,
 },{__index=durations}))
end
local west,east=origin("west"),origin("east")
local function join(host,user) return host:request(user,"Join",{format="one_vs_one",tankId="owned"}) end
publication=false
assert(not pcall(join,west,1),"unpublished catalog content cannot form a match")
publication=true;west.cache={}
assert(not pcall(west.request,west,1,"Join",{format="one_vs_one",tankId="foreign"}),"tank ownership is validated before entering")
do
 local closing=origin("closing")
 local session=true
 local attempts=0
 closing.options.busy=function() return session end
 closing.options.leaveSession=function()
  attempts+=1
  if attempts==1 then return false end
  session=false
  return true
 end
 local pending=join(closing,99)
 assert(pending.joining and not pending.entry,"Start Battle waits for earlier session cleanup")
 local queued=closing:request(99,"State",{})
 assert(queued.entry and not queued.joining and not session,"cleanup completes and queues the selected tank automatically")
 assert(join(closing,99).entry,"Start Battle resumes the same queued entry")
 closing:request(99,"Cancel",{})
end
assert(join(west,1).entry)
local summary=east:request(2,"State",{queueSummary=true})
assert(summary.waiting.one_vs_one==1 and not summary.entry and not summary.developer)
assert(join(east,2).entry)
west:poll();east:poll()
local offer=west:view(1).lobby
assert(offer and offer.phase=="Accept" and east:view(2).lobby.id==offer.id)
assert(not west:view(1).waiting.one_vs_one,"players with offers are excluded from the waiting count")
west:request(1,"Accept",{lobby=offer.id})
east:request(2,"Accept",{lobby=offer.id})
west:poll();east:poll()
assert(west:view(1).lobby.phase=="Prepare" and west:view(1).lobby.modeSkipped and west:view(1).lobby.worldSkipped)
west:request(1,"Ready",{lobby=offer.id})
east:request(2,"Ready",{lobby=offer.id})
assert(transport:acquire({"2:gun"},"different_match"))
west:poll()
assert(not transport:assigned(1) and not q:read().entries["1"].lobby,"equipment contention rolls the public offer back")
transport:release({"2:gun"},"different_match")

local function prepare()
 west:poll();east:poll()
 local matchId=assert(west:view(1).lobby).id
 west:request(1,"Accept",{lobby=matchId});east:request(2,"Accept",{lobby=matchId})
 west:poll();east:poll()
 west:request(1,"Ready",{lobby=matchId});east:request(2,"Ready",{lobby=matchId})
 return matchId
end
prepare()
reservedFailure=true
east:poll()
assert(not transport:assigned(2) and not q:read().entries["2"].lobby,"allocation failure rolls back and preserves queue position")
reservedFailure=false
local matchId=prepare()
west:poll();east:poll();west:poll()
local record=assert(transport:assigned(2))
assert(record.id==matchId and record.origin.public and visited[1]==matchId and visited[2]==matchId)
local pinned=blobs[matchId]
assert(pinned.classification=="Casual" and not pinned.rewardEligible and #pinned.participants==2 and pinned.world.version=="revision_1")
assert(transport:admit(1,record.reservedId,"destination") and not transport:admit(1,record.reservedId,"destination"))
assert(not transport:markDeploying(matchId,"destination",20),"one arrival cannot start the match")
now+=31
west:poll()
assert(not transport:assigned(1) and not transport:assigned(2) and not blobs[matchId],"partial arrivals time out and release the snapshot")
assert(transport:acquire({"1:gun","2:gun"},"released"))
transport:release({"1:gun","2:gun"},"released")
west:poll();east:poll()
assert(join(west,1).entry)
assert(join(east,2).entry)
matchId=prepare()
west:poll();east:poll();west:poll()
record=assert(transport:assigned(1))
local players={}
for user=1,2 do players[user]={UserId=user,SetAttribute=function()end} end
local destination=Coordinator.new({transport=transport,host={create=function()return {cleanup=function()end}end},
 clock=clock,job="destination",reservedId=record.reservedId,timeout=30,register=function()end,
 player=function(user)return players[user]end})
assert(destination:arrive(players[1]))
destination:poll()
assert(not destination.match,"a late arriving second player delays initialization")
assert(destination:arrive(players[2]))
destination:poll()
assert(destination.match and destination.match.state=="Countdown")
destination.match:step(3)
destination:poll()
assert(transport:assigned(1).phase=="Active")
destination.match:step(300)
destination.match:step(60)
assert(destination.match.terminal and not destination.match.results.rewardEligible)
destination:poll()
west:poll();east:poll()
assert(destination:state(1,"QueueAgain").traveling and returnHint.arenaRequeue)
assert(west:request(1,"AutoJoin",{}).entry.format=="one_vs_one")
assert(not transport:read("q:1"),"Queue Again admission is single-use and account scoped")
west:shutdown()
assert(not q:read().entries["1"],"shutdown removes local queue entries")
print("Arena Phase 6B queue, concurrent claims, preparation, official content and transport recovery passed")

-- Phase 6C uses multiple published configurations of the real runtime and the
-- real compatibility evaluator, with all publications confined to this fixture.
local Compatibility=require("ArenaCompatibility")
local modes,worlds={},{}
local function fixtureMode(id,selection)
 local value=Data.copy(mode)
 value.id=id;value.name=id;value.selection=selection
 modes[id]={active=true,version="r1",versions={r1=value}}
 return value
end
local automatic=fixtureMode("automatic",{policy="AnyCompatibleWorld"})
local assigned=fixtureMode("assigned",{policy="AssignedWorldsOnly",worldIds={"field_1"}})
fixtureMode("required",{policy="RequiredWorld",worldId="field_2"})
local disabled=fixtureMode("disabled",{policy="AnyCompatibleWorld"})
disabled.enabled=false
fixtureMode("no_world",{policy="RequiredWorld",worldId="missing_world"})
local authoring=fixtureMode("authoring",{policy="AnyCompatibleWorld"})
authoring.implementation="fixture_authoring"
registry:register("fixture_authoring",1,Data.copy(registry:get("team_deathmatch",1)))
for index=1,5 do
 local name="field_"..index
 local value=Data.copy(world)
 value.document.name=name
 value.metadata={enabled=index~=5,usages={"Arena"},formats={"one_vs_one"},modeRules={},capabilities={},markers={
  {id="start_a",kind="TeamSpawn",team="alpha",heading=0,properties={},position={-25,0,0}},
  {id="start_b",kind="TeamSpawn",team="bravo",heading=0,properties={},position={25,0,0}},
 }}
 worlds[name]={active=index~=4,version="r1",versions={r1=value}}
end
function service.catalog:getPointer(kind,key)
 return (if kind=="mode" then modes else worlds)[key]
end
function service:listPublished(kind)
 local pointers={}
 for key,record in (if kind=="mode" then modes else worlds) do
  table.insert(pointers,{id=key,active=record.active,version=record.version,summary={formats={"one_vs_one"}}})
 end
 return pointers
end
function service:getPublished(kind,key,version)
 local record=self.catalog:getPointer(kind,key)
 return record and record.versions[version] and {value=Data.copy(record.versions[version])}
end
function service:evaluate(definition,worldId,battlefield,format)
 return Compatibility.evaluate(registry,definition,worldId,battlefield,format)
end

values.public_queue_v2=nil
west,east=origin("west"),origin("east")
west.random=function() return 0 end
east.random=function() return .999 end
local eligible=west.selection:eligible("one_vs_one")
assert(#eligible==3 and eligible[1].id=="assigned" and #eligible[1].worlds==1)
assert(eligible[2].id=="automatic" and #eligible[2].worlds==3)
west.options.worldCandidates=2
local sample=west.selection:worldCandidates(table.clone(eligible[2].worlds),"one_vs_one",eligible[2],east.random)
assert(#sample==2 and sample[1].reference.world~=sample[2].reference.world and sample[1].reference.world=="field_3")
west.options.worldCandidates=nil
assert(eligible[3].id=="required" and eligible[3].required and eligible[3].worlds[1].reference.world=="field_2")
assert(#west.selection:eligible("two_vs_two")==0)
west.options.playlistAllows=function(_,reference) return reference.mode=="required" end
assert(#west.selection:eligible("one_vs_one")==1)
west.options.playlistAllows=nil

local function acceptOffer()
 west:poll();east:poll()
 local offerId=assert(west:view(1).lobby).id
 west:request(1,"Accept",{lobby=offerId});east:request(2,"Accept",{lobby=offerId})
 west:poll();east:poll()
 return offerId,west:view(1).lobby
end
local function vote(host,user,lobby,choice)
 return host:request(user,"Vote",{lobby=lobby.id,phase=lobby.phase,ballot=lobby.ballot.id,choice=choice})
end

assert(join(west,1).entry)
local summary=east:request(2,"State",{queueSummary=true})
assert(summary.waiting.one_vs_one==1 and not summary.entry and not summary.developer)
assert(join(east,2).entry)
local votingId,ballotLobby=acceptOffer()
assert(ballotLobby.phase=="VoteMode" and #ballotLobby.ballot.candidates==3 and ballotLobby.deadline==now+15)
assert(not pcall(vote,east,1,ballotLobby,2),"Only the authenticated participant's origin can vote")
assert(not pcall(vote,west,1,ballotLobby,100),"Candidates are validated")
vote(west,1,ballotLobby,1)
vote(west,1,ballotLobby,1)
assert(west:view(1).lobby.ballot.voted==1)
vote(west,1,ballotLobby,2)
assert(west:view(1).lobby.ballot.candidates[1].total==0 and west:view(1).lobby.ballot.selected==2)
interrupt=function() vote(east,2,ballotLobby,2) end
assert(not pcall(vote,west,1,ballotLobby,1),"A competing final vote closes the ballot exactly once")
assert(q:read().lobbies[votingId].winner==2)
west:poll();east:poll()
ballotLobby=west:view(1).lobby
assert(ballotLobby.phase=="VoteWorld" and #ballotLobby.ballot.candidates==3)
-- Both origins observe a timeout, but the competing transform commits first.
now+=15
assert(not pcall(vote,west,1,ballotLobby,1),"Votes at the deadline are rejected")
interrupt=function() other:expireVote(votingId,"VoteWorld",.999) end
q:expireVote(votingId,"VoteWorld",0)
assert(q:read().lobbies[votingId].winner==3,"No votes selects a random candidate exactly once")
west:poll();east:poll()
local selected=q:read().lobbies[votingId].selection
assert(selected.world=="field_3" and selected.worldVersion=="r1")
assert(west:view(1).lobby.selection.worldName=="field_3")
worlds.field_3.versions.r2=Data.copy(worlds.field_3.versions.r1)
worlds.field_3.versions.r2.document.name="Edited world"
worlds.field_3.version="r2"
worlds.field_3.active=false
modes.automatic.versions.r2=Data.copy(automatic)
modes.automatic.versions.r2.rules.equipment="GatlingOnly"
modes.automatic.version="r2"
assert(not pcall(west.request,west,1,"Ready",{lobby=votingId,tankId="foreign"}))
west:request(1,"Ready",{lobby=votingId})
west:request(1,"Unready",{lobby=votingId})
assert(not q:read().entries["1"].ready)
east:request(2,"Ready",{lobby=votingId})
west:poll()
assert(not transport:assigned(1),"Incomplete readiness cannot initiate allocation")
local storedSource="print(1)"
local originalResolveTank=setup.resolveTank
setup.resolveTank=function(actor,slot)
 local result,reason,assets=originalResolveTank(actor,slot)
 if result then result.source=storedSource end
 return result,reason,assets
end
west:request(1,"Ready",{lobby=votingId})
west:poll()
assert(blobs[votingId].modeVersion=="r1" and blobs[votingId].world.document.name=="field_3")
storedSource="print(2)"
assert(blobs[votingId].participants[1].tank.source=="print(1)",
 "Changing the current source after reservation cannot change the deployed snapshot")
setup.resolveTank=originalResolveTank

local voting=require("ArenaVoting")
assert(voting.winner({count=3,votes={["1"]=1,["2"]=3}},.99)==3,"Ties exclude choices below the highest count")
values.public_queue_v2=nil
west,east=origin("west"),origin("east")
-- Release the prior test transport assignment before forming a new roster.
local previous=assert(transport:assigned(1))
transport:close(previous.id,previous.token,"Fixture reset")
worlds.field_3.active=true
assert(join(west,1).entry)
local summary=east:request(2,"State",{queueSummary=true})
assert(summary.waiting.one_vs_one==1 and not summary.entry and not summary.developer)
assert(join(east,2).entry)
votingId,ballotLobby=acceptOffer()
modes.required.active=false
vote(west,1,ballotLobby,3)
vote(east,2,ballotLobby,3)
west:poll()
assert(not q:read().lobbies[votingId] and q:read().entries["1"].notice:find("unavailable"))
local priority=q:read().entries["1"].joined
modes.required.active=true
votingId,ballotLobby=acceptOffer()
east:depart(2)
assert(not q:read().lobbies[votingId] and q:read().entries["1"].joined==priority and not q:read().entries["2"])

assert(join(east,2).entry)
votingId,ballotLobby=acceptOffer()
vote(west,1,ballotLobby,3);vote(east,2,ballotLobby,3)
west:poll()
local prepared=west:view(1).lobby
assert(prepared.phase=="Prepare" and prepared.worldSkipped:find("requires") and prepared.selection.worldName=="field_2")
local draftTank={assembly={Weapon="weapon.cannon"},saved={model="Boomer"}}
assert(west:checkPreparation(1,votingId,draftTank))
assert(not pcall(east.checkPreparation,east,1,votingId,draftTank),"A different origin cannot validate the player's Arena draft")
local runtime=registry:runtime("team_deathmatch",1)
local originalResolve=west.resolvePinned
west.resolvePinned=function()
 return {mode=mode,checked={rules={manual=true,equipment="GatlingOnly"}},runtime=runtime}
end
local eligibleDraft,restriction=pcall(west.checkPreparation,west,1,votingId,draftTank)
assert(not eligibleDraft and tostring(restriction):find("requires a Gatling"))
west.resolvePinned=originalResolve

west:request(1,"Ready",{lobby=votingId})
for _=1,3 do
 now+=30
 q:heartbeat("west",{["1"]=true},{})
 q:heartbeat("east",{["2"]=true},{})
end
assert(not q:read().lobbies[votingId] and not q:read().entries["2"])
assert(not pcall(west.checkPreparation,west,1,votingId,draftTank),"An expired editor cannot validate against the old lobby")

assert(q:read().entries["1"].joined==priority,"Preparation timeout preserves the ready player's original queue priority")

modes.automatic.versions.r3=Data.copy(automatic)
modes.automatic.version="r3"
assert(join(east,2).entry)
votingId,ballotLobby=acceptOffer()
vote(west,1,ballotLobby,2);vote(east,2,ballotLobby,2)
west:poll();east:poll()
ballotLobby=west:view(1).lobby
assert(ballotLobby.phase=="VoteWorld")
local withdrawnName=ballotLobby.ballot.candidates[1].name
local withdrawnKey=if withdrawnName=="Edited world" then "field_3" else withdrawnName
worlds[withdrawnKey].active=false
vote(west,1,ballotLobby,1);vote(east,2,ballotLobby,1)
west:poll()
assert(not q:read().lobbies[votingId] and q:read().entries["1"].joined==priority,"A winning world withdrawn before pinning cancels the offer")
worlds[withdrawnKey].active=true



print("Arena Phase 6C voting, concurrent finalization, withdrawal, preparation and immutable selection passed")

-- A competing write to a different participant survives the adapter retry.
values.public_queue_v2=nil
local teams={"alpha","alpha","bravo","bravo"}
for index=1,4 do
 q:join(tostring(index),if index%2==0 then "east" else "west","two_vs_two","tank","Pilot")
end
q:form("two_vs_two","simultaneous",teams)
for user,entry in q:read().entries do q:accept(user,entry.job,"simultaneous") end
q:claimSelection("simultaneous","SelectMode","first_worker")
assert(other:claimSelection("simultaneous","SelectMode","second_worker").lobbies.simultaneous.selectionWorker=="first_worker")
now+=20
other:claimSelection("simultaneous","SelectMode","second_worker")
q:advance("simultaneous","SelectMode","first_worker",nil)
other:advance("simultaneous","SelectMode","second_worker",{phase="VoteMode",duration=15,ballot={id="ballot",count=2,votes={}}})
interrupt=function() other:vote("2","east","simultaneous","VoteMode","ballot",2,0) end
q:vote("1","west","simultaneous","VoteMode","ballot",1,0)
local totals,voted=voting.tally(q:read().lobbies.simultaneous.ballot)
assert(voted==2 and totals[1]==1 and totals[2]==1)

local bounded=Queue.new(transport,{capacity=2,presence=50})
values.public_queue_v2=nil
bounded:join("1","west","one_vs_one","owned","One")
bounded:join("2","east","one_vs_one","owned","Two")
local joined,reason=pcall(bounded.join,bounded,"3","west","one_vs_one","owned","Three")
assert(not joined and tostring(reason):find("at capacity"))

-- Timed fill claims the oldest open roster atomically and keeps late arrivals out.
values.public_queue_v2=nil
local timed=Queue.new(transport,{fillAfter=30,presence=50,acceptance=20})
timed:join("1","west","two_vs_two","owned","One")
now+=13
timed:join("2","east","two_vs_two","owned","Two")
assert(not timed:form("two_vs_two","early",teams).lobbies.early)
now+=17
timed:join("3","east","two_vs_two","owned","Late")
local formed=timed:form("two_vs_two","filled",teams)
assert(formed.lobbies.filled.phase=="SelectMode" and formed.lobbies.filled.humans==2)
assert(formed.entries["1"].slot==1 and formed.entries["2"].slot==3 and not formed.entries["3"].lobby)
timed:claimSelection("filled","SelectMode","worker")
timed:advance("filled","SelectMode","worker",{phase="VoteMode",duration=15,ballot={id="timed_ballot",count=2,votes={}}})
timed:vote("1","west","filled","VoteMode","timed_ballot",1,0)
local final=timed:vote("2","east","filled","VoteMode","timed_ballot",1,0)
assert(final.lobbies.filled.phase=="SelectWorld" and not final.entries["3"].lobby)

-- Provision a timed public match with one human and a server-selected BW opponent.
values.public_queue_v2=nil
local solo=origin("west")
solo.options.fillAfter=30
solo.options.bot=function(_,team)
 assert(team=="bravo")
 return {name="BW Opponent",assembly={Weapon="weapon.cannon"},source="forward(1)"}
end
solo.resolvePinned=function()
 return {mode=mode,world=world,teamNames={},teams={alpha=1,bravo=1},slots={"alpha","bravo"},
  order={"alpha","bravo"},checked={rules=mode.rules,objectives={}},runtime={}}
end
solo.queue:join("99","west","one_vs_one","owned","Solo")
solo.cached=solo.queue:read()
assert(solo:view(99).entry.fillDeadline==now+30,"deadline missing")
now+=30
solo.queue:form("one_vs_one","solo_bots",{"alpha","bravo"})
solo.queue:claimSelection("solo_bots","SelectMode","solo_worker")
solo.queue:advance("solo_bots","SelectMode","solo_worker",{phase="Prepare",duration=90,
 teams={"alpha","bravo"},selection={game="solo_game",modeVersion="revision_1",worldVersion="revision_1"}})
snapshots:put("solo_snapshot",{userId=99,tankId="owned",revision=7,tank={name="Solo",assembly={Weapon="weapon.cannon"}}})
solo.queue:ready("99","west","solo_bots","owned","solo_snapshot",7)
local allocation=solo.queue:claim("solo_bots","solo_allocator")
solo:deploy(allocation,"solo_bots",allocation.lobbies.solo_bots)
local assignment=assert(transport:assigned(99),solo.history[#solo.history].message)
local envelope=assert(transport:read("m:"..assignment.id))
local matchSnapshot=snapshots:get(envelope.id)
assert(#matchSnapshot.participants==2 and matchSnapshot.hostUserId==99,"incorrect pinned roster")
assert(matchSnapshot.participants[1].kind=="Bunny" and matchSnapshot.participants[1].tank.source=="forward(1)","BW opponent missing")

do
 local Voting=require("ArenaVoting")
 local majority={count=3,votes={}}
 for user,choice in {one=2,two=2,three=1,four=0} do Voting.cast(majority,user,choice,true) end
 local totals,responded=Voting.tally(majority)
 assert(totals[2]==2 and responded==4 and Voting.winner(majority,0)==2)
 Voting.cast(majority,"two",1,true)
 Voting.cast(majority,"four",2,true)
 assert(Voting.winner(majority,0)==1 and Voting.winner(majority,.99)==2,"tied maps use the server roll")
 assert(Voting.winner({count=3,votes={one=0}},.99)==3,"all abstentions still leave all maps eligible")

 worlds.field_3.active=true
 worlds.field_3.version="r1"
 modes.automatic.version="r1"
 local function modern(job)
  local instance=origin(job)
  instance.options.preMatch=true
  instance.options.fillAfter=30
  instance.random=function() return 0 end
  instance.options.bot=function(_,team)
   return {name="Autonomous "..team,assembly={Weapon="weapon.cannon"},source="forward(1)"}
  end
  return instance
 end
 local function pair()
  values.public_queue_v3=nil
  local a,b=modern("west"),modern("east")
  assert(join(a,201).entry.fillDeadline==now+30)
  a:poll()
  assert(a:view(201).entry.members[1].you and a:view(201).entry.capacity==2 and not a:view(201).lobby)
  assert(join(b,202).entry)
  a:poll();b:poll();a:poll()
  return a,b,assert(a:view(201).lobby)
 end
 local a,b,ballot=pair()
 assert(ballot.phase=="VoteWorld" and ballot.deadline==now+8 and #ballot.ballot.candidates==3)
 local offered={}
 for _,candidate in ballot.ballot.candidates do
  assert(not offered[candidate.worldName] and candidate.format=="one_vs_one")
  offered[candidate.worldName]=true
 end
 assert(not offered.field_4 and not offered.field_5,"only active compatible maps enter the ballot")
 vote(a,201,ballot,0)
 assert(a:view(201).lobby.ballot.voted==1 and a:view(201).lobby.ballot.selected==0)
 vote(b,202,ballot,2)
 assert(a.queue:read().lobbies[ballot.id].phase=="Pin" and a.queue:read().lobbies[ballot.id].winner==2)
 assert(not pcall(vote,a,201,ballot,2),"no late votes after every human responds")
 a:poll();b:poll();a:poll()
 local prepare=assert(a:view(201).lobby)
 assert(prepare.phase=="Prepare" and prepare.deadline==now+30 and prepare.selection.worldName==ballot.ballot.candidates[2].worldName)
 local pinned=a.queue:read().lobbies[ballot.id].selection
 assert(pinned.worldVersion=="r1")
 worlds[pinned.world].version="r2"
 worlds[pinned.world].versions.r2=Data.copy(worlds[pinned.world].versions.r1)
 worlds[pinned.world].versions.r2.document.name="Republished during preparation"
 a:request(201,"Ready",{lobby=ballot.id});b:request(202,"Ready",{lobby=ballot.id})
 a:poll()
 assert(transport:assigned(201) and blobs[ballot.id].world.version=="r1" and blobs[ballot.id].world.document.name==pinned.world)
 a:poll();b:poll()
 assert(visited[201]==ballot.id and visited[202]==ballot.id,"both origins use the existing travel handoff")
 local record=transport:read("m:"..ballot.id)
 local people={
  [201]={UserId=201,SetAttribute=function() end},
  [202]={UserId=202,SetAttribute=function() end},
 }
 local initialized=0
 local host=Coordinator.new({transport=transport,host={create=function()
  initialized+=1
  return {cleanup=function() end}
 end},clock=clock,job="modern_destination",reservedId=record.reservedId,timeout=30,register=function() end,
  player=function(user) return people[user] end})
 assert(host:arrive(people[201]))
 host:poll()
 assert(initialized==0,"one arriving human cannot initialize the battlefield")
 assert(host:arrive(people[202]))
 host:poll()
 assert(host.match and initialized==1 and host.match.config.world.version=="r1")
 host.match:step(5)
 host:poll()
 assert(host:state(201,"State").lobby.match.state=="Active" and initialized==1,"the exact pinned map activates once")
 host.match:cancel("fixture complete")
 host:poll()
 a:poll();b:poll()
 assert(not a:view(201).entry and not b:view(202).entry)
 worlds[pinned.world].version="r1"

 local Launch
 values.public_queue_v3=nil
 a=modern("west")
 local revision,source=7,"print(7)"
 a.options.revision=function() return revision end
 a.options.setup=table.clone(setup)
 a.options.setup.resolveTank=function(actor,slot)
  local tank,reason,assets=setup.resolveTank(actor,slot)
  tank.source=source
  return tank,reason,assets
 end
 a.options.localLaunch=function(config) assert(not Launch);Launch=config;return {} end
 a.options.playlistAllows=function(_,reference) return reference.world=="field_2" end
 join(a,201)
 now+=30
 a:poll();a:poll()
 ballot=assert(a:view(201).lobby)
 assert(#ballot.ballot.candidates==1 and #ballot.members==1)
 now+=8
 a:poll();a:poll()
 prepare=assert(a:view(201).lobby)
 assert(not prepare.ready,"a valid saved tank does not mark the human ready")
 revision,source=8,"print(8)"
 a:poll()
 now=prepare.deadline
 a:poll()
 assert(Launch and #Launch.participants==2 and Launch.world.document.name=="field_2")
 assert(Launch.participants[1].kind=="Bunny" and Launch.participants[2].tank.source=="print(8)",
  "preparation timeout uses the latest committed configuration and fills the vacant seat")
 assert(not a:view(201).entry)

 a,b,ballot=pair()
 vote(a,201,ballot,1)
 vote(b,202,ballot,1)
 assert(a.queue:read().lobbies[ballot.id].winner==1,"unanimous vote completes immediately")
 a:poll();b:poll()
 b:request(202,"Cancel")
 a:poll()
 assert(a:view(201).entry and not a:view(201).lobby,"departure during preparation fences the offer")
 a,b,ballot=pair()
 b:depart(202)
 a:poll()
 assert(a:view(201).entry and not a:view(201).lobby,"departure during voting returns the remaining player")
 a:request(201,"Cancel")
 assert(not a:view(201).entry)
 values.public_queue_v3=nil
 a=modern("west")
 join(a,201)
 a:depart(201)
 assert(not a.queue:read().entries["201"],"departure during matchmaking removes the waiting entry")

 a=modern("west")
 a.options.playlistAllows=function(_,reference) return reference.world~="field_3" end
 assert(#a.selection:mapCandidates("one_vs_one",2,false,true,a.random)==2)
 a.options.playlistAllows=function() return false end
 assert(not pcall(join,a,201),"empty catalog rejects admission")
 a.options.playlistAllows=nil
 join(a,201)
 a.options.playlistAllows=function() return false end
 a.cache={}
 a:poll()
 assert(a:view(201).unavailable and not a:view(201).entry,"an emptied rotation returns a waiting player with an explanation")
 print("Arena pre-match roster, distinct map ballot, abstention, deadlines, committed tank fallback, travel and cleanup passed")
end

do
 local options=table.clone(durations)
 options.typedQueue=true
 options.preMatch=true
 options.fillAfter=30
 local typed=Queue.new(transport,options)
 local format="one_vs_one"
 local slots={"alpha","bravo"}
 typed:join("301","west",format,"tank","Alice","Trials")
 typed:join("302","east",format,"tank","Bob","TeamBattle")
 local waiting=typed:form(format,"mixed",slots,nil,nil,"Trials")
 assert(not waiting.lobbies.mixed,"typed playlists cannot fill seats from other game types")
 typed:join("303","east",format,"tank","Cleo","Trials")
 local formed=typed:form(format,"trials",slots,nil,nil,"Trials")
 assert(formed.lobbies.trials.gameTypeId=="Trials")
 assert(formed.entries["301"].lobby=="trials" and formed.entries["303"].lobby=="trials")
 assert(not formed.entries["302"].lobby,"other game types retain their waiting entries")
end
