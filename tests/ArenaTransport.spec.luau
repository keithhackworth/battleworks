local Transport=require("ArenaTransport")
local Coordinator=require("ArenaDistributedHost")
local Definitions=require("ArenaDefinitions")
local Data=require("ArenaData")
local now,serial,waits=10,0,0
local values,blobs={},{}
local directory={}
function directory:get(key) return Data.copy(values[key]) end
function directory:update(key,_,transform)
 local updated=transform(Data.copy(values[key]))
 if updated~=nil then values[key]=Data.copy(updated) end
 return Data.copy(updated)
end
local snapshots={}
function snapshots:put(id,config) blobs[id]=Data.copy(config) end
function snapshots:get(id) return Data.copy(blobs[id]) end
function snapshots:remove(id) blobs[id]=nil end
local failure,attempts=nil,0
local options={
 directory=directory,snapshots=snapshots,
 clock=function()return now end,
 id=function()serial+=1;return "token_"..serial end,
 allocate=function()
  if failure=="allocate" then error("allocation unavailable") end
  serial+=1
  return "access_"..serial,"reserved_"..serial
 end,
 teleport=function(_,route)
  attempts+=1
  if failure=="teleport" or (failure=="retry" and attempts<3) then error("init failed") end
  assert(route.place==100)
 end,
 wait=function() waits+=1 end,
}
local a,b=Transport.new(options),Transport.new(options)
assert(a:advertise("lobby","origin",100))
assert(not b:advertise("lobby","imposter",100))
a:invite("lobby",2,"invite")
assert(b:invitation(2,"invite").job=="origin" and not b:invitation(3,"invite"))
assert(not b:consume(2,"invite","another"))
assert(a:consume(2,"invite","lobby") and not b:consume(2,"invite","lobby"))
a:invite("lobby",2,"revoked");a:revoke("revoked","lobby")
assert(not b:invitation(2,"revoked"))
a:invite("lobby",2,"expires");now+=121
assert(not b:invitation(2,"expires"))
assert(a:advertise("lobby","origin",100));a:closeLobby("lobby","origin")
assert(not b:invitation(2,"expires"))

assert(a:acquire({"lease"}, "first"))
assert(not b:acquire({"rollback","lease"},"second"))
assert(a:acquire({"rollback"},"third"))
a:release({"lease"},"wrong")
assert(not b:acquire({"lease"},"second"))
now+=91
assert(b:acquire({"lease"},"second"))
a:release({"lease"},"first")
assert(not a:acquire({"lease"},"first"))
b:release({"lease"},"second")

local mode=Definitions.new():editorModes()[1].mode
local config={id="match_one",hostUserId=1,classification="Private",format="one_vs_one",
 mode=mode,modeVersion="builtin:1",world={version="snapshot",document={}},rules=mode.rules,teams={alpha=1,bravo=1},
 participants={{id="alpha",team="alpha",kind="Player",userId=1,tank={}},
  {id="bravo",team="bravo",kind="Player",userId=2,tank={}}}}
config.rules.scoreLimit=2
local origin={place=100,job="origin",lobby="lobby"}
failure="allocate"
assert(not pcall(a.provision,a,config,{"tank:1"},origin,15,30))
failure=nil
local record=a:provision(config,{"tank:1"},origin,15,30)
assert(blobs[config.id] and b:assigned(2).reservedId==record.reservedId)
assert(not pcall(b.provision,b,config,{"other_tank"},origin,15,30))
assert(blobs[config.id],"A duplicate provisioning attempt must preserve the pinned snapshot")
local colliding=Data.copy(config)
colliding.id="duplicate_participants"
assert(not pcall(b.provision,b,colliding,{"other_tank"},origin,15,30))
assert(b:assigned(2).id==config.id and not blobs[colliding.id])
assert(a:acquire({"other_tank"},"released"))
assert(not a:admit(3,record.reservedId,"match"))
assert(not a:admit(1,"wrong", "match"))
local players={}
for user=1,2 do players[user]={UserId=user,SetAttribute=function()end} end
local yields,detaches=0,0
local host={
 reconnect=function(_,user) assert(user==2);yields+=1 end,
 detach=function(_,user) assert(user==2);detaches+=1 end,
 create=function()
  return {cleanup=function()end}
 end,
}
local destination=Coordinator.new({transport=b,host=host,job="destination",reservedId=record.reservedId,
 clock=function()return now end,player=function(user)return players[user]end,register=function()end})
assert(destination.dedicated and not pcall(destination.state,destination,3,"State"))
assert(destination:arrive(players[1]) and destination:arrive(players[1]),"Duplicate startup callback is idempotent")
assert(not b:admit(1,record.reservedId,"destination"))
assert(not b:admit(2,record.reservedId,"different_job"))
destination:poll()
assert(not destination.match,"No gameplay host before all participants arrive")
assert(destination:arrive(players[2]))
destination:poll()
local match=assert(destination.match)
assert(match.state=="Countdown" and b:assigned(2).phase=="Deploying")
assert(match:step(3) and match.state=="Active")
destination:poll()
assert(b:assigned(2).phase=="Active")
match.contextValue.score("alpha",1,"Fixture goal")
assert(destination:depart(2) and detaches==1)
now+=5
assert(destination:arrive(players[2]) and yields==1 and destination.match==match and match.run==1 and match.scores.alpha==1)
assert(match:emit({matchId=config.id,run=1,round=1,kind="TankDestroyed",participant="bravo",
 details={attacker="alpha",cause="Weapon"}}))
assert(match.results.winnerTeam=="alpha" and not match.results.rewardEligible)
destination:poll()
assert(not blobs[config.id] and not a:assigned(1))
assert(b:acquire({"tank:1"},"winner"))
b:release({"tank:1"},"winner")

config.id="timeout"
record=a:provision(config,{"tank:1"},origin,5,30)
assert(b:admit(1,record.reservedId,"next"))
assert(a:cancel(config.id,record.token,"Cancelled").phase=="Cancelling")
assert(not b:acquire({"tank:1"},"contender"),"Cancellation cannot release equipment before the destination stops")
b:close(config.id,record.token,"Cancelled")
assert(b:acquire({"tank:1"},"contender"))

failure="retry";attempts=0;waits=0
assert(a:travel(players[1],{place=100}) and attempts==3 and waits==2)
failure="teleport";attempts=0
assert(not a:travel(players[1],{place=100}) and attempts==3)

config.id="reconnect_expired"
record=a:provision(config,{"tank:2"},origin,10,3)
assert(b:admit(1,record.reservedId,"reconnect_job"))
assert(b:admit(2,record.reservedId,"reconnect_job"))
assert(b:markActive(config.id,"reconnect_job"))
assert(b:disconnect(config.id,2,"reconnect_job"))
now+=4
assert(not b:admit(2,record.reservedId,"reconnect_job"))
assert(b:close(config.id,record.token,"Expired"))

config.id="admission_timeout"
record=a:provision(config,{"tank:2"},origin,5,30)
now+=6
assert(not b:admit(2,record.reservedId,"late"))
a:close(config.id,record.token,"Admission expired")
assert(not b:assigned(2) and not blobs[config.id])
print("Arena distributed transport simulation passed")
