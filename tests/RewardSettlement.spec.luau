local Persistence=require("PlayerTankPersistence")
local Data=require("ArenaData")
local Policy=require("RewardPolicy")
local Settings=require("RewardConfiguration")
local Progression=require("PlayerProgression")
local Activity=require("ArenaRewardActivity")
local Settlement=require("MatchSettlement")
local Match=require("ArenaMatch")
local Loadout=require("OwnedLoadout")

local rules={minimumSeconds=30,minimumActiveSeconds=20,minimumHumans=2,minimumActions=1,
 minimumInterval=60,creditCap=100,xpCap=100,achievements={"FinishedFirst"},
 awards={completion={credits=2,xp=3},victory={credits=2,xp=1},
  individualPoint={credits=1,xp=0,cap=3},teamPoint={credits=1,xp=0,cap=2},
  objective={credits=3,xp=2,cap=3},opponent={credits=4,xp=0,cap=2},
  performance={credits=5,xp=1}},
 performance={metric="FastestCompletion",threshold=45}}
local config={enabled=true,activities={Public={race=rules},Private={},Training={}},
 ranks={{name="Recruit",xp=0},{name="Private",xp=5}},
 classes={Raptor={xp=5,stats={matches=1},achievements={"FinishedFirst"}},Rhino={xp=50}}}
Policy.validate(config)
local settings={activeVersion=2,versions={[1]=Settings.versions[1],[2]=config},recoverPending=true}
local serial=0
local function uid() serial+=1;return "tx"..serial end
local memory=Persistence.memory({["player:11"]={schemaVersion=1,playerId="11",revision=4,
 programLibrary={s={source="print(1)",revision=1}},tankPackages={p={programId="s"}}}})
local profiles=Persistence.new(memory,uid)
local new=assert(profiles:load(13)).record
assert(new.schemaVersion==2 and new.progression.rank=="Recruit" and new.progression.credits==0)
assert(not Progression.allowed(new,"Raptor"))
local migrated=assert(profiles:load(11)).record
assert(migrated.programLibrary.s.source=="print(1)" and migrated.tankPackages.p.programId=="s")
local parts={{id="a",userId=11,team="alpha"},{id="b",userId=12,team="beta"},{id="c",userId=13,team="beta"},
 {id="d",userId=14,team="beta"},{id="bot",team="alpha"}}
local match={id="m_race",participants=parts,teamRelationships={alpha={beta="Hostile"}}}
local evidence=Activity.new(parts)
for _,key in {"a","b"} do evidence[key].active=35 end
for _=1,20 do
 Activity.event(evidence,match,{kind="TankDestroyed",participant="b",details={attacker="a",life=1}})
 Activity.event(evidence,match,{kind="TankDestroyed",participant="a",details={attacker="a",life=1}})
end
assert(evidence.a.opponents==1 and evidence.a.actions==1 and evidence.a.destructions==1 and evidence.a.defeats==1)
Activity.event(evidence,match,{kind="RaceCompleted",participant="b"})
Activity.event(evidence,match,{kind="TankDamaged",participant="c",details={attacker="b"}})
assert(evidence.b.opponents==0,"allied targets do not count")
evidence.d.abandoned=true;evidence.d.active=35;evidence.d.actions=1
local result={authoritativeDuration=40,winnerTeam="alpha",scores={alpha=50,beta=1},individualScores={a=50,b=1},
 goals={{status="Complete",kind="Participant",subject="a"},{status="Complete",kind="Team",subject="a"}},
 performance={FastestCompletion={a=40,b=60}}}
match.rewardPolicy=Policy.pin("Public","race",true)
assert(not next(Policy.plan(match,result,evidence,1000).awards),"production defaults never grant rewards")
match.rewardPolicy=Policy.pin("Private","race",true,settings)
assert(not next(Policy.plan(match,result,evidence,1000,settings).awards),"private has its own opt-in")
match.rewardPolicy=Policy.pin("Training","race",true,settings)
assert(not next(Policy.plan(match,result,evidence,1000,settings).awards),"training has its own opt-in")
local isolated=Data.copy(settings)
local isolatedRules=isolated.versions[2].activities
isolatedRules.Private.race=rules
match.rewardPolicy=Policy.pin("Private","race",true,isolated)
assert(Policy.plan(match,result,evidence,1000,isolated).awards["11"].credits==21)
match.rewardPolicy=Policy.pin("Training","race",true,isolated)
assert(not next(Policy.plan(match,result,evidence,1000,isolated).awards))
isolatedRules.Private.race=nil
isolatedRules.Training.race=rules
match.rewardPolicy=Policy.pin("Private","race",true,isolated)
assert(not next(Policy.plan(match,result,evidence,1000,isolated).awards))
match.rewardPolicy=Policy.pin("Training","race",true,isolated)
assert(Policy.plan(match,result,evidence,1000,isolated).awards["11"].credits==21)
match.rewardPolicy=Policy.pin("Public","race",true,settings)
local plan=Policy.plan(match,result,evidence,1000,settings)
assert(plan.awards["11"].credits==21 and plan.awards["11"].xp==7,"team, individual, capped points and racing performance")
assert(plan.awards["12"].credits==4 and not plan.awards["13"] and not plan.awards["14"],"idle and abandoned players get no award")
local cancelled=table.clone(result);cancelled.cancelled=true
assert(not next(Policy.plan(match,cancelled,evidence,1000,settings).awards))
local short=table.clone(result);short.authoritativeDuration=1;short.duration=400
assert(not next(Policy.plan(match,short,evidence,1000,settings).awards),"reported duration cannot bypass short-match check")

local journal=Persistence.memory()
function journal:remove(key) self.deleted=self.deleted or {};self.deleted[key]=true end
local read,update=journal.read,journal.update
function journal:read(key) if self.deleted and self.deleted[key] then return nil end;return read(self,key) end
function journal:update(key,transform)
 if self.deleted then self.deleted[key]=nil end
 return update(self,key,transform)
end
local host=Settlement.new(profiles,journal,settings)
local recovery=Settlement.new(Persistence.new(memory,uid),journal,settings)
assert(host:stage(plan))
local rejectAck=true
function journal:update(key,transform)
 if key=="p:m_race" and rejectAck then error("Interrupted before acknowledgement") end
 return update(self,key,transform)
end
assert(not pcall(host.process,host,plan.id))
local a=profiles:load(11).record.progression
local b=profiles:load(12).record.progression
assert((a.credits==21 and b.credits==0) or (a.credits==0 and b.credits==4))
rejectAck=false
assert(recovery:process(plan.id),"a second host recovers interrupted journal work")
assert(host:stage(plan) and host:process(plan.id),"repeated completion is harmless")
local restored=profiles:load(11).record
assert(restored.progression.credits==21 and restored.progression.xp==7 and restored.progression.highestClass=="Raptor")
assert(restored.progression.rank=="Private" and not Progression.allowed(restored,"Rhino"))
assert(restored.programLibrary.s and restored.tankPackages.p and not next(restored.progression.receipts))
assert(recovery:result(plan.id)["11"].unlocked[1]=="Raptor")
local drink=Data.copy(restored.progression)
assert(Progression.debit(drink,5) and drink.credits==16 and drink.creditsSpent==5)
assert(not Progression.debit(drink,17) and drink.creditsEarned==21)
local replay=Data.copy(plan);replay.id="m_repeat";replay.issuedAt=1001
assert(host:stage(replay) and recovery:process(replay.id))
assert(recovery:result(replay.id)["11"].status=="Ineligible" and profiles:load(11).record.progression.credits==21)
local later=Data.copy(plan);later.id="m_concurrent";later.issuedAt=1100
local stale=profiles:load(11)
assert(host:stage(later) and recovery:process(later.id))
assert(not profiles:applySettlement(stale,later.id,later.awards["11"],config,later.issuedAt),
 "a worker holding an old revision cannot pay again after the receipt was pruned")
assert(profiles:load(11).record.progression.credits==42)
local concurrent=Data.copy(plan);concurrent.id="m_overlap";concurrent.issuedAt=1200
local interleaved=false
local contenderAdapter={}
function contenderAdapter:read(key) return memory:read(key) end
function contenderAdapter:update(key,transform)
 if not interleaved then
  interleaved=true
  assert(recovery:process(concurrent.id))
 end
 return memory:update(key,transform)
end
local contender=Settlement.new(Persistence.new(contenderAdapter,uid),journal,settings)
assert(contender:stage(concurrent))
contender:process(concurrent.id)
assert(contender:process(concurrent.id) and interleaved)
assert(profiles:load(11).record.progression.credits==63 and profiles:load(12).record.progression.credits==12,
 "overlapping workers apply the same payout once per player")
local view=Match.forViewer({viewers={["11"]={id="a"}},results={rewards={["11"]={credits=21},["12"]={credits=4}}}},11)
assert(view.results.rewards==nil and view.results.myReward.credits==21,"individual payout is private")

local Components=require("VehicleComponents")
local Hardware=require("BWChassis")
local seed=profiles:load(15)
local assembly=Components.classAssembly("Scorpion","mobility.wheels","weapon.cannon")
local inventory,slots={},{}
for _,key in {"Chassis","Drivetrain","Mobility","Turret","Weapon","Computer","Bus"} do
 inventory[key]={catalogId=assembly[key]};slots[key]=key
end
local profile=Components.resolve(assembly)
for angle in profile.Sensors do
 local key="sensor"..angle
 inventory[key]={catalogId=profile.Installed[key]};slots[key]=key
end
local draft=Hardware.categoryDraft(Hardware.fromCategories({allocations={drivetrain=20,turret=20,weapon=20,scanners=0},
 tuning={weapon=.5,scanners=.5}},profile,profile.Computer.Tier))
seed.record.equipmentInventory=inventory
seed.record.tanks={one={model=assembly.Id,hardware={equipmentBySlot=slots},configuration={bus=draft}}}
local owned,reason=Loadout.resolve(seed.record,"one")
assert(not owned and reason:find("Unlock Scorpion",1,true),"owning an unmounted component does not bypass class eligibility")
seed.record.progression.highestClass="Scorpion"
local allowed,why=Loadout.resolve(seed.record,"one")
assert(allowed,why or "earned eligibility permits the owned class")
local legacy=Data.copy(seed.record)
legacy.schemaVersion=1;legacy.progression=nil
local legacyStore=Persistence.new(Persistence.memory({["player:15"]=legacy}),uid)
local past=assert(legacyStore:load(15)).record
assert(past.progression.highestClass=="Scorpion" and past.progression.xp==0,
 "migration preserves an already installed class without inventing rewards")
print("Reward policy, anti-farming, progression migration, class gates and cross-server settlement passed")

-- Exercise actual Match event ingress, finish, private presentation and a second worker.
do
 Settings.versions[2]=config
 local input={id="m_live",classification="Casual",publicationId="official_race",format="solo",
  world={version="published",document={}},mode={id="race"},rules={},teams={},minPlayers=2,maxPlayers=2,
  participants={{id="a",kind="Player",userId=21,tank={}},{id="b",kind="Player",userId=22,tank={}}},
  rewardPolicy=Policy.pin("Public","race",true,settings)}
 local runtime={evaluate=function(ctx)
  if ctx.scores().a>0 then return {kind="Match",result={winnerParticipant="a"}} end
 end,
 event=function(ctx,event) if event.kind=="RaceCompleted" and event.participant=="a" then ctx.score("a",8,"Finished",true) end end,
 measurements=function() return {FastestCompletion={a=40}} end}
 local match=Match.new(input,runtime,{cleanup=function() end})
 assert(match:start() and match:step(0) and match:step(40))
 assert(not match:emit({matchId="foreign",run=1,round=1,kind="RaceCompleted",participant="a"}))
 assert(match:emitBatch({
  {matchId=match.config.id,run=1,round=1,kind="RaceCompleted",participant="b"},
  {matchId=match.config.id,run=1,round=1,kind="RaceCompleted",participant="a"},
 }))
 assert(match.terminal and match.results.rewardEligible and match:view(21).results.myReward.status=="Pending")
 assert(host:ensure(match) and recovery:process(match.config.id))
 match.nextRewardRead=0
 assert(host:ensure(match) and match:view(21).results.myReward.status=="Settled")
 assert(match:view(21).results.rewards==nil and profiles:load(21).record.progression.rank=="Private")
 assert(not match:cancel("Duplicate completion"),"a finished match cannot publish another payout")
 Settings.versions[2]=nil
end
